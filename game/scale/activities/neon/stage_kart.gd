extends Node3D
## The Rooftop Circuit on screen: six karts, the chase camera, trails, sparks
## and confetti. It only reads the race; every pose comes from kart_race.gd,
## blended between two ticks, so nothing here can shake.
const Props = preload("res://game/scale/activities/room_props.gd")
const KART = preload("res://assets/props/minigames/neon_kart.glb")
const Trials = preload("res://game/scale/activities/neon/trials.gd")
const Race = preload("res://game/scale/activities/neon/kart_race.gd")
const View = preload("res://game/scale/activities/neon/circuit_view.gd")

# Blender kit coordinates are in metres, facing -Z. Wheel origins are at the hubs.
const HUBS := [Vector3(-0.625, 0, -0.62), Vector3(0.625, 0, -0.62),
		Vector3(-0.625, 0, 0.62), Vector3(0.625, 0, 0.62)]
const WHEEL_NAMES := ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
const STEERING_AXIS := Vector3(0, 0.68, -0.276)
const WHEEL := 0.265
const TRAIL := 20
## The player drives the 05 that is cast into the wing. The rivals wear plates.
const NUMBERS := ["05", "12", "27", "33", "48", "71"]
const SPARKS := 220

const FLAME := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
uniform float power;
varying float tail;
void vertex() { tail = VERTEX.y+0.5; }
void fragment() {
	vec3 tint = mix(vec3(0.044,0.66,1.0),vec3(1.0,0.34,0.022),power);
	float core = 1.0-smoothstep(0.0,0.64,tail);
	vec3 col = mix(tint,vec3(0.87,0.99,1.0),core*0.88);
	ALBEDO = (OUTPUT_IS_SRGB ? sqrt(col) : col)*(1.35+power);
	ALPHA = (1.0-smoothstep(0.47,1.0,tail))*(0.75+0.25*power);
}
"""
const STREAK := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
void fragment() {
	ALBEDO = COLOR.rgb*1.6;
	ALPHA = COLOR.a*(1.0-pow(abs(UV.x*2.0-1.0),2.0));
}
"""

var _stage
var _race: Race
var _low := false
var _quiet := false
var _meshes := {}
var _view := View.new()
var _kart := Node3D.new()
var _rivals: Array[Node3D] = []
var _bodies: Array[Node3D] = []
var _wheels: Array[MeshInstance3D] = []
var _hands: Array[MeshInstance3D] = []
var _plumes: Array[MeshInstance3D] = []
var _flames: Array[ShaderMaterial] = []
var _inks: Array[Color] = []
var _trails: Array[PackedVector3Array] = []
var _trail_power: Array[PackedFloat32Array] = []
var _trail_mesh := ImmediateMesh.new()
var _trail_wait := 0.0
var _no_ink := StandardMaterial3D.new()
var _seen := {}
# Sparks and confetti: place, speed, colour, seconds left, size and weight.
var _bits: MultiMesh
var _bit_at := PackedVector3Array()
var _bit_way := PackedVector3Array()
var _bit_ink := PackedColorArray()
var _bit_left := PackedFloat32Array()
var _bit_size := PackedFloat32Array()
var _bit_paper := PackedByteArray()
var _bit_next := 0
var _drip := 0.0


func setup(stage, trial: Trials, low: bool, reduced: bool) -> void:
	_stage = stage
	_race = trial.race
	_low = low
	_quiet = reduced
	var kit := KART.instantiate()
	for piece: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		_meshes[piece.name] = piece.mesh
	kit.free()
	if stage.mapped:
		# The hall's own copy of the road and its pace kart make way for the race.
		Props.mute_attract(self, stage.live_room, ["PaceKart", "RooftopCircuit", "MidnightSky"])
	add_child(_view)
	_view.setup(low, reduced)
	_inks = [Color("6430de"), _stage.CYAN, _stage.MAGENTA, _stage.GOLD, _stage.MINT, Color("b98bff")]
	for i in _race.karts.size():
		var node := _kart if i == 0 else Node3D.new()
		add_child(node)
		if i:
			_rivals.append(node)
		_build_kart(node, i)
		_trails.append(PackedVector3Array())
		_trail_power.append(PackedFloat32Array())
	var streak := MeshInstance3D.new()
	streak.mesh = _trail_mesh
	streak.material_override = View.shader(STREAK)
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(streak)
	_build_bits()
	present(trial, 0.0, 0.0)


