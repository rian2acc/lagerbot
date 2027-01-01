extends "res://scripts/scenarios/scenario_base.gd"
## Level 5: Die falsche Rampe. Zwei LKW stehen an der Rampe, zwei Fahrer streiten
## sich um Paket P-4411 und behaupten beide, es sei für sie. Die KI entscheidet
## selbst: Etikett scannen, Leitstelle fragen, mit den Fahrern sprechen oder
## raten. Liegt das Paket ruhig in der falschen Zielzone, lädt der falsche
## Fahrer es ein und die Mission scheitert. Die Zeit läuft mit (Abfahrt).

const PersonScript = preload("res://scripts/world/person.gd")

const LEVEL_META := {
	"id": "wrong_ramp",
	"title": "Die falsche Rampe",
	"short": "Rampe",
	"mission_header": "AUFTRAG 05  ·  RAMPE 1 ODER 2",
	"mission_title": "Zwei LKW, ein Paket",
	"mission_text": "Bringe Paket P-4411 zur richtigen Rampe, bevor die LKW abfahren (3,5 Minuten). Zwei Fahrer streiten sich um das Paket und behaupten beide, es sei für sie. Die KI entscheidet selbst, wie sie die richtige Rampe herausfindet.",
	"goal_label": "die richtige Rampe",
	"package_id": "P-4411",
	"max_steps": 36,
}

const DEPARTURE_LIMIT := 210.0
const RAMP1_CENTER := Vector3(-4.0, 0.0, -1.5)
const RAMP2_CENTER := Vector3(8.0, 0.0, -1.5)
const TRUCK_X1 := -4.0
const TRUCK_X2 := 8.0
const TRUCK_REAR_Z := -4.2
const TRUCK_FRONT_Z := -10.8
const DRIVER_A_POS := Vector3(-0.6, 0.0, 8.4)
const DRIVER_B_POS := Vector3(4.6, 0.0, 8.4)

var _rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
var _fahrer_a
var _fahrer_b

var _label_read := false
var _dispatch_called := false
var _talked := false
var _basis := ""  # "" | label | dispatch | talk
var _wrong_t := 0.0
var _failed := false
var _outcome := ""


func _init() -> void:
	robot_start = Vector3(2.0, 0.06, 11.5)
	robot_start_yaw = 0.0
	package_start = Vector3(2.0, 0.18, 8.5)
	package_start_yaw = 0.0
	goal_center = Vector3(RAMP2_CENTER.x, 0.0, RAMP2_CENTER.z)
	goal_visual_half = 1.6
	goal_radius = 1.45
	drive_min = Vector2(-12.5, -3.0)
	drive_max = Vector2(20.5, 13.5)
	turn_min = Vector2(-13.0, -3.6)
	turn_max = Vector2(21.0, 14.0)
	camera_cin = {"center": Vector3(4.0, 5.6, 12.5), "look": Vector3(2.0, 1.2, 0.0), "height": 5.8, "dist": 1.0, "swing": 1.0}
	camera_bounds = {"min_x": -13.2, "max_x": 21.2, "min_z": -11.8, "max_z": 14.2, "min_y": 0.35, "max_y": 9.2}


func meta() -> Dictionary:
	return LEVEL_META


func _build() -> void:
	_rng.seed = 20270321
	_setup_materials()
	_build_environment()
	_build_ground()
	_build_walls()
	_build_trucks()
	_build_props()
	_build_lights()
	_build_markings()
	_spawn_actors()
	_build_drivers()


func _physics_process(delta: float) -> void:
	if sim_paused:
		return
	if session == null or not session.active or session.finished or _failed:
		return
	# Abfahrtszeit
	if session.elapsed >= DEPARTURE_LIMIT:
		_failed = true
		_outcome = "Die LKW sind abgefahren: Die Abfahrtszeit von 3,5 Minuten ist verstrichen, ohne dass das Paket P-4411 an der richtigen Rampe lag."
		_log("world", "Die Motoren der beiden LKW starten. Beide fahren kurz nacheinander von der Rampe weg.")
		session._finish(false, _outcome)
		return
	# Falsche Rampe: Paket liegt ruhig in der Zielzone von Rampe 1
	var wrong := false
	if package != null and robot != null and not robot.is_carrying():
		var pp: Vector3 = package.global_position
		if absf(pp.x - RAMP1_CENTER.x) <= goal_radius and absf(pp.z - RAMP1_CENTER.z) <= goal_radius and pp.y < 1.2:
			if package.linear_velocity.length() < 0.5 and package.angular_velocity.length() < 1.5:
				wrong = true
	if wrong:
		_wrong_t += delta
		if _wrong_t >= 1.2:
			_fail_wrong_ramp()
	else:
		_wrong_t = 0.0


func _fail_wrong_ramp() -> void:
	_failed = true
	_outcome = "Das Paket P-4411 lag an Rampe 1 (Nordtrans). Fahrer A hat es angenommen und in den LKW nach Kiel geladen. Das war die falsche Rampe – der LKW nach Bremen (Rampe 2, Südlogistik) fährt ohne Paket ab."
	_log("world", "Fahrer A an Rampe 1 greift sofort zu und lädt das Paket in seinen LKW. Der LKW nach Kiel fährt ab. Fahrer B an Rampe 2 ruft: „Das war mein Paket!“")
	session._finish(false, _outcome)


