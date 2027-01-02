class_name SettingsScreen
extends Control
## Settings, in sections, next to a live preview of the neck. It opens from the song list
## and from the pause menu.

signal closed

## Each section: key, drawing and the preferences that "restore" puts back.
const SECTIONS := [
	["SECTION_IMAGE", "image", ["quality", "resolution", "antialiasing", "bloom", "show_fps"]],
	["SECTION_NECK", "neck", ["palette", "note_speed", "note_size", "camera", "neck", "neck_opacity", "beat_lines", "left_handed"]],
	["SECTION_EFFECTS", "effects", ["hit_effects", "sparks", "lane_light", "miss_light", "background", "background_light"]],
	["SECTION_HUD", "hud", ["hud_size", "show_score", "show_progress", "show_notices", "show_timing", "show_offset"]],
	["SECTION_SOUND", "sound", ["music_volume", "instrument_volume", "effects_volume", "miss_sound", "mute_on_miss"]],
	["SECTION_GAME", "game", ["margin", "auto_star_power", "power_button", "strumless", "vibration"]],
	["CONTROLS", "controls", []],
]

## Kept so it opens where it was left.
static var _section := 0

var _page: VBoxContainer
var _scroller: ScrollContainer
var _message: Label
var _portrait := false
var _tabs: Array[Widgets.Tab] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	resized.connect(
		func() -> void:
			if _portrait != (size.x < size.y):
				_build.call_deferred()
	)
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_tabs.clear()
	_portrait = size.x < size.y
	var background := ColorRect.new()
	background.color = Style.BACKGROUND
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16 if _portrait or size.y < 560 else 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Style.title("SETTINGS")
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var back := Style.button("BACK", closed.emit, true)
	back.custom_minimum_size.x = 110
	header.add_child(back)

	var body := BoxContainer.new()
	body.vertical = _portrait
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14 if _portrait else 22)
	column.add_child(body)
	var preview := _create_preview()
	var tabs := _create_tabs()
	_scroller = ScrollContainer.new()
	_scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroller.scroll_deadzone = 12
	_scroller.follow_focus = true
	_scroller.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroller.size_flags_vertical = SIZE_EXPAND_FILL
	# Room for the scroll bar and for the focus frame.
	var inner := MarginContainer.new()
	inner.size_flags_horizontal = SIZE_EXPAND_FILL
	inner.add_theme_constant_override("margin_right", 12)
	for side: String in ["margin_left", "margin_top", "margin_bottom"]:
		inner.add_theme_constant_override(side, 4)
	_scroller.add_child(inner)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 12)
	inner.add_child(_page)
	if _portrait:
		preview.custom_minimum_size.y = size.y * 0.3
	else:
		preview.size_flags_horizontal = SIZE_EXPAND_FILL
		_scroller.size_flags_stretch_ratio = 1.1
	for node: Control in ([preview, tabs, _scroller] if _portrait else [tabs, _scroller, preview]):
		body.add_child(node)
	_fill()
	if not DisplayServer.is_touchscreen_available():
		_tabs[_section].grab_focus.call_deferred()


## The live image, cut with round corners.
func _create_preview() -> Control:
	var frame := PanelContainer.new()
	var box := Style.box(Color.BLACK, 16, 0)
	frame.add_theme_stylebox_override("panel", box)
	frame.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	frame.add_child(Preview.new())
	return frame


func _create_tabs() -> Control:
	var list := BoxContainer.new()
	list.vertical = not _portrait
	list.add_theme_constant_override("separation", 0 if _portrait else 4)
	var group := ButtonGroup.new()
	for i in SECTIONS.size():
		var tab := Widgets.Tab.new(SECTIONS[i][0], SECTIONS[i][1], _portrait)
		tab.button_group = group
		tab.button_pressed = i == _section
		tab.pressed.connect(
			func() -> void:
				_section = i
				_fill()
				_scroller.scroll_vertical = 0
		)
		_tabs.append(tab)
		list.add_child(tab)
	if _portrait:
		return list
	var scroller := ScrollContainer.new()
	scroller.scroll_deadzone = 12
	scroller.follow_focus = true
	scroller.add_child(list)
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroller.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroller.custom_minimum_size.x = 186
	return scroller


