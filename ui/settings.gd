class_name Settings
## Preferences, controls and high scores, stored in user://settings.cfg.

const PATH := "user://settings.cfg"
const ACTIONS: Array[String] = [
	"fret_1", "fret_2", "fret_3", "fret_4", "fret_5",
	"strum_up", "strum_down", "star_power", "whammy", "pause",
]
## Each control is a string: "key:65", "button:0" or "axis:3:+".
## Buttons are those of an Xbox 360 guitar as Godot sees it.
const DEFAULTS := {
	"fret_1": ["key:65", "button:0"], "fret_2": ["key:83", "button:1"],
	"fret_3": ["key:74", "button:3"], "fret_4": ["key:75", "button:2"],
	"fret_5": ["key:76", "button:9"],
	"strum_up": ["key:4194320", "button:11"], "strum_down": ["key:4194322", "button:12"],
	"star_power": ["key:32", "button:4", "axis:3:+"], "whammy": ["key:4194325", "axis:2:+"],
	"pause": ["key:4194305", "button:6"],
}

## Limits of the numeric preferences.
const RANGES := {
	"note_speed": [0.6, 3.0], "calibration": [-300, 500],
	"music_volume": [0.0, 1.0], "effects_volume": [0.0, 1.0], "instrument_volume": [0.0, 1.0],
	"resolution": [0.5, 2.0], "antialiasing": [0, 3],
	"note_size": [0.8, 1.3], "camera": [-1.0, 1.0], "neck_opacity": [0.2, 1.0],
	"hit_effects": [0.0, 1.5], "sparks": [0.0, 2.0], "background_light": [0.0, 1.5],
	"hud_size": [0.7, 1.4],
}
## Values allowed for the preferences that are chosen from a list.
const CHOICES := {
	"quality": ["auto", "low", "medium", "high", "ultra", "custom"],
	"palette": ["classic", "colorblind", "neon", "pastel", "fire"],
	"neck": ["night", "wood", "carbon", "grid"],
	"margin": ["strict", "normal", "wide"],
	"power_button": ["right", "left"],
	"background": ["spotlights", "aurora", "stars", "plain"],
}
## Value of each preference before reading the file.
static var _defaults := {}

static var note_speed := 1.5  # seconds each note stays in view before it must be played
static var calibration := 0  # milliseconds
static var music_volume := 1.0
static var effects_volume := 1.0
static var left_handed := false
static var strumless := false
static var language := ""
## "custom" uses the three values that follow; the others are in Quality.
static var quality := "auto"
static var auto_level := -1  # where "auto" settled; -1 if it isn't known yet
static var resolution := 1.0  # share of the screen's own, for the 3D image
static var antialiasing := 2  # Viewport.MSAA
static var bloom := true
static var show_fps := false
static var palette := "classic"
static var note_size := 1.0
static var camera := 0.0  # from -1, low and close to the neck, to 1, seen from above
static var neck := "night"
static var neck_opacity := 0.95
static var beat_lines := true
static var hit_effects := 1.0
static var sparks := 1.0
static var lane_light := true
static var miss_light := true
static var background := "spotlights"
static var background_light := 1.0
static var hud_size := 1.0
static var show_score := true
static var show_progress := true
static var show_notices := true
static var show_timing := true
static var show_offset := false
static var instrument_volume := 1.0
static var miss_sound := true
static var mute_on_miss := true
static var auto_star_power := false
static var margin := "normal"
static var power_button := "right"
static var vibration := false
static var controls: Dictionary = DEFAULTS.duplicate(true)

## Goes up with every change, so whoever shows something knows when to update it.
static var revision := 0

static var _config := ConfigFile.new()


static func _names() -> Array:
	if _defaults.is_empty():
		for key: String in [
			"note_speed", "calibration", "music_volume", "effects_volume", "left_handed", "strumless",
			"language", "quality", "auto_level", "resolution", "antialiasing", "bloom", "show_fps", "palette",
			"note_size", "camera", "neck", "neck_opacity", "beat_lines", "hit_effects", "sparks",
			"lane_light", "miss_light", "background", "background_light", "hud_size", "show_score",
			"show_progress", "show_notices", "show_timing", "show_offset", "instrument_volume",
			"miss_sound", "mute_on_miss", "margin", "auto_star_power", "power_button", "vibration",
		]:
			_defaults[key] = read(key)
		_defaults.strumless = DisplayServer.is_touchscreen_available()
	return _defaults.keys()


static func default_for(key: String) -> Variant:
	return _defaults[key]


