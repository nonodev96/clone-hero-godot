extends Control
## Game screens: songs, settings, results and the play session.

var songs: Array[Song] = []
var selected := 0
var instrument := ""
var difficulty := "Medium"
var game: GameSession

var _screen: Control
var _notice: PanelContainer
var _last_notice := 0
var _was_portrait := false


func _ready() -> void:
	Texts.setup()
	Settings.load_all()
	Input.use_accumulated_input = false  # each press arrives as soon as it happens
	get_tree().root.theme = Style.build_theme()
	get_tree().root.size_changed.connect(_on_size_changed)
	get_tree().root.files_dropped.connect(_on_files_dropped)
	_update_scale()
	songs = Library.load_all()
	show_songs()


func _is_portrait() -> bool:
	var dimensions := get_tree().root.size
	return dimensions.x < dimensions.y


## In portrait, or on a phone in landscape, the interface gets bigger.
func _update_scale() -> void:
	var window := get_tree().root
	var score := Vector2(window.size) / DisplayServer.screen_get_scale()
	var base := Vector2i(480, 800)
	if not _is_portrait():
		base = Vector2i(1120, 630) if score.y > 500 else Vector2i(860, 480)
	if window.content_scale_size != base:
		window.content_scale_size = base


func _on_size_changed() -> void:
	_update_scale()
	if _was_portrait != _is_portrait() and game == null and _screen and _screen.name == "Songs":
		show_songs()
	_was_portrait = _is_portrait()


func _switch_to(new_screen: Control, entry_name: String) -> void:
	_was_portrait = _is_portrait()
	if _screen:
		_screen.queue_free()
		_screen.name = "Previous"
	new_screen.name = entry_name
	new_screen.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_screen = new_screen
	add_child(new_screen)


func notify_player(text_value: String, error := false, seconds := 5.0) -> void:
	if _notice:
		_notice.queue_free()
	_notice = PanelContainer.new()
	_notice.add_theme_stylebox_override("panel", Style.box(Color("ef4444") if error else Style.BONE, 10, 18))
	var label := Style.label(text_value, 17, Color.WHITE if error else Style.BACKGROUND, 600)
	label.custom_minimum_size.x = minf(420, size.x - 90)
	_notice.add_child(label)
	_notice.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM, PRESET_MODE_MINSIZE, 24)
	_notice.grow_vertical = GROW_DIRECTION_BEGIN
	_notice.grow_horizontal = GROW_DIRECTION_BOTH
	_notice.z_index = 10
	add_child(_notice)
	_last_notice += 1
	var this_notice := _last_notice
	await get_tree().create_timer(seconds).timeout
	if this_notice == _last_notice and _notice:
		_notice.queue_free()
		_notice = null


# --- Songs ----------------------------------------------------------------

## Scrollable page with margins. Returns [root, column].
func _page(max_width := 1040.0) -> Array:
	var scroller := ScrollContainer.new()
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroller.follow_focus = true
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.size_flags_vertical = SIZE_EXPAND_FILL
	var adjust := func() -> void:
		var side := int(maxf((scroller.size.x - max_width) / 2, 24))
		margin.add_theme_constant_override("margin_left", side)
		margin.add_theme_constant_override("margin_right", side)
	scroller.resized.connect(adjust)
	for side: String in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 28)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	margin.add_child(column)
	scroller.add_child(margin)
	return [scroller, column]


