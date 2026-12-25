class_name PhantomExpressVfx
extends Node3D

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const Impact = preload("res://game/campaign/skills/annihilator_vfx.gd").Impact

const MODEL := "res://assets/props/skills/skill_phantom_express.glb"
const DURATIONS := [1.90, 2.12, 2.36, 2.62, 2.90, 3.20]
const SPARKS := [80, 115, 150, 190, 235, 280]
const Behavior = preload("res://game/campaign/skills/phantom_express_behavior.gd")
const SCALES := [0.68, 0.79, 0.91, 1.05, 1.19, 1.35]
const GOLD := Color(1, 0.61, 0.075)
const HOT := Color(1, 0.94, 0.56)
const BLUE := Color(0.07, 0.76, 1.0)
const CLIP := """
shader_type spatial;
varying float track;
uniform vec3 entry;
uniform vec3 heading;
uniform float distance_m;
uniform vec4 paint : source_color;
uniform vec3 light_color : source_color;
uniform float energy;
uniform float metal;
uniform float polish;
uniform float relief;
uniform sampler2D enamel : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D engraving : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D filament : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
void vertex() {
	track = dot((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - entry, heading);
}
void fragment() {
	if (track < 0.0 || track > distance_m) { discard; }
	vec3 base = paint.rgb * texture(enamel, UV).rgb;
	ALBEDO = base;
	ROUGHNESS = polish;
	METALLIC = metal;
	SPECULAR = 0.53;
	NORMAL_MAP = texture(engraving, UV).rgb;
	NORMAL_MAP_DEPTH = relief;
	RIM = 0.17 * metal;
	RIM_TINT = 0.63;
	float edge = 1.0 - smoothstep(0.0, 0.095, min(track, distance_m - track));
	EMISSION = light_color * energy * texture(filament, UV).rgb
		+ base * 0.115 + vec3(1.0, 0.54, 0.09) * edge * metal;
}
"""
static var _glass := CLIP.replace("ALBEDO =", "ALPHA = paint.a; ALBEDO =")
var _train: Node3D
var _gates: Array[Node3D] = []
var _wheels: Array[Node3D] = []
var _links: Array[Node3D] = []
var _paints := {}
var _portal_keys: Array[OmniLight3D] = []
var _headlight: OmniLight3D
var _shafts: Array[ShaderMaterial] = []
var _portal_glow: ShaderMaterial
var _steam: MultiMesh
var _start := Vector3.ZERO
var _axis := Vector3.FORWARD
var _side := Vector3.RIGHT
var _length := 0.0
var _width := 0.0
var _coaches := 0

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


static func stage_duration(p_tier: int) -> float:
	return DURATIONS[clampi(p_tier, 1, 6) - 1]


static func spawn(parent: Node3D, world_pos: Vector3, p_tier: int, p_radius: float,
		p_bag_origin := Vector3.INF, p_reduced_motion := false) -> PhantomExpressVfx:
	var fx := PhantomExpressVfx.new()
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
	_line_mat = Vfx.make_beam_material(Color.WHITE, Color("ffdb97"), 1.46, 2.1, 1.6, 0.0)
	_lines = _batch(512, Vfx.line_mesh(_line_mat))
	var puff := SphereMesh.new()
	puff.radial_segments = 10
	puff.rings = 5
	_steam = _batch(32 + tier * 4, puff)
	_gates.clear()
	_portal_keys.clear()
	_wheels.clear()
	_links.clear()
	_paints.clear()
	var model := load(MODEL) as PackedScene
	_train = model.instantiate() as Node3D
	add_child(_train)
	var gate := _train.find_child("PortalArch", true, false) as Node3D
	gate.reparent(self, false)
	_gates.append(gate)
	var exit_gate := gate.duplicate() as Node3D
	add_child(exit_gate)
	_gates.append(exit_gate)
	_portal_glow = Vfx.make_ground_light_pool_material(HOT, GOLD, 0.83, 2.2)
	for arch in _gates:
		portal_sheet(arch, _portal_glow)
		var key := _key_light(HOT, 4.7)
		arch.add_child(key)
		key.position = Vector3(0.0, 3.03, -0.74 if arch == gate else 0.74)
		_portal_keys.append(key)
	_shafts.clear()
	install_headlamps(_train, _shafts)
	_headlight = _key_light(Color("ffd284"), 4.6)
	_train.add_child(_headlight)
	_headlight.position = Vector3(0.0, 2.12, -3.86)
	var tender := _train.find_child("TenderCar", true, false) as Node3D
	_coaches = 2 if tier == 6 else (1 if tier >= 4 else 0)
	if _coaches == 0:
		tender.free()
	else:
		tender.position.z = 5.1
		if _coaches == 2:
			var second := tender.duplicate() as Node3D
			_train.add_child(second)
			second.position.z = 9.7
	for wheel in _train.find_children("Wheel_*", "Node3D", true, false):
		_wheels.append(wheel)
	for link in _train.find_children("Link_*", "Node3D", true, false):
		_links.append(link)
	_prepare_paints()
	_impact = Impact.new(self, tier, maxf(radius, 1.65 * tier), HOT, GOLD, reduced_motion)
	var half := Vector3.FORWARD * minf(radius, Behavior.CORRIDOR_LENGTH[tier] * 0.5)
	set_corridor(to_global(-half), to_global(half), Behavior.CORRIDOR_WIDTH[tier])


