extends RefCounted
## The Rooftop Circuit race: six karts with the same body, engine and rules.
## The player's keys and the rivals' drivers feed the same inputs, so everything
## one kart can do to another works in every direction.
##
## The race always runs in steps of 1/120 s. It keeps the poses of the karts and
## of the camera from before and after the host's last tick, and the picture
## blends between them, so it moves evenly at any frame rate. Nothing here reads
## the mouse.
##
## Units are kart metres. Yaw 0 looks along -Z; steering right is positive.
const Track = preload("res://game/scale/activities/neon/circuit_track.gd")

const TICK := 1.0 / 120.0
const LAPS := 2
const RIVALS := 5
const COUNTDOWN := 3.6
## Half the width and half the length of a kart, wheels and wing included.
const BODY := Vector2(1.02, 1.42)
const SIZE := 1.25
const TOP := 30.0
const KICK := 9.0          # Speed a boost adds at once,
const BOOST_TOP := 14.0    # and to the top speed while it burns.
const BOOST_SECONDS := 1.6
const PAD_SECONDS := 0.9
const CELLS := 3
const GRAVITY := 34.0
const DRIFT_FROM := 13.0
const SPARK := [0.55, 1.35]  # Seconds of drift for the small and the big slide boost.
const CAN_BACK := 5.0

enum Phase { GRID, RACE, DONE }


class Pose:
	var at := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var roll := 0.0
	var slide := 0.0   # How far the body points into a drift.
	var steer := 0.0
	var spin := 0.0

	func copy(from: Pose) -> void:
		at = from.at
		yaw = from.yaw
		pitch = from.pitch
		roll = from.roll
		slide = from.slide
		steer = from.steer
		spin = from.spin


class Lens:
	var at := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var fov := 62.0

	func copy(from: Lens) -> void:
		at = from.at
		yaw = from.yaw
		pitch = from.pitch
		fov = from.fov


class Kart:
	var pos := Vector2.ZERO
	var velocity := Vector2.ZERO
	var yaw := 0.0
	var turn := 0.0          # Radians a second, positive to the right.
	var steer := 0.0
	var height := 0.0
	var climb := 0.0         # Vertical speed.
	var flying := false
	var air_time := 0.0
	var metres := 0.0        # Along the lap,
	var side := 0.0          # and right of the middle.
	var travel := 0.0        # From the start line, laps included.
	var cells := 1.0
	var boost := 0.0
	var surge := 0.0         # Follows the boost softly, for the picture.
	var drift := 0           # -1 left, 1 right.
	var charge := 0.0
	var loose := 0.0         # Seconds with little grip after a hit.
	var dazed := 0.0
	var wall := 0            # The side that touches a wall now.
	var lost := 0.0          # Seconds spent pointing the wrong way.
	var finished := 0        # Place across the line, 0 while racing.
	var now := Pose.new()
	var was := Pose.new()
	# What the driver asks for.
	var wheel := 0.0
	var pedal := 0.0
	var slide := false
	# The rival's own character.
	var skill := 1.0
	var lane := 0.0
	var mood := 0.0
	var slip := 0.0          # Seconds left of a mistake,
	var next_slip := 0.0
	var slip_side := 0.0
	var patience := 0.0

	func forward() -> Vector2:
		return Vector2(-sin(yaw), -cos(yaw))

	func pace() -> float:
		return velocity.dot(forward())


var track: Track = Track.shared() as Track
var karts: Array[Kart] = []
var phase := Phase.GRID
var clock := -COUNTDOWN
var place := RIVALS + 1
var lens := Lens.new()
var lens_was := Lens.new()
var pad_glow := PackedFloat32Array()
var can_wait := PackedFloat32Array()
var calm := false
## Counts and strengths for the sounds and sparks. They only ever go up.
var bumps := 0
var bump_force := 0.0
var bump_at := Vector3.ZERO
var bump_kart := 0
var scrapes := 0
var scrape_force := 0.0
var boosts := 0
var picked := 0
var landings := 0
var launches := 0
var slides_paid := 0
var overtakes := 0
var _left_over := 0.0
var _luck := RandomNumberGenerator.new()
var _lens_height := 0.0
var _lens_slope := 0.0
var _lens_back := 0.0
var _finishers := 0
var _early := false
## The clock as the player crossed the line. The others still drive on.
var _time := -1.0


