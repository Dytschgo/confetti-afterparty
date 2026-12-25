extends MeshInstance3D
## Wisps of air on their way into the nozzle. The ribbons stand still in one
## mesh; the shader bends them, so a step costs three numbers.

const WISPS := 6
const SEGMENTS := 8
const PAINT := preload("res://game/vacuum_airflow.gdshader")
const BOUNDS := AABB(Vector3(-0.75, -0.15, -1.2), Vector3(1.5, 0.65, 1.3))

var _meshes := {} # low graphics or not: the ribbons
var strength := 0.0
var phase := 0.0
var _paint := ShaderMaterial.new()

func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = BOUNDS
	_paint.shader = PAINT
	material_override = _paint
	mesh = _ribbons(false)
	hide()

func reset() -> void:
	strength = 0.0
	hide()

func animate(delta: float, active: bool, low: bool, eye: Vector3) -> void:
	strength = move_toward(strength, 1.0 if active else 0.0, delta / (0.10 if active else 0.18))
	visible = strength > 0.0
	if not visible:
		return
	phase = fposmod(phase + delta / 0.48, 1.0)
	mesh = _ribbons(low)
	_paint.set_shader_parameter(&"phase", phase)
	_paint.set_shader_parameter(&"strength", strength)
	_paint.set_shader_parameter(&"eye", to_local(eye))

## UV: place along the wisp, and which edge. UV2: which wisp.
func _ribbons(low: bool) -> ArrayMesh:
	if _meshes.has(low):
		return _meshes[low]
	var points := PackedVector3Array()
	var along := PackedVector2Array()
	var which := PackedVector2Array()
	var ids := PackedInt32Array()
	for index in range(0, WISPS, 2 if low else 1):
		for step in SEGMENTS + 1:
			var b := points.size()
			for side: float in [-1.0, 1.0]:
				points.append(Vector3.ZERO)
				along.append(Vector2(float(step) / SEGMENTS, side))
				which.append(Vector2(index, 0.0))
			if step:
				ids.append_array([b - 2, b - 1, b, b, b - 1, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = along
	arrays[Mesh.ARRAY_TEX_UV2] = which
	arrays[Mesh.ARRAY_INDEX] = ids
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	made.custom_aabb = BOUNDS
	_meshes[low] = made
	return made
