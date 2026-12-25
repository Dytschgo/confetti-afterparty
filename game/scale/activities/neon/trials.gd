extends RefCounted
## Pure deterministic simulation for the three Midnight Circuit (Neon Arena)
## minigames. Independent of scene tree, saves, audio, and room globals.
##   0: Stage Drums   - 3-phrase drum pattern driving the concert light show
##   1: Rooftop Kart  - three laps of eight gates to unlock the shortcut
##   2: Star Pinball  - physical tilted table with flippers and Golden Star cup

enum Site { DRUMS, KART, PINBALL }
enum DrumPhase { DEMO, PLAY, PAUSE }

const NAMES: Array[String] = ["Stage Drums", "Rooftop Circuit", "Star Pinball"]

# -- Site 0: Stage Drums -------------------------------------------------------
const DRUM_PATTERNS := [
	[0, 1, 2, 1],
	[0, 2, 1, 3, 2, 3],
	[0, 1, 2, 3, 1, 2, 0, 3],
]
const PAD_NAMES: Array[String] = ["KICK", "SNARE", "TOM", "CRASH"]
const PAD_KEYS: Array[String] = ["A", "S", "D", "F"]

# -- Site 1: Rooftop Go-Kart ---------------------------------------------------
const KART_CTRL: Array[Vector2] = [
	Vector2(10, 18), Vector2(-3, 12), Vector2(-3, -4), Vector2(-3, -22),
	Vector2(-3, -36), Vector2(12, -46), Vector2(28, -26), Vector2(43, -44),
	Vector2(56, -33), Vector2(56, -16), Vector2(56, 0), Vector2(56, 15),
	Vector2(41, 29), Vector2(26, 6),
]
const KART_SAMPLES := 144
const KART_HALF_WIDTH := 4.2
# Enclose the whole 0.845 x 1.152 half-footprint, even broadside to a rail.
const KART_RADIUS := 1.48
const KART_SKIN := 0.02
const KART_GATE_SAMPLES: Array[int] = [18, 36, 54, 72, 90, 108, 126, 0]
const KART_BOOST_SAMPLES: Array[int] = [20, 52, 92, 128]
const KART_JUMPS: Array[int] = [25, 97]
const RAMP_LENGTH := 5.4
const RAMP_HEIGHT := 0.98
const RAMP_BACK := 2.4
const HURDLE_DISTANCE := 4.5
const HURDLE_HEIGHT := 1.05
const KART_GRAVITY := 22.0
const KART_LAPS := 3
const ROOFTOP_SCALE := 2.8
const KART_STEP := 1.0 / 120.0

# -- Site 2: Star Pinball ------------------------------------------------------
const PIN_STEP := 1.0 / 240.0
const BALL_R := 0.24
const FLIPPER_R := 0.13
const FLIPPER_LEN := 1.36
const LEFT_PIVOT := Vector2(-1.68, 3.95)
const RIGHT_PIVOT := Vector2(1.68, 3.95)
const LEFT_REST := 0.46
const LEFT_UP := -0.54
const RIGHT_REST := PI - 0.46
const RIGHT_UP := PI + 0.54
const BUMPER_POS: Array[Vector2] = [
	Vector2(-1.22, -2.25),
	Vector2(1.22, -2.25),
	Vector2(0.0, -0.85),
]
const BUMPER_R := 0.46
const TARGET_POS: Array[Vector2] = [
	Vector2(-2.78, -0.55),
	Vector2(2.78, -0.55),
]
const TARGET_R := 0.34
const CUP_POS := Vector2(0.0, -3.95)
const CUP_OPEN_R := 0.56
const CUP_SEAL_R := 0.42
const SHOOTER_SPAWN := Vector2(3.60, 4.45)

# -- Shared attempt state ------------------------------------------------------
var site: int = Site.DRUMS
var rooftop := false
var won := false
var failed := false
var started := false
var score := 0
var misses := 0
var feedback := ""
var feedback_left := 0.0
var age := 0.0
var event_pulse := 0
var _slow := false

# -- Site 0 state: Stage Drums -------------------------------------------------
var drum_round := 0
var drum_phase: int = DrumPhase.DEMO
var drum_step := 0
var drum_timer := 0.0
var drum_beat_time := 0.54
var drum_beat_phase := 0.0
var pad_glow := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var pad_hit_kind := PackedInt32Array([0, 0, 0, 0])
var demo_active_pad := -1
var last_hit_pad := -1
var show_energy := 0.0

# -- Site 1 state: Rooftop Go-Kart ---------------------------------------------
var track_points := PackedVector2Array()
var track_tangents := PackedVector2Array()
var track_rights := PackedVector2Array()
var kart_pos := Vector2(0.0, 2.0)
var kart_yaw := 0.0
var kart_speed := 0.0
var kart_steer := 0.0
var kart_seg := 142
var kart_time_limit := 34.0
var kart_time_left := 34.0
var kart_boost_meter := 1.0
var kart_boost_left := 0.0
var kart_lap := 1
var kart_surge := 0.0
var kart_progress := -2.2
var track_length := 0.0
var track_metres := PackedFloat64Array()
var rival_metres := PackedFloat64Array()
var rival_speed := PackedFloat64Array()
var kart_wall_hit := 0.0
var kart_pad_glow := PackedFloat32Array()
var kart_air := 0.0
var kart_vz := 0.0
var kart_pitch := 0.0
var kart_landing := 0.0
var kart_flying := false
var _rail_side := 0.0
var _kart_metres := 0.0
var _kart_lateral := 0.0
var _kart_tangent := Vector2.UP
var _kart_center := Vector2.ZERO
var _kart_stuck_time := 0.0
var kart_recovery_glow := 0.0
var rival_boost := PackedFloat32Array([0.0, 0.0, 0.0])

