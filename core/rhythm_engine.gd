class_name RhythmEngine
extends RefCounted
## Game rules, without screen or sound: hits, streak, score and Star Power.
## It is told what the player does through press, release and strum, in song seconds,
## and advance() is called every frame.

## "offset" is how late the note was played, in seconds; negative if early.
signal note_hit(index: int, offset: float)
signal note_missed(index: int)
signal overstrummed
signal sustain_dropped(index: int)
signal phrase_completed
signal star_power_changed(active: bool)

## Strictest margin for a hit, before and after the note.
const HIT_WINDOW := 0.07
## Margin of each setting. In fast passages it shrinks, down to the strictest, so that a
## press can't be taken for the note next to it.
const MARGINS := {"strict": HIT_WINDOW, "normal": 0.1, "wide": 0.14}
## Hits needed to tell whether the player tends to be early or late.
const ENOUGH_HITS := 20
## How long a strum waits for its fret.
const STRUM_LENIENCY := 0.06
## When strumless, time to complete a chord: fingers don't land all at once.
const CHORD_LENIENCY := 0.09
## After hitting a HOPO or a tap, strumming as well is forgiven for this long.
const STRUM_FORGIVENESS := 0.1
const NOTE_POINTS := 50
const BEAT_POINTS := 25
const PER_PHRASE := 0.25
const STAR_POWER_MINIMUM := 0.5
## A full bar lasts eight measures.
const MEASURES_PER_BAR := 8.0
const STAR_THRESHOLDS: Array[float] = [0.1, 0.5, 1.0, 2.0, 2.8, 3.6, 4.4]

enum State { PENDING, HIT, MISSED }


class Sustain:
	var index := 0
	var fret := 0
	var from := 0.0
	var end := 0.0


var chart: Chart
var track: Chart.Track
## Strumless: pressing the fret plays the note. Touch screens play this way.
var strumless := false
## Extra presses and strums don't break the streak.
var forgiving := false
## How late each hit was, in seconds.
var offsets := PackedFloat32Array()

var states := PackedByteArray()
var sustains: Array[Sustain] = []
var frets := 0
var next_index := 0
var score := 0.0
var streak := 0
var best_streak := 0
var hits := 0
var overstrums := 0
var phrases_done := 0
var star_power := 0.0
var active := false
var base := 0.0

var _tick := 0.0
var _pending_strum := -INF  # strum waiting for its fret
var _frets_changed := false  # a fret change that hasn't played anything yet
var _last_legato := -INF
var _presses := PackedFloat64Array([-INF, -INF, -INF, -INF, -INF])
var _remaining := PackedInt32Array()
var _whammy := -INF
var _early := PackedFloat32Array()  # margin of each note, before and after
var _late := PackedFloat32Array()


func _init(the_chart: Chart, the_track: Chart.Track) -> void:
	chart = the_chart
	track = the_track
	states.resize(track.notes.size())
	_remaining.resize(track.phrases.size())
	for note in track.notes:
		base += NOTE_POINTS * note.count()
		base += BEAT_POINTS * note.longest_length() / float(chart.resolution)
		if note.phrase >= 0:
			_remaining[note.phrase] += 1
	_tick = chart.seconds_to_tick(-10.0)
	set_margin("strict")


func set_margin(margin_name: String) -> void:
	forgiving = margin_name == "wide"
	var margin: float = MARGINS[margin_name]
	_early.resize(track.notes.size())
	_late.resize(track.notes.size())
	_early.fill(margin)
	_late.fill(margin)
	for i in range(1, track.notes.size()):
		var half := (track.notes[i].time - track.notes[i - 1].time) / 2.0
		_late[i - 1] = clampf(half, HIT_WINDOW, margin)
		_early[i] = _late[i - 1]


## How late the player tends to be, in seconds, or 0 without enough hits to tell.
func usual_offset() -> float:
	if offsets.size() < ENOUGH_HITS:
		return 0.0
	var sorted := offsets.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


