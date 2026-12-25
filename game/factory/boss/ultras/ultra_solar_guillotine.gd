class_name UltraSolarGuillotine
extends Node3D
## Excalibur Armada — Twelve Suns of Babylon

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const ArenaImpact = preload("res://game/factory/boss/ultras/ultra_annihilator.gd").ArenaImpact

const Fx = preload("res://game/factory/boss/ultras/ultra_annihilator.gd").Fx
const MODEL := "res://assets/props/skills/skill_solar_guillotine.glb"
var _fire: OmniLight3D
var _pool: ShaderMaterial
var _impact_pool: ShaderMaterial
var _impact_disc: MeshInstance3D
const SUN := """
void fragment(){
	vec2 p=UV*2.0-1.0;
	float r=length(p);
	float a=atan(p.y,p.x+0.000001)+phase;
	float rays=stripe(sin(24.0*a)*r,0.033)*smoothstep(0.72,0.86,r);
	float rim=max(stripe(abs(r-0.81)-0.052,0.011),stripe(r-0.69,0.005));
	float crown=stripe(r-0.61-0.066*cos(a*12.0),0.008);
	ALBEDO=mix(vec3(1.73,0.38,0.015),vec3(1.9,1.21,0.21),rim);
	ALPHA=gain*(1.0-smoothstep(0.91,1.0,r))*clamp(max(max(rays,rim),crown)+0.18*(1.0-r),0.0,1.0);
}
"""
const CRATER := """
void fragment(){
	vec2 p=UV*2.0-1.0;
	float r=length(p);
	float a=atan(p.y,p.x+0.000001);
	float warp=0.013*sin(53.0*r+sin(a*9.0))+0.006*sin(147.0*r+a*4.0);
	float primary=abs(sin(a*9.0+warp*24.0))*r;
	float branch=abs(sin(a*17.0+13.0*r+warp*32.0))*r;
	float d=min(primary,branch+0.07*primary);
	float lava=stripe(d,0.024)+0.33*exp(-19.0*d);
	float front=stripe(r-sweep,0.018)+0.45*stripe(r-0.88*sweep+warp,0.009);
	float scorch=0.24*(1.0-r)+0.17*stripe(r-0.35+warp,0.06);
	ALBEDO=mix(vec3(0.15,0.012,0.008),vec3(1.66,0.29,0.012),smoothstep(0.0,0.5,lava+front));
	ALBEDO+=vec3(0.28,0.67,0.085)*clamp(lava+front,0.0,1.0);
	ALPHA=gain*clamp(lava+front+scorch,0.0,1.0)*(1.0-smoothstep(sweep,sweep+0.04,r));
}
"""
var _swords: Array[Node3D] = []
var _portals: Array[MeshInstance3D] = []
var _scars: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var _pillar: MeshInstance3D
var _blast: MeshInstance3D
var _bolts: MultiMeshInstance3D
var _ash: MultiMeshInstance3D
var _flare: ShaderMaterial

var duration: float = 6.8
## How loud it may be while the two of them fight under it.
var hush := 1.0
var elapsed: float = 0.0
var reduced_motion: bool = false
var auto_free: bool = true

var _boss: Vector3
var _impact: ArenaImpact


