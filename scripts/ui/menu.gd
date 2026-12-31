extends CanvasLayer
## Hauptmenue: Levelwahl, Auftrag, API-Schluessel, Modellwahl, Start, Demo.

signal start_requested(api_key: String, model: String, remember: bool)
signal demo_requested
signal models_requested(api_key: String)
signal quit_requested
signal level_changed(index: int)

const UI = preload("res://scripts/ui/ui_theme.gd")

var _key_edit: LineEdit
var _model_edit: LineEdit
var _remember_check: CheckBox
var _error_label: Label
var _model_status: Label
var _models_btn: Button
var _models_popup: PopupMenu
var _models: Array = []
var _start_btn: Button
var _level_row: HBoxContainer
var _levels: Array = []
var _current_level := 0
var _mission_header: Label
var _mission_title: Label
var _mission_task: Label


func _ready() -> void:
	layer = 20
	_build()


func _build() -> void:
	var root := Control.new()
	root.name = "MenuRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.035, 0.28)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)

	# Verlauf links -> transparent, damit die Szene rechts sichtbar bleibt
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.035, 0.055, 0.97))
	grad.set_color(1, Color(0.02, 0.035, 0.055, 0.0))
	var grad_tex := GradientTexture2D.new()
	grad_tex.width = 256
	grad_tex.height = 8
	grad_tex.gradient = grad
	grad_tex.fill_from = Vector2(0, 0)
	grad_tex.fill_to = Vector2(1, 0)
	var grad_rect := TextureRect.new()
	grad_rect.texture = grad_tex
	grad_rect.stretch_mode = TextureRect.STRETCH_SCALE
	grad_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grad_rect.anchor_left = 0.0
	grad_rect.anchor_top = 0.0
	grad_rect.anchor_right = 0.86
	grad_rect.anchor_bottom = 1.0
	grad_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(grad_rect)

	var margin := MarginContainer.new()
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 0.0
	margin.anchor_bottom = 1.0
	margin.offset_left = 58
	margin.offset_right = 58 + 586
	margin.offset_top = 30
	margin.offset_bottom = -24
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)

	vbox.add_child(UI.make_label("AUTONOMES LAGERSYSTEM  ·  PROTOTYP", 12, UI.ACCENT))

	var title := RichTextLabel.new()
	title.bbcode_enabled = true
	title.fit_content = true
	title.scroll_active = false
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_color_override("default_color", UI.TEXT)
	title.add_theme_font_size_override("normal_font_size", 68)
	title.add_theme_font_size_override("bold_font_size", 68)
	title.text = "[b]LAGER[/b][color=#ffb02e][b]BOT[/b][/color]"
	title.custom_minimum_size = Vector2(0, 74)
	vbox.add_child(title)

	var subtitle := UI.make_label("KI steuert einen Lagerroboter in einer echten 3D-Physikwelt.", 16, UI.MUTED)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(subtitle)

	# Levelwahl
	_level_row = HBoxContainer.new()
	_level_row.add_theme_constant_override("separation", 8)
	vbox.add_child(_level_row)

	# Auftragskarte
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", UI.panel_box(Color(0.063, 0.094, 0.133, 0.9), 14, Color(1.0, 0.69, 0.18, 0.28), 1, 14))
	vbox.add_child(card)
	var card_vb := VBoxContainer.new()
	card_vb.add_theme_constant_override("separation", 4)
	card_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(card_vb)
	_mission_header = UI.make_label("AUFTRAG", 12, UI.ACCENT)
	card_vb.add_child(_mission_header)
	_mission_title = UI.make_label("", 21, UI.TEXT)
	card_vb.add_child(_mission_title)
	_mission_task = UI.make_label("", 14, Color("bfcbd8"))
	_mission_task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mission_task.custom_minimum_size = Vector2(530, 0)
	card_vb.add_child(_mission_task)

	vbox.add_child(UI.make_label("KI-VERBINDUNG  ·  GROQ", 12, UI.MUTED))

	# API-Schluessel
	var key_label := UI.make_label("API-Schlüssel", 13, Color("c3ced9"))
	vbox.add_child(key_label)
	_key_edit = UI.style_line_edit(LineEdit.new())
	_key_edit.placeholder_text = "gsk_…"
	_key_edit.secret = true
	_key_edit.secret_character = "•"
	_key_edit.tooltip_text = "Dein Groq-API-Schlüssel. Er wird nur lokal auf diesem PC gespeichert."
	_key_edit.text_submitted.connect(func(_t): _on_start_pressed())
	vbox.add_child(_key_edit)
	var key_hint := HBoxContainer.new()
	key_hint.add_theme_constant_override("separation", 6)
	key_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(key_hint)
	key_hint.add_child(UI.make_label("Kostenlos erstellen:", 12, UI.MUTED))
	var link := LinkButton.new()
	link.text = "console.groq.com/keys"
	link.add_theme_font_size_override("font_size", 12)
	link.add_theme_color_override("font_color", UI.ACCENT)
	link.add_theme_color_override("font_hover_color", UI.ACCENT_HOVER)
	link.add_theme_color_override("font_pressed_color", UI.ACCENT_PRESSED)
	link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	link.tooltip_text = "Groq-Konsole im Browser öffnen"
	link.pressed.connect(func(): OS.shell_open("https://console.groq.com/keys"))
	key_hint.add_child(link)

	# Modell
	vbox.add_child(UI.make_label("Modell", 13, Color("c3ced9")))
	var model_row := HBoxContainer.new()
	model_row.add_theme_constant_override("separation", 8)
	vbox.add_child(model_row)
	_model_edit = UI.style_line_edit(LineEdit.new())
	_model_edit.placeholder_text = "z. B. openai/gpt-oss-120b"
	_model_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_edit.text_submitted.connect(func(_t): _on_start_pressed())
	model_row.add_child(_model_edit)
	_models_btn = UI.make_button("Modelle laden", false, 44, 14)
	_models_btn.custom_minimum_size.x = 148
	_models_btn.tooltip_text = "Verfügbare Modelle mit dem eingegebenen Schlüssel bei Groq abfragen"
	_models_btn.pressed.connect(func(): models_requested.emit(_key_edit.text))
	model_row.add_child(_models_btn)
	_model_status = UI.make_label("", 12, UI.MUTED)
	_model_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_model_status.custom_minimum_size = Vector2(0, 16)
	vbox.add_child(_model_status)

	_remember_check = UI.style_checkbox(CheckBox.new())
	_remember_check.text = "Schlüssel auf diesem PC speichern"
	_remember_check.button_pressed = true
	vbox.add_child(_remember_check)

	_error_label = UI.make_label("", 13, UI.BAD)
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.visible = false
	vbox.add_child(_error_label)

	_start_btn = UI.make_button("Mission starten  ▶", true, 52, 18)
	_start_btn.pressed.connect(_on_start_pressed)
	vbox.add_child(_start_btn)

	var demo_btn := UI.make_button("Demo ohne KI ansehen", false, 46, 15)
	demo_btn.tooltip_text = "Ein festes Skript zeigt den kompletten Ablauf – ohne API-Schlüssel."
	demo_btn.pressed.connect(func(): demo_requested.emit())
	vbox.add_child(demo_btn)

	var quit_btn := UI.make_button("Beenden", false, 36, 13)
	quit_btn.custom_minimum_size.x = 130
	quit_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	quit_btn.pressed.connect(func(): quit_requested.emit())
	vbox.add_child(quit_btn)

	var version := UI.make_label("v0.3.1  ·  Godot 4.8  ·  Groq API", 12, Color(0.62, 0.7, 0.79, 0.7))
	version.anchor_left = 1.0
	version.anchor_right = 1.0
	version.anchor_top = 1.0
	version.anchor_bottom = 1.0
	version.offset_left = -260
	version.offset_right = -24
	version.offset_top = -36
	version.offset_bottom = -14
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(version)

	_models_popup = PopupMenu.new()
	_models_popup.add_theme_font_size_override("font_size", 14)
	_models_popup.id_pressed.connect(_on_model_picked)
	add_child(_models_popup)


