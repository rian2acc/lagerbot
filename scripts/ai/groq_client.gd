extends Node
## Minimaler Groq-Client (OpenAI-kompatibel) mit Werkzeug-Aufrufen.

const DEFAULT_BASE_URL := "https://api.groq.com/openai/v1"


func chat(api_key: String, base_url: String, model: String, messages: Array, tools: Array) -> Dictionary:
	var url := base_url.strip_edges().trim_suffix("/") + "/chat/completions"
	var body := {
		"model": model,
		"messages": messages,
		"tools": tools,
		"tool_choice": "auto",
		"temperature": 0.1,
	}
	var resp: Dictionary = await _request_with_retry(url, api_key, HTTPClient.METHOD_POST, JSON.stringify(body))
	if not resp.get("ok", false):
		return {"ok": false, "error": resp.get("error", "Anfrage fehlgeschlagen.")}
	var data = resp.get("data")
	if not (data is Dictionary):
		return {"ok": false, "error": "Die API hat keine gültige JSON-Antwort geliefert."}
	var choices = data.get("choices")
	if not (choices is Array) or choices.is_empty():
		var e := _api_error_text(data)
		return {"ok": false, "error": e if e != "" else "Die API hat keine Antwort zurückgegeben."}
	var first = choices[0]
	if not (first is Dictionary):
		return {"ok": false, "error": "Unerwartetes Antwortformat der API."}
	var message = first.get("message")
	if not (message is Dictionary):
		return {"ok": false, "error": "Die API-Antwort enthält keine Nachricht."}
	return {"ok": true, "message": message, "usage": data.get("usage", {})}


func list_models(api_key: String, base_url: String) -> Dictionary:
	var url := base_url.strip_edges().trim_suffix("/") + "/models"
	var resp: Dictionary = await _request_with_retry(url, api_key, HTTPClient.METHOD_GET, "")
	if not resp.get("ok", false):
		return {"ok": false, "error": str(resp.get("error", "Modelle konnten nicht geladen werden."))}
	var data = resp.get("data")
	var models: Array[String] = []
	if data is Dictionary and data.get("data") is Array:
		for m in data["data"]:
			if m is Dictionary and m.has("id"):
				models.append(str(m["id"]))
	models.sort()
	if models.is_empty():
		return {"ok": false, "error": "Keine Modelle gefunden."}
	return {"ok": true, "models": models}


func _request_with_retry(url: String, api_key: String, method: int, body: String) -> Dictionary:
	var last: Dictionary = {"ok": false, "error": "Unbekannter Fehler."}
	for attempt in 3:
		var r: Dictionary = await _http_request(url, api_key, method, body)
		if r.get("transport_error", false):
			last = {"ok": false, "error": str(r.get("error", "Netzwerkfehler."))}
			if attempt < 2:
				await get_tree().create_timer(1.2).timeout
				continue
			return last
		var code: int = int(r.get("status", 0))
		if code >= 200 and code < 300:
			r["ok"] = true
			return r
		var api_msg := _api_error_text(r.get("data"))
		if code == 429:
			last = {"ok": false, "error": "Groq ist gerade ausgelastet (429 – zu viele Anfragen). " + api_msg}
			if attempt < 2:
				var wait_s := clampf(float(r.get("retry_after", 4.0)), 1.0, 20.0)
				print("[Groq] 429 – warte %.1f s" % wait_s)
				await get_tree().create_timer(wait_s).timeout
				continue
			return last
		if code >= 500:
			last = {"ok": false, "error": "Groq-Serverfehler (%d). %s" % [code, api_msg]}
			if attempt < 2:
				await get_tree().create_timer(1.5).timeout
				continue
			return last
		if code == 401:
			return {"ok": false, "error": "API-Schlüssel ungültig oder abgelaufen (401). Prüfe den Schlüssel in der Groq-Konsole."}
		if code == 404:
			var hint := (": " + api_msg) if api_msg != "" else "."
			return {"ok": false, "error": "Modell oder Adresse nicht gefunden (404)%s Prüfe den Modellnamen." % hint}
		if code == 400:
			return {"ok": false, "error": "Groq hat die Anfrage abgelehnt (400). " + api_msg}
		return {"ok": false, "error": "API-Fehler (%d). %s" % [code, api_msg]}
	return last


func _http_request(url: String, api_key: String, method: int, body: String) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 60.0
	http.use_threads = true
	add_child(http)
	var headers := PackedStringArray([
		"Authorization: Bearer " + api_key,
		"Content-Type: application/json",
		"Accept: application/json",
	])
	var err := http.request(url, headers, method, body)
	if err != OK:
		http.queue_free()
		return {"transport_error": true, "status": 0, "error": "Anfrage konnte nicht gestartet werden (Fehler %d). Prüfe die API-Adresse." % err}
	var res: Array = await http.request_completed
	http.queue_free()
	var result_code: int = int(res[0])
	var http_code: int = int(res[1])
	var resp_headers: PackedStringArray = res[2]
	var body_bytes: PackedByteArray = res[3]
	if result_code != HTTPRequest.RESULT_SUCCESS:
		return {"transport_error": true, "status": 0, "error": _transport_error_text(result_code)}
	var text := body_bytes.get_string_from_utf8()
	var parsed = JSON.parse_string(text) if text.strip_edges() != "" else null
	var retry_after := 4.0
	for h in resp_headers:
		var lower := h.to_lower()
		if lower.begins_with("retry-after:"):
			var v := h.split(":", true, 1)[1].strip_edges()
			if v.is_valid_float():
				retry_after = v.to_float()
	return {"transport_error": false, "status": http_code, "data": parsed, "raw": text, "retry_after": retry_after}


func _api_error_text(data) -> String:
	if data is Dictionary:
		var err = data.get("error")
		if err is Dictionary:
			return str(err.get("message", ""))
		if err is String:
			return err
		if data.has("message"):
			return str(data.get("message", ""))
	return ""


func _transport_error_text(code: int) -> String:
	match code:
		HTTPRequest.RESULT_CANT_CONNECT:
			return "Keine Verbindung zum Server. Prüfe die Internetverbindung und die API-Adresse."
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "Serveradresse konnte nicht aufgelöst werden. Prüfe die Internetverbindung."
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "Sichere Verbindung (TLS) fehlgeschlagen. Prüfe Datum und Uhrzeit des PCs."
		HTTPRequest.RESULT_TIMEOUT:
			return "Zeitüberschreitung bei der KI-Anfrage."
		HTTPRequest.RESULT_NO_RESPONSE:
			return "Der Server hat nicht geantwortet."
		_:
			return "Netzwerkfehler (Code %d). Prüfe die Internetverbindung." % code
