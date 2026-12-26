extends RefCounted
## Pure deterministic simulation for the three Midnight Circuit (Neon Arena)
## minigames. Independent of scene tree, saves, audio, and room globals.
##   0: Stage Drums   - 3-phrase drum pattern driving the concert light show
##   1: Rooftop Circuit - two laps against five rivals (kart_race.gd)
##   2: Star Pinball  - physical tilted table with flippers and Golden Star cup

const Race = preload("res://game/scale/activities/neon/kart_race.gd")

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

# -- Site 1 state: Rooftop Circuit. The race has a file of its own. -----------
var race: Race
var slide_held := false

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
		race = Race.new(reduced, randi())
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
			slide_held = false
			race.restart()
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
		_tell("Wrong drum   ·   Watch phrase %d again" % (drum_round + 1), 1.4)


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
# Site 1: Rooftop Circuit
# ==============================================================================

func trigger_kart_boost() -> void:
	if site == Site.KART and not won and race.fire():
		_pulse()


func _advance_kart(delta: float, axis: Vector2) -> void:
	race.drive(axis.x, axis.y, slide_held)
	race.advance(delta)
	started = race.phase != Race.Phase.GRID
	score = Race.LAPS if race.phase == Race.Phase.DONE else race.lap() - 1
	if race.phase == Race.Phase.DONE and not won:
		won = true
		_tell("You finish %s" % place_name(race.place), 4.0)


static func place_name(place: int) -> String:
	return ["1st", "2nd", "3rd"][place - 1] if place <= 3 else "%dth" % place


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
