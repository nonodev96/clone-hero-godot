extends Control
## Pantallas del juego: canciones, ajustes, resultados y la partida.

var canciones: Array[Cancion] = []
var elegida := 0
var instrumento := ""
var dificultad := "Medium"
var juego: Juego

var _pantalla: Control
var _aviso: PanelContainer
var _ultimo_aviso := 0
var _era_vertical := false


func _ready() -> void:
	Textos.preparar()
	Ajustes.cargar()
	Input.use_accumulated_input = false  # cada pulsación llega en cuanto ocurre
	get_tree().root.theme = Estilo.tema()
	get_tree().root.size_changed.connect(_al_cambiar_tamano)
	get_tree().root.files_dropped.connect(_al_soltar_archivos)
	_ajustar_escala()
	canciones = Biblioteca.cargar()
	ver_canciones()


func _vertical() -> bool:
	var tamano := get_tree().root.size
	return tamano.x < tamano.y


## En vertical, o en un móvil apaisado, la interfaz se hace más grande.
func _ajustar_escala() -> void:
	var ventana := get_tree().root
	var puntos := Vector2(ventana.size) / DisplayServer.screen_get_scale()
	var base := Vector2i(480, 800)
	if not _vertical():
		base = Vector2i(1120, 630) if puntos.y > 500 else Vector2i(860, 480)
	if ventana.content_scale_size != base:
		ventana.content_scale_size = base


func _al_cambiar_tamano() -> void:
	_ajustar_escala()
	if _era_vertical != _vertical() and juego == null and _pantalla and _pantalla.name == "Canciones":
		ver_canciones()
	_era_vertical = _vertical()


func _cambiar(nueva: Control, nombre: String) -> void:
	_era_vertical = _vertical()
	if _pantalla:
		_pantalla.queue_free()
		_pantalla.name = "Anterior"
	nueva.name = nombre
	nueva.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_pantalla = nueva
	add_child(nueva)


func avisar(texto: String, error := false, segundos := 5.0) -> void:
	if _aviso:
		_aviso.queue_free()
	_aviso = PanelContainer.new()
	_aviso.add_theme_stylebox_override("panel", Estilo.caja(Color("ef4444") if error else Estilo.HUESO, 10, 18))
	var etiqueta := Estilo.etiqueta(texto, 17, Color.WHITE if error else Estilo.FONDO, 600)
	etiqueta.custom_minimum_size.x = minf(420, size.x - 90)
	_aviso.add_child(etiqueta)
	_aviso.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM, PRESET_MODE_MINSIZE, 24)
	_aviso.grow_vertical = GROW_DIRECTION_BEGIN
	_aviso.grow_horizontal = GROW_DIRECTION_BOTH
	_aviso.z_index = 10
	add_child(_aviso)
	_ultimo_aviso += 1
	var este := _ultimo_aviso
	await get_tree().create_timer(segundos).timeout
	if este == _ultimo_aviso and _aviso:
		_aviso.queue_free()
		_aviso = null


# --- Canciones ------------------------------------------------------------

## Página con desplazamiento y márgenes. Devuelve [raíz, columna].
func _pagina(ancho_maximo := 1040.0) -> Array:
	var desplazamiento := ScrollContainer.new()
	desplazamiento.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	desplazamiento.follow_focus = true
	var margen := MarginContainer.new()
	margen.size_flags_horizontal = SIZE_EXPAND_FILL
	margen.size_flags_vertical = SIZE_EXPAND_FILL
	var ajustar := func() -> void:
		var lado := int(maxf((desplazamiento.size.x - ancho_maximo) / 2, 24))
		margen.add_theme_constant_override("margin_left", lado)
		margen.add_theme_constant_override("margin_right", lado)
	desplazamiento.resized.connect(ajustar)
	for lado: String in ["margin_top", "margin_bottom"]:
		margen.add_theme_constant_override(lado, 28)
	var columna := VBoxContainer.new()
	columna.add_theme_constant_override("separation", 20)
	margen.add_child(columna)
	desplazamiento.add_child(margen)
	return [desplazamiento, columna]


