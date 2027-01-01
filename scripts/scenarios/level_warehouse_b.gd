extends "res://scripts/scenarios/scenario_base.gd"
## Level 1: Lagerhalle B. Paket von der Warenannahme in die Ladestelle 2.

const LEVEL_META := {
	"id": "warehouse_b",
	"title": "Lagerhalle B",
	"mission_header": "AUFTRAG 01  ·  NACHTLIEFERUNG",
	"mission_title": "Nachtlieferung: Paket P-1042",
	"mission_text": "Bringe Paket P-1042 in die Zielzone „Ladestelle 2“.",
	"goal_label": "Ladestelle 2",
	"package_id": "P-1042",
	"max_steps": 24,
}

const HALL_X := 22.0
const HALL_Z := 14.0
const HALL_H := 9.0
const ROW_Z: Array[float] = [-10.2, -6.8, -3.4]
const RACK_X0 := -6.0
const RACK_X1 := 10.4
const RACK_DEPTH := 1.15
const RACK_H := 5.6
const SHELVES: Array[float] = [0.35, 2.05, 3.75]
const SKYLIGHT_Z: Array[float] = [-11.2, -4.4, 2.4, 9.2]
const SKYLIGHT_W := 1.7

var _rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
var _goal_marker: Node3D
var _goal_marker_y := 2.7


func _init() -> void:
	robot_start = Vector3(-16.5, 0.06, 5.5)
	robot_start_yaw = -PI * 0.5
	package_start = Vector3(-11.5, 0.18, 5.5)
	goal_center = Vector3(14.5, 0.0, -7.5)
	goal_visual_half = 1.6
	goal_radius = 1.45
	drive_min = Vector2(-21.0, -13.0)
	drive_max = Vector2(21.0, 13.0)
	turn_min = Vector2(-22.0, -14.0)
	turn_max = Vector2(22.0, 14.0)
	camera_cin = {"center": Vector3(5.5, 4.1, 10.9), "look": Vector3(-5.5, 1.3, -3.6), "height": 4.1, "dist": 1.0, "swing": 1.0}
	camera_bounds = {"min_x": -21.2, "max_x": 21.2, "min_z": -13.2, "max_z": 13.2, "min_y": 0.35, "max_y": 8.55}


func meta() -> Dictionary:
	return LEVEL_META


func _build() -> void:
	_rng.seed = 20261231
	_setup_materials()
	_build_environment()
	_build_shell()
	_build_roof()
	_build_racks()
	_build_columns()
	_build_props()
	_build_markings()
	_build_lights()
	_spawn_actors()


func _process(delta: float) -> void:
	if _goal_marker != null:
		_goal_marker.rotate_y(delta * 1.3)
		_goal_marker.position.y = _goal_marker_y + sin(Time.get_ticks_msec() * 0.0026) * 0.07


# ---------------------------------------------------------------------------
# Materialien
# ---------------------------------------------------------------------------

func _setup_materials() -> void:
	_mats["floor"] = MeshKit.surface(3, 0.018, Color("4c5157"), Color("7c8289"), 0.86, 0.0, 0.5, Vector3(7, 7, 7), 512)
	_mats["floor_line"] = MeshKit.plain(Color("262a2f"), 0.92)
	_mats["wall"] = MeshKit.surface(5, 0.035, Color("4b5158"), Color("6f757c"), 0.9, 0.0, 0.4, Vector3(5, 3, 5), 256)
	_mats["wall_metal"] = MeshKit.surface(9, 0.05, Color("2c3642"), Color("4a5868"), 0.55, 0.35, 0.35, Vector3(6, 3, 4), 256)
	_mats["roof"] = MeshKit.surface(41, 0.04, Color("39424d"), Color("525e6b"), 0.6, 0.4, 0.3, Vector3(8, 4, 8), 128)
	_mats["steel"] = MeshKit.plain(Color("5b6672"), 0.5, 0.6)
	_mats["steel_dark"] = MeshKit.plain(Color("232a33"), 0.55, 0.55)
	_mats["rack_blue"] = MeshKit.plain(Color("1d4e89"), 0.45, 0.35)
	_mats["rack_orange"] = MeshKit.plain(Color("e2661c"), 0.5, 0.2)
	_mats["deck"] = MeshKit.surface(11, 0.08, Color("6c7783"), Color("8e99a5"), 0.6, 0.3, 0.2, Vector3(3, 3, 3), 128)
	_mats["wood"] = MeshKit.surface(13, 0.07, Color("7a5a34"), Color("b48a54"), 0.85, 0.0, 0.4, Vector3(1.2, 1.2, 1.2), 128)
	_mats["wood_dark"] = MeshKit.plain(Color("5c4427"), 0.85)
	_mats["card_a"] = MeshKit.surface(21, 0.05, Color("9a693b"), Color("c99862"), 0.9, 0.0, 0.55, Vector3(1.2, 1.2, 1.2), 128)
	_mats["card_b"] = MeshKit.surface(23, 0.05, Color("a97a4c"), Color("d6ad7a"), 0.9, 0.0, 0.5, Vector3(1.2, 1.2, 1.2), 128)
	_mats["card_c"] = MeshKit.surface(25, 0.05, Color("84592f"), Color("b48455"), 0.9, 0.0, 0.55, Vector3(1.2, 1.2, 1.2), 128)
	_mats["tape"] = MeshKit.plain(Color("d9b878"), 0.35)
	_mats["yellow"] = MeshKit.plain(Color("e8b62a"), 0.7)
	_mats["white"] = MeshKit.plain(Color("d8dde2"), 0.65)
	_mats["black"] = MeshKit.plain(Color("15181c"), 0.7)
	_mats["hazard"] = MeshKit.hazard_mat(Color("e8b62a"), Color("16181c"), Vector3(2, 1, 1))
	_mats["skylight"] = MeshKit.glass(Color(0.78, 0.86, 1.0), Color("ffd7a8"), 1.1, 0.3)
	_mats["window"] = MeshKit.emissive(Color("ffbe7d"), 1.0)
	_mats["door_metal"] = MeshKit.surface(15, 0.06, Color("4c5864"), Color("6f7d8b"), 0.5, 0.45, 0.3, Vector3(2, 4, 2), 128)
	_mats["sign_blue"] = MeshKit.plain(Color("13335c"), 0.5, 0.25)
	_mats["sign_dark"] = MeshKit.plain(Color("111821"), 0.55, 0.3)
	_mats["orange"] = MeshKit.plain(Color("e5741b"), 0.45, 0.3)
	_mats["rubber"] = MeshKit.plain(Color("0d1013"), 0.95, 0.0)
	_mats["drum_blue"] = MeshKit.plain(Color("2c5f9e"), 0.45, 0.35)
	_mats["drum_red"] = MeshKit.plain(Color("b23a2f"), 0.45, 0.3)
	_mats["cone_orange"] = MeshKit.plain(Color("f26a1b"), 0.6)
	_mats["led_panel"] = MeshKit.emissive(Color("fff0d2"), 3.2)
	_mats["green_glow"] = MeshKit.emissive(Color("5ce08a"), 1.6)


