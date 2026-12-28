class_name UltraAnnihilator
extends Node3D
## Heaven's Sevenfold Judgment

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")

const RELICS := "res://assets/props/skills/skill_annihilator_relics.glb"
const HEIGHTS: Array[float] = [0.12, 5.5, 12.5, 20.5, 29.5, 39.5, 51.0]
const RADII: Array[float] = [14.0, 12.0, 14.0, 17.0, 20.0, 23.0, 26.0]
const SEAL := """
float glyph(vec2 p, float count, float radius, float offset) {
	float theta=atan(p.y,p.x+0.000001)+offset;
	float id=floor(theta*count/6.283185+0.5);
	vec2 q=vec2((theta-id*6.283185/count)*radius,length(p)-radius);
	float k=sin(id*73.2);
	float d=segment(q,vec2(-0.015,-0.034),vec2(0.012,0.034));
	d=min(d,segment(q,vec2(-0.022,0.027*k),vec2(0.022,-0.019*k)));
	d=min(d,segment(q,vec2(0.012,0.034),vec2(0.025,0.005*k)));
	return stripe(d,0.0034);
}
void fragment(){
	vec2 p=UV*2.0-1.0;
	float a=atan(p.y,p.x+0.000001);
	float r=length(p);
	float head=sweep*1.08-fract(a/6.283185+0.5);
	if (r>=1.0 || head<=0.0) { discard; }
	float rings=max(stripe(abs(r-0.927)-0.05,0.005),stripe(abs(r-0.462)-0.05,0.004));
	rings=max(rings,max(stripe(r-0.846,0.0025),stripe(r-0.275,0.007)));
	float chars=max(glyph(p,72.0,0.927,phase),glyph(p,32.0,0.462,-phase));
	float star=0.0;
	for(int i=0;i<3;i++){
		float b=mod(a+float(i)*0.698132+1.047198,2.094395)-1.047198;
		star=max(star,stripe(r*cos(b)-0.414,0.004));
	}
	float sparks=stripe(r*sin(12.0*a),0.008)*smoothstep(0.58,0.82,r)*(1.0-smoothstep(0.84,0.86,r));
	float comet=exp(-36.0*abs(head));
	ALBEDO=mix(vec3(1.52,0.68,0.045),vec3(1.37,0.045,0.42),star*0.72)+vec3(0.46,0.38,0.09)*(chars+comet);
	ALPHA=gain*smoothstep(0.0,0.018,head)*clamp(max(max(star,rings),max(sparks,chars))+comet*0.65,0.0,1.0)*(1.0-smoothstep(0.98,1.0,r));
}
"""
const CHARGE := """
void fragment(){
	float f=clamp(abs(dot(normalize(NORMAL),VIEW)),0.0,1.0);
	float arc=sin(UV.x*50.26548+sin(UV.y*19.0+phase)*2.3-phase*2.0);
	float vein=stripe(arc,0.075);
	ALBEDO=mix(vec3(1.42,0.024,0.48),vec3(1.88,1.02,0.11),smoothstep(0.12,0.94,f+arc*0.13));
	ALBEDO+=vec3(0.27,0.24,0.07)*vein;
	ALPHA=gain*(0.78+0.21*vein);
}
"""
const CHAINS := """
void fragment(){
	vec2 p=vec2(UV.x*2.0-1.0,fract(UV.y*34.0-phase)-0.5);
	float rune=stripe(abs(p.x)*0.46+abs(p.y)-0.4,0.055);
	ALBEDO=vec3(1.64,0.83,0.08);
	ALPHA=gain*max(rune,0.28);
}
"""
var _pool: ShaderMaterial
var _pool_disc: MeshInstance3D
var _rim: OmniLight3D
var _crown_light: OmniLight3D
var _seals: Array[MeshInstance3D] = []
var _chains: Array[MeshInstance3D] = []
var _stones: Array[MeshInstance3D] = []
var _waves: Array[MeshInstance3D] = []
var _astrolabe: MeshInstance3D
var _pillar_scale := 1.0
var _orb: MeshInstance3D
var _beam: MeshInstance3D
var _spiral: MeshInstance3D
var _bolts: MultiMeshInstance3D
var _ash: MultiMeshInstance3D

