class_name UltraPhantomExpress
extends "res://game/factory/boss/ultras/batched_ultra.gd"

const SkillVfx = preload("res://game/campaign/skills/phantom_express_vfx.gd")
const MODEL := "res://assets/props/skills/skill_phantom_express.glb"
const SKY := Vector3(-18, 28, -14)
## Night-train blues: gold in this hall belongs to him.
const AMBER := Color(0.36, 0.26, 1.0)
const LIGHT := Color(0.42, 0.88, 1.0)
const IMPACT := 5.30

var _arches: Array[Node3D] = []
var _engines: Array[Node3D] = []
var _cars: Array[Node3D] = []
var _wheels: Array[Array] = []
var _links: Array[Array] = []
var _portal_keys: Array[OmniLight3D] = []
var _engine_keys: Array[OmniLight3D] = []
var _shafts: Array[ShaderMaterial] = []
var _portal_glow: ShaderMaterial


func _init() -> void:
	duration = 7.2


static func spawn(parent: Node3D, boss_pos: Vector3, arena_center: Vector3 = Vector3.ZERO, p_reduced_motion := false) -> Node3D:
	var fx := UltraPhantomExpress.new()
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
		_build_batches(MODEL, Color("ffdb97"), 1.46, 420)
		_build()
		_balance_materials()
	if _impact == null or _impact.calm_mode != reduced_motion:
		if _impact:
			_impact.free()
		_impact = ArenaImpact.new(self, reduced_motion, 24.0, LIGHT, AMBER,
				21.0, 432, Vector3(6.5, 18.0, 27.0))
		for prop in _engines:
			ArenaImpact.cast_solid(prop, not reduced_motion)
		for arch in _arches:
			ArenaImpact.cast_solid(arch, not reduced_motion)
	step_visual(0.0)


# Share overrides within this effect without mutating the imported resources.
func _balance_materials() -> void:
	var overrides := {}
	for node in find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or part.material_override != null:
			continue
		for surface in part.mesh.get_surface_count():
			var source := part.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var bright := source.emission_enabled and source.emission_energy_multiplier > 1.35
			if not bright and source.metallic < 0.5:
				continue
			if not overrides.has(source):
				var local := source.duplicate() as BaseMaterial3D
				if bright:
					local.emission_energy_multiplier = 1.35
				if source.metallic >= 0.5:
					local.metallic_specular = 0.56
					local.rim_enabled = true
					local.rim = 0.16
					local.rim_tint = 0.74
				overrides[source] = local
			part.set_surface_override_material(surface, overrides[source])


func _key(parent: Node3D, offset: Vector3, color: Color) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_specular = 1.82
	light.light_volumetric_fog_energy = 0.46
	light.shadow_enabled = false
	light.position = offset
	parent.add_child(light)
	return light


func _build() -> void:
	_portal_glow = Vfx.make_ground_light_pool_material(LIGHT, AMBER, 1.0, 2.8)
	for i in 4:
		var engine := _scene.instantiate() as Node3D if _scene else _fallback()
		var arch := engine.find_child("PortalArch", true, false) as Node3D
		var tender := engine.find_child("TenderCar", true, false) as Node3D
		arch.get_parent().remove_child(arch)
		tender.get_parent().remove_child(tender)
		if i == 0:
			for j in 7:
				var portal := arch.duplicate() as Node3D
				add_child(portal)
				_arches.append(portal)
				SkillVfx.portal_sheet(portal, _portal_glow)
				_portal_keys.append(_key(portal, Vector3(0, 3.1, -0.87), LIGHT))
		arch.free()
		if i < 3:
			for j in 3:
				var car := tender.duplicate() as Node3D
				add_child(car)
				_cars.append(car)
		tender.free()
		add_child(engine)
		_engines.append(engine)
		SkillVfx.install_headlamps(engine, _shafts)
		_engine_keys.append(_key(engine, Vector3(0, 2.36, -3.68), LIGHT))
		_wheels.append(engine.find_children("Wheel_*", "Node3D", true, false))
		_links.append(engine.find_children("Link_*", "Node3D", true, false))


func _fallback() -> Node3D:
	var engine := Node3D.new()
	_part(engine, "LocomotiveBody", BoxMesh.new(), Vector3.UP * 1.35, Vector3(2, 1.8, 5.6), INK)
	_part(engine, "Cowcatcher", BoxMesh.new(), Vector3(0, 0.42, -3.1), Vector3(2.1, 0.7, 1.1), GOLD)
	_part(engine, "HeadlampBeam", SphereMesh.new(), Vector3(0, 1.4, -3), Vector3(0.8, 0.36, 1), LIGHT)
	for i in 6:
		var wheel := _part(engine, "Wheel_" + str(i), CylinderMesh.new(), Vector3(1 if i % 2 else -1, 0.46, floori(i / 2.0) * 1.7 - 1.7), Vector3(0.9, 0.1, 0.9), GOLD)
		wheel.rotation.z = PI * 0.5
	_part(engine, "TenderCar", BoxMesh.new(), Vector3.ZERO, Vector3(2, 2, 4.7), AMBER)
	var arch := Node3D.new()
	arch.name = "PortalArch"
	engine.add_child(arch)
	for side: float in [-1.65, 1.65]:
		_part(arch, "Column", BoxMesh.new(), Vector3(side, 2, 0), Vector3(0.4, 4, 0.5), GOLD)
	_part(arch, "Lintel", BoxMesh.new(), Vector3.UP * 4.1, Vector3(3.7, 0.5, 0.6), GOLD)
	return engine


