class_name SngReader
## Opens the .sng container: a song folder in a single file.
## Specification: https://github.com/mdsitton/SngFileFormat


## Returns { lowercase name: data }, with "song.ini" rebuilt, or {} if it isn't valid.
static func read(data_bytes: PackedByteArray) -> Dictionary[String, PackedByteArray]:
	var files: Dictionary[String, PackedByteArray] = {}
	if data_bytes.size() < 42 or data_bytes.slice(0, 6).get_string_from_ascii() != "SNGPKG":
		return files
	var mask := data_bytes.slice(10, 26)
	var stream_data := StreamPeerBuffer.new()
	stream_data.data_array = data_bytes
	stream_data.seek(26)
	var metadata_end := stream_data.get_u64() + stream_data.get_position()
	if metadata_end < 0 or metadata_end + 16 > data_bytes.size():
		return files
	var ini := "[song]\n"
	for i in stream_data.get_u64():
		if stream_data.get_position() >= metadata_end:
			break
		var key := _draw_text(stream_data, stream_data.get_32())
		var value_text := _draw_text(stream_data, stream_data.get_32())
		ini += "%s = %s\n" % [key, value_text.replace("\n", " ")]
	stream_data.seek(metadata_end)
	var index_end := stream_data.get_u64() + stream_data.get_position()
	for i in stream_data.get_u64():
		if stream_data.get_position() >= mini(index_end, data_bytes.size()):
			break
		var entry_name := _draw_text(stream_data, stream_data.get_u8()).get_file().to_lower()
		var length_value := stream_data.get_u64()
		var start_at := stream_data.get_u64()
		if start_at < 0 or length_value < 0 or start_at + length_value > data_bytes.size():
			return {}
		files[entry_name] = _unmask(data_bytes.slice(start_at, start_at + length_value), mask)
	files["song.ini"] = ini.to_utf8_buffer()
	return files


static func _draw_text(stream_data: StreamPeerBuffer, length_value: int) -> String:
	if length_value <= 0 or length_value > stream_data.get_available_bytes():
		return ""
	return (stream_data.get_data(length_value)[1] as PackedByteArray).get_string_from_utf8()


## The mask repeats every 256 bytes, so it is applied 8 bytes at a time for speed.
static func _unmask(data_bytes: PackedByteArray, mask: PackedByteArray) -> PackedByteArray:
	var key := PackedByteArray()
	for i in 256:
		key.append(mask[i % 16] ^ i)
	var keys_block := key.to_int64_array()
	var length_value := data_bytes.size()
	data_bytes.resize((length_value + 7) / 8 * 8)
	var blocks := data_bytes.to_int64_array()
	for i in blocks.size():
		blocks[i] ^= keys_block[i & 31]
	var clean := blocks.to_byte_array()
	clean.resize(length_value)
	return clean
