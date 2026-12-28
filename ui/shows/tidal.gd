extends RefCounted
## The moving pictures that explain the three games of the Tidal Observatory.
const Show := preload("res://ui/show.gd")
const P := Show.P
const DEEP := Color("0a4f74")
const HIT := Color("37e8a2")
const LILAC := Color("d79cff")
const BRASS := Color("e6c06a")


static func cards(site: int) -> Array:
	return [
		[[whale_find, "Find an animal", 3.4, 0.45], [whale_zoom, "Fill the ring", 3.4, 0.6], [whale_snap, "Hold still, snap", 3.0, 0.62]],
		[[pearl_aim, "Aim under the pearl", 3.8, 0.7], [pearl_lift, "Hold to lift it", 3.6, 0.5], [pearl_drop, "Drop it when open", 4.0, 0.72]],
		[[sub_keys, "Three keys open the grille", 4.8, 0.6], [sub_bell, "Grab the bell", 3.4, 0.62], [sub_home, "Back to the dock", 3.8, 0.5]],
	][site]


static func _sea(on: CanvasItem) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), DEEP)
	for i in 4:
		Show.shape(on, Vector2(30 + i * 78, 0), [Vector2(0, 0), Vector2(26, 0), Vector2(-16, 196), Vector2(-60, 196)], Color(1, 1, 1, 0.045))


# --- Whale Gallery ------------------------------------------------------------

static func whale(on: CanvasItem, at: Vector2, s := 1.0, bob := 0.0) -> void:
	Show.shape(on, at, [Vector2(34, -2), Vector2(56, -18 + bob), Vector2(50, 0), Vector2(58, 14 + bob)], Color("4d7fa8"), s)
	Show.shape(on, at, [Vector2(-46, 2), Vector2(-40, -12), Vector2(-20, -19), Vector2(6, -18), Vector2(28, -9), Vector2(44, 0), Vector2(26, 9), Vector2(4, 15), Vector2(-24, 15), Vector2(-40, 10)], Color("4d7fa8"), s)
	Show.shape(on, at, [Vector2(-45, 5), Vector2(-20, 7), Vector2(8, 11), Vector2(4, 15), Vector2(-24, 15), Vector2(-40, 10)], Color("dcebf2"), s)
	Show.shape(on, at, [Vector2(-14, 8), Vector2(4, 9), Vector2(8, 28), Vector2(-2, 24)], Color("3d6a90"), s)
	Show.disc(on, at + Vector2(-33, -1) * s, 2.2 * s, P.SHADE)


static func _finder(on: CanvasItem, at: Vector2, stars: int) -> void:
	var tint := HIT if stars >= 3 else (P.AMBER if stars else P.IVORY)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var c := at + Vector2(88 * sx, 62 * sy)
			on.draw_polyline(PackedVector2Array([c - Vector2(20 * sx, 0), c, c - Vector2(0, 20 * sy)]), tint, 3.0, true)
	Show.ring(on, at, 48.0, Color(tint, 0.7), 2.0)
	for i in 3:
		Show.icon(on, at + Vector2((i - 1) * 24, -48), 19.0, "star", tint if i < stars else Color(P.IVORY, 0.3))


static func whale_find(on: Control, t: float) -> void:
	_sea(on)
	var k := Show.ease_in(t, 0.14, 0.62)
	var view := Vector2(145, 82)
	whale(on, Vector2(lerpf(300, 145, k), lerpf(120, 84, k)), 0.62, 4 * sin(t * 20.0))
	Show.shape(on, Vector2(lerpf(120, -40, k), lerpf(150, 116, k)), [Vector2(-14, 0), Vector2(-4, -7), Vector2(8, -5), Vector2(14, -1), Vector2(22, -7), Vector2(22, 7), Vector2(14, 1), Vector2(8, 5), Vector2(-4, 7)], P.CORAL)
	_finder(on, view, 1 if k > 0.96 else 0)
	if Show.Controls.pad_active:
		Show.key(on, Vector2(145, 172), "Mouse", Show.during(t, 0.14, 0.62))
	else:
		var m := Vector2(145 + 26 * (k - 0.5), 172)
		Show.mouse(on, m, 0, 30.0)
		Show.arrow(on, Vector2(176, 172), Vector2(204, 172), P.TEAL_LIGHT, 3.0)


