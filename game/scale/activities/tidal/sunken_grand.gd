extends "res://game/scale/activities/tidal/trials.gd"
## Site 2: The Sunken Grand. Pilot a miniature sub (W / S thrust, A / D turn)
## through a drowned hotel. Collect three brass room keys to lift the front
## desk grille, grab the hotel bell with the claw (Space) and bring it back to
## the dock. Hard scrapes and jellyfish stings cost hull; four hull plates.
## Plan coordinates: x east, y south (the view maps y to world +Z).

const CELL := 2.4
const MAP: Array[String] = [
	"###############",
	"#...#..2..#...#",
	"#.1.#.....#.3.#",
	"#...#..c..#...#",
	"#...#.....#...#",
	"##.###...###.##",
	"#.............#",
	"#.p..p...p..p.#",
	"#.............#",
	"######...#G####",
	"######...#.b..#",
	"######...#....#",
	"######.S.######",
	"###############",
]
const SUB_R := 0.5
const THRUST := 5.6
const REVERSE := 3.0
const TOP_SPEED := 4.4
const LADEN_SPEED := 3.6
const TURN := 2.3
const SCRAPE := 2.6
const HULL := 4
const PILLAR_R := 0.55
const CHANDELIER_R := 1.05
const JELLY_R := 0.6
const KEY_REACH := 1.1
const BELL_R := 0.45
const CLAW_REACH := 1.7
const DOCK_REACH := 1.4
const SUBSTEP := 1.0 / 120.0

var sub := Vector2.ZERO
var heading := 0.0
var vel := Vector2.ZERO
var hull := HULL
var keys: Array[bool] = [false, false, false]
var gate_open := false
var carrying := false
## 0..1 claw snap animation, bounded.
var claw := 0.0
## 0..1 grille lift animation for the view.
var gate_lift := 0.0
var jelly_clock := 0.0
var throttle := 0.0
var _hit_cool := 0.0
var _sting_cool := 0.0
var _solid := {}
var _pillars: Array[Vector2] = []
var _key_spots: Array[Vector2] = []
var _bell_spot := Vector2.ZERO
var _dock := Vector2.ZERO
var _chandelier := Vector2.ZERO
var _gate_cell := Vector2i.ZERO


func _scan() -> void:
	_solid.clear()
	_pillars.clear()
	_key_spots = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for r in MAP.size():
		var row: String = MAP[r]
		for c in row.length():
			var ch := row[c]
			var at := cell_centre(c, r)
			match ch:
				"#":
					_solid[Vector2i(c, r)] = true
				"p":
					_pillars.append(at)
				"c":
					_chandelier = at
				"1", "2", "3":
					_key_spots[ch.to_int() - 1] = at
				"b":
					_bell_spot = at
				"S":
					_dock = at
				"G":
					_gate_cell = Vector2i(c, r)


func reset() -> void:
	super.reset()
	if _solid.is_empty():
		_scan()
	goal = 5
	sub = _dock + Vector2(0.0, -0.2)
	heading = 0.0
	vel = Vector2.ZERO
	hull = HULL
	keys = [false, false, false]
	gate_open = false
	carrying = false
	claw = 0.0
	gate_lift = 0.0
	throttle = 0.0
	jelly_clock = 0.0
	_hit_cool = 0.0
	_sting_cool = 1.0
	say("Find three brass room keys to open the front desk", 4.0)


static func cell_centre(c: int, r: int) -> Vector2:
	return Vector2((float(c) - 7.0) * CELL, (float(r) - 7.0) * CELL)


func forward() -> Vector2:
	return Vector2(sin(heading), -cos(heading))


func key_spot(i: int) -> Vector2:
	return _key_spots[i]


func bell_spot() -> Vector2:
	return _bell_spot


func dock_spot() -> Vector2:
	return _dock


func gate_cell() -> Vector2i:
	return _gate_cell


func keys_found() -> int:
	var n := 0
	for k in keys:
		if k:
			n += 1
	return n


func solid(c: int, r: int) -> bool:
	if r < 0 or r >= MAP.size() or c < 0 or c >= MAP[0].length():
		return true
	var cell := Vector2i(c, r)
	if cell == _gate_cell:
		return not gate_open
	return _solid.has(cell)


func jelly_count() -> int:
	return 3


func jelly_pos(i: int) -> Vector2:
	var t := jelly_clock
	match i:
		0:
			var a := t * TAU / 9.0
			return _chandelier + Vector2(cos(a), sin(a)) * 3.2
		1:
			var s := pingpong(t / 6.0, 1.0)
			return Vector2(lerpf(-10.0, 10.0, smoothstep(0.0, 1.0, s)), -2.4 + sin(t * 0.8) * 0.5)
		_:
			var s := pingpong(t / 3.5, 1.0)
			return Vector2(sin(t * 0.6) * 1.3, lerpf(4.8, 9.4, smoothstep(0.0, 1.0, s)))


func idle(dt: float) -> void:
	jelly_clock = fmod(jelly_clock + dt * (0.7 if reduced else 1.0), 1260.0)
	claw = maxf(0.0, claw - dt * 2.5)
	gate_lift = move_toward(gate_lift, 1.0 if gate_open else 0.0, dt * 0.8)
	if won or failed:
		vel *= exp(-2.0 * dt)
		sub += vel * dt
		throttle = 0.0


