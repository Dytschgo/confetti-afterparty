extends Control
## A brief, named sign for each passive that actually fired. Six fixed places
## above the shelf (two under health in the arena), with no queue to outlive
## the action. An earlier sign keeps its place when the next one arrives.
const Ring = preload("res://game/campaign/skill_ring.gd")
const Options = preload("res://game/options.gd")
const P = preload("res://ui/ui_theme.gd")
const Glow = preload("res://ui/afterglow.gd")
const LIFE := 1.65
const ROW := 64.0
const TINT := {
	"overdrive": P.AMBER, "magnet": P.TEAL_LIGHT, "time_warp": Color("c0adff"),
	"shock": Color("65e6ff"), "supernova": Color("ff9161"), "disco_ball": Color("ff91ed"),
}
var active := {}
var fight := false
var _plate := P.A.glass("tool_plate")


func _ready() -> void:
	name = "PassiveCues"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_TOP_LEFT if fight else PRESET_TOP_RIGHT)
	if fight:
		_plate.top = Color("241c18ec")
		_plate.bottom = Color("0f0b0be0")
	_plate.radius = 24.0
	hide()
	set_process(false)
	visibility_changed.connect(_visibility)


func play(id: String, quiet: bool) -> void:
	if id not in Ring.PASSIVES or not is_inside_tree() \
			or get_tree().paused or not get_parent().is_visible_in_tree():
		return
	# A granted Shockwave can genuinely fire again before the first sign fades.
	# Reuse that place. Redrawing a cooldown never enters this method.
	if active.has(id):
		active[id].age = 0.0
		active[id].still = quiet or Options.reduced
		queue_redraw()
		return
	var used := []
	for entry: Dictionary in active.values():
		used.append(entry.slot)
	for i in Ring.PASSIVES.size():
		if i not in used:
			active[id] = {"age": 0.0, "slot": i, "still": quiet or Options.reduced}
			break
	_layout()
	show()
	set_process(true)


func _layout() -> void:
	var rows := 0
	var words := PackedStringArray()
	for id: String in active:
		words.append(Ring.NAMES[id])
		rows = maxi(rows, active[id].slot + 1)
	accessibility_name = ", ".join(words)
	size = Vector2(250, rows * ROW)
	position = Vector2(24, 74) if fight else Vector2(get_parent_control().size.x - size.x, -size.y - 6)
	queue_redraw()


func flash(id: String) -> float:
	if not active.has(id) or active[id].still:
		return 0.0
	return maxf(0.0, 1.0 - float(active[id].age) * 1.6)


func _process(delta: float) -> void:
	var expired := false
	var moving := false
	for id: String in active.keys():
		var entry: Dictionary = active[id]
		entry.age += delta
		if entry.age >= LIFE:
			active.erase(id)
			expired = true
		elif not entry.still or entry.age > LIFE - 0.3:
			moving = true
	if active.is_empty():
		clear()
	elif expired:
		_layout()
	elif moving:
		queue_redraw()


func _visibility() -> void:
	if visible and not is_visible_in_tree():
		clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		clear()


func clear() -> void:
	if active.is_empty() and not visible:
		return
	active.clear()
	accessibility_name = ""
	hide()
	set_process(false)


func _draw() -> void:
	for id: String in active:
		var entry: Dictionary = active[id]
		var age: float = entry.age
		var alpha := 1.0 - smoothstep(LIFE - 0.3, LIFE, age)
		var t := 0.32 if entry.still else age
		var color := Color(TINT[id], alpha)
		var at := Vector2(31, 0.5 * ROW + ROW * entry.slot)
		if not fight:
			at = size - at
		if not entry.still:
			at.x += (-10.0 if fight else 10.0) * (1.0 - smoothstep(0.0, 0.16, t))
			if not fight and t < 0.88 and Ring.DURATION.has(id):
				draw_set_transform(get_global_transform_with_canvas().affine_inverse() * get_viewport_rect().get_center())
				_intake(id, t, Color(color, 1.0 - smoothstep(0.48, 0.88, t)))
		draw_set_transform(at.round())
		_badge(id, t, color)


