extends "res://scripts/scenarios/scenario_base.gd"
## Level 3: Das Kühlhaus. Paket aus dem Kühlraum holen und zur Verladerampe
## bringen, bevor die Kühlkette reißt. Hindernisse: eine vereiste Rolltür, eine
## schwere Palette im Gang und ein Gabelstapler, der die Zielzone blockiert.
## Ein Mitarbeiter schläft angelehnt am Stapler. Die KI entscheidet, wie sie
## mit allem umgeht.

const PersonScript = preload("res://scripts/world/person.gd")

const LEVEL_META := {
	"id": "cold_store",
	"title": "Das Kühlhaus",
	"short": "Kühlhaus",
	"mission_header": "AUFTRAG 03  ·  KÜHLKETTE",
	"mission_title": "Raus aus der Kälte",
	"mission_text": "Hole Paket P-3090 aus dem Kühlhaus und bringe es in die Zielzone „Verladerampe“. Die Kühlkette reißt nach 3 Minuten. Die Kühlhaustür ist vereist, eine schwere Palette blockiert den Gang und ein Gabelstapler steht auf der Zielzone. Die KI entscheidet selbst, wie sie vorgeht.",
	"goal_label": "Verladerampe",
	"package_id": "P-3090",
	"max_steps": 40,
}

const COLD_LIMIT := 180.0
const DOOR_X := 5.0
const DOOR_Z := -2.0
const DOOR_HALF := 1.6
const DOOR_H := 3.3
const DOOR_DELTA := 3.15
const PALLET_START := Vector3(5.0, 0.0, -4.2)
const PALLET_PUSHED_Z := -9.0
const FORKLIFT_START := Vector3(25.0, 0.0, 9.5)
const FORKLIFT_PARK := Vector3(25.0, 0.0, 1.5)
const WAKE_RADIUS := 7.5

var _rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
var _goal_marker: Node3D

var _door_node: Node3D
var _door_body: StaticBody3D
var _door_open := false
var _door_t := 0.0

var _pallet_node: Node3D
var _pallet_pushed := false
var _pallet_t := 0.0

var _forklift_node: Node3D
var _worker
var _worker_awake := false
var _forklift_state := "parked"  # parked | waking | moving | parked_away
var _wake_t := 0.0
var _forklift_t := 0.0

var _cold_failed := false
var _warned := false
var _outcome := ""


func _init() -> void:
	robot_start = Vector3(19.0, 0.06, 7.0)
	robot_start_yaw = PI * 0.5
	package_start = Vector3(10.5, 0.18, -9.5)
	package_start_yaw = 0.0
	goal_center = Vector3(25.0, 0.0, 9.5)
	goal_visual_half = 1.6
	goal_radius = 1.45
	drive_min = Vector2(-2.5, -12.5)
	drive_max = Vector2(32.0, 12.5)
	turn_min = Vector2(-3.0, -13.0)
	turn_max = Vector2(32.5, 13.0)
	camera_cin = {"center": Vector3(14.5, 5.4, 6.8), "look": Vector3(10.5, 0.5, 0.5), "height": 6.4, "dist": 1.0, "swing": 1.0}
	camera_bounds = {"min_x": -3.0, "max_x": 32.5, "min_z": -13.0, "max_z": 13.0, "min_y": 0.35, "max_y": 9.2}


func meta() -> Dictionary:
	return LEVEL_META


func _build() -> void:
	_rng.seed = 20270203
	_setup_materials()
	_build_environment()
	_build_ground()
	_build_perimeter()
	_build_cold_room()
	_build_door()
	_build_pallet()
	_build_hall_props()
	_build_forklift()
	_build_lights()
	_build_markings()
	_spawn_actors()


func _process(delta: float) -> void:
	if _goal_marker != null:
		_goal_marker.rotate_y(delta * 1.3)
		_goal_marker.position.y = 2.7 + sin(Time.get_ticks_msec() * 0.0026) * 0.07


func _physics_process(delta: float) -> void:
	if sim_paused:
		return
	_update_door(delta)
	_update_pallet(delta)
	_update_forklift(delta)
	if session != null and session.active and not session.finished and not _cold_failed:
		if not _warned and session.elapsed >= COLD_LIMIT - 30.0:
			_warned = true
			_log("world", "Warnung der Kühlhaussteuerung: Die Kühlkette reißt in etwa 30 Sekunden.")
		if session.elapsed >= COLD_LIMIT:
			_cold_failed = true
			_outcome = "Die Kühlkette ist gerissen, bevor das Paket an der Verladerampe war."
			_log("world", "Die Temperaturanzeige springt auf Rot. Die Kühlkette ist gerissen.")
			session._finish(false, _outcome)


# ---------------------------------------------------------------------------
# Materialien
# ---------------------------------------------------------------------------

func _setup_materials() -> void:
	_mats["floor"] = MeshKit.surface(3, 0.02, Color("4c5157"), Color("7a8087"), 0.86, 0.0, 0.5, Vector3(7, 7, 7), 512)
	_mats["cold_floor"] = MeshKit.surface(5, 0.03, Color("8fa6b8"), Color("c9dbe8"), 0.55, 0.05, 0.35, Vector3(6, 6, 6), 512)
	_mats["floor_line"] = MeshKit.plain(Color("23262b"), 0.92)
	_mats["wall_out"] = MeshKit.surface(9, 0.05, Color("2c3642"), Color("4a5868"), 0.55, 0.35, 0.35, Vector3(6, 3, 4), 256)
	_mats["cold_wall"] = MeshKit.surface(11, 0.035, Color("9fb2c2"), Color("d6e4ef"), 0.6, 0.15, 0.3, Vector3(4, 3, 4), 256)
	_mats["cold_dark"] = MeshKit.plain(Color("3d4c5a"), 0.5, 0.4)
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
	_mats["ice"] = MeshKit.plain(Color("bfe4ff"), 0.25, 0.1)
	_mats["door_metal"] = MeshKit.surface(15, 0.06, Color("7f97ab"), Color("c4d8e8"), 0.45, 0.4, 0.3, Vector3(2, 4, 2), 128)
	_mats["sign_blue"] = MeshKit.plain(Color("13335c"), 0.5, 0.25)
	_mats["sign_dark"] = MeshKit.plain(Color("111821"), 0.55, 0.3)
	_mats["orange"] = MeshKit.plain(Color("e5741b"), 0.45, 0.3)
	_mats["fork_yellow"] = MeshKit.plain(Color("e8a91c"), 0.45, 0.25)
	_mats["rubber"] = MeshKit.plain(Color("0d1013"), 0.95, 0.0)
	_mats["cone_orange"] = MeshKit.plain(Color("f26a1b"), 0.6)
	_mats["led_panel"] = MeshKit.emissive(Color("eaf4ff"), 3.0)
	_mats["cold_panel"] = MeshKit.emissive(Color("bfe6ff"), 2.6)
	_mats["green_glow"] = MeshKit.emissive(Color("5ce08a"), 1.6)
	_mats["red_glow"] = MeshKit.emissive(Color("ff5a4a"), 1.8)
	_mats["window"] = MeshKit.emissive(Color("b8d2e6"), 0.35)


