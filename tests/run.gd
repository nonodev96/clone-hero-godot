extends SceneTree
## Tests for the readers and the engine, without a screen:
##   godot --headless --path . --script tests/run.gd

var _failures := 0
var _total := 0


func _init() -> void:
	for method in get_method_list():
		if method.name.begins_with("test_"):
			var failures_before := _failures
			var checks_before := _total
			call(method.name)
			if _total == checks_before:
				_failures += 1  # an error stopped it before it checked anything
			print("%s %s" % ["✓" if failures_before == _failures else "✗", method.name.trim_prefix("test_")])
	print("%d checks, %d failures" % [_total, _failures])
	quit(1 if _failures else 0)


func equals(real: Variant, expected: Variant, what := "") -> void:
	_total += 1
	var correct: bool = absf(real - expected) < 0.0001 if real is float else real == expected
	if not correct:
		_failures += 1
		printerr("  %s: expected %s but got %s" % [what, expected, real])


func chart(notes: String, sync := "0 = TS 4\n0 = B 120000") -> Chart:
	return ChartReader.read((
		"[Song]\n{\nName = \"Prueba = 1\"\nResolution = 192\nOffset = 0.5\n}\n"
		+ "[SyncTrack]\n{\n%s\n}\n[ExpertSingle]\n{\n%s\n}\n" % [sync, notes]
	).to_utf8_buffer())


func engine(notes: String) -> RhythmEngine:
	var p := chart(notes)
	return RhythmEngine.new(p, p.tracks[0])


func test_chart_metadata_and_tempo() -> void:
	var p := chart("0 = N 0 0", "0 = TS 3\n0 = B 120000\n384 = B 60000\n576 = TS 6 3")
	equals(p.field("Name"), "Prueba = 1", "entry_name")
	equals(p.offset_seconds, 0.5, "offset")
	equals(p.tick_to_seconds(384), 1.0, "before the change")
	equals(p.tick_to_seconds(576), 2.0, "after the change")
	equals(p.seconds_to_tick(2.0), 576.0, "back to ticks")
	equals(p.ticks_per_measure(0), 576.0, "3/4 measure")
	equals(p.ticks_per_measure(600), 576.0, "6/8 measure")
	var lines := p.beat_lines(2.6)
	equals(lines[3], [p.tick_to_seconds(576), true], "6/8 starts a measure")
	equals(lines[4][1], false, "second beat")


func test_chart_encodings() -> void:
	var text_value := "[Song]\n{\nName = \"Añil\"\n}\n[ExpertSingle]\n{\n0 = N 0 0\n}\n"
	var latin := PackedByteArray()
	for letter in text_value:
		latin.append(letter.unicode_at(0))
	equals(ChartReader.read(latin).field("Name"), "Añil", "Latin-1")
	equals(ChartReader.read(("\uFEFF" + text_value).to_utf8_buffer()).field("Name"), "Añil", "UTF-8 with BOM")
	equals(ChartReader.read(("\uFEFF" + text_value).to_utf16_buffer()).field("Name"), "Añil", "UTF-16")


func test_chart_note_kinds() -> void:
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
	var kinds := p.tracks[0].notes.map(func(n: Chart.Note) -> int: return n.kind)
	var R := Chart.Kind.STRUM
	var H := Chart.Kind.HOPO
	# Repeated, chord, flipped to strum, far (66 ticks), forced to HOPO, tap, open.
	equals(kinds, [R, H, R, R, R, R, H, Chart.Kind.TAP, H], "kinds")
	equals(p.tracks[0].notes[8].frets, Chart.OPEN, "open")
	equals(p.tracks[0].notes[8].lengths[5], 96, "open length")


func test_strummed_hit() -> void:
	var m := engine("192 = N 0 0\n384 = N 1 0\n384 = N 2 0")
	m.press(0, 0.3)
	m.strum(0.46)
	equals(m.hits, 1, "within the window")
	m.press(1, 0.9)
	m.strum(1.0)
	equals(m.hits, 1, "half the chord is missing")
	m.release(0, 1.01)
	m.press(2, 1.03)
	equals(m.hits, 2, "chord completed just after")
	equals(m.score, 150.0, "50 per note")
	equals(m.overstrums, 0, "no overstrums")


