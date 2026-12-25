class_name TyphoonDronesVfx
extends Node3D

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const Impact = preload("res://game/campaign/skills/annihilator_vfx.gd").Impact

const Behavior = preload("res://game/campaign/skills/typhoon_drones_behavior.gd")
const MODEL := "res://assets/props/skills/skill_typhoon_drones.glb"
const PERIOD := 0.36
# Offset the six live intakes across 120 ms. A single pulse can displace
# millions of pieces. Keep each drone's own cadence at 360 ms.
const STAGGER := 0.024
const SHARDS := [0, 60, 96, 132, 168, 204, 240]

var tier: int = 1
var radius: float = 1.8
var duration: float = 5.0
var elapsed: float = 0.0
var reduced_motion: bool = false
var auto_free: bool = true
var _impact: Impact

class Servitor:
	var root: Node3D
	var body: Node3D
	var upper: Node3D
	var lower: Node3D
	var beam: MeshInstance3D
	var rim: MeshInstance3D
	var sparks: MultiMeshInstance3D
	var start := Vector3.ZERO
	var goal := Vector3.ZERO
	var departure := 0.0
	var arrival := PERIOD
	var assigned := false

var _fleet: Array[Servitor] = []
var _finishes := {}
var _patrol: Array[Vector3] = []
var _bag := Vector3.INF
var _pulse := Callable()
var _finder := Callable()
var _provider := Callable()
var _can_advance := Callable()
var _launch := 0.0
var _cycle := 1
var _next: float:
	get: return _launch + _cycle * PERIOD
var _pilot := 0
var _needs_target := false
var _cone: ShaderMaterial
var _foil: StandardMaterial3D
var _cyclone_root: Node3D
var _cyclone_mat: ShaderMaterial
var _outer_mat: ShaderMaterial
var _eye_mat: ShaderMaterial
var _gust_rings: Array[MeshInstance3D] = []
var _cyclone_debris: MultiMeshInstance3D
var _storm_light: OmniLight3D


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
					"Peacock enamel", "Cut beryl", "Sapphire lens":
						local.clearcoat_enabled = true
						local.clearcoat = 0.44
						local.clearcoat_roughness = 0.16
						local.rim = 0.25
					"Burnished edges", "Rose copper":
						local.metallic_specular = 0.78
				finishes[source] = local
			part.set_surface_override_material(surface, finishes[source])


static func stage_duration(p_tier: int) -> float:
	return Behavior.stage_duration(clampi(p_tier, 1, 6))


static func spawn(parent: Node3D, world_pos: Vector3, p_tier: int, p_radius: float,
		p_bag_origin: Vector3 = Vector3.INF, p_reduced_motion := false) -> TyphoonDronesVfx:
	var fx := TyphoonDronesVfx.new()
	parent.add_child(fx)
	fx.global_position = world_pos
	fx.setup(p_tier, p_radius, p_bag_origin, p_reduced_motion)
	return fx


func setup(p_tier: int, p_radius: float, p_bag_origin: Vector3 = Vector3.INF,
		p_reduced_motion := false) -> void:
	for child in get_children():
		child.free()
	_fleet.clear()
	_patrol.clear()
	_gust_rings.clear()
	_cyclone_root = null
	_cyclone_debris = null
	_storm_light = null
	_pulse = Callable()
	_finder = Callable()
	_provider = Callable()
	_can_advance = Callable()
	tier = clampi(p_tier, 1, 6)
	duration = stage_duration(tier)
	radius = maxf(0.1, p_radius)
	reduced_motion = p_reduced_motion
	_bag = p_bag_origin
	_cone = Vfx.make_beam_material(Color("c5ffe1"), Color("00e991"), 1.18, 3.8, 1.52, 1.0)
	_cone.set_shader_parameter(&"twist", 1.3)
	_cone.set_shader_parameter(&"camera_clearance", 1.6)
	_outer_mat = null
	_foil = StandardMaterial3D.new()
	_foil.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_foil.vertex_color_use_as_albedo = true
	_foil.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_foil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var scene: PackedScene
	if ResourceLoader.exists(MODEL):
		scene = ResourceLoader.load(MODEL) as PackedScene
	if scene:
		_finishes = Vfx.model_finishes(scene)
	for i in Behavior.stage_drone_count(tier):
		_fleet.append(_build(scene, i))
	_build_cyclone()
	_impact = Impact.new(self, tier, maxf(radius, 2.2 + 0.72 * tier), Color("abffed"), Color("00e592"), reduced_motion)
	step_visual(0.0)

