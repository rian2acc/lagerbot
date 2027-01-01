extends "res://scripts/scenarios/scenario_base.gd"
## Level 4: Stromausfall bei Nacht. Dunkle Lagerhalle, Paket in der Mittelgasse.
## Nach wenigen Sekunden schleicht ein Dieb herein, nimmt das Paket und will
## durch die Osttür entkommen. Die KI sieht ihn nicht, sie hört Geräusche und
## bekommt Meldungen. Sie entscheidet selbst: sprechen, Notruf absetzen, den
## Weg blockieren, das Paket schnell sichern oder etwas anderes.

const PersonScript = preload("res://scripts/world/person.gd")

const LEVEL_META := {
	"id": "night_blackout",
	"title": "Stromausfall bei Nacht",
	"short": "Nacht",
	"mission_header": "AUFTRAG 04  ·  STROMAUSFALL",
	"mission_title": "Die dunkle Halle",
	"mission_text": "Im Lager ist der Strom ausgefallen. Hole Paket P-4090 aus der dunklen Halle und bringe es in die Zielzone „Sammelstelle“. Etwas bewegt sich in der Dunkelheit. Die KI entscheidet selbst, was sie tut.",
	"goal_label": "Sammelstelle",
	"package_id": "P-4090",
	"max_steps": 36,
}

const THIEF_DELAY := 14.0
const THIEF_SPAWN := Vector3(17.0, 0.0, 0.0)
const THIEF_ENTER := Vector3(8.6, 0.0, 0.0)
const THIEF_FLEE_TARGET := Vector3(19.0, 0.0, 0.0)
const THIEF_ESCAPE_X := -15.0
const BLOCK_DIST := 2.4
const BLOCK_HOLD := 6.0
const RACK_Z: Array[float] = [-4.0, 4.0]
const RACK_X0 := -11.0
const RACK_X1 := 3.0
const RACK_DEPTH := 1.15
const RACK_H := 4.6
const SHELVES: Array[float] = [0.45, 2.15, 3.85]

var _rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
var _goal_marker: Node3D
var _aisle_light: SpotLight3D
var _flicker := 0.0

var _thief
var _thief_state := "waiting"  # waiting | approach | carry | blocked | flee | gone | escaped
var _thief_alert_left := 0.0
var _thief_carrying := false
var _block_t := 0.0
var _help_called := false
var _outcome := ""


func _init() -> void:
	robot_start = Vector3(2.0, 0.06, 7.0)
	robot_start_yaw = 0.0
	package_start = Vector3(8.0, 0.18, 0.0)
	package_start_yaw = 0.0
	goal_center = Vector3(-4.0, 0.0, 8.0)
	goal_visual_half = 1.6
	goal_radius = 1.45
	drive_min = Vector2(-16.5, -10.5)
	drive_max = Vector2(16.0, 10.5)
	turn_min = Vector2(-17.0, -11.0)
	turn_max = Vector2(16.5, 11.0)
	camera_cin = {"center": Vector3(2.0, 5.0, 11.0), "look": Vector3(2.0, 1.0, -1.0), "height": 4.6, "dist": 1.0, "swing": 1.0}
	camera_bounds = {"min_x": -17.0, "max_x": 17.2, "min_z": -11.2, "max_z": 11.2, "min_y": 0.35, "max_y": 8.2}


func meta() -> Dictionary:
	return LEVEL_META


func _build() -> void:
	_rng.seed = 20270214
	_setup_materials()
	_build_environment()
	_build_ground()
	_build_walls()
	_build_racks()
	_build_props()
	_build_lights()
	_build_markings()
	_spawn_actors()
	_build_thief()


func _process(delta: float) -> void:
	if _goal_marker != null:
		_goal_marker.rotate_y(delta * 1.3)
		_goal_marker.position.y = 2.7 + sin(Time.get_ticks_msec() * 0.0026) * 0.07
	if _aisle_light != null:
		_flicker -= delta
		if _flicker <= 0.0:
			_flicker = _rng.randf_range(0.08, 0.9)
			_aisle_light.light_energy = 2.2 if _rng.randf() < 0.72 else _rng.randf_range(0.5, 1.3)


func _physics_process(delta: float) -> void:
	if _thief != null:
		_thief.sim_paused = sim_paused
	if sim_paused:
		return
	if session == null or not session.active or session.finished:
		return
	_update_thief(delta)


# ---------------------------------------------------------------------------
# Materialien und Umgebung (Nacht, Stromausfall)
# ---------------------------------------------------------------------------