func test_hit_offset() -> void:
	var m := engine("192 = N 0 0\n384 = N 0 0")
	var offsets: Array[float] = []
	m.note_hit.connect(func(_i: int, offset: float) -> void: offsets.append(offset))
	m.press(0, 0.3)
	m.strum(0.47)
	m.strum(1.05)
	equals(offsets.size(), 2, "two hits")
	equals(offsets[0], -0.03, "early")
	equals(offsets[1], 0.05, "late")


func test_miss_and_overstrum() -> void:
	var m := engine("192 = N 0 0\n768 = N 0 0")
	m.advance(0.56)
	equals(m.states[0], RhythmEngine.State.PENDING, "still in time")
	m.advance(0.58)
	equals(m.states[0], RhythmEngine.State.MISSED, "late")
	m.strum(1.0)
	m.advance(1.1)
	equals(m.overstrums, 1, "there was no note")
	m.press(1, 1.9)
	m.strum(2.0)
	m.advance(2.1)
	equals(m.hits, 0, "wrong fret")


func test_hopo_needs_streak_but_tap_does_not() -> void:
	var m := engine("192 = N 0 0\n240 = N 1 0\n288 = N 0 0")
	m.press(0, 0.4)
	m.strum(0.5)
	m.press(1, 0.62)
	equals(m.hits, 2, "hammer-on")
	m.strum(0.64)
	m.advance(0.68)
	equals(m.overstrums, 0, "strumming a HOPO is forgiven")
	m.release(1, 0.75)
	equals(m.hits, 3, "pull-off with green held")
	m = engine("192 = N 0 0\n240 = N 1 0\n288 = N 2 0\n288 = N 6 0")
	m.advance(0.58)
	m.press(1, 0.62)
	equals(m.hits, 0, "without a streak the HOPO needs a strum")
	m.release(1, 0.7)
	m.press(2, 0.75)
	equals(m.hits, 1, "a tap needs no streak")


func test_hopo_fretted_early() -> void:
	var m := engine("192 = N 0 0\n240 = N 1 0")
	m.press(0, 0.4)
	m.strum(0.44)
	m.press(1, 0.5)
	equals(m.hits, 1, "not yet")
	m.advance(0.57)
	equals(m.hits, 2, "enters the window already fretted")


func test_multiplier() -> void:
	var notes := ""
	for i in 31:
		notes += "%d = N 0 0\n" % (192 * (i + 1))
	var m := engine(notes)
	m.press(0, 0.1)
	for i in 31:
		m.strum(0.5 * (i + 1))
	equals(m.streak, 31, "streak")
	equals(m.multiplier(), 4, "x4")
	# 9 notes at x1, 10 at x2, 10 at x3 and 2 at x4.
	equals(m.score, 50.0 * (9 + 20 + 30 + 8), "score")
	equals(m.stars() > 4.0, true, "average above x2")


func test_sustain() -> void:
	var m := engine("192 = N 0 384\n192 = N 1 384\n960 = N 2 192")
	m.press(0, 0.4)
	m.press(1, 0.4)
	m.strum(0.53)
	m.advance(1.0)
	equals(m.score, 125.0, "a beat is worth 25 even for a chord")
	m.advance(2.0)
	equals(m.score, 150.0, "two beats and it ends")
	equals(m.sustains.size(), 0, "closed")
	m.release(0, 2.1)
	m.release(1, 2.1)
	m.press(2, 2.4)
	m.strum(2.45)
	m.release(2, 2.75)
	m.advance(3.5)
	equals(m.score, 212.5, "releasing early cuts the score")
	equals(m.streak, 2, "releasing doesn't break the streak")


func test_star_power() -> void:
	var notes := "192 = S 2 96\n384 = S 2 96\n576 = S 2 96\n768 = S 2 96\n"
	for i in 5:
		notes += "%d = N 0 0\n" % (192 * (i + 1))
	var m := engine(notes)
	m.press(0, 0.1)
	m.strum(0.5)
	equals(m.star_power, 0.25, "one phrase")
	equals(m.activate_star_power(), false, "a quarter isn't enough")
	m.strum(1.0)
	equals(m.activate_star_power(), true, "half a bar is")
	equals(m.multiplier(), 2, "doubles")
	m.advance(1.25)  # one beat is 1/32 of the bar
	equals(m.star_power, 0.5 - 0.5 / 32, "drains")
	m.strum(1.3)
	m.advance(1.4)
	equals(m.streak, 0, "overstrum")
	m.strum(1.5)
	equals(m.phrases_done, 3, "the next phrase hadn't started")
	m.advance(2.1)
	equals(m.phrases_done, 3, "phrase missed")
	m.advance(30.0)
	equals(m.active, false, "runs out")


