extends RefCounted
## The moving pictures that explain the three games of the Orbital Pavilion.
const Show := preload("res://ui/show.gd")
const P := Show.P
const SPACE := Color("0b1030")
const ICE := Color("61eaff")
const LANES := [70.0, 145.0, 220.0]
const HIT := Color("37e8a2")


static func cards(site: int) -> Array:
	return [
		[[ice_aim, "Shoot the gold one", 3.4, 0.56], [ice_line, "Before it lands", 3.4, 0.5]],
		[[snap, "Snap inside the arc", 3.4, 0.62], [snap_pairs, "Outer, then inner", 4.0, 0.7]],
		[[comet_hold, "Hold to rise", 4.0, 0.3], [comet_beacon, "Through the beacon", 4.0, 0.55]],
	][site]


static func _stars(on: CanvasItem) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), SPACE)
	for i in 40:
		Show.disc(on, Vector2(290.0 * fmod(i * 0.61803 + 0.1, 1.0), 196.0 * fmod(i * 0.75488 + 0.35 * sin(i), 1.0)), 0.8 + 0.5 * (i % 3), Color(1, 1, 1, 0.25 + 0.15 * (i % 4)))


# --- Crystal Breaker ----------------------------------------------------------

static func _crystal(on: CanvasItem, at: Vector2, gold: bool) -> void:
	if gold:
		Show.Glow.glow(on, at, 42.0, Color(P.AMBER, 0.8))
	var lit := Color("ffe9a0") if gold else Color("6b7896")
	var dark := Color("e8932f") if gold else Color("323b58")
	Show.shape(on, at, [Vector2(0, -22), Vector2(15, -4), Vector2(0, 24), Vector2(-15, -4)], dark, 1.0, 0.0, lit)
	Show.shape(on, at, [Vector2(0, -22), Vector2(0, 24), Vector2(-15, -4)], lit)
	if not gold:
		Show.Glow.lock(on, at, 6.0, P.IVORY)


static func _ship(on: CanvasItem, at: Vector2) -> void:
	Show.shape(on, at, [Vector2(-5, 14), Vector2(0, 28), Vector2(5, 14)], ICE)
	Show.shape(on, at, [Vector2(0, -20), Vector2(8, 2), Vector2(24, 14), Vector2(0, 12), Vector2(-24, 14), Vector2(-8, 2)], P.IVORY, 1.0, 0.0, P.BRASS)
	Show.disc(on, at + Vector2(0, -2), 3.6, ICE)


## Teach the aimed shot on a pad or when a key replaces the pointer.
static func _fire_key() -> String:
	return "Space" if Show.Controls.pad_active or Show.Controls.bound("attack") > 0 else "LMB"


static func ice_aim(on: Show, t: float) -> void:
	_stars(on)
	var y := lerpf(30, 62, minf(t / 0.6, 1.0))
	var x := lerpf(LANES[1], LANES[2], Show.ease_in(t, 0.18, 0.4))
	var shot := Show.during(t, 0.54, 0.68)
	for i in 3:
		if i == 2 and t > 0.58:
			continue
		_crystal(on, Vector2(LANES[i], y), i == 2)
	on.draw_line(Vector2(x - 30, 118), Vector2(x - 30, y), Color(ICE, 0.35), 2.0, true)
	on.draw_line(Vector2(x + 30, 118), Vector2(x + 30, y), Color(ICE, 0.35), 2.0, true)
	if shot:
		on.draw_line(Vector2(x, 116), Vector2(x, y), Color(ICE, 0.4), 12.0, true)
		on.draw_line(Vector2(x, 116), Vector2(x, y), Color.WHITE, 4.0, true)
	Show.burst(on, Vector2(LANES[2], 60), (t - 0.56) / 0.34, 46.0)
	_ship(on, Vector2(x, 134))
	Show.keys(on, Vector2(48, 174), ["A", "D"], ["D"] if Show.during(t, 0.16, 0.4) else [])
	on.action(Vector2(254, 170), _fire_key(), Show.during(t, 0.52, 0.66))


static func ice_line(on: Show, t: float) -> void:
	_stars(on)
	var near := Show.ease_in(t, 0.2, 0.5)
	var y := lerpf(28, 96, minf(t / 0.52, 1.0))
	for x: float in LANES:
		Show.dashes(on, Vector2(x - 30, 118), Vector2(x + 30, 118), P.CORAL.lerp(ICE, 1.0 - near), 3.0)
	if t < 0.54:
		_crystal(on, Vector2(LANES[1], y), true)
		if near > 0.2:
			Show.ring(on, Vector2(LANES[1], y), 32.0, P.CORAL, 3.0, 1.0 - t / 0.54)
	if Show.during(t, 0.5, 0.64):
		on.draw_line(Vector2(LANES[1], 130), Vector2(LANES[1], 96), Color.WHITE, 5.0, true)
	Show.burst(on, Vector2(LANES[1], 92), (t - 0.53) / 0.34, 54.0)
	_ship(on, Vector2(LANES[1], 146))
	Show.verdict(on, Vector2(LANES[1], 60), (t - 0.66) / 0.14)
	on.action(Vector2(254, 168), _fire_key(), Show.during(t, 0.48, 0.62))


# --- Corona Snap --------------------------------------------------------------

