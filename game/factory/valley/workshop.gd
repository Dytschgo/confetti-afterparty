extends Node3D
## One batch per primitive/material on each independently moving part.
## All dimensions are full extents. The cylinder and cone point up.
const GOLD := Color("ffb637")
const CREAM := Color("fff0bc")
const INK := Color("172337")
const BRASS := Color("ac5724")
const TEAL := Color("027b80")
const RED := Color("b42540")
const Z_AXIS := Vector3(PI / 2.0, 0, 0)
const X_AXIS := Vector3(0, 0, PI / 2.0)
enum { BLOCK, DRUM, BALL, CONE, LAMP, FLARE, GILT }

var _parts: Dictionary = {}


func part(kind: int, p: Vector3, size: Vector3, color: Color, angles := Vector3.ZERO) -> void:
	if not _parts.has(kind):
		_parts[kind] = []
	var basis3 := Basis.from_euler(angles) * Basis.from_scale(size)
	_parts[kind].append([Transform3D(basis3, p), color])


func block(p: Vector3, size: Vector3, color: Color, angles := Vector3.ZERO) -> void:
	part(BLOCK, p, size, color, angles)


func drum(p: Vector3, radius: float, height: float, color: Color, angles := Vector3.ZERO) -> void:
	part(DRUM, p, Vector3(radius * 2, height, radius * 2), color, angles)


func ball(p: Vector3, size: Vector3, color: Color) -> void:
	part(BALL, p, size, color)


func lamp(p: Vector3, size: Vector3, color: Color) -> void:
	part(LAMP, p, size, color)


func beam(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var v := b - a
	var angles := Vector3(0, -atan2(v.z, v.x), atan2(v.y, Vector2(v.x, v.z).length()))
	block((a + b) * 0.5, Vector3(v.length(), width, width), color, angles)


func arch(p: Vector3, radius: float, width: float, color: Color, side := false) -> void:
	var right := Vector3.BACK if side else Vector3.RIGHT
	var prev := p + right * radius
	for i in range(1, 13):
		var a := PI * i / 12.0
		var point := p + (right * cos(a) + Vector3.UP * sin(a)) * radius
		beam(prev, point, width, color)
		prev = point


func sun(p: Vector3, r: float) -> void:
	for i in 24:
		var a := TAU * i / 24.0
		var ray := Vector3(-sin(a), cos(a), 0)
		part(CONE, p + ray * r * 1.15, Vector3(0.37, 0.95 if i % 2 == 0 else 0.64, 0.21) * r,
				GOLD if i % 2 == 0 else BRASS, Vector3(0, 0, a))
	drum(p, r, r * 0.25, BRASS, Z_AXIS)
	ball(p, Vector3(1.93, 1.93, 0.62) * r, GOLD)
	for side: float in [-1.0, 1.0]:
		arch(p + Vector3(0.36 * side, 0.13, 0.306) * r, r * 0.17, r * 0.065, INK)
	for i in range(-5, 5):
		var a := i * 0.1
		var b := a + 0.1
		beam(p + Vector3(a, a * a - 0.36, 0.31) * r,
				p + Vector3(b, b * b - 0.36, 0.31) * r, r * 0.072, INK)


func gear(radius: float, wheel := false) -> void:
	for i in 24:
		var a := TAU * i / 24.0
		var unit := Vector3(-sin(a), cos(a), 0)
		block(unit * radius, Vector3(0.28, 0.12, 0.23) * radius, GOLD, Vector3(0, 0, a))
		block(unit * radius * 1.08, Vector3(0.12, 0.18, 0.39) * radius,
				TEAL if wheel else BRASS, Vector3(0, 0, a))
		if i % 3 == 0:
			block(unit * radius * 0.5, Vector3(0.11, 1, 0.14) * radius, GOLD, Vector3(0, 0, a))
	drum(Vector3.ZERO, radius * 0.29, radius * 0.38, BRASS, Z_AXIS)
	drum(Vector3.ZERO, radius * 0.15, radius * 0.48, GOLD, Z_AXIS)


static func make_mesh(kind: int, low: bool) -> Mesh:
	var mesh: Mesh
	if kind in [DRUM, CONE, FLARE]:
		var cylinder := CylinderMesh.new()
		cylinder.height = 1
		cylinder.radial_segments = 10 if low else 16
		cylinder.rings = 0
		if kind == CONE:
			cylinder.top_radius = 0
		elif kind == FLARE:
			cylinder.top_radius = 0.26
		mesh = cylinder
	elif kind == BALL or kind == LAMP:
		var sphere := SphereMesh.new()
		sphere.radial_segments = 10 if low else 16
		sphere.rings = 5 if low else 8
		mesh = sphere
	else:
		mesh = BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.38 if kind in [DRUM, BALL, FLARE, GILT] else 0.8
	mat.metallic = 0.28 if kind in [DRUM, FLARE, GILT] else 0.04
	if kind == LAMP:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	(mesh as PrimitiveMesh).material = mat
	return mesh


func bake(meshes: Array[Mesh], shadows := false) -> void:
	for kind: int in _parts:
		var items: Array = _parts[kind]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = meshes[kind]
		batch.instance_count = items.size()
		for i in items.size():
			batch.set_instance_transform(i, items[i][0])
			batch.set_instance_color(i, items[i][1])
		var view := MultiMeshInstance3D.new()
		view.multimesh = batch
		if not shadows:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)
	_parts.clear()
