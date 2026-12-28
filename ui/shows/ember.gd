extends RefCounted
## The moving pictures that explain the three games of the Ember Foundry.
const Show := preload("res://ui/show.gd")
const P := Show.P
const WARM := Color("2a1713")
const IRON := Color("6d4636")
const GROOVE := Color("3a221b")
const HOT := Color("ff9b3c")
const GOLD := Color("ffd27a")
const HIT := Color("37e8a2")
const SIDE := 54.0
const HOME := Vector2(64, 26)
# Tile kind (0 straight, 1 bend) and quarter turns, along two rows of three.
const TILES := [[0, 1], [0, 1], [1, 2], [1, 0], [0, 0], [1, 0]]


static func cards(site: int) -> Array:
	return [
		[[glass_turn, "Turn the tiles", 4.0, 0.6], [glass_pour, "Pour", 3.4, 0.62]],
		[[press_hit, "Strike on the mark", 3.0, 0.52], [press_four, "Four times", 4.4, 0.8]],
		[[crane_grab, "Pick up the disc", 4.2, 0.66], [crane_wait, "Let it settle", 3.2, 0.7], [crane_seat, "Set it on the ring", 3.2, 0.72]],
	][site]


# --- Glassworks ---------------------------------------------------------------

static func _pipe(on: CanvasItem, at: Vector2, bend: bool, turn: float, tint: Color, wide: float) -> void:
	on.draw_set_transform(at, turn, Vector2.ONE)
	if bend:
		on.draw_arc(Vector2(SIDE * 0.5, -SIDE * 0.5), SIDE * 0.5, PI * 0.5, PI, 20, tint, wide, true)
	else:
		on.draw_line(Vector2(0, -SIDE * 0.5), Vector2(0, SIDE * 0.5), tint, wide, true)
	on.draw_set_transform(Vector2.ZERO)


static func _tile(on: CanvasItem, cell: Vector2i, bend: bool, turn: float, hot: float) -> void:
	var at := HOME + Vector2(cell.x + 0.5, cell.y + 0.5) * SIDE
	Show.block(on, at, Vector2(SIDE - 3, SIDE - 3), IRON, 6, IRON.lightened(0.18), 1)
	_pipe(on, at, bend, turn, GROOVE, 17.0)
	if hot > 0.0:
		_pipe(on, at, bend, turn, Color(HOT, hot), 11.0)
		_pipe(on, at, bend, turn, Color(GOLD, hot), 4.0)


static func _mould(on: CanvasItem, lit: float) -> void:
	var at := HOME + Vector2(3.0, 1.5) * SIDE + Vector2(26, 0)
	if lit > 0.0:
		Show.Glow.glow(on, at, 60.0, Color(HOT, 0.8 * lit))
	for i in 10:
		on.draw_line(at + Vector2.from_angle(TAU * i / 10.0) * 17, at + Vector2.from_angle(TAU * i / 10.0) * 25, GOLD.lerp(P.BRASS, 1.0 - lit), 4.0, true)
	Show.disc(on, at, 17.0, P.BRASS)
	Show.disc(on, at, 12.0, GROOVE.lerp(GOLD, lit))


static func _pot(on: CanvasItem, tilt := 0.0) -> void:
	Show.shape(on, HOME + Vector2(-24, SIDE * 0.5), [Vector2(-18, -16), Vector2(16, -16), Vector2(12, 16), Vector2(-14, 16)], P.BRASS, 1.0, tilt, GOLD)
	Show.shape(on, HOME + Vector2(-24, SIDE * 0.5), [Vector2(-14, -13), Vector2(12, -13), Vector2(11, -6), Vector2(-13, -6)], HOT, 1.0, tilt)


## The way of the glass: right, right, down, right into the mould.
static func _board(on: CanvasItem, turn: float, hot: Array) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), WARM)
	Show.box(on, Rect2(HOME - Vector2(5, 5), Vector2(SIDE * 3 + 10, SIDE * 2 + 10)), P.BRASS.darkened(0.45), 8, P.BRASS, 2)
	_tile(on, Vector2i(0, 0), false, PI * 0.5, hot[0])
	_tile(on, Vector2i(1, 0), true, turn, hot[1])
	_tile(on, Vector2i(2, 0), false, 0.0, 0.0)
	_tile(on, Vector2i(0, 1), true, 0.0, 0.0)
	_tile(on, Vector2i(1, 1), true, 0.0, hot[2])
	_tile(on, Vector2i(2, 1), false, PI * 0.5, hot[3])