func _key_light(tint: Color, reach: float) -> OmniLight3D:
	var key := OmniLight3D.new()
	key.light_color = tint
	key.omni_range = reach * float(SCALES[tier - 1])
	key.light_specular = 1.33
	key.shadow_enabled = false
	return key


static func portal_sheet(arch: Node3D, mat: ShaderMaterial) -> void:
	var sheet := Vfx.pool(arch, mat, 1.0)
	sheet.position = Vector3.UP * 1.93
	sheet.rotation.x = PI * 0.5
	sheet.scale = Vector3(1.64, 1.0, 2.06)


static func install_headlamps(engine: Node3D, shafts: Array[ShaderMaterial]) -> void:
	for beam: MeshInstance3D in engine.find_children("HeadlampBeam*", "MeshInstance3D", true, false):
		# Project along the engine's forward axis even if the imported cone
		# is rotated, scaled, or has no usable lengthwise UV channel.
		var local := beam.transform
		var parent := beam.get_parent() as Node3D
		while parent and parent != engine:
			local = parent.transform * local
			parent = parent.get_parent() as Node3D
		var bounds := beam.get_aabb()
		var axis := local.basis.transposed() * Vector3.FORWARD
		axis /= maxf(axis.abs().dot(bounds.size), 0.0001)
		var offset := 0.5 - axis.dot(bounds.get_center())
		var mat := Vfx.make_beam_material(Color("fff3bc"), Color("ffac38"), 1.28, 1.26, 1.58, 1.0)
		mat.set_shader_parameter(&"shaft_axis", Vector4(axis.x, axis.y, axis.z, offset))
		beam.material_override = mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shafts.append(mat)


static func prepare_shaders() -> void:
	Vfx.program(CLIP).get_rid()
	Vfx.program(_glass).get_rid()


# Keep the locomotive body opaque and clip it independently from the shafts.
func _prepare_paints() -> void:
	var solid := Vfx.program(CLIP)
	var glass := Vfx.program(_glass)
	for part: MeshInstance3D in _train.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part.material_override != null:
			continue
		for i in part.mesh.get_surface_count():
			var original := part.mesh.surface_get_material(i) as StandardMaterial3D
			if original == null:
				continue
			if not _paints.has(original):
				var paint := ShaderMaterial.new()
				paint.shader = glass if original.albedo_color.a < 1.0 else solid
				paint.set_shader_parameter("paint", original.albedo_color)
				paint.set_shader_parameter("metal", original.metallic)
				paint.set_shader_parameter("polish", original.roughness)
				paint.set_shader_parameter("enamel", original.albedo_texture)
				paint.set_shader_parameter("engraving", original.normal_texture)
				paint.set_shader_parameter("relief", original.normal_scale if original.normal_enabled else 0.0)
				paint.set_shader_parameter("filament", original.emission_texture)
				paint.set_shader_parameter("light_color", original.emission)
				paint.set_shader_parameter("energy", original.emission_energy_multiplier if original.emission_enabled else 0.0)
				_paints[original] = paint
			part.set_surface_override_material(i, _paints[original])


func set_corridor(start_pos: Vector3, end_pos: Vector3, corridor_width: float) -> void:
	if not start_pos.is_finite() or not end_pos.is_finite() or not is_finite(corridor_width):
		return
	var vector := end_pos - start_pos
	vector.y = 0.0
	if vector.is_zero_approx():
		return
	_length = vector.length()
	_axis = vector.normalized()
	# A lane starts at the player's feet on Tour. Keep the pickup corridor,
	# but open its portal beyond the camera so the train is visible in full.
	var eye := get_viewport().get_camera_3d() if is_inside_tree() else null
	if eye:
		var distance := (start_pos - eye.global_position).dot(_axis)
		var inset := clampf(4.8 * SCALES[tier - 1] - distance, 0.0, _length * 0.42)
		start_pos += _axis * inset
		_length -= inset
	_start = to_local(start_pos)
	_side = _axis.cross(Vector3.UP)
	_width = maxf(0.1, corridor_width)
	for shaft in _shafts:
		shaft.set_shader_parameter(&"entry", start_pos)
		shaft.set_shader_parameter(&"heading", _axis)
		shaft.set_shader_parameter(&"distance_m", _length)
	for paint: ShaderMaterial in _paints.values():
		paint.set_shader_parameter("entry", start_pos)
		paint.set_shader_parameter("heading", _axis)
		paint.set_shader_parameter("distance_m", _length)
	for i in 2:
		_gates[i].position = _start + _axis * (_length * i)
		_gates[i].basis = Basis.looking_at(_axis)
	step_visual(elapsed)