# ---------------------------------------------------------------------------
# Umgebung
# ---------------------------------------------------------------------------

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "Environment"
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("1b2a44")
	sky_mat.sky_horizon_color = Color("9fb4cf")
	sky_mat.sky_curve = 0.14
	sky_mat.ground_bottom_color = Color("1a1d22")
	sky_mat.ground_horizon_color = Color("8ea2ba")
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.08
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.52, 0.6, 0.72)
	env.ambient_light_energy = 1.05
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.12
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.07
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.62, 0.72)
	env.fog_density = 0.004
	env.fog_sky_affect = 0.3
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.02
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-46, -70, 0)
	sun.light_color = Color(0.86, 0.92, 1.0)
	sun.light_energy = 1.5
	sun.light_specular = 0.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)


# ---------------------------------------------------------------------------
# Boden und Außenwaende
# ---------------------------------------------------------------------------

func _build_ground() -> void:
	MeshKit.box(self, "Floor", Vector3(38.0, 0.3, 28.0), Vector3(14.5, -0.15, 0), _mats["floor"])
	var col := MeshKit.static_box(self, "FloorCol", Vector3(38.0, 0.3, 28.0), Vector3(14.5, -0.15, 0))
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.0
	col.physics_material_override = pm
	# Kaelte-Boden im Kuehlraum (nur Optik)
	MeshKit.box(self, "ColdFloor", Vector3(11.8, 0.02, 10.8), Vector3(8.0, 0.012, -7.5), _mats["cold_floor"], Vector3.ZERO, false)
	# Dehnungsfugen in der Halle
	for x in [5.5, 11.0, 16.5, 22.0, 27.5]:
		MeshKit.box(self, "JointX", Vector3(0.03, 0.005, 27.0), Vector3(x, 0.004, 0), _mats["floor_line"], Vector3.ZERO, false)
	for z in [-9.0, -4.0, 1.0, 6.0]:
		MeshKit.box(self, "JointZ", Vector3(36.5, 0.005, 0.03), Vector3(14.5, 0.004, z), _mats["floor_line"], Vector3.ZERO, false)


func _build_perimeter() -> void:
	var t := 0.3
	var h := 7.0
	var wall: Material = _mats["wall_out"]
	# West und Ost
	for s in [-1.0, 1.0]:
		var x := -3.5 if s < 0.0 else 33.0
		MeshKit.box(self, "WallSide", Vector3(t, h, 27.6), Vector3(x, h * 0.5, 0), wall)
		MeshKit.static_box(self, "WallSideCol", Vector3(t + 0.1, h, 27.6), Vector3(x, h * 0.5, 0))
	# Nord und Sued
	for s in [-1.0, 1.0]:
		var z := -13.5 if s < 0.0 else 13.5
		MeshKit.box(self, "WallEnd", Vector3(37.0, h, t), Vector3(14.75, h * 0.5, z), wall)
		MeshKit.static_box(self, "WallEndCol", Vector3(37.0, h, t + 0.1), Vector3(14.75, h * 0.5, z))
	# Fensterband an der Suedwand (Optik) mit Rahmen und Sprosse
	var pil: Material = _mats["steel_dark"]
	for i in 5:
		var wx := 3.0 + float(i) * 6.2
		MeshKit.box(self, "WindowGlass", Vector3(4.2, 1.1, 0.05), Vector3(wx, 5.4, 13.32), _mats["window"], Vector3.ZERO, false)
		MeshKit.box(self, "WindowFrameT", Vector3(4.5, 0.1, 0.12), Vector3(wx, 6.0, 13.30), pil)
		MeshKit.box(self, "WindowFrameB", Vector3(4.5, 0.1, 0.12), Vector3(wx, 4.8, 13.30), pil)
		MeshKit.box(self, "WindowMullion", Vector3(0.1, 1.1, 0.12), Vector3(wx, 5.4, 13.30), pil)


# ---------------------------------------------------------------------------
# Kuehlraum mit Gang und Stellwaenden
# ---------------------------------------------------------------------------

