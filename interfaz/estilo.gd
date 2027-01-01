class_name Estilo
## Colores, letra y piezas que comparten todas las pantallas.

const FONDO := Color("0e0c16")
const PANEL := Color("1a1626")
const PANEL_ALTO := Color("282238")
const LINEA := Color("3d3554")
const HUESO := Color("f5f1e8")
const TENUE := Color("aaa3bd")
const ACENTO := Color("facc15")

static var _tema: Theme
static var _fuentes: Dictionary[int, FontVariation] = {}


static func fuente(peso: int) -> FontVariation:
	if not _fuentes.has(peso):
		var variacion := FontVariation.new()
		variacion.base_font = ThemeDB.fallback_font
		variacion.variation_embolden = (peso - 400) / 400.0
		_fuentes[peso] = variacion
	return _fuentes[peso]


static func caja(color: Color, radio := 10, margen := 14, borde := Color.TRANSPARENT) -> StyleBoxFlat:
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = color
	estilo.set_corner_radius_all(radio)
	estilo.content_margin_left = margen
	estilo.content_margin_right = margen
	estilo.content_margin_top = margen * 0.7
	estilo.content_margin_bottom = margen * 0.7
	if borde.a > 0.0:
		estilo.border_color = borde
		estilo.set_border_width_all(2)
	return estilo


static func tema() -> Theme:
	if _tema:
		return _tema
	var t := Theme.new()
	_tema = t
	t.default_font = fuente(400)
	t.default_font_size = 18
	t.set_color("font_color", "Label", HUESO)
	for tipo: String in ["Button", "CheckButton", "OptionButton"]:
		t.set_font("font", tipo, fuente(600))
		t.set_stylebox("normal", tipo, caja(PANEL_ALTO))
		t.set_stylebox("hover", tipo, caja(PANEL_ALTO.lightened(0.08)))
		t.set_stylebox("pressed", tipo, caja(HUESO))
		t.set_stylebox("hover_pressed", tipo, caja(HUESO))
		t.set_stylebox("disabled", tipo, caja(PANEL))
		var foco := caja(Color.TRANSPARENT, 12, 14, ACENTO)
		foco.draw_center = false
		foco.set_expand_margin_all(3)
		t.set_stylebox("focus", tipo, foco)
		t.set_color("font_color", tipo, HUESO)
		t.set_color("font_hover_color", tipo, HUESO)
		t.set_color("font_focus_color", tipo, HUESO)
		t.set_color("font_pressed_color", tipo, FONDO)
		t.set_color("font_hover_pressed_color", tipo, FONDO)
		t.set_color("font_disabled_color", tipo, TENUE)
	for estado: String in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(estado, "CheckButton", caja(Color.TRANSPARENT, 10, 0))
	for color: String in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(color, "CheckButton", HUESO)
	t.set_icon("checked", "CheckButton", preload("res://interfaz/interruptor_si.svg"))
	t.set_icon("unchecked", "CheckButton", preload("res://interfaz/interruptor_no.svg"))
	t.set_stylebox("panel", "PanelContainer", caja(PANEL, 16, 22))
	t.set_stylebox("slider", "HSlider", caja(LINEA, 4, 4))
	t.set_stylebox("grabber_area", "HSlider", caja(HUESO, 4, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", caja(HUESO, 4, 4))
	t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	return t


static func etiqueta(texto: String, tamano := 18, color := HUESO, peso := 400) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tamano)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", fuente(peso))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func titulo(texto: String) -> Label:
	return etiqueta(texto, 32, HUESO, 700)


static func boton(texto: String, al_pulsar: Callable, principal := false) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size.y = 50
	b.pressed.connect(al_pulsar)
	if principal:
		b.add_theme_stylebox_override("normal", caja(ACENTO))
		b.add_theme_stylebox_override("hover", caja(ACENTO.lightened(0.25)))
		for color: String in ["font_color", "font_hover_color", "font_focus_color"]:
			b.add_theme_color_override(color, FONDO)
	return b


static func puntas_estrella(centro: Vector2, radio: float) -> PackedVector2Array:
	var puntos := PackedVector2Array()
	for i in 10:
		puntos.append(centro + Vector2.UP.rotated(TAU * i / 10) * (radio if i % 2 == 0 else radio * 0.45))
	return puntos


static func miles(n: int) -> String:
	var texto := str(n)
	var salida := ""
	for i in texto.length():
		if i > 0 and (texto.length() - i) % 3 == 0:
			salida += "." if TranslationServer.get_locale().begins_with("es") else ","
		salida += texto[i]
	return salida
