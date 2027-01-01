class_name Stage
extends Node3D
## The 3D neck: places each note according to the time left until it sounds.
## Notes are drawn with MultiMesh, so hundreds of them take few draw calls.

const LENGTH := 22.0
const COLORS: Array[Color] = [
	Color("22c55e"), Color("ef4444"), Color("facc15"), Color("3b82f6"), Color("fb923c"),
]
const OPEN_COLOR := Color("a855f7")
const STAR_POWER_COLOR := Color("67e8f9")
const MAX_INSTANCES := 512

var engine: RhythmEngine

var _camera := Camera3D.new()
var _neck := MeshInstance3D.new()
var _background := ColorRect.new()
var _layers: Dictionary[String, MultiMesh] = {}
var _used: Dictionary[String, int] = {}
var _fret_nodes: Array[Node3D] = []
var _buttons: Array[MeshInstance3D] = []
var _flashes: Array[MeshInstance3D] = []
var _phases := PackedFloat32Array([1, 1, 1, 1, 1, 1])
var _lines := []
var _star_power_glow := 0.0
var _energy := 0.0
var _first := 0
var _first_line := 0


func setup(the_engine: RhythmEngine, duration: float) -> void:
	engine = the_engine
	_lines = engine.chart.beat_lines(duration + 3.0)


func _ready() -> void:
	var layer_name := CanvasLayer.new()
	layer_name.layer = -1
	add_child(layer_name)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.material = _material(preload("res://game/background.gdshader"))
	layer_name.add_child(_background)

	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_CANVAS
	world.environment.background_canvas_max_layer = -1
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.75, 0.75, 0.85)
	world.environment.ambient_light_energy = 0.75
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, 20, 0)
	light.light_energy = 0.9
	add_child(light)
	add_child(_camera)

	var plane := PlaneMesh.new()
	plane.size = Vector2(5.35, LENGTH + 2.0)
	plane.center_offset = Vector3(0, 0, -LENGTH / 2 + 1.0)
	_neck.mesh = plane
	_neck.material_override = _material(preload("res://game/neck.gdshader"))
	_neck.material_override.render_priority = -10
	add_child(_neck)

	_add_layer("lines", _box(Vector3(5.2, 0.01, 1.0)), true)
	_add_layer("sustains", _box(Vector3(1.0, 0.03, 1.0)), true)
	_add_layer("bases", _prism(0.46, 0.46, 0.0, 0.09, 24))
	_add_layer("bodies", _prism(0.4, 0.33, 0.09, 0.21, 24))
	_add_layer("stars", _prism(0.47, 0.4, 0.05, 0.22, 10, 0.55))
	_add_layer("caps", _prism(0.2, 0.17, 0.2, 0.26, 20), true)
	_add_layer("open", _box(Vector3(5.1, 0.14, 0.3)))

	for i in 5:
		var fret := Node3D.new()
		fret.position.x = i - 2.0
		add_child(fret)
		_fret_nodes.append(fret)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.34
		ring.outer_radius = 0.48
		ring.rings = 32
		ring.ring_segments = 10
		fret.add_child(_part(ring, COLORS[i], Vector3(0, 0.04, 0)))
		fret.add_child(_part(_prism(0.36, 0.36, 0.0, 0.05, 24), Color(0.07, 0.06, 0.1), Vector3.ZERO))
		var button := _part(_prism(0.27, 0.22, 0.0, 0.12, 24), COLORS[i].darkened(0.45), Vector3(0, 0.03, 0))
		fret.add_child(button)
		_buttons.append(button)
	for i in 6:
		var flash_node := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(2.3, 2.3) if i < 5 else Vector2(8, 2.5)
		flash_node.mesh = quad
		flash_node.position = Vector3(i - 2.0 if i < 5 else 0.0, 0.25, 0)
		flash_node.material_override = _material(preload("res://game/flash.gdshader"))
		flash_node.material_override.set_shader_parameter("color", COLORS[i] if i < 5 else OPEN_COLOR)
		flash_node.visible = false
		add_child(flash_node)
		_flashes.append(flash_node)
	if Settings.left_handed:
		for i in 5:
			_fret_nodes[i].position.x *= -1
			_flashes[i].position.x *= -1
	get_viewport().size_changed.connect(_frame_camera)
	_frame_camera()


