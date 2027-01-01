class_name Quality
extends RefCounted
## Lowers the quality of the 3D image when the device can't keep up, so that the game never
## stops being smooth. The HUD always stays sharp. The level is kept for the next songs.

## From best to lightest: antialiasing and share of the resolution.
const LEVELS := [
	[Viewport.MSAA_2X, 1.0],
	[Viewport.MSAA_DISABLED, 1.0],
	[Viewport.MSAA_DISABLED, 0.75],
	[Viewport.MSAA_DISABLED, 0.5],
]
## Above this frame time (48 fps) it isn't smooth.
const TARGET := 1.0 / 48.0
const WINDOW := 60
## Frames ignored after starting or changing level, which are always slower.
const SETTLE := 20
## Beyond this number of pixels (1440p) more resolution is hardly noticeable.
const MAX_PIXELS := 2560.0 * 1440.0

static var level := 0
static var _first_average := 0.0
static var _given_up := false

var _frames := -SETTLE
var _total := 0.0


## Call it once per frame. Returns whether the level has changed.
func watch(delta: float) -> bool:
	if _given_up or delta > 0.25:
		return false
	_frames += 1
	if _frames <= 0:
		return false
	_total += delta
	if _frames < WINDOW:
		return false
	var average := _total / _frames
	_frames = 0
	_total = 0.0
	if average <= TARGET:
		return false
	if level == 0:
		_first_average = average
	if level < LEVELS.size() - 1:
		level += 1
	elif average > _first_average * 0.9:
		# Nothing helped: the limit is elsewhere, such as a phone saving battery at 30 fps.
		level = 0
		_given_up = true
	else:
		_given_up = true
		return false
	_frames = -SETTLE
	return true


static func apply(viewport: Window) -> void:
	var pixels := maxf(float(viewport.size.x) * viewport.size.y, 1.0)
	var limit := minf(1.0, sqrt(MAX_PIXELS / pixels))
	viewport.msaa_3d = LEVELS[level][0]
	viewport.scaling_3d_scale = LEVELS[level][1] * limit


static func reset() -> void:
	level = 0
	_first_average = 0.0
	_given_up = false