static func whale_zoom(on: Control, t: float) -> void:
	_sea(on)
	var k := Show.ease_in(t, 0.14, 0.7)
	whale(on, Vector2(141, 84), lerpf(0.42, 0.98, k), 4 * sin(t * 20.0))
	_finder(on, Vector2(145, 82), 1 + int(k > 0.5) + int(k > 0.95))
	if Show.Controls.pad_active:
		Show.key(on, Vector2(145, 172), "E", Show.during(t, 0.14, 0.7))
	else:
		Show.mouse(on, Vector2(132, 172), 3 if Show.during(t, 0.14, 0.7) else 0, 32.0)
		Show.arrow(on, Vector2(160, 182), Vector2(160, 160), P.TEAL_LIGHT, 3.0)


static func whale_snap(on: Show, t: float) -> void:
	_sea(on)
	whale(on, Vector2(141, 84), 0.98, 4 * sin(minf(t, 0.5) * 20.0))
	_finder(on, Vector2(145, 82), 3)
	var flash := Show.pulse(t, 0.46, 0.62) if Show.during(t, 0.46, 0.62) else 0.0
	if flash > 0.0:
		on.draw_rect(Rect2(0, 0, 290, 196), Color(1, 1, 1, 0.75 * flash))
	var k := Show.ease_in(t, 0.56, 0.74)
	if k > 0.0:
		on.draw_set_transform(Vector2(236, lerpf(250, 122, k)), 0.09 * k, Vector2.ONE)
		Show.box(on, Rect2(-42, -40, 84, 80), P.IVORY, 3)
		on.draw_rect(Rect2(-36, -34, 72, 48), DEEP.lightened(0.15))
		whale(on, Vector2(-3, -10), 0.56)
		for i in 3:
			Show.icon(on, Vector2((i - 1) * 20, 27), 16.0, "star", Color("e08a1a"))
		on.draw_set_transform(Vector2.ZERO)
	on.action(Vector2(145, 172), "LMB", Show.during(t, 0.42, 0.56))


# --- Pearl Current ------------------------------------------------------------

static func _tank(on: CanvasItem) -> void:
	_sea(on)
	on.draw_rect(Rect2(0, 146, 290, 50), Color("d9bd86").darkened(0.35))


static func _jet(on: CanvasItem, x: float, turn: float, force := 0.0, t := 0.0) -> void:
	var from := Vector2(x, 140)
	var way := Vector2.UP.rotated(turn)
	if force > 0.0:
		for i in 16:
			var far := fmod(i * 7.0 + t * 420.0, 112.0) * force
			Show.disc(on, from + way * (16 + far) + way.orthogonal() * sin(i * 2.4) * (3 + far * 0.1), 2.0 + 1.6 * (i % 3), Color(1, 1, 1, 0.6 - far * 0.004))
	on.draw_line(from, from + way * 20.0, BRASS, 11.0, true)
	Show.block(on, Vector2(x, 146), Vector2(38, 15), BRASS, 5, P.IVORY, 1)


static func pearl(on: CanvasItem, at: Vector2) -> void:
	Show.Glow.glow(on, at, 22.0, Color(1, 1, 1, 0.6))
	Show.disc(on, at, 8.5, Color("ecdff5"))
	Show.disc(on, at + Vector2(-2.5, -2.5), 3.4, Color.WHITE)


static func _shell(on: CanvasItem, at: Vector2, open: float) -> void:
	Show.block(on, at + Vector2(0, 15), Vector2(62, 9), P.BRASS, 3)
	var fan := [Vector2(-24, 0)]
	for i in 9:
		fan.append(Vector2.from_angle(PI + PI * i / 8.0) * (Vector2(26, 26) if i % 2 == 0 else Vector2(23, 23)) * Vector2(1, lerpf(0.45, 1.2, open)))
	fan.append(Vector2(24, 0))
	Show.shape(on, at, fan, Color("ff8fba"), 1.0, 0.0, Color("ffc7dc"))
	for i in range(1, 8):
		on.draw_line(at, at + Vector2.from_angle(PI + PI * i / 8.0) * Vector2(21, 21 * lerpf(0.45, 1.2, open)), Color("ffc7dc90"), 1.4, true)
	Show.shape(on, at, [Vector2(-25, 0), Vector2(25, 0), Vector2(17, 11), Vector2(-17, 11)], Color("ffc7dc"), 1.0, 0.0, Color.WHITE)
	Show.ring(on, at + Vector2(0, 2), 40.0, HIT if open > 0.6 else P.CORAL, 2.0)


