@abstract
extends Node3D
## Shared line and fragment batches for Typhoon, Express and Ricochet.
## The manager scrubs these directly. Standalone previews use _process.

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const ArenaImpact = preload("res://game/factory/boss/ultras/ultra_annihilator.gd").ArenaImpact

const GOLD := Color(1.0, 0.64, 0.11)
const INK := Color(0.055, 0.1, 0.19)

var duration: float
var elapsed: float = 0.0
var reduced_motion: bool = false
var auto_free: bool = true

var _boss: Vector3
var _impact: ArenaImpact
var _scene: PackedScene
var _lines: MultiMesh
var _line_mat: ShaderMaterial
var _gems: MultiMesh
var _used := 0
var _paint: ShaderMaterial
## The duel dims the drawn lines: one batch spans the arena, so it dims as one.
var hush := 1.0


@abstract func _draw_frame(t: float) -> void


func _build_batches(model: String, tint: Color, energy: float, gem_count: int) -> void:
	if DisplayServer.get_name() != "headless" and ResourceLoader.exists(model):
		_scene = ResourceLoader.load(model) as PackedScene
	_paint = ShaderMaterial.new()
	_paint.shader = Shader.new()
	_paint.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
instance uniform float seen = 1.0;
void fragment() {
	ALBEDO = COLOR.rgb * 1.35;
	ALPHA = COLOR.a * seen;
}
"""
	_line_mat = Vfx.make_beam_material(Color.WHITE, tint, energy, 2.1, 1.6, 0.0)
	_lines = _batch(Vfx.line_mesh(_line_mat), 2048)
	var gem := SphereMesh.new()
	gem.radial_segments = 4
	gem.rings = 1
	_gems = _batch(gem, gem_count)


func _process(delta: float) -> void:
	step_visual(elapsed + delta)
	if auto_free and elapsed >= duration:
		queue_free()


func step_visual(t: float) -> void:
	elapsed = clampf(t, 0.0, duration)
	visible = elapsed < duration
	if _lines == null:
		return
	_used = 0
	_gems.visible_instance_count = 0
	Vfx.animate(_line_mat, elapsed, 0.84 * hush, reduced_motion)
	_draw_frame(elapsed)
	_lines.visible_instance_count = _used


func active_node_count() -> int:
	return _count(self) if visible else 0


func _count(root: Node3D) -> int:
	var total := 0
	for child in root.get_children():
		if child is Node3D and child.visible:
			total += 1 + _count(child)
	return total


func _batch(mesh: PrimitiveMesh, capacity: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = capacity
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = batch
	if not mesh.material:
		holder.material_override = _paint
	holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(holder)
	return batch


func _part(root: Node3D, label: String, mesh: PrimitiveMesh, pos: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.position = pos
	part.scale = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 0.5
	part.material_override = mat
	root.add_child(part)
	return part


func _line(a: Vector3, b: Vector3, width: float, tint: Color) -> void:
	var delta := b - a
	if delta.length_squared() < 0.000001 or width <= 0.0001 or tint.a <= 0.001:
		return
	var frame := Vfx.line_basis(delta, width)
	_lines.set_instance_transform(_used, Transform3D(frame, (a + b) * 0.5))
	_lines.set_instance_color(_used, tint)
	_used += 1


func _rad(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


func _ring(center: Vector3, radius: float, width: float, tint: Color, sides := 72, phase := 0.0, plane := Basis.IDENTITY) -> void:
	var last := center + plane * _rad(phase) * radius
	for i in range(1, sides + 1):
		var point := center + plane * _rad(phase + TAU * i / sides) * radius
		_line(last, point, width, tint)
		last = point


func _noise(i: int) -> float:
	return fposmod(sin(i * 78.233 + 1.7) * 43758.5453, 1.0)
