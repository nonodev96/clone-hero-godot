class_name Bot
extends RefCounted
## Plays by itself. Used for the demo and to check that a chart can be played.

var engine: RhythmEngine
var _next := 0


func _init(the_engine: RhythmEngine) -> void:
	engine = the_engine


func advance(time: float) -> void:
	var notes := engine.track.notes
	while _next < notes.size() and notes[_next].time <= time:
		_play_note(notes[_next])
		_next += 1
	# Lifts the fingers that aren't holding any note.
	if _next > 0 and time > notes[_next - 1].time + 0.07:
		for t in 5:
			if engine.frets >> t & 1 and not _is_holding(t):
				engine.release(t, time)
	if engine.star_power >= 0.75:
		engine.activate_star_power()


func _is_holding(fret: int) -> bool:
	for sustain in engine.sustains:
		if sustain.fret == fret:
			return true
	return false


func _play_note(note: Chart.Note) -> void:
	var time := note.time
	engine.advance(time)  # closes sustains that have already ended
	for t in 5:
		var needed := note.frets >> t & 1 == 1
		if engine.frets >> t & 1 and (engine.strumless and needed or not needed and not _is_holding(t)):
			engine.release(t, time)
	for t in 5:
		if note.frets >> t & 1 and engine.frets >> t & 1 == 0:
			engine.press(t, time)
	if engine.strumless and note.frets == Chart.OPEN:
		engine.press(0, time)
	elif not engine.strumless and engine.states[_next] == RhythmEngine.State.PENDING:
		engine.strum(time)
