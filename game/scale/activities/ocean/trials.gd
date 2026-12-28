extends RefCounted
## Positions belong to this visit. Freight uses the deck's (x,z) plane.
## The boat's log measures forward distance along -Z.
enum Site { DEPARTURES, FREIGHT, ISLAND }
enum Belt { FEED, SEND, RETURN }
enum Crane { CARRY, LOWER, FETCH }
const NAMES := ["Grand Departures", "Freight Yard", "Lighthouse Island"]
const TAGS := ["Sun", "Sail", "Anchor"]
const MANIFEST := [0, 2, 1, 0, 1, 2]
const REPLAY := [1, 2, 0, 2, 1, 0]
const RACK := [Vector2(3.2, -2.95), Vector2(-3.2, -2.95), Vector2(0, -2.95)]
const PADS := [Vector2(-3.2, 0), Vector2.ZERO, Vector2(3.2, 0)]
const LIFT := 1.75
const HEIGHT := 1.12
const GANTRY := 4.9
const FIT := Vector2(0.46, 0.39)
const GATES := [Vector2(3.8, 21), Vector2(-2.75, 46), Vector2(-5.4, 71),
	Vector2(-2.4, 95), Vector2(4.9, 122), Vector2(5.4, 146), Vector2(-1.8, 172),
	Vector2(-5.3, 198), Vector2(2.6, 223), Vector2(4.7, 246), Vector2(-0.4, 270),
	Vector2(-4.9, 296), Vector2(1.8, 322), Vector2(5.2, 347), Vector2(-1.6, 372),
	Vector2(-1.2, 396)]
const ARCHES := [1, 6, 11, 14]
const CRUISE := 14.8
const BOOST_COST := 0.5
const CENTRE := 0.68
const CLEAN_TIME := 0.55
const WAKE_LENGTH := 11.0
const WAKE_WIDTH := 1.45
const PLACES := ["1st", "2nd", "3rd", "4th"]
const BUOY_X := 2.72
const CHANNEL := 8.6
const RING_RADIUS := 1.62
const RING_OFFSETS := [-2.15, 2.35, 2.05, -2.25, -2.10, 2.20, -2.35, -2.10]
const ROLLER_WIDTH := 2.40 # Half span at the lip.
const ROLLER_LENGTH := 3.8
const ROLLER_HEIGHT := 0.60
const GRAVITY := 9.81

var site: int
var reduced: bool
var score := 0
var won := false
var misses := 0
var feedback := ""
var feedback_left := 0.0
var warning := false
var age := 0.0

var manifest := MANIFEST
var belt := Belt.FEED
var approach := 0.0
var travel := 0.0
var lever := -1

var crane := Crane.CARRY
var trolley := Vector2.ZERO
var cargo := Vector2.ZERO
var swing_velocity := Vector2.ZERO
var stroke := 0.0
var _drive := Vector2.ZERO
var _release := Vector2.ZERO
var _pivot := Vector2.ZERO

var boat_x := 0.0
var distance := 0.0
var speed := 0.0
var heading := 0.0
var course := GATES.duplicate()
var arches := ARCHES.duplicate()
var boost_meter := 1.0
var boost_left := 0.0
var surge := 0.0
var boat_air := 0.0
var boat_vy := 0.0
var ring_flash := 0.0
var splash_left := 0.0
var rival_distance := PackedFloat64Array([2.4, 6.0, 9.6])
var rival_speed := PackedFloat64Array([0.0, 0.0, 0.0])
var rival_boost := PackedFloat32Array([0.0, 0.0, 0.0])
var rival_air := PackedFloat32Array([0.0, 0.0, 0.0])
var rival_mistake := PackedFloat32Array([0.0, 0.0, 0.0])
var race_time := 0.0
var rival_finish := PackedFloat64Array([INF, INF, INF])
var _next_roller := PackedInt32Array([2, 2, 2])
var drafting := -1
var streak := 0
var clean_flash := 0.0

func _init(index: int, quiet: bool, replay := false) -> void:
	site = index
	reduced = quiet
	if replay:
		manifest = REPLAY
	if site == Site.FREIGHT:
		_pick_up()

