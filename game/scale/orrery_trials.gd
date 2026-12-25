extends RefCounted
## One attempt, independent of the room, wallet, abilities and rendering.
## All three instruments work without a mouse. Missing costs no progress.
enum Lab { ICE, ECLIPSE, TWINS }
const NAMES := ["Ice Belt", "Eclipse", "Twins"]
const LANES := [-1, 1, 0, 1, -1]
const LANE_WIDTH := 2.6
const GATE_DEPTH := 78.0
const COMPLETION_GATES := 5
const ECLIPSE_LOCKS := 3
const EXPOSURE := 1.6
const LOCK_ANGLES := [Vector2(-0.44,0.44),Vector2(0.85,-0.62),Vector2(-0.80,0.9)]
const FLARE_ANGLES := [0.0,-1.1,1.1]
const ALIGN := 0.22
const STARS := [Vector2(-1.72,0.85),Vector2(1.68,-0.8)]
const MASS := [9.6,8.9]
const RADII := [0.86,0.71]
const LAUNCH := Vector2(-5.1,-1.68)
const STEP := 1.0/120.0

var site: int
var won := false
var started := false
var score := 0
var misses := 0
var feedback := ""
var feedback_left := 0.0
var age := 0.0
var _slow: bool

# Ice Belt. Keyboard targets lanes, mouse can also carve between them.
var lane := 0
var ship_x := 0.0
var depth := GATE_DEPTH
var distance := 0.0
var speed := 0.0
var boost_meter := 1.0
var boost_left := 0.0
var surge := 0.0
var rival_distance := PackedFloat64Array([2.4, 5.4, 8.4])
var rival_speed := PackedFloat64Array([0.0, 0.0, 0.0])
var _lateral_speed := 0.0
var _throttle := 0.0
var _hold := 0.0
var _pointer := false
var _cursor := Vector2.ZERO
var peak_speed := 0.0
var crashed := false
var bank := 0.0
var scan_gate := 0
var shields := 3
var best_gates := 0
var best_speed := 0.0

# Eclipse. Positions in the near moon plane. The sun is farther away.
var sun := Vector2.ZERO
var moon := Vector2(-2.72,0.79)
var velocity := Vector2.ZERO
var exposure := 0.0
var ring_angles := Vector2.ZERO
var flare := Vector2.ZERO
var flare_live := false
var flare_hit := false
var flare_phase := 0.0
var lock_time := 0.0
var active_ring := 0
var lock_pulse := 0.0
var lock_count := 0
var last_lock := 0

# Twins. A single integrated flight path drives both preview and flight.
var degrees := 0.0
var trajectory := PackedVector2Array()
var hit := false
var flight := -1.0
var comet := LAUNCH
var target := Vector2(5.1,1.68)

func _init(index: int, reduced: bool) -> void:
	site = index
	_slow = reduced
	if site == Lab.TWINS:
		_trace()
	elif site == Lab.ECLIPSE or site == Lab.ICE:
		_tell(controls_prompt())
		feedback_left = 4.0

func _tell(text: String) -> void:
	feedback = text
	feedback_left = 1.1

func steer(direction: int) -> void:
	if (won and site != Lab.ICE) or crashed or not direction:
		return
	if site == Lab.ICE:
		started = true
		feedback_left = 0.0
		_pointer = false
		_hold = 0.0
		lane = clampi(lane+direction,-1,1)
	elif site == Lab.TWINS and flight < 0.0:
		_aim(direction*0.5)

func launch() -> void:
	if site == Lab.ICE and not crashed:
		started = true
		feedback_left = 0.0
		if boost_meter >= 0.5 and boost_left <= 0.0:
			boost_meter -= 0.5
			boost_left = 1.15
	elif site == Lab.TWINS and not won and flight < 0.0:
		flight = 0.0
		started = true
		feedback_left = 0.0

func point_at(point: Vector2) -> void:
	if crashed or (won and site != Lab.ICE):
		return
	_cursor = point
	_pointer = true
	if site == Lab.ICE:
		_cursor.x = clampf(point.x, -LANE_WIDTH, LANE_WIDTH)
		lane = roundi(_cursor.x / LANE_WIDTH)
		if absf(_cursor.x - lane * LANE_WIDTH) < 0.48:
			_cursor.x = lane * LANE_WIDTH
	elif site == Lab.ECLIPSE:
		started = true
		_cursor = point.clamp(Vector2(-3.2, -1.36), Vector2(3.2, 1.36))

func controls_prompt() -> String:
	if site == Lab.ECLIPSE:
		return "Mouse / WASD  Move moon · Scroll / Q E  Rotate ring"
	return "Mouse / A D  Steer · W S  Speed · Space  Launch / Boost"

