extends RefCounted
## One visit to an instrument. No room, input device or campaign dependencies.
enum Lab { ICE, ECLIPSE, TWINS }
const NAMES := ["Crystal Breaker", "Corona Snap", "Comet Surf"]
const STEP := 1.0 / 120.0

# Keep the five tutorial lanes and thresholds visible to the shared scope.
const LANES := [-1, 1, 0, -1, 1]
const COMPLETION_GATES := 5
const LANE_WIDTH := 2.6
const ICE_TOP := 1.4
const ICE_BOTTOM := -0.64
const ECLIPSE_LOCKS := 3
const EXPOSURE := 1.0
const ALIGN := 0.22
const LOCK_ANGLES := [Vector2(0.54, -0.62), Vector2(2.65, -2.72), Vector2(-0.5, 2.75)]
const MOON_START := Vector2(-0.84, 0.09)
const STARS := [Vector2(-1.72, 0.85), Vector2(1.68, -0.8)]
const RADII := [0.86, 0.71]
const LAUNCH := Vector2(-5.1, -1.68)
const GATE_RADIUS := 0.62
const FLIGHT_LIMIT := 2.88
const FORWARD := 2.55
const LIFT := 3.45

var site: int
var won := false
var started := false
var score := 0
var misses := 0
var feedback := ""
var feedback_left := 0.0
var age := 0.0
var _slow: bool

# Crystal Breaker. Fire follows the sight immediately, even mid-bank.
var lane := 0
var ship_x := 0.0
var bank := 0.0
var ice_y := ICE_TOP
var ice_recover := 0.0
var shot_at := Vector2.ZERO
var shot_from := Vector2.ZERO
var shot_hit := false
var shot_left := 0.0
var streak := 0
var distance := 0.0
var speed := 0.0
var surge := 0.0
var boost_left := 0.0
var peak_speed := 0.0
var crashed := false
var shields := 3
var best_gates := 0
var best_speed := 0.0
var _core := 0
var _wave := 0
var _rng := RandomNumberGenerator.new()

# Corona Snap. Each pair latches outside-in, then winds a fresh pair.
var sun := Vector2.ZERO
var moon := MOON_START
var exposure := 0.0
var ring_angles := Vector2.ZERO
var active_ring := 0
var lock_pulse := 0.0
var lock_count := 0
var last_lock := 0
var _shutter := 0.0
var _pair_complete := false
var _errors := 0
var _reverse := false

# Comet Surf. All coordinates are in the common star plane at z = -11.
var degrees := 0.0
var trajectory := PackedVector2Array([LAUNCH])
var flight := -1.0
var hit := false
var comet := LAUNCH
var target := Vector2(5.1, 1.68)
var thrust := false
var velocity := Vector2(FORWARD, 0.9)
var retry_left := 0.0
var _carry := 0.0
var _forecast := PackedVector2Array()
var _forecast_at := Vector2.INF
var _forecast_up := false

func _init(index: int, reduced: bool, replay := false) -> void:
	site = index
	_slow = reduced
	if site == Lab.ICE:
		# Learn a short opening pattern. Replays go straight to fresh waves.
		_rng.randomize()
		if replay:
			_wave = LANES.size()
		_next_core()
	elif site == Lab.ECLIPSE:
		_reverse = replay
		_wind()

func _tell(message: String, duration := 0.9) -> void:
	feedback = message
	feedback_left = duration

func controls_prompt(pointer_aim := true) -> String:
	match site:
		Lab.ICE:
			return ("Mouse / " if pointer_aim else "") + "A D  Aim   ·   Click / Space  Fire"
		Lab.ECLIPSE:
			return "Click / Space  Snap"
	return "Click / Space  Hold to rise"

func steer(direction: int) -> void:
	if site == Lab.ICE and not crashed:
		lane = clampi(lane + direction, -1, 1)

func point_at(point: Vector2) -> void:
	if site == Lab.ICE and not crashed:
		lane = clampi(roundi(point.x / LANE_WIDTH), -1, 1)

func launch() -> void:
	if crashed or (won and site != Lab.ICE):
		return
	started = true
	match site:
		Lab.ICE:
			if ice_recover <= 0.0:
				_shoot()
		Lab.ECLIPSE:
			if _shutter <= 0.0:
				_snap()
		Lab.TWINS:
			# A fresh press skips the impact pause. Holding through a crash
			# never starts another flight on its own.
			if retry_left > 0.0:
				_reset_comet()
			if flight < 0.0:
				flight = 0.0
				feedback_left = 0.0
			thrust = true

