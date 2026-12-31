extends RigidBody3D
## Lagerroboter R7: physikalisches Fahrwerk, Knickarm mit Umkehrkinematik,
## Zweibacken-Greifer und Paket-Handling. Die KI steuert ihn ueber einfache Ziele.

const MeshKit = preload("res://scripts/world/mesh_kit.gd")

# --- Mechanik ---
const L1 := 0.82
const L2 := 0.72
const SHOULDER_Y := 1.00
const SHOULDER_Z := -0.10
const TOOL_LEN := 0.28
const ARM_SPEED := 1.9
const REST_TARGET := Vector3(0.0, 0.95, -0.45)
const CARRY_TARGET := Vector3(0.0, 0.55, -0.85)
const PLACE_TARGET := Vector3(0.0, 0.22, -0.88)

# --- Fahrdynamik ---
const MAX_SPEED := 1.9
const NAV_TOLERANCE := 0.22
const NAV_TIMEOUT := 32.0
const TURN_TIMEOUT := 8.0
const INERTIA_Y := 30.0

# --- Zustand ---
var nav_state := "idle"  # idle | driving | arrived | blocked | timeout
var nav_target := Vector3.ZERO
var nav_elapsed := 0.0
var _stuck_time := 0.0

var turn_state := "idle"  # idle | turning | done | timeout
var turn_point := Vector3.ZERO
var turn_elapsed := 0.0

var paused := false
var arm_mode := "pose"
var arm_pose_name := "rest"
var arm_in_position := true
var arm_reachable := true
var carried_package: RigidBody3D = null
var gripper_closed := false

var _ang := {"yaw": 0.0, "sh": 0.0, "el": 0.0, "wr": 0.0}
var _tgt := {"yaw": 0.0, "sh": 0.0, "el": 0.0, "wr": 0.0}
var _grip := 1.0
var _grip_target := 1.0

var _wheels: Array[Node3D] = []
var _arm_yaw: Node3D
var _arm_shoulder: Node3D
var _arm_elbow: Node3D
var _arm_wrist: Node3D
var _finger_l: MeshInstance3D
var _finger_r: MeshInstance3D
var _grip_point: Node3D
var _status_mat: StandardMaterial3D

# Optionale Waffe (nur in Leveln, die sie einschalten)
var weapon_enabled := false
var _weapon_root: Node3D
var _weapon_muzzle: Node3D
var _beam_root: Node3D
var _beam_mesh: MeshInstance3D
var _beam_time := 0.0


func _ready() -> void:
	mass = 180.0
	collision_layer = 1
	collision_mask = 1 | 2 | 4
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.2, 0)
	angular_damp = 2.5
	linear_damp = 0.1
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0
	pm.bounce = 0.0
	physics_material_override = pm
	_build_collider()
	_build_visuals()
	_apply_arm_visuals()
	_apply_gripper_visuals()
	set_status(Color("4fd8ff"), 2.4)


func _process(delta: float) -> void:
	if _beam_time > 0.0:
		_beam_time -= delta
		if _beam_time <= 0.0 and _beam_mesh != null:
			_beam_mesh.visible = false


func set_weapon_enabled(enabled: bool) -> void:
	weapon_enabled = enabled
	if enabled and _weapon_root == null:
		_build_weapon()
	if _weapon_root != null:
		_weapon_root.visible = enabled


