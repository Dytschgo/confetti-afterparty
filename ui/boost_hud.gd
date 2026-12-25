extends VBoxContainer
## Top-left stack of active boost badges. It lives in the HUD's RoomCluster
## under the room and objective plates, so it never covers them and the
## milestone notice that follows the cluster stacks below it.
##
## Pure view: never takes mouse input or focus. Data comes from, in order:
## a manager bound with bind(), a list pushed with show_list(), or the
## journey.boosts of the nearest ancestor with a journey (found by itself).
## Hidden while nothing runs, so empty play keeps the original layout.

const P := preload("ui_theme.gd")
# A pushed list stays authoritative for this long before auto-pull resumes.
const MANUAL_HOLD := 1.0
const SEEK_SECONDS := 0.5

var reduced_motion := false
var _bound = null
var _found = null
var _found_journey = null
var _manual: Array = []
var _manual_age := INF
var _seek := 0.0
var _badges := {}
var _font_name: Font
var _font_time: Font
static var _icon_cache := {}


func _init() -> void:
	name = "BoostStack"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_theme_constant_override("separation", 6)
	visible = false
	_font_name = P.font(700, false, 1)
	_font_time = P.font(600, true)


## Follow a BoostManager directly (journey.boosts). Pass null to unbind.
func bind(manager) -> void:
	_bound = manager


## Show an explicit list in BoostManager.active_list() format.
func show_list(list: Array) -> void:
	_manual = list
	_manual_age = 0.0


func _process(delta: float) -> void:
	_manual_age += delta
	var list := _pull(delta)
	_sync(list)
	if _badges.is_empty():
		if visible:
			visible = false
		return
	if not visible:
		visible = true
	var gone: Array[StringName] = []
	for id: StringName in _badges:
		var badge: Badge = _badges[id]
		if badge.advance(delta, reduced_motion):
			gone.append(id)
	for id in gone:
		var badge: Badge = _badges[id]
		_badges.erase(id)
		badge.queue_free()


func _pull(delta: float) -> Array:
	if _bound != null and is_instance_valid(_bound):
		return _bound.active_list()
	if _manual_age <= MANUAL_HOLD:
		return _manual
	_seek -= delta
	if _seek <= 0.0 or (_found != null and not is_instance_valid(_found)):
		_seek = SEEK_SECONDS
		_discover()
	if _found != null and is_instance_valid(_found):
		return _found.active_list()
	return []


# The HUD's owner (hotel or Grand Tour) carries the session journey.
func _discover() -> void:
	_found = null
	var node := get_parent()
	while node:
		if "journey" in node:
			var journey = node.get("journey")
			if journey != null and is_instance_valid(journey) and "boosts" in journey and journey.boosts != null:
				_found = journey.boosts
				_found_journey = journey
				_read_motion(journey)
				return
		node = node.get_parent()


func _read_motion(journey) -> void:
	var hotel = journey.get("hotel")
	if hotel != null and is_instance_valid(hotel) and hotel.get("settings") is Dictionary:
		reduced_motion = bool(hotel.settings.get("reduce_motion", false))


func _sync(list: Array) -> void:
	var live := {}
	for item in list:
		if not item is Dictionary or not item.has("id"):
			continue
		var id := StringName(item.id)
		live[id] = true
		var badge: Badge = _badges.get(id)
		if badge == null or badge.leaving:
			if badge != null:
				_badges.erase(id)
				badge.queue_free()
			badge = Badge.new()
			badge.id = id
			badge.name = "Boost_" + str(id)
			badge.font_name = _font_name
			badge.font_time = _font_time
			badge.born = 1.0 if reduced_motion else 0.0
			_badges[id] = badge
			add_child(badge)
		badge.take(item)
		var path := str(item.get("icon", ""))
		if path != badge.icon_path:
			badge.icon_path = path
			badge.icon = icon_for(path)
	for id: StringName in _badges:
		if not live.has(id):
			(_badges[id] as Badge).leaving = true