# Trace the aperture with vertical light shafts cut to the semicircular crown.
func _portal_light(opening: float, size: float, clock: float, p: float) -> void:
	for i in 2:
		var flash := 0.18 if i == 0 else 0.78
		var power := 1.0 - smoothstep(0.0, 0.096, absf(p - flash))
		if reduced_motion:
			power *= 0.25
		_portal_keys[i].light_energy = opening * (0.87 + 0.48 * power)
		for j in 39:
			var x := (j - 19) * 0.075
			var top := 2.5 + sqrt(2.16 - x * x)
			var a := _gates[i].position + _side * (x * size * opening)
			var wave := 0.5 + 0.5 * sin(clock * 8.0 + x * 5.0 + i * PI)
			var opacity := opening * (0.04 + 0.10 * wave + 0.15 * power)
			var color := GOLD.lerp(HOT, wave)
			_line(a, a + Vector3.UP * top * size * opening, 0.078 * size * opening, Color(color, opacity))


func _railway(p: float, size: float, clock: float, fade: float) -> void:
	var draw := smoothstep(0.02, 0.18, p)
	var reach := _length * draw
	var gauge := size * 0.92
	for rail in 2:
		var s := -1.0 if rail == 0 else 1.0
		var foot: Vector3 = _start + _side * gauge * s + Vector3.UP * 0.044
		var end := foot + _axis * reach
		_line(foot, end, size * 0.095, Color(HOT, fade))
		_line(foot, end, size * 0.19, Color(GOLD, fade * 0.45))
		var last := foot
		for j in range(1, 49):
			var u: float = j / 48.0
			var offset := sin(j * 51.73 + clock * 30.0) * sin(PI * u) * size
			var next := foot.lerp(end, u) + (_side * offset + Vector3.UP * absf(offset)) * 0.14
			_line(last, next, 0.028 * size, Color(BLUE, fade))
			last = next
	var ties := mini(64, ceili(_length / (size * 0.67)))
	for i in ties:
		var pos := _start + _axis * (_length * (i + 0.5) / ties) + Vector3.UP * 0.023
		if (i + 0.5) / ties < draw:
			_line(pos - _side * gauge * 1.27, pos + _side * gauge * 1.27, 0.043, Color(GOLD, fade * 0.62))


func _wake(nose: float, clock: float, size: float, strength: float) -> void:
	for i in 62:
		var s := 1.0 if i % 2 else -1.0
		var u := fposmod(clock * 3.7 + i * 0.618, 1.0)
		var z := nose - (1.76 + u * 3.8) * size
		if z <= 0 or z >= _length or strength <= 0.0:
			continue
		var pos := _start + _axis * z + _side * s * size * (0.92 + u * (0.6 + 0.4 * sin(i)))
		pos.y += 0.08 + sin(PI * u) * (0.28 + 0.23 * cos(i)) * size
		_line(pos, pos - _axis * 0.32 + _side * s * 0.09, 0.037, Color(HOT, strength * (1 - u)))
	for i in _steam.instance_count:
		var u := fposmod(clock * 1.68 + i * 0.3759, 1.0)
		var angle := u * 7.0 + PI * (i % 2)
		var z := nose - (2.15 + 6.5 * u) * size
		var pos := _start + _axis * clampf(z, 0, _length)
		pos += (_side * cos(angle) * (0.28 + u) + Vector3.UP * (2.1 + u * 1.35 + sin(angle) * 0.47)) * size
		var scale_puff := size * (0.18 + 0.91 * u)
		var axes := Basis.from_scale(Vector3.ONE * scale_puff)
		_steam.set_instance_transform(i, Transform3D(axes, pos))
		var alpha := strength * sin(PI * u) * 0.18 if z > 0 and z < _length else 0.0
		_steam.set_instance_color(i, Color(BLUE if i % 2 else HOT, alpha))


