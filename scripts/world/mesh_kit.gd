extends RefCounted
## MeshKit: gemeinsame Helfer fuer prozedurale Materialien, Meshes und Beschriftungen.
## Alles wird zur Laufzeit erzeugt, damit das Projekt ohne grosse Binaerdateien auskommt.

static var _mats: Dictionary = {}
static var _texs: Dictionary = {}

const LAYER_WORLD := 4
const LAYER_ROBOT := 1
const LAYER_PACKAGE := 2


static func plain(color: Color, roughness: float = 0.8, metallic: float = 0.0) -> StandardMaterial3D:
	var key := "plain:%s:%.2f:%.2f" % [color.to_html(true), roughness, metallic]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.metallic_specular = 0.4
	_mats[key] = m
	return m


static func emissive(color: Color, energy: float = 2.5) -> StandardMaterial3D:
	var key := "emit:%s:%.2f" % [color.to_html(true), energy]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.35)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.35
	_mats[key] = m
	return m


static func glass(color: Color, emission_color: Color, emission_energy: float, alpha: float = 0.3) -> StandardMaterial3D:
	var key := "glass:%s:%s:%.2f:%.2f" % [color.to_html(true), emission_color.to_html(true), emission_energy, alpha]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = 0.15
	m.metallic = 0.0
	m.emission_enabled = true
	m.emission = emission_color
	m.emission_energy_multiplier = emission_energy
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


static func noise_tex(seed_value: int, frequency: float, low: Color, high: Color, size: int = 256) -> NoiseTexture2D:
	var key := "n:%d:%.3f:%s:%s:%d" % [seed_value, frequency, low.to_html(true), high.to_html(true), size]
	if _texs.has(key):
		return _texs[key]
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	var g := Gradient.new()
	g.set_color(0, low)
	g.set_color(1, high)
	t.color_ramp = g
	_texs[key] = t
	return t


static func normal_tex(seed_value: int, frequency: float, strength: float = 0.6, size: int = 256) -> NoiseTexture2D:
	var key := "nn:%d:%.3f:%.2f:%d" % [seed_value, frequency, strength, size]
	if _texs.has(key):
		return _texs[key]
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	n.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.as_normal_map = true
	t.bump_strength = strength
	_texs[key] = t
	return t


static func surface(seed_value: int, frequency: float, low: Color, high: Color, roughness: float = 0.85, metallic: float = 0.0, normal_strength: float = 0.45, uv_scale: Vector3 = Vector3.ONE, size: int = 256) -> StandardMaterial3D:
	var key := "surf:%d:%.3f:%s:%s:%.2f:%.2f:%.2f:%s:%d" % [seed_value, frequency, low.to_html(true), high.to_html(true), roughness, metallic, normal_strength, str(uv_scale), size]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = noise_tex(seed_value, frequency, low, high, size)
	m.albedo_color = Color.WHITE
	m.roughness = roughness
	m.metallic = metallic
	m.normal_enabled = true
	m.normal_texture = normal_tex(seed_value + 17, frequency * 1.7, normal_strength, size)
	m.uv1_scale = uv_scale
	_mats[key] = m
	return m


static func stripes_tex(c1: Color, c2: Color, cell: int = 8, size: int = 64) -> ImageTexture:
	var key := "stripes:%s:%s:%d:%d" % [c1.to_html(true), c2.to_html(true), cell, size]
	if _texs.has(key):
		return _texs[key]
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var band := int(floor(float(x + y) / float(cell))) % 2
			img.set_pixel(x, y, c1 if band == 0 else c2)
	var t := ImageTexture.create_from_image(img)
	_texs[key] = t
	return t


static func hazard_mat(c1: Color = Color("e8b62a"), c2: Color = Color("16181c"), uv_scale: Vector3 = Vector3(2, 1, 1)) -> StandardMaterial3D:
	var key := "hazard:%s:%s:%s" % [c1.to_html(true), c2.to_html(true), str(uv_scale)]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = stripes_tex(c1, c2)
	m.roughness = 0.75
	m.uv1_scale = uv_scale
	_mats[key] = m
	return m


static func box(parent: Node, node_name: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func cyl(parent: Node, node_name: String, r_top: float, r_bot: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segments: int = 24, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bot
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 2
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func sphere(parent: Node, node_name: String, radius: float, pos: Vector3, mat: Material, segments: int = 16, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(6, segments / 2)
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func quad(parent: Node, node_name: String, size: Vector2, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func label(parent: Node, node_name: String, text: String, pos: Vector3, pixel_size: float = 0.01, font_size: int = 64, color: Color = Color.WHITE, rot_deg: Vector3 = Vector3.ZERO, billboard: bool = false, outline_size: int = 0, outline_color: Color = Color(0, 0, 0, 0.85), max_width: float = 0.0) -> Label3D:
	var l := Label3D.new()
	l.name = node_name
	l.text = text
	l.font_size = font_size
	l.pixel_size = pixel_size
	l.modulate = color
	l.outline_size = outline_size
	l.outline_modulate = outline_color
	l.position = pos
	l.rotation_degrees = rot_deg
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# Nur die Vorderseite zeichnen: von hinten erscheint kein Spiegeltext.
	l.double_sided = false
	if max_width > 0.0:
		# Text verkleinern, damit er in das Schild passt und nicht ueberlappt.
		var f: Font = l.font if l.font != null else ThemeDB.fallback_font
		if f != null:
			var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * pixel_size
			if w > max_width and w > 0.001:
				l.pixel_size = pixel_size * max_width / w
	parent.add_child(l)
	return l


static func sign_label(parent: Node, node_name: String, text: String, pos: Vector3, max_width: float, pixel_size: float = 0.01, font_size: int = 64, color: Color = Color.WHITE, rot_deg: Vector3 = Vector3.ZERO) -> Label3D:
	return label(parent, node_name, text, pos, pixel_size, font_size, color, rot_deg, false, 0, Color(0, 0, 0, 0.85), max_width)


static func floor_label(parent: Node, node_name: String, text: String, xz: Vector2, y: float = 0.012, pixel_size: float = 0.012, font_size: int = 64, color: Color = Color(1, 1, 1, 0.9), outline_size: int = 0, max_width: float = 0.0) -> Label3D:
	return label(parent, node_name, text, Vector3(xz.x, y, xz.y), pixel_size, font_size, color, Vector3(-90, 0, 0), false, outline_size, Color(0, 0, 0, 0.55), max_width)


static func static_box(parent: Node, node_name: String, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = pos
	body.rotation_degrees = rot_deg
	var pm := PhysicsMaterial.new()
	pm.friction = 0.85
	pm.bounce = 0.0
	body.physics_material_override = pm
	parent.add_child(body)
	return body
