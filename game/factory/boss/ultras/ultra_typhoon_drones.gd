class_name UltraTyphoonDrones
extends "res://game/factory/boss/ultras/batched_ultra.gd"

const SkillVfx = preload("res://game/campaign/skills/typhoon_drones_vfx.gd")
const MODEL := "res://assets/props/skills/skill_typhoon_drones.glb"
const JADE := Color(0.035, 0.95, 0.46)
const ICE := Color(0.08, 0.82, 1.0)
const BURST := 6.0

var _key: OmniLight3D
var _fleet: Array[Node3D] = []
var _rotors: Array[Node3D] = []
var _funnels: Array[MeshInstance3D] = []
var _wind: ShaderMaterial
var _mist: ShaderMaterial


func _init() -> void:
	duration = 7.2


static func spawn(parent: Node3D, boss_pos: Vector3, arena_center: Vector3 = Vector3.ZERO, p_reduced_motion := false) -> Node3D:
	var fx := UltraTyphoonDrones.new()
	parent.add_child(fx)
	fx.setup(boss_pos, arena_center, p_reduced_motion)
	return fx


func setup(boss_pos: Vector3, arena_center: Vector3 = Vector3.ZERO, p_reduced_motion := false) -> void:
	if is_inside_tree():
		global_position = arena_center
	else:
		position = arena_center
	_boss = boss_pos - arena_center
	reduced_motion = p_reduced_motion
	if _lines == null:
		_build_batches(MODEL, Color("c5ffea"), 1.54, 420)
		_build()
		if _scene:
			SkillVfx.polish_model(self, Vfx.model_finishes(_scene))
			_key = OmniLight3D.new()
			_key.light_specular = 1.88
			_key.omni_attenuation = 0.42
			_key.omni_range = 38.0
			add_child(_key)
	if _impact == null or _impact.calm_mode != reduced_motion:
		if _impact:
			_impact.free()
		_impact = ArenaImpact.new(self, reduced_motion, 23.0, Color("cdffed"), JADE,
				16.0, 480, Vector3(5.0, 22.0, 44.0))
		for prop in _fleet:
			ArenaImpact.cast_solid(prop, not reduced_motion)
	step_visual(0.0)


func _build() -> void:
	for i in 12:
		var ship := _scene.instantiate() as Node3D if _scene else Node3D.new()
		if not _scene:
			_part(ship, "Hull", SphereMesh.new(), Vector3.ZERO, Vector3(1.45, 0.45, 1.1), INK)
			_part(ship, "Optic", SphereMesh.new(), Vector3.BACK * 0.5, Vector3(0.45, 0.2, 0.45), JADE)
			_part(ship, "Crown", CylinderMesh.new(), Vector3.UP * 0.65, Vector3(0.45, 0.14, 0.45), GOLD)
		add_child(ship)
		_fleet.append(ship)
		for j in 2:
			var label := "RotorUpper" if j == 0 else "RotorLower"
			var rotor := ship.find_child(label, true, false) as Node3D
			if rotor == null:
				rotor = _part(ship, label, BoxMesh.new(), Vector3.UP * (0.47 - j * 0.9), Vector3(1.9, 0.045, 0.15), ICE)
			_rotors.append(rotor)
	_wind = Vfx.make_beam_material(ICE, JADE, 1.85, 4.7, 1.12, 0.92)
	_wind.set_shader_parameter(&"ribbon", true)
	_mist = Vfx.make_aura_shell_material(JADE, ICE, 1.24, 1.36, -4.5)
	_mist.set_shader_parameter(&"open_wall", true)
	var wall := CylinderMesh.new()
	wall.cap_top = false
	wall.cap_bottom = false
	wall.height = 1.0
	wall.top_radius = 1.0
	wall.bottom_radius = 0.15
	var shell := _wind_mesh()
	for i in 6:
		var funnel := MeshInstance3D.new()
		funnel.mesh = shell
		funnel.material_override = _wind
		funnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(funnel)
		_funnels.append(funnel)
		if i < 2:
			var veil := MeshInstance3D.new()
			veil.mesh = wall
			veil.position.y = 0.5
			veil.material_override = _mist
			veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			funnel.add_child(veil)


