class_name Hud
extends Control
## Score, streak, stars and Star Power during the song.
## It is split into parts that are only redrawn when what they show changes. Text is always
## drawn at the same size and animated by scaling, because each new size has to be rasterized.

const BONE := Color("f5f1e8")
const DIM := Color(0.96, 0.94, 0.91, 0.22)
## Color of each multiplier, from x1 to x4.
const MULTIPLIER_COLORS: Array[Color] = [
	Color("f5f1e8"), Color("fde047"), Color("fb923c"), Color("c084fc"),
]
## Offset, in seconds, up to which a hit counts as perfect or as good.
const PERFECT := 0.025
const GOOD := 0.045


## A piece of the HUD that redraws itself only when its state changes.
class Part:
	extends Control
	var paint: Callable
	var _state: Variant

	func _init(the_paint: Callable) -> void:
		paint = the_paint
		mouse_filter = MOUSE_FILTER_IGNORE

	func refresh(state: Variant) -> void:
		if state != _state:
			_state = state
			queue_redraw()

	func _draw() -> void:
		if _state != null:
			paint.call(self)


var engine: RhythmEngine
var progress := 0.0
var demo := false
## Where the accuracy message goes, in screen coordinates.
var message_point := Vector2.ZERO

var _font := Style.font_for(700)
var _progress_bar := ColorRect.new()
var _track: ColorRect
var _score_part := Part.new(_paint_score)
var _ring_part := Part.new(_paint_ring)
var _number_part := Part.new(_paint_number)
var _wave_part := Part.new(_paint_wave)
var _power_part := Part.new(_paint_power)
var _judgement_part := Part.new(_paint_judgement)
var _notice_part := Part.new(_paint_notice)
var _fps_part := Part.new(_paint_fps)
var _notice := ""
var _notice_life := 0.0
var _bump := 0.0
var _shown := 1
var _judgement := ""
var _judgement_color := BONE
var _judgement_life := 0.0
var _offset := 0  # milliseconds
var _last_streak := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var track := ColorRect.new()
	track.color = DIM
	track.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	track.offset_bottom = 4
	add_child(track)
	_track = track
	_progress_bar.color = BONE
	add_child(_progress_bar)
	for bar: ColorRect in [track, _progress_bar]:
		bar.mouse_filter = MOUSE_FILTER_IGNORE
	for part: Part in [
		_score_part, _ring_part, _wave_part, _number_part, _power_part, _notice_part, _judgement_part,
		_fps_part,
	]:
		add_child(part)


func notify_player(text_value: String) -> void:
	_notice = text_value
	_notice_life = 1.6


## Says how accurate a hit was. Legato notes fretted early are fine, so they aren't told off.
func judge(offset: float, legato: bool) -> void:
	_offset = roundi(offset * 1000)
	if absf(offset) <= PERFECT:
		_judge("PERFECT", Color("fde047"))
	elif absf(offset) <= GOOD or legato and offset < 0.0:
		_judge("GOOD", Color("86efac"))
	else:
		_judge("EARLY" if offset < 0.0 else "LATE", Color("93c5fd"))


func judge_miss() -> void:
	_offset = 0
	_judge("MISS", Color("f87171"))


func _judge(key: String, color: Color) -> void:
	_judgement = key
	_judgement_color = color
	_judgement_life = 1.0


func render(delta: float) -> void:
	if engine.streak == 0 and _last_streak >= 20:
		notify_player(tr("STREAK_LOST") % _last_streak)
	_last_streak = engine.streak
	if engine.multiplier() != _shown:
		if engine.multiplier() > _shown:
			_bump = 1.0
		_shown = engine.multiplier()
	_judgement_life = maxf(_judgement_life - delta * 1.8, 0.0)
	_notice_life = maxf(_notice_life - delta, 0.0)
	_bump = maxf(_bump - delta * 4.0, 0.0)

	var zoom := Vector2.ONE * Settings.hud_size
	_track.visible = Settings.show_progress
	_progress_bar.visible = Settings.show_progress
	_fps_part.visible = Settings.show_fps
	if Settings.show_fps:
		_fps_part.position = Vector2(size.x - 12, 24)
		_fps_part.refresh(int(Engine.get_frames_per_second()))
	_progress_bar.size = Vector2(roundf(size.x * progress), 4)
	_score_part.visible = Settings.show_score
	_score_part.scale = zoom
	_score_part.position = Vector2(24, 76 + 34 * Settings.hud_size) if _is_portrait() else Vector2(
		maxf(size.x * 0.5 - minf(size.y * 0.78, size.x * 0.38) - 110, 24), size.y * 0.5)
	_score_part.refresh([int(engine.score), int(engine.stars() * 50), engine.streak])

	var center := _multiplier_center()
	for part: Part in [_ring_part, _number_part, _wave_part, _power_part]:
		part.position = center
		part.scale = zoom
	var level := [engine.multiplier(), engine.active, mini(engine.streak / 10, 3)]
	_ring_part.refresh(level + [_filled_count()])
	_number_part.refresh(level)
	_number_part.scale = zoom * (1.0 + _bump * 0.55)
	_wave_part.visible = _bump > 0.0
	_wave_part.refresh(level)
	_wave_part.scale = zoom * (1.0 + (1.0 - _bump) * 0.95)
	_wave_part.modulate.a = _bump
	_power_part.refresh([int(engine.star_power * 200), _power_ready()])
	_power_part.modulate.a = 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.008) if _power_ready() else 0.7

	# It pops in large and settles at once.
	var pop := pow(maxf(_judgement_life - 0.75, 0.0) * 4.0, 2.0)
	_judgement_part.visible = _judgement_life > 0.0 and Settings.show_timing
	_judgement_part.position = message_point
	_judgement_part.scale = zoom * ((0.7 if _is_portrait() else 1.0) + pop * 0.35)
	_judgement_part.modulate.a = minf(_judgement_life * 2.5, 1.0)
	_judgement_part.refresh([_judgement, _offset if Settings.show_offset else 0])
	_notice_part.visible = _notice_life > 0.0 and Settings.show_notices
	_notice_part.position = Vector2(size.x * 0.5, size.y * (0.33 if _is_portrait() else 0.27))
	_notice_part.modulate.a = minf(_notice_life * 2.0, 1.0)
	_notice_part.refresh(_notice)


