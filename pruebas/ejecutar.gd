extends SceneTree
## Pruebas de los lectores y del motor, sin pantalla:
##   godot --headless --path . --script pruebas/ejecutar.gd

var _fallos := 0
var _total := 0


func _init() -> void:
	for metodo in get_method_list():
		if metodo.name.begins_with("prueba_"):
			var antes := _fallos
			var hechas := _total
			call(metodo.name)
			if _total == hechas:
				_fallos += 1  # se ha parado por un error antes de comprobar nada
			print("%s %s" % ["✓" if antes == _fallos else "✗", metodo.name.trim_prefix("prueba_")])
	print("%d comprobaciones, %d fallos" % [_total, _fallos])
	quit(1 if _fallos else 0)


func igual(real: Variant, esperado: Variant, que := "") -> void:
	_total += 1
	var bien: bool = absf(real - esperado) < 0.0001 if real is float else real == esperado
	if not bien:
		_fallos += 1
		printerr("  %s: esperaba %s y salió %s" % [que, esperado, real])


func chart(notas: String, sync := "0 = TS 4\n0 = B 120000") -> Partitura:
	return LectorChart.leer((
		"[Song]\n{\nName = \"Prueba = 1\"\nResolution = 192\nOffset = 0.5\n}\n"
		+ "[SyncTrack]\n{\n%s\n}\n[ExpertSingle]\n{\n%s\n}\n" % [sync, notas]
	).to_utf8_buffer())


func motor(notas: String) -> Motor:
	var p := chart(notas)
	return Motor.new(p, p.pistas[0])


func prueba_chart_metadatos_y_tempo() -> void:
	var p := chart("0 = N 0 0", "0 = TS 3\n0 = B 120000\n384 = B 60000\n576 = TS 6 3")
	igual(p.dato("Name"), "Prueba = 1", "nombre")
	igual(p.desfase, 0.5, "desfase")
	igual(p.tick_a_segundos(384), 1.0, "antes del cambio")
	igual(p.tick_a_segundos(576), 2.0, "después del cambio")
	igual(p.segundos_a_tick(2.0), 576.0, "vuelta a ticks")
	igual(p.ticks_por_compas(0), 576.0, "compás de 3/4")
	igual(p.ticks_por_compas(600), 576.0, "compás de 6/8")
	var lineas := p.lineas_de_pulso(2.6)
	igual(lineas[3], [p.tick_a_segundos(576), true], "el 6/8 empieza compás")
	igual(lineas[4][1], false, "segundo pulso")


func prueba_chart_codificaciones() -> void:
	var texto := "[Song]\n{\nName = \"Añil\"\n}\n[ExpertSingle]\n{\n0 = N 0 0\n}\n"
	var latin := PackedByteArray()
	for letra in texto:
		latin.append(letra.unicode_at(0))
	igual(LectorChart.leer(latin).dato("Name"), "Añil", "Latin-1")
	igual(LectorChart.leer(("\uFEFF" + texto).to_utf8_buffer()).dato("Name"), "Añil", "UTF-8 con marca")
	igual(LectorChart.leer(("\uFEFF" + texto).to_utf16_buffer()).dato("Name"), "Añil", "UTF-16")


func prueba_chart_tipos_de_nota() -> void:
	var p := chart("""0 = N 0 0
48 = N 1 0
96 = N 1 0
144 = N 2 0
144 = N 3 0
192 = N 2 0
192 = N 5 0
258 = N 0 0
324 = N 1 0
324 = N 5 0
360 = N 4 0
360 = N 6 0
400 = N 7 96""")
	var tipos := p.pistas[0].notas.map(func(n: Partitura.Nota) -> int: return n.tipo)
	var R := Partitura.Tipo.RASGUEO
	var H := Partitura.Tipo.HOPO
	# Repetida, acorde, invertida a rasgueo, lejos (66 ticks), forzada a HOPO, tap, al aire.
	igual(tipos, [R, H, R, R, R, R, H, Partitura.Tipo.TAP, H], "tipos")
	igual(p.pistas[0].notas[8].trastes, Partitura.AL_AIRE, "al aire")
	igual(p.pistas[0].notas[8].largos[5], 96, "duración al aire")


func prueba_acierto_con_rasgueo() -> void:
	var m := motor("192 = N 0 0\n384 = N 1 0\n384 = N 2 0")
	m.pulsar(0, 0.3)
	m.rasguear(0.46)
	igual(m.aciertos, 1, "dentro del margen")
	m.pulsar(1, 0.9)
	m.rasguear(1.0)
	igual(m.aciertos, 1, "falta media mano")
	m.soltar(0, 1.01)
	m.pulsar(2, 1.03)
	igual(m.aciertos, 2, "el acorde se completa justo después")
	igual(m.puntos, 150.0, "50 por nota")
	igual(m.de_mas, 0, "sin rasgueos de más")