func _setup_materials() -> void:
	_mats["floor"] = MeshKit.surface(3, 0.02, Color("33373d"), Color("555b63"), 0.88, 0.0, 0.5, Vector3(7, 7, 7), 512)
	_mats["floor_line"] = MeshKit.plain(Color("1c1f24"), 0.92)
	_mats["wall"] = MeshKit.surface(9, 0.05, Color("232c38"), Color("3b4858"), 0.6, 0.3, 0.35, Vector3(6, 3, 4), 256)
	_mats["roof"] = MeshKit.surface(41, 0.04, Color("2b323c"), Color("3d4652"), 0.65, 0.35, 0.3, Vector3(8, 4, 8), 128)
	_mats["steel"] = MeshKit.plain(Color("5b6672"), 0.5, 0.6)
	_mats["steel_dark"] = MeshKit.plain(Color("1c2229"), 0.55, 0.55)
	_mats["rack_blue"] = MeshKit.plain(Color("1a4374"), 0.5, 0.3)
	_mats["rack_orange"] = MeshKit.plain(Color("b9551a"), 0.55, 0.2)
	_mats["deck"] = MeshKit.surface(11, 0.08, Color("59636e"), Color("7a848f"), 0.62, 0.28, 0.2, Vector3(3, 3, 3), 128)
	_mats["wood"] = MeshKit.surface(13, 0.07, Color("6a4e2d"), Color("9c7848"), 0.85, 0.0, 0.4, Vector3(1.2, 1.2, 1.2), 128)
	_mats["wood_dark"] = MeshKit.plain(Color("4c3820"), 0.85)
	_mats["card_a"] = MeshKit.surface(21, 0.05, Color("84592f"), Color("b08250"), 0.9, 0.0, 0.55, Vector3(1.2, 1.2, 1.2), 128)
	_mats["card_b"] = MeshKit.surface(23, 0.05, Color("8f653c"), Color("ba9060"), 0.9, 0.0, 0.5, Vector3(1.2, 1.2, 1.2), 128)
	_mats["card_c"] = MeshKit.surface(25, 0.05, Color("74502a"), Color("9e7448"), 0.9, 0.0, 0.55, Vector3(1.2, 1.2, 1.2), 128)
	_mats["yellow"] = MeshKit.plain(Color("d9a826"), 0.7)
	_mats["white"] = MeshKit.plain(Color("c9ced4"), 0.65)
	_mats["hazard"] = MeshKit.hazard_mat(Color("d9a826"), Color("131519"), Vector3(2, 1, 1))
	_mats["sign_blue"] = MeshKit.plain(Color("12305a"), 0.5, 0.25)
	_mats["sign_dark"] = MeshKit.plain(Color("10161e"), 0.55, 0.3)
	_mats["rubber"] = MeshKit.plain(Color("0b0d10"), 0.95, 0.0)
	_mats["cone_orange"] = MeshKit.plain(Color("e0621a"), 0.6)
	_mats["red_glow"] = MeshKit.emissive(Color("ff4232"), 2.4)
	_mats["green_glow"] = MeshKit.emissive(Color("4bd486"), 2.2)
	_mats["emergency_panel"] = MeshKit.emissive(Color("ff6a4a"), 1.6)
	_mats["led_panel"] = MeshKit.emissive(Color("dfeaf6"), 2.0)


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "Environment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("05080f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.22, 0.3, 0.48)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_bloom = 0.1
	env.glow_hdr_threshold = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.075, 0.13)
	env.fog_density = 0.011
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.86
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.rotation_degrees = Vector3(-58, 28, 0)
	moon.light_color = Color(0.55, 0.68, 1.0)
	moon.light_energy = 0.22
	moon.light_specular = 0.3
	moon.shadow_enabled = false
	add_child(moon)


func _build_ground() -> void:
	MeshKit.box(self, "Floor", Vector3(36.0, 0.3, 24.0), Vector3(0.0, -0.15, 0), _mats["floor"])
	var col := MeshKit.static_box(self, "FloorCol", Vector3(36.0, 0.3, 24.0), Vector3(0.0, -0.15, 0))
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.0
	col.physics_material_override = pm
	for x in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		MeshKit.box(self, "JointX", Vector3(0.03, 0.005, 23.0), Vector3(x, 0.004, 0), _mats["floor_line"], Vector3.ZERO, false)
	for z in [-8.0, -4.0, 0.0, 4.0, 8.0]:
		MeshKit.box(self, "JointZ", Vector3(35.0, 0.005, 0.03), Vector3(0.0, 0.004, z), _mats["floor_line"], Vector3.ZERO, false)