func ver_canciones() -> void:
	elegida = clampi(elegida, 0, canciones.size() - 1)
	var pagina := _pagina()
	var columna: VBoxContainer = pagina[1]
	var cabecera := HBoxContainer.new()
	columna.add_child(cabecera)
	var logo := Logo.new()
	logo.size_flags_horizontal = SIZE_EXPAND_FILL
	cabecera.add_child(logo)
	var ajustes := Estilo.boton("AJUSTES", ver_ajustes)
	ajustes.size_flags_vertical = SIZE_SHRINK_CENTER
	cabecera.add_child(ajustes)

	var cuerpo := BoxContainer.new()
	cuerpo.vertical = _vertical()
	cuerpo.add_theme_constant_override("separation", 24)
	cuerpo.size_flags_vertical = SIZE_EXPAND_FILL
	columna.add_child(cuerpo)
	var lista := VBoxContainer.new()
	lista.size_flags_horizontal = SIZE_EXPAND_FILL
	lista.add_theme_constant_override("separation", 8)
	cuerpo.add_child(lista)
	var grupo := ButtonGroup.new()
	for i in canciones.size():
		lista.add_child(_ficha(i, grupo))
	var abrir := Estilo.boton("ABRIR", _elegir_archivos)
	lista.add_child(abrir)
	lista.add_child(Estilo.etiqueta("ABRIR_AYUDA", 14, Estilo.TENUE))

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.15
	panel.size_flags_vertical = SIZE_SHRINK_BEGIN
	panel.name = "Detalle"
	cuerpo.add_child(panel)
	_rellenar_detalle(panel)
	_cambiar(pagina[0], "Canciones")


func _ficha(i: int, grupo: ButtonGroup) -> Button:
	var cancion := canciones[i]
	var ficha := Button.new()
	ficha.toggle_mode = true
	ficha.button_group = grupo
	ficha.button_pressed = i == elegida
	ficha.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	ficha.alignment = HORIZONTAL_ALIGNMENT_LEFT
	ficha.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ficha.custom_minimum_size.y = 62
	ficha.text = "%s\n%s · %d:%02d" % [
		cancion.titulo, cancion.artista if cancion.artista else "—",
		int(cancion.duracion) / 60, int(cancion.duracion) % 60,
	]
	ficha.pressed.connect(
		func() -> void:
			elegida = i
			_rellenar_detalle(_pantalla.find_child("Detalle", true, false))
	)
	return ficha