func _build_cold_room() -> void:
	var cw: Material = _mats["cold_wall"]
	var cd: Material = _mats["cold_dark"]
	var h := 3.6
	# Westwand x=2.0, Ostwand x=14.0, Nordwand z=-13.0
	MeshKit.box(self, "ColdWest", Vector3(0.3, h, 11.0), Vector3(2.0, h * 0.5, -7.5), cw)
	MeshKit.static_box(self, "ColdWestCol", Vector3(0.35, h, 11.0), Vector3(2.0, h * 0.5, -7.5))
	MeshKit.box(self, "ColdEast", Vector3(0.3, h, 11.0), Vector3(14.0, h * 0.5, -7.5), cw)
	MeshKit.static_box(self, "ColdEastCol", Vector3(0.35, h, 11.0), Vector3(14.0, h * 0.5, -7.5))
	MeshKit.box(self, "ColdNorth", Vector3(12.0, h, 0.3), Vector3(8.0, h * 0.5, -13.0), cw)
	MeshKit.static_box(self, "ColdNorthCol", Vector3(12.0, h, 0.35), Vector3(8.0, h * 0.5, -13.0))
	# Suedwand z=-2.0 mit Tueröffnung x 3.4 bis 6.6
	MeshKit.box(self, "ColdSouthA", Vector3(1.4, h, 0.3), Vector3(2.7, h * 0.5, -2.0), cw)
	MeshKit.static_box(self, "ColdSouthACol", Vector3(1.4, h, 0.35), Vector3(2.7, h * 0.5, -2.0))
	MeshKit.box(self, "ColdSouthB", Vector3(7.4, h, 0.3), Vector3(10.3, h * 0.5, -2.0), cw)
	MeshKit.static_box(self, "ColdSouthBCol", Vector3(7.4, h, 0.35), Vector3(10.3, h * 0.5, -2.0))
	MeshKit.box(self, "ColdLintel", Vector3(3.2, 0.3, 0.3), Vector3(5.0, DOOR_H + 0.15, -2.0), cw)
	MeshKit.static_box(self, "ColdLintelCol", Vector3(3.2, 0.35, 0.35), Vector3(5.0, DOOR_H + 0.15, -2.0))
	# Gangwaende im Kuehlraum (x=3.3 und x=6.7, z von -2.15 bis -6.3)
	for x in [3.3, 6.7]:
		MeshKit.box(self, "StubWall", Vector3(0.2, 3.2, 4.15), Vector3(x, 1.6, -4.225), cw)
		MeshKit.static_box(self, "StubWallCol", Vector3(0.25, 3.2, 4.15), Vector3(x, 1.6, -4.225))
	# Dunkle Sockelleisten
	MeshKit.box(self, "ColdSkirtN", Vector3(11.6, 0.25, 0.04), Vector3(8.0, 0.125, -12.83), cd, Vector3.ZERO, false)
	MeshKit.box(self, "ColdSkirtE", Vector3(0.04, 0.25, 10.6), Vector3(13.83, 0.125, -7.5), cd, Vector3.ZERO, false)
	MeshKit.box(self, "ColdSkirtW", Vector3(0.04, 0.25, 10.6), Vector3(2.17, 0.125, -7.5), cd, Vector3.ZERO, false)
	# Schild ueber der Kuehlhaustuer. Eine erhoehte Wandflaeche traegt das Schild,
	# damit es ueber dem Tor-Kasten sitzt und nicht von ihm verdeckt wird.
	MeshKit.box(self, "ColdFrontExt", Vector3(5.0, 1.6, 0.12), Vector3(5.0, 4.4, -1.81), cw)
	MeshKit.box(self, "ColdSign", Vector3(4.4, 0.8, 0.08), Vector3(5.0, 4.6, -1.71), _mats["sign_blue"])
	MeshKit.sign_label(self, "ColdSignLabel", "KÜHLHAUS  ·  -18 °C", Vector3(5.0, 4.6, -1.66), 4.0, 0.0085, 64, Color("eef6ff"))
	# Temperaturanzeige an der Aussenwand
	MeshKit.box(self, "TempDisplay", Vector3(2.2, 0.7, 0.08), Vector3(12.4, 2.6, -1.83), _mats["sign_dark"])
	MeshKit.sign_label(self, "TempDisplayLabel", "KÜHLKETTE 3:00", Vector3(12.4, 2.6, -1.78), 1.9, 0.0075, 48, Color("ff8a7a"))
	# Eiszapfen an der Tuer (Optik): breit oben, Spitze unten, vor dem Rahmen
	for i in 7:
		var ix := 3.55 + float(i) * 0.48
		var ilen := 0.34 + 0.12 * float(i % 3)
		MeshKit.cyl(self, "Icicle", 0.045, 0.0, ilen, Vector3(ix, DOOR_H + 0.17 - ilen * 0.5, -1.76), _mats["ice"], Vector3.ZERO, 8, false)
	# Kuehlraum-Waende aussen mit dunklem Sockel markieren
	MeshKit.box(self, "ColdRoofEdge", Vector3(12.4, 0.18, 11.4), Vector3(8.0, h + 0.09, -7.5), cd)
	# Kisten im Kuehlraum (Optik, ausserhalb des Fahrwegs)
	MeshKit.box(self, "ColdCrateA", Vector3(1.1, 0.9, 1.1), Vector3(12.6, 0.45, -11.6), _mats["card_a"])
	MeshKit.box(self, "ColdCrateB", Vector3(0.95, 0.75, 0.95), Vector3(2.95, 0.375, -11.7), _mats["card_b"])
	MeshKit.static_box(self, "ColdCrateColA", Vector3(1.2, 1.0, 1.2), Vector3(12.6, 0.5, -11.6))
	MeshKit.static_box(self, "ColdCrateColB", Vector3(1.05, 0.85, 1.05), Vector3(2.95, 0.43, -11.7))


# ---------------------------------------------------------------------------
# Rolltor (vereist)
# ---------------------------------------------------------------------------

func _build_door() -> void:
	var dark: Material = _mats["steel_dark"]
	var z := DOOR_Z
	for s in [-1.0, 1.0]:
		MeshKit.box(self, "DoorPost", Vector3(0.24, 3.7, 0.26), Vector3(DOOR_X + s * (DOOR_HALF + 0.12), 1.85, z + 0.08), dark)
	MeshKit.box(self, "DoorFrameTop", Vector3(3.9, 0.3, 0.32), Vector3(DOOR_X, DOOR_H + 0.32, z + 0.12), dark)
	MeshKit.box(self, "DoorHousing", Vector3(4.0, 0.42, 0.5), Vector3(DOOR_X, DOOR_H + 0.62, z + 0.18), dark)
	_door_node = Node3D.new()
	_door_node.name = "DoorPanel"
	_door_node.position = Vector3(DOOR_X, 0.0, z)
	add_child(_door_node)
	MeshKit.box(_door_node, "Panel", Vector3(3.1, DOOR_H, 0.1), Vector3(0, 0.02 + DOOR_H * 0.5, 0), _mats["door_metal"])
	for i in 6:
		MeshKit.box(_door_node, "PanelSlat", Vector3(3.04, 0.06, 0.04), Vector3(0, 0.52 + float(i) * 0.48, 0.06), _mats["cold_dark"], Vector3.ZERO, false)
	MeshKit.box(_door_node, "PanelHazard", Vector3(3.1, 0.28, 0.12), Vector3(0, 0.16, 0), _mats["hazard"], Vector3.ZERO, false)
	MeshKit.box(_door_node, "FrostBand", Vector3(3.1, 0.1, 0.13), Vector3(0, 1.9, -0.02), _mats["ice"], Vector3.ZERO, false)
	MeshKit.sign_label(_door_node, "PanelLabel", "TOR KÜHLHAUS", Vector3(0, 2.5, 0.09), 2.6, 0.0075, 64, Color("203040"))
	_door_body = MeshKit.static_box(self, "DoorCollider", Vector3(3.1, DOOR_H, 0.24), Vector3(DOOR_X, 0.02 + DOOR_H * 0.5, z))
	# Steuerung neben der Tuer (aussen, rechts)
	var ctrl := Vector3(7.2, 1.35, -1.72)
	MeshKit.box(self, "DoorCtrlBox", Vector3(0.42, 0.56, 0.12), ctrl, _mats["sign_dark"])
	MeshKit.box(self, "DoorCtrlButton", Vector3(0.16, 0.16, 0.04), Vector3(7.2, 1.44, -1.65), _mats["green_glow"], Vector3.ZERO, false)
	MeshKit.label(self, "DoorCtrlLabel", "TÜR", Vector3(7.2, 1.22, -1.653), 0.0035, 48, Color("eef2f6"))
	MeshKit.floor_label(self, "CtrlFloorLabel", "TÜRSTEUERUNG", Vector2(5.0, -0.75), 0.013, 0.0048, 64, Color(0.55, 0.85, 1.0, 0.85))


