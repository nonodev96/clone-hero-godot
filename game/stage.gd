class_name Stage
extends Node3D
## The 3D neck. Notes are placed with MultiMesh a little ahead of time and the whole group
## slides towards the frets; they are only placed again when something changes.

const LENGTH := 22.0
const PALETTES := {
	"classic": ["22c55e", "ef4444", "facc15", "3b82f6", "fb923c"],
	# Okabe and Ito's, which most people with color blindness can tell apart.
	"colorblind": ["009e73", "d55e00", "f0e442", "56b4e9", "cc79a7"],
	"neon": ["39ff88", "ff2e7e", "f6ff3d", "22d3ff", "b76bff"],
	"pastel": ["86efac", "fda4af", "fde68a", "93c5fd", "fdba74"],
	"fire": ["fde047", "fbbf24", "fb923c", "f4603e", "dc2649"],
}
const OPEN_COLOR := Color("a855f7")
const STAR_POWER_COLOR := Color("67e8f9")
const MAX_INSTANCES := 512
const MAX_SPARKS := 220
## Seconds of notes placed beyond the far end, to avoid doing it every frame.
const LOOKAHEAD := 0.5
## The background is all soft light, so it is painted this many times smaller.
const BACKGROUND_SHRINK := 8
## Except the starry one, which has fine detail.
const STARS_SHRINK := 2

var engine: RhythmEngine

var _camera := Camera3D.new()
var _environment := Environment.new()
var _colors: Array[Color] = []
var _revision := -1
var _neck := MeshInstance3D.new()
var _background := ColorRect.new()
var _layers: Dictionary[String, MultiMesh] = {}
var _used: Dictionary[String, int] = {}
var _fret_nodes: Array[Node3D] = []
var _buttons: Array[MeshInstance3D] = []
var _flashes: Array[MeshInstance3D] = []
var _phases := PackedFloat32Array([1, 1, 1, 1, 1, 1])
var _lines := []
var _pillars: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var _lane_light := PackedFloat32Array([0, 0, 0, 0, 0])
var _miss_light := 0.0
## Frets that were just missed: 1 at the miss, fading to 0.
var _dim := PackedFloat32Array([0, 0, 0, 0, 0])
var _moving := Node3D.new()
var _sparks := MultiMesh.new()
var _spark_material: ShaderMaterial
var _next_spark := 0
var _clock := 0.0
var _placed_at := -INF
var _placed_state := []
var _background_view := SubViewport.new()
var _warm_up := 3
var _spark_debt := 0.0
var _star_power_glow := 0.0
var _energy := 0.0
var _first := 0
var _first_line := 0
var _next_line := 0


## It can be called again to start over.
func setup(the_engine: RhythmEngine, duration: float) -> void:
	engine = the_engine
	_lines = engine.chart.beat_lines(duration + 3.0)
	_first = 0
	_first_line = 0
	_next_line = 0
	_placed_at = -INF