func _init(reduced := false, luck_seed := 5) -> void:
	calm = reduced
	track.prepare()
	_luck.seed = luck_seed
	pad_glow.resize(track.pads.size())
	can_wait.resize(track.cans.size())
	for i in RIVALS + 1:
		karts.append(Kart.new())
	restart()


func restart() -> void:
	phase = Phase.GRID
	clock = -COUNTDOWN
	_left_over = 0.0
	_finishers = 0
	_early = false
	_time = -1.0
	pad_glow.fill(0.0)
	can_wait.fill(0.0)
	for i in karts.size():
		var fresh := Kart.new()
		karts[i] = fresh
		# Two by two behind the line. The player starts from the back.
		var row := karts.size() - 1 if i == 0 else i - 1
		fresh.travel = -5.0 - 4.6 * row
		fresh.metres = fposmod(fresh.travel, track.length)
		fresh.side = 2.9 if row % 2 else -2.9
		fresh.pos = track.at(fresh.metres, fresh.side)
		var way := track.tangent_at(fresh.metres)
		fresh.yaw = atan2(-way.x, -way.y)
		fresh.height = track.height_at(fresh.metres, fresh.side)
		if i:
			fresh.skill = 1.0 - 0.012 * (i - 1)
			fresh.lane = [-0.8, 1.1, -1.7, 1.9, 0.2][i - 1]
			fresh.mood = i * 1.7
			fresh.next_slip = _luck.randf_range(9.0, 22.0)
		_settle(fresh, 1.0)
		fresh.was.copy(fresh.now)
	_lens_height = karts[0].height
	_lens_slope = track.slope_at(karts[0].metres)
	_lens_back = 0.0
	lens.yaw = karts[0].yaw
	lens.fov = 62.0
	_look(1.0)
	lens_was.copy(lens)
	place = karts.size()


## The player's inputs for as long as they stay the same.
func drive(wheel: float, pedal: float, slide: bool) -> void:
	karts[0].wheel = clampf(wheel, -1.0, 1.0)
	karts[0].pedal = clampf(pedal, -1.0, 1.0)
	karts[0].slide = slide


func fire() -> bool:
	return phase == Phase.RACE and _burn(karts[0])


func advance(delta: float) -> void:
	_left_over += minf(delta, 0.1)
	# The host also calls with no time at all, on every key. That is not a step:
	# keeping the poses lets the picture carry on where it is.
	if _left_over < TICK - 0.000001:
		return
	lens_was.copy(lens)
	for kart in karts:
		kart.was.copy(kart.now)
	while _left_over >= TICK - 0.000001:
		_left_over -= TICK
		_tick()


# ---- one step ----

func _tick() -> void:
	clock += TICK
	if phase == Phase.GRID:
		_early = karts[0].pedal > 0.0 and (_early or clock > -0.55)
		if clock >= 0.0:
			phase = Phase.RACE
			# On the throttle right before the green light: a flying start.
			if _early and karts[0].pedal > 0.0:
				_kick(karts[0], PAD_SECONDS)
		else:
			_look(TICK)
			return
	for i in pad_glow.size():
		pad_glow[i] = maxf(0.0, pad_glow[i] - TICK * 2.0)
	for i in can_wait.size():
		can_wait[i] = maxf(0.0, can_wait[i] - TICK)
	for i in karts.size():
		var kart := karts[i]
		if i or kart.finished:
			_think(kart, i)
		_move(kart, i == 0)
	_touch()
	for i in karts.size():
		_follow_road(karts[i])
		_take(karts[i], i)
		_settle(karts[i], TICK)
	_rank()
	_look(TICK)


func _speed_limit(kart: Kart) -> float:
	var top := TOP * (0.84 if calm else 1.0)
	if kart != karts[0]:
		# Rivals wait a little for a player behind them and try harder for one ahead.
		var gap := karts[0].travel - kart.travel
		top *= kart.skill * (1.0 + clampf(gap * 0.0020, -0.08, 0.13))
	elif kart.finished:
		top *= 0.6
	return top + (BOOST_TOP if kart.boost > 0.0 else 0.0)


static func radius(speed: float) -> float:
	# Tight when slow, wide when fast: the same key does the right thing at any speed.
	return 5.0 + 0.021 * speed * speed + 0.03 * speed