# ---------------------------------------------------------------------------
# Umgebung, Sonne, Nebel
# ---------------------------------------------------------------------------

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "Environment"
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("14213d")
	sky_mat.sky_horizon_color = Color("f39a5b")
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color("1a1410")
	sky_mat.ground_horizon_color = Color("e08a4f")
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.08
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.52, 0.65)
	env.ambient_light_energy = 1.15
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.18
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.33, 0.36, 0.42)
	env.fog_density = 0.0042
	env.fog_sky_affect = 0.3
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.06
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-42, -90, 0)
	sun.light_color = Color(1.0, 0.70, 0.42)
	sun.light_energy = 2.3
	sun.light_specular = 0.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)


# ---------------------------------------------------------------------------
# Boden, Waende, Tore, Fenster
# ---------------------------------------------------------------------------

func _build_shell() -> void:
	# Boden
	var floor_mat: Material = _mats["floor"]
	MeshKit.box(self, "Floor", Vector3(HALL_X * 2.0 + 1.2, 0.3, HALL_Z * 2.0 + 1.2), Vector3(0, -0.15, 0), floor_mat)
	var floor_body := MeshKit.static_box(self, "FloorCollider", Vector3(HALL_X * 2.0 + 1.2, 0.3, HALL_Z * 2.0 + 1.2), Vector3(0, -0.15, 0))
	var floor_pm := PhysicsMaterial.new()
	floor_pm.friction = 0.6
	floor_pm.bounce = 0.0
	floor_body.physics_material_override = floor_pm

	# Dehnungsfugen im Beton
	var line_mat: Material = _mats["floor_line"]
	for x in [-16.5, -11.0, -5.5, 0.0, 5.5, 11.0, 16.5]:
		MeshKit.box(self, "JointX", Vector3(0.03, 0.005, HALL_Z * 2.0), Vector3(x, 0.003, 0), line_mat, Vector3.ZERO, false)
	for z in [-9.3, -4.65, 0.0, 4.65, 9.3]:
		MeshKit.box(self, "JointZ", Vector3(HALL_X * 2.0, 0.005, 0.03), Vector3(0, 0.003, z), line_mat, Vector3.ZERO, false)

	# Waende
	var wall_mat: Material = _mats["wall"]
	var metal: Material = _mats["wall_metal"]
	var t := 0.3
	MeshKit.box(self, "WallNorth", Vector3(HALL_X * 2.0 + 0.6, HALL_H, t), Vector3(0, HALL_H * 0.5, -HALL_Z - t * 0.5), wall_mat)
	MeshKit.box(self, "WallSouth", Vector3(HALL_X * 2.0 + 0.6, HALL_H, t), Vector3(0, HALL_H * 0.5, HALL_Z + t * 0.5), wall_mat)
	MeshKit.box(self, "WallWest", Vector3(t, HALL_H, HALL_Z * 2.0), Vector3(-HALL_X - t * 0.5, HALL_H * 0.5, 0), wall_mat)
	MeshKit.box(self, "WallEast", Vector3(t, HALL_H, HALL_Z * 2.0), Vector3(HALL_X + t * 0.5, HALL_H * 0.5, 0), wall_mat)

	# Metallverkleidung ueber dem Betonsockel (innen sichtbar)
	MeshKit.box(self, "WallNorthUpper", Vector3(HALL_X * 2.0, HALL_H - 1.4, 0.06), Vector3(0, 1.4 + (HALL_H - 1.4) * 0.5, -HALL_Z + 0.03), metal, Vector3.ZERO, false)
	MeshKit.box(self, "WallSouthUpper", Vector3(HALL_X * 2.0, HALL_H - 1.4, 0.06), Vector3(0, 1.4 + (HALL_H - 1.4) * 0.5, HALL_Z - 0.03), metal, Vector3.ZERO, false)
	MeshKit.box(self, "WallWestUpper", Vector3(0.06, HALL_H - 1.4, HALL_Z * 2.0), Vector3(-HALL_X + 0.03, 1.4 + (HALL_H - 1.4) * 0.5, 0), metal, Vector3.ZERO, false)
	MeshKit.box(self, "WallEastUpper", Vector3(0.06, HALL_H - 1.4, HALL_Z * 2.0), Vector3(HALL_X - 0.03, 1.4 + (HALL_H - 1.4) * 0.5, 0), metal, Vector3.ZERO, false)
	# Betonsockel innen leicht vorspringend
	var sock: Material = _mats["wall"]
	MeshKit.box(self, "SkirtingN", Vector3(HALL_X * 2.0, 1.4, 0.14), Vector3(0, 0.7, -HALL_Z + 0.07), sock)
	MeshKit.box(self, "SkirtingS", Vector3(HALL_X * 2.0, 1.4, 0.14), Vector3(0, 0.7, HALL_Z - 0.07), sock)
	MeshKit.box(self, "SkirtingW", Vector3(0.14, 1.4, HALL_Z * 2.0), Vector3(-HALL_X + 0.07, 0.7, 0), sock)
	MeshKit.box(self, "SkirtingE", Vector3(0.14, 1.4, HALL_Z * 2.0), Vector3(HALL_X - 0.07, 0.7, 0), sock)

	# Wandpfeiler
	var pil: Material = _mats["steel_dark"]
	for i in 9:
		var x := -HALL_X + 2.0 + float(i) * 5.0
		MeshKit.box(self, "PilasterN", Vector3(0.55, HALL_H, 0.22), Vector3(x, HALL_H * 0.5, -HALL_Z + 0.11), pil)
		MeshKit.box(self, "PilasterS", Vector3(0.55, HALL_H, 0.22), Vector3(x, HALL_H * 0.5, HALL_Z - 0.11), pil)
	for i in 6:
		var z := -HALL_Z + 2.3 + float(i) * 4.7
		if absf(z - 5.5) < 2.2 or absf(z + 7.5) < 2.4:
			continue
		MeshKit.box(self, "PilasterW", Vector3(0.22, HALL_H, 0.55), Vector3(-HALL_X + 0.11, HALL_H * 0.5, z), pil)
		MeshKit.box(self, "PilasterE", Vector3(0.22, HALL_H, 0.55), Vector3(HALL_X - 0.11, HALL_H * 0.5, z), pil)

	# Wandkollisionen
	MeshKit.static_box(self, "ColNorth", Vector3(HALL_X * 2.0 + 1.0, 10.0, 0.5), Vector3(0, 5.0, -HALL_Z - 0.25))
	MeshKit.static_box(self, "ColSouth", Vector3(HALL_X * 2.0 + 1.0, 10.0, 0.5), Vector3(0, 5.0, HALL_Z + 0.25))
	MeshKit.static_box(self, "ColWest", Vector3(0.5, 10.0, HALL_Z * 2.0 + 1.0), Vector3(-HALL_X - 0.25, 5.0, 0))
	MeshKit.static_box(self, "ColEast", Vector3(0.5, 10.0, HALL_Z * 2.0 + 1.0), Vector3(HALL_X + 0.25, 5.0, 0))

	# Fenster an der Suedwand (warmes Abendlicht)
	for i in 5:
		var wx := -15.0 + float(i) * 7.5
		MeshKit.box(self, "WindowGlass", Vector3(4.6, 1.5, 0.05), Vector3(wx, 7.85, HALL_Z - 0.06), _mats["window"], Vector3.ZERO, false)
		MeshKit.box(self, "WindowFrameT", Vector3(4.9, 0.12, 0.1), Vector3(wx, 8.66, HALL_Z - 0.1), pil)
		MeshKit.box(self, "WindowFrameB", Vector3(4.9, 0.12, 0.1), Vector3(wx, 7.04, HALL_Z - 0.1), pil)
		MeshKit.box(self, "WindowMullion", Vector3(0.1, 1.5, 0.12), Vector3(wx, 7.85, HALL_Z - 0.1), pil)
	# Wandschild Suedwand (vor dem Wandpfeiler, damit der Pfeiler den Text nicht verdeckt)
	MeshKit.box(self, "SignSouth", Vector3(5.8, 0.95, 0.07), Vector3(0, 5.35, HALL_Z - 0.255), _mats["sign_dark"])
	MeshKit.box(self, "SignSouthAccent", Vector3(5.8, 0.06, 0.09), Vector3(0, 4.85, HALL_Z - 0.255), _mats["yellow"])
	MeshKit.sign_label(self, "SignSouthText", "LAGERHALLE B", Vector3(0, 5.38, HALL_Z - 0.30), 5.2, 0.0105, 64, Color("eef2f6"), Vector3(0, 180, 0))

	# Gruene Notausgang-Leuchte ueber dem Westtor
	MeshKit.box(self, "ExitLight", Vector3(0.06, 0.3, 0.9), Vector3(-HALL_X + 0.16, 4.35, 5.5), _mats["green_glow"], Vector3.ZERO, false)

	_build_west_door()
	_build_east_door()