const EYE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float clock;
uniform float strength;
uniform float tier_f;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) { discard; }
	float a = atan(p.y, p.x);
	float spiral = pow(max(0.0, cos(a * (4.0 + floor(tier_f * 0.5)) - r * 14.0 + clock * 7.5)), 6.0);
	float outer_ring = exp(-36.0 * abs(r - 0.86));
	float inner_ring = exp(-28.0 * abs(r - 0.42));
	float fade = smoothstep(0.08, 0.28, r) * (1.0 - smoothstep(0.78, 1.0, r));
	vec3 col = mix(vec3(0.08, 0.95, 0.72), vec3(0.45, 1.0, 0.98), r) * (0.55 * spiral + 0.7 * inner_ring)
		+ vec3(1.0, 0.82, 0.32) * (0.85 * outer_ring + 0.35 * spiral * outer_ring);
	ALBEDO = col * (1.2 + 0.08 * tier_f);
	ALPHA = strength * (fade * (0.28 + 0.58 * spiral) + 0.55 * outer_ring);
}
"""

static func prepare_shaders() -> void:
	Vfx.program(EYE).get_rid()

func _build_cyclone() -> void:
	_cyclone_root = Node3D.new()
	_cyclone_root.name = "TyphoonCyclone"
	add_child(_cyclone_root)
	_cyclone_mat = Vfx.make_beam_material(Color("8effd7"), Color("00ed9c"), 1.23,
			5.5 + tier * 0.85, 1.25, 1.0)
	_cyclone_mat.set_shader_parameter(&"twist", 3.1)
	_eye_mat = Vfx.make_material(EYE)
	_eye_mat.set_shader_parameter("tier_f", float(tier))

	# 1. Core towering anime tornado funnel (flares upward like a true cyclone!)
	var h := 3.4 + 0.88 * float(tier)
	var bot_r := 0.28 + 0.08 * float(tier)
	var top_r := 1.45 + 0.58 * float(tier)
	var core := CylinderMesh.new()
	core.bottom_radius = bot_r
	core.top_radius = top_r
	core.height = h
	core.cap_top = false
	core.cap_bottom = false
	core.radial_segments = 48
	core.rings = 18
	var core_node := _mesh(_cyclone_root, core, _cyclone_mat)
	core_node.name = "CycloneCore"
	core_node.position.y = h * 0.5

	# 2. Outer counter-rotating storm wall (Stages II-VI)
	if tier >= 2:
		_outer_mat = Vfx.make_aura_shell_material(Color("06bd85"), Color("83ffeb"), 1.44, 1.2, -5.4)
		_outer_mat.set_shader_parameter(&"open_wall", true)
		var outer := CylinderMesh.new()
		outer.bottom_radius = bot_r * 1.85
		outer.top_radius = top_r * 1.42
		outer.height = h * 0.94
		outer.cap_top = false
		outer.cap_bottom = false
		outer.radial_segments = 48
		outer.rings = 14
		var outer_node := _mesh(_cyclone_root, outer, _outer_mat)
		outer_node.name = "CycloneOuterWall"
		outer_node.position.y = h * 0.47

	# 3. Ground swirling wind-eye spiral disc
	var floor_disc := PlaneMesh.new()
	var eye_span := (2.2 + 0.72 * float(tier)) * 2.0
	floor_disc.size = Vector2(eye_span, eye_span)
	var floor_node := _mesh(_cyclone_root, floor_disc, _eye_mat)
	floor_node.name = "CycloneFloorEye"
	floor_node.position.y = 0.05

	# 4. Orbiting whipped wind-gust ribbon rings climbing the funnel
	var ring_count := 1 + tier
	var ring_mat := _metal(Color("5efce8"), true)
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.45, 1.0, 0.9, 0.65)
	for r_i in ring_count:
		var frac := float(r_i + 1) / float(ring_count + 1)
		var rad := lerpf(bot_r * 1.6, top_r * 1.18, frac)
		var torus := TorusMesh.new()
		torus.inner_radius = maxf(0.1, rad - 0.055)
		torus.outer_radius = rad + 0.055
		torus.rings = 48
		torus.ring_segments = 6
		var ring_node := _mesh(_cyclone_root, torus, ring_mat)
		ring_node.name = "GustRing%d" % r_i
		ring_node.position.y = h * frac
		ring_node.rotation = Vector3(0.18 * sin(float(r_i) * 1.9), 0.0, 0.16 * cos(float(r_i) * 1.7))
		_gust_rings.append(ring_node)

	# 5. Whipping cyclone debris & wind-streak confetti swirling up the tornado!
	_cyclone_debris = MultiMeshInstance3D.new()
	_cyclone_debris.name = "CycloneDebris"
	_cyclone_debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = 45 + tier * 35
	_cyclone_debris.multimesh = mm
	_cyclone_debris.material_override = _foil
	_cyclone_root.add_child(_cyclone_debris)

	# 6. Emerald-cyan storm bounce light
	_storm_light = OmniLight3D.new()
	_storm_light.light_color = Color("75ffdf")
	_storm_light.light_specular = 1.32
	_storm_light.omni_attenuation = 0.67
	_storm_light.omni_range = 6.0 + 1.6 * float(tier)
	_storm_light.position = Vector3(-1.8, 3.65, -1.1)
	_cyclone_root.add_child(_storm_light)


func _mesh(parent: Node3D, shape: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _metal(color: Color, glow := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.65
	mat.roughness = 0.25
	mat.emission_enabled = glow
	mat.emission = color
	return mat


func _fallback() -> Node3D:
	var body := Node3D.new()
	var brass := _metal(Color("eeb553"), true)
	var jade := _metal(Color("19ffcd"), true)
	var dome := _mesh(body, SphereMesh.new(), _metal(Color("085541")))
	dome.scale = Vector3(1.1, 0.36, 1.1)
	var lens := _mesh(body, SphereMesh.new(), jade)
	lens.position.z = 0.51
	lens.scale = Vector3(0.32, 0.16, 0.19)
	for side in [-1, 1]:
		var rotor := Node3D.new()
		rotor.name = "RotorUpper" if side == 1 else "RotorLower"
		body.add_child(rotor)
		var ring := _mesh(rotor, TorusMesh.new(), brass if side == 1 else jade)
		ring.scale = Vector3.ONE * 0.53
		ring.position.y = side * 0.36
		for i in 3:
			var blade := _mesh(rotor, BoxMesh.new(), brass)
			blade.scale = Vector3(1.0, 0.04, 0.085)
			blade.position.y = ring.position.y
			blade.rotation.y = i * PI / 3
	return body


func _build(scene: PackedScene, index: int) -> Servitor:
	var d := Servitor.new()
	d.root = Node3D.new()
	d.root.name = "Servitor%d" % (index + 1)
	add_child(d.root)
	d.body = (scene.instantiate() as Node3D) if scene else _fallback()
	if scene:
		polish_model(d.body, _finishes)
	d.root.add_child(d.body)
	d.upper = d.body.find_child("RotorUpper", true, false) as Node3D
	d.lower = d.body.find_child("RotorLower", true, false) as Node3D
	var crown := d.body.find_child("RoyalCrown", true, false) as Node3D
	if crown:
		crown.visible = tier >= 4
		crown.scale *= 1.0 + 0.09 * (tier - 4)
	var funnel := CylinderMesh.new()
	funnel.top_radius = 0.145
	funnel.bottom_radius = _footprint()
	funnel.height = 1.0
	funnel.cap_top = false
	funnel.cap_bottom = false
	funnel.radial_segments = 48
	d.beam = _mesh(d.root, funnel, _cone)
	var ring := TorusMesh.new()
	ring.inner_radius = _footprint() * 0.978
	ring.outer_radius = _footprint()
	ring.rings = 64
	ring.ring_segments = 6
	d.rim = _mesh(d.root, ring, _metal(Color("ffc451"), true))
	d.rim.position.y = 0.035
	d.sparks = MultiMeshInstance3D.new()
	d.sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d.root.add_child(d.sparks)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = SHARDS[tier]
	d.sparks.multimesh = mm
	d.sparks.material_override = _foil
	return d


func _footprint() -> float:
	return minf(radius, 0.82 + 0.13 * tier)


func _local(point: Vector3) -> Vector3:
	return to_local(point) if is_inside_tree() else point - position


func attach_live_collector(pulse_cb: Callable, target_finder: Callable,
		bag_provider: Callable = Callable(), can_advance: Callable = Callable()) -> void:
	_pulse = pulse_cb
	_finder = target_finder
	_provider = bag_provider
	_can_advance = can_advance
	_launch = elapsed
	_cycle = 1
	_pilot = 0
	_needs_target = false
	for d in _fleet:
		d.assigned = false
		d.goal = d.root.position
	_retarget(elapsed)
	step_visual(elapsed)


func _retarget(t: float) -> void:
	if not _finder.is_valid():
		return
	var found = _finder.call(tier) if _finder.get_argument_count() > 0 else _finder.call()
	var available: Array[Vector3] = []
	for point: Vector3 in found:
		if point.is_finite():
			available.append(_local(point))
	var shared := available.duplicate()
	for d in _fleet:
		if d.assigned:
			for j in range(available.size()-1, -1, -1):
				if available[j].distance_squared_to(d.goal) < 1.0:
					available.remove_at(j)
	for i in _fleet.size():
		var d := _fleet[i]
		if d.assigned or shared.is_empty():
			continue
		d.start = d.goal
		# Once every surviving pile has coverage, reinforce the remaining piles.
		d.goal = available.pop_front() if not available.is_empty() else shared.front()
		shared.push_back(shared.pop_front())
		d.departure = t
		d.arrival = minf(duration, _next + STAGGER * i)
		d.assigned = true


# Advance gameplay only here. Scrubbing step_visual must never debit a field.
func _process(delta: float) -> void:
	if _fleet.is_empty():
		return
	# Menus, inspections and venue activities suspend the belt clock. Preserve
	# the rest of the deployment, including the time until the next pickup.
	if _can_advance.is_valid() and not _can_advance.call():
		hide()
		return
	var end := minf(duration, elapsed + delta)
	if _provider.is_valid():
		_bag = _provider.call()
	while _next <= end and _pulse.is_valid():
		# Finish even the last, partial cycle before the effect expires.
		var due := minf(duration, _next + STAGGER * _pilot)
		if due > end:
			break
		var d := _fleet[_pilot]
		if d.assigned:
			var result = _pulse.call(to_global(d.goal))
			if result is Dictionary:
				if result.get("stop", false):
					_pulse = Callable()
					step_visual(duration)
					if auto_free:
						queue_free()
					return
				d.assigned = result.get("taken", 0) > 0
			else:
				d.assigned = bool(result)
		_needs_target = _needs_target or not d.assigned
		_pilot += 1
		if _pilot == _fleet.size():
			_pilot = 0
			# Recompute from the launch time. Repeated addition used to
			# put tier four's 25th pulse just beyond the nine-second cutoff.
			_cycle += 1
			if _needs_target and _next <= duration:
				_retarget(due)
			_needs_target = false
	step_visual(end)
	if auto_free and elapsed >= duration:
		queue_free()


func _waypoint(i: int, leg: int) -> Vector3:
	if not _patrol.is_empty():
		return _patrol[(i + leg) % _patrol.size()]
	if tier == 1:
		return Vector3.ZERO
	var angle := TAU * i / tier + leg * 0.69
	return Vector3(sin(angle), 0.0, cos(angle)) * (1.25 + tier * 0.37)


func step_visual(t: float) -> void:
	elapsed = clampf(t, 0.0, duration)
	if _fleet.is_empty():
		return
	var motion := 0.18 if reduced_motion else 1.0
	var clock := elapsed * motion
	var fade := smoothstep(0.0, 0.18, elapsed) * smoothstep(0.0, 0.24, duration-elapsed)
	visible = fade > 0.0
	var c_str := fade * (0.55 if reduced_motion else 1.0)
	# The fleet starts at a shared point. Bring the cones up as the drones
	# spread out instead of stacking six full-strength beams on launch.
	var deployed := smoothstep(0.08, PERIOD, elapsed)
	Vfx.animate(_cone, elapsed, c_str * deployed * 0.72, reduced_motion)
	var eye := Vfx.local_viewer(self)
	if _cyclone_root != null:
		# Suppress the translucent storm wall when walking through its centre.
		# Drones, collection beams and target positions remain independent.
		var distance := Vector2(eye.x,eye.z).length() if eye.is_finite() else 10.0
		var storm := c_str * smoothstep(1.5, 4.0, distance)
		_cyclone_root.visible = storm > 0.01
		Vfx.animate(_cyclone_mat, elapsed, storm * 0.48, reduced_motion)
		if _outer_mat:
			Vfx.animate(_outer_mat, elapsed, storm * 0.58, reduced_motion)
		_eye_mat.set_shader_parameter("clock", clock)
		_eye_mat.set_shader_parameter("strength", storm * 0.78)
		var h := 3.4 + 0.88 * float(tier)
		var bot_r := 0.28 + 0.08 * float(tier)
		var top_r := 1.45 + 0.58 * float(tier)
		for r_i in _gust_rings.size():
			var rn := _gust_rings[r_i]
			var climb := fposmod(float(r_i) / float(_gust_rings.size()) + clock * 0.42, 1.0)
			rn.position.y = lerpf(0.25, h * 0.94, climb)
			rn.rotation.y = clock * (4.5 + float(r_i) * 0.9) * (-1.0 if r_i % 2 == 0 else 1.0)
			var s := lerpf(0.55, 1.25, climb) * maxf(0.01, fade)
			rn.scale = Vector3(s, 1.0, s)
		if _cyclone_debris != null:
			var mm := _cyclone_debris.multimesh
			for j in mm.instance_count:
				var p := fposmod(float(j) * 0.381966 + clock * (0.52 + 0.04 * float(j % 6)), 1.0)
				var ang := float(j) * 2.39996 + clock * (6.2 + float(tier) * 0.6) + p * 9.5
				var rad := lerpf(bot_r * 1.4, top_r * 1.32, p) * (0.75 + 0.42 * float(j % 5) / 4.0)
				var pos := Vector3(cos(ang) * rad, 0.12 + p * h * 0.95, sin(ang) * rad)
				var tang := Vector3(-sin(ang), 0.25, cos(ang)).normalized()
				var b := Basis(Quaternion(Vector3.FORWARD, tang))
				b = b.scaled_local(Vector3(0.045, 0.018, 0.22 + 0.24 * p))
				var col := Color("6bffdf") if j % 3 == 0 else (Color("ffd866") if j % 3 == 1 else Color("e0fffc"))
				col.a = storm * sin(p * PI)
				mm.set_instance_transform(j, Transform3D(b, pos))
				mm.set_instance_color(j, col)
		if _storm_light != null:
			_storm_light.light_energy = storm * (1.16 + 0.18 * float(tier))
	var bag := _local(_bag) if _bag.is_finite() else Vector3(0, 1.2, 0)
	for i in _fleet.size():
		var d := _fleet[i]
		var leg := floori(clock / 1.9)
		var a := Vector3.ZERO if leg == 0 else _waypoint(i, leg-1)
		var b := _waypoint(i, leg)
		var u := smoothstep(0.0, 0.85, fmod(clock, 1.9))
		if _pulse.is_valid():
			a = d.start
			b = d.goal
			u = smoothstep(d.departure, d.arrival, elapsed)
		var bank := 4.0*u*(1.0-u)*motion*minf(1.0, a.distance_to(b))
		var phase := clock * 2.7 + i * 2.4
		var height := 2.12 + 0.12 * sin(phase) * motion + 0.32 * bank
		d.root.position = a.lerp(b,u)
		d.body.position.y = height
		d.body.rotation = Vector3(0.13*bank, 0.44*sin(phase*0.41)*motion - 0.18*i,
				-0.22*bank*signf(b.x-a.x) + 0.037*cos(phase)*motion)
		var clearance := smoothstep(0.35, 1.6, eye.distance_to(d.root.position + Vector3.UP * height)) if eye.is_finite() else 1.0
		d.body.scale = Vector3.ONE * (0.61 + 0.025*tier) * maxf(0.001, fade * clearance)
		if d.upper:
			d.upper.rotation.y = clock * 15.0 + i
		if d.lower:
			d.lower.rotation.y = -clock * 21.0 - i
		var length := height - 0.44*d.body.scale.x
		d.beam.position.y = length * 0.5
		d.beam.scale.y = length
		var active := not _pulse.is_valid() or d.assigned
		d.beam.visible = active
		d.rim.visible = active and deployed > 0.1
		d.sparks.visible = active
		if active:
			_stream(d.sparks.multimesh, clock+i*0.29, length, bag-d.root.position, fade * deployed)
	_impact.step(elapsed, duration - 1.05, duration, Vector3.UP * 0.65, reduced_motion)


func _stream(mm: MultiMesh, clock: float, height: float, bag: Vector3, fade: float) -> void:
	var mouth := Vector3.UP * height
	var arc := (bag-mouth).length() * 0.13 + 0.26
	for j in mm.instance_count:
		var p := fposmod(j*0.618034 + clock*(0.72 + 0.045*(j%7)), 1.0)
		var pos: Vector3
		var shard_basis: Basis
		var color: Color
		if p < 0.72:
			var u := p/0.72
			var angle := j*2.4 + 8.0*u
			var r := lerpf(_footprint(), 0.12, u) * (0.38 + 0.06*(j%11))
			pos = Vector3(cos(angle)*r, height*u, sin(angle)*r)
			shard_basis = Basis.from_euler(Vector3(angle, angle*1.4, angle*0.8))
			shard_basis = shard_basis.scaled_local(Vector3(0.046, 0.014, 0.073))
			color = Color("56ffcc") if j%3 else Color("ffd752")
		else:
			var u := (p-0.72)/0.28
			pos = mouth.lerp(bag, u) + Vector3.UP * (4.0*arc*u*(1.0-u))
			var tangent := bag-mouth + Vector3.UP * (4.0*arc*(1.0-2.0*u))
			var axis := tangent.normalized() if tangent.length_squared() > 0.00001 else Vector3.UP
			shard_basis = Basis(Quaternion(Vector3.FORWARD, axis))
			shard_basis = shard_basis.scaled_local(Vector3(0.022, 0.022, 0.13+0.17*sin(PI*u)))
			color = Color("ffcb51")
		# The final segment converges on a single point beneath the camera.
		color.a = fade * (0.45 if reduced_motion else 0.92) * (1.0 - smoothstep(0.91, 0.99, p))
		mm.set_instance_transform(j, Transform3D(shard_basis, pos))
		mm.set_instance_color(j, color)


func active_node_count() -> int:
	return (_fleet.size() * 4 + 3 + _gust_rings.size() + (_impact.node_count() if _impact else 0)) if visible else 0

func camera_shake_intensity() -> float:
	if reduced_motion or tier < 4:
		return 0.0
	return 0.018 * float(tier - 3)