func _move(kart: Kart, player: bool) -> void:
	kart.steer = move_toward(kart.steer, kart.wheel, TICK * (18.0 if player else 9.0))
	var fwd := kart.forward()
	var right := Vector2(-fwd.y, fwd.x)
	var along := kart.velocity.dot(fwd)
	var across := kart.velocity.dot(right)
	kart.boost = maxf(0.0, kart.boost - TICK)
	kart.surge = lerpf(kart.surge, float(kart.boost > 0.0), 1.0 - exp(-TICK * (16.0 if kart.boost > 0.0 else 4.0)))
	kart.loose = maxf(0.0, kart.loose - TICK)
	kart.dazed = maxf(0.0, kart.dazed - TICK)
	kart.cells = minf(CELLS, kart.cells + TICK * 0.035)
	_slide(kart, along)
	var limit := _speed_limit(kart)
	var gas := kart.pedal if kart.boost <= 0.0 else 1.0
	if not kart.flying:
		if along > limit:
			# Speed won by a boost or a hill runs out slowly.
			along = maxf(limit, along - TICK * 9.0)
		elif gas > 0.0:
			var pull := 46.0 if kart.boost > 0.0 else 7.0 + 17.0 * (1.0 - along / limit)
			along = minf(limit, along + pull * gas * TICK)
		elif gas < 0.0:
			along = maxf(-9.0, along - (40.0 if along > 0.0 else 16.0) * -gas * TICK)
		else:
			along = move_toward(along, 0.0, 7.0 * TICK)
		along -= TICK * 5.0 * track.slope_at(kart.metres) * signf(fwd.dot(track.tangent_at(kart.metres)))
		if gas == 0.0 and absf(along) < 0.12:
			along = 0.0
	# Steering sets a turning circle, not a spin: no speed, no turn.
	var circle := radius(absf(along))
	var want := kart.steer * along / circle
	if kart.drift:
		# In a slide the wheel tightens or opens the bend, it never flips it.
		want = kart.drift * lerpf(0.6, 2.05, 0.5 + 0.5 * kart.steer * kart.drift) * along / circle
	elif kart.steer == 0.0 and not kart.flying and along > 6.0 and kart.finished == 0:
		# Hands off: the nose eases along the road, too gently to notice as help.
		want = clampf(_heading_error(kart) * 1.1, -0.35, 0.35)
	if kart.flying:
		want *= 0.45
	if want * kart.wall > 0.0:
		want = 0.0  # The rail stops the nose. Steering away from it works in full.
	kart.velocity = fwd * along + right * across
	kart.turn = lerpf(kart.turn, want, 1.0 - exp(-TICK * 28.0))
	kart.yaw = wrapf(kart.yaw - kart.turn * TICK, -PI, PI)
	fwd = kart.forward()
	right = Vector2(-fwd.y, fwd.x)
	# Grip pulls the travel into line with the nose and keeps the speed.
	var speed := Vector2(along, across).length()
	if not kart.flying:
		var hold := 13.0
		if kart.drift:
			hold = 5.0
		if kart.loose > 0.0:
			hold = 2.6
		var skid := kart.velocity.dot(right)
		var kept := skid * exp(-TICK * hold)
		var front := kart.velocity.dot(fwd)
		var saved := sqrt(maxf(0.0, front * front + (skid * skid - kept * kept) * 0.92)) * signf(front)
		kart.velocity = fwd * (saved if absf(front) > 3.0 else front) + right * kept
		if speed < 0.3 and gas == 0.0:
			kart.velocity = Vector2.ZERO
	kart.pos += kart.velocity * TICK
	_recover(kart)


func _slide(kart: Kart, along: float) -> void:
	if kart.drift == 0:
		if kart.slide and not kart.flying and along > DRIFT_FROM and absf(kart.steer) > 0.25:
			kart.drift = 1 if kart.steer > 0.0 else -1
			kart.charge = 0.0
		return
	kart.charge += TICK * (1.0 + 0.5 * maxf(0.0, kart.steer * kart.drift))
	if kart.slide and along > DRIFT_FROM * 0.75 and kart.wall == 0:
		return
	if along > DRIFT_FROM * 0.75 and kart.wall == 0:
		for level in [1, 0]:
			if kart.charge >= SPARK[level]:
				_kick(kart, [0.55, 1.0][level])
				kart.cells = minf(CELLS, kart.cells + [0.2, 0.45][level])
				if kart == karts[0]:
					slides_paid += 1
				break
	kart.drift = 0
	kart.charge = 0.0


