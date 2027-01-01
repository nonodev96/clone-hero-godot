class_name Ajustes
## Preferencias, controles y récords, guardados en user://ajustes.cfg.

const RUTA := "user://ajustes.cfg"
const ACCIONES: Array[String] = [
	"traste_1", "traste_2", "traste_3", "traste_4", "traste_5",
	"rasgueo_arriba", "rasgueo_abajo", "star_power", "palanca", "pausa",
]
## Cada control es un texto: «tecla:65», «boton:0» o «eje:3:+».
## Los botones son los de una guitarra de Xbox 360 tal y como la ve Godot.
const POR_DEFECTO := {
	"traste_1": ["tecla:65", "boton:0"], "traste_2": ["tecla:83", "boton:1"],
	"traste_3": ["tecla:74", "boton:3"], "traste_4": ["tecla:75", "boton:2"],
	"traste_5": ["tecla:76", "boton:9"],
	"rasgueo_arriba": ["tecla:4194320", "boton:11"], "rasgueo_abajo": ["tecla:4194322", "boton:12"],
	"star_power": ["tecla:32", "boton:4", "eje:3:+"], "palanca": ["tecla:4194325", "eje:2:+"],
	"pausa": ["tecla:4194305", "boton:6"],
}

static var velocidad := 1.5  # segundos que se ve venir cada nota
static var calibracion := 0  # milisegundos
static var volumen := 1.0
static var efectos := 1.0
static var zurdo := false
static var sin_rasgueo := false
static var idioma := ""
static var controles: Dictionary = POR_DEFECTO.duplicate(true)

static var _archivo := ConfigFile.new()


static func cargar() -> void:
	_archivo.load(RUTA)
	velocidad = clampf(_archivo.get_value("juego", "velocidad", velocidad), 0.6, 3.0)
	calibracion = clampi(_archivo.get_value("juego", "calibracion", calibracion), -300, 500)
	volumen = clampf(_archivo.get_value("juego", "volumen", volumen), 0.0, 1.0)
	efectos = clampf(_archivo.get_value("juego", "efectos", efectos), 0.0, 1.0)
	zurdo = _archivo.get_value("juego", "zurdo", zurdo)
	sin_rasgueo = _archivo.get_value("juego", "sin_rasgueo", DisplayServer.is_touchscreen_available())
	idioma = _archivo.get_value("juego", "idioma", "")
	for accion in ACCIONES:
		controles[accion] = _archivo.get_value("controles", accion, POR_DEFECTO[accion]).duplicate()
	if idioma == "":
		idioma = "es" if OS.get_locale_language() in ["es", "ca", "gl", "eu"] else "en"
	aplicar()


static func aplicar() -> void:
	TranslationServer.set_locale(idioma)
	_volumen_bus("Musica", volumen)
	_volumen_bus("Efectos", efectos * 0.7)


static func _volumen_bus(bus: String, valor: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), linear_to_db(maxf(valor, 0.0001)))


static func guardar() -> void:
	for clave: String in ["velocidad", "calibracion", "volumen", "efectos", "zurdo", "sin_rasgueo", "idioma"]:
		_archivo.set_value("juego", clave, (Ajustes as Script).get(clave))
	for accion in ACCIONES:
		_archivo.set_value("controles", accion, controles[accion])
	_archivo.save(RUTA)
	aplicar()


static func record(cancion: Cancion, pista: Partitura.Pista) -> int:
	return _archivo.get_value("records", _clave(cancion, pista), 0)


## Guarda los puntos si superan el récord. Devuelve si lo superan.
static func apuntar(cancion: Cancion, pista: Partitura.Pista, puntos: int) -> bool:
	if puntos <= record(cancion, pista):
		return false
	_archivo.set_value("records", _clave(cancion, pista), puntos)
	_archivo.save(RUTA)
	return true


static func _clave(cancion: Cancion, pista: Partitura.Pista) -> String:
	return "%s/%s/%s" % [cancion.carpeta.get_file(), pista.instrumento, pista.dificultad]


## Pasa un evento a texto, o "" si no sirve como control.
static func codigo(evento: InputEvent) -> String:
	if evento is InputEventKey:
		var tecla: int = evento.physical_keycode if evento.physical_keycode else evento.keycode
		return "tecla:%d" % tecla
	if evento is InputEventJoypadButton:
		return "boton:%d" % evento.button_index
	if evento is InputEventJoypadMotion:
		return "eje:%d:%s" % [evento.axis, "+" if evento.axis_value > 0 else "-"]
	return ""


static func accion_de(el_codigo: String) -> String:
	for accion in ACCIONES:
		if el_codigo in controles[accion]:
			return accion
	return ""


## Cambia la tecla o el botón de una acción, sin tocar los del otro dispositivo.
static func asignar(accion: String, el_codigo: String) -> void:
	for otra in ACCIONES:
		controles[otra].erase(el_codigo)
	var es_tecla := el_codigo.begins_with("tecla")
	controles[accion] = controles[accion].filter(
		func(c: String) -> bool: return c.begins_with("tecla") != es_tecla
	)
	controles[accion].append(el_codigo)
	guardar()


static func restablecer() -> void:
	controles = POR_DEFECTO.duplicate(true)
	guardar()


static func nombre_control(el_codigo: String) -> String:
	var partes := el_codigo.split(":")
	match partes[0]:
		"tecla":
			match partes[1].to_int():
				KEY_UP: return TranslationServer.translate("TECLA_ARRIBA")
				KEY_DOWN: return TranslationServer.translate("TECLA_ABAJO")
				KEY_SPACE: return TranslationServer.translate("TECLA_ESPACIO")
			var fisica := partes[1].to_int() as Key
			# En la web no se puede saber qué letra lleva la tecla: se dice la del teclado QWERTY.
			var tecla := KEY_NONE
			if not OS.has_feature("web"):
				tecla = DisplayServer.keyboard_get_keycode_from_physical(fisica)
			return OS.get_keycode_string(tecla if tecla else fisica)
		"boton":
			return TranslationServer.translate("BOTON") % partes[1].to_int()
		"eje":
			return TranslationServer.translate("EJE") % [partes[1].to_int(), partes[2]]
	return "—"


static func tecla_de(accion: String) -> String:
	for c: String in controles[accion]:
		if c.begins_with("tecla"):
			return nombre_control(c)
	return "—"
