extends RefCounted

const VacuumAirflow = preload("res://game/vacuum_airflow.gd")

# Camera-local anchor on the authored pickup glove.
const PICKUP_FINGERTIPS := Vector3(0.33, -0.37, -0.92)
const PICKUP_DURATION := 0.45
const EQUIP_DURATION := 0.50
const SWEEP_SPRING_RATE_SQUARED := 484.0
const SWEEP_DECAY := 13.0
const SWEEP_FREQUENCY := sqrt(SWEEP_SPRING_RATE_SQUARED - SWEEP_DECAY * SWEEP_DECAY)

var hand: Node3D
var vacuum: Node3D
var fingers: MeshInstance3D
var sleeve: MeshInstance3D
var brace := 0.0
var hand_rest: Transform3D
var vacuum_rest: Transform3D
var nozzle: Vector3
var nozzle_head: Node3D
var nozzle_rest: Vector3
var nozzle_draw: Vector3
var hose: MeshInstance3D
var intake: Node3D
var airflow: VacuumAirflow
var suction_pose := 0.0
var suction_active := false
var pickup_time := PICKUP_DURATION
var pickup_offset := Vector3.ZERO
var equip_pending := false
var equip_time := EQUIP_DURATION
var sweep_time := 0.0
# Suction pressure and side load share the same damped response.
var sweep_load := Vector2.ZERO
var sweep_velocity := Vector2.ZERO
var previous_yaw := 0.0

func _init(hand_node: Node3D, vacuum_node: Node3D, nozzle_position: Vector3,
		equipped_model: Node3D = null) -> void:
	hand = hand_node
	vacuum = vacuum_node
	hand_rest = hand.transform
	vacuum_rest = vacuum.transform
	fingers = _articulation(hand, &"Spread")
	_pose_digits(0.46, 0.0)
	nozzle = nozzle_position
	if equipped_model != null:
		sleeve = _articulation(equipped_model, &"Brace")
		nozzle_head = equipped_model.get_node("Nozzle") as Node3D
		nozzle_rest = nozzle_head.position
		nozzle_draw = (nozzle_head.get_node("SuctionPose") as Node3D).position
		hose = equipped_model.get_node("Hose") as MeshInstance3D
		intake = nozzle_head.get_node("Intake") as Node3D
		airflow = VacuumAirflow.new()
		intake.add_child(airflow)

static func _articulation(model: Node3D, shape: StringName) -> MeshInstance3D:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.find_blend_shape_by_name(shape) == 0:
			return mesh
	return null

func _pose_digits(spread: float, pinch: float) -> void:
	if fingers != null:
		fingers.set_blend_shape_value(0, spread)
		fingers.set_blend_shape_value(1, pinch)

func pickup(piece: Vector3) -> void:
	# Line up with the paper in camera space while keeping the fingertips beside the aim ring.
	var projected := piece * (1.16 / maxf(-piece.z, 0.05))
	var contact := Vector3(clampf(0.20 + projected.x * 0.30, 0.15, 0.31),
		clampf(-0.22 + projected.y * 0.35, -0.34, -0.18), -1.16)
	pickup_offset = contact - PICKUP_FINGERTIPS
	pickup_time = 0.0

func sweep(cadence: float) -> void:
	# The legacy one-piece vacuum still animates on successful collection.
	sweep_time = cadence + 0.035

func set_suction_active(active: bool) -> void:
	# The caller supplies gameplay intent, including fan, unload, and pause locks.
	suction_active = active

func equip_vacuum() -> void:
	# The shop hides the tool. Start the lift on the next visible gameplay frame.
	equip_pending = true

