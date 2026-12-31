extends RefCounted
## Werkzeuge (Tools), die die KI aufrufen kann, plus System-Prompt und Texthelfer.

const TOOL_NAMES := ["drive_to", "turn_to", "pick_up", "put_down", "drop", "wait", "finish"]


static func exists(tool_name: String) -> bool:
	return TOOL_NAMES.has(tool_name)


static func to_float(v):
	if v == null:
		return null
	if v is float or v is int:
		return float(v)
	if v is String:
		var s: String = v.strip_edges().replace(",", ".")
		if s.is_valid_float():
			return s.to_float()
	return null


static func definitions() -> Array:
	return [
		{
			"type": "function",
			"function": {
				"name": "drive_to",
				"description": "Fährt den Roboter zu einer Position (x, z) auf freier Fläche. Der Roboter dreht sich selbst in Fahrtrichtung und bremst am Ziel. Meldet 'blockiert', wenn ein Hindernis im Weg ist.",
				"parameters": {
					"type": "object",
					"properties": {
						"x": {"type": "number", "description": "Ziel-X in Metern (Osten positiv), erlaubt -21 bis 21."},
						"z": {"type": "number", "description": "Ziel-Z in Metern (Süden positiv), erlaubt -13 bis 13."}
					},
					"required": ["x", "z"]
				}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "turn_to",
				"description": "Dreht den Roboter auf der Stelle, sodass er den Punkt (x, z) anblickt. Nötig, bevor pick_up ein Paket greifen kann, das nicht direkt vor dem Roboter liegt.",
				"parameters": {
					"type": "object",
					"properties": {
						"x": {"type": "number", "description": "X des anzublickenden Punktes in Metern."},
						"z": {"type": "number", "description": "Z des anzublickenden Punktes in Metern."}
					},
					"required": ["x", "z"]
				}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "pick_up",
				"description": "Fährt den Arm zum Paket, schließt den Greifer und hebt das Paket an. Der Roboter muss etwa 0,95 m entfernt sein und das Paket anblicken. Fährt selbst nicht.",
				"parameters": {
					"type": "object",
					"properties": {
						"package_id": {"type": "string", "description": "ID des Pakets, z.B. P-1042."}
					},
					"required": ["package_id"]
				}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "put_down",
				"description": "Senkt den Arm und setzt das getragene Paket vorsichtig vor dem Roboter ab (etwa 0,9 m in Blickrichtung). Funktioniert nur, wenn der Roboter ein Paket trägt.",
				"parameters": {"type": "object", "properties": {}}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "drop",
				"description": "Öffnet den Greifer sofort. Das getragene Paket fällt mit der Schwerkraft zu Boden. Funktioniert nur, wenn der Roboter ein Paket trägt.",
				"parameters": {"type": "object", "properties": {}}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "wait",
				"description": "Wartet kurz (0 bis 5 Sekunden), z.B. bis ein fallendes Paket zur Ruhe gekommen ist.",
				"parameters": {
					"type": "object",
					"properties": {
						"seconds": {"type": "number", "description": "Wartezeit in Sekunden, 0 bis 5."}
					},
					"required": ["seconds"]
				}
			}
		},
		{
			"type": "function",
			"function": {
				"name": "finish",
				"description": "Meldet die Mission als abgeschlossen. Das klappt nur, wenn das Paket frei in der Zielzone liegt.",
				"parameters": {
					"type": "object",
					"properties": {
						"message": {"type": "string", "description": "Kurze Abschlussmeldung auf Deutsch."}
					},
					"required": ["message"]
				}
			}
		}
	]


static func describe_call(tool_name: String, args: Dictionary) -> String:
	match tool_name:
		"drive_to":
			return "drive_to(x=%s, z=%s)" % [str(args.get("x", "?")), str(args.get("z", "?"))]
		"turn_to":
			return "turn_to(x=%s, z=%s)" % [str(args.get("x", "?")), str(args.get("z", "?"))]
		"pick_up":
			return "pick_up(package_id=%s)" % str(args.get("package_id", "?"))
		"put_down":
			return "put_down()"
		"drop":
			return "drop()"
		"wait":
			return "wait(seconds=%s)" % str(args.get("seconds", "?"))
		"finish":
			return "finish(message=%s)" % str(args.get("message", ""))
		_:
			return "%s(...)" % tool_name


static func system_prompt() -> String:
	var lines: Array[String] = [
		"Du bist der Steuercomputer eines autonomen Lagerroboters (Typ R7) in der Lagerhalle B.",
		"",
		"AUFTRAG",
		"Bringe das Paket P-1042 in die Zielzone „Ladestelle 2“ und lege es dort ab. Es zählt nur als geliefert, wenn das Paket frei in der Zielzone liegt und nicht mehr getragen wird.",
		"",
		"SO STEUERST DU DEN ROBOTER",
		"Du steuerst den Roboter nur über Werkzeuge. Rufe pro Antwort genau ein Werkzeug auf. Nach jedem Aufruf bekommst du eine Ergebnisnachricht und eine neue Lage.",
		"Arbeitsablauf:",
		"1. Fahre mit drive_to in die Nähe des Pakets. Halte etwa 0,95 m Abstand, damit der Roboter das Paket nicht anstößt. Von Westen kommend: x = Paket-x - 0,95, z = Paket-z.",
		"2. Richte den Roboter mit turn_to auf das Paket aus.",
		"3. Nimm das Paket mit pick_up auf (package_id \"P-1042\").",
		"4. Fahre mit drive_to zur Zielzone. Das getragene Paket schwebt etwa 0,9 m vor dem Roboter. Am einfachsten fährst du direkt auf den Mittelpunkt der Zielzone zu; dann landet das Paket in der Zone.",
		"5. Setze das Paket mit put_down ab. put_down ist sanfter als drop.",
		"6. Prüfe die Lage. Liegt das Paket in der Zielzone, rufe finish auf.",
		"",
		"HALLE UND HINDERNISSE (Meter; X nach Osten, Z nach Süden)",
		"- Halle: x von -21 bis 21, z von -13 bis 13. Bleib innerhalb.",
		"- Regale (fest, nicht durchfahrbar): drei Reihen von x=-6,2 bis x=10,4 bei z=-10,2, z=-6,8 und z=-3,4 (jeweils 1,2 m tief).",
		"- Freie Hauptgasse im Süden: z=5,5 von x=-20 bis x=12.",
		"- Freie Quergasse im Osten: x=14 von z=-12 bis z=12.",
		"- Westlich der Regale (x < -7) und östlich (x > 11) ist alles frei.",
		"- Weitere Hindernisse: Gabelstapler bei (17,5; 3,5), Stützpfeiler bei (-8; 2,4) und (8; 2,4), Ladestation bei (-18,7; 1,4).",
		"- Die Zielzone liegt bei x=14,5, z=-7,5 und ist 3,2 m × 3,2 m groß.",
		"",
		"REGELN",
		"- Erfinde keine Koordinaten. Nutze die Werte aus der Lage.",
		"- Fahre nicht quer durch Regale. Plane bei Bedarf Zwischenpunkte in der Hauptgasse (z.B. x=12, z=5,5) und dann in der Quergasse (x=14).",
		"- Wenn ein Werkzeug einen Fehler meldet, lies die Meldung und korrigiere dich.",
		"- Antworte knapp auf Deutsch. Erkläre in einem kurzen Satz, was du tust.",
	]
	return "\n".join(lines)
