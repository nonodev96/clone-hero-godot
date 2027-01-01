class_name LectorMidi
## Lee archivos notes.mid con las pistas de cinco trastes de Clone Hero y Rock Band.

const INSTRUMENTOS := {
	"PART GUITAR": "Guitar", "T1 GEMS": "Guitar", "PART GUITAR COOP": "Co-op",
	"PART BASS": "Bass", "PART RHYTHM": "Rhythm", "PART KEYS": "Keys",
}
const BASE := {"Easy": 60, "Medium": 72, "Hard": 84, "Expert": 96}


static func leer(datos: PackedByteArray, ini: Dictionary[String, String] = {}) -> Partitura:
	if datos.size() < 14 or datos.slice(0, 4).get_string_from_ascii() != "MThd":
		return null
	var flujo := StreamPeerBuffer.new()
	flujo.big_endian = true
	flujo.data_array = datos
	flujo.seek(4)
	var largo_cabecera := flujo.get_u32()
	flujo.get_u16()
	flujo.get_u16()
	var division := flujo.get_u16()
	if division & 0x8000 or division == 0:
		return null  # tiempo SMPTE: no se usa en estos juegos
	flujo.seek(8 + largo_cabecera)

	var partitura := Partitura.new()
	partitura.resolucion = division
	var tempos := []
	var compases: Array[Vector3i] = []
	var pistas := []
	while flujo.get_position() + 8 <= datos.size():
		var marca := flujo.get_data(4)[1] as PackedByteArray
		var largo := flujo.get_u32()
		var fin := mini(flujo.get_position() + largo, datos.size())
		if marca.get_string_from_ascii() == "MTrk":
			pistas.append(_leer_pista(flujo, fin, tempos, compases))
		flujo.seek(fin)
	partitura.fijar_tempos(tempos)
	partitura.fijar_compases(compases)

	var umbral := int(division / 3.0) + 1
	if ini.get("hopo_frequency", "").is_valid_int():
		umbral = ini["hopo_frequency"].to_int()
	elif ini.get("eighthnote_hopo", "").to_lower() in ["1", "true"]:
		umbral = int(division / 2.0) + 1
	var corte := int(division / 3.0) + 1
	if ini.get("sustain_cutoff_threshold", "").is_valid_int():
		corte = ini["sustain_cutoff_threshold"].to_int()
	var nota_sp: int = ini.get("star_power_note", ini.get("multiplier_note", "")).to_int()

	for pista: Dictionary in pistas:
		var instrumento: String = INSTRUMENTOS.get(pista.nombre, "")
		if instrumento != "" and not partitura.instrumentos().has(instrumento):
			_convertir(partitura, instrumento, pista, umbral, corte, nota_sp)
	return partitura


static func _variable(flujo: StreamPeerBuffer) -> int:
	var valor := 0
	for i in 4:
		var byte := flujo.get_u8()
		valor = valor << 7 | byte & 0x7F
		if byte & 0x80 == 0:
			break
	return valor