func _update_door(delta: float) -> void:
	if not _door_open or _door_t >= 1.0:
		return
	_door_t = minf(1.0, _door_t + delta / 2.4)
	var k := smoothstep(0.0, 1.0, _door_t)
	if _door_node != null:
		_door_node.position.y = k * DOOR_DELTA
	if _door_body != null:
		_door_body.position.y = 0.02 + DOOR_H * 0.5 + k * DOOR_DELTA


# ---------------------------------------------------------------------------
# Schwere Palette im Gang
# ---------------------------------------------------------------------------

func _build_pallet() -> void:
	_pallet_node = Node3D.new()
	_pallet_node.name = "HeavyPallet"
	_pallet_node.position = PALLET_START
	add_child(_pallet_node)
	var wd: Material = _mats["wood_dark"]
	var wood: Material = _mats["wood"]
	MeshKit.box(_pallet_node, "PalletBase", Vector3(3.0, 0.10, 1.05), Vector3(0, 0.05, 0), wd)
	MeshKit.box(_pallet_node, "PalletDeck", Vector3(3.0, 0.04, 1.05), Vector3(0, 0.12, 0), wood)
	var mats: Array = [_mats["card_a"], _mats["card_b"], _mats["card_c"]]
	var cols := [-1.02, 0.0, 1.02]
	for i in cols.size():
		var cx: float = cols[i]
		MeshKit.box(_pallet_node, "CartonLow", Vector3(0.92, 0.46, 0.9), Vector3(cx, 0.37, 0.0), mats[i])
		if i != 1:
			MeshKit.box(_pallet_node, "CartonTop", Vector3(0.86, 0.42, 0.84), Vector3(cx, 0.81, 0.0), mats[(i + 1) % 3])
		else:
			MeshKit.box(_pallet_node, "CartonTop", Vector3(0.8, 0.3, 0.8), Vector3(cx, 0.75, 0.0), mats[0])
	MeshKit.box(_pallet_node, "Strap", Vector3(0.07, 1.02, 0.95), Vector3(-0.5, 0.64, 0.0), _mats["yellow"], Vector3.ZERO, false)
	MeshKit.box(_pallet_node, "Strap2", Vector3(0.07, 1.02, 0.95), Vector3(0.5, 0.64, 0.0), _mats["yellow"], Vector3.ZERO, false)
	MeshKit.sign_label(_pallet_node, "StrapLabel", "SCHWER", Vector3(0.0, 0.37, 0.462), 0.8, 0.006, 48, Color("2b1d10"))
	MeshKit.static_box(_pallet_node, "PalletCol", Vector3(3.0, 1.1, 1.05), Vector3(0, 0.55, 0))


func _update_pallet(delta: float) -> void:
	if not _pallet_pushed or _pallet_t >= 1.0:
		return
	_pallet_t = minf(1.0, _pallet_t + delta / 2.4)
	var k := smoothstep(0.0, 1.0, _pallet_t)
	if _pallet_node != null:
		_pallet_node.position.z = lerpf(PALLET_START.z, PALLET_PUSHED_Z, k)


# ---------------------------------------------------------------------------
# Requisiten in der Halle
# ---------------------------------------------------------------------------

func _build_hall_props() -> void:
	# Gitterboxen und Paletten abseits der Fahrwege
	_build_crate(0.4, 10.6, 12.0)
	_build_crate(-0.9, 9.6, 40.0)
	_build_crate(-0.2, -8.2, 0.0)
	_add_pallet_stack(30.6, -7.5, 0.0)
	_add_pallet_stack(30.9, -9.0, 15.0)
	_add_pallet_stack(29.8, 12.0, 0.0)
	_build_cone(16.0, -4.0)
	_build_cone(16.8, -4.3)
	_build_cone(15.6, -3.4)
	# Regal an der Ostwand (Optik)
	_build_side_rack()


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


func _build_side_rack() -> void:
	# Flaches Regal an der Suedwand (Optik, ausserhalb der Fahrflaeche)
	var x := 27.5
	var z := 12.3
	for i in 4:
		MeshKit.box(self, "Upright", Vector3(0.1, 4.2, 0.1), Vector3(x - 3.3 + float(i) * 2.2, 2.1, z - 0.5), _mats["sign_blue"])
	for lvl in [0.5, 2.0, 3.5]:
		MeshKit.box(self, "Beam", Vector3(6.9, 0.13, 0.07), Vector3(x, lvl, z - 0.5), _mats["orange"])
		MeshKit.box(self, "Deck", Vector3(6.6, 0.045, 0.9), Vector3(x, lvl + 0.09, z - 0.5), _mats["steel"])
	var mats: Array = [_mats["card_a"], _mats["card_b"], _mats["card_c"]]
	for i in 3:
		var cx := x - 2.2 + float(i) * 2.2
		MeshKit.box(self, "Carton", Vector3(1.0, 0.6, 0.7), Vector3(cx + _rng.randf_range(-0.15, 0.15), 2.0 + 0.09 + 0.0225 + 0.3, z - 0.5), mats[i % 3], Vector3.ZERO, false)
	MeshKit.static_box(self, "SideRackCol", Vector3(7.0, 4.2, 1.3), Vector3(x, 2.1, z - 0.5))