func _frame_camera() -> void:
	var dimensions := get_viewport().get_visible_rect().size
	var vertical := dimensions.x < dimensions.y
	if vertical:
		_camera.keep_aspect = Camera3D.KEEP_WIDTH
		_camera.fov = 50
		_camera.position = Vector3(0, 5.6, 3.2)
		_camera.look_at(Vector3(0, 0, -3.4))
	else:
		_camera.keep_aspect = Camera3D.KEEP_HEIGHT
		_camera.fov = 50
		_camera.position = Vector3(0, 4.9, 4.7)
		_camera.look_at(Vector3(0, 0, -3.6))
	_background.material.set_shader_parameter("aspect", dimensions.x / dimensions.y)


## Lane under a screen point, even if it falls slightly outside the neck.
func lane_at(point: Vector2) -> int:
	var best := 0
	var distance := INF
	for i in 5:
		var d := absf(_camera.unproject_position(_fret_nodes[i].global_position).x - point.x)
		if d < distance:
			distance = d
			best = i
	return best


func fret_height() -> float:
	return _camera.unproject_position(Vector3.ZERO).y


func flash(note: Chart.Note) -> void:
	for i in 6:
		if note.frets >> i & 1:
			_phases[i] = 0.0
	_energy = 1.0


func render(time: float, delta: float) -> void:
	var speed := LENGTH / Settings.note_speed
	for layer_name in _used:
		_used[layer_name] = 0
	_star_power_glow = move_toward(_star_power_glow, 1.0 if engine.active else 0.0, delta * 3.0)
	_energy = move_toward(_energy, 0.0, delta * 2.5)

	var beat := 0.0
	while _first_line < _lines.size() and (time - _lines[_first_line][0]) * speed > 1.0:
		_first_line += 1
	for i in range(_first_line, _lines.size()):
		var z: float = (time - _lines[i][0]) * speed
		if z < -LENGTH:
			break
		if z > 0.0:
			beat = 1.0 - z
		var strong: bool = _lines[i][1]
		var opacity := (0.5 if strong else 0.2) * _nearness(z)
		_place("lines", Vector3(0, 0.005, z), Vector3(1, 1, 0.09 if strong else 0.045), Color(0.8, 0.77, 0.95, opacity))

	var notes := engine.track.notes
	while _first < notes.size() and _end(notes[_first]) < time - 0.6:
		_first += 1
	for i in range(_first, notes.size()):
		var note := notes[i]
		var z := (time - note.time) * speed
		if z < -LENGTH:
			break
		_draw_note(i, note, z, time, speed)
	for layer_name in _used:
		_layers[layer_name].visible_instance_count = _used[layer_name]

	for i in 5:
		var is_down := engine.frets >> i & 1 == 1
		var button := _buttons[i]
		button.position.y = lerpf(button.position.y, 0.0 if is_down else 0.06, minf(delta * 30.0, 1.0))
		button.material_override.albedo_color = COLORS[i].lightened(0.35) if is_down else COLORS[i].darkened(0.45)
	var held := {}
	for sustain in engine.sustains:
		held[sustain.fret] = true
	for i in 6:
		if held.has(i) and _phases[i] > 0.55:
			_phases[i] = 0.25
		_phases[i] = minf(_phases[i] + delta * 4.0, 1.0)
		_flashes[i].visible = _phases[i] < 1.0
		_flashes[i].material_override.set_shader_parameter("phase", _phases[i])

	var neck: ShaderMaterial = _neck.material_override
	neck.set_shader_parameter("scroll_offset", time * speed)
	neck.set_shader_parameter("star_power", _star_power_glow)
	neck.set_shader_parameter("beat", beat)
	_background.material.set_shader_parameter("time", time)
	_background.material.set_shader_parameter("energy", _energy)
	_background.material.set_shader_parameter("star_power", _star_power_glow)


func _end(note: Chart.Note) -> float:
	var length_value := note.longest_length()
	return engine.chart.tick_to_seconds(note.tick + length_value) if length_value else note.time