## Devuelve { nombre, notas: { número: [[inicio, fin], …] }, aire, tap, aire_por_nota }.
static func _leer_pista(
	flujo: StreamPeerBuffer, fin: int, tempos: Array, compases: Array[Vector3i]
) -> Dictionary:
	var pista := {"nombre": "", "notas": {}, "aire": {}, "tap": {}, "aire_por_nota": false}
	var abiertas := {}
	var sysex_abiertos := {}
	var tick := 0
	var estado := 0
	while flujo.get_position() < fin:
		tick += _variable(flujo)
		var byte := flujo.get_u8()
		if byte < 0x80:
			flujo.seek(flujo.get_position() - 1)  # se repite el estado anterior
		else:
			estado = byte
		if estado == 0xFF:
			var tipo := flujo.get_u8()
			var largo := _variable(flujo)
			var datos := PackedByteArray() if largo == 0 else flujo.get_data(largo)[1] as PackedByteArray
			if tipo == 0x51 and datos.size() >= 3:
				tempos.append([tick, float(datos[0] << 16 | datos[1] << 8 | datos[2])])
			elif tipo == 0x58 and datos.size() >= 2 and datos[0] > 0:
				compases.append(Vector3i(tick, datos[0], 1 << mini(datos[1], 6)))
			elif tipo == 0x03 and pista.nombre == "":
				pista.nombre = datos.get_string_from_ascii().strip_edges()
			elif tipo == 0x01 and datos.get_string_from_ascii().contains("ENHANCED_OPENS"):
				pista.aire_por_nota = true
			elif tipo == 0x2F:
				break
			estado = 0
		elif estado == 0xF0 or estado == 0xF7:
			var largo := _variable(flujo)
			var datos := PackedByteArray() if largo == 0 else flujo.get_data(largo)[1] as PackedByteArray
			# «PS», 0, 0, dificultad (255 = todas), tipo (1 = al aire, 4 = tap), 1 o 0.
			if datos.size() >= 7 and datos[0] == 0x50 and datos[1] == 0x53 and datos[2] == 0:
				_sysex(pista, sysex_abiertos, tick, datos[4], datos[5], datos[6] == 1)
			estado = 0
		else:
			var orden := estado & 0xF0
			var a := flujo.get_u8()
			var b := 0 if orden == 0xC0 or orden == 0xD0 else flujo.get_u8()
			if orden == 0x90 and b > 0:
				if not abiertas.has(a):
					abiertas[a] = tick
			elif (orden == 0x80 or orden == 0x90) and abiertas.has(a):
				pista.notas.get_or_add(a, []).append([abiertas[a], tick])
				abiertas.erase(a)
	return pista


static func _sysex(
	pista: Dictionary, abiertos: Dictionary, tick: int, dificultad: int, tipo: int, empieza: bool
) -> void:
	if tipo != 1 and tipo != 4:
		return
	var destino: Dictionary = pista.aire if tipo == 1 else pista.tap
	for i in 4:
		if dificultad != 0xFF and dificultad != i:
			continue
		var clave := tipo * 10 + i
		if empieza:
			abiertos[clave] = tick
		elif abiertos.has(clave):
			destino.get_or_add(i, []).append([abiertos[clave], tick])
			abiertos.erase(clave)


static func _dentro(tramos: Array, tick: int) -> bool:
	for tramo: Array in tramos:
		if tick >= tramo[0] and (tick < tramo[1] or tick == tramo[0]):
			return true
	return false


static func _convertir(
	partitura: Partitura, instrumento: String, pista: Dictionary, umbral: int, corte: int,
	nota_sp: int
) -> void:
	var notas: Dictionary = pista.notas
	if nota_sp != 103 and nota_sp != 116:
		nota_sp = 116 if notas.has(116) else 103
	for i in 4:
		var dificultad := Partitura.DIFICULTADES[i]
		var base: int = BASE[dificultad]
		var frases: Array[Vector2i] = []
		for tramo: Array in notas.get(nota_sp, []):
			frases.append(Vector2i(tramo[0], tramo[1] - tramo[0]))
		var sueltas := []
		var aire: Array = pista.aire.get(i, [])
		for carril in range(-1, 5):
			if carril == -1 and not pista.aire_por_nota:
				continue
			for tramo: Array in notas.get(base + carril, []):
				var largo: int = tramo[1] - tramo[0]
				var destino := 5 if carril == -1 or _dentro(aire, tramo[0]) else carril
				sueltas.append([tramo[0], destino, 0 if largo < corte else largo])
		var hopos: Array = notas.get(base + 5, [])
		var rasgueos: Array = notas.get(base + 6, [])
		var taps: Array = notas.get(104, []) + pista.tap.get(i, [])
		partitura.anadir_pista(
			instrumento, dificultad, sueltas, frases, umbral, {},
			func(tick: int) -> bool: return _dentro(rasgueos, tick),
			func(tick: int) -> bool: return _dentro(hopos, tick),
			func(tick: int) -> bool: return _dentro(taps, tick), true
		)
