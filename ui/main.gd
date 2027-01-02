extends Control
## Game screens: songs, settings, results and the play session.

## Milliseconds from which being early or late is worth mentioning.
const NOTICEABLE_OFFSET := 20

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
	var others := HBoxContainer.new()
	others.add_theme_constant_override("separation", 8)
	column.add_child(others)
	for button: Button in [Style.button("PRACTICE", show_practice), Style.button("DEMO", begin.bind(true))]:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		others.add_child(button)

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
	var mode := Widgets.Toggle.new("STRUMLESS", Settings.strumless,
		func(active: bool) -> void:
			Settings.write("strumless", active)
			explain.call()
	)
	column.add_child(mode)
	column.move_child(mode, help.get_index())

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
				Library.remove(song.folder)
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

func begin(demo: bool, practice: Practice = null) -> void:
	if game:
		return
	var song := songs[selected]
	notify_player("LOADING", false, 60.0)
	game = GameSession.new()
	game.song = song
	game.track = song.chart.track_for(instrument, difficulty)
	game.demo = demo
	game.practice = practice
	game.change_section.connect(
		func() -> void:
			_close_game(false)
			show_practice()
	)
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
	if not await game.prepare():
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
	var offset := roundi(engine.usual_offset() * 1000)
	if absi(offset) >= NOTICEABLE_OFFSET:
		column.add_child(_offset_notice(offset))
	var other := Style.button("RESTART", begin.bind(false), true)
	column.add_child(other)
	column.add_child(Style.button("CHOOSE_ANOTHER", show_songs))
	_switch_to(page[0], "Results")
	# No immediate focus, so a late strum doesn't skip the screen.
	await get_tree().create_timer(1.0).timeout
	if is_instance_valid(other) and not DisplayServer.is_touchscreen_available():
		other.grab_focus()


## Always being early or late usually comes from the delay of the sound, not from the player.
func _offset_notice(offset: int) -> Control:
	var panel := PanelContainer.new()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var text := Style.label(tr("USUALLY_LATE" if offset > 0 else "USUALLY_EARLY") % absi(offset), 17)
	column.add_child(text)
	column.add_child(Style.button("FIX_OFFSET",
		func() -> void:
			Settings.write("calibration", clampi(Settings.calibration + offset, -100, 400))
			text.text = tr("OFFSET_FIXED") % Settings.calibration
			column.get_child(-1).queue_free()))
	return panel


func show_practice() -> void:
	var song := songs[selected]
	var screen := PracticeScreen.new()
	screen.song = song
	screen.track = song.chart.track_for(instrument, difficulty)
	screen.closed.connect(show_songs)
	screen.chosen.connect(func(practice: Practice) -> void: begin(false, practice))
	_switch_to(screen, "Practice")


# --- Settings -------------------------------------------------------------

func show_settings() -> void:
	var screen := SettingsScreen.new()
	screen.closed.connect(show_songs)
	_switch_to(screen, "Settings")


class Logo:
	extends Control

	func _init() -> void:
		custom_minimum_size = Vector2(200, 84)

	func _draw() -> void:
		var colors := Stage.palette(Settings.palette)
		var letter := Style.font_for(700)
		draw_string(letter, Vector2(0, 40), "Trastea", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Style.BONE)
		var width := letter.get_string_size("Trastea", HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
		for i in 5:
			var x := width * (i + 0.5) / 5
			draw_rect(Rect2(x - width * 0.085, 52, width * 0.17, 6), colors[i])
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
