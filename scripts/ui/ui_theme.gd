extends RefCounted
## Gemeinsames Erscheinungsbild fuer Menue und HUD.

const BG := Color("0a0f15")
const PANEL := Color("101822")
const PANEL_SOFT := Color("17222f")
const ACCENT := Color("ffb02e")
const ACCENT_HOVER := Color("ffc25a")
const ACCENT_PRESSED := Color("d8941c")
const TEXT := Color("e9eef4")
const MUTED := Color("91a1b3")
const GOOD := Color("5ce08a")
const BAD := Color("ff7b7b")
const INFO := Color("6cc8ff")


static func panel_box(bg: Color = PANEL, radius: int = 14, border: Color = Color(1, 1, 1, 0.08), border_w: int = 1, margin: int = 16) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_w)
	sb.border_color = border
	sb.content_margin_left = float(margin)
	sb.content_margin_right = float(margin)
	sb.content_margin_top = float(margin)
	sb.content_margin_bottom = float(margin)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func make_label(text: String, size: int = 16, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func _btn_box(bg: Color, border: Color, radius: int, margin_h: int, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_w)
	sb.border_color = border
	sb.content_margin_left = float(margin_h)
	sb.content_margin_right = float(margin_h)
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb


static func make_button(text: String, primary: bool = false, height: float = 46.0, font_size: int = 16) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", font_size)
	var fg := Color("1a1305") if primary else TEXT
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", Color("1a1305") if primary else Color.WHITE)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_focus_color", fg)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	var bg_n := ACCENT if primary else PANEL_SOFT
	var bg_h := ACCENT_HOVER if primary else Color("202e3e")
	var bg_p := ACCENT_PRESSED if primary else Color("101923")
	var border := Color(0, 0, 0, 0) if primary else Color(1, 1, 1, 0.14)
	b.add_theme_stylebox_override("normal", _btn_box(bg_n, border, 10, 16))
	b.add_theme_stylebox_override("hover", _btn_box(bg_h, border, 10, 16))
	b.add_theme_stylebox_override("pressed", _btn_box(bg_p, border, 10, 16))
	b.add_theme_stylebox_override("focus", _btn_box(Color(0, 0, 0, 0), ACCENT, 10, 16, 2))
	b.add_theme_stylebox_override("disabled", _btn_box(Color(0.2, 0.24, 0.3, 0.6), Color(0, 0, 0, 0), 10, 16))
	return b


static func _input_box(bg: Color, border: Color, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(9)
	sb.set_border_width_all(border_w)
	sb.border_color = border
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb


static func style_line_edit(le: LineEdit) -> LineEdit:
	le.custom_minimum_size = Vector2(0, 44)
	le.add_theme_font_size_override("font_size", 15)
	le.add_theme_color_override("font_color", TEXT)
	le.add_theme_color_override("font_placeholder_color", Color(0.55, 0.63, 0.72, 0.7))
	le.add_theme_color_override("caret_color", ACCENT)
	le.add_theme_color_override("selection_color", Color(1.0, 0.69, 0.18, 0.35))
	le.add_theme_stylebox_override("normal", _input_box(PANEL_SOFT, Color(1, 1, 1, 0.1)))
	le.add_theme_stylebox_override("focus", _input_box(Color("1b2836"), ACCENT))
	return le


static func style_checkbox(cb: CheckBox) -> CheckBox:
	cb.add_theme_font_size_override("font_size", 13)
	cb.add_theme_color_override("font_color", MUTED)
	cb.add_theme_color_override("font_pressed_color", TEXT)
	cb.add_theme_color_override("font_hover_color", TEXT)
	cb.add_theme_color_override("font_hover_pressed_color", TEXT)
	cb.add_theme_color_override("font_focus_color", TEXT)
	cb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return cb
