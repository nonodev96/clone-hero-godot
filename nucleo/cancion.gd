class_name Cancion
extends RefCounted
## Una carpeta de canción en formato de Clone Hero: notas, song.ini y audio.

const AUDIO: Array[String] = ["ogg", "mp3", "wav", "opus"]
## Pistas de audio reconocidas y el instrumento que suena en cada una.
const PISTAS := {
	"song": "", "guitar": "Guitar", "rhythm": "Rhythm", "bass": "Bass", "keys": "Keys",
	"vocals": "", "vocals_1": "", "vocals_2": "", "drums": "", "drums_1": "", "drums_2": "",
	"drums_3": "", "drums_4": "", "crowd": "",
}
const CLAVES_CHART := {
	"musicstream": "", "guitarstream": "Guitar", "rhythmstream": "Rhythm",
	"bassstream": "Bass", "keysstream": "Keys", "drumstream": "", "drum2stream": "",
	"drum3stream": "", "drum4stream": "", "vocalstream": "", "crowdstream": "",
}

var carpeta := ""
var propia := false  # la ha abierto el usuario
var titulo := ""
var artista := ""
var autor := ""
var retraso := 0.0  # segundos que tarda en entrar el audio
var duracion := 0.0
var partitura: Partitura
## Ruta del archivo de audio -> instrumento que lleva, o "" si es acompañamiento.
var audios: Dictionary[String, String] = {}
var error := ""


static func leer_ini(texto: String) -> Dictionary[String, String]:
	var datos: Dictionary[String, String] = {}
	for linea in texto.split("\n"):
		linea = linea.strip_edges()
		var igual := linea.find("=")
		if igual > 0 and not linea.begins_with(";") and not linea.begins_with("["):
			datos[linea.substr(0, igual).strip_edges().to_lower()] = linea.substr(igual + 1).strip_edges()
	return datos


## Quita las etiquetas de color que Clone Hero admite en los textos.
static func sin_etiquetas(texto: String) -> String:
	var etiquetas := RegEx.create_from_string("<[^>]*>")
	return etiquetas.sub(texto, "", true).strip_edges()


static func abrir(la_carpeta: String, nombres: PackedStringArray) -> Cancion:
	var cancion := Cancion.new()
	cancion.carpeta = la_carpeta
	var ini: Dictionary[String, String] = {}
	if nombres.has("song.ini"):
		ini = leer_ini(LectorChart.texto(FileAccess.get_file_as_bytes(la_carpeta.path_join("song.ini"))))
	var archivo_notas := elegir_notas(nombres)
	if archivo_notas == "":
		cancion.error = "ERROR_SIN_NOTAS"
		return cancion
	var datos := FileAccess.get_file_as_bytes(la_carpeta.path_join(archivo_notas))
	if archivo_notas.get_extension() == "chart":
		cancion.partitura = LectorChart.leer(datos)
	else:
		cancion.partitura = LectorMidi.leer(datos, ini)
	if cancion.partitura == null or cancion.partitura.pistas.is_empty():
		cancion.error = "ERROR_SIN_GUITARRA"
		return cancion

	var p := cancion.partitura
	cancion.titulo = sin_etiquetas(ini.get("name", p.dato("name")))
	if cancion.titulo == "":
		cancion.titulo = la_carpeta.get_file()
	cancion.artista = sin_etiquetas(ini.get("artist", p.dato("artist")))
	cancion.autor = sin_etiquetas(ini.get("charter", ini.get("frets", p.dato("charter"))))
	cancion.retraso = ini["delay"].to_float() / 1000.0 if ini.has("delay") else p.desfase
	for pista in p.pistas:
		var ultima: Partitura.Nota = pista.notas.back()
		cancion.duracion = maxf(
			cancion.duracion, p.tick_a_segundos(ultima.tick + ultima.largo_maximo())
		)

	for clave: String in CLAVES_CHART:
		var nombre := p.dato(clave).replace("\\", "/").get_file().to_lower()
		if nombre != "" and nombres.has(nombre) and nombre.get_extension() in AUDIO:
			cancion.audios[la_carpeta.path_join(nombre)] = CLAVES_CHART[clave]
	for nombre in nombres:
		var ruta := la_carpeta.path_join(nombre)
		if nombre.get_extension() in AUDIO and PISTAS.has(nombre.get_basename()):
			if not cancion.audios.has(ruta):
				cancion.audios[ruta] = PISTAS[nombre.get_basename()]
	if cancion.audios.is_empty():
		# Sin nombres conocidos, se usa el audio que haya si solo hay uno.
		var sueltos := Array(nombres).filter(
			func(n: String) -> bool: return n.get_extension() in AUDIO and n != "preview.ogg"
		)
		if sueltos.size() == 1:
			cancion.audios[la_carpeta.path_join(sueltos[0])] = ""
	if cancion.audios.is_empty():
		cancion.error = "ERROR_SIN_AUDIO"
	return cancion


static func elegir_notas(nombres: PackedStringArray) -> String:
	for nombre in ["notes.chart", "notes.mid"]:
		if nombres.has(nombre):
			return nombre
	for nombre in nombres:
		if nombre.get_extension() in ["chart", "mid"]:
			return nombre
	return ""