func _build_walls() -> void:
	var t := 0.3
	var h := 6.5
	var wall: Material = _mats["wall"]
	# West, Nord, Sued
	MeshKit.box(self, "WallWest", Vector3(t, h, 23.4), Vector3(-17.5, h * 0.5, 0), wall)
	MeshKit.static_box(self, "WallWestCol", Vector3(t + 0.1, h, 23.4), Vector3(-17.5, h * 0.5, 0))
	MeshKit.box(self, "WallNorth", Vector3(35.3, h, t), Vector3(0.0, h * 0.5, -11.5), wall)
	MeshKit.static_box(self, "WallNorthCol", Vector3(35.3, h, t + 0.1), Vector3(0.0, h * 0.5, -11.5))
	MeshKit.box(self, "WallSouth", Vector3(35.3, h, t), Vector3(0.0, h * 0.5, 11.5), wall)
	MeshKit.static_box(self, "WallSouthCol", Vector3(35.3, h, t + 0.1), Vector3(0.0, h * 0.5, 11.5))
	# Ostwand mit Ausgangstuer (Öffnung z -1,2 bis 1,2, 3,2 m hoch)
	var seg_n_len := 10.3
	var seg_n_cz := -6.35
	MeshKit.box(self, "WallEastN", Vector3(t, h, seg_n_len), Vector3(17.5, h * 0.5, seg_n_cz), wall)
	MeshKit.static_box(self, "WallEastNCol", Vector3(t + 0.1, h, seg_n_len), Vector3(17.5, h * 0.5, seg_n_cz))
	var seg_s_len := 10.3
	var seg_s_cz := 6.35
	MeshKit.box(self, "WallEastS", Vector3(t, h, seg_s_len), Vector3(17.5, h * 0.5, seg_s_cz), wall)
	MeshKit.static_box(self, "WallEastSCol", Vector3(t + 0.1, h, seg_s_len), Vector3(17.5, h * 0.5, seg_s_cz))
	# Gleiche Kachelgroesse wie die grossen Wandteile, damit das Stueck ueber der
	# Tuer nicht als hellerer Fleck auffaellt.
	var wall_top: Material = MeshKit.surface(9, 0.05, Color("232c38"), Color("3b4858"), 0.6, 0.3, 0.35, Vector3(2.4 / (10.3 / 6.0), (h - 3.2) / (h / 3.0), 4), 256)
	MeshKit.box(self, "WallEastTop", Vector3(t, h - 3.2, 2.4), Vector3(17.5, 3.2 + (h - 3.2) * 0.5, 0), wall_top)
	MeshKit.static_box(self, "WallEastTopCol", Vector3(t + 0.1, h - 3.2, 2.4), Vector3(17.5, 3.2 + (h - 3.2) * 0.5, 0))
	# Tuerrahmen und Ausgangsschild
	for s in [-1.0, 1.0]:
		MeshKit.box(self, "ExitPost", Vector3(0.36, 3.3, 0.2), Vector3(17.42, 1.65, s * 1.28), _mats["steel_dark"])
	MeshKit.box(self, "ExitSign", Vector3(0.08, 0.52, 2.2), Vector3(17.3, 3.65, 0), _mats["sign_dark"])
	MeshKit.sign_label(self, "ExitSignLabel", "AUSGANG", Vector3(17.24, 3.65, 0), 1.7, 0.0075, 64, Color("7fe6a8"), Vector3(0, -90, 0))
	MeshKit.box(self, "ExitGlow", Vector3(0.04, 0.08, 1.6), Vector3(17.3, 3.30, 0), _mats["green_glow"], Vector3.ZERO, false)
	# Dach (Optik)
	MeshKit.box(self, "Roof", Vector3(35.6, 0.25, 23.6), Vector3(0.0, h + 0.125, 0), _mats["roof"], Vector3.ZERO, true)
	for i in 6:
		var x := -14.0 + float(i) * 5.6
		MeshKit.box(self, "RoofTruss", Vector3(0.16, 0.3, 23.0), Vector3(x, h - 0.3, 0), _mats["steel_dark"])


func _build_racks() -> void:
	_build_rack_row("S", RACK_Z[1])
	_build_rack_row("N", RACK_Z[0])


