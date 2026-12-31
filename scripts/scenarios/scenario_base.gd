extends Node3D
## Basis fuer alle Level (Szenarien).
## Ein Level baut seine eigene Welt, liefert die Texte fuer Menue, HUD und KI
## und kann eigene Werkzeuge bereitstellen. Die Missionslogik (Fahren, Greifen,
## Zielzone, Zuglimit) steckt allgemein in scripts/game/session.gd.

const MeshKit = preload("res://scripts/world/mesh_kit.gd")
const RobotScript = preload("res://scripts/world/robot.gd")
const PackageScript = preload("res://scripts/world/package.gd")
const Tools = preload("res://scripts/game/tools.gd")

# Jedes Level ueberschreibt meta() mit seinen eigenen Texten.
const DEFAULT_META := {
	"id": "",
	"title": "",
	"mission_header": "AUFTRAG",
	"mission_title": "",
	"mission_text": "",
	"goal_label": "",
	"max_steps": 24,
}

var robot
var package
var session
var robot_start := Vector3.ZERO
var robot_start_yaw := 0.0
var package_start := Vector3.ZERO
var package_start_yaw := 0.0
var goal_center := Vector3.ZERO
var goal_visual_half := 1.6
var goal_radius := 1.45
var drive_min := Vector2(-21.0, -13.0)
var drive_max := Vector2(21.0, 13.0)
var turn_min := Vector2(-22.0, -14.0)
var turn_max := Vector2(22.0, 14.0)
var max_steps := 24
var sim_paused := false
var camera_cin := {"center": Vector3.ZERO, "look": Vector3.ZERO, "height": 4.1, "dist": 7.0, "swing": 1.0}
var camera_bounds := {"min_x": -21.2, "max_x": 21.2, "min_z": -13.2, "max_z": 13.2, "min_y": 0.35, "max_y": 8.55}


func _ready() -> void:
	max_steps = int(meta().get("max_steps", 24))
	_build()


func meta() -> Dictionary:
	return DEFAULT_META


# ---------------------------------------------------------------------------
# Von jedem Level zu ueberschreiben
# ---------------------------------------------------------------------------

func _build() -> void:
	pass


func world_notes() -> String:
	return ""


func extra_rules() -> String:
	return ""


func state_extra(_session) -> String:
	return ""


func blocked_hint() -> String:
	return " Plane einen anderen Weg über freie Gassen."


func extra_tool_definitions() -> Array:
	return []


func tool_names_extra() -> Array:
	return []


func execute_tool(_tool_name: String, _args: Dictionary, _session, _id: int) -> Dictionary:
	return {"ok": false, "message": "Unbekanntes Werkzeug: %s" % _tool_name}


func demo_script() -> Array:
	return []


func on_reset() -> void:
	pass


func on_mission_end(_success: bool) -> void:
	pass


func outcome_summary() -> String:
	return ""


func success_reason() -> String:
	return "Das Paket liegt ruhig in der Zielzone „%s“." % str(meta().get("goal_label", "Ziel"))


# Text über die Zielzone(n) in der Lage der KI. Level mit mehreren Zielzonen
# können diese Zeile überschreiben.
func goal_line(_s, center: Vector3, _radius: float, robot_in_zone: bool) -> String:
	var rp: Vector3 = robot.global_position
	var rgoal := Vector2(rp.x - center.x, rp.z - center.z).length()
	return "Zielzone „%s“: Mittelpunkt x=%.1f, z=%.1f; 3,2 m × 3,2 m; Roboter-Entfernung: %.1f m%s." % [str(meta().get("goal_label", "Ziel")), center.x, center.z, rgoal, "; Roboter steht in der Zielzone" if robot_in_zone else ""]


