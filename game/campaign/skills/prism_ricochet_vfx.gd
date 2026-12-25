class_name PrismRicochetVfx
extends Node3D

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const Impact = preload("res://game/campaign/skills/annihilator_vfx.gd").Impact

const MODEL := "res://assets/props/skills/skill_prism_ricochet.glb"
const DURATIONS := [1.60, 1.84, 2.08, 2.34, 2.62, 2.90]
const SPARKS := [70, 98, 132, 170, 212, 260]
const Behavior = preload("res://game/campaign/skills/prism_ricochet_behavior.gd")
const SNAP := 0.06
const COLORS := [Color(0.04, 0.95, 1.0), Color(1, 0.055, 0.62), Color(1, 0.72, 0.055)]
var _points: Array[Vector3] = []
var _tips := PackedVector3Array()
var _relays: Array[Node3D] = []
var _rings: Array[Node3D] = []
var _crystals: Array[Node3D] = []
var _model: PackedScene
var _finishes := {}
var _key: OmniLight3D
var _optics := CrystalLight.new()


class CrystalLight:
	var halos: Array[ShaderMaterial] = []
	var pools: Array[ShaderMaterial] = []

	func _init() -> void:
		for i in COLORS.size():
			var tint: Color = COLORS[i]
			var edge: Color = COLORS[(i + 1) % COLORS.size()]
			halos.append(Vfx.make_aura_shell_material(tint, edge, 1.42, 1.85, 2.8))
			pools.append(Vfx.make_ground_light_pool_material(tint, edge, 1.35, 3.4))

	func mount(relay: Node3D, index: int, grounded := true) -> void:
		var i := index % COLORS.size()
		Vfx.shell(relay, halos[i], Vector3.UP, Vector3(0.59, 0.89, 0.59))
		if grounded:
			Vfx.pool(relay, pools[i], 1.78)

	func update(clock: float, power: float, calm: bool) -> void:
		for i in COLORS.size():
			Vfx.animate(halos[i], clock, power * 0.68, calm)
			Vfx.animate(pools[i], clock, power * 0.76, calm)

var tier := 1
var radius := 2.6
var duration: float = DURATIONS[0]
var elapsed := 0.0
var reduced_motion := false
var auto_free := true
var _impact: Impact
var _bag := Vector3.ZERO
var _sparks: MultiMesh
var _lines: MultiMesh
var _line_mat: ShaderMaterial
var _cursor := 0


# Share the immutable overrides across casts. Preserve the GLB's texture bindings,
# alpha mode, normal scale and per-channel metallic/roughness settings.
static func polish_model(root: Node3D, finishes: Dictionary) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or part.material_override != null:
			continue
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(surface) as BaseMaterial3D
			if source == null:
				continue
			if not finishes.has(source):
				var local := source.duplicate() as BaseMaterial3D
				local.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				local.metallic_specular = 0.68
				local.rim_enabled = true
				local.rim_tint = 0.72
				local.rim = 0.08 if local.emission_enabled else 0.19
				if local.emission_enabled:
					local.emission_energy_multiplier = minf(local.emission_energy_multiplier, 1.32)
					if local.emission_texture != null:
						local.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				match source.resource_name:
					"Midnight enamel", "Obsidian":
						local.clearcoat_enabled = true
						local.clearcoat = 0.38
						local.clearcoat_roughness = 0.18
					"Dichroic quartz":
						local.metallic_specular = 0.88
						local.rim = 0.34
						local.rim_tint = 0.35
						local.refraction_enabled = true
						local.refraction_scale = 0.008
				finishes[source] = local
			part.set_surface_override_material(surface, finishes[source])


static func stage_duration(p_tier: int) -> float:
	return DURATIONS[clampi(p_tier, 1, 6) - 1]


static func spawn(parent: Node3D, world_pos: Vector3, p_tier: int, p_radius: float,
		p_bag_origin := Vector3.INF, p_reduced_motion := false) -> PrismRicochetVfx:
	var fx := PrismRicochetVfx.new()
	parent.add_child(fx)
	fx.global_position = world_pos
	fx.setup(p_tier, p_radius, p_bag_origin, p_reduced_motion)
	return fx


func _process(delta: float) -> void:
	step_visual(elapsed + delta)
	if auto_free and elapsed >= duration:
		queue_free()


func _batch(count: int, mesh: PrimitiveMesh) -> MultiMesh:
	if not mesh.material:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mesh.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return batch