func _build_west_door() -> void:
	var x := -HALL_X + 0.12
	var z := 5.5
	MeshKit.box(self, "WestDoorPanel", Vector3(0.08, 3.7, 3.4), Vector3(x, 1.85, z), _mats["door_metal"])
	for i in 6:
		MeshKit.box(self, "WestDoorSlat", Vector3(0.06, 0.05, 3.4), Vector3(x + 0.05, 0.55 + float(i) * 0.55, z), _mats["steel_dark"], Vector3.ZERO, false)
	MeshKit.box(self, "WestDoorHazard", Vector3(0.11, 0.26, 3.4), Vector3(x + 0.04, 0.22, z), _mats["hazard"], Vector3.ZERO, false)
	MeshKit.box(self, "WestDoorFrameL", Vector3(0.2, 3.95, 0.18), Vector3(x + 0.06, 1.97, z - 1.78), _mats["steel_dark"])
	MeshKit.box(self, "WestDoorFrameR", Vector3(0.2, 3.95, 0.18), Vector3(x + 0.06, 1.97, z + 1.78), _mats["steel_dark"])
	MeshKit.box(self, "WestDoorFrameT", Vector3(0.2, 0.2, 3.74), Vector3(x + 0.06, 3.95, z), _mats["steel_dark"])
	MeshKit.label(self, "WestDoorLabel", "WARENEINGANG", Vector3(x + 0.12, 4.85, z), 0.0085, 64, Color("eef2f6"), Vector3(0, 90, 0))
	# Palettenstapel neben dem Tor
	_add_pallet_stack_world(-20.2, 9.4, 6.0)
	_add_pallet_stack_world(-20.3, 0.8, 5.0)


