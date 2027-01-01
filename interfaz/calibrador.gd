class_name Calibrador
extends Control
## Mide el retardo del sonido: el jugador pulsa al ritmo de unos golpes y se toma la
## mediana de lo que tarda. Incluye altavoces Bluetooth, pantalla y costumbre.

signal acabado(milisegundos: int, fiable: bool)

const INTERVALO := 0.6
const GOLPES := 12

var _jugador := AudioStreamPlayer.new()
var _texto: Label
var _inicio := 0
var _dados := 0
var _medidas: Array[float] = []


func _ready() -> void:
	_jugador.stream = preload("res://audio/palillo.wav")
	_jugador.bus = "Efectos"
	add_child(_jugador)
	_texto = Estilo.etiqueta("", 24, Estilo.HUESO, 600)
	_texto.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 40)
	_texto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_texto.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_texto)
	_inicio = Time.get_ticks_usec() + 1000000
	_escribir()


func _process(_delta: float) -> void:
	if OS.has_feature("web"):
		Web.puente().olvidar()
	var t := (Time.get_ticks_usec() - _inicio) / 1000000.0
	if t >= _dados * INTERVALO:
		_jugador.play()
		# El golpe suena en este fotograma, no en el instante teórico.
		_inicio += int((t - _dados * INTERVALO) * 1000000)
		_dados += 1


func _input(evento: InputEvent) -> void:
	var vale := (
		evento is InputEventKey or evento is InputEventJoypadButton
		or evento is InputEventScreenTouch
		or evento is InputEventMouseButton and evento.device != InputEvent.DEVICE_ID_EMULATION
	)
	if not vale or not evento.is_pressed() or evento.is_echo():
		return
	get_viewport().set_input_as_handled()
	var t := (Time.get_ticks_usec() - _inicio) / 1000000.0
	if OS.has_feature("web"):
		t -= Web.edad(evento)
	# Entre 200 ms antes y 400 ms después del golpe más cercano.
	_medidas.append(fposmod(t + 0.2, INTERVALO) - 0.2)
	_escribir()
	if _medidas.size() < GOLPES:
		return
	set_process_input(false)
	var buenas := _medidas.slice(3)  # los primeros sirven para coger el ritmo
	buenas.sort()
	var mediana: float = buenas[buenas.size() / 2]
	var dispersion: float = buenas[buenas.size() - 2] - buenas[1]
	# El reproductor ya descuenta lo que declara el sistema.
	var retardo := (
		Web.retardo(Web.contexto()) if OS.has_feature("web") else AudioServer.get_output_latency()
	)
	var milisegundos := roundi((mediana - retardo) * 1000)
	acabado.emit(milisegundos, dispersion < 0.12)


func _escribir() -> void:
	_texto.text = tr("CALIBRAR_AYUDA") % _medidas.size()