func _burst(p: float, clock: float) -> void:
	var burst := smoothstep(0.755, 1.0, p)
	if burst > 0:
		var center := _start + _axis * _length + Vector3.UP * 0.11
		for j in 48:
			var v := _side.rotated(Vector3.UP, TAU * j / 48.0)
			var r := _width * (0.25 + burst)
			_line(center + v * r, center + v.rotated(Vector3.UP, TAU / 48) * r,
					0.095, Color(GOLD, 1 - burst))
			_line(center + v * r, center + v * r * 1.21 + Vector3.UP * absf(sin(j)) * burst,
					0.035, Color(HOT, 1 - burst))
	for i in _sparks.instance_count:
		var f := fposmod(i * 0.61803399, 1.0)
		var u := smoothstep(0.78 + f * 0.06, 0.94 + f * 0.06, p)
		var pos := _start + _axis * (_length * f) + _side * (sin(i) * _width * 0.46)
		var lift := Vector3.UP * (1.35 + 0.84 * cos(i)) + _side * sin(clock * 6 + i)
		pos = pos.lerp(_bag, u) + lift * sin(PI * u)
		var axes := Basis(Vector3(2, 1, 1).normalized(), i + clock * 15).scaled_local(Vector3(0.055, 0.114, 0.025))
		_sparks.set_instance_transform(i, Transform3D(axes, pos))
		_sparks.set_instance_color(i, Color(BLUE if i % 4 == 0 else GOLD, sin(PI * u)))


func impact_time() -> float:
	return duration * 0.78


func step_visual(t: float) -> void:
	if _train == null:
		return
	elapsed = clampf(t, 0.0, duration)
	var p := elapsed / duration
	visible = p > 0.0 and p < 1.0
	var size: float = SCALES[tier - 1]
	var clock := elapsed * (0.18 if reduced_motion else 1.0)
	var fade := 1.0 - smoothstep(0.78, 0.99, p)
	var opening := smoothstep(0.0, 0.16, p) * fade
	for gate in _gates:
		gate.scale = Vector3.ONE * maxf(0.001, size * opening)
	var run := clampf((p - 0.18) / 0.60, 0.0, 1.0)
	var tail := 2.8 if _coaches == 0 else 2.75 + 4.6 * _coaches
	var travel := lerpf(-3.64 * size, _length + tail * size, run)
	_train.visible = run > 0.0 and run < 1.0
	_train.position = _start + _axis * travel
	var lens := travel + 3.29 * size
	_headlight.light_energy = smoothstep(0.0, size, lens) * (1.0 - smoothstep(_length - size, _length, lens)) * 1.52
	for shaft in _shafts:
		Vfx.animate(shaft, elapsed, 0.46 * _headlight.light_energy, reduced_motion)
	Vfx.animate(_portal_glow, elapsed, opening * 0.58, reduced_motion)
	_train.basis = Basis.looking_at(_axis).scaled_local(Vector3.ONE * size)
	var roll := -travel / (0.45 * size)
	for wheel in _wheels:
		wheel.rotation.x = roll
	for link in _links:
		link.position = Vector3(0, 0.2 * (1.0 - cos(roll)), -0.2 * sin(roll))
	Vfx.animate(_line_mat, elapsed, 0.85, reduced_motion)
	_cursor = 0
	_portal_light(opening, size, clock, p)
	_railway(p, size, clock, fade)
	if _length < 10.0 * size:
		# Keep the sill and two chevrons below the clipped arch crown,
		# visible until the last coach disappears through the exit.
		var span := minf(size, _length * 0.26)
		var foot := _gates[1].position - _axis * 0.06 + Vector3.UP * 0.10
		var ink := Color(HOT, fade)
		_line(foot - _side * span, foot + _side * span, span * 0.10, ink)
		for sign_x in [-1.0, 1.0]:
			var post: Vector3 = foot + _side * span * sign_x
			var tip: Vector3 = post + (Vector3.UP * 0.58 - _side * sign_x * 0.31) * span
			_line(post + Vector3.UP * span * 0.24, tip, span * 0.09, ink)
			_line(post + Vector3.UP * span * 0.92, tip, span * 0.09, ink)
	var strength := smoothstep(0.18, 0.23, p) * (1.0 - smoothstep(0.71, 0.78, p))
	_wake(travel + size * 3.64, clock, size, strength * (0.3 if reduced_motion else 1.0))
	_burst(p, clock)
	_lines.visible_instance_count = _cursor
	_impact.step(elapsed, impact_time(), duration, _gates[1].position + Vector3.UP * size, reduced_motion)


func active_node_count() -> int:
	return (_impact.node_count() if _impact else 0) + _gates.size() + _wheels.size() + _coaches + 4


func camera_shake_intensity() -> float:
	if reduced_motion or tier < 4:
		return 0.0
	var p := elapsed / duration
	var hit := smoothstep(0.74, 0.78, p) * (1.0 - smoothstep(0.78, 0.88, p))
	return (tier - 3) * (0.032 * hit + 0.007 * sin(PI * clampf((p - 0.18) / 0.60, 0, 1)))