func _rellenar_detalle(panel: PanelContainer) -> void:
	for hijo in panel.get_children():
		panel.remove_child(hijo)
		hijo.queue_free()
	var cancion := canciones[elegida]
	var p := cancion.partitura
	if instrumento not in p.instrumentos():
		instrumento = p.instrumentos()[0]
	var niveles := p.dificultades(instrumento)
	if dificultad not in niveles:
		dificultad = niveles[0]
	var pista := p.pista_de(instrumento, dificultad)

	var columna := VBoxContainer.new()
	columna.add_theme_constant_override("separation", 14)
	panel.add_child(columna)
	var titulo := Estilo.titulo(cancion.titulo)
	titulo.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	columna.add_child(titulo)
	var datos: Array[String] = []
	if cancion.artista:
		datos.append(cancion.artista)
	if cancion.autor:
		datos.append(tr("PARTITURA_DE") % cancion.autor)
	datos.append(tr("NOTAS") % pista.notas.size())
	columna.add_child(Estilo.etiqueta(" · ".join(datos), 16, Estilo.TENUE))

	if p.instrumentos().size() > 1:
		columna.add_child(Estilo.etiqueta("INSTRUMENTO", 15, Estilo.TENUE))
		columna.add_child(_opciones(p.instrumentos(), instrumento,
			func(valor: String) -> void:
				instrumento = valor
				_rellenar_detalle(panel)))
	columna.add_child(Estilo.etiqueta("DIFICULTAD", 15, Estilo.TENUE))
	columna.add_child(_opciones(niveles, dificultad,
		func(valor: String) -> void:
			dificultad = valor
			_rellenar_detalle(panel)))

	var tocar := Estilo.boton("TOCAR", empezar.bind(false), true)
	tocar.custom_minimum_size.y = 58
	tocar.add_theme_font_size_override("font_size", 22)
	columna.add_child(tocar)
	columna.add_child(Estilo.boton("DEMO", empezar.bind(true)))

	var modo := CheckButton.new()
	modo.text = "SIN_RASGUEO"
	modo.button_pressed = Ajustes.sin_rasgueo
	columna.add_child(modo)
	var ayuda := Estilo.etiqueta("", 15, Estilo.TENUE)
	columna.add_child(ayuda)
	var explicar := func() -> void:
		var teclas := " ".join(["traste_1", "traste_2", "traste_3", "traste_4", "traste_5"].map(Ajustes.tecla_de))
		ayuda.text = tr("SIN_RASGUEO_AYUDA" if Ajustes.sin_rasgueo else "CON_RASGUEO_AYUDA")
		if not DisplayServer.is_touchscreen_available():
			var texto := tr("TECLA_TRASTES") % teclas
			if not Ajustes.sin_rasgueo:
				texto += " · " + tr("TECLA_RASGUEO") % Ajustes.tecla_de("rasgueo_abajo")
			ayuda.text += "\n" + texto + " · Star Power: " + Ajustes.tecla_de("star_power")
	explicar.call()
	modo.toggled.connect(
		func(activo: bool) -> void:
			Ajustes.sin_rasgueo = activo
			Ajustes.guardar()
			explicar.call()
	)

	var record := Ajustes.record(cancion, pista)
	if record:
		columna.add_child(Estilo.etiqueta(tr("MEJOR") % Estilo.miles(record), 16, Estilo.ACENTO, 600))
	if cancion.propia:
		var borrar := Button.new()
		borrar.text = "BORRAR"
		borrar.custom_minimum_size.y = 50
		borrar.pressed.connect(
			func() -> void:
				if borrar.text == "BORRAR":
					borrar.text = "BORRAR_SEGURO"
					return
				Biblioteca.borrar(cancion.carpeta)
				canciones.erase(cancion)
				ver_canciones()
		)
		columna.add_child(borrar)
	if not DisplayServer.is_touchscreen_available():
		tocar.grab_focus.call_deferred()


func _opciones(valores: Array[String], actual: String, al_elegir: Callable) -> Control:
	var fila := HFlowContainer.new()
	fila.add_theme_constant_override("h_separation", 8)
	fila.add_theme_constant_override("v_separation", 8)
	var grupo := ButtonGroup.new()
	for valor in valores:
		var boton := Button.new()
		boton.text = valor
		boton.toggle_mode = true
		boton.button_group = grupo
		boton.button_pressed = valor == actual
		boton.custom_minimum_size = Vector2(84, 46)
		boton.pressed.connect(func() -> void: al_elegir.call_deferred(valor))
		fila.add_child(boton)
	return fila


# --- Abrir canciones ------------------------------------------------------

func _elegir_archivos() -> void:
	if OS.has_feature("web"):
		Web.elegir(
			avisar.bind("ABRIENDO", false, 60.0),
			func(archivos: Dictionary[String, PackedByteArray]) -> void:
				_al_importar(Biblioteca.importar(archivos))
		)
		return
	var dialogo := FileDialog.new()
	dialogo.access = FileDialog.ACCESS_FILESYSTEM
	dialogo.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	dialogo.use_native_dialog = true
	dialogo.filters = PackedStringArray(["*.zip,*.sng,*.chart,*.mid,*.ini,*.ogg,*.mp3,*.wav;Clone Hero"])
	dialogo.files_selected.connect(_al_soltar_archivos)
	dialogo.visibility_changed.connect(func() -> void: if not dialogo.visible: dialogo.queue_free())
	add_child(dialogo)
	dialogo.popup_centered_ratio(0.8)


