extends Node
## Missionssteuerung (allgemein fuer alle Level): fuehrt die KI- oder Demo-Schleife
## aus, fuehrt Werkzeuge aus und prueft den Erfolg mit der echten Physik
## (Paket muss frei in der Zielzone liegen). Die Level liefern Texte und Zusatzwerkzeuge.

const Tools = preload("res://scripts/game/tools.gd")
const GroqClient = preload("res://scripts/ai/groq_client.gd")

signal log_added(entry: Dictionary)
signal status_changed(code: String, text: String)
signal step_changed(step: int, max_steps: int)
signal mission_finished(success: bool, reason: String)
signal tool_changed(text: String)

const MAX_MISSION_TIME := 600.0
const SETTLE_TIME := 0.5

var robot
var world
var package
var max_steps := 24
var package_id := ""
var goal_center := Vector3.ZERO
var goal_radius := 1.45
var groq

var active := false
var paused := false
var finished := false
var mode := "idle"  # idle | demo | llm
var run_id := 0
var step := 0
var elapsed := 0.0
var settle_time := 0.0
var status_code := "idle"


func configure(robot_node, world_node) -> void:
	robot = robot_node
	world = world_node
	world.session = self
	package = world.package
	package_id = str(world.meta().get("package_id", ""))
	goal_center = world.goal_center
	goal_radius = world.goal_radius
	max_steps = int(world.max_steps)
	step_changed.emit(0, max_steps)


func reset_scenario() -> void:
	run_id += 1
	if robot != null:
		robot.paused = false
		robot.reset_to(world.robot_start, world.robot_start_yaw)
		robot.set_status(Color("4fd8ff"), 2.4)
	if package != null:
		package.reset_to(world.package_start, world.package_start_yaw)
	if world != null and world.has_method("on_reset"):
		world.on_reset()
	active = false
	paused = false
	finished = false
	mode = "idle"
	step = 0
	elapsed = 0.0
	settle_time = 0.0
	tool_changed.emit("")
	step_changed.emit(0, max_steps)
	set_status("idle", "BEREIT")


func set_paused(p: bool) -> void:
	paused = p
	if robot != null:
		robot.paused = p
	if world != null:
		world.sim_paused = p


func start_demo() -> void:
	reset_scenario()
	mode = "demo"
	active = true
	var id := run_id
	set_status("working", "DEMO LÄUFT")
	add_log("system", "Demo gestartet. Ein festes Skript steuert den Roboter – ohne KI.")
	_demo_loop(id)


func start_llm(api_key: String, model: String, base_url: String) -> void:
	reset_scenario()
	mode = "llm"
	active = true
	var id := run_id
	if groq == null:
		groq = GroqClient.new()
		groq.name = "GroqClient"
		add_child(groq)
	robot.set_status(Color("4fd8ff"), 2.4)
	add_log("system", "KI gestartet. Modell: %s" % model)
	_llm_loop(id, api_key, model, base_url)


func _physics_process(delta: float) -> void:
	if not active or finished or paused:
		return
	elapsed += delta
	if package != null and robot != null and not robot.is_carrying() and _package_in_zone():
		if package.linear_velocity.length() < 0.3 and package.angular_velocity.length() < 1.2:
			settle_time += delta
			if settle_time >= SETTLE_TIME:
				_finish(true, world.success_reason())
				return
		else:
			settle_time = 0.0
	else:
		settle_time = 0.0
	if elapsed > MAX_MISSION_TIME:
		_finish(false, "Zeitlimit erreicht (%d Minuten)." % int(MAX_MISSION_TIME / 60.0))


func _package_in_zone() -> bool:
	if package == null:
		return false
	var p: Vector3 = package.global_position
	return absf(p.x - goal_center.x) <= goal_radius and absf(p.z - goal_center.z) <= goal_radius and p.y < 1.2