func _draw_note(i: int, note: Chart.Note, z: float, time: float, speed: float) -> void:
	var state := engine.states[i]
	var missed := state == RhythmEngine.State.MISSED
	var dimensions := _nearness(z)
	var in_star_power := note.phrase >= 0 and not engine.phrase_lost(note.phrase)
	for t in 6:
		if note.frets >> t & 1 == 0:
			continue
		var x := 0.0 if t == 5 else _fret_nodes[t].position.x
		var color := OPEN_COLOR if t == 5 else COLORS[t]
		if engine.active:
			color = STAR_POWER_COLOR
		if note.lengths[t] > 0:
			var playing_now := false
			for sustain in engine.sustains:
				playing_now = playing_now or sustain.index == i and sustain.fret == t
			var until := (time - engine.chart.tick_to_seconds(note.tick + note.lengths[t])) * speed
			var from := 0.0 if playing_now else minf(z, 1.5)
			until = maxf(until, -LENGTH)
			if from > until and (state != RhythmEngine.State.HIT or playing_now):
				var tint := color.lightened(0.45) if playing_now else color.darkened(0.15)
				if missed:
					tint = Color(0.3, 0.3, 0.35)
				tint.a = 0.85
				var width := 4.6 if t == 5 else (0.3 if playing_now else 0.2)
				_place("sustains", Vector3(x, 0.02, (from + until) / 2), Vector3(width, 1, from - until), tint)
		if state == RhythmEngine.State.HIT or z > 1.6:
			continue
		if missed:
			color = color.darkened(0.6)
		var scale_factor := Vector3.ONE * dimensions
		if t == 5:
			_place("open", Vector3(0, 0.07, z), scale_factor, STAR_POWER_COLOR if in_star_power else color)
			continue
		var tap := note.kind == Chart.Kind.TAP
		var hopo := note.kind == Chart.Kind.HOPO
		var base := Color(0.9, 0.88, 0.95)
		if in_star_power:
			base = STAR_POWER_COLOR
		elif tap:
			base = Color(0.1, 0.09, 0.14)
		if missed:
			base = base.darkened(0.6)
		_place("bases", Vector3(x, 0, z), scale_factor, base)
		_place("stars" if in_star_power else "bodies", Vector3(x, 0, z), scale_factor, color)
		# Cap: small and dark is a strum, large and white a HOPO, large and black a tap.
		var cap_color := Color.WHITE if hopo else Color(0.05, 0.04, 0.08)
		if missed:
			cap_color = cap_color.darkened(0.6)
		var cap_width := 1.35 if hopo or tap else 0.6
		_place("caps", Vector3(x, 0, z), Vector3(cap_width, 1, cap_width) * dimensions, cap_color)


## From 0 at the far end to 1 up close: notes grow in instead of popping up.
func _nearness(z: float) -> float:
	return smoothstep(-LENGTH, -LENGTH * 0.72, z)


func _place(layer_name: String, place: Vector3, scale_factor: Vector3, color: Color) -> void:
	var n := _used[layer_name]
	if n >= MAX_INSTANCES:
		return
	_layers[layer_name].set_instance_transform(n, Transform3D(Basis.from_scale(scale_factor.max(Vector3.ONE * 0.001)), place))
	_layers[layer_name].set_instance_color(n, color)
	_used[layer_name] = n + 1


func _add_layer(entry_name: String, mesh_shape: Mesh, flat := false) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh_shape
	multi.instance_count = MAX_INSTANCES
	multi.visible_instance_count = 0
	multi.custom_aabb = AABB(Vector3(-3, -1, -LENGTH - 1), Vector3(6, 3, LENGTH + 4))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.45
	if flat:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if entry_name in ["lines", "sustains"]:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.render_priority = -5 if entry_name == "lines" else -4
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	add_child(node)
	_layers[entry_name] = multi
	_used[entry_name] = 0


static func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


static func _part(mesh_shape: Mesh, color: Color, place: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.5
	piece.mesh = mesh_shape
	piece.material_override = material
	piece.position = place
	return piece


static func _box(dimensions: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = dimensions
	return box


## Prism between two heights. An "inset" below 1 turns it into a star.
static func _prism(
	bottom_radius: float, top_radius: float, bottom: float, top: float, sides: int, inset := 1.0
) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(-1)
	var point := func(i: int, radius: float, y: float) -> Vector3:
		var r := radius * (inset if i % 2 else 1.0)
		return Vector3(sin(TAU * i / sides) * r, y, -cos(TAU * i / sides) * r)
	for i in sides:
		var a: Vector3 = point.call(i, bottom_radius, bottom)
		var b: Vector3 = point.call(i + 1, bottom_radius, bottom)
		var c: Vector3 = point.call(i, top_radius, top)
		var d: Vector3 = point.call(i + 1, top_radius, top)
		for v: Vector3 in [Vector3(0, top, 0), c, d, c, a, b, c, b, d]:
			s.add_vertex(v)
	s.generate_normals()
	return s.commit()