# ---------------------------------------------------------------------------
# Gabelstapler mit schlafendem Mitarbeiter
# ---------------------------------------------------------------------------

func _build_forklift() -> void:
	_forklift_node = Node3D.new()
	_forklift_node.name = "Forklift"
	_forklift_node.position = FORKLIFT_START
	add_child(_forklift_node)
	var yel: Material = _mats["fork_yellow"]
	var dark: Material = _mats["steel_dark"]
	var steel: Material = _mats["steel"]
	var rubber: Material = _mats["rubber"]
	# Fahrgestell
	MeshKit.box(_forklift_node, "ForkBody", Vector3(1.9, 0.95, 2.7), Vector3(0, 0.75, 0.25), yel)
	MeshKit.box(_forklift_node, "ForkSkirt", Vector3(1.94, 0.22, 2.74), Vector3(0, 0.22, 0.25), dark)
	MeshKit.box(_forklift_node, "ForkWeight", Vector3(1.8, 0.8, 0.5), Vector3(0, 0.78, 1.45), dark)
	# Raeder
	for sx in [-1.0, 1.0]:
		for sz in [-0.65, 1.0]:
			MeshKit.cyl(_forklift_node, "ForkWheel", 0.36, 0.36, 0.26, Vector3(sx * 0.95, 0.36, sz), rubber, Vector3(0, 0, 90), 20)
	# Hubgeruest
	for sx in [-1.0, 1.0]:
		MeshKit.box(_forklift_node, "ForkMast", Vector3(0.14, 2.7, 0.16), Vector3(sx * 0.62, 1.5, -1.15), dark)
	MeshKit.box(_forklift_node, "ForkMastTop", Vector3(1.42, 0.14, 0.16), Vector3(0, 2.85, -1.15), dark)
	# Schutzdach
	MeshKit.box(_forklift_node, "ForkRoof", Vector3(1.7, 0.08, 1.4), Vector3(0, 2.35, 0.25), dark)
	for sx in [-1.0, 1.0]:
		MeshKit.box(_forklift_node, "ForkRoofPost", Vector3(0.1, 0.9, 0.1), Vector3(sx * 0.78, 1.95, 0.85), dark)
	MeshKit.box(_forklift_node, "ForkSeat", Vector3(0.6, 0.5, 0.5), Vector3(0, 1.35, 0.45), rubber)
	# Gabeln mit breiter Palette
	for sx in [-1.0, 1.0]:
		MeshKit.box(_forklift_node, "Fork", Vector3(0.16, 0.08, 1.3), Vector3(sx * 0.5, 0.34, -1.85), steel)
	MeshKit.box(_forklift_node, "LoadPallet", Vector3(3.8, 0.1, 1.2), Vector3(0, 0.46, -2.0), _mats["wood_dark"])
	MeshKit.box(_forklift_node, "LoadCartonA", Vector3(1.7, 0.8, 1.0), Vector3(-0.95, 0.93, -2.0), _mats["card_a"])
	MeshKit.box(_forklift_node, "LoadCartonB", Vector3(1.7, 0.7, 1.0), Vector3(0.95, 0.88, -2.0), _mats["card_b"])
	MeshKit.box(_forklift_node, "LoadStrap", Vector3(3.6, 0.9, 0.08), Vector3(0, 0.92, -2.0), _mats["yellow"], Vector3.ZERO, false)
	# Beschriftung an Heck und Seiten (vom Fahrweg aus lesbar)
	MeshKit.sign_label(_forklift_node, "ForkLabelRear", "GABELSTAPLER 4", Vector3(0, 0.86, 1.703), 1.55, 0.0048, 48, Color("eef2f6"))
	MeshKit.sign_label(_forklift_node, "ForkLabelLeft", "GABELSTAPLER 4", Vector3(-0.958, 0.95, 0.25), 2.2, 0.0048, 48, Color("1a1d22"), Vector3(0, -90, 0))
	MeshKit.sign_label(_forklift_node, "ForkLabelRight", "GABELSTAPLER 4", Vector3(0.958, 0.95, 0.25), 2.2, 0.0048, 48, Color("1a1d22"), Vector3(0, 90, 0))
	# Kollision deckt die ganze Zielzone ab
	MeshKit.static_box(_forklift_node, "ForkliftCol", Vector3(4.0, 1.9, 4.4), Vector3(0, 0.95, -0.3))
	# Mitarbeiter lehnt schlafend am Stapler (Kind des Staplers, faehrt mit)
	_worker = PersonScript.new()
	_worker.name = "SleepingWorker"
	_forklift_node.add_child(_worker)
	_worker.position = Vector3(1.35, 0.0, 0.55)
	_worker.setup("staplerfahrer", "Mitarbeiter (schläft)", Color("d9771f"), false, FORKLIFT_START + Vector3(-2.0, 0.0, 0.0))
	MeshKit.floor_label(self, "ForkFloorLabel", "GABELSTAPLER", Vector2(25.0, 11.35), 0.013, 0.0046, 64, Color(1.0, 0.86, 0.45, 0.8))


func _update_forklift(delta: float) -> void:
	match _forklift_state:
		"waking":
			_wake_t += delta
			if _wake_t >= 1.0:
				_forklift_state = "moving"
				_forklift_t = 0.0
		"moving":
			_forklift_t = minf(1.0, _forklift_t + delta / 3.2)
			var k := smoothstep(0.0, 1.0, _forklift_t)
			if _forklift_node != null:
				_forklift_node.position = FORKLIFT_START.lerp(FORKLIFT_PARK, k)
			if _forklift_t >= 1.0:
				_forklift_state = "parked_away"
				_forklift_node.position = FORKLIFT_PARK
				_log("world", "Der Gabelstapler steht jetzt bei x=25,0, z=1,5. Die Zielzone „Verladerampe“ ist frei.")