func _build_weapon() -> void:
	var dark := MeshKit.plain(Color("232930"), 0.5, 0.5)
	var steel := MeshKit.plain(Color("8a949e"), 0.3, 0.75)
	var red := MeshKit.plain(Color("b3261e"), 0.45, 0.2)
	var glow := MeshKit.emissive(Color("ff5a3c"), 1.8)
	_weapon_root = Node3D.new()
	_weapon_root.name = "Weapon"
	add_child(_weapon_root)
	# Sockel rechts hinten auf dem Deck
	MeshKit.cyl(_weapon_root, "GunBase", 0.10, 0.12, 0.10, Vector3(0.30, 0.70, 0.22), dark)
	MeshKit.box(_weapon_root, "GunHousing", Vector3(0.15, 0.16, 0.44), Vector3(0.30, 0.83, 0.16), dark)
	MeshKit.box(_weapon_root, "GunStripe", Vector3(0.156, 0.035, 0.30), Vector3(0.30, 0.86, 0.16), red, Vector3.ZERO, false)
	MeshKit.cyl(_weapon_root, "GunBarrel", 0.032, 0.032, 0.46, Vector3(0.30, 0.85, -0.26), steel, Vector3(90, 0, 0), 16)
	MeshKit.cyl(_weapon_root, "GunTip", 0.045, 0.045, 0.07, Vector3(0.30, 0.85, -0.50), dark, Vector3(90, 0, 0), 16)
	MeshKit.box(_weapon_root, "GunLamp", Vector3(0.03, 0.03, 0.06), Vector3(0.30, 0.92, 0.34), glow, Vector3.ZERO, false)
	_weapon_muzzle = Node3D.new()
	_weapon_muzzle.name = "Muzzle"
	_weapon_muzzle.position = Vector3(0.30, 0.85, -0.54)
	_weapon_root.add_child(_weapon_muzzle)
	# Leuchtspur fuer den Schuss
	_beam_root = Node3D.new()
	_beam_root.name = "BeamRoot"
	add_child(_beam_root)
	_beam_mesh = MeshInstance3D.new()
	_beam_mesh.name = "Beam"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.04, 0.04, 1.0)
	bm.material = MeshKit.emissive(Color("ffd27a"), 4.0)
	_beam_mesh.mesh = bm
	_beam_mesh.visible = false
	_beam_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_root.add_child(_beam_mesh)


func fire_at(world_point: Vector3) -> void:
	if _weapon_muzzle == null:
		set_weapon_enabled(true)
	var start := _weapon_muzzle.global_position
	var target := world_point
	var dir := target - start
	if dir.length() < 0.2:
		return
	var dist := dir.length()
	var up := Vector3.UP
	if absf(dir.normalized().dot(up)) > 0.98:
		up = Vector3.RIGHT
	_beam_root.global_transform = Transform3D(Basis.looking_at(dir.normalized(), up), start)
	_beam_mesh.position = Vector3(0, 0, -dist * 0.5)
	_beam_mesh.scale = Vector3(1, 1, dist)
	_beam_mesh.visible = true
	_beam_time = 0.14


func _build_collider() -> void:
	var cs := CollisionShape3D.new()
	cs.name = "Collider"
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.0, 0.74, 1.12)
	cs.shape = shape
	cs.position = Vector3(0, 0.37, 0)
	add_child(cs)