# Open helical strips leave windows through the vortex for the squadron.
func _wind_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in 5:
		for k in 160:
			for corner in [0, 1, 2, 2, 1, 3]:
				var u := (k + (int(corner) >> 1)) / 160.0
				var edge := int(corner) % 2
				var a := TAU * (strand / 5.0 + 1.8 * u) + edge * 0.47
				var tint := JADE.lerp(ICE, u)
				tint.a = (0.025 if edge == 0 else 0.26) * sin(PI * u)
				surface.set_color(tint)
				surface.set_uv(Vector2(edge, u))
				surface.set_normal((_rad(a) - Vector3.UP * 1.4025 * pow(u, 0.65)).normalized())
				surface.add_vertex(_rad(a) * (0.15 + 0.85 * pow(u, 1.65)) + Vector3.UP * u)
	return surface.commit()


func _draw_frame(t: float) -> void:
	var spin := t * (0.24 if reduced_motion else 1.0)
	var dive := smoothstep(5.4, BURST, t)
	var growth := smoothstep(0.0, 1.55, t) * (1.0 - dive)
	Vfx.animate(_wind, t, growth, reduced_motion)
	Vfx.animate(_mist, t, 0.53 * growth, reduced_motion)
	if _key:
		_key.position = _boss + Vector3(-7, 15, 9)
		_key.light_color = Color("ffda99").lerp(Color("82ffed"), dive)
		_key.light_energy = 1.85 * smoothstep(1.4, 2.25, t) * (1.0 - dive)
	for i in 6:
		var funnel := _funnels[i]
		var satellite := i >= 3
		var angle := spin * 1.45 + TAU * i / 3.0
		funnel.visible = growth > 0.001
		funnel.position = _boss.lerp(_rad(angle) * 16.0, 1.0 - dive) if satellite else _boss
		funnel.rotation = Vector3(0, angle + spin * (-5.2 if i % 2 else 2.4), 0)
		var radius := 4.3 if satellite else 23.0 - i * 5.1
		funnel.scale = Vector3(radius, 16.0 if satellite else 48.0, radius) * maxf(0.001, growth)
	if growth > 0.001:
		_gusts(spin, growth)
		_leaves(spin, growth)
	_squadron(t, spin, dive)
	if t >= BURST:
		_pressure(t - BURST)
	_impact.step(t, 5.52, duration, _boss + Vector3.UP * 1.6, reduced_motion)


func _gusts(spin: float, growth: float) -> void:
	for i in 10:
		var u := fposmod(i * 0.1 + spin * 0.28, 1.0)
		var radius := (5.0 + 18.0 * u * u) * growth
		var center := _boss + Vector3.UP * (1.2 + u * 44.0) * growth
		var tilt := Basis(_rad(i + spin), 0.17)
		var phase := spin * (3.0 if i % 2 else -3.0) + i
		var last := center + tilt * _rad(phase) * radius
		for j in range(1, 73):
			var point := center + tilt * _rad(phase + TAU * j / 72.0) * radius
			var taper := sin(PI * j / 73.0) * sin(PI * u)
			_line(last, point, growth * (0.045 + taper * 0.32), Color(ICE if i % 2 else JADE, taper))
			last = point
	for arm in 3:
		var last := _boss + Vector3.UP * 0.12
		for j in range(1, 161):
			var u: float = j / 160.0
			var point := _boss + Vector3.UP * 0.12 + _rad(arm * TAU / 3.0 + spin * 2.0 - u * 8.0) * (24.0 * u * growth)
			_line(last, point, growth * (0.06 + u * 0.21), Color(JADE.lerp(ICE, u), 0.72))
			last = point