# -- Site 2 state: Star Pinball ------------------------------------------------
var pin_walls: Array = [] # Array of [Vector2, Vector2, float_restitution, float_min_kick]
var ball_pos := SHOOTER_SPAWN
var ball_vel := Vector2.ZERO
var ball_in_shooter := true
var balls_left := 3
var plunger_charge := 0.0
var plunger_charging := false
var flipper_left := LEFT_REST
var flipper_right := RIGHT_REST
var flipper_left_omega := 0.0
var flipper_right_omega := 0.0
var stars_lit := PackedInt32Array([0, 0, 0, 0, 0])
var bumper_bounce := PackedFloat32Array([0.0, 0.0, 0.0])
var target_bounce := PackedFloat32Array([0.0, 0.0])
var slingshot_glow := PackedFloat32Array([0.0, 0.0])
var cup_glow := 0.0
var nudge_cooldown := 0.0
var stall_time := 0.0
var ball_trail: Array[Vector2] = []


func _init(index: int, reduced: bool) -> void:
	site = clampi(index, Site.DRUMS, Site.PINBALL)
	_slow = reduced
	if site == Site.KART:
		_build_track()
	elif site == Site.PINBALL:
		_build_table()
	reset()


func reset() -> void:
	won = false
	failed = false
	started = false
	score = 0
	misses = 0
	feedback = ""
	feedback_left = 0.0
	age = 0.0
	event_pulse = 0
	match site:
		Site.DRUMS:
			drum_round = 0
			drum_phase = DrumPhase.DEMO
			drum_step = 0
			drum_beat_time = 0.72 if _slow else 0.54
			drum_timer = 0.42
			drum_beat_phase = 0.0
			for i in 4:
				pad_glow[i] = 0.0
				pad_hit_kind[i] = 0
			demo_active_pad = -1
			last_hit_pad = -1
			show_energy = 0.0
			_tell("Watch phrase 1 lights")
		Site.KART:
			kart_pos = track_points[0] - track_tangents[0] * 2.2
			kart_yaw = atan2(-track_tangents[0].x, -track_tangents[0].y)
			kart_speed = 0.0
			kart_steer = 0.0
			kart_seg = track_points.size() - 1
			_locate_kart()
			_rail_side = 0.0
			_kart_stuck_time = 0.0
			kart_recovery_glow = 0.0
			kart_air = 0.0
			kart_vz = 0.0
			kart_pitch = 0.0
			kart_flying = false
			kart_landing = 0.0
			kart_time_limit = 44.0 if _slow else 34.0
			if rooftop:
				kart_time_limit = 148.0 if _slow else 126.0
			kart_time_left = kart_time_limit
			kart_lap = 1
			kart_surge = 0.0
			kart_progress = -2.2
			rival_metres = PackedFloat64Array([0.6, 3.7, 6.8])
			rival_speed = PackedFloat64Array([0.0, 0.0, 0.0])
			rival_boost = PackedFloat32Array([0.0, 0.0, 0.0])
			kart_boost_meter = 1.0
			kart_boost_left = 0.0
			kart_wall_hit = 0.0
			kart_pad_glow.resize(KART_BOOST_SAMPLES.size())
			kart_pad_glow.fill(0.0)
			_tell("W to launch   ·   " + race_status(), INF)
		Site.PINBALL:
			balls_left = 3
			for i in 5:
				stars_lit[i] = 0
			for i in 3:
				bumper_bounce[i] = 0.0
			for i in 2:
				target_bounce[i] = 0.0
				slingshot_glow[i] = 0.0
			cup_glow = 0.0
			nudge_cooldown = 0.0
			flipper_left = LEFT_REST
			flipper_right = RIGHT_REST
			flipper_left_omega = 0.0
			flipper_right_omega = 0.0
			_load_pinball()
			_tell("Hold & release Space to launch")


func _tell(text: String, duration := 1.45) -> void:
	feedback = text
	feedback_left = duration


func _pulse() -> void:
	event_pulse += 1


# ==============================================================================
# Site 0: Stage Drums
# ==============================================================================

func current_pattern() -> Array:
	return DRUM_PATTERNS[clampi(drum_round, 0, DRUM_PATTERNS.size() - 1)]


func hit_drum(pad: int) -> void:
	if site != Site.DRUMS or won or pad < 0 or pad > 3:
		return
	if drum_phase != DrumPhase.PLAY:
		if drum_phase == DrumPhase.DEMO:
			_tell("Watch the light cue first", 0.9)
		return
	started = true
	var seq: Array = current_pattern()
	var expected: int = seq[drum_step]
	last_hit_pad = pad
	if pad == expected:
		pad_glow[pad] = 1.0
		pad_hit_kind[pad] = 1
		drum_step += 1
		_pulse()
		if drum_step >= seq.size():
			score += 1
			if score >= DRUM_PATTERNS.size():
				won = true
				show_energy = 1.0
				for i in 4:
					pad_glow[i] = 1.0
					pad_hit_kind[i] = 1
				_tell("Encore light show ignited!", 2.5)
			else:
				drum_round = score
				drum_step = 0
				drum_phase = DrumPhase.PAUSE
				drum_timer = 0.65
				_tell("Phrase %d locked   ·   Watch phrase %d" % [score, score + 1], 1.6)
		else:
			_tell("%s hit   ·   Beat %d / %d" % [PAD_NAMES[pad], drum_step, seq.size()], 0.9)
	else:
		misses += 1
		pad_glow[pad] = 0.92
		pad_hit_kind[pad] = -1
		drum_step = 0
		drum_phase = DrumPhase.PAUSE
		drum_timer = 0.72
		_tell("Off-beat   ·   Re-watching phrase %d" % (drum_round + 1), 1.4)


func replay_drum_demo() -> void:
	if site != Site.DRUMS or won:
		return
	if drum_phase == DrumPhase.PLAY:
		drum_step = 0
		drum_phase = DrumPhase.DEMO
		drum_timer = 0.28
		demo_active_pad = -1
		_tell("Replaying phrase %d lights" % (drum_round + 1), 1.2)