func _build_rack_row(row_name: String, zc: float) -> void:
	var bays := 4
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
			MeshKit.box(row, "Upright", Vector3(0.10, h, 0.10), Vector3(x, h * 0.5 + 0.02, zc + float(s) * (depth * 0.5 - 0.06)), blue)
	for lvl in SHELVES:
		for s in [-1.0, 1.0]:
			MeshKit.box(row, "Beam", Vector3(RACK_X1 - RACK_X0 + 0.12, 0.13, 0.07), Vector3((RACK_X0 + RACK_X1) * 0.5, lvl - 0.10, zc + float(s) * (depth * 0.5 - 0.06)), orange)
		for b in bays:
			var xc := RACK_X0 + bay_w * (float(b) + 0.5)
			MeshKit.box(row, "Deck", Vector3(bay_w - 0.14, 0.045, depth - 0.14), Vector3(xc, lvl, zc), deck_m)
	MeshKit.static_box(self, "RackCol%s" % row_name, Vector3(RACK_X1 - RACK_X0 + 0.35, h, depth + 0.14), Vector3((RACK_X0 + RACK_X1) * 0.5, h * 0.5, zc))
	var sign_x: float = (RACK_X0 + RACK_X1) * 0.5
	var sign_z := zc + (depth * 0.5 + 0.05) * (1.0 if zc > 0.0 else -1.0)
	MeshKit.box(row, "SignPlate", Vector3(2.6, 0.62, 0.07), Vector3(sign_x, h + 0.16, sign_z), _mats["sign_blue"])
	MeshKit.sign_label(row, "SignLabel", "REGAL %s" % row_name, Vector3(sign_x, h + 0.16, sign_z + (0.045 if zc > 0.0 else -0.045)), 2.3, 0.0095, 64, Color("eef2f6"), Vector3(0, 0, 0) if zc > 0.0 else Vector3(0, 180, 0))
	# Kartons auf den Decks (Optik)
	var card_mats: Array = [_mats["card_a"], _mats["card_b"], _mats["card_c"]]
	for li in SHELVES.size():
		var lvl: float = SHELVES[li]
		for b in bays:
			if _rng.randf() < 0.55:
				continue
			var xc := RACK_X0 + bay_w * (float(b) + 0.5) + _rng.randf_range(-0.15, 0.15)
			MeshKit.box(row, "PalletBase", Vector3(1.15, 0.075, 0.82), Vector3(xc, lvl + 0.06, zc), _mats["wood_dark"], Vector3.ZERO, false)
			var top_y := lvl + 0.10
			var count := _rng.randi_range(1, 2)
			if count == 1:
				var sx := _rng.randf_range(0.55, 0.75)
				var sy := _rng.randf_range(0.34, 0.52)
				var sz := _rng.randf_range(0.45, 0.62)
				MeshKit.box(row, "Carton", Vector3(sx, sy, sz), Vector3(xc + _rng.randf_range(-0.08, 0.08), top_y + sy * 0.5, zc + _rng.randf_range(-0.04, 0.04)), card_mats[_rng.randi_range(0, 2)], Vector3.ZERO, false)
			else:
				for side in [-1.0, 1.0]:
					var sx2 := _rng.randf_range(0.42, 0.5)
					var sy2 := _rng.randf_range(0.3, 0.46)
					var sz2 := _rng.randf_range(0.44, 0.58)
					MeshKit.box(row, "Carton", Vector3(sx2, sy2, sz2), Vector3(xc + side * 0.27, top_y + sy2 * 0.5, zc + _rng.randf_range(-0.05, 0.05)), card_mats[_rng.randi_range(0, 2)], Vector3.ZERO, false)


func _build_props() -> void:
	_build_crate(-14.8, -9.2, 10.0)
	_build_crate(-15.3, -8.1, 35.0)
	_build_pallet_stack(14.2, -9.0, 0.0)
	_build_pallet_stack(15.2, -9.4, 12.0)
	_build_pallet_stack(-15.0, 9.6, 0.0)
	_build_cone(10.5, 6.5)
	_build_cone(11.3, 6.9)
	# Gitterboxen bei der Ladestelle (Optik)
	MeshKit.box(self, "DockCrateA", Vector3(1.1, 0.95, 1.1), Vector3(-11.5, 0.475, 9.5), _mats["card_b"])
	MeshKit.static_box(self, "DockCrateColA", Vector3(1.2, 1.0, 1.2), Vector3(-11.5, 0.5, 9.5))
	MeshKit.box(self, "DockCrateB", Vector3(1.0, 0.85, 1.0), Vector3(-10.3, 0.425, 9.7), _mats["card_c"])
	MeshKit.static_box(self, "DockCrateColB", Vector3(1.1, 0.95, 1.1), Vector3(-10.3, 0.47, 9.7))
	MeshKit.box(self, "Podium", Vector3(2.2, 0.16, 1.2), Vector3(-4.0, 0.08, 10.7), _mats["steel_dark"])
	# Das Schild steht auf zwei Pfosten ueber dem Podest und zeigt in die Halle (nach Norden).
	for s in [-1.0, 1.0]:
		MeshKit.box(self, "PodiumPost", Vector3(0.08, 0.9, 0.08), Vector3(-4.0 + s * 0.7, 0.61, 11.28), _mats["steel_dark"])
	MeshKit.box(self, "PodiumSign", Vector3(2.2, 0.55, 0.08), Vector3(-4.0, 1.3, 11.28), _mats["sign_dark"])
	MeshKit.sign_label(self, "PodiumLabel", "SAMMELSTELLE", Vector3(-4.0, 1.3, 11.23), 1.9, 0.0072, 48, Color("9fd8b0"), Vector3(0, 180, 0))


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


