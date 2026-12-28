extends RefCounted
## The moving pictures that explain the three games of the Midnight Express.
const Show := preload("res://ui/show.gd")
const P := Show.P
const NIGHT := Color("10243a")
const HIT := Color("37e8a2")
const HOUSES := [Color("d8433a"), Color("3f7fd0"), Color("2f9e74"), Color("e08a2e")]
const DEPOTS := [Vector2(38, 128), Vector2(108, 128), Vector2(182, 128), Vector2(252, 128)]
const FORK := Vector2(145, 48)
const WEST := Vector2(78, 84)
const EAST := Vector2(212, 84)
const CELL := 30.0
const YARD := Vector2(36, 14)


static func cards(site: int) -> Array:
	return [
		[[levers, "Set the levers", 3.6, 0.66], [send, "Send the train", 3.6, 0.6]],
		[[slide, "Drag them aside" if drag_cases() else "Slide them aside", 3.8, 0.62], [free_case, "Get 101 out", 3.4, 0.62]],
		[[climb, "Drive up", 3.6, 0.55], [post, "Pick up the mail", 3.4, 0.45], [stop, "Let go in the bay", 3.6, 0.72]],
	][site]


# --- Clocktower Junction ------------------------------------------------------

## A depot as a small house in its own colour.
static func house(on: CanvasItem, which: int, at: Vector2, s := 1.0, lit := false) -> void:
	var tint: Color = HOUSES[which]
	if lit:
		Show.Glow.glow(on, at, 44.0 * s, Color(P.AMBER, 0.85))
	Show.block(on, at + Vector2(0, 5) * s, Vector2(30, 20) * s, tint, 3, P.AMBER if lit else tint.lightened(0.3), 2)
	Show.shape(on, at, [Vector2(-20, -5), Vector2(0, -20), Vector2(20, -5)], tint.darkened(0.25), s, 0.0, P.IVORY)
	Show.block(on, at + Vector2(0, 8) * s, Vector2(9, 14) * s, P.SHADE, 2)


static func _rail(on: CanvasItem, from: Vector2, to: Vector2, lit: bool) -> void:
	on.draw_line(from, to, Color("48586a"), 12.0, true)
	on.draw_line(from, to, P.AMBER if lit else Color("8a9aa8"), 5.0 if lit else 3.0, true)


static func _way(depot: int) -> Array:
	return [Vector2(145, 6), FORK, WEST if depot < 2 else EAST, DEPOTS[depot] + Vector2(0, -16)]


static func _yard(on: CanvasItem, route: int, goal: int) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), Color("1d4a3c"))
	for i in 4:
		var way := _way(i)
		for j in 3:
			_rail(on, way[j], way[j + 1], false)
	var way := _way(route)
	for j in 3:
		_rail(on, way[j], way[j + 1], true)
	for spot: Vector2 in [FORK, WEST, EAST]:
		Show.disc(on, spot, 8.0, P.SHADE)
		Show.disc(on, spot, 5.0, P.AMBER)
	for i in 4:
		house(on, i, DEPOTS[i], 1.0, i == goal)


static func _train(on: CanvasItem, at: Vector2, turn := 0.0) -> void:
	Show.shape(on, at, [Vector2(-8, -13), Vector2(8, -13), Vector2(8, 15), Vector2(-8, 15)], Color("c23a34"), 1.0, turn, P.AMBER)
	Show.disc(on, at + Vector2(0, -6).rotated(turn), 4.0, P.AMBER)
	Show.shape(on, at, [Vector2(-6, 3), Vector2(6, 3), Vector2(6, 12), Vector2(-6, 12)], P.IVORY, 1.0, turn)


static func levers(on: Control, t: float) -> void:
	var route := 0
	if t > 0.3:
		route = 2
	if t > 0.58:
		route = 3
	_yard(on, route, 3)
	_train(on, Vector2(145, 18), PI)
	var down := []
	if Show.during(t, 0.24, 0.38):
		down = ["1"]
	elif Show.during(t, 0.52, 0.66):
		down = ["3"]
	if Show.Controls.pad_active:
		Show.key(on, Vector2(145, 174), "1", not down.is_empty())
	else:
		Show.keys(on, Vector2(145, 174), ["1", "2", "3"], down, 44.0)
	Show.verdict(on, DEPOTS[3] + Vector2(0, -44), (t - 0.68) / 0.12, true, 11.0)


static func send(on: Control, t: float) -> void:
	_yard(on, 3, 3)
	var way := _way(3)
	var k := Show.ease_in(t, 0.22, 0.74) * 3.0
	var i := mini(int(k), 2)
	var at: Vector2 = (way[i] as Vector2).lerp(way[i + 1], k - i)
	var turn := ((way[i + 1] as Vector2) - (way[i] as Vector2)).angle() + PI * 0.5
	if Show.during(t, 0.22, 0.74):
		for j in 4:
			Show.disc(on, at - Vector2.UP.rotated(turn) * (14 + j * 9), 4.0 + j * 1.6, Color(1, 1, 1, 0.4 - j * 0.08))
	_train(on, at, turn)
	Show.key(on, Vector2(145, 174), "Space", Show.during(t, 0.14, 0.32), 16)
	Show.verdict(on, DEPOTS[3] + Vector2(0, -44), (t - 0.76) / 0.12)
	Show.burst(on, DEPOTS[3], (t - 0.76) / 0.24, 44.0)


