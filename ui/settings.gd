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

static var note_speed := 1.5  # seconds each note stays in view before it must be played
static var calibration := 0  # milliseconds
static var music_volume := 1.0
static var effects_volume := 1.0
static var left_handed := false
static var strumless := false
static var language := ""
static var controls: Dictionary = DEFAULTS.duplicate(true)

static var _config := ConfigFile.new()


static func load_all() -> void:
	_config.load(PATH)
	note_speed = clampf(_config.get_value("game", "note_speed", note_speed), 0.6, 3.0)
	calibration = clampi(_config.get_value("game", "calibration", calibration), -300, 500)
	music_volume = clampf(_config.get_value("game", "music_volume", music_volume), 0.0, 1.0)
	effects_volume = clampf(_config.get_value("game", "effects_volume", effects_volume), 0.0, 1.0)
	left_handed = _config.get_value("game", "left_handed", left_handed)
	strumless = _config.get_value("game", "strumless", DisplayServer.is_touchscreen_available())
	language = _config.get_value("game", "language", "")
	for action in ACTIONS:
		controls[action] = _config.get_value("controls", action, DEFAULTS[action]).duplicate()
	if language == "":
		language = "es" if OS.get_locale_language() in ["es", "ca", "gl", "eu"] else "en"
	apply()


static func apply() -> void:
	TranslationServer.set_locale(language)
	_set_bus_volume("Music", music_volume)
	_set_bus_volume("Effects", effects_volume * 0.7)


static func _set_bus_volume(bus: String, value_text: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), linear_to_db(maxf(value_text, 0.0001)))


static func save_all() -> void:
	for key: String in ["note_speed", "calibration", "music_volume", "effects_volume", "left_handed", "strumless", "language"]:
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
