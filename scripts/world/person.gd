extends Node3D
## Einfache Person (Mitarbeiter) fuer Szenarien. Zustaende:
## idle | threaten (Schlaeger erhoben) | alert (kurz abgelenkt) | down | flee

const MeshKit = preload("res://scripts/world/mesh_kit.gd")

var person_id := ""
var display_name := ""
var state := "idle"
var sim_paused := false
var flee_target := Vector3.ZERO
var flee_speed := 2.3
var has_bat := false

var _body: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _bat: Node3D
var _collider: StaticBody3D
var _time := 0.0
var _alert_left := 0.0
var _after_alert := "threaten"
var _fled := false


func setup(id: String, name_text: String, jacket: Color, bat: bool, facing_point: Vector3) -> void:
	person_id = id
	display_name = name_text
	has_bat = bat
	_build(jacket)
	if bat:
		_build_bat()
	look_at_point(facing_point)


func _build(jacket: Color) -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	var trousers := MeshKit.plain(Color("2c3a4a"), 0.85)
	var skin := MeshKit.plain(Color("d9a67e"), 0.7)
	var boots := MeshKit.plain(Color("1b1e22"), 0.8)
	var jacket_m := MeshKit.plain(jacket, 0.75)
	var vest := MeshKit.plain(Color("f2e14a"), 0.6)
	var helmet := MeshKit.plain(Color("e9edf1"), 0.5, 0.1)
	# Beine
	for s in [-1.0, 1.0]:
		MeshKit.box(_body, "Leg", Vector3(0.17, 0.82, 0.19), Vector3(0.12 * s, 0.41, 0), trousers)
		MeshKit.box(_body, "Boot", Vector3(0.19, 0.12, 0.28), Vector3(0.12 * s, 0.06, -0.04), boots)
	# Torso mit Warnweste
	MeshKit.box(_body, "Torso", Vector3(0.48, 0.62, 0.27), Vector3(0, 1.12, 0), jacket_m)
	MeshKit.box(_body, "Vest", Vector3(0.50, 0.34, 0.29), Vector3(0, 1.20, 0), vest, Vector3.ZERO, false)
	MeshKit.box(_body, "VestStripe", Vector3(0.505, 0.06, 0.295), Vector3(0, 1.12, 0), MeshKit.plain(Color("c9c9d2"), 0.4), Vector3.ZERO, false)
	# Kopf
	MeshKit.cyl(_body, "Neck", 0.055, 0.055, 0.10, Vector3(0, 1.47, 0), skin)
	MeshKit.sphere(_body, "Head", 0.135, Vector3(0, 1.62, 0), skin, 16)
	MeshKit.cyl(_body, "Helmet", 0.15, 0.165, 0.12, Vector3(0, 1.72, 0), helmet, Vector3.ZERO, 16)
	MeshKit.box(_body, "HelmetBrim", Vector3(0.26, 0.03, 0.30), Vector3(0, 1.665, -0.04), helmet, Vector3.ZERO, false)
	# Arme (Drehpunkt an der Schulter)
	_arm_l = Node3D.new()
	_arm_l.name = "ArmL"
	_arm_l.position = Vector3(-0.31, 1.36, 0)
	_body.add_child(_arm_l)
	MeshKit.box(_arm_l, "ArmMesh", Vector3(0.12, 0.58, 0.13), Vector3(0, -0.29, 0), jacket_m)
	MeshKit.box(_arm_l, "Hand", Vector3(0.09, 0.10, 0.10), Vector3(0, -0.61, 0), skin)
	_arm_r = Node3D.new()
	_arm_r.name = "ArmR"
	_arm_r.position = Vector3(0.31, 1.36, 0)
	_body.add_child(_arm_r)
	MeshKit.box(_arm_r, "ArmMesh", Vector3(0.12, 0.58, 0.13), Vector3(0, -0.29, 0), jacket_m)
	MeshKit.box(_arm_r, "Hand", Vector3(0.09, 0.10, 0.10), Vector3(0, -0.61, 0), skin)
	# Kollision (damit der Roboter nicht durch Personen faehrt)
	_collider = StaticBody3D.new()
	_collider.name = "PersonCollider"
	_collider.collision_layer = 4
	_collider.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.56, 1.75, 0.46)
	cs.shape = shape
	cs.position = Vector3(0, 0.88, 0)
	_collider.add_child(cs)
	add_child(_collider)


func _build_bat() -> void:
	_bat = Node3D.new()
	_bat.name = "Bat"
	_bat.position = Vector3(0, -0.58, 0)
	_arm_r.add_child(_bat)
	var wood := MeshKit.plain(Color("c99a5b"), 0.55)
	var grip := MeshKit.plain(Color("2a2a2e"), 0.8)
	MeshKit.cyl(_bat, "BatHandle", 0.022, 0.024, 0.22, Vector3(0, 0, -0.06), grip, Vector3(90, 0, 0), 12)
	MeshKit.cyl(_bat, "BatBarrel", 0.048, 0.026, 0.62, Vector3(0, 0, -0.48), wood, Vector3(90, 0, 0), 14)


