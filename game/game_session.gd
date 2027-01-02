class_name GameSession
extends Node
## A play session: ties together music, rules, neck and controls.

signal finished(engine: RhythmEngine)
signal quit_requested
signal restart
signal change_section

const LEAD_IN := 3.0  # minimum seconds before the first note
## In practice, seconds of music before and after the stretch.
const MARGIN := 1.5

var song: Song
var track: Chart.Track
var demo := false
var practice: Practice
var engine: RhythmEngine
var music := MusicPlayer.new()
var hud := Hud.new()
var stage := Stage.new()
var _quality := Quality.new()

var _bot: Bot
var _menu: Control
var _settings: SettingsScreen
var _pause_button: Button
var _fingers: Dictionary[int, int] = {}
var _axes: Dictionary[String, bool] = {}
var _paused := false
var _finished := false
var _end := 0.0
## What is played: the whole song, or a stretch at another speed.
var _chart: Chart
var _notes: Chart.Track
var _repeating := false
var _speed_changed := false
var _muted := false
var _event_age := 0.0
var _miss_sound := AudioStreamPlayer.new()
var _star_sound := AudioStreamPlayer.new()


func _ready() -> void:
	_create_engine()
	add_child(stage)
	var layer_name := CanvasLayer.new()
	add_child(layer_name)
	layer_name.add_child(hud)
	_pause_button = Button.new()
	# A CanvasLayer breaks theme inheritance, so it is set by hand.
	_pause_button.theme = Style.build_theme()
	_pause_button.text = "II"
	_pause_button.tooltip_text = "PAUSED"
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.custom_minimum_size = Vector2(52, 48)
	_pause_button.position = Vector2(20, 16)
	_pause_button.pressed.connect(pause)
	layer_name.add_child(_pause_button)
	_menu = _create_menu()
	layer_name.add_child(_menu)

	add_child(music)
	_miss_sound.stream = preload("res://audio/miss.wav")
	_star_sound.stream = preload("res://audio/star_power.wav")
	for effect: AudioStreamPlayer in [_miss_sound, _star_sound]:
		effect.bus = "Effects"
		add_child(effect)
	music.set_instrument_audible(true)
	music.begin(_start_time())


## Loads the audio. Called before adding the session to the scene. Returns success.
func prepare() -> bool:
	if practice == null:
		return await music.load_all(song, track.instrument)
	_chart = practice.slow_chart()
	_notes = practice.excerpt(_chart)
	return await music.load_excerpt(
		song, track.instrument, practice.start_time() - MARGIN * practice.speed,
		practice.end_time() + MARGIN * practice.speed, practice.speed
	)


func _start_time() -> float:
	if practice:
		return _chart.tick_to_seconds(practice.from) - LEAD_IN
	return minf(track.notes[0].time - LEAD_IN, -1.0)


func _create_engine() -> void:
	if practice == null:
		_chart = song.chart
		_notes = track
	engine = RhythmEngine.new(_chart, _notes)
	engine.strumless = Settings.strumless
	engine.set_margin(Settings.margin)
	_bot = Bot.new(engine) if demo else null
	var duration := song.duration
	_end = duration + 1.5
	if practice:
		duration = _chart.tick_to_seconds(practice.to)
		_end = duration + 0.5
		hud.tag = tr("PRACTICE_LABEL") % [roundi(practice.speed * 100), practice.lap]
	elif demo:
		hud.tag = tr("DEMO_LABEL")
	stage.setup(engine, duration)
	hud.start_over(engine)
	engine.note_hit.connect(_on_note_hit)
	engine.note_missed.connect(_on_note_missed)
	engine.overstrummed.connect(
		func() -> void:
			_mute_instrument()
			if Settings.miss_sound:
				_miss_sound.play()
			stage.flash_miss(0)
	)
	engine.sustain_dropped.connect(func(_i: int) -> void: _mute_instrument())
	engine.phrase_completed.connect(_on_phrase_completed)
	engine.star_power_changed.connect(
		func(active: bool) -> void:
			if active:
				_star_sound.play()
	)