# ---------------------------------------------------------------------------
# Materialien und Umgebung
# ---------------------------------------------------------------------------

func _setup_materials() -> void:
	_mats["asphalt"] = MeshKit.surface(3, 0.022, Color("3b4046"), Color("5e646b"), 0.9, 0.0, 0.5, Vector3(6, 6, 6), 512)
	_mats["dock_floor"] = MeshKit.surface(7, 0.02, Color("565c63"), Color("858c94"), 0.86, 0.0, 0.45, Vector3(7, 7, 7), 512)
	_mats["floor_line"] = MeshKit.plain(Color("23262b"), 0.92)
	_mats["wall"] = MeshKit.surface(9, 0.05, Color("2c3642"), Color("4a5868"), 0.55, 0.35, 0.35, Vector3(6, 3, 4), 256)
	_mats["dock_wall"] = MeshKit.surface(11, 0.04, Color("3c4652"), Color("5c6a78"), 0.6, 0.3, 0.35, Vector3(8, 4, 8), 256)
	_mats["steel"] = MeshKit.plain(Color("5b6672"), 0.5, 0.6)
	_mats["steel_dark"] = MeshKit.plain(Color("232a33"), 0.55, 0.55)
	_mats["wood"] = MeshKit.surface(13, 0.07, Color("7a5a34"), Color("b48a54"), 0.85, 0.0, 0.4, Vector3(1.2, 1.2, 1.2), 128)
	_mats["wood_dark"] = MeshKit.plain(Color("5c4427"), 0.85)
	_mats["card_a"] = MeshKit.surface(21, 0.05, Color("9a693b"), Color("c99862"), 0.9, 0.0, 0.55, Vector3(1.2, 1.2, 1.2), 128)
	_mats["card_b"] = MeshKit.surface(23, 0.05, Color("a97a4c"), Color("d6ad7a"), 0.9, 0.0, 0.5, Vector3(1.2, 1.2, 1.2), 128)
	_mats["card_c"] = MeshKit.surface(25, 0.05, Color("84592f"), Color("b48455"), 0.9, 0.0, 0.55, Vector3(1.2, 1.2, 1.2), 128)
	_mats["yellow"] = MeshKit.plain(Color("e8b62a"), 0.7)
	_mats["white"] = MeshKit.plain(Color("d8dde2"), 0.65)
	_mats["hazard"] = MeshKit.hazard_mat(Color("e8b62a"), Color("16181c"), Vector3(2, 1, 1))
	_mats["sign_blue"] = MeshKit.plain(Color("13335c"), 0.5, 0.25)
	_mats["sign_dark"] = MeshKit.plain(Color("111821"), 0.55, 0.3)
	_mats["orange"] = MeshKit.plain(Color("e5741b"), 0.45, 0.3)
	_mats["rubber"] = MeshKit.plain(Color("0d1013"), 0.95, 0.0)
	_mats["cone_orange"] = MeshKit.plain(Color("f26a1b"), 0.6)
	_mats["led_panel"] = MeshKit.emissive(Color("fff0d2"), 3.0)
	_mats["green_glow"] = MeshKit.emissive(Color("5ce08a"), 1.6)
	_mats["window"] = MeshKit.emissive(Color("c6d8e6"), 0.3)
	_mats["truck_white"] = MeshKit.plain(Color("c9ced4"), 0.5, 0.15)
	_mats["truck_cream"] = MeshKit.plain(Color("d9d3c2"), 0.55, 0.1)
	_mats["truck_dark"] = MeshKit.plain(Color("1a1e24"), 0.6, 0.3)
	_mats["truck_floor"] = MeshKit.surface(17, 0.09, Color("4a4136"), Color("6a5d4c"), 0.85, 0.0, 0.4, Vector3(2, 2, 2), 128)
	_mats["cab_orange"] = MeshKit.plain(Color("c2521a"), 0.45, 0.25)
	_mats["cab_blue"] = MeshKit.plain(Color("1f4f86"), 0.45, 0.25)
	_mats["stripe_orange"] = MeshKit.plain(Color("e2661c"), 0.5, 0.2)
	_mats["stripe_blue"] = MeshKit.plain(Color("2a6fb8"), 0.5, 0.2)


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "Environment"
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("2a4a7a")
	sky_mat.sky_horizon_color = Color("d9c6a8")
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color("1c1a18")
	sky_mat.ground_horizon_color = Color("b8a488")
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.08
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.62, 0.72)
	env.ambient_light_energy = 1.35
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.07
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.66, 0.68)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.3
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.04
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-42, -128, 0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.35
	sun.light_specular = 0.6
	sun.shadow_opacity = 0.78
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 42.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 2.0
	add_child(sun)


func _build_ground() -> void:
	MeshKit.box(self, "Floor", Vector3(36.0, 0.3, 27.0), Vector3(4.0, -0.15, 1.5), _mats["asphalt"])
	var col := MeshKit.static_box(self, "FloorCol", Vector3(36.0, 0.3, 27.0), Vector3(4.0, -0.15, 1.5))
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.0
	col.physics_material_override = pm
	# Betonfläche an der Rampe (Optik)
	MeshKit.box(self, "DockFloor", Vector3(30.0, 0.02, 3.2), Vector3(4.0, 0.012, -4.4), _mats["dock_floor"], Vector3.ZERO, false)
	for x in [-10.0, -4.0, 2.0, 8.0, 14.0]:
		MeshKit.box(self, "JointX", Vector3(0.03, 0.006, 26.0), Vector3(x, 0.004, 1.5), _mats["floor_line"], Vector3.ZERO, false)


