class_name SolarGuillotineVfx
extends Node3D

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const Impact = preload("res://game/campaign/skills/annihilator_vfx.gd").Impact

const KIT := "res://assets/props/skills/skill_solar_guillotine.glb"
const DURATIONS := [1.65, 1.90, 2.20, 2.55, 2.90, 3.30]
const SIZES := [0.58, 0.74, 0.90, 1.08, 1.28, 1.52]
const HEIGHTS := [0.0, 0.0, 6.0, 10.0, 15.0, 20.0]
const BOLTS := [0, 2, 4, 8, 12, 16]
const SPARKS := [50, 85, 125, 170, 215, 260]
const SATELLITES := [0, 0, 3, 6, 6, 6]
const METAL := """
shader_type spatial;
uniform vec4 tint : source_color;
uniform vec4 glow : source_color;
uniform float glow_energy;
uniform sampler2D patina : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D intaglio : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alloy : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D etching : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool crystal;
uniform float metal;
uniform float polish;
uniform float charge;
uniform float cutoff;
varying vec3 local;
void vertex() { local = VERTEX; }
void fragment() {
	float d = local.y - cutoff + 0.065*sin(34.0*local.x+19.0*local.z)
		+ 0.036*cos(61.0*local.z-15.0*local.y);
	if (d < 0.0) { discard; }
	// Keep the glTF channels in the dissolving surface. Only the cut is incandescent.
	vec3 base = tint.rgb*texture(patina,UV).rgb;
	vec2 rm = texture(alloy,UV).gb;
	ALBEDO = base;
	METALLIC = metal*rm.y;
	ROUGHNESS = clamp(polish*rm.x,0.12,1.0);
	NORMAL_MAP = texture(intaglio,UV).rgb;
	RIM = crystal ? 0.32 : 0.14;
	RIM_TINT = 0.68;
	vec3 etched_glow = glow.rgb*glow_energy;
	if (crystal) {
		// Sample a second, refracted copy of the inscription below the polished face.
		vec3 ray = refract(-VIEW,NORMAL,0.60);
		vec2 offset = vec2(dot(ray,TANGENT),dot(ray,BINORMAL))*0.027;
		etched_glow *= mix(texture(etching,UV).rgb,texture(etching,UV+offset).rgb,0.23);
	}
	float edge = 1.0-smoothstep(0.0,0.125,d);
	EMISSION = base*0.072 + etched_glow*(0.57+0.40*charge)*(1.0-0.55*edge)
		+ vec3(1.32,0.35,0.024)*edge;
}
"""
const SEAL := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float age;
uniform float blast;
uniform float strength;
uniform float nova;
uniform float glint;
float line(float d, float width, float aa) {
	return 1.0-smoothstep(width,width+aa,abs(d));
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float r = length(p);
	float a = atan(p.y,p.x+0.00001)+age*0.47;
	float aa = max(0.0007,fwidth(r));
	float teeth = abs(fract(a*48.0/TAU+0.5)-0.5);
	float fold = abs(mod(a+PI/12.0,PI/6.0)-PI/12.0);
	float star = r*(cos(fold)+1.43*sin(fold));
	float frame = line(r-0.965,0.004,aa)+line(r-0.904,0.002,aa)
		+ line(teeth,0.043,aa*7.0)*line(r-0.936,0.021,aa)
		+ line(star-0.876,0.005,aa)+line(r-0.626,0.003,aa);
	float inner = line(star-0.554,0.004,aa)+line(r-0.393,0.007,aa)
		+ line(r-0.49-0.045*cos(24.0*a),0.003,aa);
	float noise = sin(11.0*a+17.0*r-age*4.0)+0.48*sin(27.0*a-43.0*r+age*6.0);
	// Fracture paths stay fixed in the floor while the seal rotates above them.
	float theta = a-age*0.47;
	float zig = abs(fract(r*8.0+0.21*sin(theta*5.0))-0.5);
	float fault = theta*6.0+zig*1.6+0.31*sin(41.0*r+theta*3.0)+0.12*sin(97.0*r);
	float gap = abs(sin(fault))*r/6.0;
	float split = abs(sin(fault+2.2*sin(8.0*r)))*r/6.0;
	float cracks = line(gap,0.005*(1.0-r),aa)
		+0.54*line(split,0.0016,aa)*smoothstep(0.24,0.52,r);
	float crust = exp(-72.0*gap);
	float front = 1.0-pow(max(0.0,1.0-blast*2.15),3.0);
	float heat = smoothstep(0.0,0.06,blast)*(1.0-smoothstep(0.38,1.0,blast));
	float pool = smoothstep(0.08,0.29,r)*(1.0-smoothstep(0.57,0.9,r+0.065*noise))
		*(1.0-smoothstep(front,front+0.07,r));
	float shock = line(r-front,0.012,aa)+0.38*exp(-37.0*abs(r-front));
	vec3 amber = vec3(1.0,0.41,0.034);
	vec3 lava = vec3(0.79,0.034,0.006);
	vec3 ink = amber*(frame+inner*nova)*(0.59+0.37*glint)
		+ heat*pool*(lava*(0.24+0.11*noise+0.72*crust)+amber*cracks*1.53)
		+ heat*shock*vec3(1.22,0.67,0.19);
	ALBEDO = min(ink,vec3(1.48,0.86,0.27));
	ALPHA = strength;
}
"""
const FLARE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float power;
void fragment() {
	vec2 p = UV*2.0-1.0;
	float r = length(p);
	float aa = max(0.001,fwidth(r));
	float rim = 1.0-smoothstep(0.006-aa,0.006+aa,abs(r-0.721));
	float streak = exp(-75.0*abs(p.y)-4.0*abs(abs(p.x)-0.72));
	ALBEDO = vec3(1.35,0.63,0.09)*min(1.14,rim+streak+0.29*exp(-24.0*abs(r-0.721)));
	ALPHA = power*(1.0-smoothstep(0.81,1.0,r));
}
"""
var _shroud: ShaderMaterial
var _pool: ShaderMaterial
const INK := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float opacity;
void fragment() {
	ALBEDO = COLOR.rgb*1.32;
	ALPHA = opacity;
}
"""

var tier: int = 1
var radius: float = 2.8
var duration: float = 1.70
var elapsed: float = 0.0
var reduced_motion: bool = false
var auto_free: bool = true
var _impact: Impact

var _bag := Vector3.INF
var _blade: Node3D
var _halo: Node3D
var _inner: Node3D
var _outer: Node3D
var _anvil: Node3D
var _metals: Array[ShaderMaterial] = []
var _orbit: Array[Node3D] = []
var _waves: Array[MeshInstance3D] = []
var _arcs: Array[MeshInstance3D] = []
var _seal: ShaderMaterial
var _flare: MeshInstance3D
var _pillar: MeshInstance3D
var _light: OmniLight3D
var _embers: MultiMesh
var _sparks: ShaderMaterial
var _bolt: ShaderMaterial


static func stage_duration(p_tier: int) -> float:
	return DURATIONS[clampi(p_tier, 1, 6)-1]


static func spawn(parent: Node3D, world_pos: Vector3, p_tier: int, p_radius: float,
		p_bag_origin: Vector3 = Vector3.INF, p_reduced_motion := false) -> SolarGuillotineVfx:
	var fx := SolarGuillotineVfx.new()
	parent.add_child(fx)
	fx.global_position = world_pos
	fx.setup(p_tier, p_radius, p_bag_origin, p_reduced_motion)
	return fx


static func prepare_shaders() -> void:
	for code: String in [METAL, SEAL, FLARE, INK]:
		Vfx.program(code).get_rid()


func _mesh(shape: Mesh, mat: Material, holder: Node3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(part)
	return part


func _fallback(id: String, holder: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("eca743")
	mat.metallic = 0.68
	mat.roughness = 0.28
	mat.emission_enabled = true
	mat.emission = Color("983507")
	if id.contains("Ring") or id == "HaloCrown":
		var ring := TorusMesh.new()
		var r := float({"GyroRingInner":1.6, "GyroRingOuter":2.6, "ImpactAnvilRing":1.8}.get(id,2.0))
		ring.inner_radius = r-0.07
		ring.outer_radius = r+0.07
		_mesh(ring, mat, holder)
	else:
		var cone := CylinderMesh.new()
		cone.radial_segments = 6
		cone.bottom_radius = 0.0
		cone.top_radius = 0.21 if id.begins_with("Orbit") else 0.44
		cone.height = 1.5 if id.begins_with("Orbit") else 5.2
		if id == "GuardCrown":
			cone.height = 0.56
			cone.bottom_radius = 1.12
		elif id == "PlasmaFuller":
			cone.top_radius = 0.107
			cone.height = 4.21
			mat.emission = Color("ff950c")
		else:
			mat.albedo_color = Color("292334")
		var piece := _mesh(cone, mat, holder)
		piece.position.y = 4.13 if id == "GuardCrown" else cone.height*0.5
		if id == "PlasmaFuller":
			piece.position.z = 0.21


func _part(kit: Node, id: String, holder: Node3D) -> Node3D:
	var source: MeshInstance3D
	if kit:
		source = kit.find_child(id, true, false) as MeshInstance3D
	if not source or not source.mesh:
		var pivot := Node3D.new()
		pivot.name = id
		holder.add_child(pivot)
		_fallback(id, pivot)
		return pivot
	var piece := _mesh(source.mesh, null, holder)
	piece.name = id
	if holder == _blade and id != "HaloCrown":
		for i in piece.mesh.get_surface_count():
			var base := piece.mesh.surface_get_material(i) as StandardMaterial3D
			if not base:
				continue
			var mat := Vfx.make_material(METAL)
			mat.set_shader_parameter("tint", base.albedo_color)
			mat.set_shader_parameter("metal", base.metallic)
			mat.set_shader_parameter("polish", base.roughness)
			mat.set_shader_parameter("patina", base.albedo_texture)
			mat.set_shader_parameter("intaglio", base.normal_texture)
			mat.set_shader_parameter("alloy", base.roughness_texture)
			mat.set_shader_parameter("glow", base.emission if base.emission_enabled else Color.BLACK)
			mat.set_shader_parameter("glow_energy", base.emission_energy_multiplier)
			mat.set_shader_parameter("crystal", base.emission_texture != null)
			mat.set_shader_parameter("etching", base.emission_texture)
			piece.set_surface_override_material(i, mat)
			_metals.append(mat)
	return piece


func setup(p_tier: int, p_radius: float, p_bag_origin: Vector3 = Vector3.INF,
		p_reduced_motion := false) -> void:
	for child in get_children():
		child.free()
	_metals.clear()
	_orbit.clear()
	_waves.clear()
	_arcs.clear()
	_outer = null
	_anvil = null
	_halo = null
	_pillar = null
	tier = clampi(p_tier, 1, 6)
	radius = maxf(0.01, p_radius)
	duration = stage_duration(tier)
	reduced_motion = p_reduced_motion
	_bag = p_bag_origin
	var kit: Node
	if ResourceLoader.exists(KIT, "PackedScene"):
		var scene := ResourceLoader.load(KIT, "PackedScene") as PackedScene
		if scene:
			kit = scene.instantiate()
	_blade = Node3D.new()
	add_child(_blade)
	_shroud = Vfx.make_aura_shell_material(Color("fff2a3"), Color("ff6a0d"), 1.45, 1.65, 3.4)
	Vfx.shell(_blade, _shroud, Vector3.UP * 2.3, Vector3(0.89, 2.58, 0.49))
	_pool = Vfx.make_ground_light_pool_material(Color("ffcf60"), Color("ff380c"), 1.58, 3.8)
	Vfx.pool(self, _pool, radius)
	for id in ["CoreBlade", "PlasmaFuller", "GuardCrown"]:
		_part(kit, id, _blade)
	_inner = _part(kit, "GyroRingInner", self)
	if tier >= 2:
		_outer = _part(kit, "GyroRingOuter", self)
		_anvil = _part(kit, "ImpactAnvilRing", self)
	if tier >= 3:
		_halo = _part(kit, "HaloCrown", _blade)
		_halo.position = Vector3(0, 4.62, -0.52)
	for i in SATELLITES[tier-1]:
		_orbit.append(_part(kit, "OrbitShard%d" % i, self))
	if kit:
		kit.free()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2.ONE*radius*2.0
	_seal = Vfx.make_material(SEAL)
	_seal.set_shader_parameter("nova", 1.0 if tier == 6 else 0.0)
	_mesh(floor_mesh, _seal, self).position.y = 0.055
	var flash := PlaneMesh.new()
	flash.size = Vector2.ONE*2.0
	_flare = _mesh(flash, Vfx.make_material(FLARE), self)
	if tier >= 3:
		var tube := CylinderMesh.new()
		tube.height = HEIGHTS[tier-1]
		tube.bottom_radius = radius*0.24
		tube.top_radius = radius*(0.16 if tier == 6 else 0.07)
		tube.cap_top = false
		tube.cap_bottom = false
		var beam_mat := Vfx.make_beam_material(Color("fff6b9"), Color("ff4711"), 2.7, 5.0, 1.65, 0.84)
		_pillar = _mesh(tube, beam_mat, self)
		beam_mat.set_shader_parameter(&"twist", 2.4 if tier >= 5 else 0.8)
	if tier >= 4:
		for i in (2 if tier >= 5 else 1):
			var shell := SphereMesh.new()
			shell.radius = 1.0
			shell.height = 1.0
			shell.is_hemisphere = true
			var mat := Vfx.make_aura_shell_material(Color("ff4711"), Color("ffc638"), 1.78, 1.6, 3.8)
			_waves.append(_mesh(shell, mat, self))
	_bolt = Vfx.make_material(INK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 734+tier
	for i in BOLTS[tier-1]:
		_arcs.append(_mesh(_arc(rng), _bolt, self))
	_make_embers()
	_light = OmniLight3D.new()
	_light.light_color = Color("ff9c39")
	_light.omni_range = radius*1.6
	_light.light_specular = 1.24
	_light.omni_attenuation = 0.76
	_light.position = Vector3(-0.22, 0.29, 0.24)*radius
	add_child(_light)
	_impact = Impact.new(self, tier, radius, Color("fff7ac"), Color("ff4b0c"), reduced_motion)
	step_visual(0.0)


func _arc(rng: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := Vector3(0.06, rng.randf_range(0.24, 0.81), 0)*radius
	var end := Vector3(0.94*radius, 0.077, 0)
	var a := start
	for i in range(1, 20):
		var b := start.lerp(end, i/19.0)
		if i < 19:
			b += Vector3(0, rng.randf_range(-0.062, 0.09), rng.randf_range(-0.11, 0.11))*radius
			b.y = maxf(0.1, b.y)
		for axis: Vector3 in [Vector3.UP, Vector3.BACK]:
			var w := axis*radius*0.0036
			tool.set_color(Color("ffb43d"))
			for point: Vector3 in [a-w, a+w, b-w, b-w, a+w, b+w]:
				tool.add_vertex(point)
		a = b
	return tool.commit()


func _make_embers() -> void:
	_embers = MultiMesh.new()
	_embers.transform_format = MultiMesh.TRANSFORM_3D
	_embers.use_colors = true
	var flake := BoxMesh.new()
	flake.size = Vector3(0.76, 1.95, 0.19)
	_embers.mesh = flake
	_embers.instance_count = SPARKS[tier-1]
	var colors := [Color("ffad23"), Color("ff490e"), Color("ffe18c"), Color("fd7316")]
	for i in _embers.instance_count:
		_embers.set_instance_color(i, colors[i%4])
	var swarm := MultiMeshInstance3D.new()
	swarm.multimesh = _embers
	_sparks = Vfx.make_material(INK)
	swarm.material_override = _sparks
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(swarm)


func _stream(q: float, motion: float) -> void:
	var target := Vector3.UP*radius*0.15
	if _bag.is_finite():
		target = to_local(_bag) if is_inside_tree() else transform.affine_inverse()*_bag
	_sparks.set_shader_parameter("opacity", smoothstep(0.0, 0.056, q)*(1.0-smoothstep(0.91, 1.0, q)))
	for i in _embers.instance_count:
		var seed_height := fposmod(i*0.618034, 1.0)
		var spread := sqrt(fposmod(0.47+i*0.754877, 1.0))
		var burst := clampf(q/0.47, 0.0, 1.0)
		var angle := i*2.39996+motion*burst*1.2
		var radial := Vector3(cos(angle), 0, sin(angle))
		var reach := radius*spread*(0.36+0.64*motion)
		var pos := radial*reach*burst*(2.0-burst)
		pos.y = 0.1+radius*(0.14+0.55*seed_height)*burst*(1.77-burst)*(0.4+0.6*motion)
		var ash := i%3 == 0
		var lift := clampf((q-0.15-0.37*seed_height)/0.29,0.0,1.0)
		if ash:
			# Shed sparks directly from the rising incandescent cut.
			var height := float(SIZES[tier-1])
			pos = radial*height*(0.08+spread*(0.18+lift*motion*0.79))
			pos.y = height*(5.42*smoothstep(0.0,1.0,seed_height)+lift*(0.84+motion*1.18))
		var fly := smoothstep(0.34+0.19*seed_height, 0.81+0.19*seed_height, q)
		if ash:
			fly = smoothstep(0.59+0.16*seed_height,0.9+0.1*seed_height,q)
		var control := pos+radius*motion*(Vector3.UP*0.23+radial*0.33)
		pos = pos.lerp(control, fly).lerp(control.lerp(target, fly), fly)
		var size := (0.036+radius*0.006)*(0.6+spread)*(1.0-fly)
		if ash:
			size *= smoothstep(0.0,0.09,lift)*(1.0-0.62*lift)
		var spin := Basis(Vector3.UP, angle)*Basis(Vector3.RIGHT, i+motion*q*16.0)
		_embers.set_instance_transform(i, Transform3D(spin.scaled(Vector3.ONE*size), pos))


func _process(delta: float) -> void:
	if not _light:
		return
	step_visual(elapsed+delta)
	if auto_free and elapsed >= duration:
		queue_free()


func impact_time() -> float:
	return duration * 0.40


func step_visual(t: float) -> void:
	elapsed = clampf(t, 0.0, duration)
	if not _light:
		return
	var p := elapsed/duration
	var q := clampf((p-0.4)/0.6, 0.0, 1.0)
	var motion := 0.12 if reduced_motion else 1.0
	# A player can walk through the impact during the descent. Tuck the
	# sword and its guard in close to the tip without shrinking the seal.
	var size := clampf(Vfx.floor_distance(self) * 0.34, 0.035, SIZES[tier-1])
	var appear := smoothstep(0.0, 0.16, p)
	var fade := 1.0-smoothstep(0.68, 1.0, p)
	var lock := smoothstep(0.08 if reduced_motion else 0.215, 0.26, p)
	var spin := minf(p, 0.26)*duration*motion
	var glint := lock*(1.0-smoothstep(0.32, 0.43, p))*motion
	var slam := clampf((p-0.32)/0.08, 0.0, 1.0)
	var draw := smoothstep(0.26,0.307,p)*(1.0-slam*slam)
	var recoil := exp(-31.0*q)*sin(55.0*q)
	var altitude := size*(4.4-1.45*smoothstep(0.0,0.26,p)+0.46*draw)*(1.0-pow(slam,4.0))
	altitude += size*0.29*maxf(recoil,0.0)
	if reduced_motion:
		altitude = size*1.65*(1.0-smoothstep(0.0, 0.40, p))
	visible = p > 0.0 and p < 1.0
	_blade.position = Vector3(size*0.23*motion*draw,altitude,0)
	_blade.rotation.z = motion*(-0.058*draw+0.035*recoil)
	_blade.rotation.y = 0.38+0.28*motion*(1.0-lock)
	_blade.scale = Vector3.ONE*size*maxf(0.001, appear)
	_blade.visible = p < 0.78
	var dissolve := smoothstep(0.49, 0.78, p)
	if _metals.is_empty():
		_blade.scale *= maxf(0.001, 1.0-dissolve)
		_blade.position.y += size*5.2*dissolve
	for mat in _metals:
		mat.set_shader_parameter("cutoff", lerpf(-0.3, 5.72, dissolve))
		mat.set_shader_parameter("charge", 0.19+glint*0.69+0.26*appear)
	if _halo:
		_halo.rotation = Vector3(PI*0.42, 0, 0)
		_halo.rotate_object_local(Vector3.UP, spin*1.9)
		_halo.scale = Vector3.ONE*maxf(0.001, 1.0-dissolve)
	var snap := smoothstep(0.259,0.278,p)*(1.0-smoothstep(0.278,0.32,p))*motion
	var ring_size := size*appear*(1.23-0.38*lock-0.21*snap)*(1.0-smoothstep(0.35, 0.49, p))
	_inner.scale = Vector3.ONE*maxf(0.001, ring_size)
	_inner.position = _blade.position+Vector3.UP*size*1.22
	_flare.position = _inner.position+Vector3.UP*size*0.17
	_flare.scale = Vector3.ONE*size*(1.89+0.86*smoothstep(0.26,0.34,p))
	_flare.visible = glint > 0.001 and not reduced_motion
	(_flare.material_override as ShaderMaterial).set_shader_parameter("power",glint*(0.42+0.52*snap))
	_inner.rotation = Vector3(0.25*motion*(1.0-lock), 9.0*spin, 0)
	_inner.visible = p < 0.49
	if _outer:
		_outer.scale = _inner.scale
		_outer.position = _blade.position+Vector3.UP*size*0.55
		_outer.rotation = Vector3(0, -6.8*spin, 0.23*motion*(1.0-lock))
		_outer.visible = _inner.visible
		_anvil.visible = p >= 0.4 and q < 0.58
		var reach := radius*(0.11+0.33*smoothstep(0, 0.38, q))
		_anvil.scale = Vector3(reach, size, reach)*maxf(0.001, 1.0-smoothstep(0.33,0.58,q))
		_anvil.position.y = 0.025+_anvil.scale.y*0.12
		_anvil.rotation.y = q*motion
	for i in _orbit.size():
		var shard := _orbit[i]
		var angle := TAU*i/_orbit.size()+spin*4.6
		var drop := smoothstep(0.32+i*0.017, 0.4+i*0.017, p)
		if reduced_motion:
			drop = smoothstep(0.08, 0.4+i*0.017, p)
		var orbit_r := radius*(0.68+0.24*motion*(1.0-appear))
		shard.position = Vector3(cos(angle)*orbit_r, size*4.2*(1.0-drop), sin(angle)*orbit_r)
		shard.rotation.y = angle
		shard.scale = Vector3.ONE*size*maxf(0.001, appear*(1.0-smoothstep(0.53,0.71,p)))
		shard.visible = p < 0.71
	var age := (minf(p,0.26)+maxf(0,p-0.32))*duration*motion
	_seal.set_shader_parameter("age", age)
	_seal.set_shader_parameter("blast", q)
	_seal.set_shader_parameter("strength", (0.42+0.58*smoothstep(0,0.08,p))*fade*(0.62+0.32*motion))
	_seal.set_shader_parameter("glint", glint)
	var pulse := smoothstep(0, 0.23 if reduced_motion else 0.042, q)*(1.0-smoothstep(0.18,0.84,q))
	Vfx.animate(_shroud, age, appear * (1.0 - dissolve) * (0.62 + 0.35 * glint), reduced_motion)
	Vfx.animate(_pool, age, pulse * 0.72, reduced_motion)
	if _pillar:
		var rise := maxf(0.001, smoothstep(0,0.26 if reduced_motion else 0.12,q))
		_pillar.position.y = float(HEIGHTS[tier-1])*rise*0.5
		_pillar.scale = Vector3(0.45+0.55*pulse, rise, 0.45+0.55*pulse)
		_pillar.visible = pulse > 0
		var mat := _pillar.material_override as ShaderMaterial
		Vfx.animate(mat, age, pulse * 0.66, reduced_motion)
	for i in _waves.size():
		var wave := _waves[i]
		var phase := clampf((q-0.125*i)/0.72, 0, 1)
		var reach := radius*maxf(0.001, phase*(2.0-phase))
		wave.visible = phase > 0 and phase < 1
		wave.scale = Vector3(reach, reach*0.61, reach*(0.72 if tier >= 5 else 1.0))
		wave.rotation.y = PI*0.25+i*PI*0.5
		var mat := wave.material_override as ShaderMaterial
		Vfx.animate(mat, age, smoothstep(0, 0.09, phase) * (1.0 - phase), reduced_motion)
	_bolt.set_shader_parameter("opacity", pulse*(0.24+0.58*motion))
	for i in _arcs.size():
		var arc := _arcs[i]
		arc.visible = pulse > 0
		arc.rotation.y = TAU*i/_arcs.size()+0.09*motion*sin(age*18.0+i)
		arc.scale.y = 0.43+0.57*pulse
	_stream(q, motion)
	# Keep the key off-axis so bevels catch it during lock and descent.
	_light.position.y = altitude + size*lerpf(3.28, 0.94, slam)
	_light.light_color = Color("ffbf6b").lerp(Color("ff813a"), pulse)
	_light.light_energy = fade*(appear*0.95+glint*0.76+pulse*(0.92+motion*1.52))
	_impact.step(elapsed, impact_time(), duration, Vector3.UP * 0.2, reduced_motion)


func active_node_count() -> int:
	return find_children("*", "VisualInstance3D", true, false).size()


func camera_shake_intensity() -> float:
	if reduced_motion:
		return 0.0
	var p := elapsed/duration
	return 0.082*tier/6.0*smoothstep(0.38,0.4,p)*(1.0-smoothstep(0.4,0.56,p))