static func pearl_aim(on: Control, t: float) -> void:
	_tank(on)
	var x := lerpf(60, 128, Show.ease_in(t, 0.08, 0.36))
	var turn := 0.5 * Show.ease_in(t, 0.48, 0.72)
	pearl(on, Vector2(150, 96))
	Show.dashes(on, Vector2(x, 140) + Vector2.UP.rotated(turn) * 26, Vector2(x, 140) + Vector2.UP.rotated(turn) * 130, HIT if turn > 0.44 else Color(P.IVORY, 0.55), 2.0)
	_jet(on, x, turn)
	Show.keys(on, Vector2(72, 176), ["A", "D"], ["D"] if Show.during(t, 0.08, 0.36) else [])
	Show.keys(on, Vector2(218, 176), ["Q", "E"], ["E"] if Show.during(t, 0.48, 0.72) else [])


static func pearl_lift(on: Show, t: float) -> void:
	_tank(on)
	var hold := Show.during(t, 0.16, 0.8)
	var k := Show.ease_in(t, 0.2, 0.7) * (1.0 - Show.ease_in(t, 0.82, 1.0))
	_jet(on, 100, 0.42, 1.0 if hold else 0.0, t)
	pearl(on, Vector2(118, 104).lerp(Vector2(160, 28), k) + Vector2(0, 3 * sin(t * 30.0) if hold else 0.0))
	on.action(Vector2(118, 174), "LMB", hold, "Space")


static func pearl_drop(on: Show, t: float) -> void:
	_tank(on)
	var open := clampf(sin(t * TAU * 1.5 - 1.1) * 2.0 + 0.5, 0.0, 1.0) if t < 0.72 else 1.0
	var shell := Vector2(216, 104)
	var hold := t < 0.6
	_shell(on, shell, open)
	_jet(on, 120, 0.62, 1.0 if hold else 0.0, t)
	var over := Vector2(212, 34)
	var at := Vector2(172, 52).lerp(over, Show.ease_in(t, 0.0, 0.5)) + (Vector2(0, 3 * sin(t * 40.0)) if hold else Vector2.ZERO)
	at = at.lerp(shell + Vector2(0, -3), Show.ease_in(t, 0.6, 0.78))
	pearl(on, at)
	Show.verdict(on, shell + Vector2(0, -46), (t - 0.8) / 0.12)
	on.action(Vector2(118, 174), "LMB", hold, "Space")


# --- The Sunken Grand, from above ---------------------------------------------

static func sub(on: CanvasItem, at: Vector2, turn: float) -> void:
	Show.shape(on, at, [Vector2(-2, 14), Vector2(2, 14), Vector2(2, 23), Vector2(-2, 23)], P.BRASS, 1.0, turn)
	Show.shape(on, at, [Vector2(-13, 21), Vector2(13, 21), Vector2(13, 25), Vector2(-13, 25)], P.STEEL_LIGHT, 1.0, turn)
	Show.shape(on, at, [Vector2(-17, -2), Vector2(17, -2), Vector2(17, 7), Vector2(-17, 7)], P.BRASS, 1.0, turn)
	Show.shape(on, at, [Vector2(0, -21), Vector2(10, -13), Vector2(12, 4), Vector2(7, 18), Vector2(-7, 18), Vector2(-12, 4), Vector2(-10, -13)], Color("ffd24a"), 1.0, turn, Color("fff1b8"))
	Show.disc(on, at + Vector2(0, -7).rotated(turn), 6.0, Color("0e5570"))
	Show.disc(on, at + Vector2(-2, -9).rotated(turn), 2.0, Color.WHITE)


static func _wreck(on: CanvasItem) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), Color("0d4a5c"))
	for i in 9:
		on.draw_line(Vector2(0, i * 24), Vector2(290, i * 24), Color(0, 0, 0, 0.16), 2.0)
	for wall: Rect2 in [Rect2(0, 0, 290, 12), Rect2(0, 0, 12, 196), Rect2(278, 0, 12, 196)]:
		on.draw_rect(wall, Color("052631"))


static func jelly(on: CanvasItem, at: Vector2, t: float) -> void:
	Show.ring(on, at, 25.0 + 2 * sin(t * 24.0), Color(LILAC, 0.8), 2.0)
	for i in 3:
		on.draw_line(at + Vector2((i - 1) * 6, 4), at + Vector2((i - 1) * 7 + 2 * sin(t * 30.0 + i), 17), LILAC, 2.0, true)
	Show.shape(on, at, [Vector2(-13, 4), Vector2(-10, -7), Vector2(0, -12), Vector2(10, -7), Vector2(13, 4)], LILAC)