func advance(delta: float, axis: Vector2) -> void:
	feedback_left = maxf(0.0,feedback_left-delta)
	if (won and site != Lab.ICE) or crashed:
		return
	match site:
		Lab.ICE:
			if not started and not axis.is_zero_approx():
				started = true
				feedback_left = 0.0
			_throttle = axis.y
			_hold = _hold + delta if axis.x != 0.0 else 0.0
			if _hold >= 0.24:
				_pointer = false
				lane = int(signf(axis.x))
			if started:
				var steps := maxi(1, ceili(delta / STEP))
				for i in steps:
					_fly(delta / steps)
					if crashed:
						break
		Lab.ECLIPSE:
			if not axis.is_zero_approx():
				_pointer = false
				started = true
			if started:
				_align(delta,axis.limit_length())
		Lab.TWINS:
			if flight >= 0.0:
				_orbit(delta)
			elif axis.x:
				_aim(axis.x*delta*18.0)

func next_lane() -> int:
	if scan_gate < LANES.size():
		return LANES[scan_gate]
	const SLALOM := [0,1,-1,1,0,-1,1,-1,0,1,0,-1]
	return SLALOM[(scan_gate-LANES.size())%SLALOM.size()]

func boost_percent() -> int:
	return clampi(10+(score-COMPLETION_GATES)*2,10,45)

func race_status() -> String:
	var place := 0
	for metres in rival_distance:
		if metres > distance:
			place += 1
	var boost := "ACTIVE" if boost_left > 0 else "%d%%" % roundi(boost_meter * 100)
	var gap := next_lane() * LANE_WIDTH - ship_x
	var cue := "Ahead" if absf(gap) <= 1.05 else ("Left" if gap < 0 else "Right")
	var suffix := "%d shields" % shields if won else "%d/5" % score
	return "%s / 4 · %.0f m/s · BOOST %s · %s · %s" % [
		["1st", "2nd", "3rd", "4th"][place], speed, boost, cue, suffix]

func _fly(delta: float) -> void:
	age += delta
	var aim := _cursor.x if _pointer else lane * LANE_WIDTH
	var desired := clampf((aim - ship_x) * 15.0, -16.5, 16.5)
	_lateral_speed = lerpf(_lateral_speed, desired, 1.0 - exp(-delta * 27.0))
	ship_x = clampf(ship_x + _lateral_speed * delta, -LANE_WIDTH, LANE_WIDTH)
	bank = lerpf(bank, -_lateral_speed / 17.0, 1.0 - exp(-delta * 14.0))
	boost_left = maxf(0.0, boost_left - delta)
	if boost_left <= 0.0:
		boost_meter = minf(1.0, boost_meter + delta * 0.105)
	surge = lerpf(surge, float(boost_left > 0.0), 1.0 - exp(-delta * 8.0))
	var cruise := minf(56.0, 26.0 + 1.8 * score) * (0.85 if _slow else 1.0)
	var top := minf(62.0, cruise + 6.0 * _throttle + 14.0 * surge)
	speed = lerpf(speed, top, 1.0 - exp(-delta * 4.5))
	for i in rival_distance.size():
		var gap := distance - rival_distance[i]
		var pace := cruise + 2.0 + i * 2.25 + 3.1 * sin(age * 1.6 + i * 2.1)
		pace = clampf(pace + gap * 0.64, 0.0, 62.0)
		rival_speed[i] = lerpf(rival_speed[i], pace, 1.0 - exp(-delta * 3.6))
		rival_distance[i] += delta * rival_speed[i]
	peak_speed = maxf(peak_speed,speed)
	var travel := delta*speed
	distance += travel
	depth -= travel
	while depth <= 0.0 and not crashed:
		if absf(ship_x-next_lane()*LANE_WIDTH) <= 1.05:
			score += 1
			scan_gate += 1
			boost_meter = minf(1.0, boost_meter + 0.12)
			if score == COMPLETION_GATES:
				won = true
				_tell("Five gates credited   ·   Keep flying to improve your record")
			elif score%5 == 0:
				_tell("Speed wave %d"%[score/5+1])
		else:
			misses += 1
			# Early misses let the pilot retry the same entrance gate.
			if won:
				shields -= 1
				scan_gate += 1
				crashed = shields == 0
				_tell("Run complete" if crashed else "Ring missed   ·   %d shields left"%shields)
			else:
				_tell("Missed   ·   Try that gate again")
		depth += GATE_DEPTH

# The arcade routes Q/E here. Auto-focus advances after a magnetic lock.
func turn_outer(direction: int) -> void:
	_turn_ring(active_ring, direction)

func turn_inner(direction: int) -> void:
	_turn_ring(1, direction)

func ring_aligned(index: int) -> bool:
	return absf(angle_difference(ring_angles[index], ring_targets()[index])) < 0.14