func prueba_fallo_y_rasgueo_de_mas() -> void:
	var m := motor("192 = N 0 0\n768 = N 0 0")
	m.avanzar(0.56)
	igual(m.estados[0], Motor.Estado.PENDIENTE, "todavía a tiempo")
	m.avanzar(0.58)
	igual(m.estados[0], Motor.Estado.FALLADA, "tarde")
	m.rasguear(1.0)
	m.avanzar(1.1)
	igual(m.de_mas, 1, "no había nota")
	m.pulsar(1, 1.9)
	m.rasguear(2.0)
	m.avanzar(2.1)
	igual(m.aciertos, 0, "traste equivocado")


func prueba_hopo_necesita_racha_y_tap_no() -> void:
	var m := motor("192 = N 0 0\n240 = N 1 0\n288 = N 0 0")
	m.pulsar(0, 0.4)
	m.rasguear(0.5)
	m.pulsar(1, 0.62)
	igual(m.aciertos, 2, "ligado hacia arriba")
	m.rasguear(0.64)
	m.avanzar(0.68)
	igual(m.de_mas, 0, "se perdona rasguear un HOPO")
	m.soltar(1, 0.75)
	igual(m.aciertos, 3, "ligado hacia abajo con el verde pulsado")
	m = motor("192 = N 0 0\n240 = N 1 0\n288 = N 2 0\n288 = N 6 0")
	m.avanzar(0.58)
	m.pulsar(1, 0.62)
	igual(m.aciertos, 0, "sin racha, el HOPO se rasguea")
	m.soltar(1, 0.7)
	m.pulsar(2, 0.75)
	igual(m.aciertos, 1, "el tap no necesita racha")


func prueba_hopo_pulsado_antes_de_tiempo() -> void:
	var m := motor("192 = N 0 0\n240 = N 1 0")
	m.pulsar(0, 0.4)
	m.rasguear(0.44)
	m.pulsar(1, 0.5)
	igual(m.aciertos, 1, "aún no")
	m.avanzar(0.57)
	igual(m.aciertos, 2, "entra en el margen con el traste puesto")


func prueba_multiplicador() -> void:
	var notas := ""
	for i in 31:
		notas += "%d = N 0 0\n" % (192 * (i + 1))
	var m := motor(notas)
	m.pulsar(0, 0.1)
	for i in 31:
		m.rasguear(0.5 * (i + 1))
	igual(m.racha, 31, "racha")
	igual(m.multiplicador(), 4, "x4")
	# 9 notas a x1, 10 a x2, 10 a x3 y 2 a x4.
	igual(m.puntos, 50.0 * (9 + 20 + 30 + 8), "puntos")
	igual(m.estrellas() > 4.0, true, "media por encima de x2")


func prueba_nota_larga() -> void:
	var m := motor("192 = N 0 384\n192 = N 1 384\n960 = N 2 192")
	m.pulsar(0, 0.4)
	m.pulsar(1, 0.4)
	m.rasguear(0.53)
	m.avanzar(1.0)
	igual(m.puntos, 125.0, "un pulso vale 25 aunque sea un acorde")
	m.avanzar(2.0)
	igual(m.puntos, 150.0, "dos pulsos y se acaba")
	igual(m.largas.size(), 0, "cerrada")
	m.soltar(0, 2.1)
	m.soltar(1, 2.1)
	m.pulsar(2, 2.4)
	m.rasguear(2.45)
	m.soltar(2, 2.75)
	m.avanzar(3.5)
	igual(m.puntos, 212.5, "soltar antes corta los puntos")
	igual(m.racha, 2, "soltar no rompe la racha")


func prueba_star_power() -> void:
	var notas := "192 = S 2 96\n384 = S 2 96\n576 = S 2 96\n768 = S 2 96\n"
	for i in 5:
		notas += "%d = N 0 0\n" % (192 * (i + 1))
	var m := motor(notas)
	m.pulsar(0, 0.1)
	m.rasguear(0.5)
	igual(m.star_power, 0.25, "una frase")
	igual(m.activar_star_power(), false, "con un cuarto no basta")
	m.rasguear(1.0)
	igual(m.activar_star_power(), true, "con media barra sí")
	igual(m.multiplicador(), 2, "dobla")
	m.avanzar(1.25)  # un pulso son 1/32 de barra
	igual(m.star_power, 0.5 - 0.5 / 32, "se gasta")
	m.rasguear(1.3)
	m.avanzar(1.4)
	igual(m.racha, 0, "rasgueo de más")
	m.rasguear(1.5)
	igual(m.frases_hechas, 3, "la frase siguiente no había empezado")
	m.avanzar(2.1)
	igual(m.frases_hechas, 3, "frase fallada")
	m.avanzar(30.0)
	igual(m.activo, false, "se agota")