func _leaves(spin: float, growth: float) -> void:
	_gems.visible_instance_count = 420
	for i in 420:
		var u := fposmod(_noise(i) + spin * (0.26 + _noise(i + 64) * 0.29), 1.0)
		var a := i * 2.4 + u * 11.0
		var radius := (4.0 + 19.0 * u * u) * (0.58 + 0.42 * _noise(i + 3))
		var p := _boss + (_rad(a) * radius + Vector3.UP * (48.0 * u)) * growth
		var tangent := _rad(a + PI * 0.5) * radius * 11.0 + Vector3.UP * 48.0
		var frame := Basis.looking_at(tangent)
		var size := Vector3(0.16, 0.07, 0.46) if i % 3 else Vector3(0.065, 0.035, 2.6)
		_gems.set_instance_transform(i, Transform3D(frame.scaled_local(size * growth * sin(PI * u)), p))
		_gems.set_instance_color(i, GOLD if i % 5 == 0 else ICE.lerp(JADE, u))


func _squadron(t: float, spin: float, dive: float) -> void:
	var pulse := 0.65 if reduced_motion else pow(maxf(0.0, cos((t - 2.3) * 7.5)), 2.0)
	var power := smoothstep(2.05, 2.34, t) * (1.0 - dive) * (0.25 + pulse)
	for i in 12:
		var ship := _fleet[i]
		var outer := i >= 6
		var bank := -1.0 if outer else 1.0
		var a := i * TAU / 6.0 + spin * bank * (1.1 if outer else 1.85)
		var descent := smoothstep(1.6 + 0.03 * (i % 6), 2.31 + 0.03 * (i % 6), t)
		var p := _rad(a) * (19.0 if outer else 9.0)
		p.y = lerpf(48.0, (14.0 if outer else 6.0) + sin(spin * 4.0 + i) * 0.7, descent)
		ship.visible = descent > 0.0 and dive < 0.995
		ship.position = p.lerp(_boss, dive)
		var aim := (_boss - p).normalized()
		if aim.is_zero_approx():
			aim = Vector3.DOWN
		var up := Vector3.RIGHT if absf(aim.y) > 0.99 else Vector3.UP
		ship.basis = Basis.looking_at(aim, up, true) * Basis(Vector3.BACK, bank * 0.52)
		ship.scale = Vector3.ONE * 2.1 * maxf(0.001, descent * (1.0 - dive))
		_rotors[i * 2].rotation.y = spin * 32.0
		_rotors[i * 2 + 1].rotation.y = -spin * 32.0
		var muzzle := ship.position + ship.basis.z * 0.72
		_line(muzzle, _boss, 0.35 * power, Color(JADE, 0.31))
		_line(muzzle, _boss, 0.092 * power, GOLD)


func _pressure(age: float) -> void:
	var radius := 1.5 + 23.5 * (1.0 - pow(1.0 - minf(age / 1.05, 1.0), 3.0))
	var fade := 1.0 - smoothstep(0.48, 1.2, age)
	for j in 13:
		var a := j * PI / 26.0
		var center := _boss + Vector3.UP * (0.15 + radius * sin(a))
		_ring(center, radius * cos(a), fade * (0.42 if j == 0 else 0.11), GOLD if j % 4 == 0 else JADE, 80)
	for i in 24:
		var last := _boss + _rad(i * TAU / 24.0) * radius
		for j in range(1, 25):
			var a: float = j * PI / 48.0
			var point := _boss + (_rad(i * TAU / 24.0 + a * 0.55) * cos(a) + Vector3.UP * sin(a)) * radius
			_line(last, point, 0.085 * fade, ICE)
			last = point


func camera_shake_intensity() -> float:
	if reduced_motion:
		return 0.0
	if elapsed >= 1.6 and elapsed < 5.4:
		return 0.06
	return 0.18 * smoothstep(5.5, BURST, elapsed) * (1.0 - smoothstep(BURST, 6.5, elapsed))