func _ready() -> void:
	var layer_name := CanvasLayer.new()
	layer_name.layer = -1
	add_child(layer_name)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.material = _material(preload("res://game/background.gdshader"))
	_background_view.disable_3d = true
	_background_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_background_view.add_child(_background)
	add_child(_background_view)
	var backdrop := TextureRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.texture = _background_view.get_texture()
	backdrop.material = _material(preload("res://game/backdrop.gdshader"))
	layer_name.add_child(backdrop)

	var world := WorldEnvironment.new()
	world.environment = _environment
	_environment.background_mode = Environment.BG_CANVAS
	_environment.background_canvas_max_layer = -1
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color(0.75, 0.75, 0.85)
	_environment.ambient_light_energy = 0.75
	_environment.glow_hdr_threshold = 0.8
	_environment.glow_intensity = 0.6
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, 20, 0)
	light.light_energy = 0.9
	add_child(light)
	add_child(_camera)

	var plane := PlaneMesh.new()
	plane.size = Vector2(5.35, LENGTH + 4.0)
	plane.center_offset = Vector3(0, 0, -LENGTH / 2 + 2.0)
	_neck.mesh = plane
	_neck.material_override = _material(preload("res://game/neck.gdshader"))
	_neck.material_override.render_priority = -10
	add_child(_neck)

	var lit := _material(preload("res://game/note.gdshader"))
	var flat := _material(preload("res://game/note_flat.gdshader"))
	var lines := _material(preload("res://game/lane.gdshader"))
	var sustains := _material(preload("res://game/lane.gdshader"))
	lines.render_priority = -5
	sustains.render_priority = -4
	add_child(_moving)
	_add_layer("lines", _box(Vector3(5.2, 0.01, 1.0)), lines)
	_add_layer("sustains", _box(Vector3(1.0, 0.03, 1.0)), sustains)
	_add_layer("bases", _lathe([
		Vector2(0.455, 0.0), Vector2(0.475, 0.03), Vector2(0.47, 0.065), Vector2(0.44, 0.09), Vector2(0.38, 0.095),
	]), lit)
	_add_layer("bodies", _lathe([
		Vector2(0.4, 0.07), Vector2(0.4, 0.12), Vector2(0.38, 0.165), Vector2(0.33, 0.2), Vector2(0.24, 0.22), Vector2(0, 0.23),
	]), lit)
	_add_layer("stars", _prism(0.47, 0.4, 0.05, 0.22, 10, 0.55), lit)
	_add_layer("caps", _lathe([
		Vector2(0.2, 0.19), Vector2(0.19, 0.235), Vector2(0.16, 0.255), Vector2(0, 0.265),
	]), flat)
	_add_layer("open", _box(Vector3(5.1, 0.14, 0.3)), lit)
	_add_sparks()

	for i in 5:
		var fret := Node3D.new()
		add_child(fret)
		_fret_nodes.append(fret)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.34
		ring.outer_radius = 0.48
		ring.rings = 48
		ring.ring_segments = 16
		_rings.append(_part(ring, Color.WHITE, Vector3(0, 0.04, 0)))
		fret.add_child(_rings[i])
		fret.add_child(_part(_prism(0.36, 0.36, 0.0, 0.05, 48), Color(0.07, 0.06, 0.1), Vector3.ZERO))
		var button := _part(_lathe([
			Vector2(0.27, 0.0), Vector2(0.27, 0.06), Vector2(0.25, 0.1), Vector2(0.2, 0.12), Vector2(0, 0.13),
		]), Color.WHITE, Vector3(0, 0.03, 0))
		fret.add_child(button)
		_buttons.append(button)
	for i in 6:
		var flash_node := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(3.2, 3.2) if i < 5 else Vector2(11, 4)
		flash_node.mesh = quad
		flash_node.position = Vector3(0, 0.25, 0)
		flash_node.material_override = _material(preload("res://game/flash.gdshader"))
		flash_node.visible = false
		add_child(flash_node)
		_flashes.append(flash_node)
		var pillar := MeshInstance3D.new()
		var column := QuadMesh.new()
		column.size = Vector2(0.95 if i < 5 else 5.2, 3.0)
		pillar.mesh = column
		pillar.position = Vector3(0, 1.5, 0)
		pillar.material_override = _material(preload("res://game/pillar.gdshader"))
		pillar.visible = false
		add_child(pillar)
		_pillars.append(pillar)
	_apply_settings()
	get_viewport().size_changed.connect(_frame_camera)


static func palette(palette_name: String) -> Array[Color]:
	var colors: Array[Color] = []
	colors.assign(PALETTES[palette_name].map(func(code: String) -> Color: return Color(code)))
	return colors


func _apply_settings() -> void:
	_revision = Settings.revision
	_colors = palette(Settings.palette)
	for i in 5:
		var x := (i - 2.0) * (-1.0 if Settings.left_handed else 1.0)
		for node: Node3D in [_fret_nodes[i], _flashes[i], _pillars[i]]:
			node.position.x = x
	_neck.material_override.set_shader_parameter("style", Settings.CHOICES.neck.find(Settings.neck))
	_neck.material_override.set_shader_parameter("opacity", Settings.neck_opacity)
	_background.material.set_shader_parameter("scene", Settings.CHOICES.background.find(Settings.background))
	_background.material.set_shader_parameter("light", Settings.background_light)
	_frame_camera()


func apply_quality() -> void:
	Quality.apply(get_viewport(), _environment)


func _frame_camera() -> void:
	var dimensions := get_viewport().get_visible_rect().size
	var vertical := dimensions.x < dimensions.y
	if vertical:
		_camera.keep_aspect = Camera3D.KEEP_WIDTH
		_aim(Vector3(0, 5.6, 3.2), -3.4)
	else:
		_camera.keep_aspect = Camera3D.KEEP_HEIGHT
		_aim(Vector3(0, 4.9, 4.7), -3.6)
	apply_quality()
	var shrink := STARS_SHRINK if Settings.background == "stars" else BACKGROUND_SHRINK
	var pixels: Vector2 = get_viewport().get("size") if shrink == STARS_SHRINK else dimensions
	_background_view.size = Vector2i((pixels / shrink).ceil()).max(Vector2i(16, 16))
	_background.material.set_shader_parameter("aspect", dimensions.x / dimensions.y)


