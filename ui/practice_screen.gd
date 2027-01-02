class_name PracticeScreen
extends ScrollContainer
## Chooses which part of the song to repeat, and how fast.

signal closed
signal chosen(practice: Practice)

const MAX_WIDTH := 760.0

var song: Song
var track: Chart.Track

## Last choice, to find it again when coming back: song folder, difficulty, from, to, speed
## and whether it speeds up.
static var _last := {}

var _practice := Practice.new()
var _measures: PackedInt32Array
var _timeline: Timeline
var _summary: Label
var _parts: Array[Practice.Section] = []
var _buttons: Array[Widgets.Choice] = []


func _ready() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	scroll_deadzone = 12
	follow_focus = true
	_practice.chart = song.chart
	_practice.track = track
	_measures = Practice.measure_starts(song.chart, Practice.last_tick(track))
	_parts = Practice.sections(song.chart, track)
	_practice.from = _parts[0].from
	_practice.to = _parts[0].to
	_practice.speed = _last.get("speed", 0.7)
	_practice.speeds_up = _last.get("speeds_up", true)
	if _last.get("song") == song.folder:
		_practice.from = _last.from
		_practice.to = mini(_last.to, _measures[-1])
		if _practice.count_notes() == 0:
			_practice.from = _parts[0].from
			_practice.to = _parts[0].to

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	var adjust := func() -> void:
		var side := int(maxf((size.x - MAX_WIDTH) / 2, 20))
		margin.add_theme_constant_override("margin_left", side)
		margin.add_theme_constant_override("margin_right", side)
	resized.connect(adjust)
	adjust.call()
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(names)
	names.add_child(Style.title("PRACTICE"))
	var which := Style.label("%s · %s · %s" % [song.title, tr(track.instrument), tr(track.difficulty)], 16, Style.DIM)
	which.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	names.add_child(which)
	var back := Style.button("BACK", closed.emit)
	back.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(back)

	_timeline = Timeline.new(track, _measures, _parts, _practice)
	_timeline.changed.connect(_on_range_changed)
	column.add_child(_timeline)
	_summary = Style.label("", 18, Style.ACCENT, 600)
	_summary.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	column.add_child(_summary)

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	column.add_child(flow)
	var whole := Practice.Section.new()
	whole.title = "WHOLE_SONG"
	whole.to = _measures[-1]
	_parts.append(whole)
	for part in _parts:
		var button := Widgets.Choice.new(_title(part))
		button.pressed.connect(
			func() -> void:
				_practice.from = part.from
				_practice.to = part.to
				_on_range_changed()
		)
		_buttons.append(button)
		flow.add_child(button)
	column.add_child(Style.label("PRACTICE_HELP", 15, Style.DIM))

	var row := HBoxContainer.new()
	var label := Style.label("SPEED")
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(label)
	var figure := Style.label("%d %%" % roundi(_practice.speed * 100), 18, Style.ACCENT, 600)
	figure.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(figure)
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 0)
	block.add_child(row)
	var bar := Widgets.Bar.new(Practice.MINIMUM_SPEED, 1.0, Practice.SPEED_STEP, _practice.speed, 1.0)
	bar.value_changed.connect(
		func(v: float) -> void:
			_practice.speed = v
			figure.text = "%d %%" % roundi(v * 100)
	)
	block.add_child(bar)
	column.add_child(block)
	column.add_child(Widgets.Toggle.new("SPEEDS_UP", _practice.speeds_up,
		func(active: bool) -> void: _practice.speeds_up = active))
	column.add_child(Style.label("SPEEDS_UP_HELP", 15, Style.DIM))
	var start := Style.button("START_PRACTICE", _start, true)
	start.custom_minimum_size.y = 58
	start.add_theme_font_size_override("font_size", 22)
	column.add_child(start)
	_on_range_changed()
	if not DisplayServer.is_touchscreen_available():
		start.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _start() -> void:
	if _practice.count_notes() == 0:
		return
	_last = {
		"song": song.folder, "from": _practice.from, "to": _practice.to,
		"speed": _practice.speed, "speeds_up": _practice.speeds_up,
	}
	chosen.emit(_practice)


