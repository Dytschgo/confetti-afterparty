extends RefCounted
## The Afterglow surfaces. Plates, buttons and wells are drawn as dark glass with
## thin lit edges. Pictures and small control icons come from ui/art/.
## See ui/art/PROVENANCE.md for their sources.
##
## Callers name a surface in plate(); GLASS below says how that one looks.

const DIR := "res://ui/art/"
const DRAW_SCALE := 0.5

# The colours of docs/interaction-options/Afterglow-SP.html.
const ICE := Color("69ffe1")
const AQUA := Color("06ead2")
const AMBER := Color("ffc146")
const PANEL := Color("06242c")

# top and bottom fill, top and bottom of the outline, corner radius; then
# optionally: spark (light along the top edge), bar (light down the left side),
# glow and shadow (outside the plate).
const GLASS := {
	"dialog_frame": {"fill": [Color("051d24F8"), Color("03161cFA")], "line": [Color("4fb5b0a0"), Color("33646a80")], "radius": 14, "spark": ICE, "shadow": 34},
	"shop_shell": {"fill": [Color("06222aFC"), Color("010d13FC")], "line": [Color("4fb5b0c0"), Color("33646a80")], "radius": 14, "shadow": 40},
	"dock": {"fill": [Color("07242cF5"), Color("020d13FA")], "line": [Color("4fb5b0b0"), Color("33646a60")], "radius": 0, "shadow": 34},
	"room_plate": {"fill": [Color("072830E6"), Color("02131aE6")], "line": [Color("4fb5b0a0"), Color("33646a80")], "radius": 8},
	"objective_plate": {"fill": [Color("06222aE0"), Color("02131aE0")], "line": [Color("4fb5b070"), Color("33646a60")], "radius": 8, "bar": ICE},
	"cash_plate": {"fill": [Color("072830E6"), Color("02131aE6")], "line": [Color("ffc14690"), Color("7a5a2b80")], "radius": 8},
	"pending_plate": {"fill": [Color("06222aD8"), Color("02131aD8")], "line": [Color("ffc14650"), Color("7a5a2b50")], "radius": 7},
	"tool_plate": {"fill": [Color("06222aE0"), Color("02131aE0")], "line": [Color("4fb5b070"), Color("33646a60")], "radius": 7},
	"alert_plate": {"fill": [Color("08262eF0"), Color("02131aF0")], "line": [Color("69ffe1b0"), Color("33646a90")], "radius": 10, "spark": ICE},
	"prompt_plate": {"fill": [Color("072830EA"), Color("02131aEA")], "line": [Color("4fb5b0a0"), Color("33646a80")], "radius": 9},
	"progress_plate": {"fill": [Color("072830E6"), Color("02131aE6")], "line": [Color("4fb5b0a0"), Color("33646a80")], "radius": 10},
	"bag_plate": {"fill": [Color("072830E6"), Color("02131aE6")], "line": [Color("4fb5b0a0"), Color("33646a80")], "radius": 10},
	"unload_plate": {"fill": [Color("072830F0"), Color("02131aF0")], "line": [Color("ffc146a0"), Color("7a5a2b90")], "radius": 10, "spark": AMBER},
	"relic_shelf": {"fill": [Color("072830D0"), Color("02131aD0")], "line": [Color("4fb5b080"), Color("33646a70")], "radius": 38},
	"keycap": {"fill": [Color("0c3640"), Color("04181f")], "line": [Color("8ccbc8"), Color("5b8a8c")], "radius": 6},
	"delta_chip": {"fill": [Color("06222aF0"), Color("02131aF0")], "line": [Color("ffc146b0"), Color("7a5a2b90")], "radius": 7},
	"stat_plate": {"fill": [Color("0b333cB0"), Color("051c23B0")], "line": [Color("4fb5b080"), Color("33646a50")], "radius": 9},
	"slot_empty": {"fill": [Color("0a2c34B8"), Color("03161cB8")], "line": [Color("4fb5b060"), Color("33646a50")], "radius": 10},
	"slot_owned": {"fill": [Color("0d4149D0"), Color("052129D0")], "line": [Color("69ffe1D0"), Color("06ead280")], "radius": 10, "glow": Color("06ead22A")},
	"readout_plate": {"fill": [Color("0a2c34"), Color("03161c")], "line": [Color("4fb5b070"), Color("33646a60")], "radius": 6},
	"button_primary": {"fill": [Color("ffe08e"), Color("f7ab38")], "line": [Color("fff0bd"), Color("d08a2a")], "radius": 7, "glow": Color("ffb33a26")},
	"button_primary_hover": {"fill": [Color("ffeaa8"), Color("ffbd52")], "line": [Color("fff8dc"), Color("eaa540")], "radius": 7, "glow": Color("ffb33a59")},
	"button_primary_down": {"fill": [Color("eab150"), Color("cf872a")], "line": [Color("ffde85"), Color("a86d1e")], "radius": 7},
	"button_secondary": {"fill": [Color("0d3640D8"), Color("06222aD8")], "line": [Color("649b97b0"), Color("4a7a7a90")], "radius": 7},
	"button_secondary_hover": {"fill": [Color("124c57F0"), Color("0a323bF0")], "line": [Color("69ffe1"), Color("38b5a6")], "radius": 7, "glow": Color("06ead22A")},
	"button_pressed": {"fill": [Color("08333b"), Color("0b434c")], "line": [Color("69ffe1"), Color("38b5a6")], "radius": 7},
	"button_disabled": {"fill": [Color("18384066"), Color("12303866")], "line": [Color("649b9740"), Color("649b9730")], "radius": 7},
	"button_focus_overlay": {"fill": [Color("69ffe100"), Color("69ffe100")], "line": [Color("9bffeca0"), Color("69ffe190")], "radius": 9, "width": 1.4, "grow": 3.0},
	"shop_row": {"fill": [Color("0a2c34B0"), Color("051c23B0")], "line": [Color("649b9750"), Color("649b9730")], "radius": 8},
	"shop_row_selected": {"fill": [Color("0f4b54E0"), Color("08323aE0")], "line": [Color("69ffe1D0"), Color("06ead280")], "radius": 8, "bar": ICE},
	"slider_track": {"fill": [Color("010a0eF0"), Color("06222aF0")], "line": [Color("33646a"), Color("649b97")], "radius": 9},
	"slider_fill": {"fill": [Color("7dffe9"), Color("08bfae")], "line": [Color("c9fff5"), Color("06ead2")], "radius": 9},
	"progress_track": {"fill": [Color("01080c"), Color("04181f")], "line": [Color("28484f"), Color("33646a")], "radius": 5},
	"progress_fill": {"fill": [Color("8affec"), Color("07c9b6")], "line": [Color("d4fff7"), Color("06ead2")], "radius": 5, "glow": Color("06ead240")},
	"well": {"fill": [Color("010a0eE0"), Color("04181fE0")], "line": [Color("28484f"), Color("33646a")], "radius": 8},
	"tab_number": {"fill": [Color("0d6f69"), Color("08433f")], "line": [Color("69ffe1a0"), Color("06ead260")], "radius": 5},
}

