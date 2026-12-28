extends RefCounted
## The moving pictures that explain the three games of the Ocean Terminal.
const Show := preload("res://ui/show.gd")
const P := Show.P
const SUN := Color("e85a3c")
const SAIL := Color("2f9e74")
const ANCHOR := Color("2f76c4")
const TAGS := [SUN, SAIL, ANCHOR]
const SEA := Color("0f6f80")
const DOORS := [Vector2(48, 74), Vector2(145, 56), Vector2(242, 74)]
const FORK := Vector2(145, 118)


static func cards(site: int) -> Array:
	return [
		[[match_tag, "Match the tag", 4.4, 0.22], [wrong_tag, "Wrong ones come back", 4.0, 0.42]],
		[[crane_move, "Move over the box", 3.6, 0.5], [crane_wait, "Let it settle", 3.2, 0.6], [crane_lower, "Lower it", 2.8, 0.5]],
		[[boat_gates, "Steer through the gates", 4.2, 0.45], [boat_charge, "Gates fill your boost", 3.6, 0.8], [boat_boost, "Overtake", 3.0, 0.6]],
	][site]


## The round sign of a chute and of the cases that belong there.
static func emblem(on: CanvasItem, tag: int, at: Vector2, r: float) -> void:
	Show.disc(on, at, r, P.IVORY)
	Show.ring(on, at, r, P.BRASS, maxf(1.4, r * 0.12))
	match tag:
		0:
			for i in 8:
				var way := Vector2.from_angle(TAU * i / 8.0)
				Show.shape(on, at + way * r * 0.42, [Vector2(0, -0.17), Vector2(0.36, 0), Vector2(0, 0.17)], SUN, r, TAU * i / 8.0)
			Show.disc(on, at, r * 0.4, SUN)
		1:
			Show.shape(on, at, [Vector2(0.02, -0.68), Vector2(0.5, 0.18), Vector2(0.02, 0.18)], SAIL, r)
			Show.shape(on, at, [Vector2(-0.08, -0.46), Vector2(-0.08, 0.18), Vector2(-0.44, 0.18)], SAIL, r)
			Show.shape(on, at, [Vector2(-0.56, 0.3), Vector2(0.58, 0.3), Vector2(0.38, 0.58), Vector2(-0.36, 0.58)], SAIL, r)
		2:
			Show.icon(on, at, r * 1.35, "anchor", ANCHOR)


static func suitcase(on: CanvasItem, tag: int, at: Vector2, s := 1.0) -> void:
	var tint: Color = TAGS[tag]
	Show.block(on, at + Vector2(0, -15) * s, Vector2(16, 10) * s, Color.TRANSPARENT, 3, P.BRASS, 2)
	Show.block(on, at, Vector2(42, 28) * s, tint, int(5 * s), tint.lightened(0.35), 2)
	emblem(on, tag, at, 10.0 * s)


static func _hall(on: CanvasItem, open := -1) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), Color("274753"))
	Show.disc(on, FORK + Vector2(0, 8), 128.0, Color("31555f"))
	for i in 3:
		on.draw_line(FORK, DOORS[i], Color("5d7680"), 20.0, true)
		on.draw_line(FORK, DOORS[i], Color("8aa3ab"), 14.0, true)
	on.draw_line(FORK, Vector2(145, 200), Color("5d7680"), 24.0, true)
	on.draw_line(FORK, Vector2(145, 200), Color("8aa3ab"), 18.0, true)
	Show.disc(on, FORK, 23.0, Color("5d7680"))
	Show.disc(on, FORK, 19.0, Color("31464f"))
	for i in 3:
		var at: Vector2 = DOORS[i]
		if i == open:
			Show.Glow.glow(on, at, 52.0, Color(TAGS[i], 0.75))
		Show.block(on, at, Vector2(56, 44), TAGS[i], 9, P.AMBER if i == open else P.BRASS, 3)
		Show.block(on, at + Vector2(0, 6), Vector2(38, 28), P.SHADE, 5)
		emblem(on, i, at + Vector2(0, -27), 15.0)


## Two cases, each to its own sign.
static func match_tag(on: Control, t: float) -> void:
	var second := t >= 0.5
	var k := fmod(t * 2.0, 1.0)
	var tag := 0 if second else 2
	var said: String = ["A", "W", "D"][tag]
	var pressed := Show.during(k, 0.34, 0.5)
	_hall(on, tag if k > 0.34 else -1)
	var at := Vector2(145, 214).lerp(FORK, Show.ease_in(k, 0.0, 0.28)).lerp(DOORS[tag] + Vector2(0, 8), Show.ease_in(k, 0.5, 0.78))
	if k < 0.8:
		suitcase(on, tag, at, 1.0 - 0.35 * Show.ease_in(k, 0.55, 0.8))
	Show.verdict(on, DOORS[tag] + Vector2(0, 6), (k - 0.8) / 0.15)
	Show.keys(on, Vector2(236, 172), ["A", "W", "D"], [said] if pressed else [])