var duration: float = 6.8
var elapsed: float = 0.0
var reduced_motion: bool = false
var auto_free: bool = true

var _boss: Vector3
var _impact: ArenaImpact


static func spawn(parent: Node3D, boss_pos: Vector3, arena_center: Vector3 = Vector3.ZERO, p_reduced_motion := false) -> Node3D:
	var effect := UltraAnnihilator.new()
	parent.add_child(effect)
	effect.setup(boss_pos, arena_center, p_reduced_motion)
	return effect


func setup(boss_pos: Vector3, arena_center: Vector3 = Vector3.ZERO, p_reduced_motion := false) -> void:
	reduced_motion = p_reduced_motion
	if is_inside_tree():
		global_position = arena_center
	else:
		position = arena_center
	_boss = boss_pos - arena_center
	if get_child_count() == 0:
		_build()
	_pool_disc.position = Vector3(_boss.x, 0.065, _boss.z)
	if _impact == null or _impact.calm_mode != reduced_motion:
		if _impact:
			_impact.free()
		_impact = ArenaImpact.new(self, reduced_motion, 26.0, Color("fff3ba"), Color("ff168e"),
				20.0, 480, Vector3(8.5, 15.0, 52.0))
		for prop in _stones:
			ArenaImpact.cast_solid(prop, not reduced_motion)
	step_visual(0.0)


func _process(delta: float) -> void:
	step_visual(elapsed + delta)
	if elapsed >= duration:
		if auto_free:
			queue_free()
		else:
			set_process(false)


func active_node_count() -> int:
	return Fx.count_visible(self)



func _build() -> void:
	var seal := Fx.material(SEAL)
	for i in 7:
		_seals.append(Fx.disc(self, seal.duplicate() as ShaderMaterial))
	var chain := Fx.material(CHAINS)
	for i in 8:
		_chains.append(Fx.part(self, Fx.tube(0.28, 1.0), chain))
	var relics := Fx.library(RELICS)
	var obelisk := relics.get("ArcaneMonolith") as Mesh
	var catalyst := relics.get("CelestialAstrolabe") as Mesh
	if obelisk and catalyst:
		_pillar_scale = 11.5 / obelisk.get_aabb().size.y
		_astrolabe = Fx.part(self, catalyst)
		_astrolabe.name = "CelestialAstrolabe"
		for i in 12:
			var pillar := Fx.part(self, obelisk)
			pillar.name = "ArcaneMonolith_%02d" % i
			pillar.rotation.y = -i * TAU / 12
			_stones.append(pillar)
	else:
		var stone := Fx.metal(Color("bc591a"))
		for i in 12:
			var pillar := Fx.part(self, Fx.tube(1.05, 9, 0.28, 4), stone)
			Fx.part(pillar, Fx.tube(1.12, 0.34, 0.95, 4), Fx.metal(Color("ffba27"), 1.2)).position.y = -3.8
			_stones.append(pillar)
	_orb = Fx.ball(self, Fx.material(CHARGE))
	var shaft := Vfx.make_beam_material(Color("fff3bf"), Color("ff168e"), 3.45, 5.2, 1.9, 0.76)
	shaft.set_shader_parameter(&"twist", 2.4)
	_beam = Fx.part(self, Fx.tube(4.5, 60), shaft)
	var sheath := Vfx.make_aura_shell_material(Color("ff2199"), Color("27eaff"), 2.25, 1.55, -4.4)
	sheath.set_shader_parameter(&"open_wall", true)
	_spiral = Fx.part(self, Fx.tube(6.1, 60), sheath)
	_pool = Vfx.make_ground_light_pool_material(Color("fff2b7"), Color("ff2288"), 2.4, 3.7)
	_pool_disc = Vfx.pool(self, _pool, 19.0)
	_rim = Vfx.key(self, Color("ffac43"), 36.0)
	_rim.light_specular = 1.86
	_rim.position = Vector3(-3, 8, 4)
	_crown_light = Vfx.key(self, Color("ffcf76"), 17.0)
	for i in 3:
		_waves.append(Fx.ball(self, Fx.material(Fx.WAVE)))
	_bolts = Fx.batch(self, 32 * 16, Color(1.7, 0.12, 0.51), Color(1.8, 1.05, 0.1))
	_ash = Fx.batch(self, 420, Color(1.5, 0.06, 0.47), Color(1.7, 0.92, 0.05), true)


