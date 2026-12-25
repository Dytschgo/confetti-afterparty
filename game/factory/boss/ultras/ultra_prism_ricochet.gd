class_name UltraPrismRicochet
extends "res://game/factory/boss/ultras/batched_ultra.gd"

const SkillVfx = preload("res://game/campaign/skills/prism_ricochet_vfx.gd")
const MODEL := "res://assets/props/skills/skill_prism_ricochet.glb"
const SPECTRUM := [Color(0.04, 0.87, 1.0), Color(1.0, 0.12, 0.62), GOLD]
const BREAK := 5.45

var _key: OmniLight3D
var _optics := SkillVfx.CrystalLight.new()
var _towers: Array[Node3D] = []
var _tips: Array[Vector3] = []
var _dials: Array[Node3D] = []
var _crystals: Array[Node3D] = []


func _init() -> void:
	duration = 6.8


static func spawn(parent: Node3D, boss_pos: Vector3, arena_center: Vector3 = Vector3.ZERO, p_reduced_motion := false) -> Node3D:
	var fx := UltraPrismRicochet.new()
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
		_build_batches(MODEL, Color("e3dbff"), 1.74, 440)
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
		_impact = ArenaImpact.new(self, reduced_motion, 22.0, SPECTRUM[0], SPECTRUM[1],
				19.0, 416, Vector3(16.0, 4.0, 24.0))
		for prop in _towers:
			ArenaImpact.cast_solid(prop, not reduced_motion)
	step_visual(0.0)


func _build() -> void:
	for i in 17:
		var tower := _scene.instantiate() as Node3D if _scene else Node3D.new()
		if not _scene:
			_part(tower, "Pedestal", CylinderMesh.new(), Vector3.UP * 0.15, Vector3(1, 0.15, 1), INK)
			_part(tower, "Crystal", _gems.mesh as PrimitiveMesh, Vector3.UP, Vector3(0.8, 0.92, 0.8), SPECTRUM[i % 3])
		add_child(tower)
		_optics.mount(tower, i, i < 16)
		_towers.append(tower)
		_dials.append(tower.find_child("FocusRing", true, false) as Node3D)
		_crystals.append(tower.find_child("PrismCrystal", true, false) as Node3D)
		_tips.append(Vector3.ZERO)


func _draw_frame(t: float) -> void:
	var spin := t * (0.18 if reduced_motion else 1.0)
	var shatter := smoothstep(BREAK, BREAK + 0.16, t)
	_optics.update(t, 1.0 - shatter, reduced_motion)
	if _key:
		var focus := smoothstep(4.3, 4.95, t)
		_key.position = Vector3(-8.0, 10.0, 6.0).lerp(_boss + Vector3(-4, 19, 5), focus)
		_key.light_color = Color("94cdff").lerp(Color("ffd490"), focus)
		_key.light_energy = smoothstep(0.0, 0.75, t) * (1.65 + 0.54 * focus) * (1.0 - shatter)
	for i in 17:
		var outer := i >= 8
		var size := 3.2 if outer else 2.4
		var angle := TAU * (i % 8) / 8.0 + (PI / 8.0 if outer else 0.0)
		var base := _rad(angle) * (23.5 if outer else 11.0)
		var rise := smoothstep(0.087 * i, 0.087 * i + 0.47, t)
		if i == 16:
			size = 4.2
			base = _boss + Vector3.UP * (24.0 - size + 0.35 * sin(spin * 2.0))
		var tower := _towers[i]
		if i != 16:
			size *= _impact.foreground_scale(base)
		tower.visible = rise > 0.0 and shatter < 1.0 and size > 0.001
		tower.position = base - Vector3.UP * (1.0 - rise) * size * 2.0
		tower.rotation = Vector3(0, angle + spin * (0.55 if outer else -0.55), 0)
		tower.scale = Vector3.ONE * maxf(0.001, size * (1.0 - shatter))
		_tips[i] = tower.position + Vector3.UP * size
		if tower.visible:
			var tint: Color = SPECTRUM[i % 3]
			if _dials[i]:
				_dials[i].rotation.y = spin * (2.1 if outer else -2.1) + angle
			if _crystals[i]:
				_crystals[i].rotation.y = -spin * 1.24 + angle
			var halo := _tips[i] if i == 16 else base + Vector3.UP * 0.1
			_ring(halo, size * 0.8 * rise, 0.075, tint, 6, spin + angle)
			if i == 16:
				for j in 3:
					_ring(halo, 5.0 + j, 0.085, SPECTRUM[j], 64, spin, Basis(_rad(spin + j * 2.1), 0.52))
	if t >= 1.9 and t < 4.95:
		_web(t)
	if t >= 4.6 and shatter < 1.0:
		var power := smoothstep(4.6, 4.74, t) * (1.0 - shatter)
		for i in 17:
			var tint: Color = SPECTRUM[i % 3]
			_line(_tips[i], _boss, 0.42 * power, Color(tint, 0.26))
			_line(_tips[i], _boss, 0.155 * power, tint)
			_ring(_boss, power * (1.3 + 0.6 * sin(spin * 6.0 + i)), 0.054, tint, 6, spin, Basis(_rad(i), 1.0))
	if t >= BREAK:
		_fragments(t - BREAK)
	_impact.step(t, 4.70, duration, _boss, reduced_motion)