func _advance_drums(delta: float) -> void:
	for i in 4:
		if won:
			pad_glow[i] = lerpf(pad_glow[i], 0.72, 1.0 - exp(-delta * 2.5))
		else:
			pad_glow[i] = maxf(0.0, pad_glow[i] - delta * 2.15)
	drum_beat_phase = fposmod(drum_beat_phase + delta / drum_beat_time, 1.0)
	var seq: Array = current_pattern()
	var partial := (float(drum_step) / maxf(1.0, float(seq.size()))) * 0.65 if drum_phase == DrumPhase.PLAY else 0.0
	var target_energy := 1.0 if won else (float(score) + partial) / float(DRUM_PATTERNS.size())
	show_energy = lerpf(show_energy, target_energy, 1.0 - exp(-delta * 4.2))
	if won:
		return
	if drum_phase == DrumPhase.PAUSE:
		drum_timer -= delta
		if drum_timer <= 0.0:
			drum_phase = DrumPhase.DEMO
			drum_step = 0
			drum_timer = 0.26
			demo_active_pad = -1
	elif drum_phase == DrumPhase.DEMO:
		drum_timer -= delta
		if drum_timer <= 0.0:
			if drum_step < seq.size():
				var pad: int = seq[drum_step]
				pad_glow[pad] = 1.0
				pad_hit_kind[pad] = 1
				demo_active_pad = pad
				drum_step += 1
				drum_timer = drum_beat_time
			else:
				drum_phase = DrumPhase.PLAY
				drum_step = 0
				demo_active_pad = -1
				_tell("Your turn   ·   Repeat %d beats (A S D F)" % seq.size(), 1.8)


# ==============================================================================
# Site 1: Rooftop Checkpoint Go-Kart Race
# ==============================================================================

func _build_track() -> void:
	# A periodic cubic B-spline rounds the two offset apexes at the north end
	# and the wider S on the return. Resample by distance *after* roof scaling
	# so every gate and the five-sample steering lookahead stay equally spaced.
	var curve := PackedVector2Array()
	var distances := PackedFloat64Array()
	var count := KART_CTRL.size()
	for i in count:
		var a := KART_CTRL[posmod(i - 1, count)]
		var b := KART_CTRL[i]
		var c := KART_CTRL[(i + 1) % count]
		var d := KART_CTRL[(i + 2) % count]
		for step in 32:
			var t := step / 32.0
			var u := 1.0 - t
			var p := (a*u*u*u + b*(4.0 - 6.0*t*t + 3.0*t*t*t)
					+ c*(4.0 - 6.0*u*u + 3.0*u*u*u) + d*t*t*t) / 6.0
			if rooftop:
				p = Vector2(p.y + 10.0, 26.0 - p.x) * Vector2(2.38, 1.91)
			curve.append(p)
	curve.append(curve[0])
	distances.append(0.0)
	for i in range(1, curve.size()):
		distances.append(distances[-1] + curve[i-1].distance_to(curve[i]))
	track_points.clear()
	for i in KART_SAMPLES:
		var metres := distances[-1] * i / KART_SAMPLES
		var j := distances.bsearch(metres, false) - 1
		var weight := inverse_lerp(distances[j], distances[j+1], metres)
		track_points.append(curve[j].lerp(curve[j+1], weight))
	_track_vectors()


func use_rooftop() -> void:
	rooftop = true
	_build_track()
	reset()


func rooftop_height(sample: int) -> float:
	var a := TAU * sample / KART_SAMPLES
	var hills := -0.78*cos(a) + 0.45*sin(2.0*a) - 0.32*cos(3.0*a) + 0.16*sin(4.0*a)
	return (7.25 + hills) * 4.0 * ROOFTOP_SCALE if rooftop else 3.6 + 2.6*hills


func road_bank(sample: int) -> float:
	var before := track_tangents[posmod(sample - 3, KART_SAMPLES)]
	var after := track_tangents[(sample + 3) % KART_SAMPLES]
	return clampf(before.angle_to(after) * 0.245, -0.21, 0.21)


func kart_scale() -> float:
	return 1.2 if rooftop else 1.0


func _track_vectors() -> void:
	track_tangents.clear()
	track_rights.clear()
	var n := track_points.size()
	track_metres.clear()
	track_length = 0.0
	for i in n:
		track_metres.append(track_length)
		track_length += track_points[i].distance_to(track_points[(i + 1) % n])
		var prev := track_points[posmod(i - 1, n)]
		var next := track_points[posmod(i + 1, n)]
		var tang := (next - prev).normalized()
		track_tangents.append(tang)
		# In XZ plane (x right, -z forward), right of tangent (tx, tz) is (-tz, tx).
		track_rights.append(Vector2(-tang.y, tang.x))


func kart_forward() -> Vector2:
	return Vector2(-sin(kart_yaw), -cos(kart_yaw))


func kart_gate_pos(index: int) -> Vector2:
	var sample := KART_GATE_SAMPLES[clampi(index, 0, KART_GATE_SAMPLES.size() - 1)]
	return track_points[sample]


func kart_gate_forward(index: int) -> Vector2:
	var sample := KART_GATE_SAMPLES[clampi(index, 0, KART_GATE_SAMPLES.size() - 1)]
	return track_tangents[sample]


func race_status() -> String:
	var place := 0
	for metres in rival_metres:
		if metres > kart_progress:
			place += 1
	var boost := "ACTIVE" if kart_boost_left > 0.0 else "%d%%" % roundi(100.0 * kart_boost_meter)
	return "%s / 4   ·   LAP %d/%d   ·   BOOST %s" % [
		["1st", "2nd", "3rd", "4th"][place], kart_lap, KART_LAPS, boost]


