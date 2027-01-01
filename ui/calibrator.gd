class_name Calibrator
extends Control
## Measures audio latency: the player presses along with some clicks and the median delay
## is used. It covers Bluetooth speakers, the screen and the player's habits.

signal finished(milliseconds: int, reliable: bool)

const INTERVAL := 0.6
const CLICKS := 12

var _player := AudioStreamPlayer.new()
var _draw_text: Label
var _start := 0
var _played := 0
var _samples: Array[float] = []


func _ready() -> void:
	_player.stream = preload("res://audio/click.wav")
	_player.bus = "Effects"
	add_child(_player)
	_draw_text = Style.label("", 24, Style.BONE, 600)
	_draw_text.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 40)
	_draw_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_draw_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_draw_text)
	_start = Time.get_ticks_usec() + 1000000
	_update_text()


func _process(_delta: float) -> void:
	if OS.has_feature("web"):
		Web.bridge().forget()
	var t := (Time.get_ticks_usec() - _start) / 1000000.0
	if t >= _played * INTERVAL:
		_player.play()
		# The click sounds on this frame, not at the theoretical instant.
		_start += int((t - _played * INTERVAL) * 1000000)
		_played += 1


func _input(event: InputEvent) -> void:
	var accepted := (
		event is InputEventKey or event is InputEventJoypadButton
		or event is InputEventScreenTouch
		or event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION
	)
	if not accepted or not event.is_pressed() or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	var t := (Time.get_ticks_usec() - _start) / 1000000.0
	if OS.has_feature("web"):
		t -= Web.age(event)
	# Between 200 ms before and 400 ms after the nearest click.
	_samples.append(fposmod(t + 0.2, INTERVAL) - 0.2)
	_update_text()
	if _samples.size() < CLICKS:
		return
	set_process_input(false)
	var steady := _samples.slice(3)  # the first ones are for picking up the beat
	steady.sort()
	var median: float = steady[steady.size() / 2]
	var spread: float = steady[steady.size() - 2] - steady[1]
	# The music player already subtracts what the system reports.
	var latency := (
		Web.latency(Web.audio_context()) if OS.has_feature("web") else AudioServer.get_output_latency()
	)
	var milliseconds := roundi((median - latency) * 1000)
	finished.emit(milliseconds, spread < 0.12)


func _update_text() -> void:
	_draw_text.text = tr("CALIBRATE_HELP") % _samples.size()
