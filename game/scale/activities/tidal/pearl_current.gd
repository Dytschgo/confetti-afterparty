extends "res://game/scale/activities/tidal/trials.gd"
## Site 1: Pearl Current. A glass tank with a brass jet carriage on its floor.
## Slide the carriage (A / D), swing the nozzle (Q / E) and hold Space to
## spray. Lift the pearl into three breathing shells, one layout at a time.
## Side-view plane: x across the tank, y up from the sand.

const LEFT := -4.2
const RIGHT := 4.2
const FLOOR := 0.0
const CEILING := 5.2
const PEARL_R := 0.2
const NOZZLE_Y := 0.28
# Tank coordinates measure height above the sand, unlike screen-space Y.
const TANK_UP := Vector2(0, 1)
const CARRIAGE_LIMIT := 3.8
const START_X := -3.3
const CARRIAGE_SPEED := 3.2
const SWING_LIMIT := 1.05
const SWING_SPEED := 1.7
const GRAVITY := 2.6
const DRAG := 1.15
const JET_POWER := 14.5
const JET_REACH := 4.9
## The jet is modelled from a virtual source inside the carriage so a pearl
## resting on the sand directly above the nozzle is still pushed.
const SOURCE_DEPTH := 0.35
const MOUTH_R := 0.42
const CAPTURE_SPEED := 3.2
const CELEBRATE := 1.5
const SUBSTEP := 1.0 / 120.0

## Each layout: shelves [Rect2], rocks [Vector3 x,y,r], shell Vector2, breathing
## period (0 = always open), open share, current band Rect2 and push Vector2.
const LAYOUTS: Array[Dictionary] = [
	{
		"title": "Low ledge",
		"shelves": [Rect2(1.8, 1.08, 1.6, 0.24)],
		"rocks": [],
		"shell": Vector2(2.6, 1.32),
		"period": 0.0, "open": 1.0,
		"band": Rect2(), "push": Vector2.ZERO,
	},
	{
		"title": "Coral arch",
		"shelves": [Rect2(-4.2, 2.86, 2.3, 0.24)],
		"rocks": [Vector3(-0.7, 2.25, 0.55), Vector3(0.45, 1.45, 0.48), Vector3(-1.8, 0.45, 0.55)],
		"shell": Vector2(-3.15, 3.1),
		"period": 5.0, "open": 0.66,
		"band": Rect2(), "push": Vector2.ZERO,
	},
	{
		"title": "Crown shelf",
		"shelves": [Rect2(-0.2, 3.98, 1.6, 0.22)],
		"rocks": [Vector3(-1.7, 3.0, 0.45), Vector3(2.6, 2.0, 0.5)],
		"shell": Vector2(0.6, 4.2),
		"period": 4.4, "open": 0.62,
		"band": Rect2(-4.2, 2.35, 8.4, 0.8), "push": Vector2(1.7, 0.0),
	},
]

var level := 0
var carriage := START_X
var swing := 0.0
var spraying := false
var pressure := 0.0
var pearl := Vector2.ZERO
var pearl_vel := Vector2.ZERO
var pearl_spin := 0.0
var shell_clock := 0.0
var celebrate := 0.0
var in_shell := false
var bounces := 0
var _bump_cool := 0.0
var _closed_hint := 0.0


func reset() -> void:
	super.reset()
	goal = LAYOUTS.size()
	level = 0
	shell_clock = 0.0
	bounces = 0
	_load_round()
	say("Hold Space and aim right with E, then follow with D", 4.0)


func _load_round() -> void:
	in_shell = false
	celebrate = 0.0
	_bump_cool = 0.0
	_closed_hint = 0.0
	fetch_pearl(false)


## F resets the shot, never an earned shell. A far-away carriage or a
## pressurised nozzle from the last shot made repeat attempts unpredictable.
func fetch_pearl(announce := true) -> void:
	if in_shell or won:
		return
	carriage = START_X
	swing = 0.0
	spraying = false
	pressure = 0.0
	pearl = Vector2(START_X, PEARL_R)
	pearl_vel = Vector2.ZERO
	if announce:
		tick()
		say("Pearl and nozzle reset   ·   Shells kept", 1.6)


