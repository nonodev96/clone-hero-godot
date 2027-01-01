class_name Biblioteca
## Canciones incluidas y las que abre el usuario, que se guardan en user://canciones.
## En la web, user:// es el almacenamiento del navegador: nada sale del dispositivo.

const PROPIAS := "user://canciones"
const INCLUIDAS := {
	"res://canciones/primer-ensayo": ["notes.chart", "song.ini", "song.ogg", "guitar.ogg"],
	"res://canciones/turbina": ["notes.chart", "song.ini", "song.ogg", "guitar.ogg"],
}


static func cargar() -> Array[Cancion]:
	var lista: Array[Cancion] = []
	for carpeta: String in INCLUIDAS:
		lista.append(Cancion.abrir(carpeta, PackedStringArray(INCLUIDAS[carpeta])))
	DirAccess.make_dir_recursive_absolute(PROPIAS)
	for nombre in DirAccess.get_directories_at(PROPIAS):
		var carpeta := PROPIAS.path_join(nombre)
		var cancion := Cancion.abrir(carpeta, DirAccess.get_files_at(carpeta))
		cancion.propia = true
		if cancion.error == "":
			lista.append(cancion)
	return lista


## Lee rutas del disco (archivos, carpetas, .zip o .sng) y guarda sus canciones.
static func importar_rutas(rutas: PackedStringArray) -> Dictionary:
	var archivos: Dictionary[String, PackedByteArray] = {}
	for ruta in rutas:
		_leer_ruta(ruta, ruta.get_file(), archivos)
	return importar(archivos)


static func _leer_ruta(
	ruta: String, nombre: String, archivos: Dictionary[String, PackedByteArray]
) -> void:
	if DirAccess.dir_exists_absolute(ruta):
		for hijo in DirAccess.get_files_at(ruta):
			_leer_ruta(ruta.path_join(hijo), nombre.path_join(hijo), archivos)
		for hija in DirAccess.get_directories_at(ruta):
			_leer_ruta(ruta.path_join(hija), nombre.path_join(hija), archivos)
	elif _interesa(nombre):
		archivos[nombre] = FileAccess.get_file_as_bytes(ruta)


static func _interesa(nombre: String) -> bool:
	return nombre.get_extension().to_lower() in ["chart", "mid", "ini", "zip", "sng"] + Cancion.AUDIO


## Guarda las canciones que haya en «archivos» (ruta relativa -> datos).
## Devuelve { guardadas: carpetas, error: clave del texto o "" }.
static func importar(archivos: Dictionary[String, PackedByteArray]) -> Dictionary:
	var grupos: Dictionary[String, Dictionary] = {}
	for nombre in archivos:
		match nombre.get_extension().to_lower():
			"zip": _abrir_zip(nombre, archivos[nombre], grupos)
			"sng": grupos[nombre] = LectorSng.leer(archivos[nombre])
			_: _apuntar(grupos, nombre, archivos[nombre])
	var resultado := {"guardadas": [], "error": ""}
	for grupo in grupos:
		var contenido := grupos[grupo]
		var nombres := PackedStringArray(contenido.keys())
		if Cancion.elegir_notas(nombres) == "":
			continue
		# La carpeta sale de las notas: abrir dos veces la misma canción no la duplica.
		var notas: PackedByteArray = contenido[Cancion.elegir_notas(nombres)]
		var resumen := HashingContext.new()
		resumen.start(HashingContext.HASH_SHA256)
		if not notas.is_empty():
			resumen.update(notas)
		var carpeta := PROPIAS.path_join(resumen.finish().hex_encode().left(16))
		DirAccess.make_dir_recursive_absolute(carpeta)
		for nombre in nombres:
			var archivo := FileAccess.open(carpeta.path_join(nombre), FileAccess.WRITE)
			if archivo == null or not archivo.store_buffer(contenido[nombre]):
				resultado.error = "ERROR_GUARDAR"
				break
			archivo.close()
		if resultado.error == "":
			var cancion := Cancion.abrir(carpeta, DirAccess.get_files_at(carpeta))
			resultado.error = cancion.error
		if resultado.error != "":
			borrar(carpeta)
		else:
			resultado.guardadas.append(carpeta)
	if resultado.guardadas.is_empty() and resultado.error == "":
		resultado.error = "ERROR_SIN_NOTAS"
	return resultado


static func _apuntar(
	grupos: Dictionary[String, Dictionary], ruta: String, datos: PackedByteArray
) -> void:
	var nombre := ruta.get_file().to_lower()
	if nombre.get_extension() in ["zip", "sng"] or not _interesa(nombre):
		return
	grupos.get_or_add(ruta.get_base_dir(), {})[nombre] = datos


static func _abrir_zip(
	nombre: String, datos: PackedByteArray, grupos: Dictionary[String, Dictionary]
) -> void:
	var temporal := "user://importar.zip"
	var archivo := FileAccess.open(temporal, FileAccess.WRITE)
	if archivo == null:
		return
	archivo.store_buffer(datos)
	archivo.close()
	var zip := ZIPReader.new()
	if zip.open(temporal) == OK:
		for ruta in zip.get_files():
			if ruta.ends_with("/") or not _interesa(ruta):
				continue
			if ruta.get_extension().to_lower() == "sng":
				grupos[nombre + "/" + ruta] = LectorSng.leer(zip.read_file(ruta))
			else:
				_apuntar(grupos, nombre + "/" + ruta, zip.read_file(ruta))
		zip.close()
	DirAccess.remove_absolute(temporal)


static func borrar(carpeta: String) -> void:
	if not carpeta.begins_with(PROPIAS + "/"):
		return
	for nombre in DirAccess.get_files_at(carpeta):
		DirAccess.remove_absolute(carpeta.path_join(nombre))
	DirAccess.remove_absolute(carpeta)