func _draw_frame(t: float) -> void:
	for shaft in _shafts:
		Vfx.animate(shaft, t, 0.76, reduced_motion)
	Vfx.animate(_portal_glow, t, 0.74, reduced_motion)
	var floor_target := Vector3(_boss.x, 0.0, _boss.z)
	var speed := 0.27 if reduced_motion else 1.0
	var close := 1.0 - smoothstep(4.55, 5.32, t)
	for i in 6:
		var origin := _rad(i * PI / 3.0) * 24.5
		var opening := smoothstep(i * 0.095, 0.72 + i * 0.095, t) * close
		_gate(i, origin, floor_target, 2.4, opening, t * speed)
	for i in 3:
		var start := _rad(i * PI / 3.0) * 24.5
		var age := t - 1.6 - i * 0.6
		var progress := smoothstep(0.35 + i * 0.16, 1.55, t)
		_rail(start, floor_target, minf(progress * 2.0, 1.0), close, t * speed)
		_rail(floor_target, -start, maxf(progress * 2.0 - 1.0, 0.0), close, t * speed)
		_run(i, start, floor_target, age, close, t * speed)
	var sky := _boss + SKY
	var open := smoothstep(4.3, 4.8, t) * (1.0 - smoothstep(IMPACT, 5.89, t))
	_gate(6, sky, _boss, 16.0 / 4.4, open, t * speed)
	_rail(_boss + SKY.normalized() * 42.0, _boss, smoothstep(4.36, 4.94, t), open, t * speed, true)
	var plunge := clampf((t - 4.68) / (IMPACT - 4.68), 0.0, 1.0)
	var size := smoothstep(4.68, 4.86, t) * (1.0 - smoothstep(IMPACT, 5.61, t))
	# Offset the origin so the plow, not the wheelbase, hits the target.
	var nose := sky.lerp(_boss, plunge * plunge)
	var frame := Basis.looking_at(-SKY)
	var engine_pos := nose + frame * Vector3(0, -0.42, 3.69) * 2.5 * size
	_engine(3, engine_pos, frame, size * 2.5, plunge * plunge * SKY.length())
	if t >= IMPACT:
		_blast(t - IMPACT)
	else:
		_steam(t, speed)
	_impact.step(t, IMPACT, duration, _boss, reduced_motion)


func _gate(index: int, pos: Vector3, target: Vector3, size: float, opening: float, spin: float) -> void:
	var gate := _arches[index]
	gate.visible = opening > 0.001
	var frame := Basis.looking_at(target - pos) if not target.is_equal_approx(pos) else Basis.IDENTITY
	gate.transform = Transform3D(frame.scaled(Vector3.ONE * size * maxf(opening, 0.001)), pos)
	_portal_keys[index].omni_range = 4.6 * size
	_portal_keys[index].light_energy = opening * 1.24
	if not gate.visible:
		return
	var center := pos + gate.basis.y * 2.0
	var plane := frame * Basis(Vector3.RIGHT, PI * 0.5)
	for j in 2:
		_ring(center, (1.38 + j * 0.23) * size * opening, 0.09 * opening, LIGHT if j else AMBER, 12, spin * (1 if j else -1), plane)
	for k in 12:
		var ray := plane * _rad(k * TAU / 12.0 + spin)
		_line(center + ray * size * 1.63 * opening, center + ray * size * 1.84 * opening, 0.085 * opening, LIGHT)


func _rail(a: Vector3, b: Vector3, progress: float, fade: float, spin: float, sky := false) -> void:
	if progress <= 0.0 or fade <= 0.0 or a.is_equal_approx(b):
		return
	var frame := Basis.looking_at(b - a)
	var end := a.lerp(b, progress)
	var gauge := 2.35 if sky else 1.52
	for rail in 2:
		var side := -1.0 if rail == 0 else 1.0
		var offset := frame.x * gauge * side + frame.y * 0.15
		_line(a + offset, end + offset, 0.34 * fade, Color(AMBER, 0.38))
		_line(a + offset, end + offset, 0.115 * fade, LIGHT)
		var u := fposmod(spin * 1.8 + side * 0.25, 1.0)
		_line(a.lerp(end, u) + offset, a.lerp(end, minf(u + 0.21, 1.0)) + offset, 0.21 * fade, LIGHT)
	var sleepers := ceili(a.distance_to(b) / 1.25)
	for i in sleepers:
		var u := i / float(sleepers)
		if u > progress:
			break
		var center := a.lerp(b, u) + frame.y * 0.075
		var edge := frame.x * (gauge + 0.39)
		_line(center - edge, center + edge, 0.11 * fade, AMBER if i % 3 else LIGHT)


