extends RefCounted
## The moving pictures that explain the three games of the Neon Arena.
const Show := preload("res://ui/show.gd")
const P := Show.P
const NIGHT := Color("150f33")
const PADS := [Color("37d8ff"), Color("ffcf5a"), Color("ff5fa8"), Color("5cffbd")]
const LETTERS := ["A", "S", "D", "F"]
const TUNE := [0, 2, 1, 3]


static func cards(site: int) -> Array:
	return [
		[[drums_watch, "Watch the lights", 3.6, 0.36], [drums_play, "Play them back", 3.6, 0.62]],
		[[kart_go, "Go on green", 3.0, 0.7], [kart_drift, "Drift fills your boost", 3.8, 0.55], [kart_boost, "Boost", 2.8, 0.55]],
		[[ball_launch, "Hold, then let go", 3.2, 0.42], [ball_flip, "Keep it up", 3.4, 0.22], [ball_cup, "Five stars open the cup", 4.4, 0.8]],
	][site]


# --- Stage Drums --------------------------------------------------------------

static func _drums(on: CanvasItem, lit: int, k: float) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), NIGHT)
	Show.shape(on, Vector2.ZERO, [Vector2(16, 118), Vector2(274, 118), Vector2(290, 196), Vector2(0, 196)], Color("2b1c56"))
	for i in 4:
		var at := Vector2(49 + i * 64, 92 + (10 if i in [0, 3] else -6))
		var hot := i == lit
		var tint: Color = PADS[i]
		if hot:
			Show.Glow.glow(on, at, 62.0, Color(tint, 0.9))
		Show.shape(on, at + Vector2(0, 14), [Vector2(-25, -8), Vector2(25, -8), Vector2(21, 16), Vector2(-21, 16)], Color(tint, 1.0).darkened(0.62), 1.0, 0.0, Color(tint, 0.9))
		on.draw_set_transform(at, 0.0, Vector2(1, 0.46))
		Show.disc(on, Vector2.ZERO, 27.0, tint if hot else Color(tint).darkened(0.35))
		Show.disc(on, Vector2.ZERO, 22.0, Color.WHITE if hot else Color("dfe8f2"))
		on.draw_set_transform(Vector2.ZERO)
		if hot:
			Show.ripple(on, at, k, tint)


static func _beat(t: float) -> Array:
	var step := int((t - 0.1) / 0.18)
	if t < 0.1 or step > 3:
		return [-1, 0.0]
	return [step, fmod(t - 0.1, 0.18) / 0.18]


static func drums_watch(on: Control, t: float) -> void:
	var now := _beat(t)
	var pad: int = TUNE[now[0]] if now[0] >= 0 and now[1] < 0.7 else -1
	_drums(on, pad, now[1])
	Show.icon(on, Vector2(145, 34), 34.0, "eye", P.AMBER)
	Show.keys(on, Vector2(145, 160), LETTERS, [], 64.0)


static func drums_play(on: Control, t: float) -> void:
	var now := _beat(t)
	var hit: bool = now[0] >= 0 and now[1] < 0.6
	var pad: int = TUNE[now[0]] if hit else -1
	_drums(on, pad, now[1])
	var done: int = 4 if t > 0.82 else maxi(0, now[0] + 1)
	for i in 4:
		Show.disc(on, Vector2(109 + i * 24, 34), 8.0, Color("37e8a2") if i < done else Color(P.STEEL, 0.3))
	Show.keys(on, Vector2(145, 160), LETTERS, [LETTERS[pad]] if hit else [], 64.0)
	Show.verdict(on, Vector2(145, 34), (t - 0.86) / 0.1)


# --- Rooftop Circuit ----------------------------------------------------------

