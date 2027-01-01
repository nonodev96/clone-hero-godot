class_name Marcador
extends Control
## Puntos, racha, estrellas y Star Power durante la canción.

const HUESO := Color("f5f1e8")
const TENUE := Color(0.96, 0.94, 0.91, 0.22)

var motor: Motor
var progreso := 0.0
var demostracion := false
var cuenta_atras := ""

var _fuente := Estilo.fuente(700)
var _aviso := ""
var _vida_aviso := 0.0
var _golpe := 0.0
var _visto := 1


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func avisar(texto: String) -> void:
	_aviso = texto
	_vida_aviso = 1.6


func pintar(delta: float) -> void:
	_vida_aviso = maxf(_vida_aviso - delta, 0.0)
	_golpe = maxf(_golpe - delta * 4.0, 0.0)
	if motor.multiplicador() != _visto:
		_visto = motor.multiplicador()
		_golpe = 1.0
	queue_redraw()


## Zona que activa el Star Power al tocarla: la barra y su multiplicador.
func zona_star_power() -> Rect2:
	var c := _centro_multiplicador()
	return Rect2(c - Vector2(75, 75), Vector2(150, 190))


func _vertical() -> bool:
	return size.x < size.y


func _centro_multiplicador() -> Vector2:
	return Vector2(size.x - 70, 128) if _vertical() else Vector2(size.x * 0.5 + minf(size.y * 0.78, size.x * 0.38), size.y * 0.56)


func _draw() -> void:
	if motor == null:
		return
	# Por dónde va la canción.
	draw_rect(Rect2(0, 0, size.x, 4), TENUE)
	draw_rect(Rect2(0, 0, size.x * progreso, 4), HUESO)

	var izquierda := 24.0 if _vertical() else maxf(size.x * 0.5 - minf(size.y * 0.78, size.x * 0.38) - 110, 24)
	var y := 92.0 if _vertical() else size.y * 0.5
	_texto(Vector2(izquierda, y), _miles(int(motor.puntos)), 38)
	var estrellas := motor.estrellas()
	for i in 5:
		var centro := Vector2(izquierda + 13 + i * 28, y + 26)
		var dorada := estrellas >= 6.0
		_estrella(centro, 12, TENUE)
		if estrellas >= i + 1:
			_estrella(centro, 12, Color("fde047") if dorada else HUESO)
		elif estrellas > i:
			_estrella(centro, 12 * sqrt(estrellas - i), Color(HUESO, 0.55))
	if motor.racha >= 10:
		_texto(Vector2(izquierda, y + 68), tr("RACHA") % motor.racha, 18, Color(HUESO, 0.75))
	if demostracion:
		_texto(Vector2(izquierda, y - 46), tr("DEMOSTRACION"), 16, Escenario.COLOR_SP)

	_multiplicador(_centro_multiplicador())

	var medio := Vector2(size.x * 0.5, size.y * (0.33 if _vertical() else 0.27))
	if cuenta_atras != "":
		_centrado(medio, cuenta_atras, 64, HUESO)
	elif _vida_aviso > 0.0:
		_centrado(medio, _aviso, 30, Color(HUESO, minf(_vida_aviso * 2.0, 1.0)))


func _multiplicador(c: Vector2) -> void:
	var color := Escenario.COLOR_SP if motor.activo else HUESO
	# Diez tramos: uno por nota hasta el multiplicador siguiente.
	var llenos := 10 if motor.racha >= 30 else motor.racha % 10
	for i in 10:
		var desde := -PI / 2 + TAU * i / 10 + 0.05
		draw_arc(c, 47, desde, desde + TAU / 10 - 0.1, 6, color if i < llenos else TENUE, 7, true)
	_centrado(c + Vector2(0, 14), "×%d" % motor.multiplicador(), int(38 + _golpe * 14), color)
	# Barra de Star Power, con la marca de la mitad: a partir de ahí se puede activar.
	var barra := Rect2(c + Vector2(-50, 68), Vector2(100, 13))
	var listo := motor.activo or motor.star_power >= Motor.MINIMO_STAR_POWER
	draw_rect(barra, TENUE)
	var lleno := barra
	lleno.size.x *= motor.star_power
	var brillo := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.008) if listo else 0.6
	draw_rect(lleno, Color(Escenario.COLOR_SP, brillo))
	draw_line(barra.position + Vector2(50, -3), barra.position + Vector2(50, 16), HUESO, 2)
	_centrado(c + Vector2(0, 104), "STAR POWER", 13, Color(Escenario.COLOR_SP if listo else HUESO, 1.0 if listo else 0.6))


func _texto(lugar: Vector2, texto: String, tamano: int, color := HUESO) -> void:
	draw_string_outline(_fuente, lugar, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tamano, 6, Color(0.05, 0.04, 0.08, color.a * 0.8))
	draw_string(_fuente, lugar, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tamano, color)


func _centrado(lugar: Vector2, texto: String, tamano: int, color: Color) -> void:
	var ancho := _fuente.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tamano).x
	_texto(lugar - Vector2(ancho / 2, 0), texto, tamano, color)


func _estrella(centro: Vector2, radio: float, color: Color) -> void:
	draw_colored_polygon(Estilo.puntas_estrella(centro, radio), color)


static func _miles(n: int) -> String:
	return Estilo.miles(n)
