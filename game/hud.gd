class_name Hud
extends Control
## Score, streak, stars and Star Power during the song.

const BONE := Color("f5f1e8")
## Color of each multiplier, from x1 to x4.
const MULTIPLIER_COLORS: Array[Color] = [
	Color("f5f1e8"), Color("fde047"), Color("fb923c"), Color("c084fc"),
]
## Offset, in seconds, up to which a hit counts as perfect or as good.
const PERFECT := 0.025
const GOOD := 0.045
const DIM := Color(0.96, 0.94, 0.91, 0.22)

var engine: RhythmEngine
var progress := 0.0
var demo := false
var countdown := ""

var _font := Style.font_for(700)
var _notice := ""
var _notice_life := 0.0
var _bump := 0.0
var _shown := 1
var _judgement := ""
var _judgement_color := BONE
var _judgement_life := 0.0
var _last_streak := 0

## Where the accuracy message goes, in screen coordinates.
var message_point := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func notify_player(text_value: String) -> void:
	_notice = text_value
	_notice_life = 1.6


## Says how accurate a hit was. Legato notes fretted early are fine, so they aren't told off.
func judge(offset: float, legato: bool) -> void:
	if absf(offset) <= PERFECT:
		_judge("PERFECT", Color("fde047"))
	elif absf(offset) <= GOOD or legato and offset < 0.0:
		_judge("GOOD", Color("86efac"))
	else:
		_judge("EARLY" if offset < 0.0 else "LATE", Color("93c5fd"))


func judge_miss() -> void:
	_judge("MISS", Color("f87171"))


func _judge(key: String, color: Color) -> void:
	_judgement = key
	_judgement_color = color
	_judgement_life = 1.0


func render(delta: float) -> void:
	_judgement_life = maxf(_judgement_life - delta * 1.8, 0.0)
	if engine.streak == 0 and _last_streak >= 20:
		notify_player(tr("STREAK_LOST") % _last_streak)
	_last_streak = engine.streak
	_notice_life = maxf(_notice_life - delta, 0.0)
	_bump = maxf(_bump - delta * 4.0, 0.0)
	if engine.multiplier() != _shown:
		if engine.multiplier() > _shown:
			_bump = 1.0
		_shown = engine.multiplier()
	queue_redraw()


## Area that activates Star Power when touched: the bar and its multiplier.
func star_power_area() -> Rect2:
	var c := _multiplier_center()
	return Rect2(c - Vector2(75, 75), Vector2(150, 190))


func _is_portrait() -> bool:
	return size.x < size.y


func _multiplier_center() -> Vector2:
	return Vector2(size.x - 70, 128) if _is_portrait() else Vector2(size.x * 0.5 + minf(size.y * 0.78, size.x * 0.38), size.y * 0.56)


func _draw() -> void:
	if engine == null:
		return
	# Song progress.
	draw_rect(Rect2(0, 0, size.x, 4), DIM)
	draw_rect(Rect2(0, 0, size.x * progress, 4), BONE)

	var left_x := 24.0 if _is_portrait() else maxf(size.x * 0.5 - minf(size.y * 0.78, size.x * 0.38) - 110, 24)
	var y := 92.0 if _is_portrait() else size.y * 0.5
	_draw_text(Vector2(left_x, y), _thousands(int(engine.score)), 38)
	var stars := engine.stars()
	for i in 5:
		var center := Vector2(left_x + 13 + i * 28, y + 26)
		var golden := stars >= 6.0
		_draw_star(center, 12, DIM)
		if stars >= i + 1:
			_draw_star(center, 12, Color("fde047") if golden else BONE)
		elif stars > i:
			_draw_star(center, 12 * sqrt(stars - i), Color(BONE, 0.55))
	if engine.streak >= 10:
		_draw_text(Vector2(left_x, y + 68), tr("STREAK") % engine.streak, 18, Color(BONE, 0.75))
	if demo:
		_draw_text(Vector2(left_x, y - 46), tr("DEMO_LABEL"), 16, Stage.STAR_POWER_COLOR)

	_draw_multiplier(_multiplier_center())
	if _judgement_life > 0.0:
		# It pops in large and settles at once.
		var pop := pow(maxf(_judgement_life - 0.75, 0.0) * 4.0, 2.0)
		_draw_centered(
			message_point, tr(_judgement), int((24 if _is_portrait() else 34) + pop * 12),
			Color(_judgement_color, minf(_judgement_life * 2.5, 1.0))
		)

	var middle := Vector2(size.x * 0.5, size.y * (0.33 if _is_portrait() else 0.27))
	if countdown != "":
		_draw_centered(middle, countdown, 64, BONE)
	elif _notice_life > 0.0:
		_draw_centered(middle, _notice, 30, Color(BONE, minf(_notice_life * 2.0, 1.0)))


func _draw_multiplier(c: Vector2) -> void:
	var color := MULTIPLIER_COLORS[mini(engine.streak / 10, 3)]
	if engine.active:
		color = Stage.STAR_POWER_COLOR
	if _bump > 0.0:
		draw_arc(c, 47 + (1.0 - _bump) * 45, 0, TAU, 40, Color(color, _bump), 6, true)
	# Ten segments: one per note until the next multiplier.
	var filled_count := 10 if engine.streak >= 30 else engine.streak % 10
	for i in 10:
		var from := -PI / 2 + TAU * i / 10 + 0.05
		draw_arc(c, 47, from, from + TAU / 10 - 0.1, 6, color if i < filled_count else DIM, 7, true)
	_draw_centered(c + Vector2(0, 14), "×%d" % engine.multiplier(), int(38 + _bump * 22), color)
	# Star Power bar with a halfway mark: from there on it can be activated.
	var bar := Rect2(c + Vector2(-50, 68), Vector2(100, 13))
	var ready_to_use := engine.active or engine.star_power >= RhythmEngine.STAR_POWER_MINIMUM
	draw_rect(bar, DIM)
	var filled := bar
	filled.size.x *= engine.star_power
	var shine := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.008) if ready_to_use else 0.6
	draw_rect(filled, Color(Stage.STAR_POWER_COLOR, shine))
	draw_line(bar.position + Vector2(50, -3), bar.position + Vector2(50, 16), BONE, 2)
	_draw_centered(c + Vector2(0, 104), "STAR POWER", 13, Color(Stage.STAR_POWER_COLOR if ready_to_use else BONE, 1.0 if ready_to_use else 0.6))


func _draw_text(place: Vector2, text_value: String, dimensions: int, color := BONE) -> void:
	draw_string_outline(_font, place, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, dimensions, 6, Color(0.05, 0.04, 0.08, color.a * 0.8))
	draw_string(_font, place, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, dimensions, color)


func _draw_centered(place: Vector2, text_value: String, dimensions: int, color: Color) -> void:
	var width := _font.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, dimensions).x
	_draw_text(place - Vector2(width / 2, 0), text_value, dimensions, color)


func _draw_star(center: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(Style.star_points(center, radius), color)


static func _thousands(n: int) -> String:
	return Style.thousands(n)