func _locate_kart() -> void:
	# Interpolate between smooth normal-plane cross-sections so neither velocity
	# nor the contact normal steps across vertices (including the lap seam).
	var n := track_points.size()
	for offset in [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6]:
		var i := posmod(kart_seg + int(offset), n)
		var j := (i + 1) % n
		var a := (kart_pos - track_points[i]).dot(track_tangents[i])
		var b := (kart_pos - track_points[j]).dot(track_tangents[j])
		if a < 0.0 or b > 0.0:
			continue
		var denom := a - b
		var t := a / denom if denom > 0.000001 else 0.0
		kart_seg = i if t < 0.5 else j
		_kart_metres = lerpf(track_metres[i], track_length if j == 0 else track_metres[j], t)
		_kart_tangent = track_tangents[i].lerp(track_tangents[j], t).normalized()
		_kart_center = track_points[i].lerp(track_points[j], t)
		_kart_lateral = _kart_tangent.cross(kart_pos - _kart_center)
		return
	# Fallback scan if ever displaced past the local window.
	var best_d2 := INF
	var best_i := kart_seg
	var best_t := 0.0
	var best_q := track_points[kart_seg]
	for i in n:
		var j := (i + 1) % n
		var pi := track_points[i]
		var seg := track_points[j] - pi
		var len_sq := seg.length_squared()
		var t := clampf((kart_pos - pi).dot(seg) / len_sq, 0.0, 1.0) if len_sq > 0.000001 else 0.0
		var q := pi + seg * t
		var d2 := kart_pos.distance_squared_to(q)
		if d2 < best_d2:
			best_d2 = d2
			best_i = i
			best_t = t
			best_q = q
	var next_i := (best_i + 1) % n
	kart_seg = best_i if best_t < 0.5 else next_i
	_kart_metres = lerpf(track_metres[best_i], track_length if next_i == 0 else track_metres[next_i], best_t)
	_kart_tangent = track_tangents[best_i].lerp(track_tangents[next_i], best_t).normalized()
	_kart_center = best_q
	_kart_lateral = _kart_tangent.cross(kart_pos - best_q)


func _drive_kart(dt: float, input: float) -> void:
	var limit := KART_HALF_WIDTH - KART_RADIUS * kart_scale() - KART_SKIN
	var steer_dir := -1.0 if kart_speed < -0.5 else 1.0
	var authority := clampf(absf(kart_speed) / 5.2, 0.28, 1.0)
	var turn_rate := 1.95 if _slow else 2.25
	# Keep forward-sliding orientation on steep impacts (up to ~110 deg off tangent)
	# so crashing hard into a barrier never flips the kart 180 degrees backwards.
	var fwd_dot := kart_forward().dot(_kart_tangent)
	var facing := -1.0 if (kart_speed < -0.5 or fwd_dot < -0.35) else 1.0
	var pressing := _rail_side != 0.0 and input * _rail_side * facing > 0.0
	kart_steer = lerpf(kart_steer, 0.0 if pressing else input, 1.0 - exp(-dt * 12.0))
	if _rail_side != 0.0 and kart_steer * _rail_side * facing > 0.0:
		kart_steer = 0.0
	kart_yaw -= kart_steer * steer_dir * authority * turn_rate * dt

	var tangent := _kart_tangent
	var velocity := kart_forward() * kart_speed
	var sliding := _rail_side != 0.0 and (pressing or _rail_side * tangent.cross(velocity) >= 0.0)
	if sliding:
		velocity = tangent * (kart_speed * facing)
	kart_pos += velocity * dt
	_locate_kart()
	if not sliding and absf(_kart_lateral) < limit:
		_rail_side = 0.0
		return

	var side := _rail_side if sliding else (1.0 if _kart_lateral >= 0.0 else -1.0)
	var right := Vector2(-_kart_tangent.y, _kart_tangent.x)
	kart_pos += right * (side * limit - _kart_lateral)
	_kart_lateral = side * limit
	if _rail_side != side:
		# Discard outward component once while preserving healthy forward slide momentum.
		var tang_v := velocity.dot(_kart_tangent) * facing
		if kart_speed > 0.0 and facing > 0.0:
			kart_speed = maxf(tang_v, kart_speed * 0.58)
		else:
			kart_speed = tang_v
		kart_wall_hit = clampf(absf(velocity.dot(right)) / 6.0, 0.0, 1.0)
	else:
		# Track barrier curvature directly so steady wall sliding has zero lag or oscillation.
		kart_yaw -= tangent.angle_to(_kart_tangent)
	_rail_side = side
	var along := _kart_tangent * facing
	var tang_yaw := atan2(-along.x, -along.y)
	# Monotonically align the nose toward the wall tangent without overshooting or bouncing.
	var err := angle_difference(tang_yaw, kart_yaw)
	if err * side * facing < 0.0:
		# Nose points into the wall: smoothly pull it parallel to the barrier.
		kart_yaw = lerp_angle(kart_yaw, tang_yaw, 1.0 - exp(-dt * 13.5))
	elif pressing:
		# Holding steer into the rail keeps the nose flush along the barrier.
		kart_yaw = lerp_angle(kart_yaw, tang_yaw, 1.0 - exp(-dt * 13.5))