func _burn(kart: Kart) -> bool:
	if kart.cells < 1.0 or kart.finished or kart.boost > 0.35:
		return false
	kart.cells -= 1.0
	_kick(kart, BOOST_SECONDS)
	return true


func _kick(kart: Kart, seconds: float) -> void:
	var fresh := kart.boost <= 0.05
	kart.boost = maxf(kart.boost, seconds)
	if fresh:
		# The shove at the start is what a boost feels like.
		var room := maxf(0.0, _speed_limit(kart) - kart.pace())
		kart.velocity += kart.forward() * minf(room, KICK * (0.7 if calm else 1.0))
	if kart == karts[0]:
		boosts += 1


## Angle from the nose to the way the road goes, positive to the right.
func _heading_error(kart: Kart) -> float:
	return kart.forward().angle_to(track.tangent_at(kart.metres))


func _recover(kart: Kart) -> void:
	# Pointing backwards or into a wall with the throttle down: help round.
	var off := _heading_error(kart)
	var stuck: bool = kart.pedal > 0.2 and (absf(off) > 1.9 or kart.wall and absf(kart.pace()) < 4.0 and absf(off) > 0.5)
	kart.lost = kart.lost + TICK if stuck else 0.0
	if kart.lost > 0.6:
		kart.yaw = wrapf(kart.yaw - clampf(off, -1.0, 1.0) * TICK * 3.4, -PI, PI)


func _follow_road(kart: Kart) -> void:
	var spot := track.locate(kart.pos, kart.metres)
	var moved := wrapf(spot.x - kart.metres, -track.length * 0.5, track.length * 0.5)
	kart.travel += moved
	kart.metres = spot.x
	kart.side = spot.y
	var ground := track.height_at(kart.metres, kart.side)
	if kart.flying:
		kart.climb -= GRAVITY * TICK
		kart.height += kart.climb * TICK
		kart.air_time += TICK
		if kart.height <= ground:
			kart.height = ground
			kart.flying = false
			if kart.air_time > 0.35:
				kart.cells = minf(CELLS, kart.cells + 0.5)
				_kick(kart, 0.6)
				if kart == karts[0]:
					landings += 1
			kart.climb = 0.0
		return
	# The road falls away faster than the kart does: it flies.
	var rise := (ground - kart.height) / TICK
	if ground < kart.height - 0.10:
		kart.flying = true
		kart.air_time = 0.0
		kart.height += kart.climb * TICK
		if kart == karts[0]:
			launches += 1
		return
	kart.climb = clampf(rise, -14.0, 14.0)
	kart.height = ground


func _take(kart: Kart, index: int) -> void:
	if kart.flying:
		return
	for i in track.pads.size():
		var pad := track.pads[i]
		if absf(kart.side - pad.y) < Track.PAD_HALF + 0.5 and absf(wrapf(kart.metres - pad.x, -track.length / 2, track.length / 2)) < Track.PAD_LENGTH / 2:
			if kart.boost < PAD_SECONDS * 0.6:
				_kick(kart, PAD_SECONDS)
				pad_glow[i] = 1.0
	if kart.cells >= CELLS:
		return
	for i in track.cans.size():
		var can := track.cans[i]
		if can_wait[i] <= 0.0 and absf(kart.side - can.y) < 1.9 and absf(wrapf(kart.metres - can.x, -track.length / 2, track.length / 2)) < 1.7:
			can_wait[i] = CAN_BACK
			kart.cells = minf(CELLS, kart.cells + 0.5)
			if index == 0:
				picked += 1


# ---- contact ----

func _touch() -> void:
	# Pairs first, then the walls, a few times over: nobody ends inside anything.
	for round_number in 4:
		var clean := true
		for i in karts.size():
			for j in range(i + 1, karts.size()):
				if _pair(karts[i], karts[j], round_number == 0):
					clean = false
		for kart in karts:
			_rail(kart, round_number == 0)
		if clean:
			break


func _weight(kart: Kart) -> float:
	return (1.25 if kart == karts[0] else 1.0) * (1.7 if kart.boost > 0.0 else 1.0)