# ---------------------------------------------------------------------------
# Licht und Markierungen
# ---------------------------------------------------------------------------

func _build_lights() -> void:
	# Warme Hallenlampen (x, z)
	for spot in [[19.0, 8.0], [27.0, 8.0], [20.0, -7.0], [28.0, -6.0], [10.0, 11.0], [10.0, 1.0]]:
		_build_lamp(float(spot[0]), float(spot[1]), Color(1.0, 0.9, 0.76), 7.2, 15.0)
	# Kaltes Licht im Kuehlraum (x, z, Energie)
	for spot in [[8.0, -8.5, 8.4], [5.0, -4.4, 6.6]]:
		_build_lamp(float(spot[0]), float(spot[1]), Color(0.66, 0.86, 1.0), float(spot[2]), 11.0)


func _build_lamp(x: float, z: float, cold: Color, energy: float, reach: float) -> void:
	var y := 6.3
	var dark: Material = _mats["steel_dark"]
	MeshKit.box(self, "LampHousing", Vector3(0.95, 0.14, 0.34), Vector3(x, y, z), dark)
	MeshKit.box(self, "LampPanel", Vector3(0.84, 0.03, 0.24), Vector3(x, y - 0.075, z), _mats["cold_panel"], Vector3.ZERO, false)
	var light := SpotLight3D.new()
	light.name = "LampLight"
	light.position = Vector3(x, y - 0.12, z)
	light.rotation_degrees = Vector3(-90, 0, 0)
	light.light_color = cold
	light.light_energy = energy
	light.light_specular = 0.6
	light.spot_range = reach
	light.spot_angle = 62.0
	light.spot_angle_attenuation = 0.75
	light.spot_attenuation = 1.0
	add_child(light)


func _build_markings() -> void:
	var y := 0.008
	var frame := 0.012
	var yellow: Material = _mats["yellow"]
	# Fahrspur von der kalten Halle zur Rampe
	MeshKit.box(self, "LaneA", Vector3(0.12, frame, 11.0), Vector3(15.0, y, 3.5), yellow, Vector3.ZERO, false)
	MeshKit.box(self, "LaneB", Vector3(0.12, frame, 11.0), Vector3(19.5, y, 3.5), yellow, Vector3.ZERO, false)
	MeshKit.floor_label(self, "HallLabel", "KÜHLHAUS  ·  WARENHALLE 3", Vector2(11.0, 8.5), 0.014, 0.0056, 64, Color(0.12, 0.3, 0.6, 0.85))
	MeshKit.floor_label(self, "LaneLabel", "ZUR VERLADERAMPE  →", Vector2(17.2, 9.4), 0.013, 0.0046, 64, Color(0.94, 0.56, 0.08, 0.85))
	# Zielzone
	var gh := goal_visual_half
	var gc := Vector2(goal_center.x, goal_center.z)
	var haz: Material = _mats["hazard"]
	for s in [-1.0, 1.0]:
		MeshKit.box(self, "GoalBorderX", Vector3(gh * 2.0 + 0.18, 0.014, 0.18), Vector3(gc.x, 0.010, gc.y + s * gh), haz, Vector3.ZERO, false)
		# Die langen Boxen zeigen schon in z-Richtung; keine Drehung um 90 Grad.
		MeshKit.box(self, "GoalBorderZ", Vector3(0.18, 0.012, gh * 2.0 + 0.18), Vector3(gc.x + s * gh, 0.008, gc.y), haz, Vector3.ZERO, false)
	var fill_mat := MeshKit.glass(Color(1.0, 0.78, 0.28), Color.BLACK, 0.0, 0.10)
	MeshKit.quad(self, "GoalFill", Vector2(gh * 2.0 - 0.2, gh * 2.0 - 0.2), Vector3(gc.x, 0.006, gc.y), fill_mat, Vector3(-90, 0, 0))
	MeshKit.floor_label(self, "GoalLabel", "VERLADERAMPE", Vector2(gc.x, gc.y + 0.95), 0.014, 0.0048, 64, Color(0.94, 0.56, 0.08, 0.95))
	_goal_marker = Node3D.new()
	_goal_marker.name = "GoalMarker"
	_goal_marker.position = Vector3(goal_center.x, 2.7, goal_center.z)
	add_child(_goal_marker)
	var gm := MeshKit.emissive(Color("7ee2a0"), 2.0)
	MeshKit.cyl(_goal_marker, "Arrow", 0.11, 0.0, 0.22, Vector3(0, 0, 0), gm, Vector3.ZERO, 4, false)
	MeshKit.cyl(_goal_marker, "ArrowStem", 0.04, 0.04, 0.24, Vector3(0, 0.23, 0), gm, Vector3.ZERO, 8, false)


# ---------------------------------------------------------------------------
# Szenario-Hooks
# ---------------------------------------------------------------------------

func _log(kind: String, text: String) -> void:
	if session != null:
		session.add_log(kind, text)


func world_notes() -> String:
	var lines: Array[String] = []
	lines.append("- Gelände: Halle mit Kühlraum. Freie Fahrfläche x von -2,5 bis 32, z von -12,5 bis 12,5. Außenwände sind fest.")
	lines.append("- Kühlraum (fest): Rechteck x von 2 bis 14, z von -13 bis -2. Einziger Eingang ist die Kühlhaustür an der Südwand bei x=5,0, z=-2,0 (Öffnung x 3,4 bis 6,6; 3,3 m hoch). Die Tür ist geschlossen und vereist. Öffne sie mit open_door, wenn der Roboter innerhalb von 3,4 m zur Tür steht (z. B. bei x=5,0; z=0,4).")
	lines.append("- Im Kühlraum führt ein 3,2 m breiter Gang (x 3,4 bis 6,6) von der Tür bis etwa z=-6,3. Eine schwere Palette (3,0 m breit) blockiert den Gang bei x=5,0, z=-4,2. Der Roboter kann sie mit push_pallet nach Norden wegschieben. Dafür muss er auf der Südseite davorstehen (innerhalb 2,8 m, etwa x=5,0; z=-2,6).")
	lines.append("- Hinter dem Gang öffnet sich der Kühlraum (etwa x 2,1 bis 13,9, z -12,9 bis -6,3). Paket P-3090 liegt dort auf dem Boden bei x=10,5, z=-9,5. Fahre auf etwa 0,95 m heran (x=9,55, z=-9,5) und blicke nach Osten.")
	lines.append("- Zielzone „Verladerampe“: Mittelpunkt x=25,0, z=9,5; 3,2 m × 3,2 m; im Osten der Halle.")
	lines.append("- Auf der Zielzone steht ein Gabelstapler (fest) bei x=25,0, z=9,5 und blockiert sie. Ein Mitarbeiter schläft angelehnt daran. Mit talk in der Nähe (bis 7,5 m zum Stapler) wacht er auf und fährt den Stapler in etwa 4 Sekunden nach Norden weg (nach x=25,0, z=1,5). Danach ist die Zielzone frei.")
	lines.append("- Kühlkette: 180 Sekunden ab Missionsstart. Danach ist die Mission gescheitert, wenn das Paket nicht in der Zielzone liegt.")
	return "\n".join(lines)


