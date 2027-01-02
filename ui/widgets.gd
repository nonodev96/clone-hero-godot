class_name Widgets
## Controls of the settings screen. They draw themselves, so they are sharp at any size.
## They let touches through (MOUSE_FILTER_PASS) so the page can be scrolled from anywhere.


## Row with a switch that slides. The whole row can be pressed.
class Toggle:
	extends Button
	var _knob := 0.0

	func _init(key: String, on: bool, on_change: Callable) -> void:
		text = key
		toggle_mode = true
		button_pressed = on
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		mouse_filter = MOUSE_FILTER_PASS
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		custom_minimum_size.y = 52
		for state: String in ["normal", "pressed", "hover", "hover_pressed"]:
			var box := Style.box(Style.PANEL_RAISED.lightened(0.06 if state.begins_with("hover") else 0.0), 12, 16)
			box.content_margin_right = 82
			add_theme_stylebox_override(state, box)
		for color: String in ["font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(color, Style.BONE)
		_knob = float(on)
		toggled.connect(
			func(active: bool) -> void:
				var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				tween.tween_method(_slide, _knob, float(active), 0.18)
				on_change.call(active)
		)

	func _slide(value: float) -> void:
		_knob = value
		queue_redraw()

	func _draw() -> void:
		var track := Style.box(Style.LINE.lerp(Style.ACCENT, _knob), 14, 0)
		var area := Rect2(size.x - 68, size.y / 2 - 14, 52, 28)
		draw_style_box(track, area)
		var center := area.position + Vector2(14 + 24 * _knob, 14)
		draw_circle(center, 10, Style.BONE.lerp(Style.BACKGROUND, _knob), true, -1, true)


## Slider with a round knob and a mark at its default value. With a finger it only moves when
## dragged sideways or tapped, so scrolling the page over it doesn't change anything.
class Bar:
	extends Control
	signal value_changed(value: float)
	enum Drag { NONE, WAITING, MOVING }
	const KNOB := 26.0
	const FINGER_SLACK := 10.0
	var min_value := 0.0
	var max_value := 1.0
	var step := 0.1
	var value := 0.0
	var mark := 0.0
	var _drag := Drag.NONE
	var _from := Vector2.ZERO

	func _init(minimum: float, maximum: float, step_size: float, current: float, default_value: float) -> void:
		min_value = minimum
		max_value = maximum
		step = step_size
		value = current
		mark = default_value
		focus_mode = FOCUS_ALL
		mouse_filter = MOUSE_FILTER_PASS
		custom_minimum_size.y = 36
		for event: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
			event.connect(queue_redraw)

	func _move_to(amount: float) -> void:
		amount = clampf(min_value + roundf((amount - min_value) / step) * step, min_value, max_value)
		if is_equal_approx(amount, value):
			return
		value = amount
		queue_redraw()
		value_changed.emit(value)

	func _move_under(x: float) -> void:
		_move_to(min_value + (x - KNOB / 2) / (size.x - KNOB) * (max_value - min_value))

	func _gui_input(event: InputEvent) -> void:
		for direction: Array in [["ui_left", -1], ["ui_right", 1]]:
			if event.is_action_pressed(direction[0], true):
				_move_to(value + step * direction[1])
				accept_event()
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_from = event.position
				_drag = Drag.WAITING if event.device == InputEvent.DEVICE_ID_EMULATION else Drag.MOVING
			if _drag == Drag.MOVING or _drag == Drag.WAITING and not event.pressed:
				_move_under(event.position.x)
			if not event.pressed:
				_drag = Drag.NONE
		elif event is InputEventMouseMotion and _drag != Drag.NONE:
			var moved: Vector2 = (event.position - _from).abs()
			if _drag == Drag.WAITING and maxf(moved.x, moved.y) > FINGER_SLACK:
				_drag = Drag.MOVING if moved.x > moved.y else Drag.NONE
			if _drag == Drag.MOVING:
				_move_under(event.position.x)
				accept_event()

	func _x(amount: float) -> float:
		return KNOB / 2 + (amount - min_value) / (max_value - min_value) * (size.x - KNOB)

	func _draw() -> void:
		var middle := size.y / 2
		var knob := _x(value)
		draw_style_box(Style.box(Style.LINE, 3, 0), Rect2(KNOB / 2, middle - 3, size.x - KNOB, 6))
		draw_style_box(Style.box(Style.ACCENT, 3, 0), Rect2(KNOB / 2, middle - 3, knob - KNOB / 2, 6))
		draw_circle(Vector2(_x(mark), middle + 12), 2, Style.DIM, true, -1, true)
		if has_focus():
			draw_circle(Vector2(knob, middle), 16, Color(Style.ACCENT, 0.3), true, -1, true)
		var near := has_focus() or get_global_rect().has_point(get_global_mouse_position())
		draw_circle(Vector2(knob, middle), 12 if near else 10, Style.BONE, true, -1, true)


## One of several options, with colored dots if it stands for a palette.
class Choice:
	extends Button
	var _dots: Array[Color] = []

	func _init(key: String, dots: Array[Color] = []) -> void:
		text = key
		toggle_mode = true
		mouse_filter = MOUSE_FILTER_PASS
		_dots = dots
		custom_minimum_size = Vector2(88, 46)
		size_flags_horizontal = SIZE_EXPAND_FILL
		if dots.is_empty():
			return
		custom_minimum_size = Vector2(122, 66)
		for state: String in ["normal", "pressed", "hover", "hover_pressed"]:
			var box: StyleBoxFlat = Style.build_theme().get_stylebox(state, "Button").duplicate()
			box.content_margin_bottom = 30
			add_theme_stylebox_override(state, box)

	func _draw() -> void:
		for i in _dots.size():
			var center := Vector2(size.x / 2 + (i - 2) * 18, size.y - 19)
			draw_circle(center, 7, _dots[i], true, -1, true)


## Section of the menu, with its drawing: beside the name, or above it if narrow.
class Tab:
	extends Button
	var _icon := ""
	var _narrow := false

	func _init(key: String, icon_name: String, narrow: bool) -> void:
		_narrow = narrow
		text = key
		_icon = icon_name
		toggle_mode = true
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		mouse_filter = MOUSE_FILTER_PASS
		custom_minimum_size.y = 58 if narrow else 48
		if narrow:
			size_flags_horizontal = SIZE_EXPAND_FILL
			alignment = HORIZONTAL_ALIGNMENT_CENTER
			add_theme_font_size_override("font_size", 11)
		for state: String in ["normal", "pressed", "hover", "hover_pressed"]:
			var color := Color.TRANSPARENT
			if state.ends_with("pressed"):
				color = Style.ACCENT
			elif state == "hover":
				color = Style.PANEL_RAISED
			var box := Style.box(color, 12, 16)
			if narrow:
				box.content_margin_left = 1
				box.content_margin_right = 1
				box.content_margin_top = 34
				box.content_margin_bottom = 4
			else:
				box.content_margin_left = 50
			add_theme_stylebox_override(state, box)

	func _draw() -> void:
		var color := Style.BACKGROUND if button_pressed else Style.BONE
		draw_set_transform(Vector2(size.x / 2 - 11, 9) if _narrow else Vector2(16, size.y / 2 - 11))
		match _icon:
			"image":
				draw_rect(Rect2(1, 3, 20, 13), color, false, 2)
				draw_line(Vector2(6, 20), Vector2(16, 20), color, 2)
			"neck":
				for x: float in [-1.0, 0.0, 1.0]:
					draw_line(Vector2(11 + x * 3, 2), Vector2(11 + x * 9, 20), color, 2, true)
				draw_line(Vector2(5, 13), Vector2(17, 13), color, 2)
			"effects":
				for i in 8:
					var way := Vector2.UP.rotated(TAU * i / 8)
					draw_line(Vector2(11, 11) + way * 5, Vector2(11, 11) + way * 10, color, 2, true)
			"hud":
				draw_colored_polygon(Style.star_points(Vector2(11, 11), 11), color)
			"sound":
				draw_colored_polygon(PackedVector2Array([
					Vector2(1, 8), Vector2(5, 8), Vector2(11, 3), Vector2(11, 19), Vector2(5, 14), Vector2(1, 14),
				]), color)
				for radius: float in [5.0, 9.0]:
					draw_arc(Vector2(11, 11), radius, -0.8, 0.8, 10, color, 2, true)
			"game":
				draw_circle(Vector2(7, 17), 4, color, true, -1, true)
				draw_line(Vector2(10, 17), Vector2(10, 3), color, 2)
				draw_line(Vector2(10, 4), Vector2(18, 7), color, 3, true)
			"controls":
				draw_rect(Rect2(1, 5, 20, 13), color, false, 2)
				for x: float in [5.0, 9.5, 14.0]:
					draw_rect(Rect2(x, 8, 2.5, 2.5), color)
				draw_rect(Rect2(6, 13, 10, 2), color)