func layout() -> Dictionary:
	return LAYOUTS[mini(level, LAYOUTS.size() - 1)]


func shell_pos() -> Vector2:
	return layout()["shell"]


## 0 closed .. 1 fully open.
func shell_open() -> float:
	var l := layout()
	var period: float = l["period"]
	if period <= 0.0 or in_shell:
		return 1.0
	var share: float = l["open"]
	var phase := fmod(shell_clock, period) / period
	# Open for `share` of the cycle with soft half-second hinges at each end.
	var edge := 0.5 / period
	if phase < share:
		return clampf(minf(phase / edge, (share - phase) / edge), 0.0, 1.0)
	return 0.0


func nozzle() -> Vector2:
	return Vector2(carriage, NOZZLE_Y)


func jet_dir() -> Vector2:
	return Vector2(sin(swing), cos(swing))


func press() -> void:
	spraying = true


func release() -> void:
	spraying = false


func idle(dt: float) -> void:
	shell_clock = fmod(shell_clock + dt, 600.0)
	pressure = maxf(0.0, pressure - dt * 4.0)


func step(dt: float, axis: Vector2, twist: float, hold: bool) -> void:
	spraying = hold
	shell_clock = fmod(shell_clock + dt, 600.0)
	_bump_cool = maxf(0.0, _bump_cool - dt)
	_closed_hint = maxf(0.0, _closed_hint - dt)
	carriage = clampf(carriage + axis.x * CARRIAGE_SPEED * dt, -CARRIAGE_LIMIT, CARRIAGE_LIMIT)
	swing = clampf(swing + twist * SWING_SPEED * dt, -SWING_LIMIT, SWING_LIMIT)
	pressure = clampf(pressure + (dt * 4.5 if spraying else -dt * 4.0), 0.0, 1.0)
	if in_shell:
		celebrate -= dt
		pearl = pearl.lerp(shell_pos() + Vector2(0.0, 0.1), 1.0 - exp(-10.0 * dt))
		if celebrate <= 0.0:
			level += 1
			_load_round()
			say("Shell %d / %d: %s" % [level + 1, goal, String(layout()["title"])], 2.6)
		return
	var left := dt
	while left > 0.0:
		var h := minf(left, SUBSTEP)
		_physics(h)
		left -= h
		if in_shell:
			break


## Force the jet applies at a point, for physics and the view's bubble stream.
func jet_force(at: Vector2) -> Vector2:
	if pressure <= 0.0:
		return Vector2.ZERO
	var dir := jet_dir()
	var rel := at - (nozzle() - dir * SOURCE_DEPTH)
	var along := rel.dot(dir)
	if along <= 0.0 or along >= JET_REACH:
		return Vector2.ZERO
	var side := rel.x * dir.y - rel.y * dir.x
	var width := 0.3 + along * 0.17
	if absf(side) >= width:
		return Vector2.ZERO
	var k := (1.0 - along / JET_REACH) * (1.0 - absf(side) / width)
	var spread := Vector2(dir.y, -dir.x) * signf(side) * 2.2 * k
	return (dir * JET_POWER * (0.35 + 0.65 * k) * (1.0 - along / JET_REACH * 0.4) + spread) * pressure


