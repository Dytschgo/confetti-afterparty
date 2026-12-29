extends Control
## The last page: his mask over a dark lacquer plate, how long it took, and
## what did how much of the work. The buttons stand under it.
const P = preload("res://ui/ui_theme.gd")
const Glow = preload("res://ui/afterglow.gd")
const Look = preload("res://game/factory/boss/fight_look.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const UltraManager = preload("res://game/factory/boss/boss_ultra_manager.gd")

const PLATE := Rect2(-450, -256, 900, 548)
const ROW := 40.0
const RISE := 1.1

var buttons := HBoxContainer.new()
var reduced_motion := false
## Set by the fight's screen: it draws the sword, the gun and the core.
var sign_for := Callable()
var _summary := {}
var _rows: Array = []
var painted_sources := {}
var _crown := false
var _time := 0.0
var _title := P.fight_ornate()
var _head := P.fight(600)
var _figure := P.fight(700)


func _ready() -> void:
	name = "FightReport"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	buttons.name = "ReportButtons"
	buttons.add_theme_constant_override("separation", 16)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(buttons)
	buttons.set_anchors_preset(PRESET_CENTER)
	buttons.offset_left = PLATE.position.x + 40.0
	buttons.offset_right = PLATE.end.x - 40.0
	buttons.offset_top = PLATE.end.y - 76.0
	buttons.offset_bottom = PLATE.end.y - 26.0


## The sources of the damage, the biggest first.
static func shares(summary: Dictionary) -> Array:
	var out := []
	var by: Dictionary = summary.get("damage_by", {})
	for id: String in by:
		if float(by[id]) >= 1.0:
			out.append([id, float(by[id])])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return out


static func named(id: String) -> String:
	return {"blade": "Blade", "gun": "Gun", "riposte": "Riposte"}.get(id, "") if id in ["blade", "gun", "riposte"] else Skills.display_name(id)


static func tint(id: String) -> Color:
	match id:
		"blade": return Look.POISE
		"gun": return Look.BREATH
		"riposte": return Look.BLOOD.lightened(0.15)
	return UltraManager.spec(id).get("accent", Look.GOLD)


func open(summary: Dictionary, crown: bool) -> void:
	_summary = summary
	_rows = shares(summary)
	_crown = crown
	_time = 0.0
	show()
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	if not reduced_motion or _time < RISE + 1.0:
		queue_redraw()


## A key in the fight's own metal. The first one is gold.
static func dress(button: Button, first: bool) -> void:
	button.custom_minimum_size = Vector2(236, 50)
	button.add_theme_font_override("font", P.fight(700))
	button.add_theme_font_size_override("font_size", 18)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxFlat.new()
		var up: bool = state.begins_with("hover") or state == "pressed"
		box.bg_color = (Color("f0c878") if up else Color("d9a94f")) if first else (Color("4a2618") if up else Color("22100d"))
		box.border_color = Look.GOLD_PALE if first or up else Look.GOLD
		box.set_border_width_all(1)
		box.set_corner_radius_all(3)
		box.anti_aliasing = true
		box.content_margin_left = 18
		box.content_margin_right = 18
		if state == "focus":
			box.draw_center = false
			box.border_color = Color.WHITE
			box.set_border_width_all(2)
			box.set_expand_margin_all(3)
			box.set_corner_radius_all(5)
		button.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color("241007") if first else Look.GOLD_PALE)


func _write(at: Vector2, text: String, font: Font, px: int, ink: Color, side := 0.0) -> float:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var base := at + Vector2(-wide * side, (font.get_ascent(px) - font.get_descent(px)) * 0.5)
	draw_string_outline(font, base.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(0.05, 0.02, 0.015, 0.7))
	draw_string(font, base.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
	return wide


func _rise(late: float) -> float:
	return 1.0 if reduced_motion else 1.0 - pow(1.0 - clampf((_time - late) / RISE, 0.0, 1.0), 3.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.012, 0.012, 0.5))
	draw_set_transform((size * 0.5).round())
	var crest := Vector2(0, PLATE.position.y + 4.0)
	# Long rays behind him, slowly turning.
	var turn := 0.0 if reduced_motion else _time * 0.05
	for i in 24:
		var way := Vector2.from_angle(turn + TAU * i / 24.0)
		var edge := way.orthogonal() * (26.0 if i % 2 else 15.0)
		var reach := 420.0 if i % 2 else 330.0
		draw_polygon(PackedVector2Array([crest, crest + way * reach + edge, crest + way * reach - edge]),
				PackedColorArray([Color(Look.POISE, 0.34), Color(Look.POISE, 0.0), Color(Look.POISE, 0.0)]))
	_plate()
	var bob := 0.0 if reduced_motion else sin(_time * 1.3) * 2.0
	Glow.glow(self, crest, 150.0, Color(Look.POISE, 0.5))
	draw_texture_rect(Look.MASK, Rect2(crest + Vector2(-102, -102 + bob), Vector2(204, 204)), false)
	_write(Vector2(0, PLATE.position.y + 124.0), "Proprietor Vanquished", _title, 42, Look.GOLD_PALE, 0.5)
	Look.flourish(self, Vector2(0, PLATE.position.y + 162.0), 330.0 * _rise(0.0), Look.GOLD, true, 8.0)
	_clock()
	_damage()


