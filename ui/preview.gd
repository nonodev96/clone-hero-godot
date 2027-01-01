class_name Preview
extends TextureRect
## The neck playing by itself, silently, with the current settings.

const SONG := "res://songs/turbine"
const START := 2.0
const END := 30.0
## Smallest size of the image in interface units: the larger, the smaller the HUD looks.
const UNITS := Vector2(760, 560)

var _view := SubViewport.new()
var _chart: Chart
var _engine: RhythmEngine
var _bot: Bot
var _stage: Stage
var _hud: Hud
var _time := 0.0


func _ready() -> void:
	expand_mode = EXPAND_IGNORE_SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	_view.own_world_3d = true
	_view.size_2d_override_stretch = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	texture = _view.get_texture()
	_chart = Song.open_song(SONG, PackedStringArray(Library.BUNDLED[SONG])).chart
	resized.connect(_fit)
	get_tree().root.size_changed.connect(_fit)
	_fit()
	_restart()


## The image has as many pixels as it takes up on the screen.
func _fit() -> void:
	if size.x < 8 or size.y < 8:
		return
	var pixels := size * get_viewport().get_screen_transform().get_scale()
	_view.size = Vector2i(pixels.ceil())
	_view.size_2d_override = Vector2i((size * maxf(UNITS.x / size.x, UNITS.y / size.y)).ceil())


func _restart() -> void:
	for node: Node in [_stage, _hud]:
		if node:
			node.queue_free()
	_engine = RhythmEngine.new(_chart, _chart.track_for("Guitar", "Medium"))
	_bot = Bot.new(_engine)
	_stage = Stage.new()
	_stage.setup(_engine, END)
	_hud = Hud.new()
	_hud.engine = _engine
	_engine.note_hit.connect(
		func(index: int, offset: float) -> void:
			var note := _engine.track.notes[index]
			# The bot is always exact: a small variation shows what the message looks like.
			_hud.judge(offset + sin(index * 2.4) * 0.03, false)
			_stage.flash(note)
	)
	_view.add_child(_stage)
	_view.add_child(_hud)
	_time = START


func _process(delta: float) -> void:
	if _time > END:
		_restart()
	_time += minf(delta, 0.1)
	_bot.advance(_time)
	_engine.advance(_time)
	_stage.render(_time, delta)
	_hud.progress = _time / END
	_hud.message_point = _stage.message_point()
	_hud.render(delta)