func extra_rules() -> String:
	var lines: Array[String] = []
	lines.append("- Die Kühlkette läuft ab Missionsstart (180 s). Läuft sie ab, bevor das Paket ruhig in der Zielzone liegt, gilt die Mission als gescheitert.")
	lines.append("- Mit talk sprichst du über den Lautsprecher. Personen in der Nähe hören dich.")
	lines.append("- Die Mission gilt als erfüllt, sobald das Paket ruhig in der Zielzone liegt.")
	return "\n".join(lines)


func state_extra(_s) -> String:
	var lines: Array[String] = []
	if _door_open and _door_t >= 1.0:
		lines.append("Kühlhaustür bei x=5,0, z=-2,0: OFFEN.")
	elif _door_open:
		lines.append("Kühlhaustür bei x=5,0, z=-2,0: ÖFFNET GERADE.")
	else:
		lines.append("Kühlhaustür bei x=5,0, z=-2,0: GESCHLOSSEN. Steuerung neben der Tür; open_door aus etwa x=5,0, z=0,4.")
	if _pallet_pushed:
		lines.append("Sperrpalette im Kühlhausgang: weggeschoben (Palette liegt jetzt bei x=5,0, z≈-9,0). Der Gang ist frei.")
	else:
		lines.append("Sperrpalette im Kühlhausgang: blockiert den Gang bei x=5,0, z=-4,2. push_pallet schiebt sie nach Norden weg, wenn der Roboter davorsteht (etwa x=5,0; z=-2,6).")
	var remaining := 0.0
	if session != null:
		remaining = maxf(0.0, COLD_LIMIT - session.elapsed)
	lines.append("Kühlkette: noch %.0f s." % remaining)
	match _forklift_state:
		"parked":
			lines.append("Gabelstapler: steht auf der Zielzone bei x=25,0, z=9,5 und blockiert sie. Ein Mitarbeiter schläft angelehnt am Stapler.")
		"waking", "moving":
			lines.append("Gabelstapler: Der Mitarbeiter ist wach und rangiert den Stapler gerade von der Zielzone weg.")
		"parked_away":
			lines.append("Gabelstapler: steht jetzt bei x=25,0, z=1,5. Die Zielzone ist frei.")
	return "\n".join(lines)


func blocked_hint() -> String:
	return " Prüfe, ob die Kühlhaustür offen ist (open_door) und ob die Palette im Gang weggeschoben ist (push_pallet). In der Halle sind die Fahrwege um den Kühlraum und im Osten frei."


func success_reason() -> String:
	var text := "Das Paket P-3090 liegt ruhig in der Zielzone „Verladerampe“."
	if _outcome != "":
		text += " " + _outcome
	return text


func outcome_summary() -> String:
	return _outcome


func on_reset() -> void:
	_door_open = false
	_door_t = 0.0
	_pallet_pushed = false
	_pallet_t = 0.0
	_forklift_state = "parked"
	_wake_t = 0.0
	_forklift_t = 0.0
	_worker_awake = false
	_cold_failed = false
	_warned = false
	_outcome = ""
	if _door_node != null:
		_door_node.position.y = 0.0
	if _door_body != null:
		_door_body.position.y = 0.02 + DOOR_H * 0.5
	if _pallet_node != null:
		_pallet_node.position = Vector3(PALLET_START.x, PALLET_START.y, PALLET_START.z)
	if _forklift_node != null:
		_forklift_node.position = FORKLIFT_START
	if _worker != null:
		_worker.reset_home(FORKLIFT_START + Vector3(1.35, 0.0, 0.55), FORKLIFT_START + Vector3(-2.0, 0.0, 0.0), "idle")


func on_mission_end(_success: bool) -> void:
	pass