static func wrong_tag(on: Control, t: float) -> void:
	_hall(on, 2 if Show.during(t, 0.16, 0.5) else (0 if t > 0.62 else -1))
	var at := FORK
	at = at.lerp(DOORS[2] + Vector2(-8, 8), Show.ease_in(t, 0.2, 0.34) - Show.ease_in(t, 0.46, 0.6))
	at = at.lerp(DOORS[0] + Vector2(0, 8), Show.ease_in(t, 0.7, 0.86))
	if t < 0.87:
		suitcase(on, 0, at, 1.0 - 0.35 * Show.ease_in(t, 0.72, 0.87))
	if Show.during(t, 0.34, 0.5):
		Show.verdict(on, DOORS[2] + Vector2(0, 6), (t - 0.34) / 0.12, false)
	Show.verdict(on, DOORS[0] + Vector2(0, 6), (t - 0.87) / 0.1)
	var down := []
	if Show.during(t, 0.1, 0.22):
		down = ["D"]
	elif Show.during(t, 0.6, 0.74):
		down = ["A"]
	Show.keys(on, Vector2(236, 172), ["A", "W", "D"], down)


# --- Freight Yard, from above -------------------------------------------------

static func _yard(on: CanvasItem) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), SEA)
	for x: float in [0.0, 236.0]:
		on.draw_rect(Rect2(x, 0, 54, 196), Color("56707b"))
	for i in 9:
		on.draw_line(Vector2(54, 12 + i * 23), Vector2(236, 12 + i * 23), Color(1, 1, 1, 0.05), 1.0)


static func _target(on: CanvasItem, at: Vector2, lit := false) -> void:
	var tint := Color("37e8a2") if lit else P.AMBER
	Show.block(on, at, Vector2(78, 42), Color(tint, 0.18), 3, Color(tint, 0.55), 1)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var c := at + Vector2(39 * sx, 21 * sy)
			on.draw_polyline(PackedVector2Array([c - Vector2(14 * sx, 0), c, c - Vector2(0, 12 * sy)]), tint, 3.0, true)
	Show.block(on, at, Vector2(18, 10), Color.TRANSPARENT, 1, tint, 2)


static func _load(on: CanvasItem, trolley: Vector2, at: Vector2, high := 1.0) -> void:
	on.draw_rect(Rect2(0, trolley.y - 5, 290, 4), P.BRASS)
	on.draw_rect(Rect2(0, trolley.y + 3, 290, 4), P.BRASS)
	var s := 1.0 + 0.12 * high
	Show.block(on, at + Vector2(7, 9) * high, Vector2(74, 38), Color(P.SHADE, 0.45), 3)
	Show.block(on, at, Vector2(74, 38) * s, Color("e5533c"), 3, Color("ffb09a"), 2)
	for i in 5:
		on.draw_line(at + Vector2(-26 + i * 13, -15) * s, at + Vector2(-26 + i * 13, 15) * s, Color(P.SHADE, 0.28), 2.0)
	on.draw_line(trolley, at, P.IVORY, 1.6, true)
	Show.block(on, trolley, Vector2(20, 16), P.BRASS, 3, P.SHADE, 1)
	Show.disc(on, at, 5.0, Color.WHITE)


static func crane_move(on: Control, t: float) -> void:
	_yard(on)
	var goal := Vector2(100, 108)
	_target(on, goal, t > 0.8)
	var x := Show.ease_in(t, 0.12, 0.45)
	var y := Show.ease_in(t, 0.5, 0.76)
	var at := Vector2(lerpf(200, goal.x, x), lerpf(42, goal.y, y))
	_load(on, at, at)
	var down := []
	if Show.during(t, 0.12, 0.45):
		down = ["A"]
	elif Show.during(t, 0.5, 0.76):
		down = ["S"]
	Show.key(on, Vector2(212, 142), "W")
	Show.keys(on, Vector2(212, 172), ["A", "S", "D"], down)


static func crane_wait(on: Control, t: float) -> void:
	_yard(on)
	var goal := Vector2(120, 88)
	var calm := t > 0.72
	_target(on, goal, calm)
	_load(on, goal, goal + Vector2(Show.sway(t, 0.04, 0.72, 46.0), 0))
	Show.key(on, Vector2(212, 142), "W")
	Show.keys(on, Vector2(212, 172), ["A", "S", "D"], [])
	Show.verdict(on, goal, (t - 0.74) / 0.14)


static func crane_lower(on: Control, t: float) -> void:
	_yard(on)
	var goal := Vector2(120, 84)
	var k := Show.ease_in(t, 0.32, 0.66)
	_target(on, goal, true)
	_load(on, goal, goal, 1.0 - k)
	Show.key(on, Vector2(145, 170), "Space", Show.during(t, 0.22, 0.42), 16)
	Show.verdict(on, goal, (t - 0.68) / 0.14)
	Show.burst(on, goal, (t - 0.68) / 0.3, 56.0)