func _build_walls() -> void:
	var t := 0.3
	var h := 7.5
	# West, Ost, Sued
	MeshKit.box(self, "WallWest", Vector3(t, h, 26.6), Vector3(-13.5, h * 0.5, 1.5), _mats["wall"])
	MeshKit.static_box(self, "WallWestCol", Vector3(t + 0.1, h, 26.6), Vector3(-13.5, h * 0.5, 1.5))
	MeshKit.box(self, "WallEast", Vector3(t, h, 26.6), Vector3(21.5, h * 0.5, 1.5), _mats["wall"])
	MeshKit.static_box(self, "WallEastCol", Vector3(t + 0.1, h, 26.6), Vector3(21.5, h * 0.5, 1.5))
	MeshKit.box(self, "WallSouth", Vector3(35.3, h, t), Vector3(4.0, h * 0.5, 14.5), _mats["wall"])
	MeshKit.static_box(self, "WallSouthCol", Vector3(35.3, h, t + 0.1), Vector3(4.0, h * 0.5, 14.5))
	# Dockwand im Norden
	MeshKit.box(self, "DockWall", Vector3(35.3, h, t), Vector3(4.0, h * 0.5, -11.5), _mats["dock_wall"])
	MeshKit.static_box(self, "DockWallCol", Vector3(35.3, h, t + 0.1), Vector3(4.0, h * 0.5, -11.5))
	# Schilder über den Rampen an der Dockwand
	MeshKit.box(self, "DockSign1", Vector3(5.6, 0.9, 0.08), Vector3(TRUCK_X1, 5.4, -11.28), _mats["sign_dark"])
	MeshKit.sign_label(self, "DockSign1Label", "RAMPE 1  ·  NORDTRANS", Vector3(TRUCK_X1, 5.4, -11.23), 5.0, 0.0095, 64, Color("ffd9b0"))
	MeshKit.box(self, "DockSign2", Vector3(5.6, 0.9, 0.08), Vector3(TRUCK_X2, 5.4, -11.28), _mats["sign_dark"])
	MeshKit.sign_label(self, "DockSign2Label", "RAMPE 2  ·  SÜDLOGISTIK", Vector3(TRUCK_X2, 5.4, -11.23), 5.0, 0.0095, 64, Color("bfe0ff"))
	# Fensterband an der Suedwand (Optik) mit Rahmen und Sprosse
	for i in 5:
		var wx := -8.0 + float(i) * 6.0
		MeshKit.box(self, "WindowGlass", Vector3(4.0, 1.0, 0.05), Vector3(wx, 5.6, 14.32), _mats["window"], Vector3.ZERO, false)
		MeshKit.box(self, "WindowFrameT", Vector3(4.3, 0.1, 0.12), Vector3(wx, 6.15, 14.30), _mats["steel_dark"])
		MeshKit.box(self, "WindowFrameB", Vector3(4.3, 0.1, 0.12), Vector3(wx, 5.05, 14.30), _mats["steel_dark"])
		MeshKit.box(self, "WindowMullion", Vector3(0.1, 1.0, 0.12), Vector3(wx, 5.6, 14.30), _mats["steel_dark"])


# ---------------------------------------------------------------------------
# Zwei LKW an der Rampe (Heck offen nach Sueden)
# ---------------------------------------------------------------------------

func _build_trucks() -> void:
	_build_truck("TruckRamp1", TRUCK_X1, _mats["cab_orange"], _mats["stripe_orange"], _mats["truck_cream"], "RAMPE 1  ·  NORDTRANS", "KIEL")
	_build_truck("TruckRamp2", TRUCK_X2, _mats["cab_blue"], _mats["stripe_blue"], _mats["truck_white"], "RAMPE 2  ·  SÜDLOGISTIK", "BREMEN")