func advance(delta: float) -> void:
	feedback_left = maxf(0.0, feedback_left - delta)
	if crashed:
		return
	age += delta
	match site:
		Lab.ICE: _belt(delta)
		Lab.ECLIPSE: _sweep(delta)
		Lab.TWINS: _surf(delta)

func next_lane() -> int:
	return _core

func boost_percent() -> int:
	return clampi(10 + (score - COMPLETION_GATES) * 2, 10, 45)

func _next_core() -> void:
	if _wave < LANES.size():
		_core = LANES[_wave]
	else:
		# Switch lanes on every wave. Camping on one crystal never works.
		_core = posmod(_core + 1 + _rng.randi_range(1, 2), 3) - 1
	_wave += 1
	ice_y = ICE_TOP

func _shoot() -> void:
	shot_from = Vector2(ship_x, -1.28)
	shot_at = Vector2(lane * LANE_WIDTH, ice_y)
	shot_left = 1.0
	shot_hit = lane == _core
	if not shot_hit:
		_break_chain("Armored crystal")
		return
	score += 1
	streak += 1
	boost_left = 0.24
	ice_recover = 0.36
	if score == COMPLETION_GATES:
		won = true
		streak = 0
		_tell("Five shattered   ·   Keep firing for a bigger bonus", 1.5)
	elif won and streak % 5 == 0 and shields < 3:
		shields += 1
		_tell("Five in a row   ·   Shield restored")
	else:
		_tell("Chain ×%d" % streak if streak > 1 else "Shattered", 0.48)

func _break_chain(reason: String) -> void:
	misses += 1
	streak = 0
	ice_recover = 0.48
	if won:
		shields -= 1
		crashed = shields == 0
	_tell(reason + ("   ·   Shield lost" if won else "   ·   Find the glowing core"), 0.75)

func _belt(delta: float) -> void:
	var gap := lane * LANE_WIDTH - ship_x
	ship_x += gap * (1.0 - exp(-delta * 16.0))
	shot_from.x = ship_x
	bank = lerpf(bank, clampf(-gap * 0.55, -1.0, 1.0), 1.0 - exp(-delta * 18.0))
	if not started:
		return
	shot_left = maxf(0.0, shot_left - delta / 0.32)
	boost_left = maxf(0.0, boost_left - delta)
	surge = shot_left if shot_hit else 0.0
	speed = minf(62.0, 17.0 + score * 1.8 + streak * 0.6)
	if _slow:
		speed *= 0.78
	peak_speed = maxf(peak_speed, speed)
	distance += delta * speed
	if ice_recover > 0.0:
		ice_recover = maxf(0.0, ice_recover - delta)
		if ice_recover == 0.0:
			_next_core()
		return
	ice_y = move_toward(ice_y, ICE_BOTTOM, delta * speed * (ICE_TOP - ICE_BOTTOM) / 47.0)
	if ice_y <= ICE_BOTTOM:
		_break_chain("Core escaped")

func ring_targets() -> Vector2:
	# Keep the struck jewels under the hands through the celebration.
	var pair := score - int(_pair_complete)
	return LOCK_ANGLES[ECLIPSE_LOCKS - 1 - pair if _reverse else pair]

func locked() -> bool:
	return _pair_complete

func ring_aligned(index: int) -> bool:
	return locked() or (index == 0 and active_ring == 1)

func _direction() -> float:
	return 1.0 if (score + active_ring + int(_reverse)) % 2 == 0 else -1.0

func window_angle() -> float:
	return minf(0.61, 0.45 - 0.024 * lock_count + 0.065 * _errors)

func in_window() -> bool:
	if won or _shutter > 0.0:
		return false
	var offset := angle_difference(ring_angles[active_ring], ring_targets()[active_ring])
	return absf(offset) <= window_angle()

func _wind() -> void:
	_pair_complete = false
	active_ring = 0
	ring_angles.x = ring_targets().x - _direction() * 2.18
	ring_angles.y = ring_targets().y + _direction() * 2.65