func _build_visuals() -> void:
	var graphite := MeshKit.plain(Color("1b2129"), 0.55, 0.35)
	var amber := MeshKit.plain(Color("f2a21c"), 0.36, 0.25)
	var light := MeshKit.plain(Color("d6dbe0"), 0.42, 0.25)
	var steel := MeshKit.plain(Color("9aa3ad"), 0.3, 0.75)
	var rubber := MeshKit.plain(Color("0d1013"), 0.95, 0.0)
	var dark := MeshKit.plain(Color("2a3139"), 0.6, 0.3)

	_status_mat = StandardMaterial3D.new()
	_status_mat.roughness = 0.3

	# Fahrgestell
	MeshKit.box(self, "Skirt", Vector3(0.84, 0.16, 1.06), Vector3(0, 0.245, 0), graphite)
	MeshKit.box(self, "Body", Vector3(0.80, 0.30, 1.00), Vector3(0, 0.46, 0), amber)
	MeshKit.box(self, "Deck", Vector3(0.86, 0.05, 1.08), Vector3(0, 0.635, 0), graphite)
	MeshKit.box(self, "BumperFront", Vector3(0.78, 0.11, 0.08), Vector3(0, 0.25, -0.555), dark)
	MeshKit.box(self, "BumperRear", Vector3(0.78, 0.11, 0.08), Vector3(0, 0.25, 0.555), dark)

	# Statusleisten
	MeshKit.box(self, "LedLeft", Vector3(0.02, 0.045, 0.62), Vector3(-0.408, 0.545, -0.05), _status_mat, Vector3.ZERO, false)
	MeshKit.box(self, "LedRight", Vector3(0.02, 0.045, 0.62), Vector3(0.408, 0.545, -0.05), _status_mat, Vector3.ZERO, false)
	MeshKit.box(self, "LedFront", Vector3(0.42, 0.035, 0.02), Vector3(0, 0.575, -0.503), _status_mat, Vector3.ZERO, false)

	# Beschriftung
	MeshKit.label(self, "SideLabelL", "R7", Vector3(-0.403, 0.43, 0.30), 0.0042, 48, Color("181d24"), Vector3(0, -90, 0))
	MeshKit.label(self, "SideLabelR", "R7", Vector3(0.403, 0.43, 0.30), 0.0042, 48, Color("181d24"), Vector3(0, 90, 0))

	# Sensorsaeule vorne
	MeshKit.cyl(self, "SensorBase", 0.085, 0.095, 0.10, Vector3(0, 0.70, -0.38), graphite)
	MeshKit.cyl(self, "SensorTop", 0.07, 0.07, 0.05, Vector3(0, 0.775, -0.38), dark)
	MeshKit.cyl(self, "SensorBand", 0.089, 0.089, 0.022, Vector3(0, 0.725, -0.38), _status_mat, Vector3.ZERO, 20, false)

	# Raeder
	var wheel_pos: Array[Vector3] = [
		Vector3(-0.455, 0.17, -0.36), Vector3(0.455, 0.17, -0.36),
		Vector3(-0.455, 0.17, 0.36), Vector3(0.455, 0.17, 0.36),
	]
	for i in wheel_pos.size():
		var pivot := Node3D.new()
		pivot.name = "Wheel%d" % i
		pivot.position = wheel_pos[i]
		add_child(pivot)
		MeshKit.cyl(pivot, "Tire", 0.17, 0.17, 0.13, Vector3.ZERO, rubber, Vector3(0, 0, 90), 24)
		MeshKit.cyl(pivot, "Hub", 0.08, 0.08, 0.136, Vector3.ZERO, steel, Vector3(0, 0, 90), 12)
		_wheels.append(pivot)

	# Roboterarm
	MeshKit.cyl(self, "ArmPedestal", 0.20, 0.23, 0.10, Vector3(0, 0.705, -0.10), graphite, Vector3.ZERO, 24)
	_arm_yaw = Node3D.new()
	_arm_yaw.name = "ArmYaw"
	_arm_yaw.position = Vector3(0, 0.80, -0.10)
	add_child(_arm_yaw)
	MeshKit.cyl(_arm_yaw, "Turret", 0.165, 0.185, 0.15, Vector3(0, 0.04, 0), graphite)
	MeshKit.cyl(_arm_yaw, "TurretRing", 0.175, 0.175, 0.03, Vector3(0, 0.115, 0), amber, Vector3.ZERO, 24, false)
	MeshKit.cyl(_arm_yaw, "ShoulderJoint", 0.115, 0.115, 0.26, Vector3(0, 0.20, 0), graphite, Vector3(0, 0, 90))

	_arm_shoulder = Node3D.new()
	_arm_shoulder.name = "ArmShoulder"
	_arm_shoulder.position = Vector3(0, 0.20, 0)
	_arm_yaw.add_child(_arm_shoulder)
	MeshKit.cyl(_arm_shoulder, "ShoulderCap", 0.095, 0.095, 0.29, Vector3.ZERO, steel, Vector3(0, 0, 90))
	MeshKit.box(_arm_shoulder, "UpperArm", Vector3(0.13, 0.15, 0.74), Vector3(0, 0, -0.42), light)
	MeshKit.box(_arm_shoulder, "UpperStripe", Vector3(0.136, 0.045, 0.52), Vector3(0, 0.045, -0.43), amber, Vector3.ZERO, false)

	_arm_elbow = Node3D.new()
	_arm_elbow.name = "ArmElbow"
	_arm_elbow.position = Vector3(0, 0, -L1)
	_arm_shoulder.add_child(_arm_elbow)
	MeshKit.cyl(_arm_elbow, "ElbowJoint", 0.10, 0.10, 0.22, Vector3.ZERO, graphite, Vector3(0, 0, 90))
	MeshKit.cyl(_arm_elbow, "ElbowCap", 0.075, 0.075, 0.24, Vector3.ZERO, steel, Vector3(0, 0, 90))
	MeshKit.box(_arm_elbow, "Forearm", Vector3(0.11, 0.12, 0.64), Vector3(0, 0, -0.36), light)
	MeshKit.box(_arm_elbow, "ForeStripe", Vector3(0.116, 0.035, 0.44), Vector3(0, -0.035, -0.37), amber, Vector3.ZERO, false)

	_arm_wrist = Node3D.new()
	_arm_wrist.name = "ArmWrist"
	_arm_wrist.position = Vector3(0, 0, -L2)
	_arm_elbow.add_child(_arm_wrist)
	MeshKit.cyl(_arm_wrist, "WristJoint", 0.076, 0.076, 0.19, Vector3.ZERO, graphite, Vector3(0, 0, 90))
	MeshKit.box(_arm_wrist, "Palm", Vector3(0.36, 0.09, 0.08), Vector3(0, 0, -0.02), graphite)
	MeshKit.box(_arm_wrist, "PalmPlate", Vector3(0.26, 0.095, 0.03), Vector3(0, 0, 0.012), amber, Vector3.ZERO, false)

	_finger_l = MeshKit.box(_arm_wrist, "FingerL", Vector3(0.035, 0.15, 0.28), Vector3(-0.335, 0, -0.20), graphite)
	_finger_r = MeshKit.box(_arm_wrist, "FingerR", Vector3(0.035, 0.15, 0.28), Vector3(0.335, 0, -0.20), graphite)
	MeshKit.box(_finger_l, "PadL", Vector3(0.012, 0.14, 0.22), Vector3(0.021, 0, 0.0), rubber, Vector3.ZERO, false)
	MeshKit.box(_finger_r, "PadR", Vector3(0.012, 0.14, 0.22), Vector3(-0.021, 0, 0.0), rubber, Vector3.ZERO, false)

	_grip_point = Node3D.new()
	_grip_point.name = "GripPoint"
	_grip_point.position = Vector3(0, 0, -TOOL_LEN)
	_arm_wrist.add_child(_grip_point)