func goal() -> int:
	match site:
		Site.DEPARTURES: return manifest.size()
		Site.FREIGHT: return PADS.size()
		_: return course.size()

func _tell(message: String, error := false) -> void:
	feedback = message
	feedback_left = 1.4 if error else 0.85
	warning = error

func retry() -> void:
	if won:
		return
	match site:
		Site.DEPARTURES:
			if belt == Belt.SEND:
				return
			_feed()
		Site.FREIGHT:
			if crane == Crane.LOWER:
				return
			_pick_up()
		Site.ISLAND:
			_moor()
	_tell("Ready to try again")

func advance(delta: float, axis: Vector2) -> void:
	# Integrate the pendulum and hull in short steps, including on Low.
	var elapsed := clampf(delta, 0.0, 1.0)
	feedback_left = maxf(0.0, feedback_left - elapsed)
	var previous_age := age
	age += elapsed
	if site == Site.DEPARTURES:
		_sort(elapsed)
		return
	if won or elapsed == 0.0:
		return
	if site == Site.ISLAND and (axis.y > 0.0 or boost_left > 0.0):
		feedback_left = 0.0
		warning = false
	elif site == Site.FREIGHT and warning and not axis.is_zero_approx():
		feedback_left = 0.0
	var count := ceili(elapsed * 120.0)
	var dt := elapsed / count
	for step in count:
		if site == Site.FREIGHT:
			_hoist(dt, Vector2(axis.x, -axis.y).limit_length())
		elif not _sail(dt, axis, previous_age + (step + 1) * dt):
			# A grounding releases the controls immediately. Keep the pack
			# and clock running through the rest of this frame, even on Low.
			axis = Vector2.ZERO
		if won:
			break

# A bag waits at the turntable indefinitely. The operator can change
# detents until it reaches the fork. A held key never routes the next bag.
func tag() -> int:
	return manifest[score - 1 if belt == Belt.SEND else score]

func throw_lever(chute: int) -> void:
	if won or belt != Belt.FEED:
		return
	lever = chute
	feedback_left = 0.0
	if approach >= 1.0:
		_commit()

func _commit() -> void:
	if lever != tag():
		belt = Belt.RETURN
		misses += 1
		_tell("Wrong chute   ·   Same case coming back", true)
		return
	score += 1
	travel = 0.0
	belt = Belt.SEND
	won = score == goal()
	_tell("%s case dispatched" % TAGS[lever])

func _feed() -> void:
	lever = -1
	belt = Belt.FEED
	approach = 0.0
	travel = 0.0

func _sort(dt: float) -> void:
	match belt:
		Belt.FEED:
			var duration := 2.6 if reduced else 2.05 - score * 0.12
			approach = minf(1.0, approach + dt / duration)
			if approach >= 1.0 and lever >= 0:
				_commit()
		Belt.RETURN:
			approach = maxf(0.0, approach - dt / (1.1 if reduced else 0.8))
			if approach <= 0.0:
				_feed()
		Belt.SEND:
			travel = minf(1.0, travel + dt / (1.2 if reduced else 0.88))
			if travel >= 1.0 and not won:
				_feed()

func pad() -> Vector2:
	return PADS[mini(score, PADS.size() - 1)]

func fitted() -> bool:
	var error := (cargo - pad()).abs()
	return error.x <= FIT.x and error.y <= FIT.y

func steady() -> bool:
	return swing_velocity.length() <= 0.8 and _drive.length() <= 0.65 and trolley.distance_to(cargo) <= 0.30

func lower() -> void:
	if won or crane != Crane.CARRY:
		return
	if not fitted() or not steady():
		misses += 1
		_tell("Move the landing marks onto the pad" if not fitted() else "Let the swing settle", true)
		return
	crane = Crane.LOWER
	_release = cargo
	_pivot = trolley
	stroke = 0.0
	feedback_left = 0.0

func _pick_up() -> void:
	crane = Crane.CARRY
	cargo = RACK[score]
	trolley = cargo
	_drive = Vector2.ZERO
	swing_velocity = Vector2.ZERO
	stroke = 0.0