func animate_pickup(delta: float, yaw: float, reduced := false) -> void:
	previous_yaw = yaw
	if pickup_time >= PICKUP_DURATION:
		hand.transform = hand_rest
		return
	pickup_time = minf(pickup_time + delta, PICKUP_DURATION)
	# Reach with an open thumb, catch the scrap, then roll the whole sewn
	# glove back and up. Stay pinched through the longest 336 ms Tour flight.
	var open := smoothstep(0.0, 0.102, pickup_time)
	var close := smoothstep(0.104, 0.20, pickup_time)
	var release := smoothstep(0.34, PICKUP_DURATION, pickup_time)
	_pose_digits(lerpf(0.46, 1.0, open) * (1.0 - close) + 0.46 * release, close - release)
	var reach := smoothstep(0.0, 0.16, pickup_time) * (1.0 - smoothstep(0.225, PICKUP_DURATION, pickup_time))
	var lift := smoothstep(0.19, 0.305, pickup_time) * (1.0 - smoothstep(0.305, PICKUP_DURATION, pickup_time))
	var arc := 0.68 if reduced else 1.0
	var turn := Basis.from_euler(Vector3(0.46 * reach + 0.30 * lift,
			0.10 * reach - 0.19 * lift * arc, -0.18 * reach + 0.42 * lift * arc))
	var shift := pickup_offset * reach + arc * Vector3(-0.05 * reach + 0.125 * lift, 0.15 * lift, 0.205 * lift)
	hand.transform = Transform3D(turn, PICKUP_FINGERTIPS + shift - turn * PICKUP_FINGERTIPS) * hand_rest

# Only a confirmed cast supplies this impulse. The first ring strikes at 56 ms.
static func cast_load(age: float, tier: int) -> float:
	var impact := smoothstep(0.0, 0.056, age) * (1.0 - smoothstep(0.056, 0.18, age))
	return impact * (0.40 + 0.15 * clampi(tier, 0, 4))

func animate_sweep(delta: float, yaw: float, strafe_speed: float, reduced_motion := false, cast_weight := 0.0) -> void:
	var turn_rate := angle_difference(previous_yaw, yaw) / maxf(delta, 0.001)
	previous_yaw = yaw
	var engaged := suction_active if hose != null else sweep_time > 0.0
	sweep_time = maxf(0.0, sweep_time - delta)
	if reduced_motion:
		equip_pending = false
		equip_time = EQUIP_DURATION
	elif equip_pending:
		equip_pending = false
		equip_time = 0.0
	var grip_load := lerpf(0.30, 1.0, clampf(sweep_load.x, 0.0, 1.0))
	var side_load := 0.0 if reduced_motion else clampf(strafe_speed * 0.19 - turn_rate * 0.12, -1.0, 1.0) * grip_load
	var target := Vector2(float(engaged), side_load)
	if target == Vector2.ZERO and sweep_load.length_squared() < 0.000001 and sweep_velocity.length_squared() < 0.0001:
		sweep_load = Vector2.ZERO
		sweep_velocity = Vector2.ZERO
	else:
		follow_sweep_load(target, delta)
	set_suction_pose(clampf(sweep_load.x, 0.0, 1.0))
	if sleeve != null:
		# Canvas follows the elbow a beat behind the nozzle. No grip vertices
		# move, so the fingers stay closed around the moving handle.
		# Elbow resists a change of direction, then catches the weight.
		# Tighten on the draw, linger through release. Never pump for each scrap.
		var lag := clampf(-0.017 * sweep_velocity.y, -0.22, 0.22)
		var draw := clampf(0.025 * sweep_velocity.x, 0.0, 0.28)
		var strain := clampf(0.63 * sweep_load.x + 0.33 * sweep_load.y + lag + draw, 0.0, 1.0)
		strain = lerpf(strain, 1.0, cast_weight)
		var rate := 21.0 if strain > brace else 12.0
		brace = 0.0 if reduced_motion else lerpf(brace, strain, 1.0 - exp(-rate * delta))
		if brace < 0.0001:
			brace = 0.0
		sleeve.set_blend_shape_value(0, brace)
	if reduced_motion or (equip_time >= EQUIP_DURATION and sweep_load == Vector2.ZERO and sweep_velocity == Vector2.ZERO):
		vacuum.transform = vacuum_rest
		return
	var lift := 0.0
	var seat := 0.0
	if equip_time < EQUIP_DURATION:
		equip_time = minf(equip_time + delta, EQUIP_DURATION)
		lift = 1.0 - smoothstep(0.0, 0.28, equip_time)
		seat = smoothstep(0.19, 0.29, equip_time) * (1.0 - smoothstep(0.29, EQUIP_DURATION, equip_time))
	var suction_pitch := -0.063 * sweep_load.x + 0.0032 * sweep_velocity.x if hose == null else 0.0
	var tilt := Basis.from_euler(Vector3(
		0.34 * lift - 0.045 * seat + suction_pitch,
		-0.042 * sweep_load.y,
		-0.08 * lift + 0.014 * seat - 0.093 * sweep_load.y))
	# Carry the whole tool through equip and side load around the resting intake.
	var pose := vacuum_rest
	# A pressure change briefly loads the wrist, then takes the weight off
	# on release. Ignore the small rebound and never cycle on pickup pulses.
	if sleeve != null and intake != null and (absf(sweep_velocity.x) > 1.25 or cast_weight > 0.0):
		# Blend into the kick instead of adding a second kick if Q starts suction.
		# Follow an arc as the tube draws in and unwind it on the way out.
		var pressure := signf(sweep_velocity.x) * clampf((absf(sweep_velocity.x) - 1.25) * .0015, 0.0, .015)
		var pitch := lerpf(pressure, .015, cast_weight)
		var wrist := Basis.from_euler(Vector3(pitch, -pitch * (0.10 + 1.85 * suction_pose), 0))
		# The entire seated grip turns as one around the current hose mouth.
		# The existing side lean still gets the exact same flight endpoint.
		var mouth := vacuum_rest * ((nozzle_head.get_parent() as Node3D).transform * (nozzle_head.transform * intake.position))
		pose = Transform3D(wrist, mouth - wrist * mouth) * vacuum_rest
	vacuum.transform = Transform3D(tilt, nozzle - tilt * nozzle) * pose

