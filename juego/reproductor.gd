class_name Reproductor
extends Node
## Pone la música y dice por qué segundo va la canción.
## El reloj avanza suave con el del sistema y se corrige poco a poco con el del audio,
## que es el que manda: así las notas no dan saltos ni se desfasan.

## A partir de este error el reloj salta en vez de corregirse poco a poco.
const ERROR_GRANDE := 0.1

var tiempo := 0.0
var en_marcha := false
## Diferencia entre el audio y el reloj en el último fotograma, para las pruebas.
var error := 0.0

var _retraso := 0.0
var _jugadores: Array[AudioStreamPlayer] = []
var _ultimo := 0
var _desde_play := 0.0
var _sonando := false
var _web: JavaScriptObject
var _inicio_web := 0.0  # instante del reloj del navegador en el que el audio iba por 0


## Carga el audio. El instrumento va aparte para callarlo al fallar. Devuelve si ha podido.
func cargar(cancion: Cancion, instrumento: String) -> bool:
	_retraso = cancion.retraso
	if OS.has_feature("web"):
		_web = Web.contexto()
	var grupos: Dictionary[String, Array] = {"Instrumento": [], "Musica": []}
	for ruta in cancion.audios:
		var suya := cancion.audios[ruta] == instrumento
		grupos["Instrumento" if suya else "Musica"].append(ruta)
	for bus in grupos:
		var rutas: Array[String] = []
		rutas.assign(grupos[bus])
		if rutas.is_empty():
			continue
		var audios: Array[AudioStream] = []
		if OS.has_feature("web") and cancion.propia:
			var mezcla := await Web.mezclar(bus, rutas)
			if mezcla:
				audios.append(mezcla)
		if audios.is_empty():
			for ruta in rutas:
				var audio := _abrir(ruta)
				if audio:
					audios.append(audio)
		if audios.is_empty():
			return false
		for audio in audios:
			if (
				OS.has_feature("web") and audio.can_be_sampled()
				and not AudioServer.is_stream_registered_as_sample(audio)
			):
				# Se prepara ahora para que no haya un parón al empezar a sonar.
				AudioServer.register_stream_as_sample(audio)
			var jugador := AudioStreamPlayer.new()
			jugador.stream = audio
			jugador.bus = bus
			add_child(jugador)
			_jugadores.append(jugador)
	return not _jugadores.is_empty()


static func _abrir(ruta: String) -> AudioStream:
	if ruta.begins_with("res://"):
		return load(ruta)
	match ruta.get_extension():
		"ogg": return AudioStreamOggVorbis.load_from_file(ruta)
		"mp3": return AudioStreamMP3.load_from_file(ruta)
		"wav": return AudioStreamWAV.load_from_file(ruta)
	return null


func empezar(desde: float) -> void:
	parar()
	tiempo = desde
	_ultimo = Time.get_ticks_usec()
	en_marcha = true


func parar() -> void:
	tiempo = ahora()
	en_marcha = false
	_sonando = false
	for jugador in _jugadores:
		jugador.stop()


## Segundo exacto de la canción en este instante, también entre dos fotogramas.
func ahora() -> float:
	if not en_marcha:
		return tiempo
	return tiempo + (Time.get_ticks_usec() - _ultimo) / 1000000.0


func avanzar() -> void:
	if not en_marcha:
		return
	var instante := Time.get_ticks_usec()
	var delta := (instante - _ultimo) / 1000000.0
	_ultimo = instante
	tiempo += delta
	var posicion := tiempo - _retraso
	if not _sonando and posicion >= 0.0:
		_sonando = true
		_desde_play = 0.0
		if _web:
			_inicio_web = _web.currentTime - posicion
		for jugador in _jugadores:
			if posicion < jugador.stream.get_length():
				jugador.play(posicion)
	if not _sonando:
		return
	_desde_play += delta
	var guia := _mas_largo()
	if _desde_play < 0.25 or guia == null:
		return  # el audio aún está arrancando o ya ha acabado
	var medido := 0.0
	if _web:
		medido = _web.currentTime - _inicio_web - Web.retardo(_web)
	else:
		medido = (
			guia.get_playback_position() + AudioServer.get_time_since_last_mix()
			- AudioServer.get_output_latency()
		)
	error = medido - posicion
	tiempo += error if absf(error) > ERROR_GRANDE else error * minf(delta * 4.0, 1.0)


func _mas_largo() -> AudioStreamPlayer:
	var mejor: AudioStreamPlayer = null
	for jugador in _jugadores:
		if jugador.playing and (mejor == null or jugador.stream.get_length() > mejor.stream.get_length()):
			mejor = jugador
	return mejor


## Baja el instrumento del jugador cuando falla y lo recupera al acertar.
func oir_instrumento(se_oye: bool) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Instrumento"), 0.0 if se_oye else -30.0)