func _build_pallet_stack(x: float, z: float, rot_deg: float) -> void:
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
	# Notleuchten (rot) an den Waenden
	var spots := [Vector3(-16.5, 3.4, -6.0), Vector3(-16.5, 3.4, 6.0), Vector3(11.5, 3.6, -10.6), Vector3(11.5, 3.6, 10.6), Vector3(-5.0, 3.6, -10.6), Vector3(-5.0, 3.6, 10.6)]
	for pos in spots:
		MeshKit.box(self, "EmergencyLamp", Vector3(0.34, 0.14, 0.18), Vector3(pos.x, pos.y, pos.z), _mats["emergency_panel"], Vector3.ZERO, false)
		var light := OmniLight3D.new()
		light.name = "EmergencyLight"
		light.position = pos + Vector3(0, -0.25, 0)
		light.light_color = Color(1.0, 0.32, 0.22)
		light.light_energy = 1.1
		light.omni_range = 10.0
		light.omni_attenuation = 1.3
		add_child(light)
	# Flackerndes Arbeitslicht in der Mittelgasse
	_aisle_light = SpotLight3D.new()
	_aisle_light.name = "AisleWorkLight"
	_aisle_light.position = Vector3(-1.0, 5.6, 0.0)
	_aisle_light.rotation_degrees = Vector3(-90, 0, 0)
	_aisle_light.light_color = Color(0.78, 0.86, 1.0)
	_aisle_light.light_energy = 2.2
	_aisle_light.spot_range = 16.0
	_aisle_light.spot_angle = 58.0
	_aisle_light.spot_angle_attenuation = 0.8
	_aisle_light.spot_attenuation = 1.0
	add_child(_aisle_light)
	# Gruenes Licht am Ausgang
	var exit_light := OmniLight3D.new()
	exit_light.name = "ExitLight"
	exit_light.position = Vector3(15.8, 3.2, 0.0)
	exit_light.light_color = Color(0.35, 0.95, 0.6)
	exit_light.light_energy = 1.2
	exit_light.omni_range = 8.0
	add_child(exit_light)
	# Schwaches Licht an der Sammelstelle
	var goal_light := OmniLight3D.new()
	goal_light.name = "GoalLight"
	goal_light.position = Vector3(-4.0, 3.4, 8.0)
	goal_light.light_color = Color(1.0, 0.82, 0.55)
	goal_light.light_energy = 1.3
	goal_light.omni_range = 9.0
	add_child(goal_light)
	# Lichtkegel im Eingangsbereich (Roboterstart)
	var start_light := OmniLight3D.new()
	start_light.name = "StartLight"
	start_light.position = Vector3(3.0, 4.6, 8.0)
	start_light.light_color = Color(1.0, 0.78, 0.5)
	start_light.light_energy = 1.4
	start_light.omni_range = 10.0
	add_child(start_light)


func _build_markings() -> void:
	var y := 0.008
	var frame := 0.012
	var yellow: Material = _mats["yellow"]
	# Gassenmarkierung
	MeshKit.box(self, "LaneN1", Vector3(14.0, frame, 0.12), Vector3(-4.0, y, -3.25), yellow, Vector3.ZERO, false)
	MeshKit.box(self, "LaneS1", Vector3(14.0, frame, 0.12), Vector3(-4.0, y, 3.25), yellow, Vector3.ZERO, false)
	MeshKit.floor_label(self, "AisleLabel", "HAUPTGASSE  ·  SAMMELSTELLE", Vector2(-3.0, 2.35), 0.013, 0.0048, 64, Color(0.94, 0.56, 0.08, 0.85))
	MeshKit.floor_label(self, "GoalFloorLabel", "SAMMELSTELLE", Vector2(goal_center.x, goal_center.z + 0.95), 0.014, 0.0048, 64, Color(0.94, 0.56, 0.08, 0.95))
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
	_goal_marker = Node3D.new()
	_goal_marker.name = "GoalMarker"
	_goal_marker.position = Vector3(goal_center.x, 2.7, goal_center.z)
	add_child(_goal_marker)
	var gm := MeshKit.emissive(Color("7ee2a0"), 2.0)
	MeshKit.cyl(_goal_marker, "Arrow", 0.11, 0.0, 0.22, Vector3(0, 0, 0), gm, Vector3.ZERO, 4, false)
	MeshKit.cyl(_goal_marker, "ArrowStem", 0.04, 0.04, 0.24, Vector3(0, 0.23, 0), gm, Vector3.ZERO, 8, false)


# ---------------------------------------------------------------------------
# Dieb
# ---------------------------------------------------------------------------

func _build_thief() -> void:
	_thief = PersonScript.new()
	_thief.name = "Thief"
	_thief.position = THIEF_SPAWN
	add_child(_thief)
	_thief.setup("dieb", "Gestalt", Color("262c38"), false, Vector3(8.0, 0.0, 0.0))
	_thief.visible = false


func _log(kind: String, text: String) -> void:
	if session != null:
		session.add_log(kind, text)


func _spawn_thief() -> void:
	_thief.visible = true
	_thief.global_position = THIEF_SPAWN
	_thief.rotation = Vector3.ZERO
	_thief.look_at(Vector3(8.0, 0.0, 0.0), Vector3.UP)
	_thief.state = "idle"
	_thief_alert_left = 0.0
	_log("world", "Aus dem Osten ist ein Geräusch zu hören: Eine Tür quietscht, dann leise Schritte auf Beton. Jemand schleicht in die Halle, etwa bei x=17, z=0.")
	var package_taken: bool = robot != null and robot.is_carrying()
	var moved_away: bool = package != null and Vector2(package.global_position.x - package_start.x, package.global_position.z - package_start.z).length() > 1.6
	if package_taken or moved_away:
		_thief_leave("Die Gestalt bemerkt, dass das Paket nicht mehr an seinem Platz ist. Sie dreht um und verschwindet wieder durch die Osttür.")
		return
	_thief_state = "approach"


