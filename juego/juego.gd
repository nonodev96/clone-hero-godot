class_name Juego
extends Node
## Una partida: une la música, las reglas, el mástil y los controles.

signal acabado(motor: Motor)
signal salir
signal repetir

const ENTRADA := 3.0  # segundos antes de la primera nota, como mínimo

var cancion: Cancion
var pista: Partitura.Pista
var demostracion := false
var motor: Motor
var reproductor := Reproductor.new()
var marcador := Marcador.new()
var escenario := Escenario.new()

var _robot: Robot
var _menu: Control
var _boton_pausa: Button
var _dedos: Dictionary[int, int] = {}
var _ejes: Dictionary[String, bool] = {}
var _pausado := false
var _acabado := false
var _fin := 0.0
var _silencio := false
var _edad := 0.0
var _fallo := AudioStreamPlayer.new()
var _star := AudioStreamPlayer.new()


func _ready() -> void:
	motor = Motor.new(cancion.partitura, pista)
	motor.sin_rasgueo = Ajustes.sin_rasgueo
	if demostracion:
		_robot = Robot.new(motor)
	escenario.preparar(motor, cancion.duracion)
	add_child(escenario)
	var capa := CanvasLayer.new()
	add_child(capa)
	marcador.motor = motor
	marcador.demostracion = demostracion
	capa.add_child(marcador)
	_boton_pausa = Button.new()
	# Una CanvasLayer corta la herencia del tema, así que se pone a mano.
	_boton_pausa.theme = Estilo.tema()
	_boton_pausa.text = "II"
	_boton_pausa.tooltip_text = "PAUSA"
	_boton_pausa.focus_mode = Control.FOCUS_NONE
	_boton_pausa.custom_minimum_size = Vector2(52, 48)
	_boton_pausa.position = Vector2(20, 16)
	_boton_pausa.pressed.connect(pausar)
	capa.add_child(_boton_pausa)
	_menu = _crear_menu()
	capa.add_child(_menu)

	add_child(reproductor)
	_fallo.stream = preload("res://audio/fallo.wav")
	_star.stream = preload("res://audio/star_power.wav")
	for efecto: AudioStreamPlayer in [_fallo, _star]:
		efecto.bus = "Efectos"
		add_child(efecto)
	motor.acierto.connect(_al_acertar)
	motor.fallo.connect(func(_i: int) -> void: _callar())
	motor.rasgueo_de_mas.connect(
		func() -> void:
			_callar()
			_fallo.play()
	)
	motor.nota_larga_soltada.connect(func(_i: int) -> void: _callar())
	motor.frase_completada.connect(_al_completar_frase)
	motor.star_power_cambiado.connect(
		func(activo: bool) -> void:
			if activo:
				_star.play()
	)
	_fin = cancion.duracion + 1.5
	reproductor.oir_instrumento(true)
	reproductor.empezar(minf(pista.notas[0].tiempo - ENTRADA, -1.0))


func _exit_tree() -> void:
	reproductor.oir_instrumento(true)


func _al_acertar(indice: int) -> void:
	escenario.destellar(pista.notas[indice])
	if _silencio:
		_silencio = false
		reproductor.oir_instrumento(true)
	if motor.racha in [50, 100] or motor.racha > 0 and motor.racha % 200 == 0:
		marcador.avisar(tr("RACHA") % motor.racha)


func _callar() -> void:
	_silencio = true
	reproductor.oir_instrumento(false)


func _al_completar_frase() -> void:
	if motor.star_power >= Motor.MINIMO_STAR_POWER and not motor.activo and not demostracion:
		marcador.avisar(tr("ACTIVAR_SP"))


## Segundo de la canción que el jugador oía cuando ocurrió el evento que se atiende.
func _tiempo() -> float:
	return reproductor.ahora() - Ajustes.calibracion / 1000.0 - _edad


func _process(delta: float) -> void:
	_edad = 0.0
	if OS.has_feature("web"):
		Web.puente().olvidar()
	if _pausado:
		return
	reproductor.avanzar()
	var tiempo := _tiempo()
	if _robot:
		_robot.avanzar(tiempo)
	motor.avanzar(tiempo)
	escenario.pintar(tiempo, delta)
	marcador.progreso = clampf(tiempo / cancion.duracion, 0.0, 1.0)
	marcador.pintar(delta)
	if tiempo > _fin and not _acabado:
		_acabado = true
		acabado.emit(motor)