## Places the camera, turning it around the frets as chosen in the settings.
func _aim(place: Vector3, target: float) -> void:
	_camera.fov = 50
	var angle := Settings.camera * (0.28 if Settings.camera > 0.0 else 0.22)
	_camera.position = place.rotated(Vector3.LEFT, angle)
	_camera.look_at(Vector3(0, 0, target + Settings.camera * 0.5))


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


## Where the accuracy message goes: below the frets, or above the neck on a phone held
## upright, where thumbs cover that part. Either way it doesn't hide incoming notes.
func message_point() -> Vector2:
	var dimensions := get_viewport().get_visible_rect().size
	if dimensions.x < dimensions.y:
		return Vector2(dimensions.x * 0.5, 126)
	return Vector2(dimensions.x * 0.5, lerpf(fret_height(), dimensions.y, 0.82))


func flash(note: Chart.Note) -> void:
	for i in 6:
		if note.frets >> i & 1 == 0:
			continue
		_phases[i] = 0.0
		_emit_sparks(i, roundi((10 + engine.multiplier() * 3) * Settings.sparks), 1.0)
		if i < 5:
			_lane_light[i] = 1.0
			_dim[i] = 0.0
	_energy = 1.0


## A miss turns the edges red and puts out the frets that should have been played.
func flash_miss(frets: int) -> void:
	_miss_light = 1.0
	for i in 5:
		if frets >> i & 1:
			_dim[i] = 1.0


func _emit_sparks(fret: int, count: int, force: float) -> void:
	var color := _hit_color(fret)
	for i in count:
		var x := randf_range(-2.4, 2.4) if fret == 5 else _fret_nodes[fret].position.x
		var place := Vector3(x + randf_range(-0.2, 0.2), 0.2, randf_range(-0.2, 0.2))
		var motion := Vector3(randf_range(-2.2, 2.2), randf_range(3.0, 7.5), randf_range(-1.5, 1.5)) * force
		# What each axis means is explained in spark.gdshader.
		var packed := Basis(Vector3(randf_range(0.05, 0.12), _clock, 0), motion, Vector3.BACK)
		_sparks.set_instance_transform(_next_spark, Transform3D(packed, place))
		_sparks.set_instance_color(_next_spark, color.lerp(Color.WHITE, randf_range(0.0, 0.8)))
		_next_spark = (_next_spark + 1) % MAX_SPARKS


func _hit_color(fret: int) -> Color:
	if engine.active:
		return STAR_POWER_COLOR
	return OPEN_COLOR if fret == 5 else _colors[fret]