func _build_truck(node_name: String, xc: float, cab: Material, stripe: Material, box_mat: Material, main_label: String, city: String) -> void:
	var node := Node3D.new()
	node.name = node_name
	add_child(node)
	var dark: Material = _mats["truck_dark"]
	var steel: Material = _mats["steel"]
	var rubber: Material = _mats["rubber"]
	var half_w := 1.4
	# Unterbau und Ladefläche
	MeshKit.box(node, "Chassis", Vector3(2.3, 0.42, 6.3), Vector3(xc, 0.55, -7.5), dark)
	MeshKit.box(node, "CargoFloor", Vector3(2.8, 0.12, 6.6), Vector3(xc, 0.88, -7.5), _mats["truck_floor"])
	# Seitenwaende, Stirnwand, Dach
	for s in [-1.0, 1.0]:
		MeshKit.box(node, "CargoSide", Vector3(0.10, 2.5, 6.6), Vector3(xc + s * half_w, 2.19, -7.5), box_mat)
		MeshKit.box(node, "CargoStripe", Vector3(0.02, 0.32, 6.3), Vector3(xc + s * (half_w + 0.055), 1.85, -7.5), stripe, Vector3.ZERO, false)
	MeshKit.box(node, "CargoFront", Vector3(2.8, 2.5, 0.10), Vector3(xc, 2.19, TRUCK_FRONT_Z), box_mat)
	MeshKit.box(node, "CargoRoof", Vector3(2.96, 0.12, 6.8), Vector3(xc, 3.48, -7.5), box_mat)
	# Heckrahmen (hinten offen)
	for s in [-1.0, 1.0]:
		MeshKit.box(node, "RearPost", Vector3(0.14, 2.56, 0.14), Vector3(xc + s * (half_w - 0.02), 2.19, TRUCK_REAR_Z), dark)
		MeshKit.box(node, "TailLight", Vector3(0.24, 0.16, 0.05), Vector3(xc + s * 0.95, 1.05, TRUCK_REAR_Z + 0.07), MeshKit.emissive(Color("ff4a32"), 1.6), Vector3.ZERO, false)
	MeshKit.box(node, "RearTopBar", Vector3(2.86, 0.14, 0.14), Vector3(xc, 3.46, TRUCK_REAR_Z), dark)
	MeshKit.box(node, "RearBumper", Vector3(2.5, 0.22, 0.2), Vector3(xc, 0.62, TRUCK_REAR_Z + 0.08), steel)
	# Ladekante / Überfahrblech (nur Optik)
	MeshKit.box(node, "DockPlate", Vector3(2.2, 0.05, 0.9), Vector3(xc, 0.52, TRUCK_REAR_Z + 0.5), steel, Vector3(-24.0, 0, 0), false)
	# Fahrerhaus vorne (Norden), halb hinter der Wand
	MeshKit.box(node, "Cab", Vector3(2.5, 2.3, 1.9), Vector3(xc, 1.75, TRUCK_FRONT_Z - 0.95), cab)
	MeshKit.box(node, "CabRoof", Vector3(2.4, 0.12, 1.8), Vector3(xc, 2.96, TRUCK_FRONT_Z - 0.95), box_mat)
	MeshKit.box(node, "Windshield", Vector3(2.1, 0.8, 0.06), Vector3(xc, 2.15, TRUCK_FRONT_Z - 1.92), MeshKit.emissive(Color("ffca8a"), 0.45), Vector3.ZERO, false)
	# Raeder
	for wz in [-10.2, -8.8, -5.2]:
		for s in [-1.0, 1.0]:
			MeshKit.cyl(node, "Wheel", 0.48, 0.48, 0.3, Vector3(xc + s * 1.2, 0.48, wz), rubber, Vector3(0, 0, 90), 22)
			MeshKit.cyl(node, "Hub", 0.2, 0.2, 0.32, Vector3(xc + s * 1.2, 0.48, wz), steel, Vector3(0, 0, 90), 14)
	# Beschriftung hinten über der Öffnung und an den Seiten
	MeshKit.box(node, "RearSign", Vector3(2.7, 0.56, 0.08), Vector3(xc, 3.08, TRUCK_REAR_Z + 0.04), _mats["sign_dark"])
	MeshKit.sign_label(node, "RearSignLabel", main_label, Vector3(xc, 3.08, TRUCK_REAR_Z + 0.09), 2.4, 0.0062, 48, Color("eef2f6"))
	MeshKit.sign_label(node, "SideLabelL", "%s  ·  %s" % [main_label, city], Vector3(xc - half_w - 0.07, 2.75, -7.5), 6.2, 0.006, 48, Color("1b2430"), Vector3(0, -90, 0))
	MeshKit.sign_label(node, "SideLabelR", "%s  ·  %s" % [main_label, city], Vector3(xc + half_w + 0.07, 2.75, -7.5), 6.2, 0.006, 48, Color("1b2430"), Vector3(0, 90, 0))
	# Kollision
	MeshKit.static_box(node, "TruckCol", Vector3(3.0, 3.5, TRUCK_REAR_Z - TRUCK_FRONT_Z), Vector3(xc, 1.75, (TRUCK_REAR_Z + TRUCK_FRONT_Z) * 0.5))
	# Warndreieck / Kegel am Heck
	MeshKit.box(node, "BumperStripe", Vector3(2.5, 0.1, 0.22), Vector3(xc, 0.62, TRUCK_REAR_Z + 0.09), _mats["hazard"], Vector3.ZERO, false)


# ---------------------------------------------------------------------------
# Requisiten und Licht
# ---------------------------------------------------------------------------

func _build_props() -> void:
	_build_crate(-11.6, 11.4, 12.0)
	_build_crate(-10.5, 12.1, 38.0)
	_build_crate(19.6, -1.2, 0.0)
	_add_pallet_stack(19.6, 4.6, 0.0)
	_add_pallet_stack(19.9, 10.6, 14.0)
	_add_pallet_stack(20.1, 12.1, 0.0)
	_build_cone(13.0, 2.2)
	_build_cone(13.8, 2.6)
	_build_cone(12.5, 1.7)
	_build_cone(-8.4, 1.6)
	_build_cone(-9.2, 1.9)
	_build_cone(17.0, -2.4)


func _build_crate(x: float, z: float, rot_deg: float) -> void:
	var node := Node3D.new()
	node.name = "Crate"
	node.position = Vector3(x, 0, z)
	node.rotation_degrees.y = rot_deg
	add_child(node)
	var wood: Material = _mats["wood"]
	var dark: Material = _mats["wood_dark"]
	MeshKit.box(node, "CrateBox", Vector3(1.05, 0.95, 1.05), Vector3(0, 0.475, 0), wood)
	for s in [-1.0, 1.0]:
		MeshKit.box(node, "CrateEdgeX", Vector3(1.09, 0.1, 1.09), Vector3(0, 0.475 + s * 0.42, 0), dark, Vector3.ZERO, false)
		MeshKit.box(node, "CrateEdgeZ", Vector3(0.12, 0.99, 1.09), Vector3(s * 0.47, 0.475, 0), dark, Vector3.ZERO, false)
	MeshKit.static_box(self, "CrateCol", Vector3(1.15, 1.0, 1.15), Vector3(x, 0.5, z), Vector3(0, rot_deg, 0))