func step_visual(t: float) -> void:
	elapsed = clampf(t, 0, duration)
	t = elapsed
	visible = t < duration
	var speed := 0.25 if reduced_motion else 1.0
	var release := smoothstep(5.4, 6.6, t)
	var lock := smoothstep(2.2, 2.9, t)
	var turn := minf(t, 2.2) * 0.55 * speed
	turn = lerpf(turn, 0.0 if reduced_motion else TAU * 3, lock)
	for i in 7:
		var ring := _seals[i]
		var start := i * 0.25
		var reveal := smoothstep(start, start + 0.7, t)
		ring.position = _boss + Vector3.UP * HEIGHTS[i]
		ring.rotation.y = turn * (1 if i % 2 == 0 else -1) + release * speed
		Fx.size(ring, RADII[i] * (0.78 + 0.22 * reveal + 0.36 * release))
		Fx.paint(ring, (1.0 - release) * (0.86 if i == 0 else 0.69), -turn * 2.0, reveal)
		if reveal <= 0.0:
			ring.hide()
	var h := 51.0 * smoothstep(0.15, 2.19, t)
	for i in 8:
		var chain := _chains[i]
		chain.position = _boss + Fx.radial(i * TAU / 8) * 11.45 + Vector3.UP * h * 0.5
		chain.scale.y = maxf(h, 0.001)
		Fx.paint(chain, smoothstep(0, 1, h) * (1.0 - release), t * speed)
	for i in 12:
		var rise := smoothstep(0.1 + i * 0.08, 1.2 + i * 0.08, t) * (1.0 - release)
		var stone := _stones[i]
		stone.position = Fx.radial(i * TAU / 12) * 23
		if not _astrolabe:
			stone.position.y = 6.0 * rise + (0.0 if reduced_motion else 0.45 * sin(t * 2 + i))
		Fx.size(stone, rise * _pillar_scale * _impact.foreground_scale(stone.position))
	_orb.position = _boss + Vector3.UP * 51
	if _astrolabe:
		# The meridians enclose the charge and lock onto the seventh seal.
		var focus := smoothstep(1.31, 2.54, t) * (1.0 - release)
		_astrolabe.position = _orb.position
		_astrolabe.rotation.y = 0.0 if reduced_motion else turn * 0.5 + 0.46 * t
		Fx.size(_astrolabe, focus * (9.3 - 1.25 * lock))
	Fx.paint(_orb, 1, t * 3 * speed)
	Fx.size(_orb, smoothstep(2.2, 2.7, t) * (7.2 - 2.6 * lock) * (1.0 - smoothstep(5.4, 5.56, t)))
	var fire := smoothstep(2.9, 2.99, t)
	var power := fire * (1.0 - smoothstep(5.4, 5.49, t))
	_beam.position = _boss + Vector3.UP * (55 - 30 * fire)
	_beam.scale = Vector3(maxf(power, 0.001), maxf(fire, 0.001), maxf(power, 0.001))
	_spiral.transform = _beam.transform
	_beam.visible = power > 0.001
	_spiral.visible = _beam.visible
	_pool_disc.visible = power > 0.0
	# At melee range a six-metre shell can fill the entire screen. Keep the
	# outline and lightning, leaving the core and the sweep tell visible.
	var depth := 1.0
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera:
		var offset := camera.global_position - to_global(_boss)
		depth = lerpf(0.12, 1.0, smoothstep(7.0, 19.0, Vector2(offset.x, offset.z).length()))
	Vfx.animate(_beam.material_override as ShaderMaterial, t, power * depth, reduced_motion)
	Vfx.animate(_spiral.material_override as ShaderMaterial, t, power * depth, reduced_motion)
	Vfx.animate(_pool, t, power * depth * 0.6, reduced_motion)
	_rim.light_energy = (1.6 * lock + 1.1 * power) * (1.0 - release)
	_crown_light.position = _orb.position + Vector3(-5, 4, 3)
	_crown_light.light_energy = 2.1 * smoothstep(1.3, 2.54, t) * (1.0 - release)
	for i in 3:
		var u := clampf((t - 2.99 - i * 0.78) / 0.96, 0, 1)
		var wave := _waves[i]
		wave.position = _boss.lerp(Vector3.ZERO, u)
		Fx.size(wave, 26 * (1.0 - pow(1.0 - u, 2)))
		wave.scale.y *= 0.28
		Fx.paint(wave, smoothstep(0, 0.08, u) * (1.0 - smoothstep(0.75, 1, u)))
	_bolts.visible = power > 0.1
	if _bolts.visible:
		var tick := floorf(t * (3 if reduced_motion else 14))
		for i in 32:
			var level: int = 1 + i % 6
			var ray := Fx.radial(i * TAU / 32)
			var start: Vector3 = _boss + ray * RADII[level] * 0.9 + Vector3.UP * HEIGHTS[level]
			Fx.bolt(_bolts.multimesh, i, start, ray * (17 + i % 9), tick, power * (0.075 + 0.047 * sin(i + tick)))
	Fx.embers(_ash, (t - 5.4) / 1.4, false, reduced_motion)
	_impact.step(t, 2.90, duration, _boss, reduced_motion)