func _al_soltar_archivos(rutas: PackedStringArray) -> void:
	if juego:
		return
	avisar("ABRIENDO", false, 60.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_al_importar(Biblioteca.importar_rutas(rutas))


func _al_importar(resultado: Dictionary) -> void:
	if resultado.guardadas.is_empty():
		avisar(resultado.error, true, 8.0)
		return
	canciones = Biblioteca.cargar()
	for i in canciones.size():
		if canciones[i].carpeta == resultado.guardadas[0]:
			elegida = i
	if juego == null:
		ver_canciones()
	var cuantas: int = resultado.guardadas.size()
	avisar(tr("ANADIDA") if cuantas == 1 else tr("ANADIDAS") % cuantas)


# --- Partida --------------------------------------------------------------

func empezar(demostracion: bool) -> void:
	if juego:
		return
	var cancion := canciones[elegida]
	avisar("CARGANDO", false, 60.0)
	juego = Juego.new()
	juego.cancion = cancion
	juego.pista = cancion.partitura.pista_de(instrumento, dificultad)
	juego.demostracion = demostracion
	juego.salir.connect(_cerrar_juego.bind(true))
	juego.repetir.connect(
		func() -> void:
			_cerrar_juego(false)
			empezar(demostracion)
	)
	juego.acabado.connect(_al_acabar)
	# Dos fotogramas para que el aviso se vea antes de que el audio ocupe el procesador.
	await get_tree().process_frame
	await get_tree().process_frame
	if not await juego.reproductor.cargar(cancion, instrumento):
		juego.reproductor.free()
		juego.marcador.free()
		juego.escenario.free()
		juego.free()
		juego = null
		avisar("ERROR_AUDIO", true, 8.0)
		return
	if _aviso:
		_aviso.queue_free()
		_aviso = null
	_pantalla.hide()
	get_tree().root.add_child(juego)


func _cerrar_juego(volver: bool) -> void:
	juego.queue_free()
	juego = null
	if volver:
		ver_canciones()


func _al_acabar(motor: Motor) -> void:
	var cancion := juego.cancion
	var pista := juego.pista
	var demostracion := juego.demostracion
	_cerrar_juego(false)
	if demostracion:
		ver_canciones()
		return
	ver_resultado(cancion, pista, motor)


func ver_resultado(cancion: Cancion, pista: Partitura.Pista, motor: Motor) -> void:
	var record := Ajustes.apuntar(cancion, pista, int(motor.puntos))
	var pagina := _pagina(560)
	var columna: VBoxContainer = pagina[1]
	columna.alignment = BoxContainer.ALIGNMENT_CENTER
	columna.size_flags_vertical = SIZE_EXPAND_FILL
	var titulo := Estilo.titulo(cancion.titulo)
	titulo.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	columna.add_child(titulo)
	columna.add_child(Estilo.etiqueta("%s · %s" % [tr(pista.instrumento), tr(pista.dificultad)], 17, Estilo.TENUE))
	var estrellas := FilaEstrellas.new()
	estrellas.cuantas = int(motor.estrellas())
	columna.add_child(estrellas)
	var puntos := Estilo.etiqueta(Estilo.miles(int(motor.puntos)), 60, Estilo.HUESO, 700)
	columna.add_child(puntos)
	if record:
		columna.add_child(Estilo.etiqueta("RECORD", 18, Estilo.ACENTO, 600))
	var total := pista.notas.size()
	var filas := [
		["ACIERTOS", "%d / %d (%d %%)" % [motor.aciertos, total, int(100.0 * motor.aciertos / total)]],
		["MEJOR_RACHA", str(motor.mejor_racha)],
		["DE_MAS", str(motor.de_mas)],
	]
	if not pista.frases.is_empty():
		filas.append(["FRASES", "%d / %d" % [motor.frases_hechas, pista.frases.size()]])
	for fila: Array in filas:
		var linea := HBoxContainer.new()
		var nombre := Estilo.etiqueta(fila[0], 18, Estilo.TENUE)
		nombre.size_flags_horizontal = SIZE_EXPAND_FILL
		linea.add_child(nombre)
		var valor := Estilo.etiqueta(fila[1], 18, Estilo.HUESO, 600)
		valor.autowrap_mode = TextServer.AUTOWRAP_OFF
		linea.add_child(valor)
		columna.add_child(linea)
	var otra := Estilo.boton("REPETIR", empezar.bind(false), true)
	columna.add_child(otra)
	columna.add_child(Estilo.boton("SALIR", ver_canciones))
	_cambiar(pagina[0], "Resultado")
	# Sin foco inmediato: así un rasgueo tardío no salta la pantalla.
	await get_tree().create_timer(1.0).timeout
	if is_instance_valid(otra) and not DisplayServer.is_touchscreen_available():
		otra.grab_focus()


# --- Ajustes --------------------------------------------------------------

func ver_ajustes() -> void:
	var pagina := _pagina(640)
	var columna: VBoxContainer = pagina[1]
	var cabecera := HBoxContainer.new()
	var titulo := Estilo.titulo("AJUSTES")
	titulo.size_flags_horizontal = SIZE_EXPAND_FILL
	cabecera.add_child(titulo)
	var volver := Estilo.boton("VOLVER", ver_canciones)
	cabecera.add_child(volver)
	columna.add_child(cabecera)

	# A la derecha, más rápido: se ve venir la nota durante menos tiempo.
	_deslizador(columna, "VELOCIDAD", 0.7, 2.5, 0.1, 3.2 - Ajustes.velocidad,
		func(v: float) -> String: return "%.1f s" % (3.2 - v),
		func(v: float) -> void: Ajustes.velocidad = 3.2 - v)
	_deslizador(columna, "CALIBRACION", -100, 400, 5, Ajustes.calibracion,
		func(v: float) -> String: return "%d ms" % v,
		func(v: float) -> void: Ajustes.calibracion = int(v))
	columna.add_child(Estilo.boton("CALIBRAR", _calibrar))
	var porcentaje := func(v: float) -> String: return "%d %%" % (v * 100)
	_deslizador(columna, "VOLUMEN", 0, 1, 0.05, Ajustes.volumen, porcentaje,
		func(v: float) -> void: Ajustes.volumen = v)
	_deslizador(columna, "EFECTOS", 0, 1, 0.05, Ajustes.efectos, porcentaje,
		func(v: float) -> void: Ajustes.efectos = v)
	var zurdo := CheckButton.new()
	zurdo.text = "ZURDO"
	zurdo.button_pressed = Ajustes.zurdo
	zurdo.toggled.connect(
		func(activo: bool) -> void:
			Ajustes.zurdo = activo
			Ajustes.guardar()
	)
	columna.add_child(zurdo)
	columna.add_child(Estilo.etiqueta("IDIOMA", 18))
	var nombres: Array[String] = ["Español", "English"]
	columna.add_child(_opciones(nombres, nombres[0 if Ajustes.idioma == "es" else 1],
		func(valor: String) -> void:
			Ajustes.idioma = "es" if valor == "Español" else "en"
			Ajustes.guardar()
			ver_ajustes()))

	columna.add_child(Estilo.etiqueta("CONTROLES", 24, Estilo.HUESO, 700))
	columna.add_child(Estilo.etiqueta("CONTROLES_AYUDA", 16, Estilo.TENUE))
	for accion in Ajustes.ACCIONES:
		var boton := Button.new()
		boton.custom_minimum_size.y = 46
		boton.alignment = HORIZONTAL_ALIGNMENT_LEFT
		boton.text = _texto_control(accion)
		boton.pressed.connect(
			func() -> void:
				var captura := Captura.new()
				boton.text = "%s:  %s" % [tr(accion), tr("PULSA")]
				captura.capturado.connect(
					func(codigo: String) -> void:
						Ajustes.asignar(accion, codigo)
						ver_ajustes.call_deferred()
				)
				boton.add_child(captura)
		)
		columna.add_child(boton)
	columna.add_child(Estilo.boton("RESTABLECER",
		func() -> void:
			Ajustes.restablecer()
			ver_ajustes()))
	var altura := 0
	if _pantalla and _pantalla.name == "Ajustes":
		altura = (_pantalla as ScrollContainer).scroll_vertical
	_cambiar(pagina[0], "Ajustes")
	if altura:
		await get_tree().process_frame
		await get_tree().process_frame
		if is_instance_valid(pagina[0]):
			pagina[0].scroll_vertical = altura


func _texto_control(accion: String) -> String:
	return "%s:  %s" % [tr(accion), " · ".join(Ajustes.controles[accion].map(Ajustes.nombre_control))]


func _deslizador(
	columna: Control, nombre: String, minimo: float, maximo: float, paso: float, valor: float,
	mostrar: Callable, al_cambiar: Callable
) -> void:
	var bloque := VBoxContainer.new()
	columna.add_child(bloque)
	var fila := HBoxContainer.new()
	bloque.add_child(fila)
	var etiqueta := Estilo.etiqueta(nombre)
	etiqueta.size_flags_horizontal = SIZE_EXPAND_FILL
	fila.add_child(etiqueta)
	var cifra := Estilo.etiqueta(mostrar.call(valor), 18, Estilo.ACENTO, 600)
	cifra.autowrap_mode = TextServer.AUTOWRAP_OFF
	fila.add_child(cifra)
	var barra := HSlider.new()
	barra.min_value = minimo
	barra.max_value = maximo
	barra.step = paso
	barra.value = valor
	barra.custom_minimum_size.y = 34
	barra.value_changed.connect(
		func(v: float) -> void:
			cifra.text = mostrar.call(v)
			al_cambiar.call(v)
			Ajustes.guardar()
	)
	bloque.add_child(barra)


func _calibrar() -> void:
	var calibrador := Calibrador.new()
	calibrador.acabado.connect(
		func(milisegundos: int, fiable: bool) -> void:
			if fiable:
				Ajustes.calibracion = clampi(milisegundos, -100, 400)
				Ajustes.guardar()
				avisar(tr("CALIBRAR_BIEN") % Ajustes.calibracion)
			else:
				avisar("CALIBRAR_MAL", true)
			ver_ajustes()
	)
	_cambiar(calibrador, "Calibrador")


## Espera la siguiente tecla, botón o eje y lo devuelve como código.
class Captura:
	extends Node
	signal capturado(codigo: String)
	var _desde := Time.get_ticks_msec()

	func _input(evento: InputEvent) -> void:
		if evento is InputEventJoypadMotion and absf(evento.axis_value) < 0.7:
			return
		if evento is InputEventJoypadMotion and Time.get_ticks_msec() - _desde < 300:
			return  # un eje que descansa en un extremo
		if evento is InputEventKey or evento is InputEventJoypadButton or evento is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
			if evento is InputEventJoypadMotion or evento.is_pressed() and not evento.is_echo():
				set_process_input(false)
				capturado.emit(Ajustes.codigo(evento))


class Logo:
	extends Control

	func _init() -> void:
		custom_minimum_size = Vector2(200, 84)

	func _draw() -> void:
		var letra := Estilo.fuente(700)
		draw_string(letra, Vector2(0, 40), "Trastea", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Estilo.HUESO)
		var ancho := letra.get_string_size("Trastea", HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
		for i in 5:
			var x := ancho * (i + 0.5) / 5
			draw_rect(Rect2(x - ancho * 0.085, 52, ancho * 0.17, 6), Escenario.COLORES[i])
		draw_string(Estilo.fuente(400), Vector2(0, 80), tr("LEMA"), HORIZONTAL_ALIGNMENT_LEFT, size.x, 15, Estilo.TENUE)


class FilaEstrellas:
	extends Control
	var cuantas := 0

	func _init() -> void:
		custom_minimum_size.y = 54

	func _draw() -> void:
		for i in 5:
			var color := Color("fde047") if cuantas >= 6 else Estilo.HUESO
			if i >= cuantas:
				color = Estilo.LINEA
			draw_colored_polygon(Estilo.puntas_estrella(Vector2(25 + i * 54, 27), 24), color)
