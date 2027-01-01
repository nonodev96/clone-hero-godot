class_name Partitura
extends RefCounted
## Partitura de una canción: metadatos, mapa de tempo y pistas de cinco trastes.
## Las posiciones se guardan en «ticks» y se pasan a segundos con el mapa de tempo.

enum Tipo { RASGUEO, HOPO, TAP }

const DIFICULTADES: Array[String] = ["Easy", "Medium", "Hard", "Expert"]
## Bit que representa la nota al aire en la máscara de trastes.
const AL_AIRE := 1 << 5


class Nota:
	var tick := 0
	var tiempo := 0.0
	## Bits 0-4: trastes verde, rojo, amarillo, azul y naranja. Bit 5: al aire.
	var trastes := 0
	## Duración en ticks de cada traste; la posición 5 es la nota al aire.
	var largos := PackedInt32Array([0, 0, 0, 0, 0, 0])
	var tipo: Tipo = Tipo.RASGUEO
	## Índice de la frase de Star Power a la que pertenece, o -1.
	var frase := -1

	func largo_maximo() -> int:
		var maximo := 0
		for largo in largos:
			maximo = maxi(maximo, largo)
		return maximo

	func cuantas() -> int:
		var total := 0
		for i in 6:
			total += (trastes >> i) & 1
		return total


class Pista:
	var instrumento := ""
	var dificultad := ""
	var notas: Array[Nota] = []
	## Frases de Star Power: x = tick inicial, y = duración.
	var frases: Array[Vector2i] = []


var metadatos: Dictionary[String, String] = {}
var resolucion := 192
## Segundos que se suman al audio (clave «Offset» de .chart).
var desfase := 0.0
var pistas: Array[Pista] = []
## Cambios de compás: x = tick, y = pulsos por compás, z = figura (4 = negra).
var compases: Array[Vector3i] = []

var _tempo_ticks := PackedInt64Array()
var _tempo_micros := PackedFloat64Array()  # microsegundos por negra
var _tempo_segundos := PackedFloat64Array()


## Recibe los cambios de tempo como pares [tick, microsegundos por negra].
func fijar_tempos(cambios: Array) -> void:
	cambios.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if cambios.is_empty() or cambios[0][0] > 0:
		cambios.push_front([0, 500000.0])
	_tempo_ticks.clear()
	_tempo_micros.clear()
	_tempo_segundos.clear()
	var segundos := 0.0
	for i in cambios.size():
		if i > 0:
			segundos += _ticks_a_segundos(cambios[i][0] - cambios[i - 1][0], cambios[i - 1][1])
		_tempo_ticks.append(cambios[i][0])
		_tempo_micros.append(cambios[i][1])
		_tempo_segundos.append(segundos)


func fijar_compases(cambios: Array[Vector3i]) -> void:
	cambios.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.x < b.x)
	if cambios.is_empty() or cambios[0].x > 0:
		cambios.push_front(Vector3i(0, 4, 4))
	compases = cambios


func _ticks_a_segundos(ticks: float, micros: float) -> float:
	return ticks * micros / 1000000.0 / resolucion


func tick_a_segundos(tick: float) -> float:
	var i := maxi(_tempo_ticks.bsearch(int(tick), false) - 1, 0)
	return _tempo_segundos[i] + _ticks_a_segundos(tick - _tempo_ticks[i], _tempo_micros[i])


func segundos_a_tick(segundos: float) -> float:
	var i := maxi(_tempo_segundos.bsearch(segundos, false) - 1, 0)
	return _tempo_ticks[i] + (segundos - _tempo_segundos[i]) * 1000000.0 * resolucion / _tempo_micros[i]


## Ticks que dura el compás en el que cae «tick».
func ticks_por_compas(tick: float) -> float:
	var actual := Vector3i(0, 4, 4)
	for compas in compases:
		if compas.x > tick:
			break
		actual = compas
	return resolucion * 4.0 * actual.y / actual.z