func _finish(success: bool, reason: String) -> void:
	if finished:
		return
	finished = true
	active = false
	run_id += 1
	tool_changed.emit("")
	if world != null and world.has_method("on_mission_end"):
		world.on_mission_end(success)
	if robot != null:
		robot.stop_all()
		robot.paused = false
		robot.set_status(Color("5ce08a") if success else Color("ff6b6b"), 2.6)
	set_status("success" if success else "failed", "ERFOLG" if success else "GESCHEITERT")
	add_log("system", ("Mission erfüllt: " if success else "Mission gescheitert: ") + reason)
	mission_finished.emit(success, reason)


func set_status(code: String, text: String) -> void:
	status_code = code
	status_changed.emit(code, text)


func add_log(kind: String, text: String) -> void:
	var entry := {"kind": kind, "text": text, "time": elapsed}
	log_added.emit(entry)
	if kind != "tool":
		print("[%s] %s" % [kind, text])


func _sleep(seconds: float, id: int) -> bool:
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		if id != run_id or finished:
			return false
		if not paused:
			t += get_physics_process_delta_time()
	return true


func _wait_arm(id: int, timeout: float = 5.0) -> bool:
	var t := 0.0
	while not robot.arm_in_position and t < timeout:
		await get_tree().physics_frame
		if id != run_id or finished:
			return false
		if not paused:
			t += get_physics_process_delta_time()
	return robot.arm_in_position


func _cancelled() -> Dictionary:
	return {"ok": false, "message": "Abgebrochen."}


# ---------------------------------------------------------------------------
# Werkzeugausfuehrung
# ---------------------------------------------------------------------------

func execute_tool(tool_name: String, args: Dictionary, id: int) -> Dictionary:
	if id != run_id or finished:
		return _cancelled()
	while paused and id == run_id and not finished:
		await get_tree().physics_frame
	if id != run_id or finished:
		return _cancelled()
	var desc: String = Tools.describe_call(tool_name, args)
	tool_changed.emit(desc)
	set_status("working", "FÜHRT AUS")
	var result: Dictionary
	match tool_name:
		"drive_to":
			result = await _cmd_drive_to(args, id)
		"turn_to":
			result = await _cmd_turn_to(args, id)
		"pick_up":
			result = await _cmd_pick_up(args, id)
		"put_down":
			result = await _cmd_put_down(id)
		"drop":
			result = await _cmd_drop(id)
		"wait":
			result = await _cmd_wait(args, id)
		"finish":
			result = _cmd_finish(args)
		_:
			if world != null and world.tool_names_extra().has(tool_name):
				result = await world.execute_tool(tool_name, args, self, id)
			else:
				result = {"ok": false, "message": "Unbekanntes Werkzeug: %s" % tool_name}
	var ok: bool = bool(result.get("ok", false))
	add_log("result", ("✓ " if ok else "✗ ") + str(result.get("message", "")))
	if id == run_id and not finished:
		tool_changed.emit("")
		if mode == "llm":
			set_status("thinking", "KI DENKT NACH")
		elif mode == "demo":
			set_status("working", "DEMO LÄUFT")
	return result