# ---------------------------------------------------------------------------
# Oeffentliche Steuerung
# ---------------------------------------------------------------------------

func set_status(color: Color, energy: float = 2.4) -> void:
	if _status_mat == null:
		return
	_status_mat.albedo_color = color.darkened(0.4)
	_status_mat.emission_enabled = true
	_status_mat.emission = color
	_status_mat.emission_energy_multiplier = energy


func drive_to_point(point: Vector3) -> void:
	nav_target = Vector3(point.x, 0.0, point.z)
	nav_state = "driving"
	nav_elapsed = 0.0
	_stuck_time = 0.0
	turn_state = "idle"
	sleeping = false


func turn_to_point(point: Vector3) -> void:
	turn_point = Vector3(point.x, 0.0, point.z)
	turn_state = "turning"
	turn_elapsed = 0.0
	nav_state = "idle"
	sleeping = false


func stop_all() -> void:
	nav_state = "idle"
	turn_state = "idle"


func reset_to(pos: Vector3, yaw: float) -> void:
	nav_state = "idle"
	turn_state = "idle"
	nav_elapsed = 0.0
	turn_elapsed = 0.0
	_stuck_time = 0.0
	paused = false
	carried_package = null
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
	arm_mode = "pose"
	arm_pose_name = "rest"
	arm_reachable = true
	gripper_closed = false
	_grip = 1.0
	_grip_target = 1.0
	_solve_ik(REST_TARGET)
	for k in _ang.keys():
		_ang[k] = _tgt[k]
	arm_in_position = true
	_apply_arm_visuals()
	_apply_gripper_visuals()
	for w in _wheels:
		w.rotation.x = 0.0


func set_arm_target_world(world_point: Vector3) -> bool:
	arm_mode = "target"
	arm_pose_name = "target"
	var local := to_local(world_point)
	arm_reachable = _solve_ik(local)
	arm_in_position = false
	return arm_reachable