func _input(evento: InputEvent) -> void:
	_edad = Web.edad(evento) if OS.has_feature("web") and not evento.is_echo() else 0.0
	if evento is InputEventScreenTouch:
		_tocar_pantalla(evento)
		return
	var codigo := Ajustes.codigo(evento)
	if codigo == "" or evento.is_echo():
		return
	var pulsado := evento.is_pressed()
	if evento is InputEventJoypadMotion:
		# La palanca avisa con cualquier movimiento; los demás ejes, al pasar de la mitad.
		if Ajustes.accion_de(codigo) == "palanca" or Ajustes.accion_de(codigo.left(-1) + "+") == "palanca":
			motor.palanca(_tiempo())
			return
		for signo: String in ["+", "-"]:
			var eje := codigo.left(-1) + signo
			var ahora: bool = evento.axis_value * (1 if signo == "+" else -1) > 0.5
			if ahora != _ejes.get(eje, false):
				_ejes[eje] = ahora
				_accion(Ajustes.accion_de(eje), ahora)
		return
	_accion(Ajustes.accion_de(codigo), pulsado)


func _accion(accion: String, pulsado: bool) -> void:
	if accion == "":
		return
	if accion == "pausa":
		if pulsado:
			if _pausado:
				seguir()
			else:
				pausar()
			get_viewport().set_input_as_handled()
		return
	if _pausado or demostracion:
		return
	get_viewport().set_input_as_handled()
	var tiempo := _tiempo()
	if accion.begins_with("traste"):
		var traste := accion.right(1).to_int() - 1
		if pulsado:
			motor.pulsar(traste, tiempo)
		else:
			motor.soltar(traste, tiempo)
	elif pulsado:
		match accion:
			"rasgueo_arriba", "rasgueo_abajo": motor.rasguear(tiempo)
			"star_power": motor.activar_star_power()
			"palanca": motor.palanca(tiempo)


func _tocar_pantalla(evento: InputEventScreenTouch) -> void:
	if _pausado or demostracion:
		return
	if not evento.pressed:
		if _dedos.has(evento.index):
			var traste := _dedos[evento.index]
			_dedos.erase(evento.index)
			if not _dedos.values().has(traste):
				motor.soltar(traste, _tiempo())
		return
	if marcador.zona_star_power().has_point(evento.position):
		motor.activar_star_power()
		return
	if evento.position.y < escenario.altura_de_trastes() * 0.6:
		return
	motor.sin_rasgueo = true
	var carril := escenario.carril_en(evento.position)
	_dedos[evento.index] = carril
	motor.pulsar(carril, _tiempo())


func _notification(que: int) -> void:
	# Al cambiar de pestaña o de aplicación la partida espera.
	if que in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_inside_tree():
		pausar()


func pausar() -> void:
	if _pausado or _acabado:
		return
	_pausado = true
	reproductor.parar()
	_menu.show()
	_boton_pausa.hide()
	(_menu.find_child("Seguir", true, false) as Button).grab_focus()


## Vuelve dos segundos atrás para dar tiempo a colocar los dedos.
func seguir() -> void:
	_menu.hide()
	_boton_pausa.show()
	for i in 5:
		if motor.trastes >> i & 1:
			motor.soltar(i, _tiempo())
	_dedos.clear()
	_pausado = false
	reproductor.empezar(reproductor.tiempo - 2.0)


func _crear_menu() -> Control:
	var fondo := ColorRect.new()
	fondo.theme = Estilo.tema()
	fondo.color = Color(0.055, 0.047, 0.086, 0.88)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.visible = false
	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.add_child(centro)
	var columna := VBoxContainer.new()
	columna.custom_minimum_size.x = 300
	columna.add_theme_constant_override("separation", 12)
	centro.add_child(columna)
	columna.add_child(Estilo.titulo("PAUSA"))
	var primero := Estilo.boton("SEGUIR", seguir, true)
	primero.name = "Seguir"
	columna.add_child(primero)
	columna.add_child(Estilo.boton("REPETIR", repetir.emit))
	columna.add_child(Estilo.boton("SALIR", salir.emit))
	return fondo
