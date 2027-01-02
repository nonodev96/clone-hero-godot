class_name Practice
extends RefCounted
## Repeats a stretch of a song at another speed. Instead of slowing the clock down, it makes
## a chart with longer times, which goes with the stretched audio: everything else, including
## the margin for a hit, works as in a normal game.

## Without named sections, the song is cut into pieces of this many measures.
const MEASURES_PER_PIECE := 8
const SPEED_STEP := 0.05
const MINIMUM_SPEED := 0.5
## Share of notes that raises the speed.
const MASTERED := 0.95


class Section:
	var title := ""
	var from := 0  # ticks
	var to := 0


var chart: Chart
var track: Chart.Track
var from := 0  # ticks
var to := 0
var speed := 1.0
## Goes a bit faster after each lap played well.
var speeds_up := false
var lap := 1


## Ticks at which each measure starts, plus the end of the last one.
static func measure_starts(the_chart: Chart, last_tick: int) -> PackedInt32Array:
	var starts := PackedInt32Array([0])
	while starts[-1] <= last_tick:
		starts.append(starts[-1] + maxi(int(the_chart.ticks_per_measure(starts[-1])), 1))
	return starts


static func last_tick(the_track: Chart.Track) -> int:
	var note: Chart.Note = the_track.notes.back()
	return note.tick + note.longest_length()


## Sections with notes to play. If the chart names none, "title" stays empty.
static func sections(the_chart: Chart, the_track: Chart.Track) -> Array[Section]:
	var end := last_tick(the_track)
	var measures := measure_starts(the_chart, end)
	var list: Array[Section] = []
	var starts := the_chart.sections.duplicate()
	if starts.size() < 2:
		starts = []
		for i in range(0, measures.size() - 1, MEASURES_PER_PIECE):
			starts.append([measures[i], ""])
	for i in starts.size():
		var section := Section.new()
		section.from = starts[i][0]
		section.title = starts[i][1]
		# Nothing goes past the last measure with notes.
		section.to = mini(starts[i + 1][0], measures[-1]) if i + 1 < starts.size() else measures[-1]
		if the_track.notes.any(func(n: Chart.Note) -> bool: return n.tick >= section.from and n.tick < section.to):
			list.append(section)
	return list


func count_notes() -> int:
	return _notes().size()


func _notes() -> Array[Chart.Note]:
	return track.notes.filter(func(n: Chart.Note) -> bool: return n.tick >= from and n.tick < to)


## Seconds of the original song.
func start_time() -> float:
	return chart.tick_to_seconds(from)


func end_time() -> float:
	return chart.tick_to_seconds(to)


func slow_chart() -> Chart:
	return chart.at_speed(speed)


## The notes of the stretch, timed for "the_chart".
func excerpt(the_chart: Chart) -> Chart.Track:
	var result := Chart.Track.new()
	result.instrument = track.instrument
	result.difficulty = track.difficulty
	result.phrases = track.phrases
	for original in _notes():
		var note := Chart.Note.new()
		note.tick = original.tick
		note.time = the_chart.tick_to_seconds(original.tick)
		note.frets = original.frets
		note.kind = original.kind
		note.phrase = original.phrase
		for i in 6:
			note.lengths[i] = mini(original.lengths[i], to - original.tick)
		result.notes.append(note)
	return result


## Ends a lap. Returns whether the speed has changed.
func finish_lap(hits: int) -> bool:
	lap += 1
	if not speeds_up or speed >= 1.0 or hits < count_notes() * MASTERED:
		return false
	change_speed(1)
	return true


func change_speed(steps: int) -> void:
	speed = clampf(snappedf(speed + steps * SPEED_STEP, SPEED_STEP), MINIMUM_SPEED, 1.0)