## Area that activates Star Power when touched: the bar and its multiplier.
func star_power_area() -> Rect2:
	var zoom := Settings.hud_size
	return Rect2(_multiplier_center() - Vector2(75, 75) * zoom, Vector2(150, 190) * zoom)


func _is_portrait() -> bool:
	return size.x < size.y


func _multiplier_center() -> Vector2:
	if _is_portrait():
		return Vector2(size.x - 12 - 58 * Settings.hud_size, 76 + 52 * Settings.hud_size)
	return Vector2(size.x * 0.5 + minf(size.y * 0.78, size.x * 0.38), size.y * 0.56)


## Ten segments: one per note until the next multiplier.
func _filled_count() -> int:
	return 10 if engine.streak >= 30 else engine.streak % 10


func _power_ready() -> bool:
	return engine.active or engine.star_power >= RhythmEngine.STAR_POWER_MINIMUM


func _level_color() -> Color:
	return Stage.STAR_POWER_COLOR if engine.active else MULTIPLIER_COLORS[mini(engine.streak / 10, 3)]


func _paint_score(part: Part) -> void:
	_draw_text(part, Vector2.ZERO, Style.thousands(int(engine.score)), 38)
	var stars := engine.stars()
	for i in 5:
		var center := Vector2(13 + i * 28, 26)
		_draw_star(part, center, 12, DIM)
		if stars >= i + 1:
			_draw_star(part, center, 12, Color("fde047") if stars >= 6.0 else BONE)
		elif stars > i:
			_draw_star(part, center, 12 * sqrt(stars - i), Color(BONE, 0.55))
	if engine.streak >= 10:
		_draw_text(part, Vector2(0, 68), tr("STREAK") % engine.streak, 18, Color(BONE, 0.75))
	if demo:
		_draw_text(part, Vector2(0, -46), tr("DEMO_LABEL"), 16, Stage.STAR_POWER_COLOR)


func _paint_ring(part: Part) -> void:
	for i in 10:
		var from := -PI / 2 + TAU * i / 10 + 0.05
		var color := _level_color() if i < _filled_count() else DIM
		part.draw_arc(Vector2.ZERO, 47, from, from + TAU / 10 - 0.1, 6, color, 7, true)


func _paint_number(part: Part) -> void:
	_draw_centered(part, Vector2(0, 14), "×%d" % engine.multiplier(), 38, _level_color())


func _paint_wave(part: Part) -> void:
	part.draw_arc(Vector2.ZERO, 47, 0, TAU, 40, _level_color(), 5, true)


## Star Power bar with a halfway mark: from there on it can be activated.
func _paint_power(part: Part) -> void:
	var bar := Rect2(-50, 68, 100, 13)
	part.draw_rect(bar, DIM)
	part.draw_rect(Rect2(bar.position, Vector2(bar.size.x * engine.star_power, bar.size.y)), Stage.STAR_POWER_COLOR)
	part.draw_line(Vector2(0, 65), Vector2(0, 84), BONE, 2)
	_draw_centered(part, Vector2(0, 104), "STAR POWER", 13, Stage.STAR_POWER_COLOR if _power_ready() else BONE)


func _paint_judgement(part: Part) -> void:
	_draw_centered(part, Vector2.ZERO, tr(_judgement), 34, _judgement_color)
	if Settings.show_offset and _offset:
		_draw_centered(part, Vector2(0, 24), "%+d ms" % _offset, 18, _judgement_color)


func _paint_fps(part: Part) -> void:
	var text_value := "%d fps" % Engine.get_frames_per_second()
	var width := _font.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	_draw_text(part, Vector2(-width, 0), text_value, 15)


func _paint_notice(part: Part) -> void:
	_draw_centered(part, Vector2.ZERO, _notice, 30, BONE)


func _draw_text(part: Part, place: Vector2, text_value: String, font_size: int, color := BONE) -> void:
	part.draw_string_outline(
		_font, place, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0.05, 0.04, 0.08, color.a * 0.8)
	)
	part.draw_string(_font, place, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_centered(part: Part, place: Vector2, text_value: String, font_size: int, color: Color) -> void:
	var width := _font.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_draw_text(part, place - Vector2(width / 2, 0), text_value, font_size, color)


func _draw_star(part: Part, center: Vector2, radius: float, color: Color) -> void:
	part.draw_colored_polygon(Style.star_points(center, radius), color)