func _race_pack(dt: float, cruise: float) -> void:
	# Unwrap the start seam using the current checkpoint, also when reversing.
	var along := _kart_metres
	if score == 0 and along > track_length * 0.5:
		along -= track_length
	elif score == KART_GATE_SAMPLES.size() - 1 and along < track_length * 0.5:
		along += track_length
	kart_progress = (kart_lap - 1) * track_length + along
	var total_race := track_length * float(KART_LAPS)
	for i in rival_metres.size():
		var rm := rival_metres[i]
		var progress := clampf(rm / maxf(1.0, total_race), 0.0, 1.0)
		var desired_offset := (i - 1) * 11.5 + 7.5 * sin(age * (0.44 + 0.14 * i) + i * 2.1)
		var gap := (kart_progress + desired_offset) - rm
		var effort: float
		var burst_sig: float
		var dip_sig: float
		match i:
			0: # Fast starter with straightaway nitro bursts and occasional chicane check-ups.
				effort = 1.02 + 0.16 * (1.0 - smoothstep(0.10, 0.40, progress))
				effort += 0.10 * sin(age * 1.18 + 0.5)
				burst_sig = sin(rm * 0.032 + 0.4)
				dip_sig = sin(age * 0.58 + 2.1) * cos(rm * 0.025)
			1: # Chicane specialist with rhythmic pace changes.
				effort = 1.05 + 0.12 * sin(rm * 0.045 + 1.4) + 0.09 * sin(age * 0.85)
				burst_sig = sin(rm * 0.029 + 2.2)
				dip_sig = cos(age * 0.51 + 1.0) * sin(rm * 0.028)
			_: # Late-lap charger that rallies through laps 2 and 3.
				effort = 0.99 + 0.18 * smoothstep(0.32, 0.85, progress)
				effort += 0.11 * sin(age * 0.96 + 2.5)
				burst_sig = sin(rm * 0.035 + 4.0)
				dip_sig = sin(age * 0.47 + 3.6) * sin(rm * 0.022)
		var boosting := burst_sig > 0.85
		var mistake := (not boosting) and dip_sig > 0.78 and progress > 0.05 and progress < 0.95
		rival_boost[i] = move_toward(rival_boost[i], 1.0 if boosting else 0.0, dt * 4.5)
		effort += 0.18 * rival_boost[i] - (0.20 if mistake else 0.0)
		# Mild rubber-banding with distinct per-rival deadbands so rivals spread out
		# across the field, overtake each other, and battle the player instead of clumping.
		var tow := 0.0
		if gap > 18.0:
			tow = clampf((gap - 18.0) * 0.12, 0.0, 4.4)
		elif gap < -18.0:
			tow = clampf((gap + 18.0) * 0.09, -2.8, 0.0)
		var raw_gap := kart_progress - rm
		var late_ease := 1.0 - 0.10 * smoothstep(0.82, 0.98, progress) * float(raw_gap < 0.0)
		var pace := maxf(cruise * 0.65, cruise * effort * late_ease + tow)
		rival_speed[i] = move_toward(rival_speed[i], pace, dt * (17.0 + i * 2.0))
		rival_metres[i] += rival_speed[i] * dt


func trigger_kart_boost() -> void:
	if site != Site.KART or won or failed:
		return
	started = true
	if kart_boost_meter >= 0.45 and kart_boost_left <= 0.05:
		kart_boost_meter = maxf(0.0, kart_boost_meter - 0.55)
		kart_boost_left = 0.85
		_pulse()
		_tell(race_status(), INF)


# Height and inclination of the same curved wedge used by the track mesh.
# The short downslope lets a stopped or reversing kart roll off either side.
static func ramp_profile(distance: float) -> Vector2:
	if distance <= 0.0:
		var t := clampf(1.0 + distance / RAMP_LENGTH, 0.0, 1.0)
		return Vector2(RAMP_HEIGHT * t*t, atan(2.0 * RAMP_HEIGHT * t / RAMP_LENGTH))
	var u := clampf(distance / RAMP_BACK, 0.0, 1.0)
	return Vector2(RAMP_HEIGHT * (1.0 - smoothstep(0.0, 1.0, u)),
			-atan(6.0 * RAMP_HEIGHT * u * (1.0 - u) / RAMP_BACK))


static func flight_pitch(height: float, vz: float) -> float:
	return clampf(vz * 0.045, -0.19, 0.32) * smoothstep(0.0, 0.75, height)


func rival_jump(metres: float) -> Vector2:
	# Parameterize by distance so passing rivals always clear the hurdle,
	# even if their pace changes in mid-air.
	for sample in KART_JUMPS:
		var distance := metres - track_metres[sample]
		if distance < -RAMP_LENGTH or distance > 20.0:
			continue
		if distance <= 0.0:
			return ramp_profile(distance)
		var time := distance / 21.0
		var height := maxf(0.0, RAMP_HEIGHT + time * (7.2 - 0.5 * KART_GRAVITY * time))
		return Vector2(height, flight_pitch(height, 7.2 - KART_GRAVITY * time))
	return Vector2.ZERO


func _jump_step(dt: float, previous: float) -> void:
	var surface := Vector2.ZERO
	for sample in KART_JUMPS:
		var distance := _kart_metres - track_metres[sample]
		if distance < -RAMP_LENGTH or distance > HURDLE_DISTANCE + 1.0:
			continue
		surface = ramp_profile(distance)
		var before := previous - track_metres[sample]
		if not kart_flying and before < 0.0 and distance >= 0.0 and kart_speed >= 9.0:
			kart_flying = true
			kart_air = RAMP_HEIGHT
			kart_vz = clampf(kart_speed * 0.36, 6.4, 8.6)
			_pulse()
		if before < HURDLE_DISTANCE and distance >= HURDLE_DISTANCE and kart_air < HURDLE_HEIGHT:
			kart_speed *= 0.86
			kart_wall_hit = maxf(kart_wall_hit, 0.45)
		break
	if kart_flying:
		kart_air += (kart_vz - 0.5 * KART_GRAVITY * dt) * dt
		kart_vz -= KART_GRAVITY * dt
		kart_pitch = flight_pitch(kart_air, kart_vz)
		if kart_air > surface.x:
			return
		kart_flying = false
		kart_vz = 0.0
		kart_landing = 1.0
		kart_boost_meter = minf(1.0, kart_boost_meter + 0.25)
		kart_boost_left = maxf(kart_boost_left, 0.38)
		_pulse()
	kart_air = surface.x
	kart_pitch = surface.y * kart_forward().dot(_kart_tangent)