## The shortest way out of an overlap of two karts, or zero.
static func overlap(a: Kart, b: Kart) -> Vector2:
	var gap := b.pos - a.pos
	if gap.length_squared() > 12.6:
		return Vector2.ZERO
	var fa := a.forward()
	var fb := b.forward()
	var ra := Vector2(-fa.y, fa.x)
	var rb := Vector2(-fb.y, fb.x)
	var least := INF
	var out := Vector2.ZERO
	for axis: Vector2 in [ra, fa, rb, fb]:
		var reach := absf(axis.dot(ra)) * BODY.x + absf(axis.dot(fa)) * BODY.y \
			+ absf(axis.dot(rb)) * BODY.x + absf(axis.dot(fb)) * BODY.y
		var deep := reach - absf(gap.dot(axis))
		if deep <= 0.0:
			return Vector2.ZERO
		if deep < least:
			least = deep
			out = axis * deep * (1.0 if gap.dot(axis) >= 0.0 else -1.0)
	return out


func _pair(a: Kart, b: Kart, hit: bool) -> bool:
	if absf(a.height - b.height) > 1.35:
		return false
	var out := overlap(a, b)
	if out == Vector2.ZERO:
		return false
	var share := _weight(b) / (_weight(a) + _weight(b))
	a.pos -= out * (share * 1.002)
	b.pos += out * ((1.0 - share) * 1.002)
	if not hit:
		return true
	var way := out.normalized()
	var closing := (a.velocity - b.velocity).dot(way)
	var way_a := a.forward()
	var beside := absf(way.dot(way_a)) < 0.6
	# A hit throws them apart. Leaning on each other still pushes a little, so
	# two karts side by side part instead of gluing together.
	var push := maxf(closing * 1.45, 0.0)
	if beside:
		push = maxf(push, minf(3.2, closing + 3.2))
	if push <= 0.0:
		return true
	a.velocity -= way * push * share
	b.velocity += way * push * (1.0 - share)
	if closing > 1.2:
		var strength := clampf(closing / 9.0, 0.0, 1.0)
		a.loose = maxf(a.loose, 0.10 + 0.25 * strength * share)
		b.loose = maxf(b.loose, 0.10 + 0.25 * strength * (1.0 - share))
		for kart: Kart in [a, b]:
			if kart != karts[0]:
				kart.dazed = maxf(kart.dazed, 0.25 + 0.6 * strength)
		if a == karts[0] and closing > 1.8:
			bumps += 1
			bump_force = strength
			bump_kart = karts.find(b)
			var middle := (a.pos + b.pos) * 0.5
			bump_at = Vector3(middle.x, a.height + 0.6, middle.y)
			if beside:
				a.cells = minf(CELLS, a.cells + 0.15)
	return true


func _rail(kart: Kart, hit: bool) -> void:
	var spot := track.locate(kart.pos, kart.metres)
	var way := track.tangent_at(spot.x)
	var right := Vector2(-way.y, way.x)
	var fwd := kart.forward()
	var reach := absf(fwd.dot(right)) * BODY.y + absf(fwd.dot(way)) * BODY.x
	var limit := track.width_at(spot.x) - reach
	var nose := _heading_error(kart)
	if hit and nose * kart.wall < 0.0 and (kart.pedal > 0.0 or kart.pace() > 4.0):
		# The rail turns the nose along itself, evenly, for as long as they touch.
		kart.yaw = wrapf(kart.yaw - nose * (1.0 - exp(-TICK * 10.0)), -PI, PI)
	if absf(spot.y) <= limit:
		if hit and absf(spot.y) < limit - 0.5:
			kart.wall = 0
		return
	var side := 1 if spot.y > 0.0 else -1
	kart.pos -= right * (spot.y - side * limit)
	var out := right * side
	var closing := kart.velocity.dot(out)
	var fresh := kart.wall == 0
	kart.wall = side
	if closing <= 0.0:
		return
	# Lose the part that goes into the wall, come off it a little, keep the rest.
	kart.velocity -= out * (closing + minf(2.4, closing * 0.32) if closing > 2.0 else closing)
	# Following a curved rail costs next to nothing; only a real blow does.
	kart.velocity -= way * kart.velocity.dot(way) * minf(0.22, closing * (0.011 if closing > 1.5 else 0.001))
	if fresh and closing > 3.0 and kart == karts[0]:
		scrapes += 1
		scrape_force = clampf(closing / 14.0, 0.0, 1.0)


# ---- the rivals' drivers ----

