extends CanvasLayer
## HUD: Auftrag, Status, KI-Protokoll, Pause- und Ergebnis-Overlay.

signal resume_requested
signal restart_requested
signal menu_requested
signal quit_requested

const UI = preload("res://scripts/ui/ui_theme.gd")

var _root: Control
var _session
var _status_dot: ColorRect
var _status_label: Label
var _step_label: Label
var _time_label: Label
var _mode_label: Label
var _mission_header: Label
var _mission_title: Label
var _mission_desc: Label
var _activity_panel: PanelContainer
var _activity_label: Label
var _log_text: RichTextLabel
var _log_empty := true
var _pause_overlay: Control
var _end_overlay: Control
var _end_title: Label
var _end_reason: Label
var _end_stats: Label
var _status_code := "idle"
var _activity_base := ""
var _tool_desc := ""
var _last_time_secs := -1


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.name = "HudRoot"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_mission_panel()
	_build_activity_pill()
	_build_log_panel()
	_build_hint()
	_build_pause_overlay()
	_build_end_overlay()
	_root.visible = false


func bind_session(s) -> void:
	_session = s


func set_mission(header: String, title: String, desc: String) -> void:
	if _mission_header == null:
		return
	_mission_header.text = header
	_mission_title.text = title
	_mission_desc.text = desc


func _build_mission_panel() -> void:
	var wrap := Control.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.offset_left = 24
	wrap.offset_top = 24
	wrap.offset_right = 24 + 456
	wrap.offset_bottom = 24 + 184
	_root.add_child(wrap)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UI.panel_box(Color(0.043, 0.063, 0.086, 0.86), 14, Color(1, 1, 1, 0.09), 1, 16))
	wrap.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top)
	_mission_header = UI.make_label("AUFTRAG", 12, UI.ACCENT)
	top.add_child(_mission_header)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	_step_label = UI.make_label("Zug 0/24", 12, UI.MUTED)
	top.add_child(_step_label)
	_mission_title = UI.make_label("", 20, UI.TEXT)
	vb.add_child(_mission_title)
	_mission_desc = UI.make_label("", 13, Color("b7c4d1"))
	_mission_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mission_desc.custom_minimum_size = Vector2(410, 0)
	vb.add_child(_mission_desc)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bottom)
	_status_dot = ColorRect.new()
	_status_dot.color = UI.MUTED
	_status_dot.custom_minimum_size = Vector2(10, 10)
	_status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_status_dot)
	_status_label = UI.make_label("BEREIT", 13, UI.MUTED)
	bottom.add_child(_status_label)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(sp2)
	_time_label = UI.make_label("0:00", 13, UI.MUTED)
	bottom.add_child(_time_label)


func _build_activity_pill() -> void:
	_activity_panel = PanelContainer.new()
	_activity_panel.anchor_left = 0.5
	_activity_panel.anchor_right = 0.5
	_activity_panel.anchor_top = 0.0
	_activity_panel.anchor_bottom = 0.0
	_activity_panel.offset_left = -280
	_activity_panel.offset_right = 280
	_activity_panel.offset_top = 24
	_activity_panel.offset_bottom = 66
	_activity_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_activity_panel.add_theme_stylebox_override("panel", UI.panel_box(Color(0.055, 0.085, 0.12, 0.92), 21, Color(1.0, 0.69, 0.18, 0.35), 1, 10))
	_root.add_child(_activity_panel)
	_activity_label = UI.make_label("", 14, UI.ACCENT)
	_activity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_activity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_activity_label.clip_text = true
	_activity_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_activity_panel.add_child(_activity_label)
	_activity_panel.visible = false