static var _cache := {}


## Returns ui/art/<name>.png (or .jpg), or null when the file is unavailable.
static func tex(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	var t: Texture2D = null
	for ext in [".png", ".jpg"]:
		var path: String = DIR + name + ext
		if ResourceLoader.exists(path):
			t = load(path) as Texture2D
			break
	_cache[name] = t
	return t


## The theme and HUD still pass slice coordinates. Glass uses the content
## margins and the inset alone. A negative inset extends an edge off screen.
static func plate(name: String, _slice: Array, content: Array, modulate := Color.WHITE, inset := [0.0, 0.0, 0.0, 0.0]) -> StyleBox:
	var box := glass(name, content)
	box.modulate = modulate
	box.inset = inset
	return box


static func glass(name: String, content := []) -> Glass:
	var look: Dictionary = GLASS.get(name, GLASS.slot_empty)
	var box := Glass.new()
	box.top = look.fill[0]
	box.bottom = look.fill[1]
	box.line_top = look.line[0]
	box.line_bottom = look.line[1]
	box.radius = look.radius
	box.width = look.get("width", 1.0)
	box.grow = look.get("grow", 0.0)
	box.spark = look.get("spark", Color.TRANSPARENT)
	box.bar = look.get("bar", Color.TRANSPARENT)
	box.glow = look.get("glow", Color.TRANSPARENT)
	box.shadow = look.get("shadow", 0.0)
	if content:
		_content(box, content)
	return box


static func _content(box: StyleBox, c: Array) -> void:
	box.content_margin_left = c[0]
	box.content_margin_top = c[1]
	box.content_margin_right = c[2]
	box.content_margin_bottom = c[3]


## A texture that reports, and draws at, DRAW_SCALE of its source size (for theme icons
## such as slider thumbs and toggles that Godot draws at their own size).
static func half(name: String, modulate := Color.WHITE) -> Texture2D:
	var t := tex(name)
	if t == null:
		return null
	var h := HalfTexture.new()
	h.source = t
	h.modulate = modulate
	return h


## Dark glass: a fill that runs from top to bottom, a thin outline that does the
## same, and light where the edge catches it.
class Glass extends StyleBox:
	@export_storage var top := Color.BLACK
	@export_storage var bottom := Color.BLACK
	@export_storage var line_top := Color.TRANSPARENT
	@export_storage var line_bottom := Color.TRANSPARENT
	@export_storage var radius := 8.0
	@export_storage var width := 1.0
	## Draws this much larger than the control: focus rings stand off their button.
	@export_storage var grow := 0.0
	@export_storage var spark := Color.TRANSPARENT
	@export_storage var bar := Color.TRANSPARENT
	@export_storage var glow := Color.TRANSPARENT
	@export_storage var shadow := 0.0
	@export_storage var modulate := Color.WHITE
	## Canvas-unit inset applied to the drawing rect (negative grows it).
	@export_storage var inset := [0.0, 0.0, 0.0, 0.0]

	func _draw(ci: RID, rect: Rect2) -> void:
		rect = rect.grow_individual(-inset[0], -inset[1], -inset[2], -inset[3]).grow(grow)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return
		var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
		if shadow > 0.0:
			_halo(ci, rect, r, Color(0, 0.02, 0.03, 0.6 * modulate.a), shadow, 10.0)
		if glow.a > 0.0:
			_halo(ci, rect, r, glow * modulate, 10.0, 0.0)
		var points := outline(rect.grow(-0.5), r)
		var fill := PackedColorArray()
		var edge := PackedColorArray()
		for p in points:
			var k := clampf((p.y - rect.position.y) / rect.size.y, 0.0, 1.0)
			fill.append(top.lerp(bottom, k) * modulate)
			edge.append(line_top.lerp(line_bottom, k) * modulate)
		if top.a > 0.0 or bottom.a > 0.0:
			RenderingServer.canvas_item_add_triangle_array(ci, fan(points.size()), points, fill)
		if bar.a > 0.0:
			RenderingServer.canvas_item_add_polyline(ci, _side(rect, r), PackedColorArray([bar * modulate]), 3.0, true)
		points.append(points[0])
		edge.append(edge[0])
		if line_top.a > 0.0 or line_bottom.a > 0.0:
			RenderingServer.canvas_item_add_polyline(ci, points, edge, width, true)
		if spark.a > 0.0:
			var y := rect.position.y + 0.5
			var from := rect.position.x + r
			var to := rect.position.x + minf(rect.size.x - r, maxf(rect.size.x * 0.6, 60.0))
			for thick: Array in [[5.0, 0.16], [1.6, 0.95]]:
				RenderingServer.canvas_item_add_polyline(ci, PackedVector2Array([Vector2(from, y), Vector2(lerpf(from, to, 0.3), y), Vector2(to, y)]),
						PackedColorArray([Color(spark, 0.0), Color(spark, thick[1] * modulate.a), Color(spark, 0.0)]), thick[0], true)

	func _side(rect: Rect2, r: float) -> PackedVector2Array:
		var x := rect.position.x + 1.5
		return PackedVector2Array([Vector2(x, rect.position.y + r * 0.7), Vector2(x, rect.end.y - r * 0.7)])

	func _halo(ci: RID, rect: Rect2, r: float, tint: Color, wide: float, down: float) -> void:
		var soft := StyleBoxFlat.new()
		# A shadow lies under the whole plate; light only stands round it.
		soft.draw_center = down > 0.0
		soft.bg_color = Color.TRANSPARENT
		soft.set_corner_radius_all(int(r))
		soft.shadow_color = tint
		soft.shadow_size = int(wide)
		soft.shadow_offset = Vector2(0, down)
		soft.draw(ci, rect)

	## The triangles of a convex outline. Unlike a polygon, they may be as thin
	## as a bar that has only just begun to fill.
	static func fan(count: int) -> PackedInt32Array:
		var out := PackedInt32Array()
		for i in count - 2:
			out.append_array([0, i + 1, i + 2])
		return out

	static func outline(rect: Rect2, r: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		r = minf(r, minf(rect.size.x, rect.size.y) * 0.5)
		if r < 1.0:
			return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
		var steps := clampi(ceili(r * 0.6), 4, 14)
		var middles := [Vector2(rect.end.x - r, rect.position.y + r), rect.end - Vector2(r, r), Vector2(rect.position.x + r, rect.end.y - r), rect.position + Vector2(r, r)]
		for c in 4:
			for i in steps + 1:
				var p: Vector2 = middles[c] + Vector2.from_angle(-PI * 0.5 + (c + float(i) / steps) * PI * 0.5) * r
				# On a round end two corners meet in one point. Twice the same point
				# would leave a hairline across the plate.
				if points.is_empty() or p.distance_squared_to(points[-1]) > 0.01:
					points.append(p)
		if points[0].distance_squared_to(points[-1]) <= 0.01:
			points.remove_at(points.size() - 1)
		return points


class HalfTexture extends Texture2D:
	var source: Texture2D
	var modulate := Color.WHITE

	func _get_width() -> int:
		return int(round(source.get_width() * DRAW_SCALE))

	func _get_height() -> int:
		return int(round(source.get_height() * DRAW_SCALE))

	func _has_alpha() -> bool:
		return true

	func _is_pixel_opaque(x: int, y: int) -> bool:
		return true

	func _draw(ci: RID, pos: Vector2, mod: Color, transpose: bool) -> void:
		_draw_rect(ci, Rect2(pos, Vector2(_get_width(), _get_height())), false, mod, transpose)

	func _draw_rect(ci: RID, rect: Rect2, tile: bool, mod: Color, transpose: bool) -> void:
		RenderingServer.canvas_item_add_texture_rect(ci, rect, source.get_rid(), false, mod * modulate, transpose)

	func _draw_rect_region(ci: RID, rect: Rect2, src: Rect2, mod: Color, transpose: bool, clip_uv: bool) -> void:
		var scaled := Rect2(src.position / DRAW_SCALE, src.size / DRAW_SCALE)
		RenderingServer.canvas_item_add_texture_rect_region(ci, rect, source.get_rid(), scaled, mod * modulate, transpose, clip_uv)
