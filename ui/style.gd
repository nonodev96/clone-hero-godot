class_name Style
## Colors, type and building blocks shared by every screen.

const BACKGROUND := Color("0e0c16")
const PANEL := Color("1a1626")
const PANEL_RAISED := Color("282238")
const LINE := Color("3d3554")
const BONE := Color("f5f1e8")
const DIM := Color("aaa3bd")
const ACCENT := Color("facc15")

static var _theme: Theme
static var _fonts: Dictionary[int, FontVariation] = {}


static func font_for(weight: int) -> FontVariation:
	if not _fonts.has(weight):
		var variation := FontVariation.new()
		variation.base_font = ThemeDB.fallback_font
		variation.variation_embolden = (weight - 400) / 400.0
		_fonts[weight] = variation
	return _fonts[weight]


static func box(color: Color, radius := 10, margin := 14, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin * 0.7
	style.content_margin_bottom = margin * 0.7
	if border.a > 0.0:
		style.border_color = border
		style.set_border_width_all(2)
	return style


static func build_theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	_theme = t
	t.default_font = font_for(400)
	t.default_font_size = 18
	t.set_color("font_color", "Label", BONE)
	for kind: String in ["Button", "CheckButton", "OptionButton"]:
		t.set_font("font", kind, font_for(600))
		t.set_stylebox("normal", kind, box(PANEL_RAISED))
		t.set_stylebox("hover", kind, box(PANEL_RAISED.lightened(0.08)))
		t.set_stylebox("pressed", kind, box(BONE))
		t.set_stylebox("hover_pressed", kind, box(BONE))
		t.set_stylebox("disabled", kind, box(PANEL))
		var focus_box := box(Color.TRANSPARENT, 12, 14, ACCENT)
		focus_box.draw_center = false
		focus_box.set_expand_margin_all(3)
		t.set_stylebox("focus", kind, focus_box)
		t.set_color("font_color", kind, BONE)
		t.set_color("font_hover_color", kind, BONE)
		t.set_color("font_focus_color", kind, BONE)
		t.set_color("font_pressed_color", kind, BACKGROUND)
		t.set_color("font_hover_pressed_color", kind, BACKGROUND)
		t.set_color("font_disabled_color", kind, DIM)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(state, "CheckButton", box(Color.TRANSPARENT, 10, 0))
	for color: String in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(color, "CheckButton", BONE)
	t.set_icon("checked", "CheckButton", preload("res://ui/switch_on.svg"))
	t.set_icon("unchecked", "CheckButton", preload("res://ui/switch_off.svg"))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 16, 22))
	t.set_stylebox("slider", "HSlider", box(LINE, 4, 4))
	t.set_stylebox("grabber_area", "HSlider", box(BONE, 4, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(BONE, 4, 4))
	t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	return t


static func label(text_value: String, dimensions := 18, color := BONE, weight := 400) -> Label:
	var l := Label.new()
	l.text = text_value
	l.add_theme_font_size_override("font_size", dimensions)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", font_for(weight))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func title(text_value: String) -> Label:
	return label(text_value, 32, BONE, 700)


static func button(text_value: String, on_press: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text_value
	b.custom_minimum_size.y = 50
	b.pressed.connect(on_press)
	if primary:
		b.add_theme_stylebox_override("normal", box(ACCENT))
		b.add_theme_stylebox_override("hover", box(ACCENT.lightened(0.25)))
		for color: String in ["font_color", "font_hover_color", "font_focus_color"]:
			b.add_theme_color_override(color, BACKGROUND)
	return b


static func star_points(center: Vector2, radius: float) -> PackedVector2Array:
	var score := PackedVector2Array()
	for i in 10:
		score.append(center + Vector2.UP.rotated(TAU * i / 10) * (radius if i % 2 == 0 else radius * 0.45))
	return score


static func thousands(n: int) -> String:
	var text_value := str(n)
	var output := ""
	for i in text_value.length():
		if i > 0 and (text_value.length() - i) % 3 == 0:
			output += "." if TranslationServer.get_locale().begins_with("es") else ","
		output += text_value[i]
	return output