# --- Lighthouse Island, from above --------------------------------------------

static func _water(on: CanvasItem, run: float) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), Color("1288a0"))
	for i in 16:
		var at := Vector2(fmod(i * 73.0, 290.0), fposmod(i * 41.0 + run, 220.0) - 12.0)
		on.draw_arc(at, 9.0, PI * 0.15, PI * 0.85, 8, Color(1, 1, 1, 0.22), 2.0, true)


static func boat(on: CanvasItem, at: Vector2, tint: Color, lean := 0.0) -> void:
	Show.shape(on, at, [Vector2(-10, 20), Vector2(0, 42), Vector2(10, 20)], Color(1, 1, 1, 0.45), 1.0, lean)
	Show.shape(on, at, [Vector2(0, -26), Vector2(11, -8), Vector2(11, 20), Vector2(-11, 20), Vector2(-11, -8)], tint, 1.0, lean, P.IVORY)
	Show.shape(on, at, [Vector2(-7, -4), Vector2(7, -4), Vector2(7, 12), Vector2(-7, 12)], P.IVORY, 1.0, lean)
	Show.disc(on, at + Vector2(0, 7).rotated(lean), 3.6, P.SHADE)


static func _gate(on: CanvasItem, at: Vector2, passed: bool) -> void:
	var tint := Color("37e8a2") if passed else P.AMBER
	Show.dashes(on, at - Vector2(30, 0), at + Vector2(30, 0), Color(tint, 0.8), 2.0)
	for x: float in [-34.0, 34.0]:
		Show.disc(on, at + Vector2(x, 0), 8.0, P.IVORY)
		Show.disc(on, at + Vector2(x, 0), 5.6, tint)


static func _course(y: float) -> float:
	return 145.0 + 48.0 * sin(y * 0.021)


static func boat_gates(on: Control, t: float) -> void:
	var run := t * 299.0
	_water(on, run * 1.4)
	for i in range(-1, 5):
		var away := i * 100.0 + 50.0
		var y := 128.0 - away + run
		_gate(on, Vector2(_course(away), y), y > 128.0)
	var slope := cos(run * 0.021)
	boat(on, Vector2(_course(run), 128), P.CORAL, slope * 0.35)
	Show.key(on, Vector2(34, 144), "W", true)
	Show.keys(on, Vector2(34, 172), ["A", "D"], ["D"] if slope > 0.3 else (["A"] if slope < -0.3 else []))


static func _charge(on: CanvasItem, share: float, hot := false) -> void:
	var at := Vector2(246, 48)
	if share >= 1.0 or hot:
		Show.Glow.glow(on, at, 54.0, Color(P.AMBER, 0.7))
	Show.disc(on, at, 25.0, Color(P.SHADE, 0.75))
	Show.ring(on, at, 25.0, Color(P.STEEL, 0.4), 6.0)
	Show.ring(on, at, 25.0, P.AMBER if share >= 1.0 or hot else P.TEAL_LIGHT, 6.0, share)
	Show.icon(on, at, 24.0, "bolt", P.AMBER if share >= 1.0 or hot else P.STEEL_LIGHT)


static func boat_charge(on: Control, t: float) -> void:
	var run := t * 330.0
	_water(on, run * 1.4)
	var hits := 0
	for i in 3:
		var y := 128.0 - (i * 100.0 + 60.0) + run
		_gate(on, Vector2(130, y), y > 128.0)
		if y > 128.0:
			hits += 1
			Show.ripple(on, Vector2(130, 128), (y - 128.0) / 60.0, P.AMBER)
	boat(on, Vector2(130, 128), P.CORAL)
	_charge(on, hits / 3.0)
	Show.key(on, Vector2(34, 172), "W", true)


static func boat_boost(on: Control, t: float) -> void:
	var fast := Show.during(t, 0.3, 0.86)
	var run := t * 240.0 + 420.0 * Show.ease_in(t, 0.28, 0.9)
	_water(on, run)
	if fast:
		for i in 7:
			var y := fposmod(i * 47.0 + run * 2.0, 230.0) - 20.0
			on.draw_line(Vector2(20 + i * 39, y), Vector2(20 + i * 39, y + 42), Color(1, 1, 1, 0.55), 2.4, true)
	boat(on, Vector2(176, lerpf(76, 172, Show.ease_in(t, 0.32, 0.8))), Color("5b8ad8"))
	if fast:
		Show.shape(on, Vector2(112, lerpf(136, 84, Show.ease_in(t, 0.3, 0.7))), [Vector2(-7, 20), Vector2(0, 52 + 8 * sin(t * 90.0)), Vector2(7, 20)], P.AMBER)
	boat(on, Vector2(112, lerpf(136, 84, Show.ease_in(t, 0.3, 0.7))), P.CORAL)
	_charge(on, 1.0 - 0.5 * Show.ease_in(t, 0.3, 0.8), fast)
	Show.key(on, Vector2(44, 172), "Space", Show.during(t, 0.24, 0.42))
