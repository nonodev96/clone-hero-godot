class_name LectorChart
## Lee archivos .chart. Formato:
## https://thenathannator.github.io/GuitarGame_ChartFormats/

const INSTRUMENTOS := {
	"Single": "Guitar", "DoubleGuitar": "Co-op", "DoubleBass": "Bass",
	"DoubleRhythm": "Rhythm", "Keyboard": "Keys",
}


static func texto(datos: PackedByteArray) -> String:
	if datos.size() >= 2 and (datos[0] == 0xFF and datos[1] == 0xFE or datos[0] == 0xFE and datos[1] == 0xFF):
		return datos.get_string_from_utf16()
	if es_utf8(datos):
		return datos.get_string_from_utf8().trim_prefix("\uFEFF")
	# Los archivos antiguos suelen venir en Latin-1.
	return datos.get_string_from_ascii() if datos.is_empty() else _latin1(datos)


static func es_utf8(datos: PackedByteArray) -> bool:
	var faltan := 0
	for byte in datos:
		if faltan > 0:
			if byte & 0xC0 != 0x80:
				return false
			faltan -= 1
		elif byte >= 0xF0 and byte < 0xF8:
			faltan = 3
		elif byte >= 0xE0 and byte < 0xF0:
			faltan = 2
		elif byte >= 0xC2 and byte < 0xE0:
			faltan = 1
		elif byte >= 0x80:
			return false
	return faltan == 0


static func _latin1(datos: PackedByteArray) -> String:
	var ancho := PackedByteArray()
	ancho.resize(datos.size() * 2)
	for i in datos.size():
		ancho[i * 2] = datos[i]
	return ancho.get_string_from_utf16()


static func leer(datos: PackedByteArray) -> Partitura:
	var secciones: Dictionary[String, PackedStringArray] = {}
	var actual := ""
	for linea in texto(datos).split("\n"):
		linea = linea.strip_edges()
		if linea.begins_with("[") and linea.ends_with("]"):
			actual = linea.substr(1, linea.length() - 2)
			secciones[actual] = PackedStringArray()
		elif actual != "" and linea.contains("="):
			secciones[actual].append(linea)
	if secciones.is_empty():
		return null

	var partitura := Partitura.new()
	for linea: String in secciones.get("Song", PackedStringArray()):
		var clave := linea.get_slice("=", 0).strip_edges().to_lower()
		var valor := linea.substr(linea.find("=") + 1).strip_edges()
		if valor.length() >= 2 and valor.begins_with("\"") and valor.ends_with("\""):
			valor = valor.substr(1, valor.length() - 2)
		if clave == "year":
			valor = valor.trim_prefix(",").strip_edges()
		partitura.metadatos[clave] = valor
	partitura.resolucion = maxi(partitura.dato("Resolution", "192").to_int(), 1)
	partitura.desfase = partitura.dato("Offset", "0").to_float()

	var tempos := []
	var compases: Array[Vector3i] = []
	for linea: String in secciones.get("SyncTrack", PackedStringArray()):
		var evento := _evento(linea)
		if evento.size() < 3:
			continue
		if evento[1] == "B" and evento[2].to_int() > 0:
			tempos.append([evento[0].to_int(), 60000000000.0 / evento[2].to_int()])
		elif evento[1] == "TS" and evento[2].to_int() > 0:
			var exponente := clampi(evento[3].to_int(), 0, 6) if evento.size() > 3 else 2
			compases.append(Vector3i(evento[0].to_int(), evento[2].to_int(), 1 << exponente))
	partitura.fijar_tempos(tempos)
	partitura.fijar_compases(compases)

	var umbral := int(65.0 / 192.0 * partitura.resolucion)
	var nunca := func(_tick: int) -> bool: return false
	for sufijo: String in INSTRUMENTOS:
		for dificultad in Partitura.DIFICULTADES:
			if not secciones.has(dificultad + sufijo):
				continue
			var sueltas := []
			var frases: Array[Vector2i] = []
			var invertir := {}
			var taps := {}
			for linea in secciones[dificultad + sufijo]:
				var evento := _evento(linea)
				if evento.size() < 4:
					continue
				var tick := evento[0].to_int()
				var valor := evento[2].to_int()
				var largo := maxi(evento[3].to_int(), 0)
				if evento[1] == "N":
					match valor:
						0, 1, 2, 3, 4: sueltas.append([tick, valor, largo])
						5: invertir[tick] = true
						6: taps[tick] = true
						7: sueltas.append([tick, 5, largo])
				elif evento[1] == "S" and valor == 2:
					frases.append(Vector2i(tick, largo))
			partitura.anadir_pista(
				INSTRUMENTOS[sufijo], dificultad, sueltas, frases, umbral, invertir,
				nunca, nunca, func(tick: int) -> bool: return taps.has(tick), false
			)
	return partitura


## «768 = N 0 192» pasa a ["768", "N", "0", "192"].
static func _evento(linea: String) -> PackedStringArray:
	return linea.replace("=", " ").replace("\t", " ").split(" ", false)