func _think(kart: Kart, index: int) -> void:
	var speed := maxf(4.0, kart.pace())
	var ahead := 7.0 + speed * 0.42
	var target := track.line_at(kart.metres + ahead) + kart.lane + 0.8 * sin(clock * 0.31 + kart.mood)
	var pace := track.pace_at(kart.metres + speed * 0.25) * (0.97 if index else 0.8)
	var room := track.width_at(kart.metres + ahead) - 1.9
	kart.slide = false
	kart.pedal = 1.0
	# Now and then a driver runs wide or lifts too early.
	kart.next_slip -= TICK
	if kart.next_slip <= 0.0 and index:
		if kart.slip <= 0.0:
			kart.slip = _luck.randf_range(0.7, 1.4)
			kart.slip_side = -signf(track.bend_at(kart.metres + ahead)) if absf(track.bend_at(kart.metres + ahead)) > 0.008 else 0.0
		kart.next_slip = _luck.randf_range(10.0, 24.0)
	if kart.slip > 0.0:
		kart.slip -= TICK
		if kart.slip_side:
			target = kart.slip_side * room
		else:
			kart.pedal = -0.1
	# Go round a slower kart on the side with more room; block nobody on purpose.
	var pressed := 0.0
	for other in karts:
		if other == kart or absf(other.height - kart.height) > 4.0:
			continue
		var gap := wrapf(other.metres - kart.metres, -track.length / 2, track.length / 2)
		if gap > 0.0 and gap < 16.0 and absf(other.side - kart.side) < 2.7 and other.pace() < kart.pace() + 1.5:
			var pass_side := 1.0 if other.side < 0.0 else -1.0
			if absf(other.side) < 2.0:
				pass_side = signf(kart.side - other.side) if absf(kart.side - other.side) > 0.3 else signf(sin(kart.mood * 5.0))
			target = other.side + pass_side * 3.3
			if gap < 4.0 and other.pace() < kart.pace():
				pressed = 1.0
		elif absf(gap) < 3.4 and absf(other.side - kart.side) < 3.0:
			# Side by side: hold the lane and lean a little.
			target = clampf(target, kart.side - 1.0, kart.side + 1.0)
	target = clampf(target, -room, room)
	if kart.dazed > 0.0:
		target = kart.side
		kart.pedal = minf(kart.pedal, 0.35)
	var aim := track.at(kart.metres + ahead, target)
	var error := kart.forward().angle_to(aim - kart.pos)
	# The steering that turns the kart on the arc through that point.
	var arc := 2.0 * sin(clampf(error, -1.3, 1.3)) / maxf(3.0, kart.pos.distance_to(aim))
	kart.wheel = clampf(arc * radius(speed) * 1.15, -1.0, 1.0)
	if speed > pace + 1.0:
		kart.pedal = minf(kart.pedal, -clampf((speed - pace) * 0.25, 0.1, 1.0))
	elif speed > pace:
		kart.pedal = minf(kart.pedal, 0.0)
	if pressed and kart.pedal > 0.0:
		kart.pedal = 0.4
	# Boost where the road is straight for long enough.
	kart.patience -= TICK
	if index and kart.patience <= 0.0 and kart.cells >= 1.0 and kart.slip <= 0.0 and kart.dazed <= 0.0 \
			and minf(track.pace_at(kart.metres + 25.0), track.pace_at(kart.metres + 60.0)) > 44.0:
		_burn(kart)
		kart.patience = _luck.randf_range(5.0, 11.0)


func _rank() -> void:
	for kart in karts:
		if kart.finished == 0 and kart.travel >= LAPS * track.length:
			_finishers += 1
			kart.finished = _finishers
	var mine := karts[0]
	if mine.finished:
		if phase == Phase.RACE:
			phase = Phase.DONE
			_time = clock
			place = mine.finished
		return
	var ahead := 1
	for i in range(1, karts.size()):
		ahead += int(karts[i].finished > 0 or karts[i].travel > mine.travel)
	if ahead < place:
		overtakes += 1
	place = ahead


## What the player reads: it stands still from the finish line on.
func time() -> float:
	return _time if _time >= 0.0 else maxf(0.0, clock)


func lap() -> int:
	return clampi(floori(karts[0].travel / track.length) + 1, 1, LAPS)


## Sixths of the race done, for the progress bar.
func sector() -> int:
	return clampi(floori(karts[0].travel / track.length * Track.SECTORS), 0, LAPS * Track.SECTORS)