func set_suction_pose(amount: float) -> void:
	if hose == null or suction_pose == amount:
		return
	suction_pose = amount
	nozzle_head.position = nozzle_rest + nozzle_draw * amount
	hose.set_blend_shape_value(0, 1.0 - absf(2.0 * amount - 1.0))
	hose.set_blend_shape_value(1, maxf(0.0, 2.0 * amount - 1.0))

func animate_airflow(delta: float, eye: Vector3, low: bool) -> void:
	if airflow != null:
		airflow.animate(delta, suction_active, low, eye)

func follow_sweep_load(target: Vector2, delta: float) -> void:
	# Closed-form damped spring. A press or turn gets one small rebound at any frame rate.
	var offset := sweep_load - target
	var decay := exp(-SWEEP_DECAY * delta)
	var cosine := cos(SWEEP_FREQUENCY * delta)
	var sine := sin(SWEEP_FREQUENCY * delta) / SWEEP_FREQUENCY
	sweep_load = target + decay * (offset * cosine + (sweep_velocity + SWEEP_DECAY * offset) * sine)
	sweep_velocity = decay * (sweep_velocity * cosine - (SWEEP_DECAY * sweep_velocity
		+ SWEEP_SPRING_RATE_SQUARED * offset) * sine)

func reset(yaw: float) -> void:
	clear_motion(yaw)
	_pose_digits(0.46, 0.0)
	brace = 0.0
	if sleeve != null:
		sleeve.set_blend_shape_value(0, 0.0)
	set_suction_pose(0.0)
	if airflow != null:
		airflow.reset()
	hand.transform = hand_rest
	vacuum.transform = vacuum_rest

func show_low_graphics(yaw: float, use_motion: float, collect_wait: float, delta := 0.0) -> void:
	if fingers != null and hose != null:
		# A failed pickup leaves the hand at rest instead of vibrating on held input.
		animate_pickup(delta, yaw, true)
		animate_sweep(delta, yaw, 0.0, true)
		return
	var hand_pose := hand_rest
	hand_pose.origin.y = use_motion - maxf(0.0, collect_wait - 0.43) * 0.49
	hand.transform = hand_pose
	if hose != null:
		pickup_time = PICKUP_DURATION
		animate_sweep(delta, yaw, 0.0, true)
		return
	clear_motion(yaw)
	equip_pending = false
	var vacuum_pose := vacuum_rest
	vacuum_pose.origin.y = use_motion * 0.21
	vacuum.transform = vacuum_pose

func clear_motion(yaw: float) -> void:
	previous_yaw = yaw
	pickup_time = PICKUP_DURATION
	equip_time = EQUIP_DURATION
	suction_active = false
	sweep_time = 0.0
	sweep_load = Vector2.ZERO
	sweep_velocity = Vector2.ZERO

static func spin_fan(rotor: Node3D, delta: float, elapsed: float) -> void:
	# Match the relay, spool and rotor tail in foley/manifest-wave-2.json.
	# Both presets share one transform and reach rest before the lane settles.
	var spool := smoothstep(0.034, 0.614, elapsed)
	var coast := 1.0 - smoothstep(2.26, 2.76, elapsed)
	rotor.rotate_object_local(Vector3.BACK, delta * 15.0 * spool * coast)