# --- Suitcase 101 -------------------------------------------------------------

static func _place(cell: Vector2, extent: Vector2) -> Rect2:
	return Rect2(YARD + cell * CELL + Vector2(1.5, 1.5), extent * CELL - Vector2(3, 3))


static func _trunk(on: CanvasItem, cell: Vector2, extent: Vector2, tint: Color, said := "") -> void:
	var rect := _place(cell, extent)
	Show.box(on, rect, tint, 5, tint.lightened(0.35), 2)
	if extent.x > extent.y:
		for x: float in [0.18, 0.82]:
			on.draw_line(rect.position + Vector2(rect.size.x * x, 2), rect.position + Vector2(rect.size.x * x, rect.size.y - 2), P.BRASS, 3.0)
	else:
		for y: float in [0.18, 0.82]:
			on.draw_line(rect.position + Vector2(2, rect.size.y * y), rect.position + Vector2(rect.size.x - 2, rect.size.y * y), P.BRASS, 3.0)
	if said:
		Show.block(on, rect.get_center(), Vector2(34, 18), P.IVORY, 3)
		Show.words(on, rect.get_center(), said, 14, P.SHADE, 700)


static func _floor(on: CanvasItem) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), Color("3a1420"))
	Show.box(on, Rect2(YARD - Vector2(5, 5), Vector2(CELL * 6 + 10, CELL * 5 + 10)), Color("123c44"), 6, P.BRASS, 3)
	for x in 6:
		for y in 5:
			Show.box(on, Rect2(YARD + Vector2(x, y) * CELL + Vector2(1, 1), Vector2(CELL - 2, CELL - 2)), Color("1a4c55"), 2)
	# The open door on the right.
	on.draw_rect(Rect2(YARD.x + CELL * 6 - 1, YARD.y + CELL * 2 + 1, 10, CELL - 2), Color("1a4c55"))
	for i in 3:
		var at := Vector2(YARD.x + CELL * 6 + 18 + i * 13, YARD.y + CELL * 2.5)
		on.draw_polyline(PackedVector2Array([at + Vector2(-4, -7), at + Vector2(3, 0), at + Vector2(-4, 7)]), P.AMBER, 2.6, true)


## Teach selection and direction keys when a left click no longer picks up a case.
static func drag_cases() -> bool:
	return not Show.Controls.pad_active and Show.Controls.bound("attack") == Show.Controls.LMB


static func slide(on: Control, t: float) -> void:
	_floor(on)
	var one := Show.ease_in(t, 0.16, 0.36)
	var two := Show.ease_in(t, 0.56, 0.76)
	_trunk(on, Vector2(0, 2), Vector2(2, 1), Color("d8433a"), "101")
	_trunk(on, Vector2(2, 1 + 2 * one), Vector2(1, 2), Color("2f9e74"))
	_trunk(on, Vector2(4, 1 - 1 * two), Vector2(1, 2), Color("3f7fd0"))
	_trunk(on, Vector2(0, 4), Vector2(2, 1), Color("a8672e"))
	var held := _place(Vector2(2, 1 + 2 * one), Vector2(1, 2)).get_center()
	var next := _place(Vector2(4, 1 - 1 * two), Vector2(1, 2)).get_center()
	var moving := Show.during(t, 0.12, 0.38) or Show.during(t, 0.53, 0.78)
	if not drag_cases():
		var second := t >= 0.44
		Show.ring(on, next if second else held, 10.0, P.IVORY, 2)
		Show.key(on, Vector2(252, 38), "Tab", Show.during(t, 0.02, 0.12) or Show.during(t, 0.42, 0.53))
		Show.key(on, Vector2(252, 160), "W" if second else "S", moving)
	else:
		Show.pointer(on, held.lerp(next, Show.ease_in(t, 0.4, 0.52)), moving)
		Show.mouse(on, Vector2(256, 160), 1 if moving else 0, 32.0)


static func free_case(on: Control, t: float) -> void:
	_floor(on)
	var k := Show.ease_in(t, 0.2, 0.7)
	_trunk(on, Vector2(2, 3), Vector2(1, 2), Color("2f9e74"))
	_trunk(on, Vector2(4, 0), Vector2(1, 2), Color("3f7fd0"))
	_trunk(on, Vector2(0, 4), Vector2(2, 1), Color("a8672e"))
	_trunk(on, Vector2(6.1 * k, 2), Vector2(2, 1), Color("d8433a"), "101")
	var at := _place(Vector2(6.1 * k, 2), Vector2(2, 1)).get_center() + Vector2(8, 6)
	Show.burst(on, Vector2(250, 88), (t - 0.7) / 0.3, 54.0)
	if not drag_cases():
		Show.key(on, Vector2(252, 38), "Space", Show.during(t, 0.02, 0.14))
		Show.key(on, Vector2(252, 160), "D", Show.during(t, 0.14, 0.7))
	else:
		Show.pointer(on, at, Show.during(t, 0.14, 0.7))
		Show.mouse(on, Vector2(256, 160), 1 if Show.during(t, 0.14, 0.7) else 0, 32.0)


