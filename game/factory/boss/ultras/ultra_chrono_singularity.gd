class_name UltraChronoSingularity
extends Node3D
## Reality Fracture — Zero-Hour Eclipse

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const ArenaImpact = preload("res://game/factory/boss/ultras/ultra_annihilator.gd").ArenaImpact

const Fx = preload("res://game/factory/boss/ultras/ultra_annihilator.gd").Fx
const MODEL := "res://assets/props/skills/skill_chrono_singularity.glb"
const HOURS := ["XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
const FACE := """
void fragment(){
	vec2 p=UV*2.0-1.0;
	float a=atan(p.y,p.x+0.000001);
	float r=length(p);
	float rings=max(stripe(abs(r-0.874)-0.112,0.005),stripe(abs(r-0.699)-0.026,0.003));
	rings=max(rings,max(stripe(r-0.925,0.003),stripe(r-0.151,0.01)));
	float ticks=stripe(sin(30.0*a)*r,0.068)*smoothstep(0.928,0.942,r);
	float major=stripe(sin(6.0*a)*r,0.032)*smoothstep(0.89,0.92,r);
	float gear=stripe(r-0.61-0.025*smoothstep(-0.3,0.3,cos(60.0*a+phase)),0.004);
	float petals=stripe(r-0.33-0.23*cos(6.0*a),0.003);
	ALBEDO=mix(vec3(1.65,0.83,0.135),vec3(0.12,1.21,1.55),sweep);
	ALPHA=gain*max(max(rings,major),max(ticks,max(gear,petals)*0.56))*(1.0-smoothstep(0.99,1.0,r));
}
"""
const DISK := """
void fragment(){
	vec2 p=UV*2.0-1.0;
	float r=length(p);
	float a=atan(p.y,p.x+0.000001)+log(max(0.01,r))*5.0-phase;
	float band=0.5+0.5*sin(6.0*a+sin(69.0*r)+0.35*sin(17.0*a));
	float thread=stripe(r-0.51-0.044*sin(4.0*a),0.009);
	ALBEDO=mix(vec3(0.42,0.04,1.37),vec3(1.69,0.76,0.08),pow(band,3.0))+vec3(0.15,0.42,0.31)*thread;
	ALPHA=gain*(1.0-smoothstep(0.51,0.99,r))*(0.2+0.7*band+0.1*thread);
}
"""
var _funnel: MeshInstance3D
var _pool: ShaderMaterial
var _pool_disc: MeshInstance3D
const ECHO := """
void fragment(){
	float f=clamp(abs(dot(normalize(NORMAL),VIEW)),0.0,1.0);
	float rim=stripe(UV.y-0.5,0.014);
	ALBEDO=mix(vec3(0.4,0.07,1.44),vec3(0.14,1.42,1.69),max(rim,1.0-f));
	ALPHA=gain*clamp(rim+0.085+0.73*pow(1.0-f,3.0),0.0,1.0);
}
"""
var _face: MeshInstance3D
var _numbers: MultiMeshInstance3D
var _hands: Array[Node3D] = []
var _pylons: Array[MeshInstance3D] = []
var _cage: Array[MeshInstance3D] = []
var _core: MeshInstance3D
var _core_radius := 1.0
var _key: OmniLight3D
var _gravity: MeshInstance3D
var _lens: MeshInstance3D
var _disk: MeshInstance3D
var _freeze: MeshInstance3D
var _dome: MeshInstance3D
var _spark: MeshInstance3D
var _links: MultiMeshInstance3D
var _comets: MultiMeshInstance3D

var duration: float = 7.0
var elapsed: float = 0.0
var reduced_motion: bool = false
var auto_free: bool = true

var _boss: Vector3
var _impact: ArenaImpact


static func spawn(parent: Node3D, boss_pos: Vector3, arena_center: Vector3 = Vector3.ZERO, p_reduced_motion := false) -> Node3D:
	var effect := UltraChronoSingularity.new()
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
	if _impact == null or _impact.calm_mode != reduced_motion:
		if _impact:
			_impact.free()
		_impact = ArenaImpact.new(self, reduced_motion, 24.0, Color("8cfaff"), Color("771ffc"),
				18.0, 440, Vector3(21.0, 2.5, 13.0))
		for prop in _pylons:
			ArenaImpact.cast_solid(prop, not reduced_motion)
		_gravity = null
		if not reduced_motion:
			var lensing := Vfx.make_refraction_shockwave_material(Color("78eaff"), 0.085, 2.6, 0.028, reduced_motion)
			lensing.render_priority = -8
			_gravity = Fx.ball(_impact, lensing)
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



func _roman_face() -> void:
	var gold := Color(1.64, 0.92, 0.19)
	_numbers = Fx.batch(self, 96, gold, gold)
	var n := 0
	for i in 12:
		var ray := Fx.radial(i * TAU / 12)
		var side := ray.cross(Vector3.UP)
		var label: String = HOURS[i]
		for j in label.length():
			var pos := ray * 21.9 + side * (j - (label.length() - 1) * 0.5) * 1.38
			var top := pos + ray * 1.36
			var bottom := pos - ray * 1.36
			if label[j] == "I":
				Fx.stroke(_numbers.multimesh, n, top, bottom, 0.19)
				Fx.stroke(_numbers.multimesh, n + 1, top - side * 0.38, top + side * 0.38, 0.15)
				Fx.stroke(_numbers.multimesh, n + 2, bottom - side * 0.38, bottom + side * 0.38, 0.15)
				n += 3
			else:
				var span := 0.55 if label[j] == "X" else 0.0
				for sign_x in [-1.0, 1.0]:
					Fx.stroke(_numbers.multimesh, n, top + side * 0.55 * sign_x, bottom - side * span * sign_x, 0.205)
					n += 1
	_numbers.multimesh.visible_instance_count = n
	_numbers.position.y = 0.16


func _build() -> void:
	var lib := Fx.library(MODEL)
	var brass := Fx.metal(Color("ffae35"), 0.74)
	var crystal := Fx.metal(Color("4ce9ff"), 0.83)
	_face = Fx.disc(self, Fx.material(FACE))
	_face.position.y = 0.061
	_roman_face()
	for i in 2:
		var hand := Node3D.new()
		add_child(hand)
		var stem := BoxMesh.new()
		stem.size = Vector3(0.26 + i * 0.18, 0.09, 22.0)
		Fx.part(hand, stem, brass).position.z = -10.0
		var arrow := Fx.part(hand, Fx.tube(0.81, 3.0, 0.0, 4), brass)
		arrow.rotation.x = -PI / 2
		arrow.position.z = -22.5
		arrow.scale.z = 0.12
		hand.position.y = 0.31 + i * 0.22
		_hands.append(hand)
	for i in 12:
		if lib.has("GravityPylon0"):
			_pylons.append(Fx.part(self, lib["GravityPylon0"]))
		else:
			_pylons.append(Fx.part(self, Fx.tube(0.23, 1.4, 0.03, 5), crystal))
	for key in ["ClockworkCageA", "ClockworkCageB", "ClockworkCageC"]:
		var shape: Mesh = lib[key] if lib.has(key) else Fx.torus(1.72 + 0.68 * _cage.size())
		_cage.append(Fx.part(self, shape, null if lib.has(key) else brass))
	if lib.has("EventHorizonCore"):
		_core = Fx.part(self, lib["EventHorizonCore"])
		_core_radius = 0.72
	else:
		var obsidian := StandardMaterial3D.new()
		obsidian.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		obsidian.albedo_color = Color("060314")
		_core = Fx.ball(self, obsidian)
	_key = OmniLight3D.new()
	_key.omni_range = 23.0
	add_child(_key)
	_key.light_specular = 1.86
	_key.omni_attenuation = 0.64
	_lens = Fx.ball(self, Vfx.make_aura_shell_material(Color("5420cc"), Color("51efff"), 2.6, 2.2, -3.1))
	var pull := Vfx.make_beam_material(Color("46cfff"), Color("752cff"), 1.6, -4.2, 1.4, 0.96)
	pull.set_shader_parameter(&"twist", 4.6)
	_funnel = Fx.part(self, Fx.tube(12.0, 10.0, 0.21), pull)
	_pool = Vfx.make_ground_light_pool_material(Color("65dbff"), Color("771ffc"), 1.4, -2.9)
	_pool_disc = Vfx.pool(self, _pool, 20.0)
	_disk = Fx.disc(self, Fx.material(DISK))
	_freeze = Fx.ball(self, Fx.material(ECHO))
	_dome = Fx.ball(self, Fx.material(ECHO))
	_spark = Fx.ball(self, crystal)
	_links = Fx.batch(self, 12 * 16, Color(0.16, 1.44, 1.65), Color(0.59, 0.12, 1.68))
	_comets = Fx.batch(self, 440, Color(0.37, 0.18, 1.65), Color(1.7, 0.89, 0.18), true)


func step_visual(t: float) -> void:
	elapsed = clampf(t, 0, duration)
	t = elapsed
	visible = t < duration
	var speed := 0.25 if reduced_motion else 1.0
	var unfold := smoothstep(0, 1.82, t)
	var fade := 1.0 - smoothstep(5.6, 6.83, t)
	var stop := smoothstep(2.79, 2.85, t) * (1.0 - smoothstep(3.45, 3.63, t))
	var clock := minf(t, 2.85) + maxf(0, t - 3.45)
	Fx.size(_face, 26 * unfold)
	Fx.paint(_face, unfold * fade, clock * speed * 3, stop)
	Fx.size(_numbers, unfold * fade)
	for i in 2:
		var hand := _hands[i]
		var angle := minf(t, 2) * (2.56 + i * 1.82) * speed
		var spins := 1 if reduced_motion else 3 + i
		angle = lerpf(angle, -TAU * spins, smoothstep(2, 2.85, t))
		hand.rotation.y = -angle + maxf(0, t - 3.45) * speed * (i + 1)
		Fx.size(hand, unfold * fade)
	var center := _boss + Vector3.UP * 10
	for i in 12:
		var pylon := _pylons[i]
		var rise := smoothstep(0.23 + i * 0.08, 1.1 + i * 0.08, t) * fade
		pylon.position = Fx.radial(i * TAU / 12) * 24 + Vector3.UP * (8 * rise - 4)
		pylon.rotation.y = -i * TAU / 12
		Fx.size(pylon, 8.0 / 1.4 * rise * _impact.foreground_scale(pylon.position))
	var open := smoothstep(2.0, 2.82, t) * (1.0 - smoothstep(5.6, 5.72, t))
	for i in 3:
		var hoop := _cage[i]
		hoop.position = center
		hoop.rotation = Vector3(0.48 + i * 0.93, clock * speed * (1.2 + i), i * 0.87 + sin(clock * speed))
		Fx.size(hoop, 5.2 * open)
	_core.position = center
	Fx.size(_core, 8 * open / _core_radius)
	_core.rotation.y = -clock * speed * 0.64
	_key.position = center + Vector3(-7, 10, 6)
	_key.light_color = Color("72ceff").lerp(Color("ffcc76"), stop)
	_key.light_energy = open * (0.93 + 0.56 * stop)
	if _gravity:
		_gravity.position = center
		Fx.size(_gravity, 11.8 * open)
		_gravity.visible = not reduced_motion and open > 0.001
		var lensing := _gravity.material_override as ShaderMaterial
		lensing.set_shader_parameter(&"u_strength", 0.085 * open)
		Vfx.animate(lensing, clock, open, reduced_motion)
	_lens.position = center
	Fx.size(_lens, 8.94 * open)
	Vfx.animate(_lens.material_override as ShaderMaterial, clock, open, reduced_motion)
	_pool_disc.position = Vector3(center.x, 0.043, center.z)
	_pool_disc.visible = open > 0.0
	Vfx.animate(_pool, clock, open * 0.68, reduced_motion)
	_funnel.position = Vector3(center.x, center.y * 0.5, center.z)
	_funnel.scale = Vector3(maxf(open, 0.001), maxf(0.001, center.y * 0.1), maxf(open, 0.001))
	_funnel.visible = open > 0.001
	Vfx.animate(_funnel.material_override as ShaderMaterial, clock, open * 0.48, reduced_motion)
	_disk.position = center
	_disk.rotation = Vector3(0.26, clock * speed, -0.17)
	Fx.size(_disk, 19 * open)
	Fx.paint(_disk, 0.76 * open, clock * 3 * speed)
	_freeze.position.y = 0.16
	Fx.size(_freeze, 27 * smoothstep(2.85, 3.38, t))
	_freeze.scale.y *= 0.12
	Fx.paint(_freeze, smoothstep(2.85, 2.9, t) * (1.0 - smoothstep(3.24, 3.45, t)))
	var pull := smoothstep(3.4, 3.55, t) * (1.0 - smoothstep(5.56, 5.68, t))
	_links.visible = pull > 0
	if _links.visible:
		for i in 12:
			Fx.bolt(_links.multimesh, i, _pylons[i].position + Vector3.UP * 4, center, floorf(t * (3 if reduced_motion else 14)), 0.27 * pull)
	_infall(t, center)
	_spark.position = center
	Fx.size(_spark, 1.64 * smoothstep(5.64, 5.71, t) * (1.0 - smoothstep(5.72, 5.94, t)))
	var wave: float = 1.0 - pow(1.0 - clampf((t - 5.71) / 1.29, 0, 1), 2)
	_dome.position = center.lerp(Vector3.ZERO, wave)
	Fx.size(_dome, 26 * wave)
	Fx.paint(_dome, smoothstep(5.71, 5.78, t) * (1.0 - smoothstep(6.57, 7, t)))
	_impact.step(t, 5.71, duration, center, reduced_motion)


func _infall(t: float, center: Vector3) -> void:
	_comets.visible = t > 3.4 and t < 5.66
	if not _comets.visible:
		return
	for i in 440:
		var u := clampf((t - 3.4 - fmod(i * 0.731, 1.21)) / 1.05, 0, 1)
		var angle := i * 2.39996 + u * (0.82 if reduced_motion else 3.87)
		var radius := 25 * exp(-1.54 * u)
		var offset := Vector3.UP * (0.6 + fmod(i * 3.87, 14.0))
		var pos := offset.lerp(center, u) + Fx.radial(angle) * radius
		var tail := (Fx.radial(angle) - Fx.radial(angle + PI / 2) * 2.4).normalized()
		var length_factor := 2.9 if i % 4 == 0 else 0.68
		var weight := maxf(0, sin(PI * u))
		Fx.stroke(_comets.multimesh, i, pos, pos + tail * weight * length_factor, weight * 0.155)


func camera_shake_intensity() -> float:
	if reduced_motion:
		return 0.0
	if elapsed < 5.6:
		return 0.08 * smoothstep(3.4, 5.6, elapsed)
	return 0.22 * (1.0 - smoothstep(5.76, 6.5, elapsed))