func _build_east_door() -> void:
	var x := HALL_X - 0.12
	var z := -7.5
	MeshKit.box(self, "EastDoorPanel", Vector3(0.08, 4.2, 4.0), Vector3(x, 2.1, z), _mats["door_metal"])
	for i in 7:
		MeshKit.box(self, "EastDoorSlat", Vector3(0.06, 0.05, 4.0), Vector3(x - 0.05, 0.6 + float(i) * 0.55, z), _mats["steel_dark"], Vector3.ZERO, false)
	MeshKit.box(self, "EastDoorHazard", Vector3(0.11, 0.28, 4.0), Vector3(x - 0.04, 0.24, z), _mats["hazard"], Vector3.ZERO, false)
	MeshKit.box(self, "EastDoorFrameL", Vector3(0.2, 4.45, 0.18), Vector3(x - 0.06, 2.22, z - 2.08), _mats["steel_dark"])
	MeshKit.box(self, "EastDoorFrameR", Vector3(0.2, 4.45, 0.18), Vector3(x - 0.06, 2.22, z + 2.08), _mats["steel_dark"])
	MeshKit.box(self, "EastDoorFrameT", Vector3(0.2, 0.2, 4.34), Vector3(x - 0.06, 4.45, z), _mats["steel_dark"])
	MeshKit.label(self, "EastDoorLabel", "LADESTELLE 2", Vector3(x - 0.12, 5.2, z), 0.011, 64, Color("eef2f6"), Vector3(0, -90, 0))


# ---------------------------------------------------------------------------
# Dach mit Lichtbaendern
# ---------------------------------------------------------------------------

func _build_roof() -> void:
	var roof_mat: Material = _mats["roof"]
	var truss_mat: Material = _mats["steel_dark"]
	var z_edges: Array = [-HALL_Z - 0.3]
	var prev_hi := -HALL_Z - 0.3
	# Dachflaechen zwischen den Lichtbaendern
	var spans: Array = []
	for zc in SKYLIGHT_Z:
		spans.append([prev_hi, zc - SKYLIGHT_W * 0.5])
		prev_hi = zc + SKYLIGHT_W * 0.5
	spans.append([prev_hi, HALL_Z + 0.3])
	for sp in spans:
		var z0: float = sp[0]
		var z1: float = sp[1]
		if z1 - z0 < 0.05:
			continue
		MeshKit.box(self, "RoofPanel", Vector3(HALL_X * 2.0 + 0.8, 0.26, z1 - z0), Vector3(0, HALL_H + 0.14, (z0 + z1) * 0.5), roof_mat)
	for zc in SKYLIGHT_Z:
		# Lichtband: laesst die Sonne durch (kein Schattenwurf) und zeigt Abendhimmel
		MeshKit.box(self, "Skylight", Vector3(HALL_X * 2.0 - 6.0, 0.05, SKYLIGHT_W), Vector3(0, HALL_H + 0.02, zc), _mats["skylight"], Vector3.ZERO, false)
		MeshKit.box(self, "SkylightRailA", Vector3(HALL_X * 2.0 - 5.6, 0.12, 0.12), Vector3(0, HALL_H - 0.18, zc - SKYLIGHT_W * 0.5 - 0.06), truss_mat)
		MeshKit.box(self, "SkylightRailB", Vector3(HALL_X * 2.0 - 5.6, 0.12, 0.12), Vector3(0, HALL_H - 0.18, zc + SKYLIGHT_W * 0.5 + 0.06), truss_mat)
	# Dachbinder quer zur Halle
	for i in 8:
		var x := -19.25 + float(i) * 5.5
		MeshKit.box(self, "RoofTruss", Vector3(0.16, 0.32, HALL_Z * 2.0 - 0.6), Vector3(x, HALL_H - 0.32, 0), truss_mat)
		MeshKit.box(self, "RoofTrussFootL", Vector3(0.3, 0.16, 0.5), Vector3(x, HALL_H - 0.5, -HALL_Z + 0.4), truss_mat)
		MeshKit.box(self, "RoofTrussFootR", Vector3(0.3, 0.16, 0.5), Vector3(x, HALL_H - 0.5, HALL_Z - 0.4), truss_mat)


# ---------------------------------------------------------------------------
# Regale mit Paletten und Kartons
# ---------------------------------------------------------------------------

func _build_racks() -> void:
	var names := ["A", "B", "C"]
	for r in ROW_Z.size():
		_build_rack_row(names[r], ROW_Z[r])