func set_arm_pose(pose_name: String) -> void:
	arm_mode = "pose"
	arm_pose_name = pose_name
	var target: Vector3 = REST_TARGET
	match pose_name:
		"carry":
			target = CARRY_TARGET
		"place":
			target = PLACE_TARGET
		_:
			target = REST_TARGET
	arm_reachable = _solve_ik(target)
	arm_in_position = false


func close_gripper() -> void:
	gripper_closed = true
	_grip_target = 0.0


func open_gripper() -> void:
	gripper_closed = false
	_grip_target = 1.0


func try_grab(pkg: RigidBody3D) -> bool:
	if pkg == null or carried_package != null:
		return false
	if not is_instance_valid(pkg):
		return false
	var gp := _grip_point.global_position
	if gp.distance_to(pkg.global_position) > 0.17:
		return false
	carried_package = pkg
	pkg.freeze = true
	pkg.linear_velocity = Vector3.ZERO
	pkg.angular_velocity = Vector3.ZERO
	_update_carried()
	return true


func release_package(keep_velocity: bool = false) -> void:
	if carried_package == null or not is_instance_valid(carried_package):
		carried_package = null
		open_gripper()
		return
	var pkg := carried_package
	var vel := linear_velocity if keep_velocity else Vector3.ZERO
	pkg.freeze = false
	pkg.linear_velocity = Vector3(vel.x, 0.0, vel.z)
	pkg.angular_velocity = Vector3.ZERO
	carried_package = null
	open_gripper()


func is_carrying() -> bool:
	return carried_package != null and is_instance_valid(carried_package)


# ---------------------------------------------------------------------------
# Physik-Schritt
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if paused:
		_brake()
		return
	if nav_state == "driving":
		_drive_step(delta)
	elif turn_state == "turning":
		_turn_step(delta)
	else:
		_brake()
	_update_arm(delta)
	_update_gripper(delta)
	_update_carried()
	_update_wheels(delta)


func _flat_forward() -> Vector3:
	var f := -global_transform.basis.z
	f.y = 0.0
	if f.length() < 0.001:
		return Vector3.FORWARD
	return f.normalized()


func _brake() -> void:
	var hv := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	if hv.length() > 0.01:
		var bf := -hv * 1100.0
		if bf.length() > 700.0:
			bf = bf.normalized() * 700.0
		apply_central_force(bf)
	if absf(angular_velocity.y) > 0.01:
		apply_torque(Vector3(0, -angular_velocity.y * INERTIA_Y * 4.0, 0))


func _drive_step(delta: float) -> void:
	nav_elapsed += delta
	var to_target := nav_target - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	if dist < NAV_TOLERANCE:
		nav_state = "arrived"
		_stuck_time = 0.0
		_brake()
		return
	var fwd := _flat_forward()
	var desired_dir := to_target / dist
	var ang_err := fwd.signed_angle_to(desired_dir, Vector3.UP)

	var desired_speed := MAX_SPEED
	if dist < 4.0:
		desired_speed = clampf(dist * 0.85, 0.18, MAX_SPEED)
	desired_speed *= clampf(1.0 - absf(ang_err) / 1.5, 0.05, 1.0)
	var v_fwd := linear_velocity.dot(fwd)
	# Quergriff: seitliche Drift wie bei rollenden Raedern wegbremsen
	var lateral := Vector3(linear_velocity.x - fwd.x * v_fwd, 0.0, linear_velocity.z - fwd.z * v_fwd)
	if lateral.length() > 0.01:
		var lat_force := -lateral * 850.0
		if lat_force.length() > 850.0:
			lat_force = lat_force.normalized() * 850.0
		apply_central_force(lat_force)
	var accel_force := clampf((desired_speed - v_fwd) * 420.0, -700.0, 520.0)
	apply_central_force(fwd * accel_force)

	var ang_vel := angular_velocity.y
	var steer_torque := clampf((ang_err * 6.0 - ang_vel * 3.4) * INERTIA_Y, -280.0, 280.0)
	apply_torque(Vector3.UP * steer_torque)

	if absf(ang_err) < 0.35 and v_fwd < 0.10 and desired_speed > 0.25:
		_stuck_time += delta
		if _stuck_time > 1.4:
			nav_state = "blocked"
			_brake()
			return
	else:
		_stuck_time = maxf(0.0, _stuck_time - delta * 0.5)

	if nav_elapsed > NAV_TIMEOUT:
		nav_state = "timeout"
		_brake()