func _build_log_panel() -> void:
	var wrap := Control.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.anchor_left = 1.0
	wrap.anchor_right = 1.0
	wrap.anchor_top = 0.0
	wrap.anchor_bottom = 0.0
	wrap.offset_left = -24 - 440
	wrap.offset_right = -24
	wrap.offset_top = 24
	wrap.offset_bottom = 24 + 450
	_root.add_child(wrap)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UI.panel_box(Color(0.043, 0.063, 0.086, 0.84), 14, Color(1, 1, 1, 0.09), 1, 14))
	wrap.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(head)
	head.add_child(UI.make_label("KI-PROTOKOLL", 12, UI.MUTED))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(sp)
	_mode_label = UI.make_label("", 11, UI.ACCENT)
	_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mode_label.clip_text = true
	_mode_label.custom_minimum_size = Vector2(220, 0)
	head.add_child(_mode_label)
	_log_text = RichTextLabel.new()
	_log_text.bbcode_enabled = true
	_log_text.scroll_active = true
	_log_text.scroll_following = true
	_log_text.selection_enabled = false
	_log_text.focus_mode = Control.FOCUS_NONE
	_log_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_text.add_theme_font_size_override("normal_font_size", 14)
	_log_text.add_theme_font_size_override("bold_font_size", 14)
	_log_text.add_theme_color_override("default_color", UI.TEXT)
	_log_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_log_text)


func _build_hint() -> void:
	var hint := UI.make_label("Tab Kamera: Frei ↔ Roboter folgen  ·  Maus umsehen  ·  Esc Pause\nFreie Kamera: WASD bewegen  ·  Q/E runter/hoch  ·  Shift schneller", 12, Color(0.82, 0.88, 0.94, 0.78))
	hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 1)
	hint.anchor_left = 0.0
	hint.anchor_top = 1.0
	hint.anchor_right = 0.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 26
	hint.offset_right = 900
	hint.offset_top = -62
	hint.offset_bottom = -18
	_root.add_child(hint)


func _build_pause_overlay() -> void:
	_pause_overlay = Control.new()
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_pause_overlay)
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.025, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_box(Color(0.05, 0.075, 0.105, 0.97), 16, Color(1, 1, 1, 0.1), 1, 24))
	panel.custom_minimum_size = Vector2(440, 0)
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	vb.add_child(UI.make_label("PAUSE", 30, UI.TEXT))
	var sub := UI.make_label("Die Simulation steht. Die KI wartet, bis es weitergeht.", 14, UI.MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sub)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	vb.add_child(spacer)
	var b_resume := UI.make_button("Weiter", true, 48, 17)
	b_resume.pressed.connect(func(): resume_requested.emit())
	vb.add_child(b_resume)
	var b_restart := UI.make_button("Mission neu starten", false, 44, 15)
	b_restart.pressed.connect(func(): restart_requested.emit())
	vb.add_child(b_restart)
	var b_menu := UI.make_button("Hauptmenü", false, 44, 15)
	b_menu.pressed.connect(func(): menu_requested.emit())
	vb.add_child(b_menu)
	var b_quit := UI.make_button("Beenden", false, 38, 13)
	b_quit.pressed.connect(func(): quit_requested.emit())
	vb.add_child(b_quit)


func _build_end_overlay() -> void:
	_end_overlay = Control.new()
	_end_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_end_overlay)
	_end_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end_overlay.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.025, 0.64)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_box(Color(0.05, 0.075, 0.105, 0.97), 16, Color(1, 1, 1, 0.1), 1, 26))
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	vb.add_child(UI.make_label("MISSION", 12, UI.MUTED))
	_end_title = UI.make_label("MISSION ERFÜLLT", 34, UI.GOOD)
	vb.add_child(_end_title)
	_end_reason = UI.make_label("", 15, Color("c3ced9"))
	_end_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_reason.custom_minimum_size = Vector2(500, 0)
	vb.add_child(_end_reason)
	_end_stats = UI.make_label("", 13, UI.MUTED)
	vb.add_child(_end_stats)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	vb.add_child(spacer)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	var again := UI.make_button("Nochmal", true, 48, 17)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.pressed.connect(func(): restart_requested.emit())
	row.add_child(again)
	var to_menu := UI.make_button("Zum Hauptmenü", false, 48, 16)
	to_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	to_menu.pressed.connect(func(): menu_requested.emit())
	row.add_child(to_menu)


# ---------------------------------------------------------------------------
# Oeffentliche API
# ---------------------------------------------------------------------------