func _run(index: int, start: Vector3, target: Vector3, age: float, fade: float, spin: float) -> void:
	var first := start.distance_to(target)
	var length := first + target.distance_to(-start)
	var travel := age * 28.0
	for j in 4:
		var distance := travel - (6.09 if j == 0 else 15.0 + (j - 1) * 8.05)
		var direction := start.direction_to(target) if distance < first else target.direction_to(-start)
		if direction.is_zero_approx():
			direction = -start.normalized()
		var pos := target + direction * (distance - first)
		var frame := Basis.looking_at(direction)
		var span := 6.09 if j == 0 else 4.0
		var size := smoothstep(-span, 0.0, distance) * (1.0 - smoothstep(length, length + span, distance)) * fade
		if j == 0:
			_engine(index, pos, frame, size * 1.65, travel)
			if size > 0.01:
				for rail in 2:
					var side := -1.0 if rail == 0 else 1.0
					var last := pos + frame.x * side * 1.65 + frame.y * 0.28
					for k in range(1, 14):
						var jag := _noise(k + floori(spin * 21.0) * 13)
						var point := pos + frame * Vector3(side * (1.7 + jag), 0.23 + 1.3 * jag, k * 0.85)
						_line(last, point, 0.088 * size, LIGHT if k % 2 else AMBER)
						last = point
		else:
			var car := _cars[index * 3 + j - 1]
			car.visible = size > 0.001
			var scale_factor := 1.65 * maxf(0.001, size)
			car.transform = Transform3D(frame.scaled(Vector3.ONE * scale_factor), pos + Vector3.UP * (0.0 if _scene else scale_factor))


func _engine(index: int, pos: Vector3, frame: Basis, size: float, travel: float) -> void:
	var engine := _engines[index]
	engine.visible = size > 0.001
	_engine_keys[index].omni_range = 4.85 * maxf(size, 0.01)
	_engine_keys[index].light_energy = 1.78 * minf(size, 1.0)
	engine.transform = Transform3D(frame.scaled(Vector3.ONE * maxf(size, 0.001)), pos)
	var roll := -travel / (0.45 * (2.5 if index == 3 else 1.65))
	for wheel in _wheels[index]:
		wheel.rotation.x = roll
	for link in _links[index]:
		link.position = Vector3(0, 0.2 * (1.0 - cos(roll)), -0.2 * sin(roll))


func _steam(t: float, speed: float) -> void:
	_gems.visible_instance_count = 144
	for i in 144:
		var engine := _engines[i % 4]
		var u := fposmod(_noise(i) + t * speed * 1.8, 1.0)
		var p := engine.transform * Vector3(sin(i * 1.7) * u, 2.4 + u * 2.0, -1.4 + u * 9.0)
		var size := (0.24 + u * 1.65) * engine.basis.x.length()
		_gems.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), p))
		_gems.set_instance_color(i, Color(LIGHT, 0.24 * (1.0 - u) if engine.visible else 0.0))


func _blast(age: float) -> void:
	var fade := 1.0 - smoothstep(1.05, duration - IMPACT, age)
	for j in 4:
		var u := clampf((age - 0.085 * j) / 1.15, 0.0, 1.0)
		var radius := 1.25 + 24.75 * (1.0 - pow(1.0 - u, 3.0))
		var center := _boss + Vector3.UP * (0.16 + j * 0.38)
		_ring(center, radius, (0.38 - j * 0.065) * fade, LIGHT if j == 0 else AMBER, 96)
		if j == 1:
			for k in 72:
				var ray := _rad(k * TAU / 72.0)
				_line(center + ray * radius * 0.88, center + ray * radius, 0.135 * fade, GOLD)
	_gems.visible_instance_count = 420
	for i in 420:
		var u := minf(age / (1.1 + 0.75 * _noise(i)), 1.0)
		var ray := _rad(i * 2.4) * (5.0 + 21.0 * _noise(i + 11))
		var height := 16.0 + _noise(i + 9) * 64.0
		var p := _boss + ray * (0.05 + 0.95 * u) + Vector3.UP * height * u * (1.0 - u)
		var frame := Basis.looking_at(ray + Vector3.UP * height * (1.0 - 2.0 * u))
		var size := Vector3(0.11, 0.11, 0.38 + _noise(i + 20) * 1.25) * fade
		_gems.set_instance_transform(i, Transform3D(frame.scaled_local(size), p))
		_gems.set_instance_color(i, LIGHT if i % 3 else AMBER)


func camera_shake_intensity() -> float:
	if reduced_motion:
		return 0.0
	if elapsed >= 1.6 and elapsed < 4.3:
		return 0.09
	if elapsed >= IMPACT:
		return 0.24 * (1.0 - smoothstep(IMPACT, 6.5, elapsed))
	return 0.0