func cargo_height() -> float:
	if won:
		return 0.0
	if crane == Crane.FETCH:
		return LIFT * smoothstep(0.75, 1.0, stroke)
	if crane == Crane.LOWER:
		return LIFT * (1.0 - smoothstep(0.0, 1.0, stroke))
	# A deflected load rises on its cables. The spreader stays horizontal.
	var rope := GANTRY - LIFT - HEIGHT - 0.18
	return LIFT + rope - sqrt(maxf(0.0, rope * rope - trolley.distance_squared_to(cargo)))

func _hoist(dt: float, axis: Vector2) -> void:
	if crane == Crane.LOWER:
		stroke = minf(1.0, stroke + dt / 0.65)
		cargo = _release.lerp(pad(), smoothstep(0.0, 0.8, stroke))
		trolley = _pivot.lerp(pad(), smoothstep(0.0, 0.8, stroke))
		if stroke >= 1.0:
			score += 1
			won = score == goal()
			if not won:
				_tell("Locked in   ·   Picking up the next load")
				crane = Crane.FETCH
				stroke = 0.0
				cargo = RACK[score]
		return
	if crane == Crane.FETCH:
		stroke = minf(1.0, stroke + dt / 1.65)
		var start: Vector2 = PADS[score - 1]
		trolley = start.lerp(cargo, smoothstep(0.16, 0.58, stroke))
		if stroke >= 1.0:
			_pick_up()
		return
	# Feather the drive near the pad. Releasing the motor arrests the
	# trolley first, leaving a damped pendulum underneath it.
	var pace := lerpf(1.25, 3.8, smoothstep(0.28, 1.55, trolley.distance_to(pad())))
	_drive = _drive.move_toward(axis * pace, 16.0 * dt)
	var limit := Vector2(4.72, 3.18)
	var previous := trolley
	trolley = (trolley + _drive * dt).clamp(-limit, limit)
	# Damp motion relative to the cable anchor, including at the rail
	# stops. Steady travel should not leave the box trailing the hook.
	var relative := (trolley - previous) / dt - swing_velocity
	var drag := 8.8 if reduced else 3.7
	swing_velocity += ((previous - cargo) * 22.0 + relative * drag) * dt
	cargo += swing_velocity * dt

func use_harbour() -> void:
	# The terminal adds a second reach out beyond the headland.
	var start: float = GATES[-1].y
	for i in GATES.size():
		var gate: Vector2 = GATES[i]
		if i in ARCHES:
			arches.append(course.size())
		var x := clampf(-gate.x * 1.09 + 0.48 * sin(i * 2.36), -5.65, 5.65)
		if i == GATES.size() - 1:
			x = gate.x
		course.append(Vector2(x, start + gate.y * 1.12))

# Each leg after launch has one optional line. Odd legs have rings,
# even legs have rollers, including the exits of all four arches.
func feature_at(leg: int) -> Vector2:
	var idx := clampi(leg, 1, course.size() - 1)
	var entry: Vector2 = course[idx - 1]
	var exit_gate: Vector2 = course[idx]
	if idx % 2 == 1:
		var ring := entry.lerp(exit_gate, 0.52)
		var offset: float = RING_OFFSETS[(idx % GATES.size()) >> 1]
		ring.x += offset if idx < GATES.size() else -offset
		return ring
	var lip := entry.lerp(exit_gate, 0.40)
	lip.x = lerpf(entry.x, exit_gate.x, 0.66)
	return lip

func next_pair() -> Vector2:
	return course[mini(score, goal() - 1)]

func boost() -> void:
	if not won and boost_meter >= BOOST_COST and boost_left <= 0.0:
		boost_meter -= BOOST_COST
		boost_left = 1.35

func place() -> int:
	var rank := 0
	for i in rival_distance.size():
		var ahead := rival_finish[i] < race_time if won else rival_distance[i] > distance
		if ahead:
			rank += 1
	return rank

func race_gap() -> String:
	# When trailing, show the next boat to pass. In front, show the closest pursuer.
	var ahead := INF
	var behind := INF
	for metres in rival_distance:
		if metres > distance:
			ahead = minf(ahead, metres - distance)
		else:
			behind = minf(behind, distance - metres)
	if ahead < INF:
		if ahead >= course[-1].y - distance:
			return "%d finished" % place()
		return "%d m to pass" % ceili(ahead)
	return "%d m lead" % floori(behind)

