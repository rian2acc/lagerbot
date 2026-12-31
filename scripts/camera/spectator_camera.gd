extends Camera3D
## Zuschauer-Kamera mit drei Modi:
## FREE = freie Flugkamera, FOLLOW = orbitende Verfolgerkamera, CINEMATIC = ruhige Kamerafahrt im Menue.

enum Mode { FREE, FOLLOW, CINEMATIC }

var mode: int = Mode.CINEMATIC
var target_robot: Node3D
var controls_enabled := false

var _follow_target := Vector3.ZERO
var _follow_yaw := 0.62
var _follow_pitch := 0.40
var _follow_dist := 6.8

var _free_pos := Vector3(-10.0, 3.4, 10.5)
var _free_yaw := -2.2
var _free_pitch := -0.22

var _cin_time := 0.0
var _cin_center := Vector3(5.5, 4.1, 10.9)
var _cin_look := Vector3(-5.5, 1.3, -3.6)
var _cin_swing := 1.0
var _bounds := {"min_x": -21.2, "max_x": 21.2, "min_z": -13.2, "max_z": 13.2, "min_y": 0.35, "max_y": 8.55}


func set_cinematic(params: Dictionary) -> void:
	if params.has("center"):
		_cin_center = params["center"]
	if params.has("look"):
		_cin_look = params["look"]
	_cin_swing = float(params.get("swing", 1.0))


func set_bounds(params: Dictionary) -> void:
	for k in _bounds.keys():
		if params.has(k):
			_bounds[k] = float(params[k])


func _ready() -> void:
	fov = 60.0
	near = 0.07
	far = 180.0
	current = true
	_process(0.0)


func setup(robot: Node3D) -> void:
	target_robot = robot
	if robot != null:
		_follow_target = robot.global_position + Vector3(0, 1.05, 0)
	set_mode(Mode.CINEMATIC)


func set_mode(new_mode: int) -> void:
	mode = new_mode
	if mode == Mode.FOLLOW:
		if target_robot != null:
			_follow_target = target_robot.global_position + Vector3(0, 1.05, 0)
		fov = 60.0
	elif mode == Mode.FREE:
		_free_pos = global_position
		_free_yaw = rotation.y
		_free_pitch = rotation.x
		fov = 66.0
	elif mode == Mode.CINEMATIC:
		fov = 58.0
	_process(0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if mode == Mode.FOLLOW:
			_follow_yaw -= event.relative.x * 0.0032
			_follow_pitch = clampf(_follow_pitch + event.relative.y * 0.0026, 0.08, 1.25)
		elif mode == Mode.FREE:
			_free_yaw -= event.relative.x * 0.0028
			_free_pitch = clampf(_free_pitch - event.relative.y * 0.0026, -1.35, 1.35)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and mode == Mode.FOLLOW:
			_follow_dist = clampf(_follow_dist - 0.5, 2.8, 13.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and mode == Mode.FOLLOW:
			_follow_dist = clampf(_follow_dist + 0.5, 2.8, 13.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			if mode == Mode.FOLLOW:
				_free_pos = global_position
				_free_yaw = rotation.y
				_free_pitch = rotation.x
				mode = Mode.FREE
				fov = 66.0
			elif mode == Mode.FREE:
				mode = Mode.FOLLOW
				fov = 60.0
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	match mode:
		Mode.FOLLOW:
			if target_robot != null:
				var t := target_robot.global_position + Vector3(0, 1.05, 0)
				_follow_target = _follow_target.lerp(t, clampf(delta * 7.0, 0.0, 1.0))
			var cp := cos(_follow_pitch)
			global_position = _follow_target + Vector3(sin(_follow_yaw) * cp, sin(_follow_pitch), cos(_follow_yaw) * cp) * _follow_dist
			rotation = Vector3(-_follow_pitch, _follow_yaw, 0.0)
		Mode.FREE:
			rotation = Vector3(_free_pitch, _free_yaw, 0.0)
			if controls_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				var dir := Vector3.ZERO
				if Input.is_key_pressed(KEY_W):
					dir -= global_transform.basis.z
				if Input.is_key_pressed(KEY_S):
					dir += global_transform.basis.z
				if Input.is_key_pressed(KEY_A):
					dir -= global_transform.basis.x
				if Input.is_key_pressed(KEY_D):
					dir += global_transform.basis.x
				if Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_SPACE):
					dir += Vector3.UP
				if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_CTRL):
					dir -= Vector3.UP
				if dir.length_squared() > 0.001:
					var speed := 6.0
					if Input.is_key_pressed(KEY_SHIFT):
						speed = 14.0
					_free_pos += dir.normalized() * speed * delta
				_free_pos.x = clampf(_free_pos.x, _bounds["min_x"], _bounds["max_x"])
				_free_pos.y = clampf(_free_pos.y, _bounds["min_y"], _bounds["max_y"])
				_free_pos.z = clampf(_free_pos.z, _bounds["min_z"], _bounds["max_z"])
			global_position = _free_pos
		Mode.CINEMATIC:
			_cin_time += delta
			var s := sin(_cin_time * 0.055)
			var s2 := sin(_cin_time * 0.04 + 1.0)
			global_position = _cin_center + Vector3(s * _cin_swing, s2 * 0.3, 0.0)
			look_at(_cin_look + Vector3(s * _cin_swing * 1.2, 0.0, 0.0), Vector3.UP)