func _title(part: Practice.Section) -> String:
	return tr(part.title) if part.title else tr("PIECE") % (_measure_of(part.from) + 1)


func _measure_of(tick: int) -> int:
	return maxi(_measures.bsearch(tick, false) - 1, 0)


func _on_range_changed() -> void:
	_timeline.queue_redraw()
	for i in _parts.size():
		_buttons[i].set_pressed_no_signal(_parts[i].from == _practice.from and _parts[i].to == _practice.to)
	var seconds := roundi((_practice.end_time() - _practice.start_time()))
	_summary.text = tr("STRETCH") % [
		_measure_of(_practice.from) + 1, _measure_of(_practice.to - 1) + 1,
		"%d:%02d" % [seconds / 60, seconds % 60], _practice.count_notes(),
	]


## The whole song: a bar per measure, taller the more notes it has. Dragging marks a stretch.
class Timeline:
	extends Control
	signal changed
	const GRIP := 16.0
	var _counts := PackedInt32Array()
	var _measures: PackedInt32Array
	var _parts: Array[Practice.Section]
	var _practice: Practice
	var _anchor := -1  # measure that stays still while dragging

	func _init(
		track: Chart.Track, measures: PackedInt32Array, parts: Array[Practice.Section], practice: Practice
	) -> void:
		_measures = measures
		_parts = parts.duplicate()
		_practice = practice
		_counts.resize(measures.size() - 1)
		for note in track.notes:
			_counts[clampi(measures.bsearch(note.tick, false) - 1, 0, _counts.size() - 1)] += 1
		custom_minimum_size.y = 112
		mouse_default_cursor_shape = CURSOR_HSIZE

	func _x(tick: int) -> float:
		return float(tick) / _measures[-1] * size.x

	func _measure_at(x: float) -> int:
		return clampi(_measures.bsearch(int(x / size.x * _measures[-1]), false) - 1, 0, _counts.size() - 1)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				_anchor = -1
				return
			# Near an end of the stretch, that end is moved; elsewhere a new one begins.
			var x: float = event.position.x
			if absf(x - _x(_practice.from)) < GRIP:
				_anchor = _measure_at(_x(_practice.to) - 1)
			elif absf(x - _x(_practice.to)) < GRIP:
				_anchor = _measure_at(_x(_practice.from) + 1)
			else:
				_anchor = _measure_at(x)
				_select(x)
		elif event is InputEventMouseMotion and _anchor >= 0:
			_select(event.position.x)

	func _select(x: float) -> void:
		var other := _measure_at(x)
		_practice.from = _measures[mini(_anchor, other)]
		_practice.to = _measures[maxi(_anchor, other) + 1]
		changed.emit()

	func _draw() -> void:
		var top := 24.0
		var height := size.y - top
		var selected := Rect2(_x(_practice.from), top, _x(_practice.to) - _x(_practice.from), height)
		draw_style_box(Style.box(Style.PANEL, 12, 0), Rect2(0, top, size.x, height))
		draw_style_box(Style.box(Color(Style.ACCENT, 0.16), 6, 0, Style.ACCENT), selected)
		var most := 1
		for count in _counts:
			most = maxi(most, count)
		for i in _counts.size():
			var inside := _measures[i] >= _practice.from and _measures[i] < _practice.to
			var tall := (height - 22) * _counts[i] / most
			if _counts[i]:
				draw_rect(Rect2(_x(_measures[i]) + 1, size.y - 10 - tall, maxf(_x(_measures[i + 1]) - _x(_measures[i]) - 2, 1), tall),
					Style.ACCENT if inside else Style.LINE)
		for x: float in [selected.position.x, selected.end.x]:
			draw_line(Vector2(x, top), Vector2(x, size.y), Style.ACCENT, 3)
			draw_circle(Vector2(x, top + height / 2), 7, Style.ACCENT, true, -1, true)
		var font := Style.font_for(600)
		var free_from := 0.0
		for part in _parts:
			var at := _x(part.from)
			var width := font.get_string_size(tr(part.title), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			if part.title and at >= free_from and at + width <= size.x:
				draw_string(font, Vector2(at, 15), tr(part.title), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Style.DIM)
				free_from = at + width + 8
