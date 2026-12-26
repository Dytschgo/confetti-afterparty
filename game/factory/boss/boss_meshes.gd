extends RefCounted
## Procedural geometry and materials shared by the Proprietor fight.
## The Proprietor himself is sculpted in Blender (assets/*.glb, assembled by
## proprietor_rig.gd); the arena, projectiles and effects are generated here at
## load. SurfaceTool meshes use double-sided materials so their lighting is
## correct whatever the winding.

const RAINBOW := [
	Color(1.0, 0.22, 0.52), Color(1.0, 0.58, 0.12), Color(1.0, 0.9, 0.2),
	Color(0.3, 0.92, 0.45), Color(0.2, 0.82, 1.0), Color(0.62, 0.38, 1.0)
]

## Combat and victory confetti: magenta, gold, cyan, tangerine, violet.
const FESTIVAL := [
	Color(1.0, 0.2, 0.62), Color(1.0, 0.8, 0.22), Color(0.22, 0.86, 1.0),
	Color(1.0, 0.52, 0.16), Color(0.66, 0.36, 1.0)
]

## An internal shadow moves, hides and shatters with its part. One draw per
## casting joint, however many paints it wears.
static func shadows(model: Node3D, paint: Material = null) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not part.has_meta(&"rig_shadow") or part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			continue
		var shade := MeshInstance3D.new()
		shade.mesh = part.get_meta(&"rig_shadow")
		shade.material_override = paint
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		part.add_child(shade, false, Node.INTERNAL_MODE_BACK)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func lit(color: Color, metallic := 0.0, roughness := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

## Paper, folds and anything built from SurfaceTool: double sided.
static func paper(color: Color, roughness := 0.55, metallic := 0.0) -> StandardMaterial3D:
	var m := lit(color, metallic, roughness)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## Self-lit surface that still catches the scene light a little.
static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r * 0.3, color.g * 0.3, color.b * 0.3, 1.0)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## Additive fresnel edge drawn as a material's next pass: a crisp gilt rim
## that reads on silhouettes and pleat creases whatever the scene light.
const RIM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 rim_color : source_color = vec4(1.0, 0.78, 0.4, 1.0);
uniform float power = 3.0;
uniform float strength = 0.6;
void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge = pow(clamp(1.0 - facing, 0.0, 1.0), power);
	ALBEDO = rim_color.rgb * strength;
	ALPHA = clamp(edge, 0.0, 1.0);
}
"""
static var _rim_shader: Shader
## Shared meshes built once per fight (e.g. the re-skinned origami crane).
static var _cache := {}

static func clear_cache() -> void:
	_rim_shader = null
	_cache.clear()

static func cache_get(key: StringName) -> Variant:
	return _cache.get(key)

static func cache_put(key: StringName, value: Variant) -> void:
	_cache[key] = value

## With the lens inside a wing or a train, dozens of folds can cover a pixel.
## When the surface is already a ghost, leave the shadow samples to the
## solid scene behind it. Keep the original rim passes,
## emission, opacity and shadow casters. Never edit a shared imported material.
class FadedSurfaces:
	var _copies := {}
	var _surfaces := {}
	var _faded := {}

	func prepare(root: Node3D, vertex_light := false) -> void:
		for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if not part.mesh or part.material_override:
				continue
			var surfaces := {}
			for i in part.mesh.get_surface_count():
				var paint := part.get_active_material(i) as BaseMaterial3D
				if not paint or paint.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL:
					continue
				if not _copies.has(paint):
					var thin := paint.duplicate() as BaseMaterial3D
					# Textured relics need per-pixel highlights. The broad,
					# plain paper panels of the wings can use vertex light.
					if vertex_light:
						thin.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
					thin.disable_receive_shadows = true
					_copies[paint] = thin
				surfaces[i] = [part.get_surface_override_material(i), _copies[paint]]
			if not surfaces.is_empty():
				_surfaces[part] = surfaces

	func update(part: GeometryInstance3D) -> void:
		var thin := part.transparency >= 0.8
		if not _surfaces.has(part) or thin == _faded.has(part):
			return
		if thin:
			_faded[part] = true
		else:
			_faded.erase(part)
		var surfaces: Dictionary = _surfaces[part]
		for i: int in surfaces:
			(part as MeshInstance3D).set_surface_override_material(i, surfaces[i][int(thin)])

static func rim_pass(color: Color, power := 3.0, strength := 0.6) -> ShaderMaterial:
	if _rim_shader == null:
		_rim_shader = Shader.new()
		_rim_shader.code = RIM_SHADER
	var m := ShaderMaterial.new()
	m.shader = _rim_shader
	m.set_shader_parameter("rim_color", color)
	m.set_shader_parameter("power", power)
	m.set_shader_parameter("strength", strength)
	return m

## Soft round sprite for additive sparks and glints (no hard square edges).
static func soft_dot(size := 64) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.22, 0.55, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.18), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = size
	t.height = size
	return t

## Additive, vertex-coloured, unshaded: telegraphs, trails and sparks.
static func additive(color := Color.WHITE, billboard := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	m.disable_receive_shadows = true
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	return m

## Opaque unshaded vertex colour, used for confetti flakes.
static func flake(billboard := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	return m

static func festival_gradient() -> Gradient:
	var g := Gradient.new()
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in FESTIVAL.size():
		offsets.append(float(i) / float(FESTIVAL.size() - 1))
		colors.append(FESTIVAL[i])
	g.offsets = offsets
	g.colors = colors
	# Constant steps so every flake is one clean festival colour, never a blend.
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	return g

## Shrinks a particle toward the end of its life.
static func fade_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 1.0))
	c.add_point(Vector2(0.7, 0.8))
	c.add_point(Vector2(1.0, 0.0))
	return c

static func mesh_node(mesh: Mesh, material: Material, parent: Node3D, at := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	parent.add_child(mi)
	return mi

static func sphere(radius: float, segments := 24) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = segments
	s.rings = maxi(6, segments / 2)
	return s

static func cylinder(top: float, bottom: float, height: float, segments := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = segments
	c.rings = 1
	return c

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func torus(inner: float, outer: float, rings := 32, sides := 8) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = rings
	t.ring_segments = sides
	return t

static func capsule(radius: float, height: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = maxf(height, radius * 2.0 + 0.01)
	c.radial_segments = 10
	c.rings = 3
	return c

## A folded fan in the XY plane around +Z. Creases alternate in depth; `jag`
## shortens every other outer point so the edge reads as feathers.
static func pleated_fan(inner: float, outer: float, from_deg: float, to_deg: float, folds: int, depth: float, jag := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var count := maxi(folds, 1)
	for i in count:
		var a0 := deg_to_rad(lerpf(from_deg, to_deg, float(i) / float(count)))
		var a1 := deg_to_rad(lerpf(from_deg, to_deg, float(i + 1) / float(count)))
		var z0 := depth if i % 2 == 0 else -depth
		var z1 := -z0
		var r0 := outer if i % 2 == 0 else outer * (1.0 - jag)
		var r1 := outer if (i + 1) % 2 == 0 else outer * (1.0 - jag)
		var in0 := Vector3(cos(a0) * inner, sin(a0) * inner, z0 * inner / maxf(outer, 0.001))
		var in1 := Vector3(cos(a1) * inner, sin(a1) * inner, z1 * inner / maxf(outer, 0.001))
		var out0 := Vector3(cos(a0) * r0, sin(a0) * r0, z0)
		var out1 := Vector3(cos(a1) * r1, sin(a1) * r1, z1)
		st.add_vertex(in0)
		st.add_vertex(out0)
		st.add_vertex(out1)
		st.add_vertex(in0)
		st.add_vertex(out1)
		st.add_vertex(in1)
	st.generate_normals()
	return st.commit()

## A smooth tube following a polyline.
static func tube(points: PackedVector3Array, radius: float, sides := 6, taper := 0.0) -> ArrayMesh:
	var n := points.size()
	if n < 2:
		return ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var t: Vector3
		if i == 0:
			t = points[1] - points[0]
		elif i == n - 1:
			t = points[i] - points[i - 1]
		else:
			t = points[i + 1] - points[i - 1]
		t = t.normalized()
		var up := Vector3.UP if absf(t.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		var side := t.cross(up).normalized()
		var up2 := side.cross(t).normalized()
		var r := radius * (1.0 - taper * float(i) / float(n - 1))
		for s in sides:
			var a := TAU * float(s) / float(sides)
			st.add_vertex(points[i] + (side * cos(a) + up2 * sin(a)) * r)
	for i in n - 1:
		for s in sides:
			var a0 := i * sides + s
			var a1 := i * sides + (s + 1) % sides
			var b0 := a0 + sides
			var b1 := a1 + sides
			st.add_index(a0)
			st.add_index(b0)
			st.add_index(a1)
			st.add_index(a1)
			st.add_index(b0)
			st.add_index(b1)
	st.generate_normals()
	return st.commit()

## Flat annulus (or arc of one) in the XZ plane, facing up.
static func ring(inner: float, outer: float, segments := 64, from_deg := 0.0, to_deg := 360.0, y := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(segments, 3)
	for i in n:
		var a0 := deg_to_rad(lerpf(from_deg, to_deg, float(i) / float(n)))
		var a1 := deg_to_rad(lerpf(from_deg, to_deg, float(i + 1) / float(n)))
		var i0 := Vector3(cos(a0) * inner, y, sin(a0) * inner)
		var o0 := Vector3(cos(a0) * outer, y, sin(a0) * outer)
		var i1 := Vector3(cos(a1) * inner, y, sin(a1) * inner)
		var o1 := Vector3(cos(a1) * outer, y, sin(a1) * outer)
		for v: Vector3 in [i0, o0, o1, i0, o1, i1]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()

## The origami crane, ~1 m wingspan, beak toward -Z.
static func crane() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tris: Array[PackedVector3Array] = [
		# keel
		PackedVector3Array([Vector3(0, 0.0, -0.32), Vector3(0, 0.17, 0.0), Vector3(0, 0.0, 0.32)]),
		PackedVector3Array([Vector3(0, 0.0, -0.32), Vector3(0, 0.0, 0.32), Vector3(0, -0.14, 0.0)]),
		# wings, folded once
		PackedVector3Array([Vector3(0, 0.1, -0.22), Vector3(-0.45, 0.2, 0.02), Vector3(0, 0.1, 0.26)]),
		PackedVector3Array([Vector3(-0.45, 0.2, 0.02), Vector3(-0.98, 0.36, 0.16), Vector3(0, 0.1, 0.26)]),
		PackedVector3Array([Vector3(0, 0.1, -0.22), Vector3(0, 0.1, 0.26), Vector3(0.45, 0.2, 0.02)]),
		PackedVector3Array([Vector3(0.45, 0.2, 0.02), Vector3(0, 0.1, 0.26), Vector3(0.98, 0.36, 0.16)]),
		# neck and head
		PackedVector3Array([Vector3(0, -0.02, -0.18), Vector3(0, 0.5, -0.58), Vector3(0, 0.05, -0.32)]),
		PackedVector3Array([Vector3(0, 0.5, -0.58), Vector3(0, 0.36, -0.76), Vector3(0, 0.45, -0.55)]),
		# tail
		PackedVector3Array([Vector3(0, -0.02, 0.18), Vector3(0, 0.05, 0.32), Vector3(0, 0.48, 0.64)]),
	]
	for tri in tris:
		for v in tri:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

## A jagged paper-thin discharge. The pale gold core and violet halo
## share a mesh and additive material, including all the secondary forks.
static func bolt(length: float, width: float, seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine := Vector3.ZERO
	var steps := 28 if length > 10.0 else 12
	for i in steps:
		var t := float(i) / float(steps)
		var end := spine + Vector3(rng.randf_range(-1.18, 1.18), -1.0, 0) * length / float(steps)
		var radius := width * (1.0 - t * 0.72)
		_bolt_segment(st, spine, end, radius, Color(1.0, 0.86, 0.53))
		if i % 6 == 3:
			var fork := end
			var side := 1.0 if i % 12 == 3 else -1.0
			for j in 8:
				var step := Vector3(side * rng.randf_range(-0.36, 1.65), -rng.randf_range(0.45, 1.3), 0)
				var tip := fork + step * length * 0.034
				_bolt_segment(st, fork, tip, radius * (0.52 - 0.055 * float(j)), Color(0.83, 0.64, 1.0))
				fork = tip
		spine = end
	return st.commit()

static func _bolt_segment(st: SurfaceTool, a: Vector3, b: Vector3, width: float, core: Color) -> void:
	# Horizontal slices share endpoints at a bend. Interpolate the two
	# outer strips to transparent violet instead of drawing a hard border.
	var halo := Color(0.62, 0.26, 1.0, 0.76)
	var edge := Color(0.38, 0.075, 1.0, 0)
	for side: float in [-1.0, 1.0]:
		var u := Vector3.RIGHT * side * width
		var v := u * 5.0
		var inner := PackedVector3Array([a, a + u, b + u, b])
		var outer := PackedVector3Array([a + u, a + v, b + v, b + u])
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(core)
			st.add_vertex(inner[k])
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(edge if k == 1 or k == 2 else halo)
			st.add_vertex(outer[k])