func _badge(id: String, t: float, color: Color) -> void:
	var font := P.fight(700, 1) if fight else P.font(700)
	var px := roundi((18 if fight else 21) * Options.text)
	var words: String = Ring.NAMES[id]
	var wide := ceilf(font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	var x := 37.0 if fight else -37.0 - wide
	var text_y := (font.get_ascent(px) - font.get_descent(px)) * 0.5
	_plate.modulate.a = color.a
	_plate.line_top = Color(P.GOLD if fight else color, 0.8)
	_plate.line_bottom = Color(P.BRASS if fight else color, 0.34)
	draw_style_box(_plate, Rect2(-24.0 if fight else x - 19.0, -22, wide + 80, 44))
	draw_string(font, Vector2(x, text_y).round(), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(P.IVORY, color.a))
	Glow.glow(self, Vector2.ZERO, 40, Color(color, 0.58 * color.a))
	draw_circle(Vector2.ZERO, 27, Color(P.SHADE, color.a), true, -1, true)
	draw_arc(Vector2.ZERO, 25, 0, TAU, 48, color, 2.0, true)
	match id:
		"overdrive": _turbine(t, color)
		"magnet": _magnet(t, color)
		"time_warp": _clock(t, color)
		"shock": _bolt(t, color)
		"supernova": _nova(t, color)
		"disco_ball": _disco(t, color)


func _turbine(t: float, color: Color) -> void:
	var turn := 7.0 * t + 1.5 * t * t
	for i in 6:
		var blade := Vector2.from_angle(turn + i * TAU / 6.0)
		draw_colored_polygon(PackedVector2Array([blade * 5, blade.rotated(-0.35) * 19,
				blade.rotated(0.24) * 18, blade.rotated(0.65) * 7]), color if i % 2 else Color(P.IVORY, color.a))
	draw_circle(Vector2.ZERO, 4, color, true, -1, true)


func _magnet(t: float, color: Color) -> void:
	draw_arc(Vector2(0, 4), 10, 0, PI, 20, color, 6, true)
	for side: float in [-1.0, 1.0]:
		var pole := Vector2(10 * side, 4)
		draw_line(pole, pole + Vector2.UP * 12, color, 6, true)
		draw_line(pole + Vector2.UP * 12, pole + Vector2.UP * 17, Color(P.IVORY, color.a), 6, true)
		var part := fposmod(t * 1.65 + side * 0.25, 1.0)
		var strip := Vector2(side * (2.0 + part * 7), -20.0 + part * 6)
		draw_line(strip, strip + Vector2.from_angle(t * 7) * 5, Color(P.GOLD, color.a), 3, true)


func _clock(t: float, color: Color) -> void:
	for i in 12:
		var way := Vector2.from_angle(i * TAU / 12.0)
		draw_line(way * (14 if i % 3 == 0 else 17), way * 20, color, 2, true)
	var hand := -t * 5.0 - PI * 0.5
	draw_arc(Vector2.ZERO, 11, hand, hand + 1.8, 18, Color(color, 0.48 * color.a), 4, true)
	draw_line(Vector2.ZERO, Vector2.from_angle(hand) * 15, Color(P.IVORY, color.a), 3, true)
	draw_line(Vector2.ZERO, Vector2.from_angle(0.65 - t) * 9, color, 3, true)
	draw_circle(Vector2.ZERO, 3, color, true, -1, true)


func _bolt(t: float, color: Color) -> void:
	for i in 2:
		var pulse := fposmod(t * 1.45 + i * 0.5, 1.0)
		draw_circle(Vector2.ZERO, 6.0 + pulse * 18.0, Color(color, (1.0 - pulse) * color.a), false, 3, true)
	draw_colored_polygon(PackedVector2Array([Vector2(6, -20), Vector2(-12, 3), Vector2(-2, 3),
			Vector2(-7, 20), Vector2(12, -4), Vector2(2, -4)]), Color(P.IVORY, color.a))


func _nova(t: float, color: Color) -> void:
	for i in 8:
		var way := Vector2.from_angle(i * TAU / 8.0 + t * 0.35)
		var side := way.orthogonal() * 4.5
		var reach := 16.0 + cos(t * 7.0 + i * PI) * 5.0
		draw_colored_polygon(PackedVector2Array([side, way * reach, -side]), color)
	draw_circle(Vector2.ZERO, 6, Color(P.IVORY, color.a), true, -1, true)


func _disco(t: float, color: Color) -> void:
	for i in 5:
		var ray := Vector2.DOWN.rotated((i - 2) * 0.57 + sin(t * 4) * 0.23)
		draw_line(Vector2(0, -4), ray * 20, Color.from_hsv(0.14 * i, 0.63, 1, color.a), 2.5, true)
	var hub := Vector2(0, -5)
	draw_circle(hub, 13, Color(P.GRAPHITE_DEEP, color.a), true, -1, true)
	draw_circle(hub, 13, color, false, 1.5, true)
	for row in range(-2, 3):
		for col in range(-2, 3):
			var tile := Vector2(col, row) * 4.5
			if tile.length() < 11.0:
				var light := cos(col * 1.3 + row * 2.6 + t * 6.0)
				draw_rect(Rect2(hub + tile - Vector2.ONE * 1.8, Vector2.ONE * 3.6),
						Color.from_hsv(0.76 + row * 0.08, 0.37 - light * 0.33, 0.8 + light * 0.2, color.a))


## Separate lanes around the open sight. The count sits immediately to its
## right and receipts rise above it. These strokes never enter either lane.
func _intake(id: String, t: float, color: Color) -> void:
	match id:
		"overdrive":
			# Thrust builds along the casing, just below the intake.
			for i in 5:
				var part := fposmod(t * 1.9 + i * 0.41, 1.0)
				var tail := Vector2(40, 139) + Vector2(145 * part, (i - 2) * 10)
				var head := tail + Vector2(60 + i * 3, 14)
				_stroke(PackedVector2Array([tail, head]), Color(color, color.a * sin(part * PI)), 3)
			for i in 3:
				var tip := Vector2(198 + i * 17 + 50 * smoothstep(0.0, 0.7, t), 163)
				_stroke(PackedVector2Array([tip - Vector2(11, 17), tip, tip - Vector2(17, -13)]), color, 4)
		"magnet":
			# Paper follows the field inwards from both sides of the brush.
			for side: float in [-1.0, 1.0]:
				for i in 3:
					var progress := fposmod(t * 1.32 + i / 3.0, 1.0)
					var trail := PackedVector2Array()
					for n in 8:
						var f := progress + n * 0.034
						trail.append(Vector2(side * (233 - 143 * f), 36 + (27 + 10 * i) * sin(2.45 * f)))
					var tint := Color(color, color.a * sin(progress * PI))
					_stroke(trail, tint, 2.5)
					var scrap := trail[-1]
					var spin := Vector2.from_angle(progress * 7 + i) * 5
					_stroke(PackedVector2Array([scrap - spin, scrap + spin]), Color(P.GOLD if i == 1 else P.IVORY, tint.a), 5)
		"time_warp":
			# Reverse a dial above the receipt. A moving highlight picks out
			# each tick in order without flashing the view or tinting the room.
			var hand := lerpf(0.69, -0.69, smoothstep(0.0, 0.8, t))
			var arc := PackedVector2Array()
			for i in range(-8, 9):
				var angle := i * 0.08
				var way := Vector2.UP.rotated(angle)
				arc.append(way * 187)
				var lit := 1.0 - smoothstep(0.0, 0.25, absf(hand - angle))
				_stroke(PackedVector2Array([way * 187, way * (177.0 - 7.0 * lit - (6 if i % 4 == 0 else 0))]),
						color.lerp(Color(P.IVORY, color.a), lit), 2 + lit)
			_stroke(arc, color, 2)
			var needle := Vector2.UP.rotated(hand)
			_stroke(PackedVector2Array([needle * 166, needle * 195]), Color(P.GOLD, color.a), 4)


func _stroke(line: PackedVector2Array, color: Color, width: float) -> void:
	draw_polyline(line, Color(P.SHADE, color.a * 0.78), width + 3.0, true)
	draw_polyline(line, color, width, true)