## Black-red lacquer with a stepped gold frame.
func _plate() -> void:
	var corner := func(box: Rect2, cut: float) -> PackedVector2Array:
		return PackedVector2Array([box.position + Vector2(cut, 0), Vector2(box.end.x - cut, box.position.y), Vector2(box.end.x - cut, box.position.y + cut), Vector2(box.end.x, box.position.y + cut),
				Vector2(box.end.x, box.end.y - cut), Vector2(box.end.x - cut, box.end.y - cut), Vector2(box.end.x - cut, box.end.y), Vector2(box.position.x + cut, box.end.y),
				Vector2(box.position.x + cut, box.end.y - cut), Vector2(box.position.x, box.end.y - cut), Vector2(box.position.x, box.position.y + cut), box.position + Vector2(cut, cut)])
	var outer: PackedVector2Array = corner.call(PLATE, 16.0)
	var tones := PackedColorArray()
	for p in outer:
		tones.append(Color("3a1512f4").lerp(Color("0f0607fa"), (p.y - PLATE.position.y) / PLATE.size.y))
	draw_polygon(outer, tones)
	for ring: Array in [[0.0, 16.0, Look.GOLD, 2.5], [7.0, 16.0, Color(Look.GOLD_DIM, 0.9), 1.0]]:
		var line: PackedVector2Array = corner.call(PLATE.grow(-ring[0]), ring[1])
		line.append(line[0])
		draw_polyline(line, ring[2], ring[3], true)


func _clock() -> void:
	var mid := PLATE.position.x + 175.0
	var top := PLATE.position.y + 202.0
	var seconds := int(float(_summary.get("time_seconds", 0.0)) * _rise(0.0))
	_write(Vector2(mid, top), "Time", _head, 18, Look.GOLD, 0.5)
	_write(Vector2(mid, top + 50.0), "%d:%02d" % [seconds / 60, seconds % 60], _figure, 68, P.IVORY, 0.5)
	var tries := int(_summary.get("tries", 1))
	var lines := ["First try" if tries <= 1 else "Try %d" % tries]
	if _summary.get("half", false):
		lines.append("From the second half")
	if _summary.get("second_try", false):
		lines.append("With a second try")
	for i in lines.size():
		_write(Vector2(mid, top + 104.0 + i * 24.0), lines[i], _head, 18, Look.GOLD_PALE if i == 0 else Look.GOLD, 0.5)
	if _crown:
		var at := Vector2(mid, top + 134.0 + lines.size() * 24.0)
		Glow.glow(self, at, 52.0, Color(Look.POISE, 0.45))
		var crown: Texture2D = P.A.tex("item_crown")
		var px := crown.get_size() * (64.0 / crown.get_height())
		draw_texture_rect(crown, Rect2(at - px * 0.5, px), false)
	draw_line(Vector2(PLATE.position.x + 326.0, top - 6.0), Vector2(PLATE.position.x + 326.0, PLATE.end.y - 100.0), Color(Look.GOLD_DIM, 0.8), 1.0)


func _damage() -> void:
	var left := PLATE.position.x + 362.0
	var right := PLATE.end.x - 44.0
	var top := PLATE.position.y + 202.0
	var total := 0.0
	for row: Array in _rows:
		total += row[1]
	var label := "Damage"
	if _summary.has("effective_dps"):
		label += "    ·    %.1f DPS" % _summary.effective_dps
	_write(Vector2(left, top), label, _head, 18, Look.GOLD)
	_write(Vector2(right, top), P.count(roundi(maxf(total, float(_summary.get("damage_dealt", 0.0))) * _rise(0.0))), _figure, 22, P.IVORY, 1.0)
	# All six Ultras can contribute alongside blade, gun and riposte in
	# practice. Keep the labels full size and fit the emblems to the row.
	painted_sources.clear()
	var pitch := minf(ROW, 214.0 / maxi(1, _rows.size()))
	var emblem := minf(1.0, (pitch - 3.0) / 33.0)
	var origin := (size * 0.5).round()
	for i in _rows.size():
		var id: String = _rows[i][0]
		var worth: float = _rows[i][1]
		var tone := tint(id)
		var k := _rise(0.12 * (i + 1))
		var y := top + 36.0 + i * pitch
		var at := Vector2(left + 15.0, y)
		var edge := Vector2.ONE * (33.0 * emblem)
		painted_sources[id] = Rect2(origin + at - edge * 0.5, edge)
		draw_set_transform(origin + at, 0.0, Vector2.ONE * emblem)
		if id in ["blade", "gun", "riposte"]:
			if sign_for.is_valid():
				sign_for.call(self, id, Vector2.ZERO)
		else:
			Glow.face(self, Vector2.ZERO, 15.0, id)
			draw_arc(Vector2.ZERO, 15.5, 0.0, TAU, 40, tone, 1.5, true)
		draw_set_transform(origin)
		_write(Vector2(left + 44.0, y), named(id), _head, 18, P.IVORY)
		var track := Rect2(left + 256.0, y - 4.0, right - left - 256.0 - 78.0, 8.0)
		draw_rect(track.grow(1.0), Color(0, 0, 0, 0.55))
		var share := worth / maxf(1.0, float(_rows[0][1])) * k
		Look._shaded(self, Rect2(track.position, Vector2(track.size.x * share, track.size.y)), tone.lightened(0.25), tone.darkened(0.3))
		_write(Vector2(right, y), P.count(roundi(worth * k)), _figure, 18, Look.GOLD_PALE, 1.0)