# --- Summit Run, from above ---------------------------------------------------

static func _bend(away: float) -> float:
	return 145.0 + 40.0 * sin(away * 0.017)


static func _viaduct(on: CanvasItem, run: float, amount := 1.0) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), NIGHT)
	for i in 18:
		var y := fposmod(i * 0.75488 * 220.0 + run * 0.6, 220.0) - 12.0
		Show.shape(on, Vector2(290.0 * fmod(i * 0.61803, 1.0), y), [Vector2(0, -14), Vector2(11, 10), Vector2(-11, 10)], Color("dcebf2"), 0.8)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in 21:
		var y := 200.0 - i * 10.5
		var x := lerpf(145.0, _bend(run + 140.0 - y), amount)
		left.append(Vector2(x - 38, y))
		right.append(Vector2(x + 38, y))
	var back := right.duplicate()
	back.reverse()
	on.draw_colored_polygon(left + back, Color("53647c"))
	on.draw_polyline(left, P.BRASS, 4.0, true)
	on.draw_polyline(right, P.BRASS, 4.0, true)


static func cart(on: CanvasItem, at: Vector2, turn := 0.0) -> void:
	Show.shape(on, at, [Vector2(-13, -22), Vector2(13, -22), Vector2(15, 20), Vector2(-15, 20)], Color("1f6b52"), 1.0, turn, P.AMBER)
	Show.disc(on, at + Vector2(0, -15).rotated(turn), 5.0, P.AMBER)
	Show.shape(on, at, [Vector2(-10, -3), Vector2(10, -3), Vector2(10, 14), Vector2(-10, 14)], Color("d8433a"), 1.0, turn, P.IVORY)


static func climb(on: Show, t: float) -> void:
	var run := t * 369.6
	_viaduct(on, run)
	var slope := cos(run * 0.017)
	cart(on, Vector2(_bend(run), 140), slope * 0.4)
	Show.key(on, Vector2(36, 146), "W", true)
	Show.keys(on, Vector2(36, 174), ["A", "D"], ["D"] if slope > 0.35 else (["A"] if slope < -0.35 else []))
	on.action(Vector2(256, 164), "LMB", true)


static func post(on: Control, t: float) -> void:
	var run := t * 300.0
	_viaduct(on, run, 0.0)
	var x := 145.0 + 20.0 * sin(t * TAU)
	var got := 0
	for i in 3:
		var away := 40.0 + i * 100.0
		var y := 128.0 - away + run
		var spot := Vector2(145.0 + 20.0 * sin(away / 300.0 * TAU), y)
		if y > 128.0:
			got += 1
			Show.ripple(on, Vector2(x, 128), (y - 128.0) / 50.0, P.AMBER)
		else:
			Show.Glow.glow(on, spot, 24.0, Color(P.AMBER, 0.7))
			Show.block(on, spot, Vector2(26, 19), P.IVORY, 2)
			Show.icon(on, spot, 26.0, "mail", Color("c23a34"))
	cart(on, Vector2(x, 140), 0.3 * cos(t * TAU))
	Show.icon(on, Vector2(36, 34), 26.0, "bolt", P.AMBER)
	for i in 3:
		Show.block(on, Vector2(36, 62 + i * 14), Vector2(26, 9), P.AMBER if 2 - i < got else Color(P.STEEL, 0.35), 4)


static func stop(on: Show, t: float) -> void:
	var k := 1.0 - pow(1.0 - minf(t / 0.7, 1.0), 2.0)
	_viaduct(on, k * 200.0, 0.0)
	var bay := Rect2(110, 116 - 150 * (1.0 - k), 70, 56)
	var parked := t > 0.7
	Show.box(on, bay, Color(HIT, 0.3 if not parked else 0.55), 4, HIT, 3)
	for i in 3:
		var at := bay.get_center() + Vector2(0, 14 - i * 14)
		on.draw_polyline(PackedVector2Array([at + Vector2(-12, 6), at, at + Vector2(12, 6)]), Color(HIT, 0.8), 3.0, true)
	cart(on, Vector2(145, 142))
	var hold := t < 0.42
	Show.key(on, Vector2(36, 172), "W", hold)
	on.action(Vector2(256, 164), "LMB", hold)
	Show.verdict(on, Vector2(145, 92), (t - 0.74) / 0.12)
	Show.burst(on, Vector2(145, 130), (t - 0.72) / 0.28, 60.0)