## Starts the stretch again, loading the audio first if the speed is another.
func _repeat(other_speed: bool) -> void:
	_repeating = true
	music.halt()
	if other_speed:
		hud.tag = tr("LOADING")
		hud.render(0.0)
		await get_tree().process_frame
		await get_tree().process_frame
		if not await prepare():
			quit_requested.emit()
			return
	var held := engine.frets
	_create_engine()
	engine.frets = held
	_muted = false
	music.set_instrument_audible(true)
	_repeating = false
	# A pause while it was loading still holds.
	if _paused:
		music.time = _start_time() + 2.0
	else:
		music.begin(_start_time())


func _finish_lap() -> void:
	var text_value := tr("LAP_RESULT") % [practice.lap, roundi(100.0 * engine.hits / maxi(_notes.notes.size(), 1))]
	var faster := practice.finish_lap(engine.hits)
	if faster:
		text_value += " · " + tr("FASTER") % roundi(practice.speed * 100)
	hud.notify_player(text_value)
	_repeat(faster)


func _exit_tree() -> void:
	if Settings.quality == "auto" and Settings.auto_level != Quality.level:
		Settings.write("auto_level", Quality.level)
	music.set_instrument_audible(true)


func _on_note_hit(index: int, offset: float) -> void:
	hud.judge(offset, _notes.notes[index].kind != Chart.Kind.STRUM)
	stage.flash(_notes.notes[index])
	_vibrate(15)
	if _muted:
		_muted = false
		music.set_instrument_audible(true)
	if engine.streak in [50, 100] or engine.streak > 0 and engine.streak % 200 == 0:
		hud.notify_player(tr("STREAK") % engine.streak)


func _on_note_missed(index: int) -> void:
	_mute_instrument()
	_vibrate(60)
	stage.flash_miss(_notes.notes[index].frets)
	hud.judge_miss()


func _vibrate(milliseconds: int) -> void:
	if Settings.vibration and not demo:
		Input.vibrate_handheld(milliseconds)


func _mute_instrument() -> void:
	if not Settings.mute_on_miss:
		return
	_muted = true
	music.set_instrument_audible(false)


func _on_phrase_completed() -> void:
	var by_hand := not demo and not Settings.auto_star_power
	if by_hand and engine.star_power >= RhythmEngine.STAR_POWER_MINIMUM and not engine.active:
		hud.notify_player(tr("ACTIVATE_SP"))


## Second of the song the player was hearing when the current event happened.
func _song_time() -> float:
	return music.now() - Settings.calibration / 1000.0 - _event_age


func _process(delta: float) -> void:
	_event_age = 0.0
	if OS.has_feature("web"):
		Web.bridge().forget()
	if _paused or _repeating:
		return
	music.advance()
	if _quality.watch(delta):
		stage.apply_quality()
	var time := _song_time()
	if _bot:
		_bot.advance(time)
	elif Settings.auto_star_power and engine.star_power >= RhythmEngine.STAR_POWER_MINIMUM and not engine.active:
		engine.activate_star_power()
	engine.advance(time)
	stage.render(time, delta)
	var from := _chart.tick_to_seconds(practice.from) if practice else 0.0
	var to := _end - 0.5 if practice else song.duration
	hud.progress = clampf((time - from) / (to - from), 0.0, 1.0)
	hud.message_point = stage.message_point()
	hud.fret_height = stage.fret_height()
	hud.touch_button = (
		DisplayServer.is_touchscreen_available() and not demo and not Settings.auto_star_power
	)
	hud.render(delta)
	if practice:
		if time > _end:
			_finish_lap()
	elif time > _end and not _finished:
		_finished = true
		finished.emit(engine)


func _input(event: InputEvent) -> void:
	if _settings:
		return
	_event_age = Web.age(event) if OS.has_feature("web") and not event.is_echo() else 0.0
	if event is InputEventScreenTouch:
		_on_touch(event)
		return
	var code := Settings.code(event)
	if code == "" or event.is_echo():
		return
	var is_down := event.is_pressed()
	if event is InputEventJoypadMotion:
		# The whammy reports any movement; other axes, only past the halfway point.
		if Settings.action_for(code) == "whammy" or Settings.action_for(code.left(-1) + "+") == "whammy":
			engine.whammy(_song_time())
			return
		for sign_text: String in ["+", "-"]:
			var axis_code := code.left(-1) + sign_text
			var now: bool = event.axis_value * (1 if sign_text == "+" else -1) > 0.5
			if now != _axes.get(axis_code, false):
				_axes[axis_code] = now
				_handle_action(Settings.action_for(axis_code), now)
		return
	_handle_action(Settings.action_for(code), is_down)