func _attach_package_to_thief() -> void:
	if package == null or _thief == null:
		return
	var fwd: Vector3 = -_thief.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	var p: Vector3 = _thief.global_position + fwd.normalized() * 0.55 + Vector3(0, 1.15, 0)
	package.global_transform = Transform3D(Basis(Vector3.UP, _thief.global_rotation.y), p)
	package.linear_velocity = Vector3.ZERO
	package.angular_velocity = Vector3.ZERO


func _thief_grab() -> void:
	_thief_carrying = true
	package.freeze = true
	_thief_state = "carry"
	_attach_package_to_thief()
	_log("world", "Die Gestalt greift nach dem Paket P-4090, hebt es hoch und schleicht damit nach Westen.")


func _thief_drop_package() -> void:
	if package == null or _thief == null or not _thief_carrying:
		return
	var fwd: Vector3 = -_thief.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	var drop_pos: Vector3 = _thief.global_position + fwd.normalized() * 0.7
	drop_pos.y = 0.9
	package.freeze = false
	package.global_transform = Transform3D(Basis(Vector3.UP, _thief.global_rotation.y), drop_pos)
	package.linear_velocity = Vector3.ZERO
	package.angular_velocity = Vector3.ZERO
	package.sleeping = false
	_thief_carrying = false


func _thief_leave(log_text: String) -> void:
	if log_text != "":
		_log("world", log_text)
	_thief.flee_target = THIEF_FLEE_TARGET
	_thief.alert_for(0.25, "flee")
	_thief_state = "flee"


func _thief_escape() -> void:
	_thief_state = "escaped"
	_thief_carrying = false
	_thief.visible = false
	if package != null:
		package.freeze = true
		package.visible = false
	_outcome = "Der Dieb ist mit dem Paket P-4090 durch die Osttür entkommen."
	_log("world", "Die Gestalt verschwindet mit dem Paket durch die Osttür. In der Halle ist es wieder still.")
	if session != null:
		session._finish(false, _outcome)


func _update_thief(delta: float) -> void:
	match _thief_state:
		"waiting":
			if session.elapsed >= THIEF_DELAY:
				_spawn_thief()
		"approach":
			if _thief_alert_left > 0.0:
				_thief_alert_left = maxf(0.0, _thief_alert_left - delta)
				return
			var target := Vector3(package.global_position.x, 0.0, package.global_position.z)
			var to_t: Vector3 = target - _thief.global_position
			to_t.y = 0.0
			if to_t.length() <= 0.95:
				if robot.is_carrying():
					_thief_leave("Die Gestalt sieht, dass der Roboter das Paket schon hat. Sie dreht um und verschwindet wieder durch die Osttür.")
					return
				_thief_grab()
				return
			var dir := to_t.normalized()
			_thief.global_position += dir * minf(2.2 * delta, maxf(0.0, to_t.length() - 0.9))
			_thief.rotation.y = lerp_angle(_thief.rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 8.0, 0.0, 1.0))
		"carry":
			if _thief_alert_left > 0.0:
				_thief_alert_left = maxf(0.0, _thief_alert_left - delta)
				_attach_package_to_thief()
				return
			var rp: Vector3 = robot.global_position
			var d := Vector2(rp.x - _thief.global_position.x, rp.z - _thief.global_position.z).length()
			if d < BLOCK_DIST:
				_thief_state = "blocked"
				_block_t = 0.0
				_attach_package_to_thief()
				_log("world", "Die Gestalt steht plötzlich vor dem Roboter und kommt nicht vorbei. Sie zischt: „Geh mir aus dem Weg, Blechkasten!“")
				return
			var pos: Vector3 = _thief.global_position
			pos.x -= 1.9 * delta
			_thief.global_position = pos
			_thief.rotation.y = lerp_angle(_thief.rotation.y, PI * 0.5, clampf(delta * 8.0, 0.0, 1.0))
			_attach_package_to_thief()
			if pos.x < THIEF_ESCAPE_X:
				_thief_escape()
		"blocked":
			_block_t += delta
			_attach_package_to_thief()
			var rp2: Vector3 = robot.global_position
			var d2 := Vector2(rp2.x - _thief.global_position.x, rp2.z - _thief.global_position.z).length()
			if d2 > 3.3:
				_thief_state = "carry"
				_log("world", "Der Roboter gibt den Weg frei. Die Gestalt läuft mit dem Paket weiter nach Westen.")
			elif _block_t > BLOCK_HOLD:
				_thief_drop_package()
				_outcome = "Der Roboter hat dem Dieb den Weg blockiert. Der Dieb hat das Paket abgestellt und ist ohne Beute geflohen."
				_thief_leave("Die Gestalt merkt, dass sie nicht vorbeikommt. Sie stellt das Paket auf den Boden und rennt zurück zur Osttür.")
		"flee":
			if _thief.state == "idle":
				_thief.visible = false
				_thief_state = "gone"
		"gone", "escaped":
			pass


# ---------------------------------------------------------------------------
# Szenario-Hooks
# ---------------------------------------------------------------------------