static func read(key: String) -> Variant:
	return (Settings as Script).get(key)


## Changes a preference and saves it. Values that make no sense are ignored or limited.
static func write(key: String, value: Variant) -> void:
	_assign(key, value)
	save_all()


static func _assign(key: String, value: Variant) -> void:
	var current: Variant = read(key)
	if current is float and value is int:
		value = float(value)
	if typeof(value) != typeof(current) or CHOICES.has(key) and value not in CHOICES[key]:
		return
	if RANGES.has(key):
		value = clamp(value, RANGES[key][0], RANGES[key][1])
	(Settings as Script).set(key, value)


static func reset(keys: Array) -> void:
	for key: String in keys:
		_assign(key, _defaults[key])
	save_all()


static func load_all() -> void:
	_config.load(PATH)
	for key: String in _names():
		_assign(key, _config.get_value("game", key, _defaults[key]))
	for action in ACTIONS:
		controls[action] = _config.get_value("controls", action, DEFAULTS[action]).duplicate()
	if language == "":
		language = "es" if OS.get_locale_language() in ["es", "ca", "gl", "eu"] else "en"
	Quality.reset(auto_level)
	apply()


static func apply() -> void:
	TranslationServer.set_locale(language)
	revision += 1
	_set_bus_volume("Music", music_volume)
	_set_bus_volume("Instrument", instrument_volume)
	_set_bus_volume("Effects", effects_volume * 0.7)


static func _set_bus_volume(bus: String, value_text: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), linear_to_db(maxf(value_text, 0.0001)))


static func save_all() -> void:
	for key: String in _names():
		_config.set_value("game", key, (Settings as Script).get(key))
	for action in ACTIONS:
		_config.set_value("controls", action, controls[action])
	_config.save(PATH)
	apply()


static func record(song: Song, track: Chart.Track) -> int:
	return _config.get_value("records", _record_key(song, track), 0)


## Stores the score if it beats the record. Returns whether it does.
static func submit_score(song: Song, track: Chart.Track, score: int) -> bool:
	if score <= record(song, track):
		return false
	_config.set_value("records", _record_key(song, track), score)
	_config.save(PATH)
	return true


static func _record_key(song: Song, track: Chart.Track) -> String:
	return "%s/%s/%s" % [song.folder.get_file(), track.instrument, track.difficulty]


## Turns an event into a control code, or "" if it can't be used as one.
static func code(event: InputEvent) -> String:
	if event is InputEventKey:
		var key_code: int = event.physical_keycode if event.physical_keycode else event.keycode
		return "key:%d" % key_code
	if event is InputEventJoypadButton:
		return "button:%d" % event.button_index
	if event is InputEventJoypadMotion:
		return "axis:%d:%s" % [event.axis, "+" if event.axis_value > 0 else "-"]
	return ""


static func action_for(control_code: String) -> String:
	for action in ACTIONS:
		if control_code in controls[action]:
			return action
	return ""


## Changes the key or button of an action, leaving the other device's alone.
static func bind_control(action: String, control_code: String) -> void:
	for other in ACTIONS:
		controls[other].erase(control_code)
	var is_key := control_code.begins_with("key")
	controls[action] = controls[action].filter(
		func(c: String) -> bool: return c.begins_with("key") != is_key
	)
	controls[action].append(control_code)
	save_all()


static func reset_controls() -> void:
	controls = DEFAULTS.duplicate(true)
	save_all()


static func control_name(control_code: String) -> String:
	var parts := control_code.split(":")
	match parts[0]:
		"key":
			match parts[1].to_int():
				KEY_UP: return TranslationServer.translate("KEY_NAME_UP")
				KEY_DOWN: return TranslationServer.translate("KEY_NAME_DOWN")
				KEY_SPACE: return TranslationServer.translate("KEY_NAME_SPACE")
			var physical := parts[1].to_int() as Key
			# The web can't tell which letter a key carries, so the QWERTY one is shown.
			var key_code := KEY_NONE
			if not OS.has_feature("web"):
				key_code = DisplayServer.keyboard_get_keycode_from_physical(physical)
			return OS.get_keycode_string(key_code if key_code else physical)
		"button":
			return TranslationServer.translate("BUTTON") % parts[1].to_int()
		"axis":
			return TranslationServer.translate("AXIS") % [parts[1].to_int(), parts[2]]
	return "—"


static func key_for(action: String) -> String:
	for c: String in controls[action]:
		if c.begins_with("key"):
			return control_name(c)
	return "—"