func _snap() -> void:
	var i := active_ring
	if not in_window():
		var gap := angle_difference(ring_angles[i], ring_targets()[i]) * _direction()
		_errors += 1
		misses += 1
		_tell("Too early" if gap > 0.0 else "Too late", 0.55)
		# Rewind just the unlatched hand so the retry is never a full orbit away.
		ring_angles[i] = ring_targets()[i] - _direction() * 1.85
		_shutter = 0.22
		return
	ring_angles[i] = ring_targets()[i]
	last_lock = i
	lock_count += 1
	lock_pulse = 1.0
	_errors = 0
	exposure = float(lock_count) / (ECLIPSE_LOCKS * 2)
	if i == 0:
		active_ring = 1
		_shutter = 0.15
		_tell("Outer locked   ·   Watch the inner arc", 0.76)
	else:
		_pair_complete = true
		score += 1
		_shutter = 0.55
		won = score == ECLIPSE_LOCKS
		_tell("Total eclipse" if won else "Pair %d of 3 locked" % score)

func _sweep(delta: float) -> void:
	lock_pulse = maxf(0.0, lock_pulse - delta * 2.6)
	moon = moon.move_toward(MOON_START.lerp(sun, exposure), delta * 0.75)
	if won:
		return
	if _shutter > 0.0:
		var remaining := delta - _shutter
		_shutter = maxf(0.0, _shutter - delta)
		if _shutter > 0.0:
			return
		if locked():
			_wind()
		delta = remaining
	var rate := (1.70 + 0.16 * lock_count) * (0.74 if _slow else 1.0)
	ring_angles[active_ring] = wrapf(ring_angles[active_ring] + delta * _direction() * rate, -PI, PI)

func _lift(dy: float, rising: bool, dt: float) -> float:
	return lerpf(dy, LIFT if rising else -LIFT, 1.0 - exp(-7.0 * dt))

func _contact(p: Vector2) -> bool:
	for i in 2:
		if p.distance_to(STARS[i]) < RADII[i] + 0.08:
			return true
	return false

## Project a short arc under the current thrust, using the same step as flight.
func preview() -> PackedVector2Array:
	# The stage and the scope draw the same samples on different planes.
	var rising := thrust or flight < 0.0
	if _forecast_at == comet and _forecast_up == rising:
		return _forecast
	_forecast_at = comet
	_forecast_up = rising
	_forecast.clear()
	var p := comet
	var v := velocity
	for i in 64:
		v.y = _lift(v.y, rising, STEP)
		p += v * STEP
		if i % 8 == 7:
			_forecast.append(p)
		if absf(p.y) > FLIGHT_LIMIT or _contact(p) or p.distance_to(target) <= GATE_RADIUS or p.x >= target.x:
			break
	return _forecast

func _reset_comet() -> void:
	retry_left = 0.0
	flight = -1.0
	comet = LAUNCH
	velocity = Vector2(FORWARD, 0.9)
	degrees = 0.0
	trajectory = PackedVector2Array([LAUNCH])
	_carry = 0.0
	thrust = false
	hit = false

func _surf(delta: float) -> void:
	if won or flight < 0.0:
		return
	if retry_left > 0.0:
		retry_left = maxf(0.0, retry_left - delta)
		if retry_left <= 0.0:
			_reset_comet()
		return
	_carry += delta * (0.78 if _slow else 1.0)
	while _carry >= STEP:
		_carry -= STEP
		velocity.y = _lift(velocity.y, thrust, STEP)
		degrees = rad_to_deg(velocity.angle())
		comet += velocity * STEP
		trajectory.append(comet)
		flight = trajectory.size() - 1
		hit = comet.distance_to(target) <= GATE_RADIUS
		if hit:
			score += 1
			won = score == 2
			if won:
				flight = -1.0
				_tell("Both beacons lit")
			else:
				target.y = -1.68
				_tell("Upper lit   ·   Now fly to the lower beacon", 2.4)
				retry_left = 0.42
			break
		var reason := ""
		if _contact(comet):
			reason = "Star strike   ·   Thread the gap"
		elif absf(comet.y) > FLIGHT_LIMIT:
			reason = "Too high   ·   Release sooner" if comet.y > 0 else "Too low   ·   Hold to rise"
		elif comet.x > target.x + 0.25:
			reason = "Above the beacon" if comet.y > target.y else "Below the beacon"
		if not reason.is_empty():
			misses += 1
			retry_left = 0.40
			_tell(reason, 1.9)
			break