static func spawn(parent: Node3D, boss_pos: Vector3, arena_center: Vector3 = Vector3.ZERO, p_reduced_motion := false) -> Node3D:
	var effect := UltraSolarGuillotine.new()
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
		_impact = ArenaImpact.new(self, reduced_motion, 25.0, Color("fff5a4"), Color("ff4912"),
				22.0, 456, Vector3(16.0, 6.5, 36.0))
		for i in 12:
			ArenaImpact.cast_solid(_swords[i], not reduced_motion)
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
	var lib := Fx.library(MODEL)
	var brass := Fx.metal(Color("ffad28"), 0.55)
	_flare = Vfx.make_aura_shell_material(Color("fff7ac"), Color("ff6912"), 1.6, 1.55, 3.1)
	_pool = Vfx.make_ground_light_pool_material(Color("ffb538"), Color("fc3a0a"), 1.22, 3.1)
	_impact_pool = Vfx.make_ground_light_pool_material(Color("ffeb82"), Color("ff4912"), 2.2, 3.8)
	_impact_disc = Vfx.pool(self, _impact_pool, 24.0)
	_fire = Vfx.key(self, Color("ffbd54"), 32.0)
	_fire.light_specular = 1.88
	var portal := Fx.material(SUN)
	var crater := Fx.material(CRATER)
	for i in 13:
		var sword := Node3D.new()
		add_child(sword)
		_swords.append(sword)
		if lib.has("CoreBlade"):
			for key in ["CoreBlade", "PlasmaFuller", "GuardCrown"]:
				if lib.has(key):
					Fx.part(sword, lib[key])
		else:
			var blade := Fx.part(sword, Fx.tube(0.01, 4.2, 52, 4), brass)
			blade.position.y = 2.1
			blade.scale.z = 0.38
			var guard := BoxMesh.new()
			guard.size = Vector3(2.7, 0.24, 0.45)
			Fx.part(sword, guard, brass).position.y = 4.03
			Fx.part(sword, Fx.tube(0.12, 5.2, 1, 6), brass).position.y = 2.6
		Vfx.shell(sword, _flare, Vector3.UP * 2.3, Vector3(0.88, 2.6, 0.51))
		_scars.append(Fx.disc(self, crater.duplicate() as ShaderMaterial))
		if i < 12:
			Vfx.pool(_scars[i], _pool, 1.0).position.y = 0.0
			_portals.append(Fx.disc(self, portal.duplicate() as ShaderMaterial))
	for key in ["GyroRingInner", "GyroRingOuter", "HaloCrown"]:
		var ring := Fx.part(self, lib[key]) if lib.has(key) else Fx.part(self, Fx.torus(2.5), brass)
		_rings.append(ring)
	_pillar = Fx.part(self, Fx.tube(5.7, 55, 0.32),
			Vfx.make_beam_material(Color("fff7bb"), Color("ff4610"), 3.12, 4.2, 1.8, 0.79))
	_blast = Fx.ball(self, Fx.material(Fx.WAVE))
	_bolts = Fx.batch(self, 512, Color(1.65, 0.08, 0.012), Color(1.8, 1.19, 0.17))
	_ash = Fx.batch(self, 420, Color(1.6, 0.14, 0.01), Color(1.75, 1.15, 0.1), true)