func prueba_sin_rasgueo() -> void:
	var m := motor("192 = N 0 0\n384 = N 1 0\n384 = N 2 0\n576 = N 7 0\n768 = N 3 0")
	m.sin_rasgueo = true
	m.pulsar(0, 0.5)
	igual(m.aciertos, 1, "basta con pulsar")
	m.pulsar(1, 0.98)
	m.pulsar(2, 1.03)
	igual(m.aciertos, 2, "acorde con los dedos a destiempo")
	m.pulsar(4, 1.5)
	igual(m.aciertos, 3, "al aire vale cualquiera")
	for t in 5:
		m.pulsar(t, 2.0)
	m.avanzar(2.2)
	igual(m.aciertos, 4, "la buena cuenta")
	igual(m.de_mas, 4, "aporrear se penaliza")


func prueba_sostenida_extendida() -> void:
	var m := motor("192 = N 0 576\n384 = N 2 0")
	m.pulsar(0, 0.4)
	m.rasguear(0.5)
	m.pulsar(2, 0.95)
	m.rasguear(1.0)
	igual(m.aciertos, 2, "nota sobre una larga")
	igual(m.largas.size(), 1, "la larga sigue")


func _vlq(n: int) -> PackedByteArray:
	return PackedByteArray([n]) if n < 128 else PackedByteArray([n >> 7 | 128, n & 127])


func _pista_midi(eventos: Array) -> PackedByteArray:
	eventos.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var cuerpo := PackedByteArray()
	var tick := 0
	for e: Array in eventos:
		cuerpo += _vlq(e[0] - tick) + PackedByteArray(e[1])
		tick = e[0]
	cuerpo += PackedByteArray([0, 0xFF, 0x2F, 0])
	var n := cuerpo.size()
	return "MTrk".to_ascii_buffer() + PackedByteArray([0, 0, n >> 8, n & 255]) + cuerpo


func prueba_midi() -> void:
	var nombre := [0xFF, 3, 11] + Array("PART GUITAR".to_ascii_buffer())
	var eventos := [[0, nombre], [0, [0xFF, 1, 14] + Array("ENHANCED_OPENS".to_ascii_buffer())]]
	var poner := func(tick: int, nota: int, largo: int) -> void:
		eventos.append([tick, [0x90, nota, 100]])
		eventos.append([tick + largo, [0x90, nota, 0]])
	poner.call(0, 96, 60)
	poner.call(160, 97, 60)   # HOPO natural
	poner.call(320, 98, 480)
	poner.call(320, 102, 60)  # rasgueo forzado
	poner.call(960, 95, 60)   # al aire
	poner.call(1440, 99, 60)
	poner.call(1440, 104, 60) # tap
	poner.call(1440, 116, 480)
	poner.call(1920, 100, 60)
	eventos.append([1900, [0xF0, 8, 0x50, 0x53, 0, 0, 3, 1, 1, 0xF7]])
	eventos.append([1970, [0xF0, 8, 0x50, 0x53, 0, 0, 3, 1, 0, 0xF7]])
	var datos := "MThd".to_ascii_buffer() + PackedByteArray([0, 0, 0, 6, 0, 1, 0, 2, 1, 0xE0])
	datos += _pista_midi([[0, [0xFF, 0x51, 3, 0x07, 0xA1, 0x20]], [0, [0xFF, 0x58, 4, 3, 2, 24, 8]]])
	datos += _pista_midi(eventos)
	var p := LectorMidi.leer(datos)
	igual(p.pistas.size(), 1, "solo experto")
	var notas := p.pistas[0].notas
	igual(notas.map(func(n: Partitura.Nota) -> int: return n.trastes), [1, 2, 4, 32, 8, 32], "trastes")
	igual(notas.map(func(n: Partitura.Nota) -> int: return n.tipo), [0, 1, 0, 0, 2, 0], "tipos")
	igual(notas[2].largos[2], 480, "duración")
	igual(notas[0].largos[0], 0, "las cortas no se mantienen")
	igual(notas[4].frase, 0, "Star Power")
	igual(notas[5].frase, -1, "fuera de la frase")
	igual(p.tick_a_segundos(480), 0.5, "120 pulsos por minuto")
	igual(p.ticks_por_compas(0), 1440.0, "3/4")


func prueba_archivos_rotos() -> void:
	igual(LectorChart.leer(PackedByteArray()), null, "chart vacío")
	igual(LectorMidi.leer("MThd\u0001".to_utf8_buffer()), null, "midi cortado")
	igual(LectorSng.leer("SNGPKG".to_utf8_buffer()).size(), 0, "sng cortado")
	igual(Biblioteca.importar({"a.zip": PackedByteArray([1, 2, 3])}).error, "ERROR_SIN_NOTAS", "zip roto")