func _advance_kart(delta: float, axis: Vector2) -> void:
	kart_wall_hit = maxf(0.0, kart_wall_hit - delta * 3.0)
	kart_landing = maxf(0.0, kart_landing - delta * 4.8)
	kart_recovery_glow = maxf(0.0, kart_recovery_glow - delta * 2.4)
	for i in kart_pad_glow.size():
		kart_pad_glow[i] = maxf(0.0, kart_pad_glow[i] - delta * 2.0)
	kart_surge = lerpf(kart_surge, float(kart_boost_left > 0.0 and not won and not failed), 1.0 - exp(-delta * 8.5))
	if won or failed:
		kart_speed = lerpf(kart_speed, 0.0, 1.0 - exp(-delta * 4.5))
		return
	if not axis.is_zero_approx():
		started = true
	if not started:
		return
	var steps := maxi(1, ceili(delta / KART_STEP))
	var dt := delta / float(steps)
	var max_cruise := 15.8 if _slow else 18.8
	var max_boost := 20.8 if _slow else 24.4
	for _s in steps:
		kart_time_left = maxf(0.0, kart_time_left - dt)
		if kart_time_left <= 0.0:
			failed = true
			kart_boost_left = 0.0
			_tell("Time expired   ·   Press R to retry", 3.0)
			return
		if kart_boost_left > 0.0:
			kart_boost_left = maxf(0.0, kart_boost_left - dt)
		else:
			var charge_rate := 0.22 if kart_speed > 5.0 else 0.08
			kart_boost_meter = minf(1.0, kart_boost_meter + dt * charge_rate)
		var target_top := lerpf(max_cruise, max_boost, kart_surge)
		if axis.y > 0.05:
			var accel := 25.0 if kart_boost_left > 0.0 else 17.5
			kart_speed = move_toward(kart_speed, target_top, accel * axis.y * dt)
		elif axis.y < -0.05:
			var brake := 26.0 if kart_speed > 0.0 else 10.0
			kart_speed = maxf(-6.0, kart_speed + brake * axis.y * dt)
		else:
			if kart_boost_left > 0.0:
				kart_speed = move_toward(kart_speed, target_top, 14.0 * dt)
			else:
				kart_speed = move_toward(kart_speed, 0.0, 7.5 * dt)
		var previous := _kart_metres
		_drive_kart(dt, axis.x)
		# Quick automatic recovery if somehow turned backwards or stalled while holding throttle.
		var fwd_vel := kart_forward().dot(_kart_tangent) * kart_speed
		if axis.y > 0.2 and fwd_vel < 0.8:
			_kart_stuck_time += dt
			if _kart_stuck_time >= 1.15:
				var tang_yaw := atan2(-_kart_tangent.x, -_kart_tangent.y)
				kart_pos = _kart_center + Vector2(-_kart_tangent.y, _kart_tangent.x) * (_kart_lateral * 0.35)
				kart_yaw = tang_yaw
				kart_speed = maxf(kart_speed, 7.5)
				_rail_side = 0.0
				_kart_stuck_time = 0.0
				kart_recovery_glow = 1.0
				_locate_kart()
		else:
			_kart_stuck_time = 0.0
		for b in KART_BOOST_SAMPLES.size():
			var pad_start := track_metres[KART_BOOST_SAMPLES[b]] - 2.0
			if previous < pad_start and _kart_metres >= pad_start and absf(_kart_lateral) < 2.25:
				kart_pad_glow[b] = 1.0
				kart_boost_left = maxf(kart_boost_left, 0.85)
				_pulse()
		_jump_step(dt, previous)
		_race_pack(dt, max_cruise)
		# Active checkpoint gate capture (strictly sequential).
		var gate_idx := score
		var gpos := kart_gate_pos(gate_idx)
		var gfwd := kart_gate_forward(gate_idx)
		var dist := kart_pos.distance_to(gpos)
		var ahead := (kart_pos - gpos).dot(gfwd)
		if dist <= KART_HALF_WIDTH + 0.85 and ahead >= 0.0 and kart_forward().dot(gfwd) * kart_speed > 0.0:
			score += 1
			kart_boost_meter = minf(1.0, kart_boost_meter + 0.18)
			_pulse()
			if score == KART_GATE_SAMPLES.size():
				if kart_lap == KART_LAPS:
					won = true
					kart_boost_left = 0.0
					_tell("Finish   ·   " + race_status(), 2.5)
					return
				kart_lap += 1
				score = 0
	_tell(race_status(), INF)


# ==============================================================================
# Site 2: Playable Physical Pinball Table
# ==============================================================================

func _build_table() -> void:
	pin_walls.clear()
	# Elliptical top dome connecting (+3.96, -2.40) smoothly over top to (-3.10, -2.40).
	var dome_center := Vector2(0.43, -2.40)
	var dome_rx := 3.53
	var dome_ry := 3.20
	var dome_segs := 18
	for i in dome_segs:
		var a0 := PI * float(i) / float(dome_segs)
		var a1 := PI * float(i + 1) / float(dome_segs)
		var p0 := dome_center + Vector2(cos(a0) * dome_rx, -sin(a0) * dome_ry)
		var p1 := dome_center + Vector2(cos(a1) * dome_rx, -sin(a1) * dome_ry)
		pin_walls.append([p0, p1, 0.78, 0.0])
	# Outer left main wall, outer right shooter wall, shooter floor.
	pin_walls.append([Vector2(-3.10, -2.40), Vector2(-3.10, 2.55), 0.76, 0.0])
	pin_walls.append([Vector2(3.96, -2.40), Vector2(3.96, 5.15), 0.70, 0.0])
	pin_walls.append([Vector2(3.26, 5.15), Vector2(3.96, 5.15), 0.30, 0.0])
	# Shooter divider wall (left playfield face, right shooter face, top cap).
	pin_walls.append([Vector2(3.10, -2.35), Vector2(3.10, 2.55), 0.76, 0.0])
	pin_walls.append([Vector2(3.26, -2.35), Vector2(3.26, 5.15), 0.70, 0.0])
	pin_walls.append([Vector2(3.10, -2.35), Vector2(3.26, -2.35), 0.76, 0.0])
	# Lower inlane funnels feeding straight onto flipper pivots.
	pin_walls.append([Vector2(-3.10, 2.55), LEFT_PIVOT, 0.55, 0.0])
	pin_walls.append([Vector2(3.10, 2.55), RIGHT_PIVOT, 0.55, 0.0])
	# Apron drain channel walls below pivots.
	pin_walls.append([LEFT_PIVOT, Vector2(LEFT_PIVOT.x, 5.85), 0.45, 0.0])
	pin_walls.append([RIGHT_PIVOT, Vector2(RIGHT_PIVOT.x, 5.85), 0.45, 0.0])
	# Left & Right slingshot rubber bumpers (kick face has extra bounce + min speed).
	pin_walls.append([Vector2(-2.48, 1.50), Vector2(-1.75, 2.78), 1.15, 7.2]) # index: left kick
	pin_walls.append([Vector2(-2.48, 1.50), Vector2(-2.48, 2.48), 0.72, 0.0])
	pin_walls.append([Vector2(-2.48, 2.48), Vector2(-1.75, 2.78), 0.72, 0.0])
	pin_walls.append([Vector2(2.48, 1.50), Vector2(1.75, 2.78), 1.15, 7.2]) # index: right kick
	pin_walls.append([Vector2(2.48, 1.50), Vector2(2.48, 2.48), 0.72, 0.0])
	pin_walls.append([Vector2(2.48, 2.48), Vector2(1.75, 2.78), 0.72, 0.0])


