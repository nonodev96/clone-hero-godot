class_name ChartReader
## Reads .chart files. Format:
## https://thenathannator.github.io/GuitarGame_ChartFormats/

const INSTRUMENTS := {
	"Single": "Guitar", "DoubleGuitar": "Co-op", "DoubleBass": "Bass",
	"DoubleRhythm": "Rhythm", "Keyboard": "Keys",
}


static func text_value(data_bytes: PackedByteArray) -> String:
	if data_bytes.size() >= 2 and (data_bytes[0] == 0xFF and data_bytes[1] == 0xFE or data_bytes[0] == 0xFE and data_bytes[1] == 0xFF):
		return data_bytes.get_string_from_utf16()
	if is_utf8(data_bytes):
		return data_bytes.get_string_from_utf8().trim_prefix("\uFEFF")
	# Old files usually come in Latin-1.
	return data_bytes.get_string_from_ascii() if data_bytes.is_empty() else _latin1(data_bytes)


static func is_utf8(data_bytes: PackedByteArray) -> bool:
	var pending_bytes := 0
	for byte in data_bytes:
		if pending_bytes > 0:
			if byte & 0xC0 != 0x80:
				return false
			pending_bytes -= 1
		elif byte >= 0xF0 and byte < 0xF8:
			pending_bytes = 3
		elif byte >= 0xE0 and byte < 0xF0:
			pending_bytes = 2
		elif byte >= 0xC2 and byte < 0xE0:
			pending_bytes = 1
		elif byte >= 0x80:
			return false
	return pending_bytes == 0


static func _latin1(data_bytes: PackedByteArray) -> String:
	var width := PackedByteArray()
	width.resize(data_bytes.size() * 2)
	for i in data_bytes.size():
		width[i * 2] = data_bytes[i]
	return width.get_string_from_utf16()


static func read(data_bytes: PackedByteArray) -> Chart:
	var sections: Dictionary[String, PackedStringArray] = {}
	var current := ""
	for line in text_value(data_bytes).split("\n"):
		line = line.strip_edges()
		if line.begins_with("[") and line.ends_with("]"):
			current = line.substr(1, line.length() - 2)
			sections[current] = PackedStringArray()
		elif current != "" and line.contains("="):
			sections[current].append(line)
	if sections.is_empty():
		return null

	var chart := Chart.new()
	for line: String in sections.get("Song", PackedStringArray()):
		var key := line.get_slice("=", 0).strip_edges().to_lower()
		var value_text := line.substr(line.find("=") + 1).strip_edges()
		if value_text.length() >= 2 and value_text.begins_with("\"") and value_text.ends_with("\""):
			value_text = value_text.substr(1, value_text.length() - 2)
		if key == "year":
			value_text = value_text.trim_prefix(",").strip_edges()
		chart.metadata[key] = value_text
	chart.resolution = maxi(chart.field("Resolution", "192").to_int(), 1)
	chart.offset_seconds = chart.field("Offset", "0").to_float()

	var tempos := []
	var measures: Array[Vector3i] = []
	for line: String in sections.get("SyncTrack", PackedStringArray()):
		var event := _event(line)
		if event.size() < 3:
			continue
		if event[1] == "B" and event[2].to_int() > 0:
			tempos.append([event[0].to_int(), 60000000000.0 / event[2].to_int()])
		elif event[1] == "TS" and event[2].to_int() > 0:
			var exponent := clampi(event[3].to_int(), 0, 6) if event.size() > 3 else 2
			measures.append(Vector3i(event[0].to_int(), event[2].to_int(), 1 << exponent))
	chart.set_tempos(tempos)
	chart.set_measures(measures)

	var named := []
	for line: String in sections.get("Events", PackedStringArray()):
		var text := line.substr(line.find("=") + 1).strip_edges()
		if text.begins_with("E "):
			named.append([line.to_int(), text.substr(2).strip_edges().trim_prefix("\"").trim_suffix("\"")])
	chart.set_sections(named)

	var threshold := int(65.0 / 192.0 * chart.resolution)
	var never := func(_tick: int) -> bool: return false
	for suffix: String in INSTRUMENTS:
		for difficulty in Chart.DIFFICULTIES:
			if not sections.has(difficulty + suffix):
				continue
			var raw_notes := []
			var phrases: Array[Vector2i] = []
			var flipped := {}
			var taps := {}
			for line in sections[difficulty + suffix]:
				var event := _event(line)
				if event.size() < 4:
					continue
				var tick := event[0].to_int()
				var value_text := event[2].to_int()
				var length_value := maxi(event[3].to_int(), 0)
				if event[1] == "N":
					match value_text:
						0, 1, 2, 3, 4: raw_notes.append([tick, value_text, length_value])
						5: flipped[tick] = true
						6: taps[tick] = true
						7: raw_notes.append([tick, 5, length_value])
				elif event[1] == "S" and value_text == 2:
					phrases.append(Vector2i(tick, length_value))
			chart.add_track(
				INSTRUMENTS[suffix], difficulty, raw_notes, phrases, threshold, flipped,
				never, never, func(tick: int) -> bool: return taps.has(tick), false
			)
	return chart


## "768 = N 0 192" becomes ["768", "N", "0", "192"].
static func _event(line: String) -> PackedStringArray:
	return line.replace("=", " ").replace("\t", " ").split(" ", false)
