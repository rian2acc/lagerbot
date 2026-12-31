extends Node
## Einstiegspunkt: laedt das gewaehlte Level (Szenario), baut Kamera, Sitzung
## und Oberflaeche und wechselt zwischen Hauptmenue, laufender Mission und Ergebnis.

const LEVEL_SCRIPTS := [
	preload("res://scripts/scenarios/level_warehouse_b.gd"),
	preload("res://scripts/scenarios/level_truck_yard.gd"),
	preload("res://scripts/scenarios/level_cold_store.gd"),
	preload("res://scripts/scenarios/level_night_blackout.gd"),
	preload("res://scripts/scenarios/level_wrong_ramp.gd"),
]
const SpectatorCamera = preload("res://scripts/camera/spectator_camera.gd")
const Menu = preload("res://scripts/ui/menu.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const SessionScript = preload("res://scripts/game/session.gd")
const GroqClient = preload("res://scripts/ai/groq_client.gd")

const SETTINGS_PATH := "user://lagerbot.cfg"

enum AppState { MENU, GAME, ENDED }

var world
var cam
var menu
var hud
var session
var _model_client

var state: int = AppState.MENU
var level_index := 0
var _level_metas: Array = []
var paused := false
var api_base := GroqClient.DEFAULT_BASE_URL
var _last_mode := ""
var _last_key := ""
var _last_model := ""
var _remember := true
var _auto: Dictionary = {}


func _ready() -> void:
	_parse_args()
	_startup_log()
	var env_base := OS.get_environment("LAGERBOT_API_BASE").strip_edges()
	if env_base != "":
		api_base = env_base

	for sc in LEVEL_SCRIPTS:
		_level_metas.append(sc.LEVEL_META)
	level_index = clampi(int(str(_auto.get("level", "1")).to_int()) - 1, 0, LEVEL_SCRIPTS.size() - 1)

	cam = SpectatorCamera.new()
	cam.name = "SpectatorCamera"
	add_child(cam)

	session = SessionScript.new()
	session.name = "Session"
	add_child(session)

	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.bind_session(session)

	menu = Menu.new()
	menu.name = "Menu"
	add_child(menu)
	menu.set_levels(_level_metas, level_index)
	menu.level_changed.connect(_on_level_changed)

	# Menü sofort anzeigen und die 3D-Welt erst im nächsten Frame bauen.
	# So erscheint das Menü auch auf schwachen PCs schnell und der Start ist robust.
	var start_meta: Dictionary = _level_metas[level_index]
	hud.set_mission(str(start_meta.get("mission_header", "")), str(start_meta.get("mission_title", "")), str(start_meta.get("mission_text", "")))
	menu.set_mission(start_meta)
	menu.set_current_level(level_index)

	menu.start_requested.connect(_on_start_requested)
	menu.demo_requested.connect(_on_demo_requested)
	menu.models_requested.connect(_on_models_requested)
	menu.quit_requested.connect(_on_quit)
	hud.resume_requested.connect(_on_resume)
	hud.restart_requested.connect(_on_restart)
	hud.menu_requested.connect(_on_go_menu)
	hud.quit_requested.connect(_on_quit)
	session.log_added.connect(hud.add_log)
	session.status_changed.connect(hud.set_status)
	session.step_changed.connect(hud.set_step)
	session.tool_changed.connect(hud.set_tool)
	session.mission_finished.connect(_on_mission_finished)

	_load_settings()
	_show_menu()
	call_deferred("_load_level_deferred")

	if _auto.has("demo") or _auto.has("selftest"):
		call_deferred("_auto_start_demo")
	elif _auto.has("llm_selftest"):
		call_deferred("_auto_start_llm_selftest")
	elif _auto.has("shots"):
		call_deferred("_auto_shots", str(_auto["shots"]))


func _startup_log() -> void:
	var method := "?"
	var driver := "?"
	if RenderingServer.has_method("get_current_rendering_method"):
		method = str(RenderingServer.call("get_current_rendering_method"))
	if RenderingServer.has_method("get_current_rendering_driver_name"):
		driver = str(RenderingServer.call("get_current_rendering_driver_name"))
	print("[LagerBot] Start: Godot %s | %s | Methode: %s | Treiber: %s | GPU: %s (%s) | Bildschirm: %s" % [
		str(Engine.get_version_info().get("string", "?")), OS.get_name(), method, driver,
		str(RenderingServer.get_video_adapter_name()), str(RenderingServer.get_video_adapter_vendor()),
		str(DisplayServer.screen_get_size()),
	])


func _load_level_deferred() -> void:
	if world == null:
		_load_level(level_index)


func _load_level(index: int) -> void:
	level_index = clampi(index, 0, LEVEL_SCRIPTS.size() - 1)
	if world != null:
		world.queue_free()
		world = null
	var script = LEVEL_SCRIPTS[level_index]
	world = script.new()
	world.name = "Level"
	add_child(world)
	session.configure(world.robot, world)
	cam.setup(world.robot)
	cam.set_cinematic(world.camera_cin)
	cam.set_bounds(world.camera_bounds)
	cam.set_mode(SpectatorCamera.Mode.CINEMATIC)
	hud.set_mission(str(world.meta().get("mission_header", "")), str(world.meta().get("mission_title", "")), str(world.meta().get("mission_text", "")))
	menu.set_mission(world.meta())
	menu.set_current_level(level_index)


func _on_level_changed(index: int) -> void:
	if state != AppState.MENU or index == level_index:
		return
	session.reset_scenario()
	_load_level(index)
	_show_menu()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--demo":
			_auto["demo"] = true
		elif arg == "--selftest":
			_auto["selftest"] = true
		elif arg == "--llm-selftest":
			_auto["llm_selftest"] = true
		elif arg.begins_with("--shots="):
			_auto["shots"] = arg.split("=", true, 1)[1]
		elif arg.begins_with("--api-base="):
			api_base = arg.split("=", true, 1)[1]
		elif arg.begins_with("--api-key="):
			_auto["api_key"] = arg.split("=", true, 1)[1]
		elif arg.begins_with("--model="):
			_auto["model"] = arg.split("=", true, 1)[1]
		elif arg.begins_with("--level="):
			_auto["level"] = arg.split("=", true, 1)[1]


# ---------------------------------------------------------------------------
# Einstellungen
# ---------------------------------------------------------------------------

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	var key := ""
	var model := "openai/gpt-oss-120b"
	var remember := true
	if cfg.load(SETTINGS_PATH) == OK:
		key = str(cfg.get_value("groq", "api_key", ""))
		model = str(cfg.get_value("groq", "model", model))
		remember = bool(cfg.get_value("groq", "remember", true))
	menu.prefill(key, model, remember)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	if _remember and _last_key != "":
		cfg.set_value("groq", "api_key", _last_key)
	else:
		cfg.set_value("groq", "api_key", "")
	cfg.set_value("groq", "model", _last_model)
	cfg.set_value("groq", "remember", _remember)
	cfg.save(SETTINGS_PATH)


# ---------------------------------------------------------------------------
# Zustandswechsel
# ---------------------------------------------------------------------------

func _show_menu() -> void:
	state = AppState.MENU
	paused = false
	session.set_paused(false)
	cam.controls_enabled = false
	cam.set_mode(SpectatorCamera.Mode.CINEMATIC)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.hide_all()
	menu.visible = true
	menu.show_menu()


func _enter_game(mode_label: String) -> void:
	menu.hide_menu()
	state = AppState.GAME
	paused = false
	session.set_paused(false)
	cam.set_mode(SpectatorCamera.Mode.FOLLOW)
	cam.controls_enabled = true
	hud.show_game(mode_label)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_start_requested(api_key: String, model: String, remember: bool) -> void:
	if world == null:
		_load_level(level_index)
	var key := api_key.strip_edges()
	var m := model.strip_edges()
	_remember = remember
	if key == "":
		menu.show_error("Bitte einen API-Schlüssel eingeben. Ohne Schlüssel läuft die Demo ohne KI.")
		return
	if m == "":
		menu.show_error("Bitte einen Modellnamen angeben. Mit „Modelle laden“ holst du die Liste von Groq.")
		return
	_last_mode = "llm"
	_last_key = key
	_last_model = m
	_save_settings()
	_enter_game("KI  ·  " + m)
	session.start_llm(_last_key, _last_model, api_base)


func _on_demo_requested() -> void:
	if world == null:
		_load_level(level_index)
	_last_mode = "demo"
	_enter_game("DEMO OHNE KI")
	session.start_demo()


func _on_models_requested(api_key: String) -> void:
	var key := api_key.strip_edges()
	if key == "":
		menu.set_models_status("Bitte zuerst den API-Schlüssel eingeben.", true)
		return
	menu.set_models_status("Lade Modelle von Groq …", false)
	if _model_client == null:
		_model_client = GroqClient.new()
		_model_client.name = "ModelClient"
		add_child(_model_client)
	var res: Dictionary = await _model_client.list_models(key, api_base)
	if not menu.visible:
		return
	if res.get("ok", false):
		var models: Array = res.get("models", [])
		menu.set_models(models)
		menu.set_models_status("%d Modelle geladen. Wähle eines aus der Liste." % models.size(), false)
	else:
		menu.set_models_status(str(res.get("error", "Modelle konnten nicht geladen werden.")), true)


func _on_mission_finished(success: bool, reason: String) -> void:
	if state == AppState.MENU:
		return
	state = AppState.ENDED
	cam.controls_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var mode_text := ("KI  ·  " + _last_model) if _last_mode == "llm" else "Demo ohne KI"
	hud.set_status("success" if success else "failed", "ERFOLG" if success else "GESCHEITERT")
	hud.show_end(success, reason, session.step, session.elapsed, mode_text)
	if _auto.has("selftest") or _auto.has("llm_selftest"):
		print("SELFTEST RESULT: %s | %s" % ["PASS" if success else "FAIL", reason])
		get_tree().quit(0 if success else 1)


func _set_paused(p: bool) -> void:
	if state != AppState.GAME:
		return
	paused = p
	session.set_paused(p)
	cam.controls_enabled = not p
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED
	hud.show_pause(p)


func _on_resume() -> void:
	_set_paused(false)


func _on_restart() -> void:
	if _last_mode == "llm" and _last_key != "":
		_enter_game("KI  ·  " + _last_model)
		session.start_llm(_last_key, _last_model, api_base)
	else:
		_on_demo_requested()


func _on_go_menu() -> void:
	session.reset_scenario()
	_show_menu()
	_load_settings()


func _on_quit() -> void:
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if state == AppState.GAME:
				_set_paused(not paused)
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F11:
			var w := get_window()
			if w.mode == Window.MODE_FULLSCREEN:
				w.mode = Window.MODE_WINDOWED
			else:
				w.mode = Window.MODE_FULLSCREEN


# ---------------------------------------------------------------------------
# Automatische Test- und Screenshot-Modi
# ---------------------------------------------------------------------------

func _start_selftest_guard() -> void:
	var timer := get_tree().create_timer(150.0)
	timer.timeout.connect(func():
		print("SELFTEST RESULT: FAIL | Zeitüberschreitung")
		get_tree().quit(1))


func _auto_start_demo() -> void:
	if _auto.has("selftest"):
		_start_selftest_guard()
	_on_demo_requested()


func _auto_start_llm_selftest() -> void:
	_start_selftest_guard()
	_on_start_requested(str(_auto.get("api_key", "test")), str(_auto.get("model", "mock")), false)


func _wait_real(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _wait_until(pred: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if pred.call():
			return true
		await get_tree().create_timer(0.12).timeout
		t += 0.12
	return false


func _save_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[shot] keine Bilddaten für ", path)
		return
	var err := img.save_png(path)
	print("[shot] %s -> %s" % [path, error_string(err)])


func _auto_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await _wait_real(4.0)
	await _save_shot(dir + "/01_menu.png")
	_on_demo_requested()
	await _wait_real(2.0)
	await _save_shot(dir + "/02_start.png")
	await _wait_until(func(): return world.shot_check("pick"), 240.0)
	await _wait_real(0.8)
	await _save_shot(dir + "/03_pick.png")
	await _wait_until(func(): return world.shot_check("near_goal"), 240.0)
	await _wait_real(0.3)
	await _save_shot(dir + "/04_goal.png")
	await _wait_until(func(): return session.finished, 240.0)
	await _wait_real(1.5)
	await _save_shot(dir + "/05_end.png")
	get_tree().quit(0)
