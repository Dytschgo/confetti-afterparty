extends RefCounted
## The three moving pictures behind "How to play" on the skill pages.
const Show := preload("res://ui/show.gd")
const Glow := Show.Glow
const Ring := Glow.Ring
const P := Show.P
const LEFT := "chrono_singularity"
const RIGHT := "phantom_express"
const BETWEEN := "time_warp"


static func _skill(on: Control, at: Vector2, r: float, id: String, level: int, top := 6, lit := 0.0) -> void:
	var passive := id in Ring.PASSIVES
	var tone := P.AMBER if passive else P.TEAL_LIGHT
	if lit > 0.0:
		Glow.glow(on, at, r * 2.0, Color(tone, 0.55 * lit))
	Glow.face(on, at, r, id, level > 0)
	Show.ring(on, at, r + 3.0, Color(P.STEEL, 0.4), 3.0)
	Show.ring(on, at, r + 3.0, tone, 3.0, float(level) / top)
	if level > 0:
		var tag := at + Vector2(0, r + 4.0)
		Show.disc(on, tag, 10.0, P.SHADE)
		Show.ring(on, tag, 10.0, tone, 1.4)
		Show.words(on, tag, str(level), 13, P.IVORY, 700)
	else:
		Glow.lock(on, at + Vector2(0, r + 4.0), 7.0, P.STEEL_LIGHT)


## One press, one level.
static func train(on: Control, t: float, how: String) -> void:
	var at := Vector2(on.size.x * 0.5, 62)
	var presses := [0.2, 0.45, 0.7]
	var level := 0
	var down := false
	var lit := 0.0
	for moment: float in presses:
		if t >= moment:
			level += 1
		down = down or Show.during(t, moment - 0.05, moment + 0.06)
		lit = maxf(lit, Show.pulse(t, moment, moment + 0.2))
		Show.ripple(on, at, (t - moment) / 0.2, P.TEAL_LIGHT)
	_skill(on, at, 38.0, LEFT, level, 6, lit)
	if how == "mouse1":
		Show.pointer(on, at + Vector2(12, 14), down)
	Show.press(on, Vector2(on.size.x * 0.5, 142), how, down)


## Two neighbours at level 3 light the passive between them.
static func pair(on: Control, t: float) -> void:
	var a := Vector2(on.size.x * 0.5 - 74, 44)
	var b := Vector2(on.size.x * 0.5 + 74, 44)
	var mid := Vector2(on.size.x * 0.5, 118)
	var one := clampi(int(t / 0.11), 0, 3)
	var two := clampi(int((t - 0.26) / 0.11), 0, 3)
	var open := Show.ease_in(t, 0.62, 0.72)
	for side: Array in [[a, one], [b, two]]:
		var done: bool = side[1] >= 3
		on.draw_line(side[0], mid, Color(P.AMBER if done else P.STEEL, 0.9 if done else 0.35), 2.6 if done else 1.6, true)
	_skill(on, a, 27.0, LEFT, one, 3, Show.pulse(t, 0.3, 0.5))
	_skill(on, b, 27.0, RIGHT, two, 3, Show.pulse(t, 0.56, 0.75))
	_skill(on, mid, 27.0, BETWEEN, 1 if open > 0.5 else 0, 1, open * (0.6 + 0.4 * sin(t * 40.0)))
	Show.burst(on, mid, (t - 0.64) / 0.3, 52.0)


## A skill is dragged onto a key.
static func drag(on: Control, t: float, keys: Array) -> void:
	var from := Vector2(on.size.x * 0.5, 40)
	var slots := [Vector2(on.size.x * 0.5 - 66, 122), Vector2(on.size.x * 0.5, 122), Vector2(on.size.x * 0.5 + 66, 122)]
	var k := Show.ease_in(t, 0.25, 0.6)
	var there := from.lerp(slots[1], k)
	var landed := t >= 0.6
	for i in 3:
		var hot := i == 1 and landed
		Show.disc(on, slots[i], 25.0, P.GRAPHITE_DEEP)
		Show.ring(on, slots[i], 25.0, P.TEAL_LIGHT if hot else Color(P.STEEL, 0.6), 2.0)
		Show.cap(on, slots[i] + Vector2(0, 34), keys[i], hot and t < 0.72, 13)
	Glow.face(on, from, 26.0, LEFT, not Show.during(t, 0.25, 0.6))
	Show.ring(on, from, 28.0, P.TEAL_LIGHT, 2.0)
	if t >= 0.25:
		Glow.face(on, there, 23.0, LEFT)
		Show.ring(on, there, 24.0, P.TEAL_LIGHT, 2.0)
	Show.ripple(on, slots[1], (t - 0.6) / 0.2, P.TEAL_LIGHT)
	if t < 0.85:
		Show.pointer(on, there + Vector2(8, 8), Show.during(t, 0.2, 0.62))


## The same with buttons: choose the skill, press, choose the place.
static func place(on: Control, t: float, keys: Array, button: String, confirm: String) -> void:
	var from := Vector2(on.size.x * 0.5, 36)
	var on_slot := t >= 0.6
	var down := Show.during(t, 0.2, 0.32) or Show.during(t, 0.55, 0.67)
	for i in 3:
		var at := Vector2(on.size.x * 0.5 + (i - 1) * 60, 100)
		var hot := i == 1 and on_slot
		Show.disc(on, at, 22.0, P.GRAPHITE_DEEP)
		if hot:
			Glow.face(on, at, 21.0, LEFT)
		Show.ring(on, at, 22.0, P.TEAL_LIGHT if hot or (i == 1 and t > 0.38) else Color(P.STEEL, 0.6), 2.0)
	Glow.face(on, from, 25.0, LEFT)
	Show.ring(on, from, 27.0, P.TEAL_LIGHT if t < 0.38 else Color(P.STEEL, 0.6), 2.0)
	Show.ripple(on, Vector2(on.size.x * 0.5, 100), (t - 0.6) / 0.2, P.TEAL_LIGHT)
	Show.cap(on, Vector2(on.size.x * 0.5, 146), button if t < 0.45 else confirm, down, 16)