func test_strumless() -> void:
	var m := engine("192 = N 0 0\n384 = N 1 0\n384 = N 2 0\n576 = N 7 0\n768 = N 3 0")
	m.strumless = true
	m.press(0, 0.5)
	equals(m.hits, 1, "pressing is enough")
	m.press(1, 0.98)
	m.press(2, 1.03)
	equals(m.hits, 2, "chord with uneven fingers")
	m.press(4, 1.5)
	equals(m.hits, 3, "any fret plays open")
	for t in 5:
		m.press(t, 2.0)
	m.advance(2.2)
	equals(m.hits, 4, "the right one counts")
	equals(m.overstrums, 4, "mashing is penalised")


## Each setting accepts presses further from the note. Notes at 0.5 and 1.5 seconds.
func test_margin() -> void:
	for test_case: Array in [
		["strict", 0.06, 1], ["strict", 0.09, 0], ["normal", 0.09, 1], ["normal", 0.12, 0],
		["wide", 0.13, 1], ["wide", 0.15, 0], ["wide", -0.13, 1], ["normal", -0.12, 0],
	]:
		var m := engine("192 = N 0 0\n576 = N 0 0")
		m.strumless = true
		m.set_margin(test_case[0])
		m.press(0, 0.5 + test_case[1])
		equals(m.hits, test_case[2], "%s, %+d ms" % [test_case[0], roundi(test_case[1] * 1000)])


## Notes 125 ms apart: skipping one doesn't shift the following presses.
func test_margin_in_fast_passages() -> void:
	var m := engine("192 = N 0 0\n240 = N 0 0\n288 = N 0 0\n336 = N 0 0")
	m.strumless = true
	m.set_margin("wide")
	for time: float in [0.5, 0.75, 0.875]:
		m.press(0, time)
		m.release(0, time + 0.03)
	m.advance(1.2)
	equals(Array(m.states), [1, 2, 1, 1], "only the skipped one is missed")
	equals(m.offsets, PackedFloat32Array([0, 0, 0]), "and the rest are on time")


func test_forgiving() -> void:
	for test_case: Array in [["normal", 0], ["wide", 1]]:
		var m := engine("192 = N 0 0\n960 = N 0 0")
		m.strumless = true
		m.set_margin(test_case[0])
		m.press(0, 0.5)
		m.press(3, 1.2)
		m.advance(1.6)
		equals([m.streak, m.overstrums], [test_case[1], 1], test_case[0] + ", extra press")


func test_usual_offset() -> void:
	var lines := PackedStringArray()
	for i in 24:
		lines.append("%d = N 0 0" % (192 * (i + 1)))
	var m := engine("\n".join(lines))
	m.strumless = true
	for i in 24:
		if i == 10:
			equals(m.usual_offset(), 0.0, "too soon to tell")
		m.press(0, 0.5 * (i + 1) + (0.04 if i % 3 else -0.01))
	equals(roundi(m.usual_offset() * 1000), 40, "usually late")


func test_extended_sustain() -> void:
	var m := engine("192 = N 0 576\n384 = N 2 0")
	m.press(0, 0.4)
	m.strum(0.5)
	m.press(2, 0.95)
	m.strum(1.0)
	equals(m.hits, 2, "note over a sustain")
	equals(m.sustains.size(), 1, "the sustain goes on")


func _vlq(n: int) -> PackedByteArray:
	return PackedByteArray([n]) if n < 128 else PackedByteArray([n >> 7 | 128, n & 127])


