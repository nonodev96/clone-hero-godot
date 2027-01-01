class_name Motor
extends RefCounted
## Reglas del juego, sin pantalla ni sonido: aciertos, racha, puntos y Star Power.
## Se le avisa de lo que hace el jugador con pulsar, soltar y rasguear, en segundos de
## canción, y se llama a avanzar() en cada fotograma.

signal acierto(indice: int)
signal fallo(indice: int)
signal rasgueo_de_mas
signal nota_larga_soltada(indice: int)
signal frase_completada
signal star_power_cambiado(activo: bool)

## Margen para acertar, antes y después de la nota.
const VENTANA := 0.07
## Tiempo que espera un rasgueo a que llegue el traste.
const ESPERA_RASGUEO := 0.06
## Sin rasguear, tiempo para completar un acorde: los dedos no llegan a la vez.
const ESPERA_ACORDE := 0.09
## Tras acertar un HOPO o un tap, rasguear también se perdona durante este tiempo.
const PERDON_RASGUEO := 0.1
const PUNTOS_NOTA := 50
const PUNTOS_PULSO := 25
const POR_FRASE := 0.25
const MINIMO_STAR_POWER := 0.5
## Una barra llena dura ocho compases.
const COMPASES_BARRA := 8.0
const ESTRELLAS: Array[float] = [0.1, 0.5, 1.0, 2.0, 2.8, 3.6, 4.4]

enum Estado { PENDIENTE, ACERTADA, FALLADA }


class Larga:
	var indice := 0
	var traste := 0
	var desde := 0.0
	var fin := 0.0


var partitura: Partitura
var pista: Partitura.Pista
## Sin rasguear: pulsar el traste toca la nota. Es como se juega en pantalla táctil.
var sin_rasgueo := false

var estados := PackedByteArray()
var largas: Array[Larga] = []
var trastes := 0
var siguiente := 0
var puntos := 0.0
var racha := 0
var mejor_racha := 0
var aciertos := 0
var de_mas := 0
var frases_hechas := 0
var star_power := 0.0
var activo := false
var base := 0.0

var _tick := 0.0
var _rasgueo := -INF  # rasgueo que espera su traste
var _trastes_nuevos := false  # hay un cambio de traste que aún no ha tocado nada
var _ultimo_ligado := -INF
var _pulsados := PackedFloat64Array([-INF, -INF, -INF, -INF, -INF])
var _faltan := PackedInt32Array()
var _palanca := -INF


func _init(la_partitura: Partitura, la_pista: Partitura.Pista) -> void:
	partitura = la_partitura
	pista = la_pista
	estados.resize(pista.notas.size())
	_faltan.resize(pista.frases.size())
	for nota in pista.notas:
		base += PUNTOS_NOTA * nota.cuantas()
		base += PUNTOS_PULSO * nota.largo_maximo() / float(partitura.resolucion)
		if nota.frase >= 0:
			_faltan[nota.frase] += 1
	_tick = partitura.segundos_a_tick(-10.0)


func multiplicador() -> int:
	return mini(racha / 10 + 1, 4) * (2 if activo else 1)


## Estrellas según el multiplicador medio, como en Clone Hero. Con decimales.
func estrellas() -> float:
	var media := puntos / base if base > 0.0 else 0.0
	var anterior := 0.0
	for i in ESTRELLAS.size():
		if media < ESTRELLAS[i]:
			return i + (media - anterior) / (ESTRELLAS[i] - anterior)
		anterior = ESTRELLAS[i]
	return ESTRELLAS.size()


func terminado() -> bool:
	return siguiente >= pista.notas.size() and largas.is_empty()


func pulsar(traste: int, tiempo: float) -> void:
	avanzar(tiempo)
	trastes |= 1 << traste
	_trastes_nuevos = true
	_soltar_largas()
	if sin_rasgueo:
		if _pulsados[traste] > -INF:
			_rasguear_de_mas()
		_pulsados[traste] = tiempo
		_probar_sin_rasgueo(tiempo)
	else:
		_probar(tiempo)


func soltar(traste: int, tiempo: float) -> void:
	avanzar(tiempo)
	trastes &= ~(1 << traste)
	_trastes_nuevos = true
	_soltar_largas()
	if not sin_rasgueo:
		_probar(tiempo)


func rasguear(tiempo: float) -> void:
	if sin_rasgueo:
		return
	avanzar(tiempo)
	if _rasgueo > -INF:
		_rasguear_de_mas()
	_rasgueo = tiempo
	_probar(tiempo)
	if _rasgueo > -INF and tiempo - _ultimo_ligado <= PERDON_RASGUEO:
		_rasgueo = -INF
		_ultimo_ligado = -INF


func palanca(tiempo: float) -> void:
	_palanca = tiempo


func activar_star_power() -> bool:
	if activo or star_power < MINIMO_STAR_POWER:
		return false
	activo = true
	star_power_cambiado.emit(true)
	return true


func avanzar(tiempo: float) -> void:
	var tick := partitura.segundos_a_tick(tiempo)
	if tick > _tick:
		_puntuar_largas(tick, tiempo)
		if activo:
			star_power -= (tick - _tick) / (partitura.ticks_por_compas(tick) * COMPASES_BARRA)
			if star_power <= 0.0:
				star_power = 0.0
				activo = false
				star_power_cambiado.emit(false)
		_tick = tick
	if not sin_rasgueo:
		_probar(tiempo)
	while siguiente < pista.notas.size():
		if estados[siguiente] == Estado.PENDIENTE:
			if pista.notas[siguiente].tiempo + VENTANA >= tiempo:
				break
			_fallar(siguiente)
		siguiente += 1
	if _rasgueo > -INF and tiempo - _rasgueo > ESPERA_RASGUEO:
		_rasgueo = -INF
		_rasguear_de_mas()
	for i in 5:
		if _pulsados[i] > -INF and tiempo - _pulsados[i] > ESPERA_ACORDE:
			_pulsados[i] = -INF
			_rasguear_de_mas()


