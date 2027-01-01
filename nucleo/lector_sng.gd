class_name LectorSng
## Abre el contenedor .sng: una carpeta de canción en un solo archivo.
## Especificación: https://github.com/mdsitton/SngFileFormat


## Devuelve { nombre en minúsculas: datos }, con «song.ini» rehecho, o {} si no es válido.
static func leer(datos: PackedByteArray) -> Dictionary[String, PackedByteArray]:
	var archivos: Dictionary[String, PackedByteArray] = {}
	if datos.size() < 42 or datos.slice(0, 6).get_string_from_ascii() != "SNGPKG":
		return archivos
	var mascara := datos.slice(10, 26)
	var flujo := StreamPeerBuffer.new()
	flujo.data_array = datos
	flujo.seek(26)
	var fin_metadatos := flujo.get_u64() + flujo.get_position()
	if fin_metadatos < 0 or fin_metadatos + 16 > datos.size():
		return archivos
	var ini := "[song]\n"
	for i in flujo.get_u64():
		if flujo.get_position() >= fin_metadatos:
			break
		var clave := _texto(flujo, flujo.get_32())
		var valor := _texto(flujo, flujo.get_32())
		ini += "%s = %s\n" % [clave, valor.replace("\n", " ")]
	flujo.seek(fin_metadatos)
	var fin_indice := flujo.get_u64() + flujo.get_position()
	for i in flujo.get_u64():
		if flujo.get_position() >= mini(fin_indice, datos.size()):
			break
		var nombre := _texto(flujo, flujo.get_u8()).get_file().to_lower()
		var largo := flujo.get_u64()
		var inicio := flujo.get_u64()
		if inicio < 0 or largo < 0 or inicio + largo > datos.size():
			return {}
		archivos[nombre] = _desenmascarar(datos.slice(inicio, inicio + largo), mascara)
	archivos["song.ini"] = ini.to_utf8_buffer()
	return archivos


static func _texto(flujo: StreamPeerBuffer, largo: int) -> String:
	if largo <= 0 or largo > flujo.get_available_bytes():
		return ""
	return (flujo.get_data(largo)[1] as PackedByteArray).get_string_from_utf8()


## La máscara se repite cada 256 bytes, así que se aplica de 8 en 8 para ir rápido.
static func _desenmascarar(datos: PackedByteArray, mascara: PackedByteArray) -> PackedByteArray:
	var clave := PackedByteArray()
	for i in 256:
		clave.append(mascara[i % 16] ^ i)
	var claves := clave.to_int64_array()
	var largo := datos.size()
	datos.resize((largo + 7) / 8 * 8)
	var bloques := datos.to_int64_array()
	for i in bloques.size():
		bloques[i] ^= claves[i & 31]
	var limpio := bloques.to_byte_array()
	limpio.resize(largo)
	return limpio
