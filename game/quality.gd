class_name Quality
extends RefCounted
## Lowers the quality of the 3D image when the device can't keep up, so that the game never
## stops being smooth. The HUD always stays sharp. The level is remembered.

## What "auto" goes through, from best to lightest: antialiasing, share of the resolution
## and bloom.
const LEVELS := [
	[Viewport.MSAA_4X, 1.0, true],
	[Viewport.MSAA_4X, 1.0, false],
	[Viewport.MSAA_2X, 1.0, false],
	[Viewport.MSAA_2X, 0.8, false],
	[Viewport.MSAA_DISABLED, 0.65, false],
]
const PRESETS := {
	"low": [Viewport.MSAA_DISABLED, 0.75, false],
	"medium": [Viewport.MSAA_2X, 1.0, false],
	"high": [Viewport.MSAA_4X, 1.0, true],
	"ultra": [Viewport.MSAA_4X, 1.5, true],
}
## Each pixel takes 8 bytes per sample: this keeps the 3D image under some 300 MB.
const MAX_SAMPLES := 36000000.0
## Above this frame time (48 fps) it isn't smooth.
const TARGET := 1.0 / 48.0
## How long each level is observed: this many frames, or seconds if they are slow.
const WINDOW := 60
const WINDOW_SECONDS := 1.0
## Ignored after starting or changing level, when frames are always slower.
const SETTLE := 20
const SETTLE_SECONDS := 0.4
## Beyond this number of pixels (1440p) more resolution is hardly noticeable.
const MAX_PIXELS := 2560.0 * 1440.0

static var level := 0
static var _first_level := 0
static var _first_average := 0.0
static var _given_up := false

var _settling := true
var _frames := 0
var _slow := 0
var _total := 0.0


## Call it once per frame. Returns whether the level has changed.
func watch(delta: float) -> bool:
	if Settings.quality != "auto" or _given_up or delta > 0.25:
		return false
	_frames += 1
	_total += delta
	_slow += int(delta > TARGET)
	if _settling:
		if _frames >= SETTLE or _total >= SETTLE_SECONDS:
			_start_window(false)
		return false
	if _frames < WINDOW and _total < WINDOW_SECONDS:
		return false
	var average := _total / _frames
	# A hitch now and then doesn't count: many frames have to be slow.
	var smooth := _slow < _frames * 0.4
	_start_window(false)
	if smooth:
		return false
	if _first_average == 0.0:
		_first_average = average
		_first_level = level
	if level < LEVELS.size() - 1:
		# Far from smooth, it skips a level to get there sooner.
		level = mini(level + (2 if average > TARGET * 2.0 else 1), LEVELS.size() - 1)
	else:
		_given_up = true
		if average < _first_average * 0.9 or level == _first_level:
			return false
		# Nothing helped: the limit is elsewhere, such as a phone saving battery at 30 fps.
		level = _first_level
	_start_window(true)
	return true


func _start_window(settling: bool) -> void:
	_settling = settling
	_frames = 0
	_slow = 0
	_total = 0.0


## Antialiasing, share of the resolution and bloom being used now.
static func current() -> Array:
	match Settings.quality:
		"auto": return LEVELS[level]
		"custom": return [Settings.antialiasing, Settings.resolution, Settings.bloom]
	return PRESETS[Settings.quality]


## Share of the resolution that a screen of that size can really take.
static func scale_for(pixels: float) -> float:
	var values := current()
	var limit := sqrt(MAX_SAMPLES / (pixels * pow(2.0, values[0])))
	if Settings.quality == "auto":
		limit = minf(limit, sqrt(MAX_PIXELS / pixels))
	return minf(values[1], limit)


static func apply(viewport: Viewport, environment: Environment) -> void:
	var dimensions: Vector2 = viewport.get("size")
	viewport.msaa_3d = current()[0]
	viewport.scaling_3d_scale = scale_for(maxf(dimensions.x * dimensions.y, 1.0))
	environment.glow_enabled = current()[2]


## Starts again from "from". Without it, from the best level a device like this should manage.
static func reset(from := -1) -> void:
	level = from if from in range(LEVELS.size()) else int(DisplayServer.is_touchscreen_available())
	_first_average = 0.0
	_given_up = false