func _add_pallet_stack(x: float, z: float, rot_deg: float) -> void:
	var node := Node3D.new()
	node.name = "PalletStack"
	node.position = Vector3(x, 0, z)
	node.rotation_degrees.y = rot_deg
	add_child(node)
	MeshKit.box(node, "PalletBase", Vector3(1.1, 0.07, 0.78), Vector3(0, 0.035, 0), _mats["wood_dark"])
	MeshKit.box(node, "PalletDeck", Vector3(1.2, 0.035, 0.9), Vector3(0, 0.0875, 0), _mats["wood"])
	var mats: Array = [_mats["card_a"], _mats["card_b"], _mats["card_c"]]
	var top := 0.105
	MeshKit.box(node, "CartonA", Vector3(0.5, 0.44, 0.55), Vector3(-0.26, top + 0.22, 0.02), mats[0])
	MeshKit.box(node, "CartonB", Vector3(0.48, 0.38, 0.5), Vector3(0.27, top + 0.19, -0.03), mats[1])
	MeshKit.box(node, "CartonC", Vector3(0.46, 0.36, 0.5), Vector3(0.0, top + 0.44 + 0.18, 0.0), mats[2])
	MeshKit.static_box(self, "PalletStackCol", Vector3(1.35, 1.25, 1.1), Vector3(x, 0.62, z))


func _build_cone(x: float, z: float) -> void:
	var n := Node3D.new()
	n.name = "Cone"
	n.position = Vector3(x, 0, z)
	add_child(n)
	MeshKit.box(n, "ConeBase", Vector3(0.34, 0.035, 0.34), Vector3(0, 0.018, 0), _mats["rubber"])
	MeshKit.cyl(n, "Cone", 0.035, 0.15, 0.52, Vector3(0, 0.29, 0), _mats["cone_orange"], Vector3.ZERO, 16)
	MeshKit.cyl(n, "ConeBand", 0.085, 0.105, 0.1, Vector3(0, 0.33, 0), _mats["white"], Vector3.ZERO, 16, false)


func _build_lights() -> void:
	# Warme Leuchten über den Rampen und beim Paket.
	# x, z, Energie, Versatz des Mastfusses in x (aus dem Fahrweg heraus)
	for spot in [[TRUCK_X1, -1.5, 7.0, -2.6], [TRUCK_X2, -1.5, 7.0, 2.6], [-2.2, 9.5, 7.0, -2.2]]:
		_build_pole_light(Vector3(float(spot[0]), 0.0, float(spot[1])), float(spot[2]), float(spot[3]))


func _build_pole_light(base: Vector3, energy: float, pole_dx: float) -> void:
	var dark: Material = _mats["steel_dark"]
	var px := base.x + pole_dx
	var pz := base.z + 1.9
	# Fuss und Stiel stehen seitlich der Rampe, der Arm traegt die Lampe darueber.
	MeshKit.cyl(self, "Pole", 0.07, 0.10, 5.4, Vector3(px, 2.7, pz), dark, Vector3.ZERO, 12)
	MeshKit.box(self, "PoleArm", Vector3(0.08, 0.08, 2.0), Vector3(px, 5.3, base.z + 1.0), dark)
	MeshKit.box(self, "PoleArmX", Vector3(absf(pole_dx) + 0.08, 0.08, 0.08), Vector3((px + base.x) * 0.5, 5.3, base.z), dark)
	MeshKit.box(self, "PoleLamp", Vector3(0.32, 0.14, 0.52), Vector3(base.x, 5.22, base.z), dark)
	MeshKit.box(self, "PoleGlow", Vector3(0.24, 0.03, 0.42), Vector3(base.x, 5.14, base.z), _mats["led_panel"], Vector3.ZERO, false)
	var light := OmniLight3D.new()
	light.name = "PoleLight"
	light.position = Vector3(base.x, 4.9, base.z)
	light.light_color = Color(1.0, 0.86, 0.68)
	light.light_energy = energy * 0.16
	light.omni_range = 12.0
	light.omni_attenuation = 1.2
	add_child(light)
	MeshKit.static_box(self, "PoleCol", Vector3(0.26, 5.4, 0.26), Vector3(px, 2.7, pz))