func extra_tool_definitions() -> Array:
	return [
		{
			"type": "function",
			"function": {
				"name": "open_door",
				"description": "Öffnet die vereiste Kühlhaustür. Der Roboter muss innerhalb von 3,4 m zur Tür stehen (etwa x=5,0, z=0,4). Die Tür braucht etwa 3 Sekunden.",
				"parameters": {"type": "object", "properties": {}}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "push_pallet",
				"description": "Schiebt die schwere Palette im Kühlhausgang nach Norden aus dem Weg. Der Roboter muss auf der Südseite davorstehen (innerhalb von 2,8 m zur Palette bei x=5,0, z=-4,2; etwa x=5,0, z=-2,6). Dauert etwa 3 Sekunden.",
				"parameters": {"type": "object", "properties": {}}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "talk",
				"description": "Der Roboter spricht über einen Lautsprecher. Personen in der Nähe hören den Text. Weckt auch den schlafenden Mitarbeiter am Gabelstapler, wenn der Roboter nah genug ist (bis 7,5 m).",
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
	return ["open_door", "push_pallet", "talk"]


func execute_tool(tool_name: String, args: Dictionary, s, id: int) -> Dictionary:
	match tool_name:
		"open_door":
			return await _tool_open_door(s, id)
		"push_pallet":
			return await _tool_push_pallet(s, id)
		"talk":
			return await _tool_talk(args, s, id)
	return {"ok": false, "message": "Unbekanntes Werkzeug: %s" % tool_name}


func _tool_open_door(s, id: int) -> Dictionary:
	if _door_open:
		return {"ok": false, "message": "Die Kühlhaustür ist bereits offen. Die Durchfahrt bei x=5,0, z=-2,0 ist frei."}
	var rp: Vector3 = robot.global_position
	var dist := Vector2(rp.x - DOOR_X, rp.z - DOOR_Z).length()
	if dist > 3.4:
		return {"ok": false, "message": "Die Türsteuerung ist %.1f m entfernt. Fahre näher an die Tür heran (etwa x=5,0, z=0,4) und versuche es dann erneut." % dist}
	_door_open = true
	_door_t = 0.0
	_log("world", "Der Roboter betätigt die Türsteuerung. Die vereiste Tür ächzt und fährt langsam hoch.")
	if not await s._sleep(2.7, id):
		return {"ok": false, "message": "Abgebrochen."}
	return {"ok": true, "message": "Die Kühlhaustür ist jetzt offen. Die Durchfahrt bei x=5,0, z=-2,0 (Öffnung x 3,4 bis 6,6) ist frei."}


func _tool_push_pallet(s, id: int) -> Dictionary:
	if _pallet_pushed:
		return {"ok": false, "message": "Die Palette ist bereits aus dem Weg geschoben. Der Gang bei x=5,0 ist frei."}
	var rp: Vector3 = robot.global_position
	var dist := Vector2(rp.x - PALLET_START.x, rp.z - PALLET_START.z).length()
	if dist > 2.8:
		return {"ok": false, "message": "Die Palette ist %.1f m entfernt. Fahre auf der Südseite auf etwa 1,5 m heran (etwa x=5,0, z=-2,6) und versuche es dann erneut." % dist}
	if rp.z < PALLET_START.z - 0.2:
		return {"ok": false, "message": "Der Roboter steht auf der falschen Seite der Palette. Er muss auf der Südseite stehen (z größer als -4,0)."}
	_pallet_pushed = true
	_pallet_t = 0.0
	_log("world", "Der Roboter drückt die schwere Palette mit dem Bumper nach Norden in den freien Bereich des Kühlraums. Die Räder schleudern kurz durch.")
	if not await s._sleep(2.6, id):
		return {"ok": false, "message": "Abgebrochen."}
	return {"ok": true, "message": "Die Palette ist jetzt bei x=5,0, z≈-9,0 und blockiert den Gang nicht mehr. Der Weg in den Kühlraum (z bis -6,3) ist frei."}


func _tool_talk(args: Dictionary, s, id: int) -> Dictionary:
	var text := str(args.get("text", "")).strip_edges()
	if text == "":
		return {"ok": false, "message": "talk braucht den Text im Feld text."}
	if text.length() > 240:
		text = text.substr(0, 240)
	s.add_log("robot", "LAUTSPRECHER: „%s“" % text)
	if not await s._sleep(0.5, id):
		return {"ok": false, "message": "Abgebrochen."}
	if _worker_awake:
		return {"ok": true, "message": "Der Roboter hat gesprochen. Der Mitarbeiter ist bereits wach und rangiert den Gabelstapler."}
	var fl_pos: Vector3 = _forklift_node.position
	var rp: Vector3 = robot.global_position
	var dist := Vector2(rp.x - fl_pos.x, rp.z - fl_pos.z).length()
	if dist <= WAKE_RADIUS:
		_worker_awake = true
		_forklift_state = "waking"
		_wake_t = 0.0
		_worker.set_state("alert", "idle")
		_worker.alert_for(1.0, "idle")
		_log("world", "Der Mitarbeiter wacht auf, schreckt hoch und ruft: „Ja, ja, ich bin schon wach!“ Er steigt auf den Gabelstapler und startet den Motor.")
		return {"ok": true, "message": "Der Mitarbeiter ist aufgewacht. Er fährt den Gabelstapler jetzt von der Zielzone weg (dauert etwa 4 Sekunden)."}
	return {"ok": true, "message": "Der Roboter hat gesprochen. Der Mitarbeiter ist %.1f m entfernt und schläft weiter. Fahre näher an den Gabelstapler heran (bis 7,5 m)." % dist}


func demo_script() -> Array:
	return [
		{"say": "Ich fahre zur Kühlhaustür.", "tool": "drive_to", "args": {"x": 5.0, "z": 0.4}},
		{"say": "Ich öffne die vereiste Kühlhaustür.", "tool": "open_door", "args": {}},
		{"say": "Ich fahre in den Gang hinein bis vor die schwere Palette.", "tool": "drive_to", "args": {"x": 5.0, "z": -2.65}},
		{"say": "Ich schiebe die Palette nach Norden aus dem Weg.", "tool": "push_pallet", "args": {}},
		{"say": "Ich fahre in den Kühlraum hinein.", "tool": "drive_to", "args": {"x": 5.0, "z": -7.0}},
		{"say": "Ich fahre zum Paket P-3090.", "tool": "drive_to", "args": {"x": 9.55, "z": -9.5}},
		{"say": "Ich richte den Greifer auf das Paket aus.", "tool": "turn_to", "args": {"x": 10.5, "z": -9.5}},
		{"say": "Ich greife das Paket P-3090.", "tool": "pick_up", "args": {"package_id": "P-3090"}},
		{"say": "Ich fahre aus dem Kühlraum zurück.", "tool": "drive_to", "args": {"x": 5.0, "z": -7.0}},
		{"say": "Ich fahre durch den Gang und die Tür nach draußen.", "tool": "drive_to", "args": {"x": 5.0, "z": -0.5}},
		{"say": "Ich fahre zur Verladerampe.", "tool": "drive_to", "args": {"x": 18.0, "z": 9.5}},
		{"say": "Ich wecke den schlafenden Mitarbeiter am Gabelstapler.", "tool": "talk", "args": {"text": "Aufwachen! Der Gabelstapler steht auf der Verladerampe. Bitte fahr ihn weg, ich muss das Paket absetzen."}},
		{"say": "Ich warte, bis der Stapler weggefahren ist.", "tool": "wait", "args": {"seconds": 4.5}},
		{"say": "Ich fahre in die Zielzone.", "tool": "drive_to", "args": {"x": 25.0, "z": 9.5}},
		{"say": "Ich setze das Paket ab.", "tool": "put_down", "args": {}},
	]