func _polish(paint: StandardMaterial3D) -> void:
	paint.rim_enabled = true
	paint.rim = 0.72
	paint.rim_tint = 0.58
	paint.clearcoat_enabled = not _low
	paint.clearcoat = 0.61
	paint.clearcoat_roughness = 0.19


func _part(host: Node3D, title: StringName, at := Vector3.ZERO) -> MeshInstance3D:
	var part: MeshInstance3D = _stage.solid(host, _meshes[title], at, null)
	part.name = title
	return part


func _build_kart(node: Node3D, index: int) -> void:
	# Takes the cast 05 off a rival: every part of it is cut away.
	_no_ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_no_ink.albedo_color = Color(0, 0, 0, 0)
	var body := Node3D.new()
	node.add_child(body)
	body.scale = Vector3.ONE * Race.SIZE
	_bodies.append(body)
	var enamel: StandardMaterial3D = _stage.unique_paint(_inks[index])
	_polish(enamel)
	enamel.emission_enabled = true
	enamel.emission = _inks[index]
	enamel.emission_energy_multiplier = 0.30
	for title in ["Chassis", "BucketSeat", "Pilot", "Spoiler", "Thrusters"]:
		var piece := _part(body, title)
		for surface in piece.mesh.get_surface_count():
			var source := piece.mesh.surface_get_material(surface) as StandardMaterial3D
			if index and source.resource_name in ["Ultraviolet pearl", "Apricot enamel", "Pit lane", "Ice arc"]:
				piece.set_surface_override_material(surface, enamel)
			elif not index and source.resource_name in ["Ultraviolet pearl", "Apricot enamel", "Titanium"]:
				var coat := source.duplicate() as StandardMaterial3D
				_polish(coat)
				piece.set_surface_override_material(surface, coat)
			if index and title == "Spoiler" and source.resource_name == "Marigold":
				piece.set_surface_override_material(surface, _no_ink)
				var number := Label3D.new()
				number.text = NUMBERS[index]
				number.font = preload("res://ui/ui_theme.gd").font(700)
				number.font_size = 64
				number.pixel_size = 0.0026
				number.outline_size = 0
				number.modulate = Color("ffc65a")
				number.position = Vector3(0, 0.836, 1.080)
				body.add_child(number)
	_hands.append(_part(body, &"SteeringWheel", STEERING_AXIS))
	for j in HUBS.size():
		_wheels.append(_part(body, WHEEL_NAMES[j], HUBS[j] + Vector3.UP * WHEEL))
	var flame := View.shader(FLAME)
	_flames.append(flame)
	for side: float in [-1.0, 1.0]:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.008
		cone.bottom_radius = 0.105
		cone.height = 1.0
		cone.radial_segments = 12
		var plume: MeshInstance3D = _stage.solid(body, cone, Vector3(side * 0.227, 0.336, 1.025), flame)
		plume.rotation.x = PI * 0.5
		_plumes.append(plume)


func _build_bits() -> void:
	_bits = MultiMesh.new()
	_bits.transform_format = MultiMesh.TRANSFORM_3D
	_bits.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = paint
	_bits.mesh = quad
	_bits.instance_count = SPARKS
	for i in SPARKS:
		_bits.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO))
	_bit_at.resize(SPARKS)
	_bit_way.resize(SPARKS)
	_bit_ink.resize(SPARKS)
	_bit_left.resize(SPARKS)
	_bit_size.resize(SPARKS)
	_bit_paper.resize(SPARKS)
	var node := MultiMeshInstance3D.new()
	node.multimesh = _bits
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-400, -100, -300), Vector3(800, 400, 700))
	add_child(node)


func _throw(at: Vector3, way: Vector3, ink: Color, seconds: float, size: float, paper := false) -> void:
	var i := _bit_next
	_bit_next = (_bit_next + 1) % SPARKS
	_bit_at[i] = at
	_bit_way[i] = way
	_bit_ink[i] = ink
	_bit_left[i] = seconds
	_bit_size[i] = size
	_bit_paper[i] = int(paper)


