class_name Escenario
extends Node3D
## El mástil en 3D: coloca cada nota según lo que le falta para sonar.
## Las notas se pintan con MultiMesh, así que cientos de ellas cuestan pocas llamadas.

const LARGO := 22.0
const COLORES: Array[Color] = [
	Color("22c55e"), Color("ef4444"), Color("facc15"), Color("3b82f6"), Color("fb923c"),
]
const COLOR_AIRE := Color("a855f7")
const COLOR_SP := Color("67e8f9")
const MAXIMO := 512

var motor: Motor

var _camara := Camera3D.new()
var _mastil := MeshInstance3D.new()
var _fondo := ColorRect.new()
var _capas: Dictionary[String, MultiMesh] = {}
var _usadas: Dictionary[String, int] = {}
var _trastes: Array[Node3D] = []
var _botones: Array[MeshInstance3D] = []
var _destellos: Array[MeshInstance3D] = []
var _fases := PackedFloat32Array([1, 1, 1, 1, 1, 1])
var _lineas := []
var _brillo_sp := 0.0
var _energia := 0.0
var _primera := 0
var _primera_linea := 0


func preparar(el_motor: Motor, duracion: float) -> void:
	motor = el_motor
	_lineas = motor.partitura.lineas_de_pulso(duracion + 3.0)


func _ready() -> void:
	var capa := CanvasLayer.new()
	capa.layer = -1
	add_child(capa)
	_fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fondo.material = _material(preload("res://juego/fondo.gdshader"))
	capa.add_child(_fondo)

	var mundo := WorldEnvironment.new()
	mundo.environment = Environment.new()
	mundo.environment.background_mode = Environment.BG_CANVAS
	mundo.environment.background_canvas_max_layer = -1
	mundo.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	mundo.environment.ambient_light_color = Color(0.75, 0.75, 0.85)
	mundo.environment.ambient_light_energy = 0.75
	add_child(mundo)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-60, 20, 0)
	luz.light_energy = 0.9
	add_child(luz)
	add_child(_camara)

	var plano := PlaneMesh.new()
	plano.size = Vector2(5.35, LARGO + 2.0)
	plano.center_offset = Vector3(0, 0, -LARGO / 2 + 1.0)
	_mastil.mesh = plano
	_mastil.material_override = _material(preload("res://juego/mastil.gdshader"))
	_mastil.material_override.render_priority = -10
	add_child(_mastil)

	_capa("lineas", _caja(Vector3(5.2, 0.01, 1.0)), true)
	_capa("largas", _caja(Vector3(1.0, 0.03, 1.0)), true)
	_capa("bases", _prisma(0.46, 0.46, 0.0, 0.09, 24))
	_capa("cuerpos", _prisma(0.4, 0.33, 0.09, 0.21, 24))
	_capa("estrellas", _prisma(0.47, 0.4, 0.05, 0.22, 10, 0.55))
	_capa("tapas", _prisma(0.2, 0.17, 0.2, 0.26, 20), true)
	_capa("aire", _caja(Vector3(5.1, 0.14, 0.3)))

	for i in 5:
		var traste := Node3D.new()
		traste.position.x = i - 2.0
		add_child(traste)
		_trastes.append(traste)
		var aro := TorusMesh.new()
		aro.inner_radius = 0.34
		aro.outer_radius = 0.48
		aro.rings = 32
		aro.ring_segments = 10
		traste.add_child(_pieza(aro, COLORES[i], Vector3(0, 0.04, 0)))
		traste.add_child(_pieza(_prisma(0.36, 0.36, 0.0, 0.05, 24), Color(0.07, 0.06, 0.1), Vector3.ZERO))
		var boton := _pieza(_prisma(0.27, 0.22, 0.0, 0.12, 24), COLORES[i].darkened(0.45), Vector3(0, 0.03, 0))
		traste.add_child(boton)
		_botones.append(boton)
	for i in 6:
		var destello := MeshInstance3D.new()
		var cuadro := QuadMesh.new()
		cuadro.size = Vector2(2.3, 2.3) if i < 5 else Vector2(8, 2.5)
		destello.mesh = cuadro
		destello.position = Vector3(i - 2.0 if i < 5 else 0.0, 0.25, 0)
		destello.material_override = _material(preload("res://juego/destello.gdshader"))
		destello.material_override.set_shader_parameter("color", COLORES[i] if i < 5 else COLOR_AIRE)
		destello.visible = false
		add_child(destello)
		_destellos.append(destello)
	if Ajustes.zurdo:
		for i in 5:
			_trastes[i].position.x *= -1
			_destellos[i].position.x *= -1
	get_viewport().size_changed.connect(_encuadrar)
	_encuadrar()