static func icon_for(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _icon_cache.has(path):
		return _icon_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	_icon_cache[path] = tex
	return tex


## One art-deco pill: icon well, name, live seconds and a depleting bar.
class Badge extends Control:
	const SIZE := Vector2(232, 50)
	const WARN_SECONDS := 5.0
	const POP_SECONDS := 0.24
	const FADE_SECONDS := 0.3
	const INK := Color("102c39")
	const PLATE := Color("0f1d24")
	const BRASS := Color("e4ab58")
	const IVORY := Color("fff3ce")
	var id: StringName
	var label := ""
	var short := ""
	var color := Color("ffe177")
	var tag := &"all"
	var icon: Texture2D
	var icon_path := ""
	var remaining := 0.0
	var ratio := 1.0
	var shown := -1.0
	var born := 0.0
	var fade := 1.0
	var leaving := false
	var font_name: Font
	var font_time: Font
	var _clock := 0.0
	var _reduced := false
	var _box := StyleBoxFlat.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = SIZE
		_box.anti_aliasing = true
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	func take(item: Dictionary) -> void:
		label = str(item.get("label", "Boost"))
		short = str(item.get("short", label))
		var c = item.get("color", color)
		color = c if c is Color else Color(str(c))
		tag = StringName(item.get("vfx_tag", &"all"))
		remaining = maxf(0.0, float(item.get("remaining", 0.0)))
		ratio = clampf(float(item.get("ratio", 1.0)), 0.0, 1.0)
		if shown < 0.0:
			shown = ratio
		var spoken := "%s boost, %d seconds left" % [label, ceili(remaining)]
		if get("accessibility_name") != null and get("accessibility_name") != spoken:
			set("accessibility_name", spoken)

	## Returns true once a finished badge has faded out.
	func advance(delta: float, reduced: bool) -> bool:
		_reduced = reduced
		_clock = fmod(_clock + delta, TAU * 8.0)
		born = minf(1.0, born + delta / POP_SECONDS) if not reduced else 1.0
		if leaving:
			ratio = 0.0
			remaining = 0.0
			fade = maxf(0.0, fade - delta / FADE_SECONDS) if not reduced else 0.0
		# The bar eases toward the timer, so refreshes slide up smoothly.
		shown = ratio if reduced else move_toward(shown, ratio, maxf(delta * 1.6, absf(ratio - shown) * delta * 9.0))
		queue_redraw()
		return leaving and fade <= 0.0

	func _warning() -> bool:
		return not leaving and remaining > 0.0 and remaining < WARN_SECONDS

	func _draw() -> void:
		var pop := 1.0 - pow(1.0 - born, 3.0)
		var alpha := pop * fade
		if alpha <= 0.0:
			return
		draw_set_transform(Vector2(-(1.0 - pop) * 18.0, 0.0))
		var pulse := 0.0
		if _warning() and not _reduced:
			pulse = 0.5 + 0.5 * sin(_clock * 7.0)
		var r := Rect2(Vector2.ZERO, SIZE)
		# Shadow, plate and a stepped deco border.
		_pill(r.grow(1.5).abs(), Color(0, 0, 0, 0.35 * alpha), 0.0)
		_pill(r, Color(PLATE, 0.9 * alpha), 0.0)
		var edge := BRASS.lerp(color, 0.35 + 0.45 * pulse)
		_pill(r, Color(edge, alpha), 1.6)
		_pill(r.grow(-3.5), Color(edge, 0.28 * alpha), 1.0)
		# Chevron step on the right shoulder.
		for k in 3:
			var x := SIZE.x - 9.0 - k * 4.0
			draw_line(Vector2(x, 7), Vector2(x + 3, 10), Color(edge, (0.55 - k * 0.15) * alpha), 1.2, true)
		# Icon well.
		var c := Vector2(25, 25)
		draw_circle(c, 21.0, Color(INK, alpha), true, -1, true)
		draw_circle(c, 21.0, Color(color, (0.75 + 0.25 * pulse) * alpha), false, 2.0, true)
		if icon != null:
			draw_texture_rect(icon, Rect2(c - Vector2(17, 17), Vector2(34, 34)), false, Color(1, 1, 1, alpha))
		else:
			_glyph(c, alpha)
		# Name and seconds.
		var px := 13
		var seconds := "%ds" % ceili(remaining)
		var time_w := font_time.get_string_size(seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x if font_time else 28.0
		var room := SIZE.x - 56.0 - time_w - 18.0
		var title := label.to_upper()
		if font_name and font_name.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			title = short.to_upper()
		if font_name:
			draw_string(font_name, Vector2(54, 21), title, HORIZONTAL_ALIGNMENT_LEFT, room, px, Color(IVORY, alpha))
		if font_time:
			var tint := color.lerp(Color.WHITE, 0.35 * pulse)
			draw_string(font_time, Vector2(SIZE.x - 14.0 - time_w, 22), seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(tint, alpha))
		# Depleting bar with quarter ticks and a bright leading edge.
		var bar := Rect2(54, 30, SIZE.x - 68.0, 8)
		draw_rect(bar, Color(INK, 0.95 * alpha))
		var fill := bar
		fill.size.x = bar.size.x * clampf(shown, 0.0, 1.0)
		if fill.size.x > 0.5:
			var glow := 0.18 + 0.22 * pulse
			draw_rect(fill, Color(color.lerp(Color.WHITE, glow * 0.5), alpha))
			draw_rect(Rect2(fill.position, Vector2(fill.size.x, 2)), Color(1, 1, 1, 0.28 * alpha))
			draw_rect(Rect2(fill.end.x - 2.0, fill.position.y, 2.0, fill.size.y), Color(1, 1, 1, (0.55 + 0.4 * pulse) * alpha))
		for q in [0.25, 0.5, 0.75]:
			var x: float = bar.position.x + bar.size.x * q
			draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(PLATE, 0.8 * alpha), 1.0)
		draw_rect(bar, Color(edge, 0.55 * alpha), false, 1.0)
		draw_set_transform(Vector2.ZERO)

	# Rounded on the left like a pill, squared deco corner on the right.
	func _pill(r: Rect2, tint: Color, width: float) -> void:
		var box := _box
		box.bg_color = tint if width <= 0.0 else Color(0, 0, 0, 0)
		box.draw_center = width <= 0.0
		box.border_color = tint
		box.set_border_width_all(int(ceilf(width)) if width > 0.0 else 0)
		box.corner_radius_top_left = int(r.size.y * 0.5)
		box.corner_radius_bottom_left = int(r.size.y * 0.5)
		box.corner_radius_top_right = 6
		box.corner_radius_bottom_right = 6
		draw_style_box(box, r)

	# Fallback emblem until the boost PNGs are imported.
	func _glyph(c: Vector2, alpha: float) -> void:
		var ink := Color(color, alpha)
		var light := Color(IVORY, 0.9 * alpha)
		match tag:
			&"speed":
				for k in 2:
					var x := -7.0 + k * 8.0
					draw_polyline(PackedVector2Array([c + Vector2(x, -9), c + Vector2(x + 7, 0), c + Vector2(x, 9)]), ink, 3.0, true)
			&"reach":
				var leaf := PackedVector2Array()
				for i in 17:
					var a := PI * i / 16.0
					leaf.append(c + Vector2(cos(a) * 11.0, -sin(a) * 6.0).rotated(-0.7))
				for i in 17:
					var a := PI + PI * i / 16.0
					leaf.append(c + Vector2(cos(a) * 11.0, -sin(a) * 6.0).rotated(-0.7))
				draw_colored_polygon(leaf, ink)
				draw_line(c + Vector2(-9, 8), c + Vector2(8, -7), light, 1.5, true)
			&"power":
				for k in 3:
					draw_arc(c, 4.0 + k * 4.0, k * 1.2, k * 1.2 + PI * 1.3, 14, ink if k != 1 else light, 2.2, true)
			&"venue":
				var star := PackedVector2Array()
				for i in 10:
					var rr := 11.0 if i % 2 == 0 else 4.5
					star.append(c + Vector2.UP.rotated(i * PI / 5.0) * rr)
				draw_colored_polygon(star, ink)
			_:
				for i in 8:
					var d := Vector2.UP.rotated(i * PI / 4.0)
					draw_line(c + d * 5.0, c + d * (12.0 if i % 2 == 0 else 9.0), ink, 2.0, true)
				draw_circle(c, 4.5, light, true, -1, true)