func _build_rack_row(row_name: String, zc: float) -> void:
	var bays := 6
	var bay_w := (RACK_X1 - RACK_X0) / float(bays)
	var depth := RACK_DEPTH
	var h := RACK_H
	var blue: Material = _mats["rack_blue"]
	var orange: Material = _mats["rack_orange"]
	var deck_m: Material = _mats["deck"]
	var row := Node3D.new()
	row.name = "RackRow%s" % row_name
	add_child(row)
	for i in bays + 1:
		var x: float = RACK_X0 + bay_w * float(i)
		for s in [-1.0, 1.0]:
			var z: float = zc + float(s) * (depth * 0.5 - 0.06)
			MeshKit.box(row, "Upright", Vector3(0.10, h, 0.10), Vector3(x, h * 0.5 + 0.02, z), blue)
	for lvl in SHELVES:
		for s in [-1.0, 1.0]:
			var z: float = zc + float(s) * (depth * 0.5 - 0.06)
			MeshKit.box(row, "Beam", Vector3(RACK_X1 - RACK_X0 + 0.12, 0.13, 0.07), Vector3((RACK_X0 + RACK_X1) * 0.5, lvl - 0.10, z), orange)
		for b in bays:
			var xc := RACK_X0 + bay_w * (float(b) + 0.5)
			MeshKit.box(row, "Deck", Vector3(bay_w - 0.14, 0.045, depth - 0.14), Vector3(xc, lvl, zc), deck_m)
	# Schild oben am Regal (zeigt zur Hauptgasse im Sueden), je Reihe versetzt,
	# damit sich die Schilder aus der Zuschauerperspektive nicht ueberlagern.
	var sign_z := zc + depth * 0.5 + 0.05
	var sign_shift := 0.0
	if row_name == "A":
		sign_shift = 3.6
	elif row_name == "C":
		sign_shift = -2.4
	var sign_x: float = (RACK_X0 + RACK_X1) * 0.5 + sign_shift
	MeshKit.box(row, "SignPlate", Vector3(2.6, 0.62, 0.07), Vector3(sign_x, h + 0.16, sign_z), _mats["sign_blue"])
	MeshKit.sign_label(row, "SignLabel", "REGAL %s" % row_name, Vector3(sign_x, h + 0.16, sign_z + 0.045), 2.3, 0.0095, 64, Color("eef2f6"))
	# Ein einziger Kollisionskoerper sperrt die ganze Regalreihe
	MeshKit.static_box(self, "RackCollider%s" % row_name, Vector3(RACK_X1 - RACK_X0 + 0.35, h, depth + 0.14), Vector3((RACK_X0 + RACK_X1) * 0.5, h * 0.5, zc))

	# Kartons und Paletten auf den Regalen
	var card_mats: Array = [_mats["card_a"], _mats["card_b"], _mats["card_c"]]
	for li in SHELVES.size():
		var lvl: float = SHELVES[li]
		for b in bays:
			if _rng.randf() < 0.58:
				continue
			if li == 2 and _rng.randf() < 0.35:
				continue
			var xc := RACK_X0 + bay_w * (float(b) + 0.5) + _rng.randf_range(-0.15, 0.15)
			_add_pallet(row, xc, zc, lvl + 0.023)
			var top_y := lvl + 0.128
			var count := _rng.randi_range(1, 2)
			if count == 1:
				var sx := _rng.randf_range(0.55, 0.75)
				var sy := _rng.randf_range(0.34, 0.52)
				var sz := _rng.randf_range(0.45, 0.62)
				_add_carton(row, xc + _rng.randf_range(-0.08, 0.08), top_y, zc + _rng.randf_range(-0.04, 0.04), sx, sy, sz, card_mats[_rng.randi_range(0, 2)])
			else:
				for side in [-1.0, 1.0]:
					var sx := _rng.randf_range(0.42, 0.5)
					var sy := _rng.randf_range(0.3, 0.46)
					var sz := _rng.randf_range(0.44, 0.58)
					_add_carton(row, xc + side * 0.27, top_y, zc + _rng.randf_range(-0.05, 0.05), sx, sy, sz, card_mats[_rng.randi_range(0, 2)])


func _add_pallet(parent: Node, xc: float, zc: float, base_y: float) -> void:
	MeshKit.box(parent, "PalletBase", Vector3(1.1, 0.07, 0.78), Vector3(xc, base_y + 0.035, zc), _mats["wood_dark"])
	MeshKit.box(parent, "PalletDeck", Vector3(1.2, 0.035, 0.9), Vector3(xc, base_y + 0.0875, zc), _mats["wood"])


func _add_carton(parent: Node, xc: float, bottom_y: float, zc: float, sx: float, sy: float, sz: float, mat: Material) -> MeshInstance3D:
	var body := MeshKit.box(parent, "Carton", Vector3(sx, sy, sz), Vector3(xc, bottom_y + sy * 0.5, zc), mat)
	MeshKit.box(body, "Tape", Vector3(sx * 0.99, 0.008, 0.065), Vector3(0, sy * 0.5, 0), _mats["tape"], Vector3.ZERO, false)
	return body


# ---------------------------------------------------------------------------
# Hallenstuetzen
# ---------------------------------------------------------------------------

func _build_columns() -> void:
	var concrete: Material = _mats["wall"]
	for p in [Vector2(-8.0, 2.4), Vector2(8.0, 2.4), Vector2(-8.0, 11.2), Vector2(8.0, 11.2)]:
		MeshKit.box(self, "Column", Vector3(0.45, HALL_H, 0.45), Vector3(p.x, HALL_H * 0.5, p.y), concrete)
		MeshKit.box(self, "ColumnGuard", Vector3(0.54, 0.95, 0.54), Vector3(p.x, 0.56, p.y), _mats["hazard"])
		MeshKit.box(self, "ColumnBase", Vector3(0.62, 0.08, 0.62), Vector3(p.x, 0.04, p.y), _mats["steel_dark"])
		MeshKit.static_box(self, "ColumnCol", Vector3(0.62, HALL_H, 0.62), Vector3(p.x, HALL_H * 0.5, p.y))


# ---------------------------------------------------------------------------
# Requisiten
# ---------------------------------------------------------------------------

func _build_props() -> void:
	_build_forklift(17.4, 3.6)
	_build_charger(-18.7, 1.4)
	_build_cones()
	_build_barrels()
	_add_pallet_stack_world(4.6, 11.9, 0.0)
	_add_pallet_stack_world(6.3, 12.0, 6.0)
	_add_pallet_stack_world(-3.0, -12.6, 0.0)