func render(time: float, delta: float) -> void:
	if _revision != Settings.revision:
		_apply_settings()
		_placed_at = -INF
	var speed := LENGTH / Settings.note_speed
	_clock += delta
	_spark_material.set_shader_parameter("clock", _clock)
	_star_power_glow = move_toward(_star_power_glow, 1.0 if engine.active else 0.0, delta * 3.0)
	_energy = move_toward(_energy, 0.0, delta * 2.5)

	var state := [engine.next_index, engine.sustains.size(), engine.hits, engine.overstrums, engine.active, _warm_up > 0]
	if state != _placed_state or time > _placed_at + LOOKAHEAD or time < _placed_at:
		_placed_state = state
		_placed_at = time
		_place_all(time, speed)
	_moving.position.z = (time - _placed_at) * speed

	while _next_line < _lines.size() and _lines[_next_line][0] <= time:
		_next_line += 1
	var beat := 0.0
	if _next_line > 0:
		beat = clampf(1.0 - (time - _lines[_next_line - 1][0]) * speed, 0.0, 1.0)

	for i in 5:
		var is_down := engine.frets >> i & 1 == 1
		var button := _buttons[i]
		button.position.y = lerpf(button.position.y, 0.0 if is_down else 0.06, minf(delta * 30.0, 1.0))
		button.material_override.albedo_color = _colors[i].lightened(0.35) if is_down else _colors[i].darkened(0.45)
		var shock := pow(1.0 - _phases[i], 2.0)
		_fret_nodes[i].scale = Vector3.ONE * (1.0 + shock * 0.3 - (0.05 if is_down else 0.0))
		_dim[i] = move_toward(_dim[i], 0.0, delta * 3.0)
		_rings[i].material_override.albedo_color = (
			_colors[i].lerp(Color.WHITE, shock * 0.8).lerp(Color(0.16, 0.14, 0.2), _dim[i] * 0.9)
		)
		_lane_light[i] = lerpf(_lane_light[i], 0.3 if is_down else 0.0, minf(delta * 7.0, 1.0))
	_miss_light = move_toward(_miss_light, 0.0, delta * 2.0)
	var held := {}
	for sustain in engine.sustains:
		held[sustain.fret] = true
	for i in 6:
		if held.has(i):
			if _phases[i] > 0.55:
				_phases[i] = 0.3
			if i < 5:
				_lane_light[i] = maxf(_lane_light[i], 0.75)
		_phases[i] = minf(_phases[i] + delta * 3.2, 1.0)
		# The first frames draw them all, invisible, so the browser compiles their shaders
		# before the song starts and not on the first hit.
		var lit := _phases[i] < 1.0 or _warm_up > 0
		_flashes[i].visible = lit
		_pillars[i].visible = lit
		if not lit:
			continue
		_flashes[i].material_override.set_shader_parameter("color", _hit_color(i))
		_pillars[i].material_override.set_shader_parameter("color", _hit_color(i))
		_pillars[i].material_override.set_shader_parameter("phase", _phases[i])
		for node in [_flashes[i], _pillars[i]]:
			node.material_override.set_shader_parameter("strength", Settings.hit_effects)
		_flashes[i].material_override.set_shader_parameter("phase", _phases[i])

	_warm_up -= 1
	# Held notes keep throwing sparks, at the same rate whatever the frame rate.
	_spark_debt = _spark_debt + delta * 26.0 * Settings.sparks if not held.is_empty() else 0.0
	while _spark_debt >= 1.0:
		_spark_debt -= 1.0
		for i: int in held:
			_emit_sparks(i, 1, 0.75)

	var neck: ShaderMaterial = _neck.material_override
	var lights := _lane_light.duplicate()
	var colors := PackedColorArray()
	for i in 5:
		colors.append(_hit_color(i))
	if Settings.left_handed:
		lights.reverse()
		colors.reverse()
	if not Settings.lane_light:
		lights.fill(0.0)
	neck.set_shader_parameter("lane_light", lights)
	neck.set_shader_parameter("lane_color", colors)
	neck.set_shader_parameter("miss", _miss_light if Settings.miss_light else 0.0)
	neck.set_shader_parameter("scroll_offset", time * speed)
	neck.set_shader_parameter("star_power", _star_power_glow)
	neck.set_shader_parameter("beat", beat)
	_background.material.set_shader_parameter("time", time)
	_background.material.set_shader_parameter("energy", _energy)
	_background.material.set_shader_parameter("star_power", _star_power_glow)


func _place_all(time: float, speed: float) -> void:
	for layer_name in _used:
		_used[layer_name] = 0
	var far := -LENGTH - LOOKAHEAD * speed
	while _first_line < _lines.size() and (time - _lines[_first_line][0]) * speed > 1.0:
		_first_line += 1
	for i in range(_first_line, _lines.size()):
		var z: float = (time - _lines[i][0]) * speed
		if z < far or not Settings.beat_lines:
			break
		var strong: bool = _lines[i][1]
		_place(
			"lines", Vector3(0, 0.005, z), Vector3(1, 1, 0.09 if strong else 0.045),
			Color(0.8, 0.77, 0.95, 0.5 if strong else 0.2)
		)
	var notes := engine.track.notes
	while _first < notes.size() and _end(notes[_first]) < time - 0.6:
		_first += 1
	for i in range(_first, notes.size()):
		var z := (time - notes[i].time) * speed
		if z < far:
			break
		_place_note(i, notes[i], z, time, speed)
	# While warming up every layer draws something, even if empty.
	for layer_name in _used:
		_layers[layer_name].visible_instance_count = maxi(_used[layer_name], 1 if _warm_up > 0 else 0)


func _end(note: Chart.Note) -> float:
	var length_value := note.longest_length()
	return engine.chart.tick_to_seconds(note.tick + length_value) if length_value else note.time