func _load_pinball() -> void:
	ball_pos = SHOOTER_SPAWN
	ball_vel = Vector2.ZERO
	ball_in_shooter = true
	plunger_charge = 0.0
	plunger_charging = false
	stall_time = 0.0
	ball_trail.clear()


func pinball_stars_count() -> int:
	var total := 0
	for i in 5:
		total += stars_lit[i]
	return total


func pinball_cup_open() -> bool:
	return pinball_stars_count() >= 5


func plunger_press() -> void:
	if site != Site.PINBALL or won or failed:
		return
	if ball_in_shooter:
		started = true
		plunger_charging = true
		plunger_charge = maxf(plunger_charge, 0.25)


func plunger_release() -> void:
	if site != Site.PINBALL or won or failed:
		plunger_charging = false
		return
	if ball_in_shooter and plunger_charging:
		var strength := clampf(plunger_charge, 0.55, 1.0)
		var launch_min := 14.4 if _slow else 16.0
		var launch_max := 17.2 if _slow else 19.2
		var speed := lerpf(launch_min, launch_max, strength)
		ball_vel = Vector2(-0.18, -speed)
		plunger_charging = false
		plunger_charge = 0.0
		started = true
		_pulse()
		_tell("Ball launched!", 0.85)


func nudge_table() -> void:
	if site != Site.PINBALL or won or failed or ball_in_shooter:
		return
	if nudge_cooldown > 0.0:
		return
	nudge_cooldown = 1.2
	var side := -1.1 if ball_pos.x > 0.0 else 1.1
	ball_vel += Vector2(side, -2.4)
	_tell("Table nudge", 0.65)


func _light_star(index: int, label: String) -> void:
	if index < 0 or index >= 5:
		return
	if stars_lit[index] == 0:
		stars_lit[index] = 1
		score = pinball_stars_count()
		_pulse()
		if pinball_cup_open():
			cup_glow = 1.0
			_tell("All 5 stars lit!   ·   Sink the Golden Star Cup!", 2.2)
		else:
			_tell("%s star lit   ·   %d / 5" % [label, score], 1.1)


func _collide_segment(a: Vector2, b: Vector2, restitution: float, min_kick: float) -> bool:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.000001:
		return false
	var t := clampf((ball_pos - a).dot(ab) / len_sq, 0.0, 1.0)
	var q := a + ab * t
	var diff := ball_pos - q
	var d2 := diff.length_squared()
	if d2 >= BALL_R * BALL_R:
		return false
	var d := sqrt(maxf(d2, 0.00000001))
	var n := diff / d
	ball_pos = q + n * BALL_R
	var vn := ball_vel.dot(n)
	if vn < 0.0:
		ball_vel -= (1.0 + restitution) * vn * n
		if min_kick > 0.0 and ball_vel.dot(n) < min_kick:
			ball_vel += n * (min_kick - ball_vel.dot(n))
	return true


func _collide_circle(center: Vector2, radius: float, restitution: float, min_kick: float) -> bool:
	var diff := ball_pos - center
	var min_d := BALL_R + radius
	var d2 := diff.length_squared()
	if d2 >= min_d * min_d:
		return false
	var d := sqrt(maxf(d2, 0.00000001))
	var n := diff / d
	ball_pos = center + n * min_d
	var vn := ball_vel.dot(n)
	if vn < 0.0:
		ball_vel -= (1.0 + restitution) * vn * n
	if min_kick > 0.0:
		var out_v := ball_vel.dot(n)
		if out_v < min_kick:
			ball_vel += n * (min_kick - out_v)
	return true


func _collide_flipper(pivot: Vector2, angle: float, omega: float) -> void:
	var tip := pivot + Vector2(cos(angle), sin(angle)) * FLIPPER_LEN
	var seg := tip - pivot
	var t := clampf((ball_pos - pivot).dot(seg) / seg.length_squared(), 0.0, 1.0)
	var q := pivot + seg * t
	var diff := ball_pos - q
	var min_d := BALL_R + FLIPPER_R
	var d2 := diff.length_squared()
	if d2 >= min_d * min_d:
		return
	var d := sqrt(maxf(d2, 0.00000001))
	var n := diff / d
	ball_pos = q + n * min_d
	var r := q - pivot
	var v_surf := Vector2(-omega * r.y, omega * r.x)
	var v_rel := ball_vel - v_surf
	var vn := v_rel.dot(n)
	if vn < 0.0:
		var active := absf(omega) > 1.5
		var e := 0.84 if active else 0.42
		ball_vel -= (1.0 + e) * vn * n
		if active and n.y < -0.15:
			ball_vel += n * (2.6 * clampf(t, 0.25, 1.0))