func _handle_action(action: String, is_down: bool) -> void:
	if action == "":
		return
	if action == "pause":
		if is_down:
			if _paused:
				resume()
			else:
				pause()
			get_viewport().set_input_as_handled()
		return
	if _paused or _repeating or demo:
		return
	get_viewport().set_input_as_handled()
	var time := _song_time()
	if action.begins_with("fret"):
		var fret := action.right(1).to_int() - 1
		if is_down:
			engine.press(fret, time)
		else:
			engine.release(fret, time)
	elif is_down:
		match action:
			"strum_up", "strum_down": engine.strum(time)
			"star_power": engine.activate_star_power()
			"whammy": engine.whammy(time)


func _on_touch(event: InputEventScreenTouch) -> void:
	if _paused or _repeating or demo:
		return
	if not event.pressed:
		if _fingers.has(event.index):
			var fret := _fingers[event.index]
			_fingers.erase(event.index)
			if not _fingers.values().has(fret):
				engine.release(fret, _song_time())
		return
	if hud.is_star_power_at(event.position):
		engine.activate_star_power()
		return
	if event.position.y < stage.fret_height() * 0.6:
		return
	engine.strumless = true
	var lane := stage.lane_at(event.position)
	_fingers[event.index] = lane
	engine.press(lane, _song_time())


func _notification(what: int) -> void:
	# The game waits when the player switches tab or app.
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_inside_tree():
		pause()


func pause() -> void:
	if _paused or _finished:
		return
	_paused = true
	music.halt()
	_menu.show()
	_pause_button.hide()
	(_menu.find_child("Resume", true, false) as Button).grab_focus()


func _open_settings() -> void:
	_settings = SettingsScreen.new()
	_settings.theme = Style.build_theme()
	_settings.closed.connect(
		func() -> void:
			_settings.queue_free()
			_settings = null
			engine.strumless = Settings.strumless
			engine.set_margin(Settings.margin)
			_menu.show()
			(_menu.find_child("Resume", true, false) as Button).grab_focus()
	)
	_menu.hide()
	_menu.get_parent().add_child(_settings)


## Goes back two seconds to give time to place the fingers.
func resume() -> void:
	_menu.hide()
	_pause_button.show()
	for i in 5:
		if engine.frets >> i & 1:
			engine.release(i, _song_time())
	_fingers.clear()
	_paused = false
	if _speed_changed:
		_speed_changed = false
		_repeat(true)
	elif not _repeating:
		music.begin(music.time - 2.0)


func _create_menu() -> Control:
	var backdrop := ColorRect.new()
	backdrop.theme = Style.build_theme()
	backdrop.color = Color(0.055, 0.047, 0.086, 0.88)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 340
	column.add_theme_constant_override("separation", 12)
	center.add_child(column)
	column.add_child(Style.title("PAUSED"))
	var first_button := Style.button("RESUME", resume, true)
	first_button.name = "Resume"
	column.add_child(first_button)
	if practice:
		column.add_child(_speed_row())
		column.add_child(Style.button("REPEAT_SECTION",
			func() -> void:
				_speed_changed = true
				resume()))
		column.add_child(Style.button("CHANGE_SECTION", change_section.emit))
	else:
		column.add_child(Style.button("RESTART", restart.emit))
	column.add_child(Style.button("SETTINGS", _open_settings))
	column.add_child(Style.button("CHOOSE_ANOTHER", quit_requested.emit))
	return backdrop


## Slower, current speed and faster. It changes when the game goes on.
func _speed_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var figure := Style.label("", 20, Style.ACCENT, 600)
	figure.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	figure.autowrap_mode = TextServer.AUTOWRAP_OFF
	figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var show_speed := func() -> void: figure.text = "%d %%" % roundi(practice.speed * 100)
	var change := func(steps: int) -> void:
		practice.change_speed(steps)
		_speed_changed = true
		show_speed.call()
	row.add_child(Style.button("SLOWER", change.bind(-1)))
	row.add_child(figure)
	row.add_child(Style.button("FASTER_BUTTON", change.bind(1)))
	row.visibility_changed.connect(show_speed)
	show_speed.call()
	return row