static func _sun(on: CanvasItem, at: Vector2) -> void:
	Show.Glow.glow(on, at, 80.0, Color(P.AMBER, 0.55))
	Show.disc(on, at, 34.0, Color("ffb13d"))
	Show.disc(on, at + Vector2(-8, 0), 32.0, Color("2a3150"))
	for spot: Vector3 in [Vector3(-18, -8, 6), Vector3(-2, 10, 8), Vector3(-10, 18, 4), Vector3(4, -14, 5)]:
		Show.disc(on, at + Vector2(spot.x, spot.y), spot.z, Color("1c2140"))


## A ring with its lit arc and the hand running round it.
static func _dial(on: CanvasItem, at: Vector2, r: float, goal: float, hand: float, inside: bool, done := false) -> void:
	on.draw_arc(at, r, 0, TAU, 72, HIT if done else Color(P.BRASS, 0.75), 4.0, true)
	if done:
		return
	on.draw_arc(at, r, goal - 0.36, goal + 0.36, 20, HIT if inside else Color("1fb8a8"), 13.0, true)
	var p := at + Vector2.from_angle(hand) * r
	Show.shape(on, p, [Vector2(-13, 0), Vector2(0, -7), Vector2(13, 0), Vector2(0, 7)], P.AMBER, 1.0, hand, P.IVORY)
	if inside:
		Show.ring(on, p, 18.0, HIT, 2.0)


static func snap(on: Show, t: float) -> void:
	_stars(on)
	var hub := Vector2(130, 98)
	_sun(on, hub)
	var goal := -0.55
	var hand := lerpf(goal - 3.6, goal, minf(t / 0.6, 1.0))
	var done := t > 0.68
	_dial(on, hub, 78.0, goal, hand, absf(hand - goal) < 0.36, done)
	Show.ripple(on, hub + Vector2.from_angle(goal) * 78.0, (t - 0.64) / 0.2, HIT)
	Show.verdict(on, hub + Vector2.from_angle(goal) * 78.0, (t - 0.68) / 0.14)
	on.action(Vector2(256, 164), "LMB", Show.during(t, 0.6, 0.74))


static func snap_pairs(on: Show, t: float) -> void:
	_stars(on)
	var hub := Vector2(130, 98)
	_sun(on, hub)
	var one := -0.55
	var two := 2.3
	var first := t > 0.4
	var both := t > 0.82
	_dial(on, hub, 82.0, one, lerpf(one - 2.4, one, minf(t / 0.36, 1.0)), Show.during(t, 0.31, 0.4), first)
	if first:
		_dial(on, hub, 58.0, two, lerpf(two + 2.6, two, minf((t - 0.4) / 0.38, 1.0)), Show.during(t, 0.73, 0.82), both)
	else:
		on.draw_arc(hub, 58.0, 0, TAU, 60, Color(P.STEEL, 0.3), 3.0, true)
	Show.burst(on, hub, (t - 0.82) / 0.18, 90.0)
	on.action(Vector2(256, 164), "LMB", Show.during(t, 0.35, 0.45) or Show.during(t, 0.78, 0.88))


# --- Comet Surf ---------------------------------------------------------------

static func _comet(on: CanvasItem, path: Callable, k: float) -> void:
	for i in range(14, 0, -1):
		var back := k - i * 0.016
		if back > 0.0:
			Show.disc(on, path.call(back), 7.5 - i * 0.42, Color(ICE, 0.5 - i * 0.03))
	Show.disc(on, path.call(k), 8.0, Color.WHITE)


static func _beacon(on: CanvasItem, at: Vector2, lit: bool) -> void:
	if lit:
		Show.Glow.glow(on, at, 50.0, Color(HIT, 0.7))
	on.draw_set_transform(at, 0.0, Vector2(0.45, 1.0))
	Show.ring(on, Vector2.ZERO, 30.0, HIT if lit else P.AMBER, 6.0)
	on.draw_set_transform(Vector2.ZERO)


static func comet_hold(on: Show, t: float) -> void:
	_stars(on)
	var path := func(k: float) -> Vector2: return Vector2(20 + 250 * k, 82 - 44 * sin(k * TAU))
	for i in 24:
		Show.disc(on, path.call(i / 23.0), 1.6, Color(P.IVORY, 0.35))
	var up := cos(t * TAU) > 0.0
	_comet(on, path, t)
	var at: Vector2 = path.call(t)
	Show.arrow(on, at + Vector2(0, -16 if up else 16), at + Vector2(0, -40 if up else 40), HIT if up else P.AMBER, 3.0)
	on.action(Vector2(120, 168), "LMB", up, "Space")


static func comet_beacon(on: Show, t: float) -> void:
	_stars(on)
	var path := func(k: float) -> Vector2: return Vector2(24 + 250 * k, 112 - 64 * sin(k * PI * 0.6))
	var gate: Vector2 = path.call(0.88)
	for star: Array in [[Vector2(118, 116), 24.0, Color("3f8cff")], [Vector2(196, 122), 17.0, Color("ff7a3c")]]:
		Show.Glow.glow(on, star[0], star[1] * 2.0, Color(star[2], 0.6))
		Show.disc(on, star[0], star[1], star[2])
		on.draw_arc(star[0], star[1] + 8.0, 0, TAU, 40, Color(P.CORAL, 0.75), 1.6, true)
	var k := minf(t / 0.86, 1.0) * 0.96
	_beacon(on, gate, k > 0.88)
	_comet(on, path, k)
	Show.verdict(on, gate + Vector2(0, 46), (t - 0.82) / 0.12, true, 11.0)
	var up := Show.during(t, 0.04, 0.32) or Show.during(t, 0.6, 0.76)
	on.action(Vector2(120, 172), "LMB", up, "Space")