func _encuadrar() -> void:
	var tamano := get_viewport().get_visible_rect().size
	var vertical := tamano.x < tamano.y
	if vertical:
		_camara.keep_aspect = Camera3D.KEEP_WIDTH
		_camara.fov = 50
		_camara.position = Vector3(0, 5.6, 3.2)
		_camara.look_at(Vector3(0, 0, -3.4))
	else:
		_camara.keep_aspect = Camera3D.KEEP_HEIGHT
		_camara.fov = 50
		_camara.position = Vector3(0, 4.9, 4.7)
		_camara.look_at(Vector3(0, 0, -3.6))
	_fondo.material.set_shader_parameter("proporcion", tamano.x / tamano.y)


## Carril que cae bajo un punto de la pantalla, aunque quede algo fuera del mástil.
func carril_en(punto: Vector2) -> int:
	var mejor := 0
	var distancia := INF
	for i in 5:
		var d := absf(_camara.unproject_position(_trastes[i].global_position).x - punto.x)
		if d < distancia:
			distancia = d
			mejor = i
	return mejor


func altura_de_trastes() -> float:
	return _camara.unproject_position(Vector3.ZERO).y


func destellar(nota: Partitura.Nota) -> void:
	for i in 6:
		if nota.trastes >> i & 1:
			_fases[i] = 0.0
	_energia = 1.0


func pintar(tiempo: float, delta: float) -> void:
	var rapidez := LARGO / Ajustes.velocidad
	for capa in _usadas:
		_usadas[capa] = 0
	_brillo_sp = move_toward(_brillo_sp, 1.0 if motor.activo else 0.0, delta * 3.0)
	_energia = move_toward(_energia, 0.0, delta * 2.5)

	var pulso := 0.0
	while _primera_linea < _lineas.size() and (tiempo - _lineas[_primera_linea][0]) * rapidez > 1.0:
		_primera_linea += 1
	for i in range(_primera_linea, _lineas.size()):
		var z: float = (tiempo - _lineas[i][0]) * rapidez
		if z < -LARGO:
			break
		if z > 0.0:
			pulso = 1.0 - z
		var fuerte: bool = _lineas[i][1]
		var opaco := (0.5 if fuerte else 0.2) * _cercania(z)
		_poner("lineas", Vector3(0, 0.005, z), Vector3(1, 1, 0.09 if fuerte else 0.045), Color(0.8, 0.77, 0.95, opaco))

	var notas := motor.pista.notas
	while _primera < notas.size() and _fin(notas[_primera]) < tiempo - 0.6:
		_primera += 1
	for i in range(_primera, notas.size()):
		var nota := notas[i]
		var z := (tiempo - nota.tiempo) * rapidez
		if z < -LARGO:
			break
		_pintar_nota(i, nota, z, tiempo, rapidez)
	for capa in _usadas:
		_capas[capa].visible_instance_count = _usadas[capa]

	for i in 5:
		var pulsado := motor.trastes >> i & 1 == 1
		var boton := _botones[i]
		boton.position.y = lerpf(boton.position.y, 0.0 if pulsado else 0.06, minf(delta * 30.0, 1.0))
		boton.material_override.albedo_color = COLORES[i].lightened(0.35) if pulsado else COLORES[i].darkened(0.45)
	var mantenidos := {}
	for larga in motor.largas:
		mantenidos[larga.traste] = true
	for i in 6:
		if mantenidos.has(i) and _fases[i] > 0.55:
			_fases[i] = 0.25
		_fases[i] = minf(_fases[i] + delta * 4.0, 1.0)
		_destellos[i].visible = _fases[i] < 1.0
		_destellos[i].material_override.set_shader_parameter("fase", _fases[i])

	var mastil: ShaderMaterial = _mastil.material_override
	mastil.set_shader_parameter("avance", tiempo * rapidez)
	mastil.set_shader_parameter("star_power", _brillo_sp)
	mastil.set_shader_parameter("pulso", pulso)
	_fondo.material.set_shader_parameter("tiempo", tiempo)
	_fondo.material.set_shader_parameter("energia", _energia)
	_fondo.material.set_shader_parameter("star_power", _brillo_sp)


func _fin(nota: Partitura.Nota) -> float:
	var largo := nota.largo_maximo()
	return motor.partitura.tick_a_segundos(nota.tick + largo) if largo else nota.tiempo