## A kart from above, nose up.
static func kart(on: CanvasItem, at: Vector2, tint: Color, turn := 0.0, flame := 0.0, s := 1.0) -> void:
	if flame > 0.0:
		for x: float in [-6.0, 6.0]:
			Show.shape(on, at, [Vector2(x - 4, 20), Vector2(x, 24 + 22 * flame), Vector2(x + 4, 20)], P.AMBER, s, turn)
	for x: float in [-13.0, 13.0]:
		for y: float in [-12.0, 12.0]:
			Show.shape(on, at, [Vector2(x - 4, y - 7), Vector2(x + 4, y - 7), Vector2(x + 4, y + 7), Vector2(x - 4, y + 7)], P.SHADE, s, turn, Color("46506b"))
	Show.shape(on, at, [Vector2(-5, -24), Vector2(5, -24), Vector2(10, -4), Vector2(10, 18), Vector2(-10, 18), Vector2(-10, -4)], tint, s, turn, Color.WHITE)
	Show.shape(on, at, [Vector2(-14, 17), Vector2(14, 17), Vector2(14, 22), Vector2(-14, 22)], tint.darkened(0.3), s, turn)
	Show.disc(on, at + Vector2(0, 3).rotated(turn) * s, 6.0 * s, P.IVORY)


static func _road(on: CanvasItem, run: float) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), NIGHT)
	on.draw_rect(Rect2(72, 0, 146, 196), Color("33344d"))
	for i in 12:
		var y := fposmod(i * 24.0 + run, 288.0) - 24.0
		for x: float in [66.0, 216.0]:
			on.draw_rect(Rect2(x, y, 8, 12), P.CORAL)
			on.draw_rect(Rect2(x, y + 12, 8, 12), P.IVORY)
		if i % 2 == 0:
			on.draw_rect(Rect2(143, y, 4, 22), Color(1, 1, 1, 0.5))


static func _nitro(on: CanvasItem, share: float, hot: bool, x := 234) -> void:
	for i in 3:
		var part := clampf(share * 3.0 - i, 0.0, 1.0)
		var rect := Rect2(x, 118 - i * 32, 34, 26)
		Show.box(on, rect, Color(P.SHADE, 0.85), 5, P.AMBER if part >= 1.0 else Color(P.STEEL, 0.5), 2)
		if part > 0.0:
			Show.box(on, Rect2(rect.position + Vector2(4, 4 + 18 * (1.0 - part)), Vector2(26, 18 * part)), P.AMBER if part >= 1.0 or hot else Color("ff5fa8"), 2)
	Show.icon(on, Vector2(x + 17, 34), 24.0, "bolt", P.AMBER)


static func kart_go(on: Control, t: float) -> void:
	var go := t >= 0.52
	var away := Show.ease_in(t, 0.54, 1.0)
	_road(on, 0.0)
	for i in 16:
		on.draw_rect(Rect2(74 + i * 9, 74 + (i % 2) * 6, 9, 6), P.IVORY)
	kart(on, Vector2(112, 128 - 60 * away), Color("5b8ad8"))
	kart(on, Vector2(178, 128 - 190 * away * away), Color("ff5fa8"), 0.0, away)
	Show.block(on, Vector2(145, 30), Vector2(108, 34), P.SHADE, 10, Color(P.STEEL, 0.6), 2)
	for i in 3:
		var lit := go or t > 0.1 + i * 0.13
		var tint := Color("37e8a2") if go else P.RED
		if lit:
			Show.Glow.glow(on, Vector2(113 + i * 32, 30), 24.0, Color(tint, 0.6))
		Show.disc(on, Vector2(113 + i * 32, 30), 11.0, tint if lit else Color("30343f"))
	Show.key(on, Vector2(36, 166), "W", go, 17)


## Shift and E both drift. The controller has E on its right shoulder.
static func drift_keys() -> Array:
	return ["E" if Show.Controls.pad_active else "Shift", "D"]