func race_status() -> String:
	if won:
		return "%s  ·  %.2f s" % [PLACES[place()], race_time]
	var gap := next_pair() - Vector2(boat_x, distance)
	var steer := "Ahead" if in_channel() else ("Left" if gap.x < 0 else "Right")
	var mark := "Finish" if score == goal() - 1 else ("Arch" if score in arches else "Gate")
	var power := "Boost ready" if boost_meter >= BOOST_COST else "Boost %d%%" % floori(boost_meter * 100)
	if drafting >= 0:
		power = "Wake  +charge"
	elif boost_left > 0.0:
		power = "Boost %.1f s" % (ceilf(boost_left * 10.0) / 10.0)
	if clean_flash > 0.0:
		power += "  ·  Centre ×%d" % streak
	return "%s %d m  ·  %s  ·  %s" % [mark, ceili(maxf(gap.y, 0.0)), steer, power]

func _pack(dt: float, top: float) -> void:
	if speed == 0.0 and race_time == 0.0:
		return
	race_time += dt
	var finish: float = course[-1].y
	for i in rival_distance.size():
		var d := rival_distance[i]
		if d >= finish + 2.0:
			rival_speed[i] = 0.0
			rival_boost[i] = 0.0
			rival_air[i] = 0.0
			rival_mistake[i] = 0.0
			continue
		var progress := d / finish
		# Distinct deterministic strategies with periodic attack bursts and brief wide-turn mistakes.
		var burst_wave: float
		var error_wave: float
		var effort: float
		match i:
			0: # Fast starter who pushes hard on odd legs, occasionally drifts wide in sharp bends.
				effort = 0.91 + 0.28 * (1.0 - smoothstep(0.08, 0.34, progress))
				effort += 0.14 * sin(race_time * 1.42 + 0.3)
				burst_wave = sin(d * 0.075 + 0.6)
				error_wave = sin(race_time * 0.61 + 2.2) * cos(d * 0.048)
			1: # Wave surfer who accelerates strongly out of rollers and mid-course arches.
				effort = 1.21 + 0.15 * sin(d * 0.19 + 1.1) + 0.11 * sin(race_time * 0.86)
				burst_wave = sin(d * 0.068 + 2.4)
				error_wave = sin(race_time * 0.53 + 4.1) * sin(d * 0.041)
			_: # Late-charging closer who builds steam through the second half.
				effort = 1.35 + 0.18 * smoothstep(0.36, 0.82, progress)
				effort += 0.13 * sin(race_time * 1.12 + 2.4)
				burst_wave = sin(d * 0.082 + 4.2)
				error_wave = cos(race_time * 0.57 + 1.1) * sin(d * 0.052)
		var boosting := burst_wave > 0.84
		var mistake := (not boosting) and error_wave > 0.78 and progress > 0.06 and progress < 0.94
		rival_boost[i] = move_toward(rival_boost[i], 1.0 if boosting else 0.0, dt * 4.5)
		rival_mistake[i] = move_toward(rival_mistake[i], 1.0 if mistake else 0.0, dt * 3.8)
		effort += 0.24 * rival_boost[i] - 0.26 * rival_mistake[i]
		# These are course times to beat. A lead, a grounding or a stop at
		# the player's helm must never change a cutter's engine or finish.
		var pace := top * effort
		rival_speed[i] = move_toward(rival_speed[i], pace, dt * (26.0 if i == 0 else 19.0))
		rival_distance[i] = minf(finish + 2.0, d + rival_speed[i] * dt)
		if d < finish and rival_distance[i] >= finish:
			rival_finish[i] = race_time - (rival_distance[i] - finish) / rival_speed[i]
		# Distance is monotonic. Only the next lip can launch this cutter.
		rival_air[i] = 0.0
		var leg := _next_roller[i]
		if leg < course.size():
			var delta_m := rival_distance[i] - feature_at(leg).y
			if delta_m >= 8.5:
				_next_roller[i] += 2
			elif delta_m >= 0.0:
				var u := delta_m / 8.5
				rival_air[i] = (0.38 if reduced else 0.82) * 4.0 * u * (1.0 - u)