func _advance_pinball(delta: float, axis: Vector2) -> void:
	nudge_cooldown = maxf(0.0, nudge_cooldown - delta)
	for i in 3:
		bumper_bounce[i] = maxf(0.0, bumper_bounce[i] - delta * 3.8)
	for i in 2:
		target_bounce[i] = maxf(0.0, target_bounce[i] - delta * 3.6)
		slingshot_glow[i] = maxf(0.0, slingshot_glow[i] - delta * 3.4)
	if pinball_cup_open():
		cup_glow = lerpf(cup_glow, 1.0, 1.0 - exp(-delta * 3.5))
	else:
		cup_glow = maxf(0.0, cup_glow - delta * 2.5)
	if won or failed:
		return
	if ball_in_shooter and plunger_charging:
		plunger_charge = minf(1.0, plunger_charge + delta * 1.15)
	var left_pressed := axis.x > 0.5
	var right_pressed := axis.y > 0.5
	var gravity := 7.6 if _slow else 9.2
	var steps := maxi(1, ceili(delta / PIN_STEP))
	var dt := delta / float(steps)
	var drag := exp(-0.08 * dt)
	for _s in steps:
		# Articulated flippers with deterministic angular velocity.
		var prev_l := flipper_left
		var prev_r := flipper_right
		var l_target := LEFT_UP if left_pressed else LEFT_REST
		var r_target := RIGHT_UP if right_pressed else RIGHT_REST
		var l_rate := 21.0 if left_pressed else 12.5
		var r_rate := 21.0 if right_pressed else 12.5
		flipper_left = move_toward(flipper_left, l_target, l_rate * dt)
		flipper_right = move_toward(flipper_right, r_target, r_rate * dt)
		flipper_left_omega = (flipper_left - prev_l) / dt
		flipper_right_omega = (flipper_right - prev_r) / dt
		if ball_in_shooter and ball_vel.is_zero_approx():
			ball_pos = SHOOTER_SPAWN + Vector2(0.0, plunger_charge * 0.45)
			continue
		ball_vel.y += gravity * dt
		ball_vel *= drag
		var speed := ball_vel.length()
		if speed > 20.0:
			ball_vel *= 20.0 / speed
		ball_pos += ball_vel * dt
		# Detect exit from shooter alley into upper playfield, or settle back on plunger.
		if ball_in_shooter:
			if ball_pos.y < -2.60 or ball_pos.x < 3.00:
				ball_in_shooter = false
			elif ball_pos.y > 4.25 and ball_vel.length_squared() < 0.12:
				ball_pos = SHOOTER_SPAWN
				ball_vel = Vector2.ZERO
				continue
		# Static walls and slingshots.
		for w_idx in pin_walls.size():
			var w: Array = pin_walls[w_idx]
			if _collide_segment(w[0], w[1], float(w[2]), float(w[3])):
				if float(w[3]) > 0.0:
					var s_idx := 0 if (w[0] as Vector2).x < 0.0 else 1
					slingshot_glow[s_idx] = 1.0
					_pulse()
		# One-way shooter gate closes once ball enters playfield.
		if not ball_in_shooter:
			_collide_segment(Vector2(3.16, -2.35), Vector2(3.96, -2.55), 0.75, 0.0)
		# Pop bumpers (Stars 2, 3, 4).
		for i in 3:
			if _collide_circle(BUMPER_POS[i], BUMPER_R, 1.05, 8.2 if _slow else 9.0):
				bumper_bounce[i] = 1.0
				_light_star(i + 2, ["Cyan", "Magenta", "Gold"][i])
		# Side standup star targets (Stars 0, 1).
		for i in 2:
			if _collide_circle(TARGET_POS[i], TARGET_R, 0.96, 7.0 if _slow else 7.8):
				target_bounce[i] = 1.0
				_light_star(i, "Left" if i == 0 else "Right")
		# Golden Star Finish Cup at crown.
		if pinball_cup_open():
			if ball_pos.distance_to(CUP_POS) <= CUP_OPEN_R:
				ball_pos = CUP_POS
				ball_vel = Vector2.ZERO
				won = true
				score = 6
				cup_glow = 1.0
				_tell("Golden Star captured!", 2.5)
				return
		else:
			if _collide_circle(CUP_POS, CUP_SEAL_R, 0.90, 6.2):
				cup_glow = 0.65
				_tell("Light all 5 stars to open the cup", 1.2)
		# Flipper collisions.
		_collide_flipper(LEFT_PIVOT, flipper_left, flipper_left_omega)
		_collide_flipper(RIGHT_PIVOT, flipper_right, flipper_right_omega)
		# Anti-stall safeguard (never freeze on a flat vertex when not cradled).
		if not ball_in_shooter and not left_pressed and not right_pressed and ball_vel.length_squared() < 0.04:
			stall_time += dt
			if stall_time > 1.1:
				ball_vel += Vector2(0.45 if ball_pos.x < 0.0 else -0.45, 1.8)
				stall_time = 0.0
		else:
			stall_time = 0.0
		# Drain check.
		if ball_pos.y > 5.55:
			misses += 1
			balls_left -= 1
			if balls_left <= 0:
				failed = true
				ball_vel = Vector2.ZERO
				_tell("All 3 balls drained   ·   Press R to retry", 3.0)
				return
			_load_pinball()
			_tell("Ball %d of 3   ·   Launch with Space" % (4 - balls_left), 1.6)
			return
	if not ball_in_shooter:
		ball_trail.push_front(ball_pos)
		if ball_trail.size() > 14:
			ball_trail.pop_back()


# ==============================================================================
# Unified advance tick
# ==============================================================================

func advance(delta: float, axis: Vector2) -> void:
	# The host flushes input wins before the next physics step.
	if delta<=0.0:
		return
	var dt := clampf(delta, 0.0, 0.1)
	age += dt
	feedback_left = maxf(0.0, feedback_left - dt)
	match site:
		Site.DRUMS:
			_advance_drums(dt)
		Site.KART:
			_advance_kart(dt, axis)
		Site.PINBALL:
			_advance_pinball(dt, axis)