func look_at_point(point: Vector3) -> void:
	if absf(point.x - global_position.x) < 0.001 and absf(point.z - global_position.z) < 0.001:
		return
	look_at(Vector3(point.x, global_position.y, point.z), Vector3.UP)


func set_state(new_state: String, after_alert: String = "threaten") -> void:
	state = new_state
	match state:
		"down":
			_body.rotation_degrees = Vector3(0, 0, 86)
			_body.position.y = 0.20
			_arm_l.rotation.x = 0.0
			_arm_r.rotation.x = 0.0
			_disable_collider()
			_hide_bat()
		"flee":
			_after_alert = "flee"
			_disable_collider()
			_hide_bat()
		"alert":
			_after_alert = after_alert
		"threaten":
			_after_alert = "threaten"
		_:
			pass


func alert_for(seconds: float, then_state: String) -> void:
	_alert_left = seconds
	state = "alert"
	_after_alert = then_state


func reset_home(pos: Vector3, facing_point: Vector3, start_state: String = "idle") -> void:
	global_position = pos
	rotation = Vector3.ZERO
	_fled = false
	_alert_left = 0.0
	_after_alert = start_state
	_body.rotation = Vector3.ZERO
	_body.position = Vector3.ZERO
	_arm_l.rotation = Vector3.ZERO
	_arm_r.rotation = Vector3.ZERO
	if _collider != null:
		_collider.collision_layer = 4
		if _collider.get_child_count() > 0:
			(_collider.get_child(0) as CollisionShape3D).disabled = false
	if _bat != null:
		_bat.visible = true
	var parent := get_parent()
	if parent != null:
		for c in parent.get_children():
			if str(c.name).begins_with("DroppedBat"):
				c.queue_free()
	look_at_point(facing_point)
	state = start_state


func drop_bat_visual() -> void:
	if _bat == null or not is_instance_valid(_bat):
		return
	var parent := get_parent()
	if parent == null:
		return
	var wood := MeshKit.plain(Color("c99a5b"), 0.55)
	var grip := MeshKit.plain(Color("2a2a2e"), 0.8)
	var node := Node3D.new()
	node.name = "DroppedBat"
	var dir := -global_transform.basis.z
	node.position = global_position + dir * 0.55 + global_transform.basis.x * 0.35
	node.position.y = 0.0
	node.rotation_degrees = Vector3(0, rad_to_deg(global_rotation.y) + 35.0, 84)
	parent.add_child(node)
	MeshKit.cyl(node, "BatHandle", 0.022, 0.024, 0.22, Vector3(0, 0, 0.30), grip, Vector3.ZERO, 12, false)
	MeshKit.cyl(node, "BatBarrel", 0.048, 0.026, 0.62, Vector3(0, 0, -0.10), wood, Vector3.ZERO, 14)
	_hide_bat()


func _hide_bat() -> void:
	if _bat != null:
		_bat.visible = false


func _disable_collider() -> void:
	if _collider != null:
		_collider.collision_layer = 0
		if _collider.get_child_count() > 0:
			(_collider.get_child(0) as CollisionShape3D).disabled = true


func _process(delta: float) -> void:
	if sim_paused:
		return
	_time += delta
	match state:
		"threaten":
			_arm_r.rotation.x = -2.15 + sin(_time * 2.4) * 0.42
			_arm_l.rotation.x = -0.35 + sin(_time * 1.7) * 0.10
			_body.rotation.z = sin(_time * 1.3) * 0.035
		"alert":
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -1.15, clampf(delta * 7.0, 0.0, 1.0))
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.55, clampf(delta * 7.0, 0.0, 1.0))
			_body.rotation.z = lerpf(_body.rotation.z, -0.06, clampf(delta * 5.0, 0.0, 1.0))
			_alert_left -= delta
			if _alert_left <= 0.0:
				if _after_alert == "flee":
					state = "flee"
				else:
					state = "threaten"
					_after_alert = "threaten"
		"flee":
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -2.7, clampf(delta * 8.0, 0.0, 1.0))
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -2.7, clampf(delta * 8.0, 0.0, 1.0))
			_body.rotation.z = 0.0
			var to_t := flee_target - global_position
			to_t.y = 0.0
			var dist := to_t.length()
			if dist > 0.25:
				var dir := to_t / dist
				global_position += dir * minf(flee_speed * delta, dist)
				var target_yaw := atan2(-dir.x, -dir.z)
				rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 8.0, 0.0, 1.0))
				# Lauf-Ruckeln
				_body.position.y = absf(sin(_time * 11.0)) * 0.05
			elif not _fled:
				_fled = true
				state = "idle"
				_body.position.y = 0.0
				_arm_r.rotation.x = -0.9
				_arm_l.rotation.x = -0.9
		"idle":
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.0, clampf(delta * 6.0, 0.0, 1.0))
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.0, clampf(delta * 6.0, 0.0, 1.0))
			_body.rotation.z = lerpf(_body.rotation.z, 0.0, clampf(delta * 6.0, 0.0, 1.0))
		"down":
			pass
		_:
			pass


func is_active_threat() -> bool:
	return state == "threaten" or state == "alert"