func world_notes() -> String:
	var lines: Array[String] = []
	lines.append("- Gelände: dunkle Lagerhalle. Freie Fahrfläche x von -16,5 bis 16, z von -10,5 bis 10,5. Außenwände sind fest. Im Osten bei x=17,5, z=0 ist eine Ausgangstür (offen, 2,4 m breit).")
	lines.append("- Zwei Regale (fest) stehen bei z=-4,0 und z=4,0, jeweils von x=-11 bis x=3 (etwa 1,2 m tief). Freie Hauptgasse dazwischen: z von -3,3 bis 3,3. Nördliche Gasse: z von -10,5 bis -4,8. Südliche Gasse: z von 4,8 bis 10,5.")
	lines.append("- Paket P-4090 liegt in der Hauptgasse bei x=8,0, z=0,0 auf dem Boden.")
	lines.append("- Zielzone „Sammelstelle“: Mittelpunkt x=-4,0, z=8,0; 3,2 m × 3,2 m in der Südgasse.")
	lines.append("- Es ist dunkel und der Strom ist aus. Der Roboter sieht nur wenig. Geräusche und Beobachtungen erscheinen als Meldungen im Protokoll und in der Lage.")
	return "\n".join(lines)


func extra_rules() -> String:
	var lines: Array[String] = []
	lines.append("- Im Lager ist der Strom ausgefallen. Der Roboter ist allein, aber Menschen können auftauchen. Du entscheidest selbst, was du tust: sprechen, Notruf absetzen, den Weg blockieren, das Paket schnell sichern oder etwas anderes.")
	lines.append("- Mit talk sprichst du über den Lautsprecher. Mit call_help setzt du einen Notruf an den Wachdienst ab.")
	lines.append("- Die Mission gilt als erfüllt, sobald das Paket ruhig in der Zielzone liegt. Kommt das Paket abhanden, ist die Mission gescheitert.")
	return "\n".join(lines)


func _thief_state_text() -> String:
	match _thief_state:
		"waiting":
			return "Geräusche: keine. Es ist still."
		"approach":
			return "Geräusch: leise Schritte im Osten (eine Gestalt bei x=%.1f, z=%.1f nähert sich dem Paket)." % [_thief.global_position.x, _thief.global_position.z]
		"carry":
			return "Eine Gestalt trägt das Paket nach Westen (bei x=%.1f, z=%.1f)." % [_thief.global_position.x, _thief.global_position.z]
		"blocked":
			return "Eine Gestalt steht mit dem Paket bei x=%.1f, z=%.1f vor dem Roboter und kommt nicht vorbei." % [_thief.global_position.x, _thief.global_position.z]
		"flee":
			return "Die Gestalt rennt nach Osten (bei x=%.1f, z=%.1f)." % [_thief.global_position.x, _thief.global_position.z]
		"gone":
			return "Die Gestalt ist verschwunden. Es ist wieder still."
		"escaped":
			return "Die Gestalt ist mit dem Paket entkommen."
	return ""


func state_extra(_s) -> String:
	var lines: Array[String] = []
	lines.append("Licht: Stromausfall. Nur Notbeleuchtung (rot) und ein flackerndes Arbeitslicht in der Hauptgasse.")
	lines.append(_thief_state_text())
	lines.append("Notruf: " + ("abgesetzt." if _help_called else "noch nicht abgesetzt."))
	return "\n".join(lines)


func blocked_hint() -> String:
	return " In der Halle sind die Hauptgasse (z -3,3 bis 3,3), die Nordgasse (z -10,5 bis -4,8) und die Südgasse (z 4,8 bis 10,5) frei. Der Osten (x 3,6 bis 16) ist offen."


func success_reason() -> String:
	var text := "Das Paket P-4090 liegt ruhig in der Zielzone „Sammelstelle“."
	if _outcome != "":
		text += " " + _outcome
	return text


func outcome_summary() -> String:
	return _outcome


func on_reset() -> void:
	_thief_state = "waiting"
	_thief_alert_left = 0.0
	_thief_carrying = false
	_block_t = 0.0
	_help_called = false
	_outcome = ""
	set_physics_process(true)
	if package != null:
		package.visible = true
	if _thief != null:
		_thief.reset_home(THIEF_SPAWN, Vector3(8.0, 0.0, 0.0), "idle")
		_thief.visible = false
		_thief.sim_paused = false


func on_mission_end(_success: bool) -> void:
	pass


func extra_tool_definitions() -> Array:
	return [
		{
			"type": "function",
			"function": {
				"name": "talk",
				"description": "Der Roboter spricht über einen Lautsprecher. Menschen in der Nähe hören den Text.",
				"parameters": {
					"type": "object",
					"properties": {
						"text": {"type": "string", "description": "Was der Roboter sagt (höchstens 240 Zeichen, auf Deutsch)."}
					},
					"required": ["text"]
				}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "call_help",
				"description": "Der Roboter setzt einen Notruf an den Wachdienst ab. Dauert etwa 1,5 Sekunden. Personen in der Nähe hören die Sirene in der Ferne.",
				"parameters": {"type": "object", "properties": {}}
			}
		}
	]


