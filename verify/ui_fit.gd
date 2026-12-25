extends RefCounted
## Finds layout faults in a visible screen: controls that overlap, leave their
## parent or the screen, text that is cut off, and anything in a header that
## crosses the cream strip painted on the plate. Returns one line per fault.
const EDGE := 0.6


## strip: where header content must stay, in the coordinates of `frame`.
## screen: what must hold everything; the window unless a test scales its own.
static func faults(root: Control, frame: Control = null, strip := Rect2(), screen := Rect2()) -> PackedStringArray:
	var out := PackedStringArray()
	if not screen.has_area():
		screen = root.get_viewport().get_visible_rect()
	var touch: Array[Control] = []
	var texts: Array[Control] = []
	for node: Node in root.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree():
			continue
		var seen := drawn(c)
		# A long page scrolls down, never sideways. What is scrolled out of
		# sight cannot lie over anything; half a row at the edge is fine too.
		var window := _scroll_window(c)
		if window.has_area():
			if seen.has_area() and (seen.position.x < window.position.x - 8 or seen.end.x > window.end.x + 8):
				out.append("%s is wider than its scrolling page: %s in %s" % [c.name, seen, window])
			if not window.encloses(seen):
				continue
		if c is BaseButton or c is Slider:
			touch.append(c)
		if seen.has_area() and not screen.grow(EDGE).encloses(seen):
			out.append("%s leaves the screen: %s" % [c.name, seen])
		if c is Label or c is Button:
			var cut := _cut_text(c)
			if cut:
				out.append(cut)
			if not c.text.is_empty():
				texts.append(c)
		var parent := c.get_parent() as Control
		if parent and parent != root and (c is Label or c is BaseButton) and c.name != "UnityMark" and seen.has_area() \
				and not parent.get_global_rect().grow(EDGE).encloses(seen):
			out.append("%s sticks out of %s: %s in %s" % [c.name, parent.name, seen, parent.get_global_rect()])
	_overlaps(touch, touch, out)
	_overlaps(texts, touch, out)
	_overlaps(texts, texts, out)
	if frame:
		var lane := frame.get_global_transform() * strip
		for c: Control in frame.find_children("*", "Control", true, false):
			if (c is Label or c is BaseButton or c is ColorRect) and c.is_visible_in_tree():
				var seen := drawn(c)
				if seen.has_area() and seen.position.y < lane.end.y + 4.0 and not lane.grow(EDGE).encloses(seen):
					out.append("%s crosses the header strip: %s in %s" % [c.name, seen, lane])
	return out


static func _scroll_window(c: Control) -> Rect2:
	var above := c.get_parent()
	while above is Control:
		if above is ScrollContainer:
			return above.get_global_rect()
		above = above.get_parent()
	return Rect2()


## The part of a control the player sees: a label is its letters.
static func drawn(c: Control) -> Rect2:
	if c.has_method("drawn_rect"):
		var own: Rect2 = c.call("drawn_rect")
		return c.get_global_transform() * own
	if c is Label:
		if c.text.is_empty():
			return Rect2()
		var font := c.get_theme_font("font")
		var px := c.get_theme_font_size("font_size")
		if c.autowrap_mode != TextServer.AUTOWRAP_OFF or "\n" in c.text:
			return c.get_global_rect()
		var ink := Vector2(minf(font.get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, c.size.x), px * 0.75)
		var at := (c.size - ink) * 0.5
		if c.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT:
			at.x = c.get_theme_stylebox("normal").get_margin(SIDE_LEFT)
		elif c.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
			at.x = c.size.x - ink.x - c.get_theme_stylebox("normal").get_margin(SIDE_RIGHT)
		return c.get_global_transform() * Rect2(at, ink)
	return c.get_global_rect()


static func _cut_text(c: Control) -> String:
	if c.text.is_empty() or c.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return ""
	var px := c.get_theme_font_size("font_size")
	var wide := c.get_theme_font("font").get_multiline_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var room := c.size.x - (c.get_theme_stylebox("normal").get_minimum_size().x if c is Label else 0.0)
	return "%s cuts off '%s': %.0f in %.0f" % [c.name, c.text, wide, room] if wide > room + 1.0 else ""


static func _overlaps(these: Array[Control], those: Array[Control], out: PackedStringArray) -> void:
	for i in these.size():
		for j in range(i + 1 if these == those else 0, those.size()):
			var a := these[i]
			var b := those[j]
			if a == b or a.is_ancestor_of(b) or b.is_ancestor_of(a):
				continue
			var shared := drawn(a).intersection(drawn(b))
			if shared.size.x > EDGE and shared.size.y > EDGE:
				out.append("%s overlaps %s by %s" % [a.name, b.name, shared.size])


## Where a plate's texture is cream across its middle: the painted strip, at
## the plate's own drawing scale, as top and bottom.
static func painted_strip(path: String, scale: float) -> Vector2:
	var image := (load(path) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	var rows: Array[int] = []
	for y in image.get_height() / 4:
		if is_cream(image.get_pixel(image.get_width() / 2, y)):
			rows.append(y)
	return Vector2(rows[0], rows[-1] + 1) * scale


## True when a point of a plate drawn at `size` lands on cream artwork.
static func on_cream(path: String, scale: float, size: Vector2, at: Vector2) -> bool:
	var image := (load(path) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	var x := at.x / scale if at.x < size.x * 0.5 else image.get_width() - (size.x - at.x) / scale
	return is_cream(image.get_pixel(int(x), int(at.y / scale)))


static func is_cream(c: Color) -> bool:
	return c.r > 0.8 and c.g > 0.74 and c.b > 0.64 and c.r - c.b > 0.03