func _cmd_drive_to(args: Dictionary, id: int) -> Dictionary:
	var x = Tools.to_float(args.get("x"))
	var z = Tools.to_float(args.get("z"))
	if x == null or z == null:
		return {"ok": false, "message": "Ungültige Koordinaten. drive_to braucht die Zahlen x und z (Meter)."}
	var tx: float = x
	var tz: float = z
	if tx < world.drive_min.x or tx > world.drive_max.x or tz < world.drive_min.y or tz > world.drive_max.y:
		return {"ok": false, "message": "Ziel (%.1f, %.1f) liegt außerhalb der Fahrfläche. Erlaubt: x %.1f bis %.1f, z %.1f bis %.1f." % [tx, tz, world.drive_min.x, world.drive_max.x, world.drive_min.y, world.drive_max.y]}
	robot.drive_to_point(Vector3(tx, 0.0, tz))
	var dbg_t := 0.0
	while robot.nav_state == "driving":
		await get_tree().physics_frame
		if id != run_id or finished:
			robot.stop_all()
			return _cancelled()
		if OS.has_environment("LAGERBOT_DEBUG"):
			dbg_t += get_physics_process_delta_time()
			if dbg_t > 0.5:
				dbg_t = 0.0
				var dbp: Vector3 = robot.global_position
				print("[dbg] ziel=(%.1f,%.1f) pos=(%.2f,%.2f) yaw=%.0f v=%.2f state=%s" % [tx, tz, dbp.x, dbp.z, rad_to_deg(robot.global_rotation.y), robot.linear_velocity.length(), robot.nav_state])
	var pos: Vector3 = robot.global_position
	match robot.nav_state:
		"arrived":
			return {"ok": true, "message": "Am Ziel angekommen: x=%.2f, z=%.2f." % [pos.x, pos.z]}
		"blocked":
			robot.stop_all()
			return {"ok": false, "message": "Weg blockiert bei x=%.2f, z=%.2f. Ein Hindernis ist im Weg.%s" % [pos.x, pos.z, world.blocked_hint()]}
		_:
			robot.stop_all()
			return {"ok": false, "message": "Zeitüberschreitung beim Fahren. Aktuelle Position: x=%.2f, z=%.2f." % [pos.x, pos.z]}


func _cmd_turn_to(args: Dictionary, id: int) -> Dictionary:
	var x = Tools.to_float(args.get("x"))
	var z = Tools.to_float(args.get("z"))
	if x == null or z == null:
		return {"ok": false, "message": "Ungültige Koordinaten. turn_to braucht die Zahlen x und z."}
	var tx: float = x
	var tz: float = z
	if tx < world.turn_min.x or tx > world.turn_max.x or tz < world.turn_min.y or tz > world.turn_max.y:
		return {"ok": false, "message": "Der Punkt (%.1f, %.1f) liegt außerhalb der Fahrfläche." % [tx, tz]}
	robot.turn_to_point(Vector3(tx, 0.0, tz))
	while robot.turn_state == "turning":
		await get_tree().physics_frame
		if id != run_id or finished:
			robot.stop_all()
			return _cancelled()
	if robot.turn_state == "done":
		return {"ok": true, "message": "Der Roboter blickt jetzt zu (%.2f, %.2f)." % [tx, tz]}
	robot.stop_all()
	return {"ok": false, "message": "Der Roboter konnte sich nicht rechtzeitig ausrichten."}


func _cmd_pick_up(args: Dictionary, id: int) -> Dictionary:
	var pid := str(args.get("package_id", "")).strip_edges()
	if pid == "":
		return {"ok": false, "message": "package_id fehlt. Die ID des Pakets steht in der Lage."}
	if robot.is_carrying():
		return {"ok": false, "message": "Der Roboter trägt bereits ein Paket. Setze es zuerst mit put_down ab."}
	if pid != package_id:
		return {"ok": false, "message": "Paket „%s“ gibt es nicht. Verfügbar ist nur %s." % [pid, package_id]}
	var pp: Vector3 = package.global_position
	var rp: Vector3 = robot.global_position
	var dist := Vector2(pp.x - rp.x, pp.z - rp.z).length()
	if dist > 1.25:
		return {"ok": false, "message": "Das Paket ist %.2f m entfernt. Fahre auf etwa 0,95 m heran und blicke es an, dann versuche es erneut." % [dist]}
	var reachable: bool = robot.set_arm_target_world(pp)
	if not reachable:
		robot.set_arm_pose("rest")
		return {"ok": false, "message": "Das Paket ist mit dem Arm nicht erreichbar. Fahre auf etwa 0,95 m heran und achte darauf, dass der Roboter zum Paket blickt."}
	var ok_arm: bool = await _wait_arm(id, 5.0)
	if id != run_id or finished:
		return _cancelled()
	if not ok_arm:
		robot.set_arm_pose("rest")
		return {"ok": false, "message": "Der Arm hat das Paket nicht rechtzeitig erreicht."}
	robot.close_gripper()
	if not await _sleep(0.55, id):
		return _cancelled()
	var grabbed: bool = robot.try_grab(package)
	if not grabbed:
		robot.open_gripper()
		robot.set_arm_pose("rest")
		await _sleep(0.25, id)
		return {"ok": false, "message": "Der Greifer hat das Paket nicht gefasst. Prüfe den Abstand (ca. 0,95 m) und die Blickrichtung zum Paket."}
	robot.set_arm_pose("carry")
	var lifted: bool = await _wait_arm(id, 5.0)
	if id != run_id or finished:
		return _cancelled()
	if not lifted:
		return {"ok": false, "message": "Paket gegriffen, aber der Arm konnte es nicht rechtzeitig anheben."}
	return {"ok": true, "message": "Paket %s gegriffen und angehoben. Es wird jetzt etwa 0,9 m vor dem Roboter getragen." % package_id}