func show_songs() -> void:
	selected = clampi(selected, 0, songs.size() - 1)
	var page := _page()
	var column: VBoxContainer = page[1]
	var header := HBoxContainer.new()
	column.add_child(header)
	var logo := Logo.new()
	logo.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(logo)
	var settings_button := Style.button("SETTINGS", show_settings)
	settings_button.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(settings_button)

	var body := BoxContainer.new()
	body.vertical = _is_portrait()
	body.add_theme_constant_override("separation", 24)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(body)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	body.add_child(list)
	var group := ButtonGroup.new()
	for i in songs.size():
		list.add_child(_song_card(i, group))
	var open_song := Style.button("OPEN_SONG", _choose_files)
	list.add_child(open_song)
	list.add_child(Style.label("OPEN_SONG_HELP", 14, Style.DIM))

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.15
	panel.size_flags_vertical = SIZE_SHRINK_BEGIN
	panel.name = "Detail"
	body.add_child(panel)
	_fill_detail(panel)
	_switch_to(page[0], "Songs")


func _song_card(i: int, group: ButtonGroup) -> Button:
	var song := songs[i]
	var card := Button.new()
	card.toggle_mode = true
	card.button_group = group
	card.button_pressed = i == selected
	card.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	card.alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card.custom_minimum_size.y = 62
	card.text = "%s\n%s · %d:%02d" % [
		song.title, song.artist if song.artist else "—",
		int(song.duration) / 60, int(song.duration) % 60,
	]
	card.pressed.connect(
		func() -> void:
			selected = i
			_fill_detail(_screen.find_child("Detail", true, false))
	)
	return card


func _fill_detail(panel: PanelContainer) -> void:
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	var song := songs[selected]
	var p := song.chart
	if instrument not in p.instruments():
		instrument = p.instruments()[0]
	var levels := p.difficulties(instrument)
	if difficulty not in levels:
		difficulty = levels[0]
	var track := p.track_for(instrument, difficulty)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	var title := Style.title(song.title)
	title.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	column.add_child(title)
	var data_bytes: Array[String] = []
	if song.artist:
		data_bytes.append(song.artist)
	if song.charter:
		data_bytes.append(tr("CHARTED_BY") % song.charter)
	data_bytes.append(tr("NOTES") % track.notes.size())
	column.add_child(Style.label(" · ".join(data_bytes), 16, Style.DIM))

	if p.instruments().size() > 1:
		column.add_child(Style.label("INSTRUMENT", 15, Style.DIM))
		column.add_child(_options(p.instruments(), instrument,
			func(value_text: String) -> void:
				instrument = value_text
				_fill_detail(panel)))
	column.add_child(Style.label("DIFFICULTY", 15, Style.DIM))
	column.add_child(_options(levels, difficulty,
		func(value_text: String) -> void:
			difficulty = value_text
			_fill_detail(panel)))

	var play_button := Style.button("PLAY", begin.bind(false), true)
	play_button.custom_minimum_size.y = 58
	play_button.add_theme_font_size_override("font_size", 22)
	column.add_child(play_button)
	column.add_child(Style.button("DEMO", begin.bind(true)))

	var mode := CheckButton.new()
	mode.text = "STRUMLESS"
	mode.button_pressed = Settings.strumless
	column.add_child(mode)
	var help := Style.label("", 15, Style.DIM)
	column.add_child(help)
	var explain := func() -> void:
		var fret_keys := " ".join(["fret_1", "fret_2", "fret_3", "fret_4", "fret_5"].map(Settings.key_for))
		help.text = tr("STRUMLESS_HELP" if Settings.strumless else "STRUM_HELP")
		if not DisplayServer.is_touchscreen_available():
			var text_value := tr("FRET_KEYS") % fret_keys
			if not Settings.strumless:
				text_value += " · " + tr("STRUM_KEY") % Settings.key_for("strum_down")
			help.text += "\n" + text_value + " · Star Power: " + Settings.key_for("star_power")
	explain.call()
	mode.toggled.connect(
		func(active: bool) -> void:
			Settings.strumless = active
			Settings.save_all()
			explain.call()
	)

	var record := Settings.record(song, track)
	if record:
		column.add_child(Style.label(tr("BEST") % Style.thousands(record), 16, Style.ACCENT, 600))
	if song.user_added:
		var remove_button := Button.new()
		remove_button.text = "REMOVE"
		remove_button.custom_minimum_size.y = 50
		remove_button.pressed.connect(
			func() -> void:
				if remove_button.text == "REMOVE":
					remove_button.text = "REMOVE_CONFIRM"
					return
				Library.remove_button(song.folder)
				songs.erase(song)
				show_songs()
		)
		column.add_child(remove_button)
	if not DisplayServer.is_touchscreen_available():
		play_button.grab_focus.call_deferred()