func _archivos_de_prueba() -> Dictionary[String, PackedByteArray]:
	return {
		"notes.chart": "[Song]\n{\n}\n[EasySingle]\n{\n0 = N 0 0\n}\n".to_utf8_buffer(),
		"song.ogg": PackedByteArray(range(200)) + PackedByteArray(range(201)),
	}


func prueba_importar_zip_y_sng() -> void:
	var archivos := _archivos_de_prueba()
	var ruta := "user://prueba.zip"
	var zip := ZIPPacker.new()
	zip.open(ruta)
	for nombre: String in archivos:
		zip.start_file("Grupo - Tema/" + nombre)
		zip.write_file(archivos[nombre])
		zip.close_file()
	zip.start_file("../../fuera.ini")
	zip.write_file("[song]".to_utf8_buffer())
	zip.close_file()
	zip.close()
	var r := Biblioteca.importar({"x.zip": FileAccess.get_file_as_bytes(ruta)})
	DirAccess.remove_absolute(ruta)
	igual(r.error, "", "zip sin error")
	igual(r.guardadas.size(), 1, "una canción en el zip")
	igual(FileAccess.get_file_as_bytes(r.guardadas[0] + "/song.ogg"), archivos["song.ogg"], "audio del zip")
	Biblioteca.borrar(r.guardadas[0])
	igual(DirAccess.dir_exists_absolute(r.guardadas[0]), false, "borrada")

	var s := StreamPeerBuffer.new()
	s.put_data("SNGPKG".to_ascii_buffer())
	s.put_u32(1)
	var mascara := PackedByteArray(range(50, 66))
	s.put_data(mascara)
	var meta := StreamPeerBuffer.new()
	meta.put_u64(1)
	for t: String in ["name", "Canción Ñ"]:
		meta.put_32(t.to_utf8_buffer().size())
		meta.put_data(t.to_utf8_buffer())
	s.put_u64(meta.get_size())
	s.put_data(meta.data_array)
	var largo_indice := 8
	for nombre: String in archivos:
		largo_indice += 17 + nombre.length()
	s.put_u64(largo_indice)
	s.put_u64(archivos.size())
	var lugar := s.get_position() + largo_indice - 8 + 8
	for nombre: String in archivos:
		s.put_u8(nombre.length())
		s.put_data(nombre.to_ascii_buffer())
		s.put_u64(archivos[nombre].size())
		s.put_u64(lugar)
		lugar += archivos[nombre].size()
	s.put_u64(0)
	for nombre: String in archivos:
		for i in archivos[nombre].size():
			s.put_u8(archivos[nombre][i] ^ mascara[i % 16] ^ (i & 255))
	r = Biblioteca.importar({"tema.sng": s.data_array})
	igual(r.error, "", "sng sin error")
	igual(FileAccess.get_file_as_bytes(r.guardadas[0] + "/song.ogg"), archivos["song.ogg"], "audio del sng")
	igual(Cancion.abrir(r.guardadas[0], DirAccess.get_files_at(r.guardadas[0])).titulo, "Canción Ñ", "título del sng")
	Biblioteca.borrar(r.guardadas[0])


func prueba_importar_errores() -> void:
	var archivos := _archivos_de_prueba()
	archivos.erase("song.ogg")
	igual(Biblioteca.importar(archivos).error, "ERROR_SIN_AUDIO", "sin audio")
	igual(Biblioteca.importar({"song.ogg": PackedByteArray([1])}).error, "ERROR_SIN_NOTAS", "sin notas")


## Un jugador perfecto acierta todo, con y sin rasgueo y aunque el juego vaya a tirones.
func prueba_canciones_incluidas() -> void:
	for cancion in Biblioteca.cargar():
		if cancion.propia:
			continue
		igual(cancion.error, "", cancion.titulo)
		igual(cancion.audios.size(), 2, "pistas de audio")
		for pista in cancion.partitura.pistas:
			for caso_de_prueba: Array in [[false, 60.0], [true, 60.0], [false, 8.0], [true, 8.0]]:
				var sin_rasgueo: bool = caso_de_prueba[0]
				var m := Motor.new(cancion.partitura, pista)
				m.sin_rasgueo = sin_rasgueo
				var robot := Robot.new(m)
				var t := -1.0
				while t < cancion.duracion + 1.0:
					robot.avanzar(t)
					m.avanzar(t)
					t += 1.0 / caso_de_prueba[1]
				var caso := "%s %s a %d imágenes%s" % [
					cancion.titulo, pista.dificultad, caso_de_prueba[1], " sin rasgueo" if sin_rasgueo else ""]
				igual(m.aciertos, pista.notas.size(), caso)
				igual(m.de_mas, 0, caso + ", de más")
				igual(m.frases_hechas, pista.frases.size(), caso + ", frases")
				igual(m.terminado(), true, caso + ", termina")