func _build_forklift(cx: float, cz: float) -> void:
	var node := Node3D.new()
	node.name = "Forklift"
	add_child(node)
	var orange: Material = _mats["orange"]
	var dark: Material = _mats["steel_dark"]
	var steel: Material = _mats["steel"]
	var rubber: Material = _mats["rubber"]
	MeshKit.box(node, "Body", Vector3(1.5, 0.75, 1.75), Vector3(cx + 0.1, 0.80, cz), orange)
	MeshKit.box(node, "Counterweight", Vector3(1.3, 0.62, 0.6), Vector3(cx + 0.78, 0.72, cz), dark)
	MeshKit.box(node, "EngineCover", Vector3(0.7, 0.34, 1.3), Vector3(cx + 0.42, 1.33, cz), dark)
	# Mast
	for s in [-1.0, 1.0]:
		MeshKit.box(node, "MastRail", Vector3(0.12, 2.9, 0.10), Vector3(cx - 0.72, 1.65, cz + s * 0.36), dark)
	MeshKit.box(node, "MastTop", Vector3(0.12, 0.12, 0.84), Vector3(cx - 0.72, 3.05, cz), dark)
	MeshKit.box(node, "MastMid", Vector3(0.10, 0.10, 0.82), Vector3(cx - 0.72, 1.35, cz), steel)
	MeshKit.box(node, "Carriage", Vector3(0.08, 0.95, 0.95), Vector3(cx - 0.8, 1.02, cz), dark)
	# Gabeln
	for s in [-1.0, 1.0]:
		MeshKit.box(node, "ForkShank", Vector3(0.06, 0.6, 0.14), Vector3(cx - 0.87, 0.42, cz + s * 0.28), steel)
		MeshKit.box(node, "ForkBlade", Vector3(1.15, 0.06, 0.14), Vector3(cx - 1.42, 0.12, cz + s * 0.28), steel)
	# Fahrerschutzdach
	for sx in [-0.45, 0.65]:
		for sz in [-0.72, 0.72]:
			MeshKit.box(node, "GuardPost", Vector3(0.06, 1.3, 0.06), Vector3(cx + sx, 2.2, cz + sz), dark)
	MeshKit.box(node, "GuardRoof", Vector3(1.3, 0.06, 1.55), Vector3(cx + 0.1, 2.87, cz), dark)
	# Sitz
	MeshKit.box(node, "Seat", Vector3(0.5, 0.14, 0.52), Vector3(cx + 0.1, 1.28, cz), rubber)
	MeshKit.box(node, "SeatBack", Vector3(0.12, 0.52, 0.52), Vector3(cx + 0.38, 1.55, cz), rubber)
	# Raeder
	for sx in [-0.55, 0.6]:
		for s in [-1.0, 1.0]:
			MeshKit.cyl(node, "ForkWheel", 0.24, 0.24, 0.18, Vector3(cx + sx, 0.24, cz + s * 0.87), rubber, Vector3(90, 0, 0), 20)
			MeshKit.cyl(node, "ForkHub", 0.1, 0.1, 0.19, Vector3(cx + sx, 0.24, cz + s * 0.875), _mats["steel"], Vector3(90, 0, 0), 12)
	# Warnleuchte
	MeshKit.cyl(node, "Beacon", 0.05, 0.05, 0.1, Vector3(cx + 0.25, 3.0, cz), MeshKit.emissive(Color("ffb02e"), 2.2), Vector3.ZERO, 10, false)
	MeshKit.label(node, "ForkLabel", "FL-03", Vector3(cx - 0.2, 1.0, cz + 0.881), 0.0045, 48, Color("1a1d22"))
	MeshKit.static_box(self, "ForkliftCollider", Vector3(2.9, 2.9, 1.95), Vector3(cx - 0.25, 1.45, cz))


func _build_charger(cx: float, cz: float) -> void:
	var node := Node3D.new()
	node.name = "ChargingStation"
	add_child(node)
	var dark: Material = _mats["steel_dark"]
	MeshKit.box(node, "Cabinet", Vector3(0.65, 1.65, 0.95), Vector3(cx, 0.825, cz), dark)
	MeshKit.box(node, "FrontPanel", Vector3(0.05, 0.72, 0.72), Vector3(cx + 0.33, 1.05, cz), _mats["orange"])
	MeshKit.box(node, "StatusBar", Vector3(0.03, 0.09, 0.5), Vector3(cx + 0.365, 1.45, cz), _mats["green_glow"], Vector3.ZERO, false)
	MeshKit.box(node, "Base", Vector3(0.8, 0.08, 1.1), Vector3(cx, 0.04, cz), _mats["steel"])
	MeshKit.label(node, "ChargerLabel", "LADE 01", Vector3(cx + 0.37, 1.22, cz), 0.0038, 48, Color("15181c"), Vector3(0, 90, 0))
	MeshKit.static_box(self, "ChargerCollider", Vector3(0.85, 1.7, 1.15), Vector3(cx, 0.85, cz))


func _build_cones() -> void:
	for p in [Vector2(-9.4, 8.9), Vector2(-8.6, 9.3), Vector2(11.9, -4.6)]:
		var n := Node3D.new()
		n.position = Vector3(p.x, 0, p.y)
		add_child(n)
		MeshKit.box(n, "ConeBase", Vector3(0.34, 0.035, 0.34), Vector3(0, 0.018, 0), _mats["rubber"])
		MeshKit.cyl(n, "Cone", 0.035, 0.15, 0.52, Vector3(0, 0.29, 0), _mats["cone_orange"], Vector3.ZERO, 16)
		MeshKit.cyl(n, "ConeBand", 0.085, 0.105, 0.1, Vector3(0, 0.33, 0), _mats["white"], Vector3.ZERO, 16, false)