# Match the wake at the player's station, even around a bend. Charge
# one tank at most, never stack wakes and never add speed automatically.
func _wake() -> int:
	for i in rival_distance.size():
		var gap := rival_distance[i] - distance
		if gap >= 3.0 and gap <= WAKE_LENGTH and rival_speed[i] > 4.0 and rival_air[i] <= 0.08:
			if absf(boat_x - rival_x(i, distance)) <= WAKE_WIDTH:
				return i
	return -1

func rival_x(index: int, metres: float) -> float:
	# Independent racing lines between gates: inside apexes, outer sweepers, and wide drifts on mistakes.
	var entry := Vector2.ZERO
	var slot := (index - 1) * 1.48
	for leg in course.size():
		var gate: Vector2 = course[leg]
		if metres <= gate.y:
			var t := clampf((metres - entry.y) / maxf(1.0, gate.y - entry.y), 0.0, 1.0)
			var line := lerpf(entry.x, gate.x, smoothstep(0.0, 1.0, t))
			var bend := signf(gate.x - entry.x)
			var sweep := sin(PI * t)
			var cut := bend * (1.0 - t * 1.55)
			if index == 0:
				# Hugs aggressive inner line and reaches toward odd-leg current rings.
				cut += -1.35 + 0.82 * sin(metres * 0.28)
				if leg > 0 and leg % 2 == 1:
					var ring := feature_at(leg)
					line = lerpf(line, ring.x, 0.45 * sweep * sweep)
			elif index == 1:
				# Aims toward wave rollers on even legs and swings cleanly out of turns.
				cut += bend * 1.05 * sin(TAU * t)
				if leg > 0 and leg % 2 == 0:
					var roller := feature_at(leg)
					line = lerpf(line, roller.x, 0.52 * sweep * sweep)
			else:
				# Wide sweeping outer line that sets up late straightaway overtakes.
				cut += 1.48 + 0.88 * cos(metres * 0.17)
			var drift := 0.0
			if index < rival_mistake.size():
				drift = rival_mistake[index] * (1.55 if index % 2 == 0 else -1.55) * sweep
			return clampf(line + slot + cut * sweep * sweep + drift, -CHANNEL + 0.4, CHANNEL - 0.4)
		entry = gate
	return entry.x + slot

func course_x(metres: float) -> float:
	var previous := Vector2.ZERO
	for gate: Vector2 in course:
		if metres <= gate.y:
			return lerpf(previous.x, gate.x, smoothstep(previous.y, gate.y, metres))
		previous = gate
	return previous.x

func in_channel() -> bool:
	return _fits_gate(boat_x)

func _fits_gate(x: float) -> bool:
	# Leave the buoy's collar, half a hull and extra room for a yawed bow.
	return absf(x - next_pair().x) <= BUOY_X - 1.04 - 0.44 * absf(sin(heading))

func _moor() -> void:
	var last: Vector2 = course[score - 1] if score else Vector2.ZERO
	boat_x = last.x
	distance = last.y + (2.0 if score else 0.0)
	speed = 0.0
	heading = 0.0
	streak = 0
	_clear_power()

func _clear_power() -> void:
	drafting = -1
	clean_flash = 0.0
	boost_left = 0.0
	surge = 0.0
	boat_air = 0.0
	boat_vy = 0.0
	ring_flash = 0.0
	splash_left = 0.0