# ---- poses for the picture ----

func _settle(kart: Kart, delta: float) -> void:
	var fwd := kart.forward()
	var way := track.tangent_at(kart.metres)
	var with := fwd.dot(way)
	var over := way.cross(fwd)
	var slope := track.slope_at(kart.metres)
	var bank := track.bank_at(kart.metres)
	var pitch := atan(slope * with - bank * over)
	var roll := -atan(bank * with + slope * over)
	if kart.flying:
		pitch = clampf(kart.climb * 0.018, -0.22, 0.26)
		roll = 0.0
	var soft := 1.0 - exp(-delta * (16.0 if not kart.flying else 5.0)) if delta < 1.0 else 1.0
	var pose := kart.now
	pose.at = Vector3(kart.pos.x, kart.height, kart.pos.y)
	pose.yaw = kart.yaw
	pose.pitch = lerpf(pose.pitch, pitch, soft)
	pose.roll = lerpf(pose.roll, roll, soft)
	var nose := 0.0
	if kart.drift:
		nose = kart.drift * (0.26 + 0.08 * kart.steer * kart.drift)
	pose.slide = lerpf(pose.slide, nose, 1.0 - exp(-delta * 9.0)) if delta < 1.0 else 0.0
	pose.steer = kart.steer
	if delta < 1.0:
		pose.spin += kart.pace() * delta / (0.265 * SIZE)


func _look(delta: float) -> void:
	var kart := karts[0]
	# Follow the way the kart travels, not the way it points: a slide shows its
	# side, and a tap on the wheel does not swing the whole picture.
	var travel := kart.forward()
	if kart.velocity.length() > 5.0 and kart.pace() > 0.0:
		travel = travel.lerp(kart.velocity.normalized(), 0.6).normalized()
	var heading := atan2(-travel.x, -travel.y)
	var snap := delta >= 1.0
	lens.yaw = heading if snap else lens.yaw + angle_difference(lens.yaw, heading) * (1.0 - exp(-delta * 7.5))
	var ground := track.height_at(kart.metres, kart.side) - track.ramp(kart.metres)
	var stand := lerpf(ground, kart.height, 0.62 if kart.height > ground else 1.0)
	_lens_height = stand if snap else lerpf(_lens_height, stand, 1.0 - exp(-delta * 9.0))
	var slope := track.slope_at(kart.metres + 6.0) if track.ramp(kart.metres + 6.0) == 0.0 else _lens_slope
	_lens_slope = slope if snap else lerpf(_lens_slope, slope, 1.0 - exp(-delta * 3.2))
	var strength := 0.35 if calm else 1.0
	var quick := clampf(kart.velocity.length() / TOP, 0.0, 1.4)
	_lens_back = 0.0 if snap else lerpf(_lens_back, kart.surge, 1.0 - exp(-delta * 7.0))
	var back := 6.9 + 0.7 * minf(1.0, quick) + 1.5 * _lens_back * strength
	var flat := Vector2(-sin(lens.yaw), -cos(lens.yaw))
	var spot := kart.pos - flat * back
	lens.at = Vector3(spot.x, _lens_height + 3.25 - _lens_slope * back * 0.8, spot.y)
	lens.pitch = -0.20 + atan(_lens_slope) * 0.8
	var fov := 62.0 + 5.0 * minf(1.0, quick) + 15.0 * _lens_back * strength
	lens.fov = fov if snap else lerpf(lens.fov, fov, 1.0 - exp(-delta * 12.0))


## The camera between the last two ticks of the host, always level.
func lens_pose(weight: float) -> Transform3D:
	var yaw := lerp_angle(lens_was.yaw, lens.yaw, weight)
	var pitch := lerpf(lens_was.pitch, lens.pitch, weight)
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), lens_was.at.lerp(lens.at, weight))


func lens_fov(weight: float) -> float:
	return lerpf(lens_was.fov, lens.fov, weight)


func kart_pose(index: int, weight: float) -> Transform3D:
	var a := karts[index].was
	var b := karts[index].now
	var axes := Basis(Vector3.UP, lerp_angle(a.yaw, b.yaw, weight)) \
		* Basis(Vector3.RIGHT, lerpf(a.pitch, b.pitch, weight)) * Basis(Vector3.BACK, lerpf(a.roll, b.roll, weight))
	return Transform3D(axes, a.at.lerp(b.at, weight))
