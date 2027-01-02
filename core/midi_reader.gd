class_name MidiReader
## Reads notes.mid files with Clone Hero and Rock Band five-fret tracks.

const INSTRUMENTS := {
	"PART GUITAR": "Guitar", "T1 GEMS": "Guitar", "PART GUITAR COOP": "Co-op",
	"PART BASS": "Bass", "PART RHYTHM": "Rhythm", "PART KEYS": "Keys",
}
const BASE := {"Easy": 60, "Medium": 72, "Hard": 84, "Expert": 96}


static func read(data_bytes: PackedByteArray, ini: Dictionary[String, String] = {}) -> Chart:
	if data_bytes.size() < 14 or data_bytes.slice(0, 4).get_string_from_ascii() != "MThd":
		return null
	var stream_data := StreamPeerBuffer.new()
	stream_data.big_endian = true
	stream_data.data_array = data_bytes
	stream_data.seek(4)
	var header_length := stream_data.get_u32()
	stream_data.get_u16()
	stream_data.get_u16()
	var division := stream_data.get_u16()
	if division & 0x8000 or division == 0:
		return null  # SMPTE time: not used in these games
	stream_data.seek(8 + header_length)

	var chart := Chart.new()
	chart.resolution = division
	var tempos := []
	var measures: Array[Vector3i] = []
	var tracks := []
	while stream_data.get_position() + 8 <= data_bytes.size():
		var mark := stream_data.get_data(4)[1] as PackedByteArray
		var length_value := stream_data.get_u32()
		var end := mini(stream_data.get_position() + length_value, data_bytes.size())
		if mark.get_string_from_ascii() == "MTrk":
			tracks.append(_read_track(stream_data, end, tempos, measures))
		stream_data.seek(end)
	chart.set_tempos(tempos)
	chart.set_measures(measures)

	var threshold := int(division / 3.0) + 1
	if ini.get("hopo_frequency", "").is_valid_int():
		threshold = ini["hopo_frequency"].to_int()
	elif ini.get("eighthnote_hopo", "").to_lower() in ["1", "true"]:
		threshold = int(division / 2.0) + 1
	var cutoff := int(division / 3.0) + 1
	if ini.get("sustain_cutoff_threshold", "").is_valid_int():
		cutoff = ini["sustain_cutoff_threshold"].to_int()
	var star_power_note: int = ini.get("star_power_note", ini.get("multiplier_note", "")).to_int()

	for track: Dictionary in tracks:
		if track.entry_name == "EVENTS":
			chart.set_sections(track.texts)
		var instrument: String = INSTRUMENTS.get(track.entry_name, "")
		if instrument != "" and not chart.instruments().has(instrument):
			_convert(chart, instrument, track, threshold, cutoff, star_power_note)
	return chart


static func _variable(stream_data: StreamPeerBuffer) -> int:
	var value_text := 0
	for i in 4:
		var byte := stream_data.get_u8()
		value_text = value_text << 7 | byte & 0x7F
		if byte & 0x80 == 0:
			break
	return value_text


