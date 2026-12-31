extends RefCounted
## Werkzeuge (Tools), die die KI aufrufen kann, plus Texthelfer.
## Die Grundwerkzeuge sind fuer alle Level gleich. Jedes Level kann eigene
## Werkzeuge dazugeben (siehe Szenario-Module unter res://scripts/scenarios/).

const TOOL_NAMES := ["drive_to", "turn_to", "pick_up", "put_down", "drop", "wait", "finish"]


static func exists(tool_name: String, extra_names: Array = []) -> bool:
	return TOOL_NAMES.has(tool_name) or extra_names.has(tool_name)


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


static func base_definitions() -> Array:
	return [
		{
			"type": "function",
			"function": {
				"name": "drive_to",
				"description": "Fährt den Roboter zu einer Position (x, z) auf freier Fläche. Der Roboter dreht sich selbst in Fahrtrichtung und bremst am Ziel. Meldet 'blockiert', wenn ein Hindernis im Weg ist. Fährt geradlinig – plane bei Hindernissen Zwischenpunkte.",
				"parameters": {
					"type": "object",
					"properties": {
						"x": {"type": "number", "description": "Ziel-X in Metern (Osten positiv). Erlaubte Fläche steht in der Lage."},
						"z": {"type": "number", "description": "Ziel-Z in Metern (Süden positiv). Erlaubte Fläche steht in der Lage."}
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
						"package_id": {"type": "string", "description": "ID des Pakets, wie in der Lage angegeben."}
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
				"description": "Wartet kurz (0 bis 5 Sekunden), z.B. bis ein fallendes Paket zur Ruhe gekommen ist oder ein Vorgang abgeschlossen ist.",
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
				"description": "Meldet die Mission als abgeschlossen. Das klappt nur, wenn das Missionsziel wirklich erfüllt ist.",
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
		"open_door":
			return "open_door()"
		"talk":
			return "talk(text=%s)" % str(args.get("text", ""))
		"fire_weapon":
			return "fire_weapon(target=%s)" % str(args.get("target", "?"))
		"push_pallet":
			return "push_pallet()"
		"call_help":
			return "call_help()"
		"scan_label":
			return "scan_label()"
		"call_dispatch":
			return "call_dispatch()"
		_:
			return "%s(...)" % tool_name