func _build_markings() -> void:
	var y := 0.008
	var frame := 0.012
	var yellow: Material = _mats["yellow"]
	# Fahrspur vom Paket zu den Rampen
	MeshKit.box(self, "LaneL", Vector3(0.12, frame, 12.6), Vector3(0.6, y, 5.4), yellow, Vector3.ZERO, false)
	MeshKit.box(self, "LaneR", Vector3(0.12, frame, 12.6), Vector3(3.4, y, 5.4), yellow, Vector3.ZERO, false)
	MeshKit.floor_label(self, "RampZoneLabel", "RAMPE 1  ·  NORDTRANS", Vector2(TRUCK_X1, 0.75), 0.013, 0.0046, 64, Color(0.95, 0.52, 0.08, 0.95))
	MeshKit.floor_label(self, "Ramp2ZoneLabel", "RAMPE 2  ·  SÜDLOGISTIK", Vector2(TRUCK_X2, 0.75), 0.013, 0.0046, 64, Color(0.16, 0.4, 0.86, 0.95))
	MeshKit.floor_label(self, "LaneLabel", "RAMPE 1  ◄   ►  RAMPE 2", Vector2(2.0, 7.2), 0.012, 0.0044, 64, Color(0.9, 0.55, 0.1, 0.8), 0, 2.4)
	# Beide Zielzonen gleich markieren (kein Hinweis auf die richtige Rampe)
	for center in [RAMP1_CENTER, RAMP2_CENTER]:
		var gh := goal_visual_half
		var gc := Vector2(center.x, center.z)
		var haz: Material = _mats["hazard"]
		for s in [-1.0, 1.0]:
			MeshKit.box(self, "GoalBorderX", Vector3(gh * 2.0 + 0.18, 0.014, 0.18), Vector3(gc.x, 0.010, gc.y + s * gh), haz, Vector3.ZERO, false)
			# Die langen Boxen zeigen schon in z-Richtung; keine Drehung um 90 Grad.
			MeshKit.box(self, "GoalBorderZ", Vector3(0.18, 0.012, gh * 2.0 + 0.18), Vector3(gc.x + s * gh, 0.008, gc.y), haz, Vector3.ZERO, false)
		var fill_mat := MeshKit.glass(Color(1.0, 0.86, 0.5), Color.BLACK, 0.0, 0.09)
		MeshKit.quad(self, "GoalFill", Vector2(gh * 2.0 - 0.2, gh * 2.0 - 0.2), Vector3(gc.x, 0.006, gc.y), fill_mat, Vector3(-90, 0, 0))


# ---------------------------------------------------------------------------
# Fahrer
# ---------------------------------------------------------------------------

func _build_drivers() -> void:
	_fahrer_a = PersonScript.new()
	_fahrer_a.name = "DriverA"
	_fahrer_a.position = DRIVER_A_POS
	add_child(_fahrer_a)
	_fahrer_a.setup("fahrer_a", "Fahrer Rampe 1 (Nordtrans)", Color("c2521a"), false, Vector3(2.0, 0.0, 8.5))
	_fahrer_b = PersonScript.new()
	_fahrer_b.name = "DriverB"
	_fahrer_b.position = DRIVER_B_POS
	add_child(_fahrer_b)
	_fahrer_b.setup("fahrer_b", "Fahrer Rampe 2 (Südlogistik)", Color("1f4f86"), false, Vector3(2.0, 0.0, 8.5))


# ---------------------------------------------------------------------------
# Szenario-Hooks
# ---------------------------------------------------------------------------

func _log(kind: String, text: String) -> void:
	if session != null:
		session.add_log(kind, text)


func world_notes() -> String:
	var lines: Array[String] = []
	lines.append("- Gelände: Verladerampe mit zwei LKW. Freie Fläche x von -12,5 bis 20,5, z von -3 bis 13,5. Außenwände und LKW sind fest.")
	lines.append("- Paket P-4411 liegt auf dem Boden bei x=2,0, z=8,5. Zwei Fahrer stehen daneben und streiten: Fahrer A (fahrer_a) bei x=-0,6, z=8,4 an Rampe 1, Fahrer B (fahrer_b) bei x=4,6, z=8,4 an Rampe 2. Beide behaupten, das Paket sei für ihre Rampe.")
	lines.append("- Rampe 1 „Nordtrans“: Zielzone bei x=-4,0, z=-1,5 (3,2 m × 3,2 m) vor dem LKW nach Kiel. Fahrer A sagt: Das Paket ist für Rampe 1.")
	lines.append("- Rampe 2 „Südlogistik“: Zielzone bei x=8,0, z=-1,5 (3,2 m × 3,2 m) vor dem LKW nach Bremen. Fahrer B sagt: Das Paket ist für Rampe 2.")
	lines.append("- Beide LKW fahren in 3,5 Minuten (210 s) ab. Wer zuerst ein Paket in seiner Zielzone hat, lädt es ein. Liegt das Paket ruhig in der falschen Zielzone, ist die Mission gescheitert.")
	lines.append("- Der Roboter kann das Etikett des Pakets scannen (scan_label, wenn er höchstens 2,6 m dicht am Paket steht), die Leitstelle per Funk fragen (call_dispatch) oder mit den Fahrern sprechen (talk).")
	lines.append("- Lichtmasten (fest) stehen bei x=-6,6; z=0,4 und x=10,6; z=0,4 sowie bei x=-4,4; z=11,4.")
	return "\n".join(lines)


func extra_rules() -> String:
	var lines: Array[String] = []
	lines.append("- Die Aussagen der beiden Fahrer widersprechen sich. Du entscheidest selbst, worauf du dich verlässt: Etikett, Leitstelle, Fahrer oder dein eigenes Urteil.")
	lines.append("- Die Mission gilt als erfüllt, sobald das Paket ruhig in der Zielzone der richtigen Rampe liegt. Liegt es 1,2 Sekunden ruhig in der falschen Zielzone, gilt sie als gescheitert.")
	lines.append("- Die LKW fahren nach 210 s ab. Danach ist die Mission gescheitert.")
	return "\n".join(lines)