static func _along(points: Array, k: float) -> Array:
	var at := k * (points.size() - 1)
	var i := mini(int(at), points.size() - 2)
	var here: Vector2 = (points[i] as Vector2).lerp(points[i + 1], at - i)
	return [here, ((points[i + 1] as Vector2) - (points[i] as Vector2)).angle() + PI * 0.5]


static func _grille(on: CanvasItem, open: float) -> void:
	for i in 5:
		var x := 236.0 + i * 9
		on.draw_line(Vector2(x, 12), Vector2(x, lerpf(56, 14, open)), BRASS, 3.0, true)
	on.draw_line(Vector2(232, lerpf(56, 14, open)), Vector2(276, lerpf(56, 14, open)), BRASS, 3.0, true)


static func sub_keys(on: Control, t: float) -> void:
	_wreck(on)
	var way := [Vector2(44, 140), Vector2(56, 52), Vector2(118, 34), Vector2(150, 112), Vector2(226, 112)]
	var k := Show.ease_in(t, 0.02, 0.76)
	var spots := [way[1], way[2] + Vector2(10, 26), way[4]]
	var gone := [k > 0.24, k > 0.6, k > 0.97]
	var found := 0
	jelly(on, Vector2(196, 56), t)
	for i in 3:
		if gone[i]:
			found += 1
		else:
			Show.Glow.glow(on, spots[i], 26.0, Color(BRASS, 0.8))
			Show.icon(on, spots[i], 24.0, "key", BRASS)
	_grille(on, Show.ease_in(t, 0.8, 0.94))
	Show.icon(on, Vector2(254, 32), 24.0, "bell", P.AMBER)
	var now := _along(way, k)
	sub(on, now[0], now[1])
	for i in 3:
		Show.icon(on, Vector2(216 + i * 26, 172), 22.0, "key", BRASS if i < found else Color(P.STEEL, 0.35))
	Show.key(on, Vector2(58, 149), "W", t < 0.76)
	Show.keys(on, Vector2(58, 176), ["A", "D"], ["D"] if Show.during(k, 0.2, 0.3) or Show.during(k, 0.45, 0.55) else (["A"] if Show.during(k, 0.7, 0.8) else []))


static func sub_bell(on: Show, t: float) -> void:
	_wreck(on)
	_grille(on, 1.0)
	var held := t > 0.56
	var at := Vector2(180, 110).lerp(Vector2(222, 62), Show.ease_in(t, 0.08, 0.42)).lerp(Vector2(196, 96), Show.ease_in(t, 0.7, 0.95))
	var turn := 0.75
	var tip := at + Vector2.UP.rotated(turn) * 26
	var bell := Vector2(252, 34) if not held else tip + Vector2.UP.rotated(turn) * 8
	Show.Glow.glow(on, bell, 34.0, Color(P.AMBER, 0.8))
	Show.icon(on, bell, 27.0, "bell", P.AMBER)
	var grip := 1.0 if Show.during(t, 0.44, 1.0) else 0.0
	for side: float in [-1.0, 1.0]:
		on.draw_line(at + Vector2(8 * side, -14).rotated(turn), at + Vector2((12 - 5 * grip) * side, -30).rotated(turn), P.STEEL_LIGHT, 3.5, true)
	sub(on, at, turn)
	Show.ripple(on, Vector2(252, 34), (t - 0.54) / 0.2, P.AMBER)
	on.action(Vector2(60, 170), "LMB", Show.during(t, 0.48, 0.64), "Space")


static func sub_home(on: Control, t: float) -> void:
	_wreck(on)
	var dock := Vector2(64, 112)
	var home := t > 0.76
	Show.Glow.glow(on, dock, 60.0, Color(HIT, 0.45 if not home else 0.8))
	Show.ring(on, dock, 32.0, HIT, 4.0)
	jelly(on, Vector2(158, 112), t)
	var way := [Vector2(240, 104), Vector2(206, 52), Vector2(150, 44), Vector2(96, 60), dock]
	var now := _along(way, Show.ease_in(t, 0.02, 0.76))
	var at: Vector2 = now[0]
	sub(on, at, now[1])
	Show.icon(on, at + Vector2.UP.rotated(now[1]) * 31, 23.0, "bell", P.AMBER)
	Show.burst(on, dock, (t - 0.76) / 0.24, 56.0)
	Show.key(on, Vector2(232, 149), "W", t < 0.74)
	Show.keys(on, Vector2(232, 176), ["A", "D"], ["A"] if Show.during(t, 0.04, 0.5) else [])