func _fill() -> void:
	for child in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	match SECTIONS[_section][1]:
		"image": _fill_image()
		"neck": _fill_neck()
		"effects": _fill_effects()
		"hud": _fill_hud()
		"sound": _fill_sound()
		"game": _fill_game()
		"controls": _fill_controls()
	var keys: Array = SECTIONS[_section][2]
	if not keys.is_empty():
		_page.add_child(_plain_button("RESET_SECTION",
			func() -> void:
				Settings.reset(keys)
				_fill()))


## Fills the section again without moving the page.
func _refresh() -> void:
	var scroll := _scroller.scroll_vertical
	_fill()
	await get_tree().process_frame
	if is_instance_valid(_scroller):
		_scroller.scroll_vertical = scroll


# --- Sections -------------------------------------------------------------

func _fill_image() -> void:
	_choices("QUALITY", "quality", ["auto", "low", "medium", "high", "ultra"],
		func(value: String) -> String: return "QUALITY_" + value.to_upper(),
		func() -> void:
			# Choosing it again gives the best quality another chance.
			if Settings.quality == "auto":
				Quality.reset()
				Settings.write("auto_level", -1)
			_refresh())
	_page.add_child(Style.label("QUALITY_HELP_" + Settings.quality.to_upper(), 15, Style.DIM))
	# Touching any of these starts from what is being used now.
	var values := Quality.current()
	var customize := func(key: String, value: Variant) -> void:
		var was_custom := Settings.quality == "custom"
		if not was_custom:
			Settings.antialiasing = values[0]
			Settings.resolution = values[1]
			Settings.bloom = values[2]
			Settings.quality = "custom"
		Settings.write(key, value)
		if not was_custom:
			_mark_custom()
	_slider("RESOLUTION", 0.5, 2.0, 0.05, values[1], 1.0, _percentage,
		func(v: float) -> void: customize.call("resolution", v))
	var modes: Array[String] = ["ANTIALIASING_OFF", "2×", "4×", "8×"]
	_options("ANTIALIASING", modes, modes[values[0]],
		func(mode: String) -> void: customize.call("antialiasing", modes.find(mode)))
	_page.add_child(Widgets.Toggle.new("BLOOM", values[2],
		func(active: bool) -> void: customize.call("bloom", active)))
	if not OS.has_feature("web") or JavaScriptBridge.eval("!!document.fullscreenEnabled"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		_page.add_child(Widgets.Toggle.new("FULL_SCREEN", full,
			func(active: bool) -> void:
				DisplayServer.window_set_mode(
					DisplayServer.WINDOW_MODE_FULLSCREEN if active else DisplayServer.WINDOW_MODE_WINDOWED)))
	_toggle("SHOW_FPS", "show_fps")
	_page.add_child(Style.label("LANGUAGE"))
	var names: Array[String] = ["Español", "English"]
	_page.add_child(_choice_row(names, names[0 if Settings.language == "es" else 1],
		func(value: String) -> void:
			Settings.write("language", "es" if value == "Español" else "en")
			_build.call_deferred()))


## Unselects the preset and explains it, without touching the control being dragged.
func _mark_custom() -> void:
	for button: Widgets.Choice in _page.get_child(0).find_children("*", "Button", true, false):
		button.button_group = null
		button.button_pressed = false
		button.queue_redraw()
	(_page.get_child(1) as Label).text = "QUALITY_HELP_CUSTOM"


func _fill_neck() -> void:
	var block := _block("PALETTE")
	var flow := _flow()
	block.add_child(flow)
	var group := ButtonGroup.new()
	for value: String in Settings.CHOICES.palette:
		var button := Widgets.Choice.new("PALETTE_" + value.to_upper(), Stage.palette(value))
		button.button_group = group
		button.button_pressed = Settings.palette == value
		button.pressed.connect(func() -> void: Settings.write("palette", value))
		flow.add_child(button)
	# Further right is faster: notes stay in view for less time.
	_slider("NOTE_SPEED", 0.7, 2.5, 0.1, 3.2 - Settings.note_speed, 1.7,
		func(v: float) -> String: return "%.1f s" % (3.2 - v),
		func(v: float) -> void: Settings.write("note_speed", 3.2 - v))
	_amount("NOTE_SIZE", "note_size", 0.05)
	_slider("CAMERA", -1.0, 1.0, 0.1, Settings.camera, 0.0,
		func(v: float) -> String: return tr("CAMERA_LOW" if v < -0.05 else "CAMERA_HIGH" if v > 0.05 else "CAMERA_NORMAL"),
		func(v: float) -> void: Settings.write("camera", v))
	_choices("NECK", "neck", Settings.CHOICES.neck, func(value: String) -> String: return "NECK_" + value.to_upper())
	_amount("NECK_OPACITY", "neck_opacity", 0.05)
	_toggle("BEAT_LINES", "beat_lines")
	_toggle("LEFT_HANDED", "left_handed")


func _fill_effects() -> void:
	_amount("HIT_EFFECTS", "hit_effects", 0.1)
	_amount("SPARKS", "sparks", 0.1)
	_toggle("LANE_LIGHT", "lane_light")
	_toggle("MISS_LIGHT", "miss_light")
	_choices("BACKDROP", "background", Settings.CHOICES.background,
		func(value: String) -> String: return "BACKDROP_" + value.to_upper())
	_amount("BACKDROP_LIGHT", "background_light", 0.1)


func _fill_hud() -> void:
	_amount("HUD_SIZE", "hud_size", 0.05)
	_toggle("SHOW_SCORE", "show_score")
	_toggle("SHOW_PROGRESS", "show_progress")
	_toggle("SHOW_NOTICES", "show_notices")
	_toggle("SHOW_TIMING", "show_timing")
	_toggle("SHOW_OFFSET", "show_offset")


func _fill_sound() -> void:
	_amount("MUSIC_VOLUME", "music_volume", 0.05)
	_amount("INSTRUMENT_VOLUME", "instrument_volume", 0.05)
	_amount("EFFECTS_VOLUME", "effects_volume", 0.05)
	_toggle("MISS_SOUND", "miss_sound")
	_toggle("MUTE_ON_MISS", "mute_on_miss")
	_slider("AUDIO_DELAY", -100, 400, 5, Settings.calibration, 0,
		func(v: float) -> String: return "%d ms" % v,
		func(v: float) -> void: Settings.write("calibration", int(v)))
	_message = Style.label("AUDIO_DELAY_HELP", 15, Style.DIM)
	_page.add_child(_message)
	_page.add_child(_plain_button("CALIBRATE", _calibrate))


func _fill_game() -> void:
	_choices("MARGIN", "margin", Settings.CHOICES.margin,
		func(value: String) -> String: return "MARGIN_" + value.to_upper(), _refresh)
	_page.add_child(Style.label("MARGIN_HELP_" + Settings.margin.to_upper(), 15, Style.DIM))
	_toggle("AUTO_STAR_POWER", "auto_star_power")
	_page.add_child(Style.label("AUTO_STAR_POWER_HELP", 15, Style.DIM))
	if DisplayServer.is_touchscreen_available():
		_choices("POWER_BUTTON", "power_button", Settings.CHOICES.power_button,
			func(value: String) -> String: return "POWER_BUTTON_" + value.to_upper())
	_toggle("STRUMLESS", "strumless")
	_page.add_child(Style.label("STRUMLESS_NOTE", 15, Style.DIM))
	if DisplayServer.is_touchscreen_available():
		_toggle("VIBRATION", "vibration")


func _fill_controls() -> void:
	_page.add_child(Style.label("CONTROLS_HELP", 16, Style.DIM))
	var colors := Stage.palette(Settings.palette)
	for i in Settings.ACTIONS.size():
		var action := Settings.ACTIONS[i]
		var button := _plain_button("", Callable())
		button.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = "%s:  %s" % [tr(action), " · ".join(Settings.controls[action].map(Settings.control_name))]
		if i < 5:
			var box := Style.box(Style.PANEL_RAISED, 12, 16, colors[i])
			box.set_border_width_all(0)
			box.border_width_left = 6
			button.add_theme_stylebox_override("normal", box)
		button.pressed.connect(
			func() -> void:
				if button.get_child_count():
					return
				var capture := InputCapture.new()
				button.text = "%s:  %s" % [tr(action), tr("PRESS_ANY")]
				capture.captured.connect(
					func(code: String) -> void:
						Settings.bind_control(action, code)
						_refresh.call_deferred()
				)
				button.add_child(capture)
		)
		_page.add_child(button)
	_page.add_child(_plain_button("RESET_CONTROLS",
		func() -> void:
			Settings.reset_controls()
			_refresh()))


func _calibrate() -> void:
	var cover := ColorRect.new()
	cover.color = Style.BACKGROUND
	cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(cover)
	var calibrator := Calibrator.new()
	calibrator.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cover.add_child(calibrator)
	calibrator.finished.connect(
		func(milliseconds: int, reliable: bool) -> void:
			cover.queue_free()
			if reliable:
				Settings.write("calibration", clampi(milliseconds, -100, 400))
			await _refresh()
			_message.text = tr("CALIBRATE_OK") % Settings.calibration if reliable else tr("CALIBRATE_UNEVEN")
			_message.add_theme_color_override("font_color", Style.ACCENT if reliable else Color("f87171"))
	)


# --- Pieces ---------------------------------------------------------------

func _percentage(v: float) -> String:
	return "%d %%" % roundi(v * 100)


func _block(key: String) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 6)
	block.add_child(Style.label(key))
	_page.add_child(block)
	return block