func _pintar_nota(i: int, nota: Partitura.Nota, z: float, tiempo: float, rapidez: float) -> void:
	var estado := motor.estados[i]
	var fallada := estado == Motor.Estado.FALLADA
	var tamano := _cercania(z)
	var de_sp := nota.frase >= 0 and not motor.frase_perdida(nota.frase)
	for t in 6:
		if nota.trastes >> t & 1 == 0:
			continue
		var x := 0.0 if t == 5 else _trastes[t].position.x
		var color := COLOR_AIRE if t == 5 else COLORES[t]
		if motor.activo:
			color = COLOR_SP
		if nota.largos[t] > 0:
			var sonando := false
			for larga in motor.largas:
				sonando = sonando or larga.indice == i and larga.traste == t
			var hasta := (tiempo - motor.partitura.tick_a_segundos(nota.tick + nota.largos[t])) * rapidez
			var desde := 0.0 if sonando else minf(z, 1.5)
			hasta = maxf(hasta, -LARGO)
			if desde > hasta and (estado != Motor.Estado.ACERTADA or sonando):
				var tono := color.lightened(0.45) if sonando else color.darkened(0.15)
				if fallada:
					tono = Color(0.3, 0.3, 0.35)
				tono.a = 0.85
				var ancho := 4.6 if t == 5 else (0.3 if sonando else 0.2)
				_poner("largas", Vector3(x, 0.02, (desde + hasta) / 2), Vector3(ancho, 1, desde - hasta), tono)
		if estado == Motor.Estado.ACERTADA or z > 1.6:
			continue
		if fallada:
			color = color.darkened(0.6)
		var escala := Vector3.ONE * tamano
		if t == 5:
			_poner("aire", Vector3(0, 0.07, z), escala, COLOR_SP if de_sp else color)
			continue
		var tap := nota.tipo == Partitura.Tipo.TAP
		var hopo := nota.tipo == Partitura.Tipo.HOPO
		var base := Color(0.9, 0.88, 0.95)
		if de_sp:
			base = COLOR_SP
		elif tap:
			base = Color(0.1, 0.09, 0.14)
		if fallada:
			base = base.darkened(0.6)
		_poner("bases", Vector3(x, 0, z), escala, base)
		_poner("estrellas" if de_sp else "cuerpos", Vector3(x, 0, z), escala, color)
		# Tapa: pequeña y oscura se rasguea, grande y blanca es HOPO, grande y negra es tap.
		var tapa := Color.WHITE if hopo else Color(0.05, 0.04, 0.08)
		if fallada:
			tapa = tapa.darkened(0.6)
		var ancho_tapa := 1.35 if hopo or tap else 0.6
		_poner("tapas", Vector3(x, 0, z), Vector3(ancho_tapa, 1, ancho_tapa) * tamano, tapa)


## De 0 al fondo a 1 cerca: las notas crecen al entrar en vez de aparecer de golpe.
func _cercania(z: float) -> float:
	return smoothstep(-LARGO, -LARGO * 0.72, z)


func _poner(capa: String, lugar: Vector3, escala: Vector3, color: Color) -> void:
	var n := _usadas[capa]
	if n >= MAXIMO:
		return
	_capas[capa].set_instance_transform(n, Transform3D(Basis.from_scale(escala.max(Vector3.ONE * 0.001)), lugar))
	_capas[capa].set_instance_color(n, color)
	_usadas[capa] = n + 1


func _capa(nombre: String, malla: Mesh, plana := false) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = malla
	multi.instance_count = MAXIMO
	multi.visible_instance_count = 0
	multi.custom_aabb = AABB(Vector3(-3, -1, -LARGO - 1), Vector3(6, 3, LARGO + 4))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.45
	if plana:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if nombre in ["lineas", "largas"]:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.render_priority = -5 if nombre == "lineas" else -4
	var nodo := MultiMeshInstance3D.new()
	nodo.multimesh = multi
	nodo.material_override = material
	add_child(nodo)
	_capas[nombre] = multi
	_usadas[nombre] = 0


static func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


static func _pieza(malla: Mesh, color: Color, lugar: Vector3) -> MeshInstance3D:
	var pieza := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.5
	pieza.mesh = malla
	pieza.material_override = material
	pieza.position = lugar
	return pieza


static func _caja(tamano: Vector3) -> BoxMesh:
	var caja := BoxMesh.new()
	caja.size = tamano
	return caja


## Prisma entre dos alturas. Con «entrante» menor que 1 sale una estrella.
static func _prisma(
	radio_abajo: float, radio_arriba: float, abajo: float, arriba: float, lados: int, entrante := 1.0
) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(-1)
	var punto := func(i: int, radio: float, y: float) -> Vector3:
		var r := radio * (entrante if i % 2 else 1.0)
		return Vector3(sin(TAU * i / lados) * r, y, -cos(TAU * i / lados) * r)
	for i in lados:
		var a: Vector3 = punto.call(i, radio_abajo, abajo)
		var b: Vector3 = punto.call(i + 1, radio_abajo, abajo)
		var c: Vector3 = punto.call(i, radio_arriba, arriba)
		var d: Vector3 = punto.call(i + 1, radio_arriba, arriba)
		for v: Vector3 in [Vector3(0, arriba, 0), c, d, c, a, b, c, b, d]:
			s.add_vertex(v)
	s.generate_normals()
	return s.commit()