func show_game(mode_text: String) -> void:
	_root.visible = true
	_pause_overlay.visible = false
	_end_overlay.visible = false
	_log_text.clear()
	_log_empty = true
	_mode_label.text = mode_text.to_upper() if mode_text != "" else ""
	_step_label.text = "Zug 0/%d" % int(_session.max_steps) if _session != null else "Zug 0/24"
	_time_label.text = "0:00"
	_last_time_secs = -1
	_status_dot.color = UI.MUTED
	_status_label.text = "BEREIT"
	_status_label.add_theme_color_override("font_color", UI.MUTED)
	_status_code = "idle"
	_activity_base = "BEREIT"
	_tool_desc = ""
	_activity_panel.visible = false


func hide_all() -> void:
	_root.visible = false
	_pause_overlay.visible = false
	_end_overlay.visible = false
	_activity_panel.visible = false


func add_log(entry: Dictionary) -> void:
	if _log_text == null:
		return
	if _log_empty:
		_log_text.clear()
		_log_empty = false
	var kind := str(entry.get("kind", "system"))
	var raw := str(entry.get("text", ""))
	var t := raw.replace("[", "[lb]")
	var line := ""
	match kind:
		"ai":
			line = "[color=#ffb02e][b]KI[/b][/color]  [color=#e6edf5]" + t + "[/color]"
		"demo":
			line = "[color=#ffb02e][b]DEMO[/b][/color]  [color=#e6edf5]" + t + "[/color]"
		"tool":
			line = "[color=#ffb02e]▸ " + t + "[/color]"
		"robot":
			line = "[color=#8fd8ff][b]ROBOTER[/b][/color]  [color=#e6edf5]" + t + "[/color]"
		"world":
			line = "[color=#c9b3ff][i]" + t + "[/i][/color]"
		"result":
			line = ("[color=#5ce08a]" if raw.begins_with("✓") else "[color=#ff8a8a]") + t + "[/color]"
		_:
			line = "[color=#8fa0b3][i]" + t + "[/i][/color]"
	_log_text.append_text(line + "\n")


func set_status(code: String, text: String) -> void:
	_status_code = code
	_status_label.text = text
	var col := UI.MUTED
	match code:
		"thinking":
			col = UI.INFO
		"working":
			col = UI.ACCENT
		"success":
			col = UI.GOOD
		"failed":
			col = UI.BAD
		_:
			col = UI.MUTED
	_status_label.add_theme_color_override("font_color", col)
	_status_dot.color = col
	_activity_base = text
	_update_activity()


func set_step(step: int, max_steps: int) -> void:
	_step_label.text = "Zug %d/%d" % [step, max_steps]


func set_tool(text: String) -> void:
	_tool_desc = text
	_update_activity()


func _update_activity() -> void:
	if _activity_panel == null:
		return
	if _status_code == "thinking" or _status_code == "working":
		var t := _activity_base
		if _status_code == "working" and _tool_desc != "":
			t = "FÜHRT AUS  ·  " + _tool_desc
		elif _status_code == "thinking":
			t = "KI DENKT NACH …"
		_activity_label.text = t
		_activity_label.add_theme_color_override("font_color", UI.ACCENT if _status_code == "working" else UI.INFO)
		_activity_panel.visible = true
	else:
		_activity_panel.visible = false


func show_pause(p: bool) -> void:
	_pause_overlay.visible = p
	if p:
		_activity_panel.visible = false
	else:
		_update_activity()


func show_end(success: bool, reason: String, steps: int, elapsed: float, mode_text: String) -> void:
	_end_title.text = "MISSION ERFÜLLT" if success else "MISSION GESCHEITERT"
	_end_title.add_theme_color_override("font_color", UI.GOOD if success else UI.BAD)
	_end_reason.text = reason
	_end_stats.text = "Modus: %s   ·   Züge: %d   ·   Zeit: %d:%02d" % [mode_text, steps, int(elapsed / 60.0), int(elapsed) % 60]
	_pause_overlay.visible = false
	_activity_panel.visible = false
	_end_overlay.visible = true


func _process(_delta: float) -> void:
	if _session == null or not _root.visible:
		return
	var secs := int(_session.elapsed)
	if secs != _last_time_secs:
		_last_time_secs = secs
		_time_label.text = "%d:%02d" % [int(secs / 60.0), secs % 60]