func _flow() -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	return flow


func _plain_button(key: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.custom_minimum_size.y = 50
	button.mouse_filter = MOUSE_FILTER_PASS
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if on_press.is_valid():
		button.pressed.connect(on_press)
	return button


func _toggle(key: String, preference: String) -> void:
	_page.add_child(Widgets.Toggle.new(key, Settings.read(preference),
		func(active: bool) -> void: Settings.write(preference, active)))


## Slider for a preference shown as a percentage.
func _amount(key: String, preference: String, step_size: float) -> void:
	var limits: Array = Settings.RANGES[preference]
	_slider(key, limits[0], limits[1], step_size, Settings.read(preference), Settings.default_for(preference),
		_percentage, func(v: float) -> void: Settings.write(preference, v))


func _slider(
	key: String, minimum: float, maximum: float, step_size: float, current: float,
	default_value: float, show_value: Callable, on_change: Callable
) -> void:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 0)
	_page.add_child(block)
	var row := HBoxContainer.new()
	block.add_child(row)
	var label := Style.label(key)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(label)
	var figure := Style.label(show_value.call(current), 18, Style.ACCENT, 600)
	figure.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(figure)
	var bar := Widgets.Bar.new(minimum, maximum, step_size, current, default_value)
	bar.value_changed.connect(
		func(v: float) -> void:
			figure.text = show_value.call(v)
			on_change.call(v)
	)
	block.add_child(bar)


func _choices(key: String, preference: String, values: Array, name_for: Callable, after := Callable()) -> void:
	var names: Array[String] = []
	names.assign(values.map(name_for))
	_options(key, names, name_for.call(Settings.read(preference)),
		func(chosen: String) -> void:
			Settings.write(preference, values[names.find(chosen)])
			if after.is_valid():
				after.call_deferred())


func _options(key: String, names: Array[String], current: String, on_choose: Callable) -> void:
	_block(key).add_child(_choice_row(names, current, on_choose))


func _choice_row(names: Array[String], current: String, on_choose: Callable) -> Control:
	var flow := _flow()
	var group := ButtonGroup.new()
	for entry_name in names:
		var button := Widgets.Choice.new(entry_name)
		button.button_group = group
		button.button_pressed = entry_name == current
		button.pressed.connect(func() -> void: on_choose.call(entry_name))
		flow.add_child(button)
	return flow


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