## Returns { name, notes: { number: [[start, end], …] }, open_spans, tap, note_based_opens }.
static func _read_track(
	stream_data: StreamPeerBuffer, end: int, tempos: Array, measures: Array[Vector3i]
) -> Dictionary:
	var track := {"entry_name": "", "notes": {}, "open_spans": {}, "tap": {}, "note_based_opens": false, "texts": []}
	var open_notes := {}
	var open_sysex := {}
	var tick := 0
	var state := 0
	while stream_data.get_position() < end:
		tick += _variable(stream_data)
		var byte := stream_data.get_u8()
		if byte < 0x80:
			stream_data.seek(stream_data.get_position() - 1)  # running status: the previous one is repeated
		else:
			state = byte
		if state == 0xFF:
			var kind := stream_data.get_u8()
			var length_value := _variable(stream_data)
			var data_bytes := PackedByteArray() if length_value == 0 else stream_data.get_data(length_value)[1] as PackedByteArray
			if kind == 0x51 and data_bytes.size() >= 3:
				tempos.append([tick, float(data_bytes[0] << 16 | data_bytes[1] << 8 | data_bytes[2])])
			elif kind == 0x58 and data_bytes.size() >= 2 and data_bytes[0] > 0:
				measures.append(Vector3i(tick, data_bytes[0], 1 << mini(data_bytes[1], 6)))
			elif kind == 0x03 and track.entry_name == "":
				track.entry_name = data_bytes.get_string_from_ascii().strip_edges()
			elif kind == 0x01 and data_bytes.get_string_from_ascii().contains("ENHANCED_OPENS"):
				track.note_based_opens = true
			elif kind == 0x01:
				track.texts.append([tick, ChartReader.text_value(data_bytes)])
			elif kind == 0x2F:
				break
			state = 0
		elif state == 0xF0 or state == 0xF7:
			var length_value := _variable(stream_data)
			var data_bytes := PackedByteArray() if length_value == 0 else stream_data.get_data(length_value)[1] as PackedByteArray
			# "PS", 0, 0, difficulty (255 = all), type (1 = open, 4 = tap), 1 or 0.
			if data_bytes.size() >= 7 and data_bytes[0] == 0x50 and data_bytes[1] == 0x53 and data_bytes[2] == 0:
				_sysex(track, open_sysex, tick, data_bytes[4], data_bytes[5], data_bytes[6] == 1)
			state = 0
		else:
			var command := state & 0xF0
			var a := stream_data.get_u8()
			var b := 0 if command == 0xC0 or command == 0xD0 else stream_data.get_u8()
			if command == 0x90 and b > 0:
				if not open_notes.has(a):
					open_notes[a] = tick
			elif (command == 0x80 or command == 0x90) and open_notes.has(a):
				track.notes.get_or_add(a, []).append([open_notes[a], tick])
				open_notes.erase(a)
	return track


static func _sysex(
	track: Dictionary, open_marks: Dictionary, tick: int, difficulty: int, kind: int, starts: bool
) -> void:
	if kind != 1 and kind != 4:
		return
	var target: Dictionary = track.open_spans if kind == 1 else track.tap
	for i in 4:
		if difficulty != 0xFF and difficulty != i:
			continue
		var key := kind * 10 + i
		if starts:
			open_marks[key] = tick
		elif open_marks.has(key):
			target.get_or_add(i, []).append([open_marks[key], tick])
			open_marks.erase(key)


static func _inside(spans: Array, tick: int) -> bool:
	for span: Array in spans:
		if tick >= span[0] and (tick < span[1] or tick == span[0]):
			return true
	return false


static func _convert(
	chart: Chart, instrument: String, track: Dictionary, threshold: int, cutoff: int,
	star_power_note: int
) -> void:
	var notes: Dictionary = track.notes
	if star_power_note != 103 and star_power_note != 116:
		star_power_note = 116 if notes.has(116) else 103
	for i in 4:
		var difficulty := Chart.DIFFICULTIES[i]
		var base: int = BASE[difficulty]
		var phrases: Array[Vector2i] = []
		for span: Array in notes.get(star_power_note, []):
			phrases.append(Vector2i(span[0], span[1] - span[0]))
		var raw_notes := []
		var open_spans: Array = track.open_spans.get(i, [])
		for lane in range(-1, 5):
			if lane == -1 and not track.note_based_opens:
				continue
			for span: Array in notes.get(base + lane, []):
				var length_value: int = span[1] - span[0]
				var target := 5 if lane == -1 or _inside(open_spans, span[0]) else lane
				raw_notes.append([span[0], target, 0 if length_value < cutoff else length_value])
		var hopos: Array = notes.get(base + 5, [])
		var forced_strums: Array = notes.get(base + 6, [])
		var taps: Array = notes.get(104, []) + track.tap.get(i, [])
		chart.add_track(
			instrument, difficulty, raw_notes, phrases, threshold, {},
			func(tick: int) -> bool: return _inside(forced_strums, tick),
			func(tick: int) -> bool: return _inside(hopos, tick),
			func(tick: int) -> bool: return _inside(taps, tick), true
		)
