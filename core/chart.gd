class_name Chart
extends RefCounted
## A song's chart: metadata, tempo map and five-fret tracks.
## Positions are stored in ticks and turned into seconds with the tempo map.

enum Kind { STRUM, HOPO, TAP }

const DIFFICULTIES: Array[String] = ["Easy", "Medium", "Hard", "Expert"]
## Bit that stands for an open note in the fret mask.
const OPEN := 1 << 5


class Note:
	var tick := 0
	var time := 0.0
	## Bits 0-4: green, red, yellow, blue and orange frets. Bit 5: open.
	var frets := 0
	## Length in ticks of each fret; position 5 is the open note.
	var lengths := PackedInt32Array([0, 0, 0, 0, 0, 0])
	var kind: Kind = Kind.STRUM
	## Index of the Star Power phrase it belongs to, or -1.
	var phrase := -1

	func longest_length() -> int:
		var maximum := 0
		for length_value in lengths:
			maximum = maxi(maximum, length_value)
		return maximum

	func count() -> int:
		var total := 0
		for i in 6:
			total += (frets >> i) & 1
		return total


class Track:
	var instrument := ""
	var difficulty := ""
	var notes: Array[Note] = []
	## Star Power phrases: x = start tick, y = length.
	var phrases: Array[Vector2i] = []


var metadata: Dictionary[String, String] = {}
var resolution := 192
## Seconds added to the audio (the .chart "Offset" key).
var offset_seconds := 0.0
var tracks: Array[Track] = []
## Time signature changes: x = tick, y = beats per measure, z = note value (4 = quarter).
var measures: Array[Vector3i] = []
## Named parts of the song, in order: [tick, name].
var sections := []

var _tempo_ticks := PackedInt64Array()
var _tempo_micros := PackedFloat64Array()  # microseconds per quarter note
var _tempo_seconds := PackedFloat64Array()


## Takes tempo changes as [tick, microseconds per quarter note] pairs.
func set_tempos(changes: Array) -> void:
	changes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if changes.is_empty() or changes[0][0] > 0:
		changes.push_front([0, 500000.0])
	_tempo_ticks.clear()
	_tempo_micros.clear()
	_tempo_seconds.clear()
	var seconds := 0.0
	for i in changes.size():
		if i > 0:
			seconds += _ticks_to_seconds(changes[i][0] - changes[i - 1][0], changes[i - 1][1])
		_tempo_ticks.append(changes[i][0])
		_tempo_micros.append(changes[i][1])
		_tempo_seconds.append(seconds)


func set_measures(changes: Array[Vector3i]) -> void:
	changes.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.x < b.x)
	if changes.is_empty() or changes[0].x > 0:
		changes.push_front(Vector3i(0, 4, 4))
	measures = changes


## Takes sections as [tick, text] pairs, as they come in the file.
func set_sections(events: Array) -> void:
	sections.clear()
	for event: Array in events:
		var title := section_name(event[1])
		if title != "" and (sections.is_empty() or event[0] > sections[-1][0]):
			sections.append([event[0], title])


## Name in a "section Verse 1", "[section verse_1]" or "[prc_verse_1]" event, or "".
static func section_name(event: String) -> String:
	event = event.strip_edges().trim_prefix("[").trim_suffix("]")
	for mark: String in ["section ", "section_", "prc_"]:
		if event.begins_with(mark):
			var title := Song.strip_tags(event.trim_prefix(mark)).replace("_", " ").strip_edges()
			return title.left(1).to_upper() + title.substr(1)
	return ""


## The same tempo map at another speed, without tracks.
func at_speed(speed: float) -> Chart:
	var other := Chart.new()
	other.resolution = resolution
	other.measures = measures
	other.sections = sections
	var changes := []
	for i in _tempo_ticks.size():
		changes.append([_tempo_ticks[i], _tempo_micros[i] / speed])
	other.set_tempos(changes)
	return other


func _ticks_to_seconds(ticks: float, micros: float) -> float:
	return ticks * micros / 1000000.0 / resolution


func tick_to_seconds(tick: float) -> float:
	var i := maxi(_tempo_ticks.bsearch(int(tick), false) - 1, 0)
	return _tempo_seconds[i] + _ticks_to_seconds(tick - _tempo_ticks[i], _tempo_micros[i])