func multiplier() -> int:
	return mini(streak / 10 + 1, 4) * (2 if active else 1)


## Stars from the average multiplier, as in Clone Hero. Includes the fraction.
func stars() -> float:
	var average := score / base if base > 0.0 else 0.0
	var previous := 0.0
	for i in STAR_THRESHOLDS.size():
		if average < STAR_THRESHOLDS[i]:
			return i + (average - previous) / (STAR_THRESHOLDS[i] - previous)
		previous = STAR_THRESHOLDS[i]
	return STAR_THRESHOLDS.size()


func is_done() -> bool:
	return next_index >= track.notes.size() and sustains.is_empty()


func press(fret: int, time: float) -> void:
	advance(time)
	frets |= 1 << fret
	_frets_changed = true
	_release_sustains()
	if strumless:
		if _presses[fret] > -INF:
			_overstrum()
		_presses[fret] = time
		_try_strumless_hit(time)
	else:
		_try_hit(time)


func release(fret: int, time: float) -> void:
	advance(time)
	frets &= ~(1 << fret)
	_frets_changed = true
	_release_sustains()
	if not strumless:
		_try_hit(time)


func strum(time: float) -> void:
	if strumless:
		return
	advance(time)
	if _pending_strum > -INF:
		_overstrum()
	_pending_strum = time
	_try_hit(time)
	if _pending_strum > -INF and time - _last_legato <= STRUM_FORGIVENESS:
		_pending_strum = -INF
		_last_legato = -INF


func whammy(time: float) -> void:
	_whammy = time


func activate_star_power() -> bool:
	if active or star_power < STAR_POWER_MINIMUM:
		return false
	active = true
	star_power_changed.emit(true)
	return true


func advance(time: float) -> void:
	var tick := chart.seconds_to_tick(time)
	if tick > _tick:
		_score_sustains(tick, time)
		if active:
			star_power -= (tick - _tick) / (chart.ticks_per_measure(tick) * MEASURES_PER_BAR)
			if star_power <= 0.0:
				star_power = 0.0
				active = false
				star_power_changed.emit(false)
		_tick = tick
	if not strumless:
		_try_hit(time)
	while next_index < track.notes.size():
		if states[next_index] == State.PENDING:
			if track.notes[next_index].time + _late[next_index] >= time:
				break
			_miss(next_index)
		next_index += 1
	if _pending_strum > -INF and time - _pending_strum > STRUM_LENIENCY:
		_pending_strum = -INF
		_overstrum()
	for i in 5:
		if _presses[i] > -INF and time - _presses[i] > CHORD_LENIENCY:
			_presses[i] = -INF
			_overstrum()


## For a single fret, lower ones may also be held; a chord must be exact.
func _matches(note: Chart.Note) -> bool:
	# Frets of sustains still sounding don't get in the way.
	var sustained := 0
	for sustain in sustains:
		sustained |= 1 << sustain.fret
	for hand: int in [frets, frets & ~sustained]:
		if note.frets == Chart.OPEN:
			if hand == 0:
				return true
		elif note.count() == 1:
			if hand & note.frets and hand < note.frets << 1:
				return true
		elif hand == note.frets:
			return true
	return false


func _try_hit(time: float) -> void:
	for i in range(next_index, track.notes.size()):
		var note := track.notes[i]
		if note.time - _early[i] > time:
			return
		if states[i] != State.PENDING or note.time + _late[i] < time:
			continue
		if _matches(note):
			if _pending_strum > -INF:
				_pending_strum = -INF
				_hit(i, time)
				return
			var legato := (
				note.kind == Chart.Kind.TAP
				or note.kind == Chart.Kind.HOPO and streak > 0
			)
			if legato and _frets_changed:
				_hit(i, time)
				_last_legato = time
				return
		if _pending_strum == -INF:
			return  # without a strum the current note can't be skipped