static func glass_turn(on: Control, t: float) -> void:
	# The bend starts two quarters away from joining left and below.
	var turns := 0.0
	for moment: float in [0.42, 0.62]:
		turns += Show.ease_in(t, moment, moment + 0.07)
	var done := t > 0.7
	var way := 0.55 if done else 0.0
	_board(on, PI * 0.5 * turns, [0.55, way, way, way])
	_pot(on)
	_mould(on, 0.0)
	var x := Show.ease_in(t, 0.12, 0.26)
	var at := HOME + Vector2(0.5 + x, 0.5) * SIDE
	Show.block(on, at, Vector2(SIDE, SIDE), Color.TRANSPARENT, 8, HIT if done else P.IVORY, 3)
	Show.key(on, Vector2(66, 169), "D", Show.during(t, 0.1, 0.24))
	Show.key(on, Vector2(145, 169), "Space", Show.during(t, 0.4, 0.5) or Show.during(t, 0.6, 0.7))
	Show.verdict(on, Vector2(232, 169), (t - 0.74) / 0.12, true, 11.0)


static func glass_pour(on: Control, t: float) -> void:
	var hot := []
	for i in 4:
		hot.append(maxf(0.35, Show.ease_in(t, 0.26 + i * 0.11, 0.37 + i * 0.11)))
	_board(on, PI, hot)
	_pot(on, 0.5 * Show.pulse(t, 0.14, 0.8) if Show.during(t, 0.14, 0.8) else 0.0)
	_mould(on, Show.ease_in(t, 0.7, 0.82))
	Show.burst(on, HOME + Vector2(3.0, 1.5) * SIDE + Vector2(26, 0), (t - 0.76) / 0.24, 44.0)
	Show.key(on, Vector2(145, 169), "F", Show.during(t, 0.12, 0.28), 17)


# --- Sun Press ----------------------------------------------------------------

static func _turntable(on: CanvasItem, turn: float, forged: int, drop: float, near: float) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), WARM)
	var at := Vector2(145, 92)
	on.draw_set_transform(at, 0.0, Vector2(1.0, 0.55))
	Show.disc(on, Vector2(0, 14), 104.0, Color("4a2c20"))
	Show.disc(on, Vector2.ZERO, 104.0, P.BRASS)
	Show.disc(on, Vector2.ZERO, 96.0, IRON)
	Show.ring(on, Vector2.ZERO, 58.0, Color(GOLD, 0.5), 3.0)
	for i in 4:
		var a := PI * 0.5 + turn + i * PI * 0.5
		var done := i < forged
		on.draw_arc(Vector2.ZERO, 78.0, a - 0.17, a + 0.17, 12, HIT if done else HOT, 24.0, true)
		on.draw_arc(Vector2.ZERO, 78.0, a - 0.17, a + 0.17, 12, Color(GOLD, 0.9), 8.0, true)
	on.draw_set_transform(Vector2.ZERO)
	# The mark at the front and the hammer over it.
	var mark := at + Vector2(0, 43)
	Show.block(on, mark, Vector2(50, 28), Color.TRANSPARENT, 5, HIT if near > 0.9 else P.IVORY, 3)
	var y := lerpf(26, 128, drop)
	on.draw_line(Vector2(145, 0), Vector2(145, y), P.STEEL, 12.0, true)
	Show.block(on, Vector2(145, y), Vector2(54, 34), P.BRASS, 6, GOLD, 2)
	Show.disc(on, Vector2(145, y), 8.0, GOLD)


static func press_hit(on: Control, t: float) -> void:
	var turn := lerpf(PI * 0.5, 0.0, minf(t / 0.5, 1.0))
	var drop := Show.ease_in(t, 0.48, 0.53) * (1.0 - Show.ease_in(t, 0.62, 0.78))
	var near := 1.0 - minf(absf(turn) / 0.9, 1.0)
	_turntable(on, turn, 1 if t > 0.53 else 0, drop, near)
	Show.burst(on, Vector2(145, 132), (t - 0.52) / 0.3, 60.0)
	Show.key(on, Vector2(145, 176), "Space", Show.during(t, 0.46, 0.62))


static func press_four(on: Control, t: float) -> void:
	var beat := t * 5.0
	var hits := clampi(int(beat - 0.1), 0, 4)
	var k := fmod(beat, 1.0)
	var striking := beat > 1.0 and beat < 5.0
	var turn := -minf(beat, 4.0) * PI * 0.5
	var drop := (1.0 - Show.ease_in(k, 0.05, 0.4)) * Show.ease_in(k, -0.1, 0.02) if striking else 0.0
	_turntable(on, turn, 0, drop, 1.0 if k < 0.12 or k > 0.88 else 0.0)
	for i in 4:
		Show.block(on, Vector2(109 + i * 24, 176), Vector2(20, 9), HIT if i < hits else Color(P.STEEL, 0.3), 4)
	Show.key(on, Vector2(46, 172), "Space", striking and k < 0.3)
	Show.verdict(on, Vector2(236, 172), (t - 0.86) / 0.1, true, 11.0)