func _place_note(i: int, note: Chart.Note, z: float, time: float, speed: float) -> void:
	var state := engine.states[i]
	var missed := state == RhythmEngine.State.MISSED
	var in_star_power := note.phrase >= 0 and not engine.phrase_lost(note.phrase)
	for t in 6:
		if note.frets >> t & 1 == 0:
			continue
		var x := 0.0 if t == 5 else _fret_nodes[t].position.x
		var color := OPEN_COLOR if t == 5 else _colors[t]
		if engine.active:
			color = STAR_POWER_COLOR
		if note.lengths[t] > 0:
			var playing_now := false
			for sustain in engine.sustains:
				playing_now = playing_now or sustain.index == i and sustain.fret == t
			# lane.gdshader cuts both ends; full opacity marks the ones being played.
			var until := (time - engine.chart.tick_to_seconds(note.tick + note.lengths[t])) * speed
			if state != RhythmEngine.State.HIT or playing_now:
				var tint := color.lightened(0.45) if playing_now else color.darkened(0.15)
				if missed:
					tint = Color(0.3, 0.3, 0.35)
				tint.a = 1.0 if playing_now else 0.85
				var width := 4.6 if t == 5 else (0.3 if playing_now else 0.2)
				_place("sustains", Vector3(x, 0.02, (z + until) / 2), Vector3(width, 1, z - until), tint)
		if state == RhythmEngine.State.HIT:
			continue
		if missed:
			color = color.darkened(0.6)
		if t == 5:
			_place("open", Vector3(0, 0.07, z), Vector3.ONE, STAR_POWER_COLOR if in_star_power else color)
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
		var dimensions := Vector3.ONE * Settings.note_size
		_place("bases", Vector3(x, 0, z), dimensions, base)
		_place("stars" if in_star_power else "bodies", Vector3(x, 0, z), dimensions, color)
		# Cap: small and dark is a strum, large and white a HOPO, large and black a tap.
		var cap_color := Color.WHITE if hopo else Color(0.05, 0.04, 0.08)
		if missed:
			cap_color = cap_color.darkened(0.6)
		var cap_width := 1.35 if hopo or tap else 0.6
		_place("caps", Vector3(x, 0, z), Vector3(cap_width, 1, cap_width) * dimensions, cap_color)


func _place(layer_name: String, place: Vector3, scale_factor: Vector3, color: Color) -> void:
	var n := _used[layer_name]
	if n >= MAX_INSTANCES:
		return
	_layers[layer_name].set_instance_transform(n, Transform3D(Basis.from_scale(scale_factor.max(Vector3.ONE * 0.001)), place))
	_layers[layer_name].set_instance_color(n, color)
	_used[layer_name] = n + 1


func _add_layer(entry_name: String, mesh_shape: Mesh, material: ShaderMaterial) -> void:
	var multi := MultiMesh.new()
	_layers[entry_name] = multi
	_used[entry_name] = 0
	_moving.add_child(_instances(multi, mesh_shape, material, MAX_INSTANCES))


func _add_sparks() -> void:
	_spark_material = _material(preload("res://game/spark.gdshader"))
	var square := QuadMesh.new()
	square.size = Vector2.ONE
	add_child(_instances(_sparks, square, _spark_material, MAX_SPARKS))
	# Born long ago, so none shows until it is used.
	var unused := Transform3D(Basis(Vector3(0, -100, 0), Vector3.UP, Vector3.BACK), Vector3.ZERO)
	for i in MAX_SPARKS:
		_sparks.set_instance_transform(i, unused)
	_sparks.visible_instance_count = MAX_SPARKS


static func _instances(
	multi: MultiMesh, mesh_shape: Mesh, material: ShaderMaterial, count: int
) -> MultiMeshInstance3D:
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh_shape
	multi.instance_count = count
	multi.visible_instance_count = 0
	multi.custom_aabb = AABB(Vector3(-4, -2, -3 * LENGTH), Vector3(8, 8, 4 * LENGTH))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


static func _part(mesh_shape: Mesh, color: Color, place: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.3
	material.rim_enabled = true
	material.rim = 0.5
	piece.mesh = mesh_shape
	piece.material_override = material
	piece.position = place
	return piece


static func _box(dimensions: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = dimensions
	return box


## Round piece from its outline: points (radius, height) from bottom to top.
static func _lathe(outline: Array[Vector2], sides := 40) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		var before := outline[maxi(i - 1, 0)]
		var slope := outline[mini(i + 1, outline.size() - 1)] - before
		for k in sides + 1:
			var around := Vector3(sin(TAU * k / sides), 0, -cos(TAU * k / sides))
			s.set_normal((around * slope.y + Vector3.DOWN * slope.x).normalized())
			s.add_vertex(around * outline[i].x + Vector3.UP * outline[i].y)
	for i in outline.size() - 1:
		for k in sides:
			var a := i * (sides + 1) + k
			var b := a + sides + 1
			for index: int in [a, a + 1, b, a + 1, b + 1, b]:
				s.add_index(index)
	return s.commit()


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
