extends RigidBody3D
## Interaktives Auftragspaket mit echter Physik (Schwerkraft, Reibung, Stoesse).

const MeshKit = preload("res://scripts/world/mesh_kit.gd")

var package_id := "P-1042"
var half_height := 0.18
var size := Vector3(0.46, 0.36, 0.40)
var marker: Node3D
var _marker_base_y := 0.0


func _ready() -> void:
	mass = 3.2
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	angular_damp = 0.6
	linear_damp = 0.1
	var pm := PhysicsMaterial.new()
	pm.friction = 0.85
	pm.bounce = 0.05
	physics_material_override = pm
	_build_collider()
	_build_visuals()


func _build_collider() -> void:
	var cs := CollisionShape3D.new()
	cs.name = "Collider"
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	add_child(cs)


func _build_visuals() -> void:
	var cardboard := MeshKit.surface(31, 0.05, Color("9a693b"), Color("c99862"), 0.9, 0.0, 0.55, Vector3(1.2, 1.2, 1.2), 128)
	var body := MeshInstance3D.new()
	body.name = "Carton"
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = cardboard
	body.mesh = bm
	add_child(body)

	# Klebeband oben und an den Stirnseiten
	var tape := MeshKit.plain(Color("d9b878"), 0.32)
	MeshKit.box(body, "TapeTop", Vector3(size.x + 0.006, 0.006, 0.075), Vector3(0, size.y * 0.5, 0), tape, Vector3.ZERO, false)
	MeshKit.box(body, "TapeFront", Vector3(0.075, size.y + 0.006, 0.006), Vector3(0, 0, size.z * 0.5), tape, Vector3.ZERO, false)
	MeshKit.box(body, "TapeBack", Vector3(0.075, size.y + 0.006, 0.006), Vector3(0, 0, -size.z * 0.5), tape, Vector3.ZERO, false)

	# Umreifungsbaender (gelb-orange)
	var strap := MeshKit.plain(Color("e9a326"), 0.42, 0.05)
	MeshKit.box(body, "StrapL", Vector3(0.035, size.y + 0.012, size.z + 0.012), Vector3(-0.12, 0, 0), strap, Vector3.ZERO, false)
	MeshKit.box(body, "StrapR", Vector3(0.035, size.y + 0.012, size.z + 0.012), Vector3(0.12, 0, 0), strap, Vector3.ZERO, false)

	# Beschriftungen (an der Anfahrtseite -X und an der Suedseite +Z).
	# Die Etiketten liegen knapp vor den Umreifungsbaendern, damit die
	# Baender den Text nicht verdecken, und werden auf die Flaeche begrenzt.
	var ink := Color("2b1d10")
	var red := Color("b3261e")
	MeshKit.sign_label(body, "LabelWest", package_id, Vector3(-size.x * 0.5 - 0.006, 0.02, 0), size.z - 0.05, 0.0018, 64, ink, Vector3(0, -90, 0))
	MeshKit.sign_label(body, "LabelSouth", package_id, Vector3(0, 0.02, size.z * 0.5 + 0.008), size.x - 0.08, 0.0018, 64, ink, Vector3.ZERO)
	MeshKit.sign_label(body, "LabelEast", "FRAGIL", Vector3(size.x * 0.5 + 0.006, 0.02, 0), size.z - 0.05, 0.0017, 64, red, Vector3(0, 90, 0))
	MeshKit.sign_label(body, "LabelNorth", "FRAGIL", Vector3(0, 0.02, -size.z * 0.5 - 0.008), size.x - 0.08, 0.0018, 64, red, Vector3(0, 180, 0))

	# Schwebender Markierungspfeil ueber dem Auftragspaket
	marker = Node3D.new()
	marker.name = "Marker"
	_marker_base_y = size.y * 0.5 + 0.62
	marker.position = Vector3(0, _marker_base_y, 0)
	add_child(marker)
	var marker_mat := MeshKit.emissive(Color("ffb02e"), 2.2)
	MeshKit.cyl(marker, "Arrow", 0.085, 0.0, 0.18, Vector3(0, 0, 0), marker_mat, Vector3.ZERO, 4, false)
	MeshKit.cyl(marker, "ArrowStem", 0.035, 0.035, 0.18, Vector3(0, 0.19, 0), marker_mat, Vector3.ZERO, 8, false)


func _process(delta: float) -> void:
	if marker != null:
		marker.rotate_y(delta * 1.6)
		marker.position.y = _marker_base_y + sin(Time.get_ticks_msec() * 0.003) * 0.05


func reset_to(pos: Vector3, yaw: float = 0.0) -> void:
	freeze = false
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
