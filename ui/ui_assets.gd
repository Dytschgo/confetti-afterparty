extends RefCounted
## Modern-metallic UI textures (ui/art/, extracted from the approved artwork; see
## ui/art/PROVENANCE.md) and the two drawing primitives that use them.
##
## Every texture is exported at twice its 1280x720 display size and drawn at half scale,
## so the canvas_items stretch keeps it crisp up to 2560x1440. Textures load at runtime
## and every caller tolerates null, so the UI still parses and runs without ui/art/.

const DIR := "res://ui/art/"
const DRAW_SCALE := 0.5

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


## Nine-slice plate drawn at DRAW_SCALE. Slice margins are fractions of the texture so a
## re-export at another resolution keeps the same geometry. Returns a flat fallback box
## when the texture is missing.
static func plate(name: String, slice: Array, content: Array, modulate := Color.WHITE, inset := [0.0, 0.0, 0.0, 0.0], scale := DRAW_SCALE) -> StyleBox:
	var t := tex(name)
	if t == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color(0.13, 0.14, 0.15, 0.94) * modulate
		flat.border_color = Color(0.62, 0.64, 0.66)
		flat.set_border_width_all(2)
		flat.set_corner_radius_all(4)
		_content(flat, content)
		return flat
	var box := MetalBox.new()
	box.texture = t
	var size := t.get_size()
	box.slice = [slice[0] * size.x, slice[1] * size.y, slice[2] * size.x, slice[3] * size.y]
	box.modulate = modulate
	box.inset = inset
	box.scale = scale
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


class MetalBox extends StyleBox:
	# A compact HUD variant duplicates its style to trim the padding. Keep
	# the actual artwork and slice geometry when Resource.duplicate runs.
	@export_storage var texture: Texture2D
	## Slice margins in texture pixels: left, top, right, bottom.
	@export_storage var slice := [0.0, 0.0, 0.0, 0.0]
	@export_storage var modulate := Color.WHITE
	## Canvas-unit inset applied to the drawing rect (negative grows it).
	@export_storage var inset := [0.0, 0.0, 0.0, 0.0]
	@export_storage var draw_center := true
	## A larger scale gives a plate a taller header; 1.0 is the texture's own size.
	@export_storage var scale := DRAW_SCALE

	func _draw(ci: RID, rect: Rect2) -> void:
		if texture == null:
			return
		rect = rect.grow_individual(-inset[0], -inset[1], -inset[2], -inset[3])
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return
		var ts := texture.get_size()
		var k := scale
		var dl: float = slice[0] * k
		var dr: float = slice[2] * k
		var dt: float = slice[1] * k
		var db: float = slice[3] * k
		# Shrink the caps proportionally when the rect is smaller than both caps.
		if dl + dr > rect.size.x:
			var f := rect.size.x / (dl + dr)
			dl *= f
			dr *= f
		if dt + db > rect.size.y:
			var f := rect.size.y / (dt + db)
			dt *= f
			db *= f
		var sx := [0.0, slice[0], ts.x - slice[2], ts.x]
		var sy := [0.0, slice[1], ts.y - slice[3], ts.y]
		var dx := [rect.position.x, rect.position.x + dl, rect.end.x - dr, rect.end.x]
		var dy := [rect.position.y, rect.position.y + dt, rect.end.y - db, rect.end.y]
		var rid := texture.get_rid()
		for j in 3:
			for i in 3:
				if i == 1 and j == 1 and not draw_center:
					continue
				var dst := Rect2(dx[i], dy[j], dx[i + 1] - dx[i], dy[j + 1] - dy[j])
				var src := Rect2(sx[i], sy[j], sx[i + 1] - sx[i], sy[j + 1] - sy[j])
				if dst.size.x <= 0.0 or dst.size.y <= 0.0 or src.size.x <= 0.0 or src.size.y <= 0.0:
					continue
				RenderingServer.canvas_item_add_texture_rect_region(ci, dst, rid, src, modulate, false, true)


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