func step(dt: float, axis: Vector2, _twist: float, _hold: bool) -> void:
	idle(dt)
	_hit_cool = maxf(0.0, _hit_cool - dt)
	_sting_cool = maxf(0.0, _sting_cool - dt)
	throttle = axis.y
	var left := dt
	while left > 0.0:
		var h := minf(left, SUBSTEP)
		_physics(h, axis)
		left -= h
		if won or failed:
			return
	_pickups()


func _physics(h: float, axis: Vector2) -> void:
	var fwd := forward()
	var speed_share := clampf(vel.length() / TOP_SPEED, 0.0, 1.0)
	heading = wrapf(heading + axis.x * TURN * (1.0 - 0.3 * speed_share) * h, -PI, PI)
	fwd = forward()
	if axis.y > 0.0:
		vel += fwd * THRUST * axis.y * h
	elif axis.y < 0.0:
		vel += fwd * REVERSE * axis.y * h
	# Keel: sideways drift damps quickly, forward glide lingers.
	var along := vel.dot(fwd)
	var side := vel - fwd * along
	side *= exp(-4.0 * h)
	along *= exp(-1.2 * h)
	vel = fwd * along + side
	var top := LADEN_SPEED if carrying else TOP_SPEED
	if vel.length() > top:
		vel = vel.normalized() * top
	sub += vel * h
	_collide_walls()
	for p in _pillars:
		_collide_circle(p, PILLAR_R)
	_collide_circle(_chandelier, CHANDELIER_R)
	if not carrying and not won:
		_collide_circle(_bell_spot, BELL_R)
	if not failed and _sting_cool <= 0.0 and _hit_cool <= 0.0:
		for i in jelly_count():
			var j := jelly_pos(i)
			var rel := sub - j
			if rel.length() < JELLY_R + SUB_R:
				_sting_cool = 1.4
				var n := rel.normalized() if rel.length() > 0.001 else -forward()
				vel = n * 3.4
				_damage("Jellyfish sting!")
				break


func _collide_walls() -> void:
	var c0 := int(floor(sub.x / CELL + 7.0 + 0.5))
	var r0 := int(floor(sub.y / CELL + 7.0 + 0.5))
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			var c := c0 + dc
			var r := r0 + dr
			if not solid(c, r):
				continue
			var centre := cell_centre(c, r)
			var half := CELL * 0.5
			var closest := Vector2(clampf(sub.x, centre.x - half, centre.x + half), clampf(sub.y, centre.y - half, centre.y + half))
			var rel := sub - closest
			var d := rel.length()
			if d >= SUB_R:
				continue
			var n: Vector2
			if d > 0.0001:
				n = rel / d
			else:
				var out := sub - centre
				n = Vector2(signf(out.x), 0.0) if absf(out.x) > absf(out.y) else Vector2(0.0, signf(out.y))
				if n == Vector2.ZERO:
					n = -forward()
				closest = centre + n * half
			sub = closest + n * SUB_R
			_impact(n)


func _collide_circle(centre: Vector2, radius: float) -> void:
	var rel := sub - centre
	var reach := radius + SUB_R
	var d := rel.length()
	if d >= reach:
		return
	var n := rel / d if d > 0.0001 else -forward()
	sub = centre + n * reach
	_impact(n)


func _impact(n: Vector2) -> void:
	var into := -vel.dot(n)
	if into <= 0.0:
		return
	vel += n * into * 1.35
	if into > SCRAPE and _hit_cool <= 0.0:
		_damage("Scrape! Ease off near the walls")
	elif into > 1.0:
		tick()


func _damage(what: String) -> void:
	# The sting impulse exceeds SCRAPE. A wall behind the sub must not
	# charge a second hull plate before the pilot can steer again.
	_hit_cool = 1.0
	hull -= 1
	tick()
	flash = 0.4
	if hull <= 0:
		hull = 0
		failed = true
		carrying = false
		say("Hull breached: press R or Space to relaunch", 6.0)
	else:
		say("%s  Hull %d / %d" % [what, hull, HULL], 2.2)


func _pickups() -> void:
	for i in keys.size():
		if not keys[i] and sub.distance_to(_key_spots[i]) < KEY_REACH:
			keys[i] = true
			score += 1
			tick()
			if keys_found() >= keys.size():
				gate_open = true
				say("All keys found: the front desk grille is lifting", 3.2)
			else:
				say("Brass room key %d / 3" % keys_found(), 2.2)
	if carrying and sub.distance_to(_dock) < DOCK_REACH:
		carrying = false
		score += 1
		won = true
		say("The hotel bell is home", 4.0)


func press() -> void:
	if won or failed:
		return
	claw = 1.0
	tick()
	if carrying:
		say("The bell is secured: head back to the dock", 2.0)
		return
	var to_bell := _bell_spot - sub
	if gate_open and to_bell.length() < CLAW_REACH and to_bell.normalized().dot(forward()) > 0.2:
		carrying = true
		score += 1
		say("Bell recovered! Bring it back to the dock", 3.0)
	elif gate_open and to_bell.length() < CLAW_REACH * 1.6:
		say("Face the bell and get closer", 1.6)
	elif not gate_open and to_bell.length() < CLAW_REACH * 2.2:
		say("The grille is locked: %d / 3 keys" % keys_found(), 1.8)
	else:
		say("The claw snaps at empty water", 1.2)