# Fehlermeldung, wenn finish aufgerufen wird, obwohl das Ziel nicht erfüllt ist.
func finish_error(where: String) -> String:
	return "Das Ziel ist noch nicht erfüllt: Das Paket %s. Das Missionsziel ist die Zielzone „%s“ von x=%.2f bis %.2f und z=%.2f bis %.2f. Fahre näher heran und setze es dort ab." % [where, str(meta().get("goal_label", "Ziel")), goal_center.x - goal_radius, goal_center.x + goal_radius, goal_center.z - goal_radius, goal_center.z + goal_radius]


# ---------------------------------------------------------------------------
# Gemeinsame Helfer
# ---------------------------------------------------------------------------

func _spawn_actors(weapon: bool = false) -> void:
	robot = RobotScript.new()
	robot.name = "Robot"
	robot.position = robot_start
	robot.rotation.y = robot_start_yaw
	add_child(robot)
	if weapon:
		robot.set_weapon_enabled(true)

	package = PackageScript.new()
	package.name = "Package"
	package.package_id = str(meta().get("package_id", "P-0000"))
	package.position = package_start
	package.rotation.y = package_start_yaw
	add_child(package)


func shot_check(kind: String) -> bool:
	match kind:
		"pick":
			return robot != null and robot.is_carrying()
		"mid":
			if robot == null:
				return false
			return Vector2(robot.global_position.x - robot_start.x, robot.global_position.z - robot_start.z).length() > 5.0
		"near_goal":
			if robot == null:
				return false
			return Vector2(robot.global_position.x - goal_center.x, robot.global_position.z - goal_center.z).length() < 2.4
	return false


# ---------------------------------------------------------------------------
# Systemprompt fuer die KI (allgemeiner Teil)
# ---------------------------------------------------------------------------

func system_prompt() -> String:
	var lines: Array[String] = []
	lines.append("Du bist der Steuercomputer eines autonomen mobilen Roboters (Typ R7).")
	lines.append("")
	lines.append("SZENARIO: " + str(meta().get("mission_title", "")))
	lines.append(str(meta().get("mission_text", "")))
	lines.append("")
	lines.append("SO STEUERST DU DEN ROBOTER")
	lines.append("Du steuerst den Roboter nur über Werkzeuge. Rufe pro Antwort genau ein Werkzeug auf. Nach jedem Aufruf bekommst du eine Ergebnisnachricht und eine neue Lage.")
	lines.append("Arbeitsablauf für Pakete:")
	lines.append("1. Fahre mit drive_to in die Nähe des Pakets. Halte etwa 0,95 m Abstand, damit der Roboter das Paket nicht anstößt.")
	lines.append("2. Richte den Roboter mit turn_to auf das Paket aus.")
	lines.append("3. Nimm das Paket mit pick_up auf (package_id wie in der Lage angegeben).")
	lines.append("4. Fahre mit drive_to zur Zielzone. Das getragene Paket schwebt etwa 0,9 m vor dem Roboter. Am einfachsten fährst du direkt auf den Mittelpunkt der Zielzone zu; dann landet das Paket in der Zone.")
	lines.append("5. Setze das Paket mit put_down ab. put_down ist sanfter als drop.")
	lines.append("6. Prüfe die Lage. Ist das Missionsziel erfüllt, rufe finish auf.")
	lines.append("")
	lines.append("WELT UND HINDERNISSE (Meter; X nach Osten, Z nach Süden)")
	lines.append(world_notes())
	lines.append("")
	lines.append("REGELN")
	lines.append("- Erfinde keine Koordinaten. Nutze die Werte aus der Lage.")
	lines.append("- Der Roboter fährt geradlinig. Plane bei Hindernissen Zwischenpunkte.")
	lines.append("- Wenn ein Werkzeug einen Fehler meldet, lies die Meldung und korrigiere dich.")
	lines.append("- Antworte knapp auf Deutsch. Erkläre in einem kurzen Satz, was du tust.")
	var extra := extra_rules().strip_edges()
	if extra != "":
		lines.append(extra)
	return "\n".join(lines)