func _surf(dt: float, before: Vector2) -> void:
	ring_flash = maxf(0.0, ring_flash - dt)
	splash_left = maxf(0.0, splash_left - dt)
	if boat_air > 0.0 or boat_vy > 0.0:
		boat_air += (boat_vy - GRAVITY * dt * 0.5) * dt
		boat_vy -= GRAVITY * dt
		if boat_air <= 0.0:
			boat_air = 0.0
			boat_vy = 0.0
			splash_left = 0.38
	if score == 0:
		return
	var mark := feature_at(score)
	if before.y >= mark.y or distance < mark.y:
		return
	# Interpolate the crossing so a fast, diagonal pass counts exactly once.
	var x := lerpf(before.x, boat_x, (mark.y - before.y) / (distance - before.y))
	var offset := absf(mark.x - x)
	if score % 2 == 1:
		if offset <= RING_RADIUS:
			boost_left = minf(2.4, boost_left + 0.55)
			boost_meter = minf(1.0, boost_meter + 0.23)
			ring_flash = 0.45
	elif offset <= ROLLER_WIDTH and speed > 4.0:
		boat_air = ROLLER_HEIGHT * (0.35 if reduced else 1.0)
		boat_vy = minf(5.8, speed * 0.34) * (0.45 if reduced else 1.0)
		boost_meter = minf(1.0, boost_meter + 0.10)

# Same two wave trains as the stage water. Use them to drive both hull
# trim and the cross-current felt at the helm.
static func wave(x: float, log_distance: float, now: float) -> float:
	return 0.17 * sin(x * 0.24 + log_distance * 0.76 - now * 1.44) \
		+ 0.087 * sin(x * 0.79 - log_distance * 0.33 + now * 1.15)

func _sail(dt: float, axis: Vector2, now: float) -> bool:
	var top := 13.2 if reduced else CRUISE
	boost_left = 0.0 if axis.y < 0.0 else maxf(0.0, boost_left - dt)
	clean_flash = maxf(0.0, clean_flash - dt)
	drafting = -1
	if boost_left <= 0.0 and speed > 2.0:
		if axis.y > 0.0 and boat_air <= 0.0 and boost_meter < 1.0:
			drafting = _wake()
		boost_meter = minf(1.0, boost_meter + dt * (0.42 if drafting >= 0 else 0.055))
	surge = lerpf(surge, float(boost_left > 0.0), 1.0 - exp(-dt * 11.0))
	var driving := axis.y > 0.0 or (boost_left > 0.0 and axis.y == 0.0)
	var carry := 0.26 * smoothstep(0.0, 0.28, splash_left)
	var throttle := top * (1.0 + maxf(0.72 * surge, carry)) if driving else 0.0
	var acceleration := 42.0 if boost_left > 0.0 else 21.0
	speed = move_toward(speed, throttle, (40.0 if axis.y < 0.0 else acceleration) * dt)
	heading = lerpf(heading, axis.x * 0.80, 1.0 - exp(-12.5 * dt))
	_pack(dt, top)
	# The swell pushes a moving hull across the channel. A stopped boat
	# never drifts through a checkpoint. The rudder can be set at rest.
	var before := Vector2(boat_x, distance)
	var cross_sea := 0.0 if reduced or boat_air > 0.0 else 0.15 * wave(boat_x, distance, now)
	boat_x = clampf(boat_x + (sin(heading) + cross_sea) * speed * dt, -CHANNEL, CHANNEL)
	distance += cos(heading) * speed * dt
	_surf(dt, before)
	# The bow reaches the rock apron before the hull centre reaches the
	# buoy line. Turn back there instead of sailing through a pillar.
	var ahead := next_pair().y - distance
	var rock := score in arches and ahead < 3.35 and absf(boat_x - next_pair().x) > 4.04
	if ahead > 0.0 and not rock:
		return true
	# Judge the line crossing, not the end of the simulation step.
	var crossing := boat_x
	if ahead <= 0.0:
		crossing = lerpf(before.x, boat_x, (next_pair().y - before.y) / (distance - before.y))
	if rock or not _fits_gate(crossing):
		misses += 1
		_moor()
		var reason := "Outside the arch" if rock else "Missed the buoys"
		_tell(reason + "   ·   W or drag to relaunch", true)
		return false
	var clean := absf(crossing - next_pair().x) <= CENTRE
	streak = streak + 1 if clean else 0
	clean_flash = CLEAN_TIME if clean else 0.0
	boost_meter = minf(1.0, boost_meter + (0.14 if clean else 0.05))
	score += 1
	won = score == goal()
	if won:
		race_time += dt * ahead / (distance - before.y)
		distance = course[-1].y
		boat_x = crossing
		speed = 0.0
		_clear_power()
		feedback = race_status()
	return true