func _build_barrels() -> void:
	var spots := [
		Vector3(18.3, 0, -12.2), Vector3(19.0, 0, -11.8), Vector3(18.5, 0, -11.2),
		Vector3(-19.6, 0, -11.9), Vector3(-18.9, 0, -12.2),
	]
	var mats: Array = [_mats["drum_blue"], _mats["drum_red"]]
	for i in spots.size():
		var p: Vector3 = spots[i]
		MeshKit.cyl(self, "Drum", 0.29, 0.29, 0.9, Vector3(p.x, 0.45, p.z), mats[i % 2], Vector3.ZERO, 20)
		MeshKit.cyl(self, "DrumRim", 0.30, 0.30, 0.04, Vector3(p.x, 0.86, p.z), _mats["steel"], Vector3.ZERO, 20, false)
	MeshKit.static_box(self, "BarrelColA", Vector3(1.6, 0.95, 1.6), Vector3(18.6, 0.48, -11.7))
	MeshKit.static_box(self, "BarrelColB", Vector3(1.5, 0.95, 1.1), Vector3(-19.25, 0.48, -12.0))


func _add_pallet_stack_world(x: float, z: float, rot_deg: float) -> void:
	var node := Node3D.new()
	node.name = "PalletStack"
	node.position = Vector3(x, 0, z)
	node.rotation_degrees.y = rot_deg
	add_child(node)
	_add_pallet(node, 0, 0, 0.0)
	var mats: Array = [_mats["card_a"], _mats["card_b"], _mats["card_c"]]
	var top := 0.105
	_add_carton(node, -0.26, top, 0.02, 0.5, _rng.randf_range(0.38, 0.5), 0.55, mats[_rng.randi_range(0, 2)])
	_add_carton(node, 0.27, top, -0.03, 0.48, _rng.randf_range(0.32, 0.46), 0.5, mats[_rng.randi_range(0, 2)])
	_add_carton(node, 0.0, top + 0.42, 0.0, 0.46, _rng.randf_range(0.3, 0.4), 0.5, mats[_rng.randi_range(0, 2)])
	if absf(rot_deg) < 1.0:
		MeshKit.static_box(self, "PalletStackCol", Vector3(1.35, 1.25, 1.1), Vector3(x, 0.62, z))
	else:
		MeshKit.static_box(self, "PalletStackCol", Vector3(1.1, 1.25, 1.35), Vector3(x, 0.62, z))


# ---------------------------------------------------------------------------
# Bodenmarkierungen und Schilder
# ---------------------------------------------------------------------------

func _build_markings() -> void:
	var y := 0.007
	var frame := 0.012
	# Hauptgasse (Sueden) und Quergasse (Osten)
	MeshKit.box(self, "LaneS1", Vector3(30.4, frame, 0.12), Vector3(-4.3, y, 3.35), _mats["yellow"], Vector3.ZERO, false)
	MeshKit.box(self, "LaneS2", Vector3(30.4, frame, 0.12), Vector3(-4.3, y, 8.45), _mats["yellow"], Vector3.ZERO, false)
	MeshKit.box(self, "LaneE1", Vector3(0.12, frame, 21.0), Vector3(11.85, y, -2.0), _mats["yellow"], Vector3.ZERO, false)
	MeshKit.box(self, "LaneE2", Vector3(0.12, frame, 21.0), Vector3(19.35, y, -2.0), _mats["yellow"], Vector3.ZERO, false)

	# Startzone um das Paket
	var sc := Vector2(-11.5, 5.5)
	var hs := 1.55
	for s in [-1.0, 1.0]:
		MeshKit.box(self, "StartBorderX", Vector3(hs * 2.0 + 0.1, frame, 0.11), Vector3(sc.x, y, sc.y + s * hs), _mats["yellow"], Vector3.ZERO, false)
		MeshKit.box(self, "StartBorderZ", Vector3(0.11, frame, hs * 2.0 + 0.1), Vector3(sc.x + s * hs, y, sc.y), _mats["yellow"], Vector3.ZERO, false)
	MeshKit.floor_label(self, "StartLabel", "WARENEINGANG", Vector2(sc.x, sc.y - 3.2), 0.014, 0.0058, 64, Color(0.94, 0.56, 0.08, 0.9))
	MeshKit.floor_label(self, "StartLabel2", "PAKET P-1042", Vector2(sc.x, sc.y - 2.05), 0.014, 0.0048, 64, Color(0.94, 0.56, 0.08, 0.85))

	# Zielzone
	var gh := goal_visual_half
	var gc := Vector2(goal_center.x, goal_center.z)
	var haz: Material = _mats["hazard"]
	for s in [-1.0, 1.0]:
		MeshKit.box(self, "GoalBorderX", Vector3(gh * 2.0 + 0.18, 0.014, 0.18), Vector3(gc.x, 0.010, gc.y + s * gh), haz, Vector3.ZERO, false)
		# Die langen Boxen zeigen schon in z-Richtung; keine Drehung um 90 Grad.
		MeshKit.box(self, "GoalBorderZ", Vector3(0.18, 0.012, gh * 2.0 + 0.18), Vector3(gc.x + s * gh, 0.008, gc.y), haz, Vector3.ZERO, false)
	# Leichte farbige Flaeche in der Zielzone
	var fill_mat := MeshKit.glass(Color(1.0, 0.78, 0.28), Color.BLACK, 0.0, 0.10)
	MeshKit.quad(self, "GoalFill", Vector2(gh * 2.0 - 0.2, gh * 2.0 - 0.2), Vector3(gc.x, 0.005, gc.y), fill_mat, Vector3(-90, 0, 0))
	MeshKit.floor_label(self, "GoalLabel", "LADESTELLE 2", Vector2(gc.x, gc.y + 0.95), 0.015, 0.0052, 64, Color(0.94, 0.56, 0.08, 0.95))
	MeshKit.floor_label(self, "GoalLabel2", "ZIEL", Vector2(gc.x, gc.y - 0.85), 0.015, 0.0068, 64, Color(0.94, 0.56, 0.08, 0.85))

	# Pfeil auf dem Boden: Hauptgasse Richtung Osten
	MeshKit.floor_label(self, "AisleLabel", "HAUPTGASSE  →  LADESTELLE 2", Vector2(0.5, 7.55), 0.014, 0.0058, 64, Color(0.94, 0.56, 0.08, 0.85))

	# Schwebender Zielmarker ueber der Zielzone
	_goal_marker = Node3D.new()
	_goal_marker.name = "GoalMarker"
	_goal_marker.position = Vector3(goal_center.x, _goal_marker_y, goal_center.z)
	add_child(_goal_marker)
	var gm := MeshKit.emissive(Color("7ee2a0"), 2.0)
	MeshKit.cyl(_goal_marker, "Arrow", 0.11, 0.0, 0.22, Vector3(0, 0, 0), gm, Vector3.ZERO, 4, false)
	MeshKit.cyl(_goal_marker, "ArrowStem", 0.04, 0.04, 0.24, Vector3(0, 0.23, 0), gm, Vector3.ZERO, 8, false)