static func kart_drift(on: Control, t: float) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), NIGHT)
	var hub := Vector2(206, 190)
	on.draw_arc(hub, 122.0, PI, PI * 2.0, 90, P.IVORY, 78.0, true)
	for i in 48:
		on.draw_arc(hub, 122.0, PI + i * 0.066, PI + (i + 0.5) * 0.066, 4, P.CORAL, 78.0, true)
	on.draw_arc(hub, 122.0, PI, PI * 2.0, 90, Color("33344d"), 66.0, true)
	var angle := lerpf(PI * 0.98, PI * 1.72, Show.ease_in(t, 0.02, 0.98))
	var sliding := Show.during(t, 0.2, 0.8)
	var at := hub + Vector2.from_angle(angle) * 122.0
	if t > 0.2:
		for i in 14:
			var a := angle - i * 0.05
			if a > PI * 1.08 and a < PI * 1.5:
				Show.disc(on, hub + Vector2.from_angle(a) * (128.0 + 5 * (i % 3)), 4.0 + i * 0.6, Color(1, 1, 1, 0.34 - i * 0.022))
	kart(on, at, Color("ff5fa8"), angle - PI + (0.5 * Show.pulse(t, 0.14, 0.86) if t > 0.14 else 0.0) + 0.0)
	_nitro(on, 0.34 + 0.66 * Show.ease_in(t, 0.24, 0.8), false, 10)
	var keys := drift_keys()
	Show.keys(on, Vector2(212, 172), keys, keys if sliding else [], 46.0)


static func kart_boost(on: Control, t: float) -> void:
	var fast := Show.during(t, 0.28, 0.86)
	var gone := Show.ease_in(t, 0.28, 0.75)
	_road(on, t * 480.0 + gone * 700.0)
	if fast:
		for i in 6:
			var y := fposmod(i * 53.0 + t * 1600.0, 240.0) - 30.0
			on.draw_line(Vector2(84 + i * 25, y), Vector2(84 + i * 25, y + 40), Color("37d8ff80"), 2.4, true)
	kart(on, Vector2(112, lerpf(66, 216, gone)), Color("5b8ad8"))
	kart(on, Vector2(178, lerpf(132, 78, gone)), Color("ff5fa8"), 0.0, (0.8 + 0.2 * sin(t * 100.0)) if fast else 0.0)
	_nitro(on, 1.0 - 0.34 * Show.ease_in(t, 0.28, 0.6), fast)
	Show.key(on, Vector2(32, 172), "Space", Show.during(t, 0.22, 0.42), 14)


# --- Star Pinball -------------------------------------------------------------

static func _table(on: CanvasItem) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), NIGHT)
	Show.box(on, Rect2(70, 6, 150, 184), Color("23204f"), 16, Color("37d8ff"), 3)
	on.draw_arc(Vector2(145, 80), 72.0, PI, TAU, 40, Color("ff5fa880"), 3.0, true)


static func _ball(on: CanvasItem, at: Vector2) -> void:
	Show.disc(on, at, 8.0, Color("9fb4c8"))
	Show.disc(on, at + Vector2(-2, -2), 5.0, Color.WHITE)


static func _flipper(on: CanvasItem, left: bool, up: float) -> void:
	var pin := Vector2(100, 158) if left else Vector2(180, 158)
	var way := Vector2.from_angle(lerpf(0.42, -0.5, up)) * 36.0
	if not left:
		way.x = -way.x
	on.draw_line(pin, pin + way, Color("ff5fa8"), 11.0, true)
	Show.disc(on, pin, 6.5, Color("ff5fa8"))
	Show.disc(on, pin + way, 5.0, Color("ff5fa8"))
	Show.disc(on, pin, 3.0, Color.WHITE)