func _midi_track(events: Array) -> PackedByteArray:
	events.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var body := PackedByteArray()
	var tick := 0
	for e: Array in events:
		body += _vlq(e[0] - tick) + PackedByteArray(e[1])
		tick = e[0]
	body += PackedByteArray([0, 0xFF, 0x2F, 0])
	var n := body.size()
	return "MTrk".to_ascii_buffer() + PackedByteArray([0, 0, n >> 8, n & 255]) + body


func test_midi() -> void:
	var entry_name := [0xFF, 3, 11] + Array("PART GUITAR".to_ascii_buffer())
	var events := [[0, entry_name], [0, [0xFF, 1, 14] + Array("ENHANCED_OPENS".to_ascii_buffer())]]
	var put := func(tick: int, note: int, length_value: int) -> void:
		events.append([tick, [0x90, note, 100]])
		events.append([tick + length_value, [0x90, note, 0]])
	put.call(0, 96, 60)
	put.call(160, 97, 60)   # natural HOPO
	put.call(320, 98, 480)
	put.call(320, 102, 60)  # forced strum
	put.call(960, 95, 60)   # open
	put.call(1440, 99, 60)
	put.call(1440, 104, 60) # tap
	put.call(1440, 116, 480)
	put.call(1920, 100, 60)
	events.append([1900, [0xF0, 8, 0x50, 0x53, 0, 0, 3, 1, 1, 0xF7]])
	events.append([1970, [0xF0, 8, 0x50, 0x53, 0, 0, 3, 1, 0, 0xF7]])
	var data_bytes := "MThd".to_ascii_buffer() + PackedByteArray([0, 0, 0, 6, 0, 1, 0, 2, 1, 0xE0])
	data_bytes += _midi_track([[0, [0xFF, 0x51, 3, 0x07, 0xA1, 0x20]], [0, [0xFF, 0x58, 4, 3, 2, 24, 8]]])
	data_bytes += _midi_track(events)
	var p := MidiReader.read(data_bytes)
	equals(p.tracks.size(), 1, "expert only")
	var notes := p.tracks[0].notes
	equals(notes.map(func(n: Chart.Note) -> int: return n.frets), [1, 2, 4, 32, 8, 32], "frets")
	equals(notes.map(func(n: Chart.Note) -> int: return n.kind), [0, 1, 0, 0, 2, 0], "kinds")
	equals(notes[2].lengths[2], 480, "length")
	equals(notes[0].lengths[0], 0, "short ones aren't held")
	equals(notes[4].phrase, 0, "Star Power")
	equals(notes[5].phrase, -1, "outside the phrase")
	equals(p.tick_to_seconds(480), 0.5, "120 beats per minute")
	equals(p.ticks_per_measure(0), 1440.0, "3/4")


func test_broken_files() -> void:
	equals(ChartReader.read(PackedByteArray()), null, "empty chart")
	equals(MidiReader.read("MThd\u0001".to_utf8_buffer()), null, "truncated midi")
	equals(SngReader.read("SNGPKG".to_utf8_buffer()).size(), 0, "truncated sng")
	equals(Library.import_files({"a.zip": PackedByteArray([1, 2, 3])}).error, "ERROR_NO_NOTES", "broken zip")


func _sample_files() -> Dictionary[String, PackedByteArray]:
	return {
		"notes.chart": "[Song]\n{\n}\n[EasySingle]\n{\n0 = N 0 0\n}\n".to_utf8_buffer(),
		"song.ogg": PackedByteArray(range(200)) + PackedByteArray(range(201)),
	}