## Con un solo traste valen también los de debajo pulsados; un acorde es exacto.
func _coincide(nota: Partitura.Nota) -> bool:
	# Los trastes de notas largas que siguen sonando no estorban.
	var sostenidos := 0
	for larga in largas:
		sostenidos |= 1 << larga.traste
	for mano: int in [trastes, trastes & ~sostenidos]:
		if nota.trastes == Partitura.AL_AIRE:
			if mano == 0:
				return true
		elif nota.cuantas() == 1:
			if mano & nota.trastes and mano < nota.trastes << 1:
				return true
		elif mano == nota.trastes:
			return true
	return false


func _probar(tiempo: float) -> void:
	for i in range(siguiente, pista.notas.size()):
		var nota := pista.notas[i]
		if nota.tiempo - VENTANA > tiempo:
			return
		if estados[i] != Estado.PENDIENTE or nota.tiempo + VENTANA < tiempo:
			continue
		if _coincide(nota):
			if _rasgueo > -INF:
				_rasgueo = -INF
				_acertar(i)
				return
			var ligada := (
				nota.tipo == Partitura.Tipo.TAP
				or nota.tipo == Partitura.Tipo.HOPO and racha > 0
			)
			if ligada and _trastes_nuevos:
				_acertar(i)
				_ultimo_ligado = tiempo
				return
		if _rasgueo == -INF:
			return  # sin rasgueo no se puede saltar la nota que toca


func _probar_sin_rasgueo(tiempo: float) -> void:
	for i in range(siguiente, pista.notas.size()):
		var nota := pista.notas[i]
		if nota.tiempo - VENTANA > tiempo:
			return
		if estados[i] != Estado.PENDIENTE or nota.tiempo + VENTANA < tiempo:
			continue
		var nuevos := 0
		for t in 5:
			if _pulsados[t] > -INF:
				nuevos |= 1 << t
		if nota.trastes == Partitura.AL_AIRE:
			# Sin rasgueo no hay forma de tocar al aire: vale cualquier traste.
			_gastar(nuevos)
			_acertar(i)
			return
		if nota.trastes & nuevos == nota.trastes:
			_gastar(nota.trastes)
			_acertar(i)
			return
		if nota.trastes & nuevos:
			return  # acorde a medias: se espera al resto


func _gastar(mascara: int) -> void:
	for t in 5:
		if mascara >> t & 1:
			_pulsados[t] = -INF


func _acertar(indice: int) -> void:
	# Si se salta alguna nota anterior, queda fallada.
	for i in range(siguiente, indice):
		if estados[i] == Estado.PENDIENTE:
			_fallar(i)
	siguiente = indice + 1
	var nota := pista.notas[indice]
	estados[indice] = Estado.ACERTADA
	_trastes_nuevos = false
	racha += 1
	mejor_racha = maxi(mejor_racha, racha)
	aciertos += 1
	puntos += PUNTOS_NOTA * nota.cuantas() * multiplicador()
	for larga in largas.duplicate():
		if nota.trastes >> larga.traste & 1:
			largas.erase(larga)
	for t in 6:
		if nota.largos[t] > 0:
			var larga := Larga.new()
			larga.indice = indice
			larga.traste = t
			larga.desde = nota.tick
			larga.fin = nota.tick + nota.largos[t]
			largas.append(larga)
	if nota.frase >= 0 and _faltan[nota.frase] > 0:
		_faltan[nota.frase] -= 1
		if _faltan[nota.frase] == 0:
			frases_hechas += 1
			star_power = minf(star_power + POR_FRASE, 1.0)
			frase_completada.emit()
	acierto.emit(indice)


func _fallar(indice: int) -> void:
	estados[indice] = Estado.FALLADA
	racha = 0
	_perder_frase(pista.notas[indice].frase)
	fallo.emit(indice)


func _rasguear_de_mas() -> void:
	de_mas += 1
	racha = 0
	if siguiente < pista.notas.size():
		var frase := pista.notas[siguiente].frase
		# Solo se pierde la frase si ya se estaba tocando.
		if frase >= 0 and pista.frases[frase].x <= _tick:
			_perder_frase(frase)
	for larga in largas.duplicate():
		_cortar(larga)
	rasgueo_de_mas.emit()


func _perder_frase(frase: int) -> void:
	if frase >= 0 and _faltan[frase] > 0:
		_faltan[frase] = -1


func frase_perdida(frase: int) -> bool:
	return frase >= 0 and _faltan[frase] < 0


func _cortar(larga: Larga) -> void:
	largas.erase(larga)
	nota_larga_soltada.emit(larga.indice)


func _soltar_largas() -> void:
	for larga in largas.duplicate():
		if larga.traste < 5 and trastes >> larga.traste & 1 == 0:
			_cortar(larga)


func _puntuar_largas(tick: float, tiempo: float) -> void:
	# Un acorde mantenido puntúa como una sola nota: 25 por pulso, no por traste.
	var contadas := {}
	for larga in largas.duplicate():
		var hasta := minf(tick, larga.fin)
		var pulsos := maxf(hasta - larga.desde, 0.0) / partitura.resolucion
		if not contadas.has(larga.indice):
			contadas[larga.indice] = true
			puntos += pulsos * PUNTOS_PULSO * multiplicador()
			if pista.notas[larga.indice].frase >= 0 and tiempo - _palanca < 0.25:
				star_power = minf(star_power + pulsos / 30.0, 1.0)
		larga.desde = maxf(larga.desde, hasta)
		if tick >= larga.fin:
			largas.erase(larga)