func _physics(h: float) -> void:
	var l := layout()
	var force := Vector2(0.0, -GRAVITY) + jet_force(pearl)
	var band: Rect2 = l["band"]
	if band.size.x > 0.0 and band.has_point(pearl):
		var push: Vector2 = l["push"]
		force += push
	pearl_vel += force * h
	pearl_vel *= exp(-DRAG * h)
	pearl += pearl_vel * h
	pearl_spin += pearl_vel.x * h / PEARL_R
	# Tank glass and sand.
	if pearl.x < LEFT + PEARL_R:
		pearl.x = LEFT + PEARL_R
		_bounce(Vector2.RIGHT, 0.45)
	elif pearl.x > RIGHT - PEARL_R:
		pearl.x = RIGHT - PEARL_R
		_bounce(Vector2.LEFT, 0.45)
	if pearl.y > CEILING - PEARL_R:
		pearl.y = CEILING - PEARL_R
		_bounce(-TANK_UP, 0.3)
	if pearl.y < FLOOR + PEARL_R:
		pearl.y = FLOOR + PEARL_R
		_bounce(TANK_UP, 0.25)
		if pearl_vel.y < 0.01:
			pearl_vel.y = 0.0
		pearl_vel.x *= exp(-1.6 * h)
	# The shell: an open mouth catches a slow pearl, a closed one bounces it.
	# Judge speed before the supporting shelf damps a fast drop into capture.
	var shell := shell_pos()
	var mouth := shell + Vector2(0.0, 0.12)
	var open := shell_open()
	var fast_skim := false
	if pearl.distance_to(mouth) < MOUTH_R:
		if open >= 0.6 and pearl_vel.length() < CAPTURE_SPEED:
			_capture()
			return
		elif open < 0.6:
			_collide_circle(shell + Vector2(0.0, 0.1), 0.36, 0.55)
			if _closed_hint <= 0.0:
				_closed_hint = 2.0
				say("The shell is shut: wait for it to open", 1.8)
		else:
			fast_skim = true
			if _closed_hint <= 0.0:
				_closed_hint = 1.6
				say("Too fast: let the pearl settle in", 1.6)
	elif open < 0.6:
		_collide_circle(shell + Vector2(0.0, 0.1), 0.36, 0.55)
	for item in l["shelves"]:
		var shelf: Rect2 = item
		_collide_rect(shelf, h)
	for item in l["rocks"]:
		var rock: Vector3 = item
		_collide_circle(Vector2(rock.x, rock.y), rock.z, 0.5)
	if fast_skim:
		return


func _capture() -> void:
	in_shell = true
	pearl_vel = Vector2.ZERO
	pearl = shell_pos() + Vector2(0.0, 0.1)
	spraying = false
	score += 1
	tick()
	if score >= goal:
		won = true
		say("All three shells hold their pearl", 4.0)
	else:
		celebrate = CELEBRATE
		say("Pearl home! Shell %d / %d" % [score, goal], 2.0)


func _bounce(normal: Vector2, keep: float) -> void:
	var into := pearl_vel.dot(normal)
	if into < 0.0:
		pearl_vel -= normal * into * (1.0 + keep)
		if -into > 1.4 and _bump_cool <= 0.0:
			_bump_cool = 0.25
			bounces += 1
			tick()


func _collide_circle(centre: Vector2, radius: float, keep: float) -> void:
	var rel := pearl - centre
	var reach := radius + PEARL_R
	var d := rel.length()
	if d >= reach:
		return
	var n := rel / d if d > 0.0001 else TANK_UP
	pearl = centre + n * reach
	_bounce(n, keep)


func _collide_rect(rect: Rect2, h: float) -> void:
	var closest := Vector2(clampf(pearl.x, rect.position.x, rect.end.x), clampf(pearl.y, rect.position.y, rect.end.y))
	var rel := pearl - closest
	var d := rel.length()
	if d >= PEARL_R:
		return
	var n: Vector2
	if d > 0.0001:
		n = rel / d
	else:
		# Centre inside the shelf: leave by the nearest face.
		var up := rect.end.y - pearl.y
		var down := pearl.y - rect.position.y
		var to_left := pearl.x - rect.position.x
		var to_right := rect.end.x - pearl.x
		var least := minf(minf(up, down), minf(to_left, to_right))
		if least == up:
			n = TANK_UP
			closest = Vector2(pearl.x, rect.end.y)
		elif least == down:
			n = -TANK_UP
			closest = Vector2(pearl.x, rect.position.y)
		elif least == to_left:
			n = Vector2.LEFT
			closest = Vector2(rect.position.x, pearl.y)
		else:
			n = Vector2.RIGHT
			closest = Vector2(rect.end.x, pearl.y)
	pearl = closest + n * PEARL_R
	_bounce(n, 0.3)
	if n.y > 0.7:
		pearl_vel.x *= exp(-1.6 * h)