func _line(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.000001:
		return
	var axes := Vfx.line_basis(d, width)
	_lines.set_instance_transform(_cursor, Transform3D(axes, (a + b) * 0.5))
	_lines.set_instance_color(_cursor, color)
	_cursor += 1


func setup(p_tier: int, p_radius: float, p_bag_origin := Vector3.INF, p_reduced_motion := false) -> void:
	for child in get_children():
		child.free()
	tier = clampi(p_tier, 1, 6)
	radius = maxf(0.1, p_radius)
	duration = stage_duration(tier)
	elapsed = 0.0
	reduced_motion = p_reduced_motion
	_bag = to_local(p_bag_origin) if p_bag_origin.is_finite() else Vector3(0, 1.2, 1.8)
	_sparks = _batch(SPARKS[tier - 1], BoxMesh.new())
	_line_mat = Vfx.make_beam_material(Color.WHITE, Color("e3dbff"), 1.74, 2.1, 1.6, 0.0)
	_line_mat.set_shader_parameter(&"camera_clearance", 1.28)
	_lines = _batch(Behavior.BOUNCES[tier] * 64, Vfx.line_mesh(_line_mat))
	_relays.clear()
	_rings.clear()
	_crystals.clear()
	_key = OmniLight3D.new()
	_key.light_specular = 1.28
	_key.omni_range = 4.2
	_key.omni_attenuation = 0.65
	add_child(_key)
	_model = load(MODEL) as PackedScene
	_finishes = Vfx.model_finishes(_model)
	_impact = Impact.new(self, tier, radius, COLORS[0], COLORS[1], reduced_motion)
	_points.clear()
	visible = false


func set_chain_points(points: Array[Vector3]) -> void:
	_build_chain(points)
	step_visual(elapsed)


func _build_chain(points: Array[Vector3]) -> void:
	_points.clear()
	var count: int = Behavior.BOUNCES[tier]
	for point in points:
		if point.is_finite() and _points.size() < count:
			_points.append(to_local(point))
	# Only a preview lacks targets. A bag that fills on contact earns one
	# crystal at the actual hit, even with a fourteen-bounce upgrade.
	if _points.is_empty():
		for i in count:
			var angle := i * 2.39996323 + 0.32
			var reach := radius * (0.62 if i % 3 == 1 else 0.97)
			_points.append(Vector3(cos(angle), 0, sin(angle)) * reach)
	_tips.resize(_points.size())
	_sparks.visible_instance_count = mini(_sparks.instance_count, 28 * _points.size())
	while _relays.size() < _points.size():
		var relay := _model.instantiate() as Node3D
		polish_model(relay, _finishes)
		add_child(relay)
		_optics.mount(relay, _relays.size())
		_relays.append(relay)
		_rings.append(relay.find_child("FocusRing", true, false) as Node3D)
		_crystals.append(relay.find_child("PrismCrystal", true, false) as Node3D)
	for i in _relays.size():
		_relays[i].visible = i < _points.size()


func _spectrum(phase: float, alpha: float) -> Color:
	var k := floori(phase)
	var color: Color = COLORS[k % 3].lerp(COLORS[(k + 1) % 3], phase - k)
	color.a = alpha
	return color


func _laser(a: Vector3, b: Vector3, phase: float, alpha: float, size: float) -> void:
	var axis := (b - a).normalized()
	if axis.is_zero_approx():
		return
	var side := axis.cross(Vector3.UP if absf(axis.y) < 0.98 else Vector3.RIGHT).normalized()
	var lift := axis.cross(side)
	_line(a, b, 0.078 * size, Color(0.88, 0.97, 1, alpha))
	_line(a, b, 0.205 * size, _spectrum(phase, alpha * 0.34))
	for strand in 2:
		var last := a
		for j in range(1, 25):
			var u: float = j / 24.0
			var turn := u * TAU * 2 + phase * 4 + strand * PI
			var ripple := 0.22 + 0.079 * sin(j * 77.4 + phase * 9)
			var offset := (side * cos(turn) + lift * sin(turn)) * ripple * sin(PI * u)
			var next := a.lerp(b, u) + offset * size
			_line(last, next, 0.037 * size, _spectrum(phase + u + strand, alpha))
			last = next


func step_visual(t: float) -> void:
	if _points.is_empty():
		_build_chain([])
	elapsed = clampf(t, 0.0, duration)
	var p := elapsed / duration
	var clock := elapsed * (0.2 if reduced_motion else 1.0)
	var fade := 1.0 - smoothstep(0.63, 0.91, p)
	var size := 0.56 + tier * 0.083
	# Lower the nearby lens and its strands together when the cleaner
	# walks through the chain. A full-height lens can enclose the camera.
	var eye := Vfx.local_viewer(self)
	for i in _points.size():
		var offset := _points[i] - eye
		var distance := Vector2(offset.x, offset.z).length()
		var scale_by := smoothstep(0.36, 4.5, distance) if eye.is_finite() else 1.0
		_tips[i] = _points[i] + Vector3.UP * size * scale_by
	visible = p > 0.0 and p < 1.0
	# A single travelling highlight follows the chain. Keep the key fixed
	# in reduced motion so distant hops never cause abrupt lighting changes.
	var hop := 0.0 if reduced_motion else minf(elapsed / SNAP, _points.size() - 1.0)
	var index := floori(hop)
	var target := _points[index].lerp(_points[mini(index + 1, _points.size() - 1)], hop - index)
	_key.position = target + Vector3(-1.15, 2.1, 0.85) * size
	_key.light_color = Color("91ddff").lerp(Color("ffbd86"), 0.5 + 0.5 * sin(clock * 3.0))
	_key.light_energy = (0.59 if reduced_motion else 1.14) * smoothstep(0.0, SNAP, elapsed) * fade
	_optics.update(elapsed, fade, reduced_motion)
	Vfx.animate(_line_mat, elapsed, 0.85, reduced_motion)
	_cursor = 0
	for i in _points.size():
		var age := elapsed - i * SNAP
		var ignite := smoothstep(0, 0.14 if reduced_motion else SNAP, age)
		var relay := _relays[i]
		var height := _tips[i].y - _points[i].y
		relay.visible = age > 0.0 and fade > 0.0 and height > 0.01
		if age <= 0.0 or fade <= 0.0:
			continue
		relay.position = _points[i]
		relay.scale = Vector3.ONE * maxf(0.001, height * ignite * fade)
		_rings[i].rotation.y = clock * (7 + tier) * (-1 if i % 2 else 1)
		_crystals[i].rotation.y = -clock * 3 + i
		var phase := clock * 3.0 + i * 0.68
		var origin := _points[i] + Vector3.UP * 0.048
		for layer in 2:
			var r := size * (0.54 + layer * 0.26 + smoothstep(0, 0.48, age) * 0.64)
			for j in 6:
				var a := j * PI / 3.0 + clock * (1 - 2 * layer)
				var v := Vector3(cos(a), 0, sin(a)) * r
				_line(origin + v, origin + v.rotated(Vector3.UP, -0.94), 0.04 * size,
						_spectrum(phase + layer, ignite * fade))
		var start := _bag if i == 0 else _tips[i - 1]
		_laser(start, start.lerp(_tips[i], ignite), phase, fade * ignite, size)
	_lines.visible_instance_count = _cursor
	for j in _sparks.visible_instance_count:
		var i := j % _points.size()
		var seed_phase := fposmod(j * 0.618034, 1.0)
		var u := smoothstep(0.04 + i * SNAP / duration + seed_phase * 0.21, 0.79 + seed_phase * 0.21, p)
		var path := (i + 1.0) * (1.0 - u)
		var k := mini(i, floori(path))
		var a := _bag if k == 0 else _tips[k - 1]
		var pos := a.lerp(_tips[k], path - k)
		pos += Vector3(cos(j + clock * 9), sin(j + clock * 8), sin(j)) * 0.34 * sin(PI * u)
		var axes := Basis(Vector3(1, 2, 1).normalized(), clock * 11 + j).scaled_local(Vector3(0.048, 0.024, 0.113))
		_sparks.set_instance_transform(j, Transform3D(axes, pos))
		var clearance := smoothstep(0.48, 1.22, pos.distance_to(eye)) if eye.is_finite() else 1.0
		_sparks.set_instance_color(j, _spectrum(j + clock, sin(PI * u) * clearance))
	var intensity := lerpf(0.14, 1.0, (_tips[-1].y - _points[-1].y) / size)
	_impact.step(elapsed, SNAP * _points.size(), duration, _tips[-1], reduced_motion, intensity)


func active_node_count() -> int:
	return (_impact.node_count() if _impact else 0) + _points.size() + 2


func camera_shake_intensity() -> float:
	if reduced_motion or tier < 4 or elapsed > SNAP * _points.size():
		return 0.0
	return 0.014 * (tier - 3) * absf(sin(elapsed * PI / SNAP))