## Líneas de la pista hasta «hasta»: [segundos, es principio de compás].
func lineas_de_pulso(hasta: float) -> Array:
	var lineas := []
	for i in compases.size():
		var compas := compases[i]
		var fin := compases[i + 1].x if i + 1 < compases.size() else int(segundos_a_tick(hasta)) + 1
		var paso := maxf(resolucion * 4.0 / compas.z, 1.0)
		var n := 0
		while compas.x + n * paso < fin:
			lineas.append([tick_a_segundos(compas.x + n * paso), n % compas.y == 0])
			n += 1
	return lineas


func dato(clave: String, por_defecto := "") -> String:
	var valor: String = metadatos.get(clave.to_lower(), "")
	return valor if valor != "" else por_defecto


func instrumentos() -> Array[String]:
	var lista: Array[String] = []
	for pista in pistas:
		if not lista.has(pista.instrumento):
			lista.append(pista.instrumento)
	return lista


func dificultades(instrumento: String) -> Array[String]:
	var lista: Array[String] = []
	for dificultad in DIFICULTADES:
		if pista_de(instrumento, dificultad):
			lista.append(dificultad)
	return lista


func pista_de(instrumento: String, dificultad: String) -> Pista:
	for pista in pistas:
		if pista.instrumento == instrumento and pista.dificultad == dificultad:
			return pista
	return null


## Convierte lo leído de un archivo en notas ordenadas, con su tipo y su tiempo.
## - sueltas: [tick, carril 0-5, duración]
## - invertir: ticks con la marca 5 de .chart, que cambia rasgueo por HOPO y al revés
## - es_rasgueo, es_hopo, es_tap: Callable(tick) -> bool, para las marcas que mandan
func anadir_pista(
	instrumento: String, dificultad: String, sueltas: Array, frases: Array[Vector2i],
	umbral_hopo: int, invertir: Dictionary, es_rasgueo: Callable, es_hopo: Callable,
	es_tap: Callable, acorde_bloquea_hopo: bool
) -> void:
	if sueltas.is_empty():
		return
	var por_tick: Dictionary[int, Nota] = {}
	for suelta: Array in sueltas:
		var nota: Nota = por_tick.get(suelta[0])
		if nota == null:
			nota = Nota.new()
			nota.tick = suelta[0]
			nota.tiempo = tick_a_segundos(nota.tick)
			por_tick[nota.tick] = nota
		nota.trastes |= 1 << int(suelta[1])
		nota.largos[suelta[1]] = maxi(nota.largos[suelta[1]], suelta[2])

	var pista := Pista.new()
	pista.instrumento = instrumento
	pista.dificultad = dificultad
	frases.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	pista.frases = frases
	var ticks := por_tick.keys()
	ticks.sort()
	var anterior: Nota = null
	var f := 0
	for tick: int in ticks:
		var nota := por_tick[tick]
		# Una nota al aire junto a un traste no se puede tocar: manda el traste.
		if nota.trastes & AL_AIRE and nota.trastes != AL_AIRE:
			nota.trastes &= ~AL_AIRE
			nota.largos[5] = 0
		var hopo := false
		if anterior and nota.cuantas() == 1 and tick - anterior.tick <= umbral_hopo:
			hopo = nota.trastes != anterior.trastes
			if acorde_bloquea_hopo and anterior.trastes & nota.trastes:
				hopo = false
		if invertir.has(tick):
			hopo = not hopo
		if es_hopo.call(tick):
			hopo = true
		if es_rasgueo.call(tick):
			hopo = false
		nota.tipo = Tipo.HOPO if hopo else Tipo.RASGUEO
		if es_tap.call(tick):
			nota.tipo = Tipo.TAP
		while f < frases.size() and tick >= frases[f].x + maxi(frases[f].y, 1):
			f += 1
		if f < frases.size() and tick >= frases[f].x:
			nota.frase = f
		pista.notas.append(nota)
		anterior = nota
	pistas.append(pista)