func _web(t: float) -> void:
	var hits := (t - 1.9) * 40.0 / 2.7
	var fade := 1.0 - smoothstep(4.6, 4.95, t)
	var last := _tips[16]
	for i in 40:
		var age := hits - i
		if age <= 0.0:
			break
		# Each four-hit phrase crosses both diameters, then changes azimuth.
		var pair := floori(i / 2.0)
		var slot := (pair * 3 + floori(pair / 2.0) + 4 * (i % 2)) % 8
		var index := slot + (8 if pair % 2 == 0 else 0)
		var tip := _tips[index]
		var tint: Color = SPECTRUM[i % 3]
		var travel := minf(age, 1.0)
		var width := (0.065 + 0.095 * (1.0 - smoothstep(0.9, 3.5, age))) * fade
		if i % 2 == 1:
			_line(last, last.lerp(_boss, minf(travel * 2.0, 1.0)), width, tint)
			_line(_boss, _boss.lerp(tip, maxf(0.0, travel * 2.0 - 1.0)), width, tint)
		else:
			_line(last, last.lerp(tip, travel), width * (2.0 if i == 0 else 1.0), tint)
		if age >= 1.0 and age < 6.0:
			_ring(tip, 0.4 + (age - 1.0) * 0.65, width, Color(tint, (6.0 - age) / 5.0), 6, i)
		last = tip


func _fragments(age: float) -> void:
	var wave := 1.0 - pow(1.0 - minf(age / 1.12, 1.0), 3.0)
	var fade := 1.0 - smoothstep(0.82, duration - BREAK, age)
	for j in 3:
		_ring(_boss + Vector3.UP * (0.18 + j * 0.22), wave * (25.0 - j), 0.24 * fade, SPECTRUM[j], 96)
	_gems.visible_instance_count = 440
	for i in 440:
		var u := clampf(age / (0.87 + _noise(i) * 0.48), 0.0, 1.0)
		var dest := _rad(i * 2.4) * (25.0 * sqrt(_noise(i + 501)))
		var p := _tips[i % 17].lerp(dest, u) + Vector3.UP * (u * (1.0 - u) * (9.0 + 38.0 * _noise(i + 80)))
		var size := (0.09 + _noise(i + 4) * 0.29) * fade
		var frame := Basis(_rad(i), i + age * (1.0 if reduced_motion else 9.0))
		_gems.set_instance_transform(i, Transform3D(frame.scaled_local(Vector3(1, 1.65, 1) * size), p))
		_gems.set_instance_color(i, SPECTRUM[i % 3])


func camera_shake_intensity() -> float:
	if reduced_motion:
		return 0.0
	if elapsed >= 1.9 and elapsed < 4.6:
		return 0.06 * pow(1.0 - fposmod((elapsed - 1.9) * 40.0 / 2.7, 1.0), 3.0)
	return 0.2 * smoothstep(4.7, BREAK, elapsed) * (1.0 - smoothstep(BREAK, 5.8, elapsed))

