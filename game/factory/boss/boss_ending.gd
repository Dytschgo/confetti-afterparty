extends Node3D
## What follows the last blow. The storm breaks into morning, the last of his
## paper comes down over the plaza, and his smiling mask falls out of it and
## stays: the trophy that hangs in the Lobby afterwards.
## The arena drives it through step(), so a pause or a test can hold it still.

const Meshes = preload("res://game/factory/boss/boss_meshes.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const Arena = preload("res://game/factory/boss/boss_arena.gd")
const MASK_SCENE := preload("res://game/factory/boss/assets/proprietor_head.glb")

## Seconds after the blow: the mask drops into view, and lands.
const FALL_AT := 2.1
const LAND_AT := 2.85
const FALL_FROM := 13.0
## It leans back in a heap of his own paper, its lower rays sunk into it.
const LEAN := -0.42
const REST_HEIGHT := 2.14 * Rig.SIZE - 0.16
const HEAP_RADIUS := 1.5
const HEAP_HEIGHT := 0.46
## In front of Nick and to his right, seen from behind him.
const AHEAD := 2.4
const BESIDE := 3.1

## Called once with the place where the mask comes down.
var landed := Callable()
var reduced_motion := false
var time := -1.0

var _mask: Node3D
var _spot := Vector3.ZERO
var _yaw := 0.0
var _rain: CPUParticles3D
var _down := false
var _heap: MultiMeshInstance3D
var _glow: OmniLight3D


## The way the last picture looks: along the floor under the morning sun.
static func view_yaw() -> float:
	return atan2(-Arena.ECLIPSE_DIR.x, -Arena.ECLIPSE_DIR.z)


func prepare(low: bool) -> void:
	if _mask == null:
		_mask = MASK_SCENE.instantiate() as Node3D
		_mask.name = "FallenMask"
		_mask.scale = Vector3.ONE * Rig.SIZE
		_mask.visible = false
		add_child(_mask)
	if _heap == null:
		_heap = _paper_heap(700 if low else 2200)
		_heap.visible = false
		add_child(_heap)


func begin(nick: Vector3, low: bool, reduced: bool) -> void:
	reduced_motion = reduced
	time = 0.0
	_down = false
	_yaw = view_yaw()
	var ahead := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	var right := Basis(Vector3.UP, _yaw) * Vector3.RIGHT
	_spot = (nick + ahead * AHEAD + right * BESIDE).limit_length(Arena.WALK_RADIUS - 1.5)
	prepare(low)
	_heap.position = _spot
	# The morning is behind it: the face needs a little of its light too.
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.80, 0.52)
	_glow.light_energy = 0.0
	_glow.omni_range = 4.5
	_glow.shadow_enabled = false
	_glow.position = _spot + Vector3.UP * 1.5 - ahead * 1.9 - right * 0.7
	add_child(_glow)
	_rain = _paper_rain(130 if low else 520)
	_rain.position = Vector3(nick.x, 11.0, nick.z) + ahead * 6.0
	add_child(_rain)
	_rain.emitting = true


func clear() -> void:
	time = -1.0
	for node: Node in [_mask, _rain, _heap, _glow]:
		if node != null:
			node.queue_free()
	_mask = null
	_rain = null
	_heap = null
	_glow = null


func step(delta: float) -> void:
	if time < 0.0:
		return
	time += delta
	if time < FALL_AT:
		return
	_mask.visible = true
	var fall := clampf((time - FALL_AT) / (LAND_AT - FALL_AT), 0.0, 1.0)
	var since := maxf(0.0, time - LAND_AT)
	# It rocks on its rays for a moment before it lies still.
	var rock := 0.0 if reduced_motion or fall < 1.0 else sin(since * 9.0) * 0.13 * exp(-since * 2.6)
	var turn := 0.0 if reduced_motion else (1.0 - fall) * 2.4
	_mask.position = Vector3(_spot.x, lerpf(FALL_FROM, REST_HEIGHT, fall * fall) + absf(rock) * 0.5, _spot.z)
	_mask.basis = (Basis(Vector3.UP, _yaw - 0.24) * Basis(Vector3.RIGHT, LEAN + rock) * Basis(Vector3.FORWARD, turn)).scaled(_mask.scale)
	# The blow throws the paper up around it; it settles into the heap.
	var piled := smoothstep(0.0, 0.35, since)
	_heap.visible = fall >= 1.0
	_heap.scale = Vector3(lerpf(0.45, 1.0, piled), lerpf(0.3, 1.0, piled), lerpf(0.45, 1.0, piled))
	_glow.light_energy = 2.4 * smoothstep(0.0, 1.0, since)
	if fall >= 1.0 and not _down:
		_down = true
		if landed.is_valid():
			landed.call(_spot)


func mask() -> Node3D:
	return _mask


## A low heap of flakes, thick in the middle and scattered at its rim.
static func _paper_heap(amount: int) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.15, 0.10)
	var paper := StandardMaterial3D.new()
	paper.vertex_color_use_as_albedo = true
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	paper.roughness = 0.85
	quad.material = paper
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = quad
	many.instance_count = amount
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in amount:
		var out := pow(rng.randf(), 0.62) * 0.94
		if i % 7 == 0:
			out = rng.randf_range(0.85, 1.15) + 0.9 * pow(rng.randf(), 2.5)
		var round := rng.randf() * TAU
		var top := HEAP_HEIGHT * pow(maxf(0.0, 1.0 - out * 1.12), 1.4)
		# Mostly on the surface: what lies inside is never seen.
		var at := Vector3(cos(round) * out * HEAP_RADIUS, 0.012 + top * rng.randf_range(0.72, 1.0), sin(round) * out * HEAP_RADIUS)
		var tilt := rng.randf_range(0.1, 0.9) * smoothstep(0.0, 0.12, top) + 0.04
		var turned := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, -PI * 0.5 + tilt)
		many.set_instance_transform(i, Transform3D(turned, at))
		many.set_instance_color(i, Meshes.FESTIVAL[rng.randi() % Meshes.FESTIVAL.size()])
	var node := MultiMeshInstance3D.new()
	node.name = "PaperHeap"
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Wide and slow: it drifts down for as long as the player cares to look.
func _paper_rain(amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "PaperRain"
	p.amount = amount
	p.emitting = false
	p.lifetime = 7.0
	p.randomness = 0.4
	p.local_coords = false
	var quad := QuadMesh.new()
	quad.size = Vector2(0.13, 0.085)
	quad.material = Meshes.flake()
	p.mesh = quad
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(15.0, 1.5, 13.0)
	p.direction = Vector3.DOWN
	p.spread = 25.0
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0.12, -0.10, 0.0)
	p.particle_flag_rotate_y = true
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -160.0
	p.angular_velocity_max = 160.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	p.color_initial_ramp = Meshes.festival_gradient()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
