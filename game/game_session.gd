class_name GameSession
extends Node
## A play session: ties together music, rules, neck and controls.

signal finished(engine: RhythmEngine)
signal quit_requested
signal restart

const LEAD_IN := 3.0  # minimum seconds before the first note

var song: Song
var track: Chart.Track
var demo := false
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
var _muted := false
var _event_age := 0.0
var _miss_sound := AudioStreamPlayer.new()
var _star_sound := AudioStreamPlayer.new()


func _ready() -> void:
	engine = RhythmEngine.new(song.chart, track)
	engine.strumless = Settings.strumless
	if demo:
		_bot = Bot.new(engine)
	stage.setup(engine, song.duration)
	add_child(stage)
	var layer_name := CanvasLayer.new()
	add_child(layer_name)
	hud.engine = engine
	hud.demo = demo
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
	_end = song.duration + 1.5
	music.set_instrument_audible(true)
	music.begin(minf(track.notes[0].time - LEAD_IN, -1.0))


func _exit_tree() -> void:
	if Settings.quality == "auto" and Settings.auto_level != Quality.level:
		Settings.write("auto_level", Quality.level)
	music.set_instrument_audible(true)


func _on_note_hit(index: int, offset: float) -> void:
	hud.judge(offset, track.notes[index].kind != Chart.Kind.STRUM)
	stage.flash(track.notes[index])
	_vibrate(15)
	if _muted:
		_muted = false
		music.set_instrument_audible(true)
	if engine.streak in [50, 100] or engine.streak > 0 and engine.streak % 200 == 0:
		hud.notify_player(tr("STREAK") % engine.streak)


func _on_note_missed(index: int) -> void:
	_mute_instrument()
	_vibrate(60)
	stage.flash_miss(track.notes[index].frets)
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
	if _paused:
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
	hud.progress = clampf(time / song.duration, 0.0, 1.0)
	hud.message_point = stage.message_point()
	hud.render(delta)
	if time > _end and not _finished:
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
	if _paused or demo:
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
	if _paused or demo:
		return
	if not event.pressed:
		if _fingers.has(event.index):
			var fret := _fingers[event.index]
			_fingers.erase(event.index)
			if not _fingers.values().has(fret):
				engine.release(fret, _song_time())
		return
	if hud.star_power_area().has_point(event.position):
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
	column.custom_minimum_size.x = 300
	column.add_theme_constant_override("separation", 12)
	center.add_child(column)
	column.add_child(Style.title("PAUSED"))
	var first_button := Style.button("RESUME", resume, true)
	first_button.name = "Resume"
	column.add_child(first_button)
	column.add_child(Style.button("RESTART", restart.emit))
	column.add_child(Style.button("SETTINGS", _open_settings))
	column.add_child(Style.button("CHOOSE_ANOTHER", quit_requested.emit))
	return backdrop