func _turn_ring(index: int, direction: int) -> void:
	if site != Lab.ECLIPSE or won or direction == 0 or ring_aligned(index):
		return
	started = true
	ring_angles[index] = wrapf(ring_angles[index] + direction * 0.22, -PI, PI)
	if ring_aligned(index):
		ring_angles[index] = ring_targets()[index]
		last_lock = index
		lock_count += 1
		lock_pulse = 1.0
		active_ring = 1 - index
		_tell("Both rings locked · Center the moon" if locked() else "Locked · Rotate the other ring")

func ring_targets() -> Vector2:
	return LOCK_ANGLES[mini(score,ECLIPSE_LOCKS-1)]

func locked() -> bool:
	return ring_aligned(0) and ring_aligned(1)

func _align(delta: float, axis: Vector2) -> void:
	var n := maxi(1,ceili(delta*120.0))
	var dt := delta/n
	for step in n:
		age += dt
		lock_time += dt
		if not _slow:
			sun = Vector2(0.46*sin(age*0.54),0.30*sin(age*0.88))
		lock_pulse = maxf(0.0, lock_pulse - dt * 2.8)
		var gap := moon.distance_to(sun)
		var desired := axis * lerpf(1.65, 4.2, smoothstep(0.22, 1.3, gap))
		if _pointer:
			desired = ((_cursor - moon) * 15.0).limit_length(8.5)
		# Catch the disc inside the corona. A deliberate move can always
		# break the attraction, and a resting cursor need not chase the sun.
		if gap < 0.38 and axis.is_zero_approx() and (not _pointer or _cursor.distance_to(sun) < 0.54):
			desired = (sun - moon) * 17.0
			_pointer = false
		velocity = velocity.lerp(desired, 1.0 - exp(-dt * 24.0))
		moon += velocity * dt
		moon = moon.clamp(Vector2(-3.2,-1.36),Vector2(3.2,1.36))
		# A lit flare telegraphs its lane, then crosses the sun. Preserve
		# previous locks and let the pilot slip off center to avoid the pulse.
		var period := 2.45-0.31*score
		flare_phase = fposmod(lock_time,period)-0.56
		flare_live = flare_phase >= -0.40 and flare_phase < 1.30
		if flare_phase < 0.0:
			flare_hit = false
		var angle: float = FLARE_ANGLES[score]
		flare = sun+Vector2.from_angle(angle)*(3.2-5.3*maxf(0.0,flare_phase))
		if flare_live and flare_phase >= 0.0 and flare.distance_to(moon) < 0.46:
			if not flare_hit:
				exposure = maxf(0.0,exposure-0.28)
				flare_hit = true
				_tell("Solar flare   ·   Move out of its path")
		elif moon.distance_to(sun) <= ALIGN and locked():
			moon = moon.lerp(sun,1.0-exp(-dt*3.5))
			exposure = minf(EXPOSURE,exposure+dt)
		else:
			exposure = maxf(0.0,exposure-dt*0.32)
		if exposure >= EXPOSURE:
			score += 1
			if score == ECLIPSE_LOCKS:
				moon = sun
				won = true
			else:
				exposure = 0.0
				lock_time = 0.0
				active_ring = 0
				_tell("Resonance lock %d / %d"%[score,ECLIPSE_LOCKS])
			break

func _aim(change: float) -> void:
	var next := clampf(degrees+change,-32.0,46.0)
	if next != degrees:
		degrees = next
		_trace()

func _trace() -> void:
	trajectory.clear()
	trajectory.append(LAUNCH)
	var p := LAUNCH
	var v := Vector2.from_angle(deg_to_rad(degrees))*3.8
	hit = false
	for i in 480:
		for star in 2:
			var offset: Vector2 = STARS[star]-p
			var r2 := offset.length_squared()
			if r2 < pow(RADII[star]+0.09,2):
				return
			v += offset*(MASS[star]*STEP/pow(r2+0.13,1.5))
		p += v*STEP
		trajectory.append(p)
		if p.distance_to(target)<0.52:
			hit = true
			return
		if absf(p.x)>6.5 or absf(p.y)>3.32:
			return

func _orbit(delta: float) -> void:
	flight += delta/STEP
	if flight < trajectory.size()-1:
		var i := floori(flight)
		comet = trajectory[i].lerp(trajectory[i+1],flight-i)
		return
	flight = -1.0
	if hit:
		score += 1
		if score==2:
			comet = trajectory[-1]
			won = true
			return
		_tell("First beacon lit   ·   Aim for the lower ring")
		target.y = -1.68
		_trace()
	else:
		misses += 1
		_tell("Adjust the dotted path and try again")
	comet = LAUNCH