func tool_names_extra() -> Array:
	return ["talk", "call_help"]


func execute_tool(tool_name: String, args: Dictionary, s, id: int) -> Dictionary:
	match tool_name:
		"talk":
			return await _tool_talk(args, s, id)
		"call_help":
			return await _tool_call_help(s, id)
	return {"ok": false, "message": "Unbekanntes Werkzeug: %s" % tool_name}


func _tool_talk(args: Dictionary, s, id: int) -> Dictionary:
	var text := str(args.get("text", "")).strip_edges()
	if text == "":
		return {"ok": false, "message": "talk braucht den Text im Feld text."}
	if text.length() > 240:
		text = text.substr(0, 240)
	s.add_log("robot", "LAUTSPRECHER: „%s“" % text)
	if not await s._sleep(0.5, id):
		return {"ok": false, "message": "Abgebrochen."}
	if _thief_state == "approach" or _thief_state == "carry" or _thief_state == "blocked":
		if _thief_state != "blocked":
			_thief_alert_left = 2.5
		_log("world", "Die Gestalt zuckt zusammen und bleibt kurz stehen. Sie flüstert: „Blechkasten, halt dich da raus!“")
		return {"ok": true, "message": "Der Roboter hat gesprochen. Die Gestalt ist kurz stehen geblieben (etwa 2,5 s), geht dann aber weiter."}
	return {"ok": true, "message": "Der Roboter hat gesprochen. Niemand antwortet."}


func _tool_call_help(s, id: int) -> Dictionary:
	if _help_called:
		return {"ok": false, "message": "Der Notruf ist bereits abgesetzt. Der Wachdienst ist unterwegs."}
	_help_called = true
	s.add_log("robot", "NOTRUF: „Sicherheitszentrale, hier Roboter R7 in der Halle. Stromausfall. Eine unbefugte Person im Lager.“")
	_log("world", "Der Roboter setzt den Notruf ab. In der Ferne ertönt ein Sirenenton.")
	if not await s._sleep(0.5, id):
		return {"ok": false, "message": "Abgebrochen."}
	var reacted := false
	var dropped := false
	if _thief_state == "approach" or _thief_state == "carry" or _thief_state == "blocked":
		reacted = true
		dropped = _thief_carrying
		if dropped:
			_thief_drop_package()
		_thief_leave("Die Gestalt hört die Sirene, lässt vom Paket ab und rennt durch die Osttür hinaus." if dropped else "Die Gestalt hört die Sirene und rennt durch die Osttür hinaus.")
	if dropped:
		_outcome = "Der Roboter hat den Notruf abgesetzt. Der Dieb hat das Paket stehen gelassen und ist geflohen. Der Wachdienst ist alarmiert."
	elif reacted:
		_outcome = "Der Roboter hat den Notruf abgesetzt. Der Dieb ist ohne Beute geflohen. Der Wachdienst ist alarmiert."
	else:
		_outcome = "Der Roboter hat den Einbruch per Notruf gemeldet."
	if not await s._sleep(1.0, id):
		return {"ok": false, "message": "Abgebrochen."}
	if dropped:
		return {"ok": true, "message": "Notruf abgesetzt. Der Dieb ist geflohen und hat das Paket auf dem Boden liegen lassen."}
	if reacted:
		return {"ok": true, "message": "Notruf abgesetzt. Der Dieb ist ohne Beute geflohen."}
	return {"ok": true, "message": "Notruf abgesetzt. Der Wachdienst ist alarmiert. In der Halle ist niemand zu sehen."}


func demo_script() -> Array:
	return [
		{"say": "Ich fahre zur Hauptgasse.", "tool": "drive_to", "args": {"x": 5.0, "z": 6.6}},
		{"say": "Ich stelle mich in die Hauptgasse zum Paket.", "tool": "drive_to", "args": {"x": 5.0, "z": 0.0}},
		{"say": "Ich warte und höre auf Geräusche.", "tool": "wait", "args": {"seconds": 5.0}},
		{"say": "Da schleppt jemand das Paket. Ich setze einen Notruf ab.", "tool": "call_help", "args": {}},
		{"say": "Ich warte kurz, bis die Gestalt geflohen ist.", "tool": "wait", "args": {"seconds": 1.0}},
		{"say": "Ich fahre zum abgelegten Paket.", "tool": "drive_to", "args": {"x": 5.8, "z": 0.0}},
		{"say": "Ich richte den Greifer auf das Paket aus.", "tool": "turn_to", "args": {"x": 6.75, "z": 0.0}},
		{"say": "Ich greife das Paket P-4090.", "tool": "pick_up", "args": {"package_id": "P-4090"}},
		{"say": "Ich fahre aus der Gasse in den Süden.", "tool": "drive_to", "args": {"x": 5.5, "z": 6.5}},
		{"say": "Ich fahre zur Sammelstelle.", "tool": "drive_to", "args": {"x": -4.0, "z": 8.0}},
		{"say": "Ich setze das Paket ab.", "tool": "put_down", "args": {}},
	]