func step_visual(t: float) -> void:
	elapsed = clampf(t, 0, duration)
	t = elapsed
	visible = t < duration
	var speed := 0.24 if reduced_motion else 1.0
	var lift := smoothstep(3.1, 3.45, t)
	var drop := smoothstep(3.45, 3.55, t)
	var fade := smoothstep(5.6, 6.65, t)
	var flare := smoothstep(5.6, 5.78, t) * (1.0 - fade)
	Vfx.animate(_flare, t, (0.5 + 0.42 * flare) * (1.0 - fade), reduced_motion)
	Vfx.animate(_pool, t, 0.6 * (1.0 - fade), reduced_motion)
	for i in 12:
		var angle := i * TAU / 12
		var ray := Fx.radial(angle)
		var land := 2.02 + i * 0.11
		var thrust := smoothstep(land - 0.22, land, t)
		var appear := smoothstep(i * 0.075, i * 0.075 + 0.87, t)
		var target := ray * (14 + (i * 5) % 8)
		var sword := _swords[i]
		sword.position = (22 * ray + Vector3.UP * 18).lerp(target - Vector3.UP * 0.42, thrust * thrust) + Vector3.UP * fade * 16
		var aim := (sword.position - _boss).normalized()
		sword.rotation = Vector3(-0.23 * (1.0 - thrust), atan2(-aim.x, -aim.z), 0)
		var clearance := lerpf(1.0, _impact.foreground_scale(sword.position), thrust)
		Fx.size(sword, 2 * appear * (1.0 - fade) * clearance)
		var halo := _portals[i]
		halo.position = 22 * ray + Vector3.UP * 21
		halo.rotation = Vector3(0.42, -angle, 0)
		Fx.size(halo, 5.85 * appear)
		Fx.paint(halo, appear * (1.0 - thrust), speed * t)
		var scar := _scars[i]
		scar.position = target + Vector3.UP * (0.084 + 0.002 * i)
		Fx.size(scar, 5.3)
		var age := t - land
		Fx.paint(scar, smoothstep(0, 0.028, age) * (1.0 - 0.72 * smoothstep(0.3, 2, age)) * (1.0 - fade), t, smoothstep(0, 0.42, age))
	var titan := _swords[12]
	titan.position = _boss + Vector3.UP * (26 + 6 * lift - 32.9 * drop + 23 * fade)
	Fx.size(titan, 4.2 * smoothstep(0.18, 1.8, t) * (1.0 - fade))
	for i in 3:
		var ring := _rings[i]
		ring.position = _boss + Vector3.UP * (33 + 6 * lift)
		ring.rotation = Vector3((i - 1) * (0.8 - 0.72 * lift), t * speed * (1.5 if i == 1 else -1.1), 0.35 * sin(i + t * speed))
		Fx.size(ring, (6.52 if i == 1 else 6.1) * smoothstep(i * 0.22, 1.8, t) * (1.0 - 0.55 * lift) * (1.0 - smoothstep(3.75, 4.34, t)))
	var impact := smoothstep(3.75, 3.89, t) * (1.0 - smoothstep(5.32, 5.75, t))
	var wave := smoothstep(3.75, 4.51, t)
	_scars[12].position = _boss.lerp(Vector3.ZERO, wave) + Vector3.UP * 0.13
	Fx.size(_scars[12], 26)
	Fx.paint(_scars[12], smoothstep(3.75, 3.8, t) * (1.0 - fade) * hush, t, wave)
	_blast.position = _boss.lerp(Vector3.ZERO, wave)
	Fx.size(_blast, 26 * wave)
	_blast.scale.y *= 0.42
	Fx.paint(_blast, impact * (1.0 - smoothstep(4.36, 4.69, t)))
	_pillar.position = _boss + Vector3.UP * 27.5 * impact
	Fx.size(_pillar, impact)
	Vfx.animate(_pillar.material_override as ShaderMaterial, t, 0.72 * impact, reduced_motion)
	_impact_disc.position = _scars[12].position
	Vfx.animate(_impact_pool, t, impact * 0.84 * hush, reduced_motion)
	_fire.position = titan.position + Vector3(-5, 8, 4)
	_fire.light_energy = (1.75 * smoothstep(0.18, 1.8, t) + 1.45 * impact) * (1.0 - fade)
	_bolts.visible = impact > 0.01
	if _bolts.visible:
		var tick := floorf(t * (3 if reduced_motion else 15))
		for i in 32:
			var ray := Fx.radial(i * TAU / 32)
			Fx.bolt(_bolts.multimesh, i, _boss + Vector3.UP * (12 + i % 8 * 5) * impact, ray * (16 + i % 11), tick, 0.125 * impact * lerpf(0.35, 1.0, hush))
	Fx.embers(_ash, (t - 5.6) / 1.2, true, reduced_motion)
	_impact.step(t, 3.55, duration, _boss, reduced_motion)


func camera_shake_intensity() -> float:
	if reduced_motion:
		return 0.0
	var shake := 0.22 * smoothstep(3.74, 3.75, elapsed) * (1.0 - smoothstep(3.85, 5.2, elapsed))
	for i in 12:
		var age := elapsed - (2.02 + i * 0.11)
		if age >= 0:
			shake = maxf(shake, 0.07 * (1.0 - smoothstep(0, 0.11, age)))
	return shake