func test_import_zip_and_sng() -> void:
	var files := _sample_files()
	var path := "user://test.zip"
	var zip := ZIPPacker.new()
	zip.open(path)
	for entry_name: String in files:
		zip.start_file("Band - Song/" + entry_name)
		zip.write_file(files[entry_name])
		zip.close_file()
	zip.start_file("../../outside.ini")
	zip.write_file("[song]".to_utf8_buffer())
	zip.close_file()
	zip.close()
	var r := Library.import_files({"x.zip": FileAccess.get_file_as_bytes(path)})
	DirAccess.remove_absolute(path)
	equals(r.error, "", "zip without error")
	equals(r.saved.size(), 1, "one song in the zip")
	equals(FileAccess.get_file_as_bytes(r.saved[0] + "/song.ogg"), files["song.ogg"], "zip audio")
	Library.remove(r.saved[0])
	equals(DirAccess.dir_exists_absolute(r.saved[0]), false, "removed")

	var s := StreamPeerBuffer.new()
	s.put_data("SNGPKG".to_ascii_buffer())
	s.put_u32(1)
	var mask := PackedByteArray(range(50, 66))
	s.put_data(mask)
	var meta := StreamPeerBuffer.new()
	meta.put_u64(1)
	for t: String in ["name", "Canción Ñ"]:
		meta.put_32(t.to_utf8_buffer().size())
		meta.put_data(t.to_utf8_buffer())
	s.put_u64(meta.get_size())
	s.put_data(meta.data_array)
	var index_length := 8
	for entry_name: String in files:
		index_length += 17 + entry_name.length()
	s.put_u64(index_length)
	s.put_u64(files.size())
	var place := s.get_position() + index_length - 8 + 8
	for entry_name: String in files:
		s.put_u8(entry_name.length())
		s.put_data(entry_name.to_ascii_buffer())
		s.put_u64(files[entry_name].size())
		s.put_u64(place)
		place += files[entry_name].size()
	s.put_u64(0)
	for entry_name: String in files:
		for i in files[entry_name].size():
			s.put_u8(files[entry_name][i] ^ mask[i % 16] ^ (i & 255))
	r = Library.import_files({"song.sng": s.data_array})
	equals(r.error, "", "sng without error")
	equals(FileAccess.get_file_as_bytes(r.saved[0] + "/song.ogg"), files["song.ogg"], "sng audio")
	equals(Song.open_song(r.saved[0], DirAccess.get_files_at(r.saved[0])).title, "Canción Ñ", "sng title")
	Library.remove(r.saved[0])


func test_import_errors() -> void:
	var files := _sample_files()
	files.erase("song.ogg")
	equals(Library.import_files(files).error, "ERROR_NO_AUDIO", "no audio")
	equals(Library.import_files({"song.ogg": PackedByteArray([1])}).error, "ERROR_NO_NOTES", "no notes")


func test_sections() -> void:
	for test_case: Array in [
		["section Verse 1", "Verse 1"], ["[section verse_1]", "Verse 1"], ["[prc_solo_a]", "Solo a"],
		["section <b>Outro</b>", "Outro"], ["lyric la", ""], ["[music_start]", ""],
	]:
		equals(Chart.section_name(test_case[0]), test_case[1], test_case[0])
	var song: Song = Library.load_all()[0]
	var track := song.chart.track_for("Guitar", "Medium")
	equals(
		Practice.sections(song.chart, track).map(func(s: Practice.Section) -> String: return s.title),
		["Verse", "Melody", "Chorus", "Solo"], "the intro has nothing to play"
	)
	song.chart.sections.append([900000, "Applause"])
	var measures := Practice.measure_starts(song.chart, Practice.last_tick(track))
	equals(Practice.sections(song.chart, track)[-1].to, measures[-1], "nothing after the last note")
	song.chart.sections.clear()
	var pieces := Practice.sections(song.chart, track)
	equals(pieces[1].from - pieces[0].from, 8 * 768, "without names, eight measures each")


## Every stretch can be played in full at any speed, and ends where it should.
func test_practice() -> void:
	for song in Library.load_all():
		if song.user_added:
			continue
		var practice := Practice.new()
		practice.chart = song.chart
		practice.track = song.chart.track_for("Guitar", "Expert")
		for section in Practice.sections(practice.chart, practice.track):
			practice.from = section.from
			practice.to = section.to
			for speed: float in [0.5, 0.75, 1.0]:
				practice.speed = speed
				var slow := practice.slow_chart()
				var track := practice.excerpt(slow)
				var case_name := "%s %s at %d%%" % [song.title, section.title, speed * 100]
				equals(
					is_equal_approx(slow.tick_to_seconds(section.to), practice.end_time() / speed), true, case_name + ", end")
				var m := RhythmEngine.new(slow, track)
				var robot := Bot.new(m)
				var t := slow.tick_to_seconds(section.from) - 1.0
				while t < slow.tick_to_seconds(section.to) + 0.5:
					robot.advance(t)
					m.advance(t)
					t += 1.0 / 60.0
				equals([m.hits, m.overstrums, m.is_done()], [practice.count_notes(), 0, true], case_name)