func _try_strumless_hit(time: float) -> void:
	for i in range(next_index, track.notes.size()):
		var note := track.notes[i]
		if note.time - _early[i] > time:
			return
		if states[i] != State.PENDING or note.time + _late[i] < time:
			continue
		var fresh := 0
		for t in 5:
			if _presses[t] > -INF:
				fresh |= 1 << t
		if note.frets == Chart.OPEN:
			# Without strumming there is no way to play open: any fret will do.
			_consume(fresh)
			_hit(i, time)
			return
		if note.frets & fresh == note.frets:
			_consume(note.frets)
			_hit(i, time)
			return
		if note.frets & fresh:
			return  # half-pressed chord: wait for the rest


func _consume(mask: int) -> void:
	for t in 5:
		if mask >> t & 1:
			_presses[t] = -INF


func _hit(index: int, time: float) -> void:
	# Any earlier note skipped counts as missed.
	for i in range(next_index, index):
		if states[i] == State.PENDING:
			_miss(i)
	next_index = index + 1
	var note := track.notes[index]
	states[index] = State.HIT
	_frets_changed = false
	streak += 1
	best_streak = maxi(best_streak, streak)
	hits += 1
	score += NOTE_POINTS * note.count() * multiplier()
	for sustain in sustains.duplicate():
		if note.frets >> sustain.fret & 1:
			sustains.erase(sustain)
	for t in 6:
		if note.lengths[t] > 0:
			var sustain := Sustain.new()
			sustain.index = index
			sustain.fret = t
			sustain.from = note.tick
			sustain.end = note.tick + note.lengths[t]
			sustains.append(sustain)
	if note.phrase >= 0 and _remaining[note.phrase] > 0:
		_remaining[note.phrase] -= 1
		if _remaining[note.phrase] == 0:
			phrases_done += 1
			star_power = minf(star_power + PER_PHRASE, 1.0)
			phrase_completed.emit()
	offsets.append(time - note.time)
	note_hit.emit(index, time - note.time)


func _miss(index: int) -> void:
	states[index] = State.MISSED
	streak = 0
	_lose_phrase(track.notes[index].phrase)
	note_missed.emit(index)


func _overstrum() -> void:
	overstrums += 1
	if forgiving:
		return
	streak = 0
	if next_index < track.notes.size():
		var phrase := track.notes[next_index].phrase
		# The phrase is only lost if it was already being played.
		if phrase >= 0 and track.phrases[phrase].x <= _tick:
			_lose_phrase(phrase)
	for sustain in sustains.duplicate():
		_cut(sustain)
	overstrummed.emit()


func _lose_phrase(phrase: int) -> void:
	if phrase >= 0 and _remaining[phrase] > 0:
		_remaining[phrase] = -1


func phrase_lost(phrase: int) -> bool:
	return phrase >= 0 and _remaining[phrase] < 0


func _cut(sustain: Sustain) -> void:
	sustains.erase(sustain)
	sustain_dropped.emit(sustain.index)


func _release_sustains() -> void:
	for sustain in sustains.duplicate():
		if sustain.fret < 5 and frets >> sustain.fret & 1 == 0:
			_cut(sustain)


func _score_sustains(tick: float, time: float) -> void:
	# A held chord scores as a single note: 25 per beat, not per fret.
	var counted := {}
	for sustain in sustains.duplicate():
		var until := minf(tick, sustain.end)
		var beats := maxf(until - sustain.from, 0.0) / chart.resolution
		if not counted.has(sustain.index):
			counted[sustain.index] = true
			score += beats * BEAT_POINTS * multiplier()
			if track.notes[sustain.index].phrase >= 0 and time - _whammy < 0.25:
				star_power = minf(star_power + beats / 30.0, 1.0)
		sustain.from = maxf(sustain.from, until)
		if tick >= sustain.end:
			sustains.erase(sustain)