func set_levels(levels: Array, current: int) -> void:
	_levels = levels
	_current_level = current
	_rebuild_level_buttons()


func set_current_level(index: int) -> void:
	_current_level = index
	_rebuild_level_buttons()


func _rebuild_level_buttons() -> void:
	if _level_row == null:
		return
	for c in _level_row.get_children():
		c.queue_free()
	for i in _levels.size():
		var meta: Dictionary = _levels[i]
		var active := i == _current_level
		var btn := UI.make_button("Level %d" % (i + 1), active, 40, 13)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.tooltip_text = "%s: %s" % [str(meta.get("title", "")), str(meta.get("mission_title", ""))]
		var idx := i
		btn.pressed.connect(func(): level_changed.emit(idx))
		_level_row.add_child(btn)


func set_mission(meta: Dictionary) -> void:
	if _mission_header == null:
		return
	_mission_header.text = str(meta.get("mission_header", "AUFTRAG"))
	_mission_title.text = str(meta.get("mission_title", ""))
	_mission_task.text = str(meta.get("mission_text", ""))


func _on_start_pressed() -> void:
	start_requested.emit(_key_edit.text, _model_edit.text, _remember_check.button_pressed)


func _on_model_picked(index: int) -> void:
	if index >= 0 and index < _models.size():
		_model_edit.text = str(_models[index])
		show_error("")


func prefill(api_key: String, model: String, remember: bool) -> void:
	_key_edit.text = api_key
	_model_edit.text = model
	_remember_check.button_pressed = remember
	show_error("")
	set_models_status("", false)


func show_error(msg: String) -> void:
	_error_label.text = msg
	_error_label.visible = msg != ""


func set_models_status(text: String, is_error: bool) -> void:
	_model_status.text = text
	_model_status.add_theme_color_override("font_color", UI.BAD if is_error else UI.MUTED)


func set_models(models: Array) -> void:
	_models = models
	_models_popup.clear()
	for m in models:
		_models_popup.add_item(str(m))
	var pos := Vector2i(int(_models_btn.global_position.x), int(_models_btn.global_position.y + _models_btn.size.y + 4))
	_models_popup.popup(Rect2i(pos, Vector2i(400, 420)))


func show_menu() -> void:
	visible = true
	show_error("")
	if _models_popup != null:
		_models_popup.hide()


func hide_menu() -> void:
	visible = false
	if _models_popup != null:
		_models_popup.hide()