func camera_shake_intensity() -> float:
	if reduced_motion:
		return 0.0
	return 0.18 * smoothstep(2.9, 2.99, elapsed) * (1.0 - smoothstep(5.3, 5.49, elapsed))


# One shadow map and one analytic MultiMesh per arena cast. The same absolute
# time drives the helix in live play, offline capture and out-of-order seeks.
class ArenaImpact:
	extends Node3D

	const Impact = preload("res://game/campaign/skills/annihilator_vfx.gd").Impact
	const STREAKS := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float clock_s;
uniform float power;
uniform vec3 profile;
uniform vec3 hot : source_color;
uniform vec3 edge : source_color;

void vertex() {
	float id = float(INSTANCE_ID);
	float seed = fract(id * 0.75487767);
	float lane = fract(id * 0.56984029);
	float age = fract(id * 0.38196601 + clock_s * (0.37 + seed * 0.26));
	float taper = sin(PI * age);
	// The narrow end trails along the same curve, including on the flared eye wall.
	float trail = mix(0.013, 0.063, seed * seed);
	float u = max(0.0, age - (VERTEX.y + 0.5) * trail);
	float angle = id * 2.399963 + u * (8.6 + lane * 3.0) + clock_s * 0.48;
	float radius = mix(profile.x, profile.y, u * u) * (0.57 + lane * 0.55);
	vec3 radial = vec3(cos(angle), 0.0, sin(angle));
	vec3 outward = vec3(-radial.z, 0.0, radial.x);
	vec3 across = normalize(outward * profile.z - vec3(0.0, radius * 10.0, 0.0));
	vec3 offset = (radial * VERTEX.x + across * VERTEX.z) * (0.05 + 0.08 * seed);
	VERTEX = radial * radius + vec3(0.0, u * profile.z, 0.0) + offset * taper;
	vec3 tint = mix(edge, hot, lane * lane);
	COLOR = vec4(mix(tint, vec3(1.0, 0.52, 0.07), step(0.82, seed)), taper);
}