# --- Magnetic Crane -----------------------------------------------------------

static func _hall(on: CanvasItem, ring_lit := 0.0) -> void:
	on.draw_rect(Rect2(0, 0, 290, 196), WARM)
	on.draw_rect(Rect2(0, 146, 290, 50), Color("4a2c20"))
	Show.box(on, Rect2(6, 10, 278, 9), P.BRASS, 3)
	var at := Vector2(226, 146)
	if ring_lit > 0.0:
		Show.Glow.glow(on, at + Vector2(0, -8), 60.0, Color(HOT, ring_lit))
	Show.block(on, at + Vector2(0, 2), Vector2(66, 12), P.BRASS, 4, GOLD, 2)
	Show.shape(on, at, [Vector2(-34, -4), Vector2(-26, -4), Vector2(-26, -16), Vector2(-34, -16)], GOLD)
	Show.shape(on, at, [Vector2(34, -4), Vector2(26, -4), Vector2(26, -16), Vector2(34, -16)], GOLD)


static func _disc(on: CanvasItem, at: Vector2) -> void:
	Show.block(on, at, Vector2(50, 12), HOT, 6, GOLD, 2)


static func _hook(on: CanvasItem, x: float, at: Vector2, live: bool) -> void:
	Show.block(on, Vector2(x, 20), Vector2(34, 16), P.BRASS, 4, GOLD, 1)
	on.draw_line(Vector2(x, 28), at, P.STEEL_LIGHT, 3.0, true)
	if live:
		Show.Glow.glow(on, at + Vector2(0, 6), 32.0, Color("69ffe1aa"))
	Show.block(on, at, Vector2(38, 14), Color("d8433a"), 5, P.IVORY if live else Color("ffb09a"), 2)


static func crane_grab(on: Control, t: float) -> void:
	_hall(on)
	var x := lerpf(170, 70, Show.ease_in(t, 0.06, 0.3))
	var held := t > 0.62
	var y := lerpf(62, 126, Show.ease_in(t, 0.34, 0.54)) - 60.0 * Show.ease_in(t, 0.7, 0.92)
	_disc(on, Vector2(70, 139) if not held else Vector2(x, y + 13))
	_hook(on, x, Vector2(x, y), held)
	var down := []
	if Show.during(t, 0.06, 0.3):
		down = ["A"]
	elif Show.during(t, 0.34, 0.54):
		down = ["S"]
	elif Show.during(t, 0.7, 0.92):
		down = ["W"]
	Show.keys(on, Vector2(82, 174), ["A", "D", "W", "S"], down)
	Show.key(on, Vector2(212, 174), "Space", Show.during(t, 0.58, 0.68))


static func crane_wait(on: Control, t: float) -> void:
	var calm := t > 0.72
	_hall(on)
	var way := Show.sway(t, 0.02, 0.74, 62.0)
	var at := Vector2(226 + way * 0.6, 92 - absf(way) * 0.12)
	_disc(on, at + Vector2(0, 13))
	_hook(on, 226, at, true)
	Show.dashes(on, Vector2(226, 108), Vector2(226, 134), HIT if calm else Color(P.IVORY, 0.4), 2.0)
	Show.verdict(on, Vector2(170, 92), (t - 0.74) / 0.12)
	Show.keys(on, Vector2(82, 174), ["A", "D", "W", "S"], [])


static func crane_seat(on: Control, t: float) -> void:
	var free := t > 0.56
	_hall(on, Show.ease_in(t, 0.56, 0.7))
	var y := lerpf(80, 118, Show.ease_in(t, 0.1, 0.4)) - 50.0 * Show.ease_in(t, 0.68, 0.9)
	_disc(on, Vector2(226, 133) if free else Vector2(226, y + 13))
	_hook(on, 226, Vector2(226, y), not free)
	Show.burst(on, Vector2(226, 126), (t - 0.58) / 0.3, 50.0)
	Show.keys(on, Vector2(82, 174), ["A", "D", "W", "S"], ["S"] if Show.during(t, 0.1, 0.4) else [])
	Show.key(on, Vector2(212, 174), "Space", Show.during(t, 0.5, 0.62))