func _cmd_put_down(id: int) -> Dictionary:
	if not robot.is_carrying():
		return {"ok": false, "message": "Der Roboter trägt kein Paket. put_down geht nur mit Paket."}
	robot.set_arm_pose("place")
	var ok_arm: bool = await _wait_arm(id, 5.0)
	if id != run_id or finished:
		return _cancelled()
	if not ok_arm:
		return {"ok": false, "message": "Der Arm konnte das Paket nicht rechtzeitig absenken."}
	robot.release_package(false)
	await _sleep(0.45, id)
	robot.set_arm_pose("rest")
	var pp: Vector3 = package.global_position
	return {"ok": true, "message": "Paket abgesetzt bei x=%.2f, z=%.2f. Es fällt noch ein kleines Stück auf den Boden." % [pp.x, pp.z]}


func _cmd_drop(id: int) -> Dictionary:
	if not robot.is_carrying():
		return {"ok": false, "message": "Der Roboter trägt kein Paket. drop geht nur mit Paket."}
	robot.release_package(true)
	await _sleep(0.35, id)
	var pp: Vector3 = package.global_position
	return {"ok": true, "message": "Paket losgelassen bei x=%.2f, z=%.2f. Es fällt mit der Schwerkraft zu Boden." % [pp.x, pp.z]}


func _cmd_wait(args: Dictionary, id: int) -> Dictionary:
	var s = Tools.to_float(args.get("seconds"))
	if s == null:
		return {"ok": false, "message": "wait braucht die Zahl seconds (0 bis 5)."}
	var seconds := clampf(float(s), 0.0, 5.0)
	if not await _sleep(seconds, id):
		return _cancelled()
	return {"ok": true, "message": "%.1f s gewartet." % seconds}


func _cmd_finish(args: Dictionary) -> Dictionary:
	var message := str(args.get("message", "")).strip_edges()
	if message == "":
		message = "Paket ist in der Zielzone."
	var pp: Vector3 = package.global_position
	if _package_in_zone() and not robot.is_carrying() and package.linear_velocity.length() < 0.6:
		_finish(true, "Die KI meldet: " + message)
		return {"ok": true, "message": "Mission erfüllt."}
	var where := "wird noch getragen" if robot.is_carrying() else "liegt bei x=%.2f, z=%.2f" % [pp.x, pp.z]
	return {"ok": false, "message": "Das Ziel ist noch nicht erfüllt: Das Paket %s. Das Missionsziel ist die Zielzone „%s“ von x=%.2f bis %.2f und z=%.2f bis %.2f. Fahre näher heran und setze es dort ab." % [where, str(world.meta().get("goal_label", "Ziel")), goal_center.x - goal_radius, goal_center.x + goal_radius, goal_center.z - goal_radius, goal_center.z + goal_radius]}