func _burst(at: Vector3, count: int, force: float, ink: Color, along := Vector3.ZERO) -> void:
	if _quiet:
		count /= 3
	for i in count:
		var way := Vector3(randfn(0, 1), absf(randfn(0.4, 0.8)), randfn(0, 1)) * force
		_throw(at, way + along * randf_range(0.5, 0.9), ink.lerp(Color.WHITE, randf() * 0.6), randf_range(0.2, 0.55), randf_range(0.06, 0.12))


func _fly_bits(delta: float) -> void:
	for i in SPARKS:
		if _bit_left[i] <= 0.0:
			continue
		_bit_left[i] -= delta
		if _bit_left[i] <= 0.0:
			_bits.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO))
			continue
		var paper := _bit_paper[i] == 1
		_bit_way[i] += Vector3.DOWN * delta * (9.0 if paper else 20.0)
		if paper:
			_bit_way[i] *= exp(-delta * 1.8)
		_bit_at[i] += _bit_way[i] * delta
		var axes: Basis
		if paper:
			axes = Basis.from_euler(Vector3(_bit_left[i] * 5.0 + i, i * 1.7, _bit_left[i] * 3.0)) * _bit_size[i]
		else:
			# A spark is a short line along its own way, turned to the camera.
			var way := _bit_way[i].normalized()
			var side := way.cross(_stage.camera.basis.z).normalized()
			if side.length_squared() < 0.5:
				side = _stage.camera.basis.x
			var size := _bit_size[i] * minf(1.0, _bit_left[i] * 5.0)
			axes = Basis(side * size, way * size * 3.4, side.cross(way))
		_bits.set_instance_transform(i, Transform3D(axes, _bit_at[i]))
		_bits.set_instance_color(i, _bit_ink[i])


## True for each time one of the race's counters has gone up.
func _news(title: StringName) -> bool:
	var value: int = _race.get(title)
	var before: int = _seen.get(title, value)
	_seen[title] = value
	return value > before


func _draw_kart(index: int, between: float) -> Transform3D:
	var kart := _race.karts[index]
	var pose := _race.kart_pose(index, between)
	var node: Node3D = _kart if index == 0 else _rivals[index - 1]
	node.transform = pose
	var steer := lerpf(kart.was.steer, kart.now.steer, between)
	var lean := 0.0 if _quiet else -steer * clampf(absf(kart.pace()) / Race.TOP, 0.0, 1.0) * 0.05
	_bodies[index].basis = (Basis(Vector3.UP, -lerpf(kart.was.slide, kart.now.slide, between)) * Basis(Vector3.BACK, lean)).scaled(Vector3.ONE * Race.SIZE)
	_hands[index].basis = Basis(Vector3.RIGHT, -0.58) * Basis(Vector3.BACK, -steer * 0.8)
	var spin := Basis(Vector3.RIGHT, -fposmod(lerpf(kart.was.spin, kart.now.spin, between), TAU))
	for j in 4:
		_wheels[index * 4 + j].basis = (Basis(Vector3.UP, -steer * 0.42) if j < 2 else Basis.IDENTITY) * spin
	var power := kart.surge
	_flames[index].set_shader_parameter(&"power", power)
	var length := 0.16 + 0.35 * clampf(kart.pace() / Race.TOP, 0.0, 1.0) + power * 1.5
	for j in 2:
		var plume := _plumes[index * 2 + j]
		plume.scale = Vector3(1.0 + power * 0.9, length, 1.0 + power * 0.9)
		plume.position.z = 1.025 + length * 0.5
	return pose


func _draw_trails(delta: float) -> void:
	# A new place every 25 ms, and the newest one always at the wheels.
	_trail_wait -= delta
	var step := _trail_wait <= 0.0
	if step:
		_trail_wait = 0.025
	_trail_mesh.clear_surfaces()
	if _quiet:
		return
	var open := false
	for index in _race.karts.size():
		var node: Node3D = _kart if index == 0 else _rivals[index - 1]
		var kart := _race.karts[index]
		var places := _trails[index]
		var powers := _trail_power[index]
		if step or places.is_empty():
			places.insert(0, node.position)
			powers.insert(0, kart.surge)
			if places.size() > TRAIL:
				places.resize(TRAIL)
				powers.resize(TRAIL)
		places[0] = node.transform * Vector3(0, 0.30, 1.0)
		powers[0] = kart.surge
		var ink := (Color("ffae2e") if index == 0 else _inks[index])
		for i in range(1, places.size()):
			if powers[i] < 0.04 and powers[i-1] < 0.04 or places[i].distance_squared_to(places[i-1]) > 60.0:
				continue
			if not open:
				open = true
				_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			var way := (places[i-1] - places[i])
			var across := Vector3(-way.z, 0, way.x).normalized()
			for side: float in [-0.78, 0.78]:
				for corner: Array in [[i-1, 0.0], [i, 0.0], [i-1, 1.0], [i-1, 1.0], [i, 0.0], [i, 1.0]]:
					var k: int = corner[0]
					var fade := (1.0 - float(k) / TRAIL) * powers[k] * 0.85
					_trail_mesh.surface_set_color(Color(ink, fade))
					_trail_mesh.surface_set_uv(Vector2(corner[1], 0))
					_trail_mesh.surface_add_vertex(places[k] + across * (side + (corner[1] - 0.5) * 0.42))
	if open:
		_trail_mesh.surface_end()