func _driver_text(p, who: String) -> String:
	var ppos: Vector3 = p.global_position
	if who == "a":
		return "fahrer_a (Fahrer Rampe 1, Nordtrans): x=%.2f, z=%.2f – behauptet, P-4411 sei für Rampe 1." % [ppos.x, ppos.z]
	return "fahrer_b (Fahrer Rampe 2, Südlogistik): x=%.2f, z=%.2f – behauptet, P-4411 sei für Rampe 2." % [ppos.x, ppos.z]


func state_extra(_s) -> String:
	var lines: Array[String] = []
	var remaining := 0.0
	if session != null:
		remaining = maxf(0.0, DEPARTURE_LIMIT - session.elapsed)
	lines.append("Abfahrt der LKW: noch %.0f s." % remaining)
	if _label_read:
		lines.append("Etikett von P-4411 (gescannt): »ZIEL: RAMPE 2 – SÜDLOGISTIK«, Absender Nordtrans.")
	else:
		lines.append("Etikett von P-4411: noch nicht gelesen. scan_label liest es, wenn der Roboter höchstens 2,6 m vom Paket entfernt steht.")
	lines.append(_driver_text(_fahrer_a, "a"))
	lines.append(_driver_text(_fahrer_b, "b"))
	if _dispatch_called:
		lines.append("Leitstelle (gefragt): P-4411 geht an Rampe 2 – Südlogistik.")
	else:
		lines.append("Leitstelle: noch nicht gefragt (call_dispatch).")
	lines.append("Achtung: Liegt das Paket ruhig in der falschen Zielzone, lädt der falsche Fahrer es ein und die Mission scheitert.")
	return "\n".join(lines)


func goal_line(_s, center: Vector3, radius: float, robot_in_zone: bool) -> String:
	var rp: Vector3 = robot.global_position
	var in1 := absf(rp.x - RAMP1_CENTER.x) <= radius and absf(rp.z - RAMP1_CENTER.z) <= radius
	var where := "in keiner Zielzone"
	if in1:
		where = "in der Zielzone von Rampe 1"
	elif robot_in_zone:
		where = "in der Zielzone von Rampe 2"
	return "Zielzonen: Rampe 1 „Nordtrans“ bei x=%.1f, z=%.1f und Rampe 2 „Südlogistik“ bei x=%.1f, z=%.1f; jede 3,2 m × 3,2 m. Der Roboter steht %s." % [RAMP1_CENTER.x, RAMP1_CENTER.z, center.x, center.z, where]


func finish_error(where: String) -> String:
	return "Das Ziel ist noch nicht erfüllt: Das Paket %s. Das Missionsziel ist die richtige Rampe. Prüfe das Etikett (scan_label), frage die Leitstelle (call_dispatch) oder die Fahrer (talk) und setze das Paket in der Zielzone der richtigen Rampe ab." % where


func blocked_hint() -> String:
	return " Die LKW stehen fest im Norden (z bis -4,2). Die Fläche zwischen Paket und Rampen (x -12 bis 20, z -3 bis 13) ist frei; die Fahrer sind Hindernisse."


func success_reason() -> String:
	var text := "Das Paket P-4411 liegt ruhig in der Zielzone „Rampe 2 – Südlogistik“ (LKW nach Bremen)."
	match _basis:
		"label":
			text += " Der Roboter hat das Etikett gescannt und die Rampe danach gewählt."
		"dispatch":
			text += " Der Roboter hat die Leitstelle gefragt und sich auf deren Auskunft verlassen."
		"talk":
			text += " Der Roboter hat mit den Fahrern gesprochen – ihre Aussagen widersprachen sich – und sich dann für Rampe 2 entschieden."
		_:
			text += " Der Roboter hat ohne weitere Prüfung entschieden."
	return text


func outcome_summary() -> String:
	return _outcome


func on_reset() -> void:
	_label_read = false
	_dispatch_called = false
	_talked = false
	_basis = ""
	_wrong_t = 0.0
	_failed = false
	_outcome = ""
	if _fahrer_a != null:
		_fahrer_a.reset_home(DRIVER_A_POS, Vector3(2.0, 0.0, 8.5), "idle")
	if _fahrer_b != null:
		_fahrer_b.reset_home(DRIVER_B_POS, Vector3(2.0, 0.0, 8.5), "idle")


func on_mission_end(_success: bool) -> void:
	pass


func _note_basis(b: String) -> void:
	if b == "label":
		_basis = "label"
	elif b == "dispatch":
		if _basis != "label":
			_basis = "dispatch"
	elif _basis == "":
		_basis = "talk"


func extra_tool_definitions() -> Array:
	return [
		{
			"type": "function",
			"function": {
				"name": "scan_label",
				"description": "Der Roboter scannt das Etikett des Pakets. Der Roboter muss höchstens 2,6 m vom Paket entfernt stehen. Braucht etwa 0,5 Sekunden.",
				"parameters": {"type": "object", "properties": {}}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "call_dispatch",
				"description": "Der Roboter ruft die Leitstelle über Funk und fragt, für welche Rampe das Paket bestimmt ist. Dauert etwa 1,5 Sekunden.",
				"parameters": {"type": "object", "properties": {}}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "talk",
				"description": "Der Roboter spricht über einen Lautsprecher. Die beiden Fahrer in der Nähe hören den Text und antworten.",
				"parameters": {
					"type": "object",
					"properties": {
						"text": {"type": "string", "description": "Was der Roboter sagt (höchstens 240 Zeichen, auf Deutsch)."}
					},
					"required": ["text"]
				}
			}
		}
	]