static func ball_launch(on: Control, t: float) -> void:
	_table(on)
	on.draw_line(Vector2(196, 70), Vector2(196, 186), Color("37d8ffa0"), 2.0, true)
	var pull := Show.ease_in(t, 0.12, 0.5) * (1.0 - Show.ease_in(t, 0.5, 0.53))
	var shot := Show.ease_in(t, 0.53, 0.72)
	var arc := Show.ease_in(t, 0.7, 0.96)
	var at := Vector2(208, lerpf(142 + 20 * pull, 78, shot))
	if arc > 0.0:
		at = Vector2(145, 80) + Vector2.from_angle(-PI * arc * 0.8) * Vector2(62, 60)
	on.draw_line(Vector2(208, 186), Vector2(208, 154 + 20 * pull), P.STEEL_LIGHT, 6.0, true)
	Show.block(on, Vector2(208, 153 + 20 * pull), Vector2(16, 6), P.AMBER, 2)
	_ball(on, at)
	Show.bar(on, Rect2(238, 40, 12, 110), 0.0, P.AMBER)
	if pull > 0.03:
		Show.box(on, Rect2(238, 150 - 110 * pull, 12, 110 * pull), P.AMBER, 6)
	Show.key(on, Vector2(36, 166), "Space", Show.during(t, 0.1, 0.5))


static func ball_flip(on: Control, t: float) -> void:
	_table(on)
	var second := t >= 0.5
	var k := fmod(t * 2.0, 1.0)
	var foot := Vector2(162, 158) if second else Vector2(118, 158)
	var top := Vector2(145, 46)
	var at := top.lerp(foot, k / 0.42 * k / 0.42) if k < 0.42 else foot.lerp(top, 1.0 - pow(1.0 - (k - 0.42) / 0.58, 2.0))
	var up := Show.pulse(k, 0.36, 0.66) if Show.during(k, 0.36, 0.66) else 0.0
	for spot: Vector2 in [Vector2(110, 70), Vector2(180, 70)]:
		Show.disc(on, spot, 14.0, Color("5b3fd0"))
		Show.ring(on, spot, 14.0, Color("37d8ff"), 3.0)
	_flipper(on, true, 0.0 if second else up)
	_flipper(on, false, up if second else 0.0)
	_ball(on, at + (Vector2(0, -10)))
	Show.key(on, Vector2(36, 158), "A", up > 0.2 and not second, 17)
	Show.key(on, Vector2(254, 158), "D", up > 0.2 and second, 17)


static func ball_cup(on: Control, t: float) -> void:
	_table(on)
	var spots := [Vector2(92, 108), Vector2(112, 66), Vector2(178, 66), Vector2(198, 108), Vector2(145, 116)]
	var lit := clampi(int(t / 0.12), 0, 5)
	var open := Show.ease_in(t, 0.62, 0.7)
	var cup := Vector2(145, 34)
	if open > 0.0:
		Show.Glow.glow(on, cup, 60.0, Color(P.AMBER, 0.8 * open))
	Show.shape(on, cup, [Vector2(-17, -8), Vector2(17, -8), Vector2(11, 14), Vector2(-11, 14)], P.AMBER if open > 0.5 else Color("5b5570"), 1.0, 0.0, P.IVORY)
	if open < 0.5:
		Show.Glow.lock(on, cup + Vector2(0, 2), 7.0, P.IVORY)
	var way := spots.duplicate()
	way.append(Vector2(145, 160))
	way.append(cup)
	var at: Vector2
	if t < 0.6:
		var i := mini(int(t / 0.12), 4)
		var before: Vector2 = Vector2(208, 90) if i == 0 else spots[i - 1]
		at = before.lerp(spots[i], fmod(t, 0.12) / 0.12)
	elif t < 0.72:
		at = (spots[4] as Vector2).lerp(Vector2(145, 160), (t - 0.6) / 0.12)
	else:
		at = Vector2(145, 160).lerp(cup, Show.ease_in(t, 0.72, 0.86))
	for i in 5:
		if i < lit:
			Show.Glow.glow(on, spots[i], 22.0, Color(P.AMBER, 0.7))
		Show.icon(on, spots[i], 22.0, "star", P.AMBER if i < lit else Color(P.STEEL, 0.5))
	if t < 0.86:
		_ball(on, at)
	Show.burst(on, cup, (t - 0.86) / 0.14, 54.0)