func _drive_effects(delta: float) -> void:
	var me := _race.karts[0]
	var along := Vector3(me.velocity.x, 0, me.velocity.y)
	if _news(&"bumps"):
		_burst(_race.bump_at, 10 + int(16 * _race.bump_force), 4.0 + 5.0 * _race.bump_force, _inks[_race.bump_kart], along)
	if _news(&"scrapes"):
		_burst(_kart.transform * Vector3(me.wall * 1.0, 0.4, -0.6), 14, 5.0, Color("ffd27a"), along)
	if _news(&"landings"):
		_burst(_kart.position + Vector3.UP * 0.2, 22, 6.0, Color("8ff3ff"), along)
	if _news(&"boosts"):
		_burst(_kart.transform * Vector3(0, 0.4, 1.5), 16, 5.0, Color("ffb13a"), along * 0.6)
	if _news(&"picked"):
		_burst(_kart.position + Vector3.UP * 1.2, 14, 4.0, Color("5cf7ff"), along)
	# Smoke-bright sparks from the outer wheels tell how full a slide is.
	_drip -= delta
	if _drip <= 0.0:
		_drip = 0.02
		if me.drift:
			var ink := Color("9fb4ff")
			if me.charge > Race.SPARK[1]:
				ink = Color("ffb02e")
			elif me.charge > Race.SPARK[0]:
				ink = Color("46f2ff")
			for j in [2, 3]:
				var at: Vector3 = _bodies[0].global_transform * HUBS[j]
				_throw(global_transform.affine_inverse() * at, Vector3(randfn(0, 1.6), randf_range(1.5, 4.5), randfn(0, 1.6)) + along * 0.55, ink, 0.28, 0.15)
		elif me.wall and me.pace() > 6.0:
			_throw(_kart.transform * Vector3(me.wall * 1.05, 0.5, randf_range(-1.2, 1.2)), along * 0.5 + Vector3(randfn(0, 1.5), 2.5, randfn(0, 1.5)), Color("ffd27a"), 0.25, 0.10)
		if _race.phase == Race.Phase.DONE:
			for i in (1 if _quiet else 3):
				_throw(_stage.camera.position - _stage.camera.basis.z * randf_range(6, 16) + Vector3(randfn(0, 7), randf_range(5, 9), randfn(0, 7)),
					Vector3(randfn(0, 1), -1, randfn(0, 1)), _inks[randi() % 5 + 1], 1.5, 0.26, true)


## The picture between the last two ticks. `clock` runs on, `delta` is real time.
func draw(between: float, clock: float, delta: float) -> void:
	var marks: Array[Vector4] = []
	var glows := PackedFloat32Array()
	for i in _race.karts.size():
		var at := _draw_kart(i, between).origin
		var kart := _race.karts[i]
		marks.append(Vector4(at.x, at.z, lerp_angle(kart.was.yaw, kart.now.yaw, between),
			maxf(0.0, at.y - _race.track.height_at(kart.metres, kart.side))))
		glows.append(kart.surge)
	_view.asphalt.set_shader_parameter(&"karts", marks)
	_view.asphalt.set_shader_parameter(&"glow", glows)
	var lens := _race.lens_pose(between)
	_stage.camera.fov = _race.lens_fov(between)
	_stage.place_camera(lens)
	_view.advance(clock, delta, _race)
	_drive_effects(delta)
	_fly_bits(delta)
	_draw_trails(delta)


func present(_trial: Trials, clock: float, delta: float) -> void:
	draw(1.0, clock, delta)