# ---------------------------------------------------------------------------
# Demo ohne KI
# ---------------------------------------------------------------------------

func _demo_loop(id: int) -> void:
	if not await _sleep(0.8, id):
		return
	var scripted: Array = world.demo_script()
	for entry in scripted:
		if id != run_id or finished:
			return
		add_log("demo", str(entry.get("say", "")))
		await execute_tool(str(entry.get("tool", "")), entry.get("args", {}), id)
		if id != run_id or finished:
			return
		if not await _sleep(0.35, id):
			return
	if id != run_id or finished:
		return
	if not await _sleep(0.9, id):
		return
	if id == run_id and not finished:
		_cmd_finish({"message": world.success_reason()})
		if not finished:
			_finish(false, "Demo beendet, aber das Paket liegt nicht in der Zielzone.")


# ---------------------------------------------------------------------------
# KI-Schleife (Groq, OpenAI-kompatible Werkzeugaufrufe)
# ---------------------------------------------------------------------------

func _llm_loop(id: int, api_key: String, model: String, base_url: String) -> void:
	var tool_defs: Array = Tools.base_definitions()
	tool_defs.append_array(world.extra_tool_definitions())
	var messages: Array = [{"role": "system", "content": world.system_prompt()}]
	var nudges := 0
	var need_nudge := false
	while id == run_id and not finished:
		step += 1
		if step > max_steps:
			_finish(false, "Zuglimit erreicht (%d Züge)." % max_steps)
			return
		step_changed.emit(step, max_steps)
		var state_text := _build_state_text()
		if need_nudge:
			state_text = "Hinweis: Du hast kein Werkzeug aufgerufen. Rufe jetzt genau ein Werkzeug auf.\n\n" + state_text
			need_nudge = false
		messages.append({"role": "user", "content": state_text})
		set_status("thinking", "KI DENKT NACH")
		tool_changed.emit("")
		var resp: Dictionary = await groq.chat(api_key, base_url, model, messages, tool_defs)
		if id != run_id or finished:
			return
		if not resp.get("ok", false):
			_finish(false, str(resp.get("error", "Unbekannter Fehler bei der KI-Anfrage.")))
			return
		var msg: Dictionary = resp.get("message", {})
		var content := str(msg.get("content", "") if msg.get("content") != null else "").strip_edges()
		var reasoning := str(msg.get("reasoning", "") if msg.get("reasoning") != null else "").strip_edges()
		var tool_calls: Array = []
		if msg.get("tool_calls") is Array:
			tool_calls = msg["tool_calls"]
		if content != "":
			add_log("ai", content)
		elif reasoning != "":
			add_log("ai", "… " + _short(reasoning, 200))
		var assistant_msg := {"role": "assistant", "content": content}
		if tool_calls.size() > 0:
			assistant_msg["tool_calls"] = tool_calls
		messages.append(assistant_msg)
		if tool_calls.is_empty():
			nudges += 1
			if nudges > 2:
				_finish(false, "Die KI hat dreimal hintereinander kein Werkzeug aufgerufen.")
				return
			need_nudge = true
			set_status("thinking", "KI ÜBERLEGT")
			if not await _sleep(0.2, id):
				return
			continue
		nudges = 0
		for tc in tool_calls:
			if id != run_id or finished:
				return
			if not (tc is Dictionary):
				continue
			var tc_id := str(tc.get("id", ""))
			var fn: Dictionary = tc.get("function", {}) if tc.get("function") is Dictionary else {}
			var fname := str(fn.get("name", ""))
			var raw_args = fn.get("arguments", "{}")
			var args: Dictionary = {}
			var arg_error := ""
			if raw_args is Dictionary:
				args = raw_args
			else:
				var parsed = JSON.parse_string(str(raw_args))
				if parsed is Dictionary:
					args = parsed
				else:
					arg_error = "Die Argumente sind kein gültiges JSON-Objekt."
			var result: Dictionary
			if arg_error != "":
				result = {"ok": false, "message": arg_error}
				add_log("result", "✗ " + arg_error)
			elif not Tools.exists(fname, world.tool_names_extra() if world != null else []):
				result = {"ok": false, "message": "Unbekanntes Werkzeug: " + fname}
				add_log("result", "✗ " + str(result.get("message", "")))
			else:
				result = await execute_tool(fname, args, id)
			messages.append({
				"role": "tool",
				"tool_call_id": tc_id,
				"content": JSON.stringify({"ok": bool(result.get("ok", false)), "message": str(result.get("message", ""))}),
			})
			if id != run_id or finished:
				return
		if not await _sleep(0.2, id):
			return