func test_practice_speed() -> void:
	var song: Song = Library.load_all()[0]
	var practice := Practice.new()
	practice.chart = song.chart
	practice.track = song.chart.track_for("Guitar", "Easy")
	practice.to = Practice.last_tick(practice.track) + 1
	practice.speed = 0.9
	var all := practice.count_notes()
	equals(practice.finish_lap(all), false, "it stays the same unless asked")
	practice.speeds_up = true
	equals(practice.finish_lap(all / 2), false, "too many misses")
	equals([practice.finish_lap(all), roundi(practice.speed * 100)], [true, 95], "faster")
	equals([practice.finish_lap(all), roundi(practice.speed * 100)], [true, 100], "up to normal speed")
	equals([practice.finish_lap(all), practice.lap], [false, 6], "and no more")
	for i in 20:
		practice.change_speed(-1)
	equals(practice.speed, 0.5, "slowest")


## Stored preferences that make no sense are ignored or limited.
func test_settings_limits() -> void:
	Settings._names()
	for test_case: Array in [
		["note_size", 9.0, 1.3], ["note_size", 1, 1.0], ["note_size", "big", 1.0],
		["palette", "neon", "neon"], ["palette", "unknown", "neon"], ["bloom", 3, true],
	]:
		Settings._assign(test_case[0], test_case[1])
		equals(Settings.read(test_case[0]), test_case[2], "%s = %s" % [test_case[0], test_case[1]])
	for key: String in ["note_size", "palette"]:
		Settings._assign(key, Settings._defaults[key])
	equals(Settings.palette, "classic", "default palette")


## Even at the highest quality the 3D image fits in a phone's memory.
func test_quality_memory() -> void:
	for quality: String in Settings.CHOICES.quality:
		Settings.quality = quality
		for pixels: float in [300e3, 3e6, 8.3e6]:
			var samples := pixels * pow(Quality.scale_for(pixels), 2) * pow(2.0, Quality.current()[0])
			equals(samples < Quality.MAX_SAMPLES * 1.01, true, "%s with %d pixels" % [quality, pixels])
	Settings.quality = "auto"


## Quality goes down while it helps, and comes back if the device just limits the frame rate.
func test_quality() -> void:
	# Frame time at each level, and the level it should settle at.
	for test_case: Array in [
		[[0.016, 0.016, 0.016, 0.016, 0.016], 0],
		[[0.033, 0.016, 0.016, 0.016, 0.016], 1],
		[[0.040, 0.035, 0.030, 0.020, 0.016], 3],
		[[0.080, 0.060, 0.040, 0.020, 0.016], 3],
		[[0.080, 0.070, 0.060, 0.050, 0.040], 4],
		[[0.033, 0.033, 0.033, 0.033, 0.033], 0],
	]:
		Quality.reset(0)
		var quality := Quality.new()
		for i in 1000:
			quality.watch(test_case[0][Quality.level])
		equals(Quality.level, test_case[1], "quality level with %s" % [test_case[0]])
	Quality.reset()


## A perfect player hits everything, strumming or not, even at a choppy frame rate.
func test_bundled_songs() -> void:
	for song in Library.load_all():
		if song.user_added:
			continue
		equals(song.error, "", song.title)
		equals(song.audios.size(), 2, "audio stems")
		for track in song.chart.tracks:
			for test_case: Array in [[false, 60.0], [true, 60.0], [false, 8.0], [true, 8.0]]:
				var strumless: bool = test_case[0]
				var m := RhythmEngine.new(song.chart, track)
				m.strumless = strumless
				var robot := Bot.new(m)
				var t := -1.0
				while t < song.duration + 1.0:
					robot.advance(t)
					m.advance(t)
					t += 1.0 / test_case[1]
				var case_name := "%s %s at %d fps%s" % [
					song.title, track.difficulty, test_case[1], " strumless" if strumless else ""]
				equals(m.hits, track.notes.size(), case_name)
				equals(m.overstrums, 0, case_name + ", overstrums")
				equals(m.phrases_done, track.phrases.size(), case_name + ", phrases")
				equals(m.is_done(), true, case_name + ", finishes")