void fragment() {
	ALBEDO = COLOR.rgb * 3.4;
	ALPHA = COLOR.a * power;
}
"""
	var calm_mode: bool
	var _burst: Impact
	var _hero: OmniLight3D
	var _peak: float
	var _stream: MultiMeshInstance3D
	var _sparks: ShaderMaterial
	var _hot: Color
	var _edge: Color

	# The camera follows the player around the whole arena. A solid tower on
	# the ring can otherwise grow through the lens or hide the next attack.
	# Leave a soft opening along the live sightline. Floor seals, light and
	# all combat timing stay independent of the player's view.
	func foreground_scale(base: Vector3) -> float:
		if not is_inside_tree():
			return 1.0
		var camera := get_viewport().get_camera_3d()
		if not camera:
			return 1.0
		var offset := to_global(base) - camera.global_position
		var view := -camera.global_basis.z
		var foot := Vector2(offset.x, offset.z)
		var forward := Vector2(view.x, view.z).normalized()
		var along := clampf(foot.dot(forward), 0.0, 14.0)
		return smoothstep(1.9, 5.1, foot.distance_to(forward * along))

	# Called after model polishing, which normally disables all skill shadows.
	# Only solid relics cast. Transparent auras and decals stay out of the atlas.
	static func cast_solid(root: Node3D, enabled: bool) -> void:
		var part := root as MeshInstance3D
		if part and part.mesh and not (part.material_override is ShaderMaterial):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for child in root.get_children():
			if child is Node3D:
				cast_solid(child, enabled)

	# profile = lower radius, upper radius, height in metres.
	func _init(root: Node3D, calm: bool, radius: float, hot: Color, edge: Color,
			peak: float, count: int, profile: Vector3) -> void:
		calm_mode = calm
		_hot = hot
		_edge = edge
		root.add_child(self)
		_burst = Impact.new(self, 6, radius, hot, edge, calm, true)
		_peak = peak
		if calm:
			return
		_hero = OmniLight3D.new()
		_hero.name = "ImpactKey"
		_hero.omni_range = 48.0
		_hero.omni_attenuation = 0.52
		_hero.light_color = hot.lerp(edge, 0.23)
		_hero.light_specular = 1.96
		_hero.light_volumetric_fog_energy = 0.24
		_hero.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		_hero.shadow_enabled = true
		_hero.shadow_blur = 0.55
		add_child(_hero)

		_sparks = ShaderMaterial.new()
		_sparks.shader = Shader.new()
		_sparks.shader.code = STREAKS
		_sparks.set_shader_parameter(&"hot", hot)
		_sparks.set_shader_parameter(&"edge", edge)
		_sparks.set_shader_parameter(&"profile", profile)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var tapered := Fx.tube(1.0, 1.0, 0.02, 4)
		tapered.rings = 2
		mm.mesh = tapered
		mm.instance_count = count
		for i in count:
			mm.set_instance_transform(i, Transform3D.IDENTITY)
		var bound := 1.15 * maxf(profile.x, profile.y) + 0.2
		mm.custom_aabb = AABB(Vector3(-bound, -0.2, -bound), Vector3(bound * 2, profile.z + 0.4, bound * 2))
		_stream = MultiMeshInstance3D.new()
		_stream.name = "HelicalSparks"
		_stream.multimesh = mm
		_stream.material_override = _sparks
		_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_stream)

	## Shared by all six effects. Keep the silhouettes and cue times intact.
	func fit(tier: int, mastered: bool) -> void:
		_burst.detail = tier
		if not _stream:
			return
		var count := _stream.multimesh.instance_count
		var share := 0.35 if tier <= 2 else 0.7 if tier <= 4 else 1.0
		_stream.multimesh.visible_instance_count = roundi(count * share)
		_sparks.set_shader_parameter(&"hot", Color("fff1b9") if mastered else _hot)
		_sparks.set_shader_parameter(&"edge", Color("f5aa31") if mastered else _edge)

	func step(t: float, hit: float, end: float, origin: Vector3, calm: bool) -> void:
		_burst.step(t, hit, end, origin, calm)
		if not _hero:
			return
		var age := t - hit
		var fade := 1.0 - smoothstep(end - 0.65, end, t)
		var peak := smoothstep(-0.11, 0.0, age) * (1.0 - smoothstep(0.075, 1.32, age))
		_hero.visible = not calm and peak > 0.001
		_hero.position = origin + Vector3(0.0, 6.4, 0.0)
		_hero.light_energy = _peak * peak * fade
		var rise := smoothstep(-0.88, 0.06, age)
		var strength := rise * (1.0 - 0.67 * smoothstep(0.35, 1.9, age)) * fade
		_stream.visible = not calm and strength > 0.001
		_stream.position = Vector3(origin.x, 0.1, origin.z)
		_sparks.set_shader_parameter(&"clock_s", t)
		_sparks.set_shader_parameter(&"power", strength)


# Shared geometry builders for the three arena ultras. No TIME, physics or particle history.
class Fx:
	const INK := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float phase = 0.0;
uniform float gain = 1.0;
uniform float sweep = 1.0;
// The duel under an Ultra comes first: what stands in its way is thinned.
instance uniform float seen = 1.0;
float stripe(float d, float w) {
	float aa = max(0.0002, 0.7*fwidth(d));
	return 1.0-smoothstep(w-aa,w+aa,abs(d));
}
float segment(vec2 p, vec2 a, vec2 b) {
	vec2 v=b-a;
	return length(p-a-v*clamp(dot(p-a,v)/max(dot(v,v),0.00001),0.0,1.0));
}
vec2 polar(float a) { return vec2(cos(a),sin(a)); }
"""
	const WAVE := """
void fragment() {
	float rim=1.0-abs(dot(normalize(NORMAL),VIEW));
	float line=stripe(UV.y-0.5,0.018);
	ALBEDO=mix(vec3(1.55,0.39,0.025),vec3(1.9,1.26,0.24),line);
	ALPHA=gain*clamp(0.045+0.58*pow(clamp(rim,0.0,1.0),3.0)+line,0.0,1.0);
}
"""

	static func count_visible(root: Node3D) -> int:
		if not root.visible:
			return 0
		var total := 1
		for child in root.get_children():
			if child is Node3D:
				total += count_visible(child)
		return total

	static func radial(angle: float) -> Vector3:
		return Vector3(sin(angle), 0, -cos(angle))

	static func material(body: String) -> ShaderMaterial:
		var shader := Shader.new()
		shader.code = INK + body.replace("ALPHA=gain*", "ALPHA=seen*gain*")
		var mat := ShaderMaterial.new()
		mat.shader = shader
		return mat

	static func metal(color: Color, energy := 0.55) -> StandardMaterial3D:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.metallic = 0.55
		mat.roughness = 0.27
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = energy
		return mat

	static func part(root: Node3D, shape: Mesh, mat: Material = null) -> MeshInstance3D:
		var node := MeshInstance3D.new()
		node.mesh = shape
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
		return node

	static func disc(root: Node3D, mat: Material) -> MeshInstance3D:
		var plane := PlaneMesh.new()
		plane.size = Vector2(2, 2)
		return part(root, plane, mat)

	static func tube(radius: float, height: float, top_ratio := 1.0, sides := 64) -> CylinderMesh:
		var shape := CylinderMesh.new()
		shape.radial_segments = sides
		shape.top_radius = radius * top_ratio
		shape.bottom_radius = radius
		shape.height = height
		shape.cap_top = false
		shape.cap_bottom = false
		return shape

	static func ball(root: Node3D, mat: Material) -> MeshInstance3D:
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		return part(root, sphere, mat)

	static func size(node: Node3D, value: float) -> void:
		node.visible = value > 0.001
		node.scale = Vector3.ONE * maxf(0.001, value)

	static func paint(node: MeshInstance3D, power: float, clock := 0.0, reveal := 1.0) -> void:
		var mat := node.material_override as ShaderMaterial
		mat.set_shader_parameter("gain", clampf(power, 0, 1))
		mat.set_shader_parameter("phase", clock)
		mat.set_shader_parameter("sweep", reveal)
		node.visible = power > 0.001

	static func library(path: String) -> Dictionary:
		var meshes := {}
		if DisplayServer.get_name() == "headless" or not ResourceLoader.exists(path):
			return meshes
		var scene := ResourceLoader.load(path) as PackedScene
		if scene:
			var source := scene.instantiate()
			for item in source.find_children("*", "MeshInstance3D", true, false):
				var piece := item as MeshInstance3D
				if piece.mesh:
					meshes[String(piece.name)] = piece.mesh
			source.free()
		return meshes

	static func torus(radius: float) -> TorusMesh:
		var shape := TorusMesh.new()
		shape.outer_radius = radius + 0.055
		shape.inner_radius = radius - 0.055
		return shape

	static func batch(root: Node3D, amount: int, first: Color, second: Color, shard := false) -> MultiMeshInstance3D:
		var batch_node := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		if shard:
			mm.mesh = tube(1.0, 1.0, 0.0, 4)
		else:
			mm.mesh = BoxMesh.new()
		mm.instance_count = amount
		for i in amount:
			mm.set_instance_color(i, first.lerp(second, fmod(i * 0.618034, 1.0)))
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		batch_node.material_override = mat
		batch_node.multimesh = mm
		batch_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(batch_node)
		return batch_node

	static func stroke(mm: MultiMesh, index: int, a: Vector3, b: Vector3, width: float) -> void:
		var axis := b - a
		var basis := Basis(Quaternion(Vector3.UP, axis.normalized())) if axis.length_squared() > 0.000001 else Basis.IDENTITY
		mm.set_instance_transform(index, Transform3D(basis * Basis.from_scale(Vector3(width, axis.length() + width * 0.35, width)), (a + b) * 0.5))

	# Each bolt owns 12 trunk segments and a four-segment fork.
	static func bolt(mm: MultiMesh, index: int, a: Vector3, b: Vector3, tick: float, width: float) -> void:
		var bolt_seed := index * 77.31 + tick * 4.72
		var prev := a
		var fork := a
		for j in range(1, 13):
			var u: float = j / 12.0
			var noise := Vector3(sin(bolt_seed + j * 8.3), cos(bolt_seed + j * 3.1), sin(bolt_seed * 2.1 + j * 5.4))
			var end := a.lerp(b, u) + noise * (sin(PI * u) * 1.25)
			stroke(mm, index * 16 + j - 1, prev, end, width * (1.2 - u * 0.5))
			if j == 7:
				fork = end
			prev = end
		prev = fork
		for j in 4:
			var end := fork.lerp(b + radial(bolt_seed) * 4.0, (j + 1) * 0.25) + radial(bolt_seed + j * 2.5) * 0.55
			stroke(mm, index * 16 + 12 + j, prev, end, width * 0.45)
			prev = end

	static func embers(batch_node: MultiMeshInstance3D, progress: float, upward: bool, calm: bool) -> void:
		batch_node.visible = progress > 0 and progress < 1
		if not batch_node.visible:
			return
		for i in batch_node.multimesh.instance_count:
			var u := clampf(progress * 1.3 - fmod(i * 0.732, 0.3), 0, 1)
			var a := i * 2.39996 + u * (0.3 if calm else 1.55)
			var r := 25.6 * sqrt(fmod(i * 0.4197, 1.0))
			var h := 5.0 + fmod(i * 13.74, 46.0)
			var pos := radial(a) * r + Vector3.UP * h * (u if upward else 1.0 - u)
			var tail := (Vector3.UP * (1.0 if upward else -1.0) + radial(a + PI / 2) * 0.45)
			var f := maxf(0, sin(PI * u))
			stroke(batch_node.multimesh, i, pos, pos + tail * f * 1.2, 0.115 * f)