func _options(values: Array[String], current: String, on_choose: Callable) -> Control:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	var group := ButtonGroup.new()
	for value_text in values:
		var button := Button.new()
		button.text = value_text
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = value_text == current
		button.custom_minimum_size = Vector2(84, 46)
		button.pressed.connect(func() -> void: on_choose.call_deferred(value_text))
		row.add_child(button)
	return row


# --- Opening songs --------------------------------------------------------

func _choose_files() -> void:
	if OS.has_feature("web"):
		Web.pick_files(
			notify_player.bind("OPENING", false, 60.0),
			func(files: Dictionary[String, PackedByteArray]) -> void:
				_on_imported(Library.import_files(files))
		)
		return
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	dialog.use_native_dialog = true
	dialog.filters = PackedStringArray(["*.zip,*.sng,*.chart,*.mid,*.ini,*.ogg,*.mp3,*.wav;Clone Hero"])
	dialog.files_selected.connect(_on_files_dropped)
	dialog.visibility_changed.connect(func() -> void: if not dialog.visible: dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered_ratio(0.8)


func _on_files_dropped(paths: PackedStringArray) -> void:
	if game:
		return
	notify_player("OPENING", false, 60.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_on_imported(Library.import_paths(paths))


func _on_imported(result: Dictionary) -> void:
	if result.saved.is_empty():
		notify_player(result.error, true, 8.0)
		return
	songs = Library.load_all()
	for i in songs.size():
		if songs[i].folder == result.saved[0]:
			selected = i
	if game == null:
		show_songs()
	var count: int = result.saved.size()
	notify_player(tr("SONG_ADDED") if count == 1 else tr("SONGS_ADDED") % count)


# --- Play session ---------------------------------------------------------

func begin(demo: bool) -> void:
	if game:
		return
	var song := songs[selected]
	notify_player("LOADING", false, 60.0)
	game = GameSession.new()
	game.song = song
	game.track = song.chart.track_for(instrument, difficulty)
	game.demo = demo
	game.quit_requested.connect(_close_game.bind(true))
	game.restart.connect(
		func() -> void:
			_close_game(false)
			begin(demo)
	)
	game.finished.connect(_on_finished)
	# Two frames so the notice is visible before audio loading keeps the CPU busy.
	await get_tree().process_frame
	await get_tree().process_frame
	if not await game.music.load_all(song, instrument):
		game.music.free()
		game.hud.free()
		game.stage.free()
		game.free()
		game = null
		notify_player("ERROR_AUDIO", true, 8.0)
		return
	if _notice:
		_notice.queue_free()
		_notice = null
	_screen.hide()
	get_tree().root.add_child(game)


func _close_game(go_back: bool) -> void:
	game.queue_free()
	game = null
	if go_back:
		show_songs()


func _on_finished(engine: RhythmEngine) -> void:
	var song := game.song
	var track := game.track
	var demo := game.demo
	_close_game(false)
	if demo:
		show_songs()
		return
	show_result(song, track, engine)


func show_result(song: Song, track: Chart.Track, engine: RhythmEngine) -> void:
	var record := Settings.submit_score(song, track, int(engine.score))
	var page := _page(560)
	var column: VBoxContainer = page[1]
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_vertical = SIZE_EXPAND_FILL
	var title := Style.title(song.title)
	title.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	column.add_child(title)
	column.add_child(Style.label("%s · %s" % [tr(track.instrument), tr(track.difficulty)], 17, Style.DIM))
	var stars := StarRow.new()
	stars.count = int(engine.stars())
	column.add_child(stars)
	var score := Style.label(Style.thousands(int(engine.score)), 60, Style.BONE, 700)
	column.add_child(score)
	if record:
		column.add_child(Style.label("NEW_RECORD", 18, Style.ACCENT, 600))
	var total := track.notes.size()
	var rows := [
		["NOTES_HIT", "%d / %d (%d %%)" % [engine.hits, total, int(100.0 * engine.hits / total)]],
		["BEST_STREAK", str(engine.best_streak)],
		["OVERSTRUMS", str(engine.overstrums)],
	]
	if not track.phrases.is_empty():
		rows.append(["PHRASES", "%d / %d" % [engine.phrases_done, track.phrases.size()]])
	for row: Array in rows:
		var line := HBoxContainer.new()
		var entry_name := Style.label(row[0], 18, Style.DIM)
		entry_name.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(entry_name)
		var value_text := Style.label(row[1], 18, Style.BONE, 600)
		value_text.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.add_child(value_text)
		column.add_child(line)
	var other := Style.button("RESTART", begin.bind(false), true)
	column.add_child(other)
	column.add_child(Style.button("CHOOSE_ANOTHER", show_songs))
	_switch_to(page[0], "Results")
	# No immediate focus, so a late strum doesn't skip the screen.
	await get_tree().create_timer(1.0).timeout
	if is_instance_valid(other) and not DisplayServer.is_touchscreen_available():
		other.grab_focus()


# --- Settings -------------------------------------------------------------

func show_settings() -> void:
	var page := _page(640)
	var column: VBoxContainer = page[1]
	var header := HBoxContainer.new()
	var title := Style.title("SETTINGS")
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var go_back := Style.button("BACK", show_songs)
	header.add_child(go_back)
	column.add_child(header)

	# Further right is faster: notes stay in view for less time.
	_add_slider(column, "NOTE_SPEED", 0.7, 2.5, 0.1, 3.2 - Settings.note_speed,
		func(v: float) -> String: return "%.1f s" % (3.2 - v),
		func(v: float) -> void: Settings.note_speed = 3.2 - v)
	_add_slider(column, "AUDIO_DELAY", -100, 400, 5, Settings.calibration,
		func(v: float) -> String: return "%d ms" % v,
		func(v: float) -> void: Settings.calibration = int(v))
	column.add_child(Style.button("CALIBRATE", _calibrate))
	var percentage := func(v: float) -> String: return "%d %%" % (v * 100)
	_add_slider(column, "MUSIC_VOLUME", 0, 1, 0.05, Settings.music_volume, percentage,
		func(v: float) -> void: Settings.music_volume = v)
	_add_slider(column, "EFFECTS_VOLUME", 0, 1, 0.05, Settings.effects_volume, percentage,
		func(v: float) -> void: Settings.effects_volume = v)
	var left_handed := CheckButton.new()
	left_handed.text = "LEFT_HANDED"
	left_handed.button_pressed = Settings.left_handed
	left_handed.toggled.connect(
		func(active: bool) -> void:
			Settings.left_handed = active
			Settings.save_all()
	)
	column.add_child(left_handed)
	column.add_child(Style.label("LANGUAGE", 18))
	var names: Array[String] = ["Español", "English"]
	column.add_child(_options(names, names[0 if Settings.language == "es" else 1],
		func(value_text: String) -> void:
			Settings.language = "es" if value_text == "Español" else "en"
			Settings.save_all()
			show_settings()))

	column.add_child(Style.label("CONTROLS", 24, Style.BONE, 700))
	column.add_child(Style.label("CONTROLS_HELP", 16, Style.DIM))
	for action in Settings.ACTIONS:
		var button := Button.new()
		button.custom_minimum_size.y = 46
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = _control_text(action)
		button.pressed.connect(
			func() -> void:
				var capture := InputCapture.new()
				button.text = "%s:  %s" % [tr(action), tr("PRESS_ANY")]
				capture.captured.connect(
					func(code: String) -> void:
						Settings.bind_control(action, code)
						show_settings.call_deferred()
				)
				button.add_child(capture)
		)
		column.add_child(button)
	column.add_child(Style.button("RESET_CONTROLS",
		func() -> void:
			Settings.reset_controls()
			show_settings()))
	var scroll := 0
	if _screen and _screen.name == "Settings":
		scroll = (_screen as ScrollContainer).scroll_vertical
	_switch_to(page[0], "Settings")
	if scroll:
		await get_tree().process_frame
		await get_tree().process_frame
		if is_instance_valid(page[0]):
			page[0].scroll_vertical = scroll


func _control_text(action: String) -> String:
	return "%s:  %s" % [tr(action), " · ".join(Settings.controls[action].map(Settings.control_name))]


func _add_slider(
	column: Control, entry_name: String, minimum: float, maximum: float, step_size: float, value_text: float,
	show_value: Callable, on_change: Callable
) -> void:
	var block := VBoxContainer.new()
	column.add_child(block)
	var row := HBoxContainer.new()
	block.add_child(row)
	var label := Style.label(entry_name)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(label)
	var figure := Style.label(show_value.call(value_text), 18, Style.ACCENT, 600)
	figure.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(figure)
	var bar := HSlider.new()
	bar.min_value = minimum
	bar.max_value = maximum
	bar.step = step_size
	bar.value = value_text
	bar.custom_minimum_size.y = 34
	bar.value_changed.connect(
		func(v: float) -> void:
			figure.text = show_value.call(v)
			on_change.call(v)
			Settings.save_all()
	)
	block.add_child(bar)


func _calibrate() -> void:
	var calibrator := Calibrator.new()
	calibrator.finished.connect(
		func(milliseconds: int, reliable: bool) -> void:
			if reliable:
				Settings.calibration = clampi(milliseconds, -100, 400)
				Settings.save_all()
				notify_player(tr("CALIBRATE_OK") % Settings.calibration)
			else:
				notify_player("CALIBRATE_UNEVEN", true)
			show_settings()
	)
	_switch_to(calibrator, "Calibrator")


## Waits for the next key, button or axis and returns its control code.
class InputCapture:
	extends Node
	signal captured(code: String)
	var _since := Time.get_ticks_msec()

	func _input(event: InputEvent) -> void:
		if event is InputEventJoypadMotion and absf(event.axis_value) < 0.7:
			return
		if event is InputEventJoypadMotion and Time.get_ticks_msec() - _since < 300:
			return  # an axis that rests at one end
		if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
			if event is InputEventJoypadMotion or event.is_pressed() and not event.is_echo():
				set_process_input(false)
				captured.emit(Settings.code(event))


class Logo:
	extends Control

	func _init() -> void:
		custom_minimum_size = Vector2(200, 84)

	func _draw() -> void:
		var letter := Style.font_for(700)
		draw_string(letter, Vector2(0, 40), "Trastea", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Style.BONE)
		var width := letter.get_string_size("Trastea", HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
		for i in 5:
			var x := width * (i + 0.5) / 5
			draw_rect(Rect2(x - width * 0.085, 52, width * 0.17, 6), Stage.COLORS[i])
		draw_string(Style.font_for(400), Vector2(0, 80), tr("TAGLINE"), HORIZONTAL_ALIGNMENT_LEFT, size.x, 15, Style.DIM)


class StarRow:
	extends Control
	var count := 0

	func _init() -> void:
		custom_minimum_size.y = 54

	func _draw() -> void:
		for i in 5:
			var color := Color("fde047") if count >= 6 else Style.BONE
			if i >= count:
				color = Style.LINE
			draw_colored_polygon(Style.star_points(Vector2(25 + i * 54, 27), 24), color)