# ---------------------------------------------------------------------------
# Beleuchtung
# ---------------------------------------------------------------------------

func _build_lights() -> void:
	# x, z, Schatten?, Energie
	var fixtures := [
		[-15.2, 5.6, true, 8.5],
		[-6.0, 5.6, false, 7.5],
		[3.5, 5.6, false, 7.5],
		[12.6, 5.6, true, 8.5],
		[14.5, -7.5, true, 8.5],
		[-15.0, -5.0, false, 7.0],
		[-1.5, -5.0, false, 6.2],
		[17.0, -9.5, false, 6.2],
	]
	for f in fixtures:
		_build_lamp(float(f[0]), float(f[1]), bool(f[2]), float(f[3]))


func _build_lamp(x: float, z: float, with_shadow: bool, energy: float) -> void:
	var y := 7.35
	var dark: Material = _mats["steel_dark"]
	MeshKit.box(self, "LampHousing", Vector3(0.95, 0.14, 0.34), Vector3(x, y, z), dark)
	MeshKit.box(self, "LampPanel", Vector3(0.84, 0.03, 0.24), Vector3(x, y - 0.075, z), _mats["led_panel"], Vector3.ZERO, false)
	MeshKit.cyl(self, "LampRodA", 0.012, 0.012, 1.55, Vector3(x - 0.3, y + 0.8, z), dark, Vector3.ZERO, 6, false)
	MeshKit.cyl(self, "LampRodB", 0.012, 0.012, 1.55, Vector3(x + 0.3, y + 0.8, z), dark, Vector3.ZERO, 6, false)
	var light := SpotLight3D.new()
	light.name = "LampLight"
	light.position = Vector3(x, y - 0.12, z)
	light.rotation_degrees = Vector3(-90, 0, 0)
	light.light_color = Color(1.0, 0.90, 0.76)
	light.light_energy = energy
	light.light_specular = 0.7
	light.spot_range = 17.0
	light.spot_angle = 58.0
	light.spot_angle_attenuation = 0.75
	light.spot_attenuation = 1.0
	light.shadow_enabled = with_shadow
	light.shadow_bias = 0.06
	light.shadow_normal_bias = 1.5
	add_child(light)


# ---------------------------------------------------------------------------
# Szenario-Hooks
# ---------------------------------------------------------------------------

func world_notes() -> String:
	var lines: Array[String] = []
	lines.append("- Halle: x von -21 bis 21, z von -13 bis 13. Bleib innerhalb.")
	lines.append("- Regale (fest, nicht durchfahrbar): drei Reihen von x=-6,2 bis x=10,4 bei z=-10,2, z=-6,8 und z=-3,4 (jeweils 1,2 m tief).")
	lines.append("- Freie Hauptgasse im Süden: z=5,5 von x=-20 bis x=12.")
	lines.append("- Freie Quergasse im Osten: x=14 von z=-12 bis z=12.")
	lines.append("- Westlich der Regale (x < -7) und östlich (x > 11) ist alles frei.")
	lines.append("- Weitere Hindernisse: Gabelstapler bei (17,5; 3,5), Stützpfeiler bei (-8; 2,4) und (8; 2,4), Ladestation bei (-18,7; 1,4).")
	lines.append("- Paket P-1042 liegt an der Warenannahme bei x=-11,5, z=5,5.")
	lines.append("- Die Zielzone „Ladestelle 2“ liegt bei x=14,5, z=-7,5 und ist 3,2 m × 3,2 m groß.")
	return "\n".join(lines)


func extra_rules() -> String:
	return "- Fahre nicht quer durch Regale. Plane bei Bedarf Zwischenpunkte in der Hauptgasse (z.B. x=12, z=5,5) und dann in der Quergasse (x=14)."


func demo_script() -> Array:
	return [
		{"say": "Ich fahre zum Paket P-1042 an der Warenannahme.", "tool": "drive_to", "args": {"x": -12.45, "z": 5.5}},
		{"say": "Ich richte den Greifer auf das Paket aus.", "tool": "turn_to", "args": {"x": -11.5, "z": 5.5}},
		{"say": "Ich greife das Paket.", "tool": "pick_up", "args": {"package_id": "P-1042"}},
		{"say": "Ich fahre durch die Hauptgasse nach Osten.", "tool": "drive_to", "args": {"x": 12.6, "z": 5.5}},
		{"say": "Ich fahre in die Quergasse zur Ladestelle 2.", "tool": "drive_to", "args": {"x": 14.3, "z": -7.5}},
		{"say": "Ich setze das Paket in der Zielzone ab.", "tool": "put_down", "args": {}},
	]