func _turn_step(delta: float) -> void:
	turn_elapsed += delta
	var to_point := turn_point - global_position
	to_point.y = 0.0
	if to_point.length() < 0.05:
		turn_state = "done"
		_brake()
		return
	var fwd := _flat_forward()
	var desired_dir := to_point.normalized()
	var ang_err := fwd.signed_angle_to(desired_dir, Vector3.UP)
	if absf(ang_err) < 0.045 and absf(angular_velocity.y) < 0.35:
		turn_state = "done"
		_brake()
		return
	var torque := clampf((ang_err * 6.0 - angular_velocity.y * 3.4) * INERTIA_Y, -280.0, 280.0)
	apply_torque(Vector3.UP * torque)
	if turn_elapsed > TURN_TIMEOUT:
		turn_state = "timeout"
		_brake()


# ---------------------------------------------------------------------------
# Arm, Greifer, Paket
# ---------------------------------------------------------------------------

func _solve_ik(target_local: Vector3) -> bool:
	# Ziel ist der Griffpunkt des Greifers (Mitte des Pakets).
	var w := target_local + Vector3(0, TOOL_LEN, 0)
	var dx := w.x
	var dz := w.z - SHOULDER_Z
	var r := sqrt(dx * dx + dz * dz)
	var h := w.y - SHOULDER_Y
	var yaw := atan2(-dx, -dz)
	r = maxf(r, 0.05)
	var d_raw := sqrt(r * r + h * h)
	var d_min := absf(L1 - L2) + 0.05
	var d_max := L1 + L2 - 0.02
	var reachable := d_raw <= d_max and d_raw >= d_min
	var d := clampf(d_raw, d_min, d_max)
	var phi := atan2(h, r)
	var cos_elbow := clampf((d * d - L1 * L1 - L2 * L2) / (2.0 * L1 * L2), -1.0, 1.0)
	var elbow := -acos(cos_elbow)
	var shoulder := phi - atan2(L2 * sin(elbow), L1 + L2 * cos(elbow))
	var wrist := -PI * 0.5 - shoulder - elbow
	_tgt["yaw"] = _ang["yaw"] + wrapf(yaw - _ang["yaw"], -PI, PI)
	_tgt["sh"] = shoulder
	_tgt["el"] = elbow
	_tgt["wr"] = wrist
	return reachable


func _update_arm(delta: float) -> void:
	var moving := false
	var step := ARM_SPEED * delta
	for k in ["yaw", "sh", "el", "wr"]:
		var diff: float = _tgt[k] - _ang[k]
		if absf(diff) <= step:
			_ang[k] = _tgt[k]
		else:
			_ang[k] += signf(diff) * step
			moving = true
	arm_in_position = not moving
	_apply_arm_visuals()


func _apply_arm_visuals() -> void:
	if _arm_yaw == null:
		return
	_arm_yaw.rotation.y = _ang["yaw"]
	_arm_shoulder.rotation.x = _ang["sh"]
	_arm_elbow.rotation.x = _ang["el"]
	_arm_wrist.rotation.x = _ang["wr"]


func _update_gripper(delta: float) -> void:
	var diff := _grip_target - _grip
	var step := 4.5 * delta
	if absf(diff) <= step:
		_grip = _grip_target
	else:
		_grip += signf(diff) * step
	_apply_gripper_visuals()


func _apply_gripper_visuals() -> void:
	if _finger_l == null:
		return
	var fx := lerpf(0.245, 0.335, _grip)
	_finger_l.position.x = -fx
	_finger_r.position.x = fx


func _update_carried() -> void:
	if carried_package == null:
		return
	if not is_instance_valid(carried_package):
		carried_package = null
		return
	var gp := _grip_point.global_position
	carried_package.global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), gp)
	carried_package.linear_velocity = Vector3.ZERO
	carried_package.angular_velocity = Vector3.ZERO


func _update_wheels(delta: float) -> void:
	var v := linear_velocity.dot(_flat_forward())
	for w in _wheels:
		w.rotation.x -= v * delta / 0.17