func seconds_to_tick(seconds: float) -> float:
	var i := maxi(_tempo_seconds.bsearch(seconds, false) - 1, 0)
	return _tempo_ticks[i] + (seconds - _tempo_seconds[i]) * 1000000.0 * resolution / _tempo_micros[i]


## Length in ticks of the measure that contains "tick".
func ticks_per_measure(tick: float) -> float:
	var current := Vector3i(0, 4, 4)
	for measure in measures:
		if measure.x > tick:
			break
		current = measure
	return resolution * 4.0 * current.y / current.z


## Track lines up to "until": [seconds, starts a measure].
func beat_lines(until: float) -> Array:
	var lines := []
	for i in measures.size():
		var measure := measures[i]
		var end := measures[i + 1].x if i + 1 < measures.size() else int(seconds_to_tick(until)) + 1
		var step_size := maxf(resolution * 4.0 / measure.z, 1.0)
		var n := 0
		while measure.x + n * step_size < end:
			lines.append([tick_to_seconds(measure.x + n * step_size), n % measure.y == 0])
			n += 1
	return lines


func field(key: String, fallback := "") -> String:
	var value_text: String = metadata.get(key.to_lower(), "")
	return value_text if value_text != "" else fallback


func instruments() -> Array[String]:
	var list: Array[String] = []
	for track in tracks:
		if not list.has(track.instrument):
			list.append(track.instrument)
	return list


func difficulties(instrument: String) -> Array[String]:
	var list: Array[String] = []
	for difficulty in DIFFICULTIES:
		if track_for(instrument, difficulty):
			list.append(difficulty)
	return list


func track_for(instrument: String, difficulty: String) -> Track:
	for track in tracks:
		if track.instrument == instrument and track.difficulty == difficulty:
			return track
	return null


## Turns what was read from a file into sorted notes with their kind and time.
## - raw_notes: [tick, lane 0-5, length]
## - flipped: ticks with .chart mark 5, which swaps strum and HOPO
## - is_strum, is_hopo, is_tap: Callable(tick) -> bool, for marks that take precedence
func add_track(
	instrument: String, difficulty: String, raw_notes: Array, phrases: Array[Vector2i],
	hopo_threshold: int, flipped: Dictionary, is_strum: Callable, is_hopo: Callable,
	is_tap: Callable, chord_blocks_hopo: bool
) -> void:
	if raw_notes.is_empty():
		return
	var by_tick: Dictionary[int, Note] = {}
	for raw_note: Array in raw_notes:
		var note: Note = by_tick.get(raw_note[0])
		if note == null:
			note = Note.new()
			note.tick = raw_note[0]
			note.time = tick_to_seconds(note.tick)
			by_tick[note.tick] = note
		note.frets |= 1 << int(raw_note[1])
		note.lengths[raw_note[1]] = maxi(note.lengths[raw_note[1]], raw_note[2])

	var track := Track.new()
	track.instrument = instrument
	track.difficulty = difficulty
	phrases.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	track.phrases = phrases
	var ticks := by_tick.keys()
	ticks.sort()
	var previous: Note = null
	var f := 0
	for tick: int in ticks:
		var note := by_tick[tick]
		# An open note next to a fret can't be played: the fret wins.
		if note.frets & OPEN and note.frets != OPEN:
			note.frets &= ~OPEN
			note.lengths[5] = 0
		var hopo := false
		if previous and note.count() == 1 and tick - previous.tick <= hopo_threshold:
			hopo = note.frets != previous.frets
			if chord_blocks_hopo and previous.frets & note.frets:
				hopo = false
		if flipped.has(tick):
			hopo = not hopo
		if is_hopo.call(tick):
			hopo = true
		if is_strum.call(tick):
			hopo = false
		note.kind = Kind.HOPO if hopo else Kind.STRUM
		if is_tap.call(tick):
			note.kind = Kind.TAP
		while f < phrases.size() and tick >= phrases[f].x + maxi(phrases[f].y, 1):
			f += 1
		if f < phrases.size() and tick >= phrases[f].x:
			note.phrase = f
		track.notes.append(note)
		previous = note
	tracks.append(track)