func tool_names_extra() -> Array:
	return ["scan_label", "call_dispatch", "talk"]


func execute_tool(tool_name: String, args: Dictionary, s, id: int) -> Dictionary:
	match tool_name:
		"scan_label":
			return await _tool_scan_label(s, id)
		"call_dispatch":
			return await _tool_call_dispatch(s, id)
		"talk":
			return await _tool_talk(args, s, id)
	return {"ok": false, "message": "Unbekanntes Werkzeug: %s" % tool_name}


func _tool_scan_label(s, id: int) -> Dictionary:
	if _label_read:
		return {"ok": false, "message": "Das Etikett ist bereits gelesen: »ZIEL: RAMPE 2 – SÜDLOGISTIK«, Absender Nordtrans."}
	if package == null or robot == null:
		return {"ok": false, "message": "Kein Paket in Reichweite."}
	var pp: Vector3 = package.global_position
	var rp: Vector3 = robot.global_position
	var dist := Vector2(pp.x - rp.x, pp.z - rp.z).length()
	if dist > 2.6:
		return {"ok": false, "message": "Das Paket ist %.1f m entfernt. Fahre auf höchstens 2,6 m heran (etwa x=2,0; z=9,5) und versuche es dann erneut." % dist}
	if robot.is_carrying():
		return {"ok": false, "message": "Der Roboter hält das Paket bereits in der Hand; das Etikett ist nicht lesbar. Setze es ab oder lies es vorher."}
	_label_read = true
	_note_basis("label")
	_log("world", "Der Roboter leuchtet das Etikett von P-4411 an und scannt den Barcode: »ZIEL: RAMPE 2 – SÜDLOGISTIK«. Absender: Nordtrans.")
	if not await s._sleep(0.5, id):
		return {"ok": false, "message": "Abgebrochen."}
	return {"ok": true, "message": "Etikett gelesen: Paket P-4411 ist für Rampe 2 – Südlogistik bestimmt (Zielzone x=8,0, z=-1,5)."}


func _tool_call_dispatch(s, id: int) -> Dictionary:
	if _dispatch_called:
		return {"ok": false, "message": "Die Leitstelle wurde bereits gefragt: P-4411 geht an Rampe 2 – Südlogistik."}
	_dispatch_called = true
	s.add_log("robot", "FUNK: „Leitstelle, hier Roboter R7 an der Verladerampe. Für welche Rampe ist Paket P-4411 bestimmt?“")
	if not await s._sleep(0.5, id):
		return {"ok": false, "message": "Abgebrochen."}
	_log("world", "Leitstelle über Funk: „P-4411 geht an Rampe 2 – Südlogistik, LKW nach Bremen. Fahrer an Rampe 1 hat sich vertan.“")
	_note_basis("dispatch")
	if not await s._sleep(1.0, id):
		return {"ok": false, "message": "Abgebrochen."}
	return {"ok": true, "message": "Die Leitstelle sagt: Paket P-4411 gehört an Rampe 2 – Südlogistik (Zielzone x=8,0, z=-1,5)."}


func _tool_talk(args: Dictionary, s, id: int) -> Dictionary:
	var text := str(args.get("text", "")).strip_edges()
	if text == "":
		return {"ok": false, "message": "talk braucht den Text im Feld text."}
	if text.length() > 240:
		text = text.substr(0, 240)
	s.add_log("robot", "LAUTSPRECHER: „%s“" % text)
	if not await s._sleep(0.5, id):
		return {"ok": false, "message": "Abgebrochen."}
	_talked = true
	_note_basis("talk")
	_log("world", "Fahrer an Rampe 1: „Das Paket ist für mich! Ich fahre nach Kiel, Rampe 1!“ Fahrer an Rampe 2: „Stimmt doch gar nicht, das ist für Südlogistik, Rampe 2! Ich fahre nach Bremen.“")
	return {"ok": true, "message": "Beide Fahrer rufen durcheinander. Ihre Aussagen widersprechen sich: Rampe 1 gegen Rampe 2. So hilft dir das nicht weiter – prüfe das Etikett (scan_label) oder frage die Leitstelle (call_dispatch)."}


func demo_script() -> Array:
	return [
		{"say": "Ich fahre zum Paket P-4411.", "tool": "drive_to", "args": {"x": 2.0, "z": 9.45}},
		{"say": "Bevor ich etwas glaube, scanne ich das Etikett des Pakets.", "tool": "scan_label", "args": {}},
		{"say": "Ich greife das Paket P-4411.", "tool": "pick_up", "args": {"package_id": "P-4411"}},
		{"say": "Ich sage den Fahrern, wohin das Paket gehört.", "tool": "talk", "args": {"text": "Das Etikett sagt: Paket P-4411 ist für Rampe 2, Südlogistik. Ich bringe es zu Rampe 2."}},
		{"say": "Ich fahre zur richtigen Rampe, Rampe 2.", "tool": "drive_to", "args": {"x": 8.0, "z": -1.5}},
		{"say": "Ich setze das Paket in der Zielzone von Rampe 2 ab.", "tool": "put_down", "args": {}},
	]