func _build_state_text() -> String:
	var lines: Array[String] = []
	lines.append("LAGE – Zug %d von %d, Zeit %.0f s" % [step, max_steps, elapsed])
	lines.append("Auftrag: " + str(world.meta().get("mission_text", "")))
	var rp: Vector3 = robot.global_position
	var bearing := fposmod(-rad_to_deg(robot.global_rotation.y), 360.0)
	lines.append("Roboter: x=%.2f, z=%.2f; Blickrichtung %.0f° (%s); Tempo %.2f m/s; %s." % [rp.x, rp.z, bearing, _compass_name(bearing), robot.linear_velocity.length(), ("trägt Paket %s" % package_id) if robot.is_carrying() else "trägt nichts"])
	if robot.is_carrying():
		lines.append("Hinweis: Das getragene Paket ist etwa 0,9 m vor dem Roboter (in Blickrichtung). Bei put_down wird es dort abgesetzt.")
	var pp: Vector3 = package.global_position
	var pstate := "wird vom Roboter getragen"
	if not robot.is_carrying():
		pstate = "liegt frei" if package.linear_velocity.length() < 0.3 else "bewegt sich noch"
	var dist_rp := Vector2(pp.x - rp.x, pp.z - rp.z).length()
	lines.append("Paket %s: x=%.2f, z=%.2f, Höhe y=%.2f; Zustand: %s; Entfernung zum Roboter: %.2f m." % [package_id, pp.x, pp.z, pp.y, pstate, dist_rp])
	if not robot.is_carrying():
		if _package_in_zone():
			lines.append("Das Paket liegt IN der Zielzone.")
		elif dist_rp > 1.25:
			lines.append("Hinweis: Fahre auf etwa 0,95 m an das Paket heran und blicke es an, bevor du pick_up aufrufst.")
	var rgoal := Vector2(rp.x - goal_center.x, rp.z - goal_center.z).length()
	var inzone := absf(rp.x - goal_center.x) <= goal_radius and absf(rp.z - goal_center.z) <= goal_radius
	lines.append("Zielzone „%s“: Mittelpunkt x=%.1f, z=%.1f; 3,2 m × 3,2 m; Roboter-Entfernung: %.1f m%s." % [str(world.meta().get("goal_label", "Ziel")), goal_center.x, goal_center.z, rgoal, "; Roboter steht in der Zielzone" if inzone else ""])
	lines.append("Erlaubte Fahrfläche: x %.1f bis %.1f, z %.1f bis %.1f." % [world.drive_min.x, world.drive_max.x, world.drive_min.y, world.drive_max.y])
	var extra: String = world.state_extra(self)
	if extra.strip_edges() != "":
		lines.append(extra.strip_edges())
	return "\n".join(lines)


func _compass_name(bearing: float) -> String:
	var names := ["Norden", "Nordosten", "Osten", "Südosten", "Süden", "Südwesten", "Westen", "Nordwesten"]
	return names[int(round(bearing / 45.0)) % 8]


func _short(text: String, max_len: int) -> String:
	var s := text.replace("\n", " ").strip_edges()
	if s.length() > max_len:
		s = s.substr(0, max_len) + "…"
	return s
