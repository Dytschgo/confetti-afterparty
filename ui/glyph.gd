extends Control
## The small line icons of the whole interface, drawn in one weight so they match:
## messages, menus, rooms and tutorials. `Glyph.new("key", 22)` or Glyph.paint().
const P := preload("ui_theme.gd")

var kind := "":
	set(value):
		if kind != value:
			kind = value
			queue_redraw()
var tint := P.TEAL_LIGHT:
	set(value):
		tint = value
		queue_redraw()
## A bar through the icon: this is lost, or not possible.
var struck := false:
	set(value):
		struck = value
		queue_redraw()


func _init(which := "", side := 22.0, color := P.TEAL_LIGHT) -> void:
	kind = which
	tint = color
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var side := minf(size.x, size.y)
	var box := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
	paint(self, kind, box, tint)
	if struck:
		var a := box.position + Vector2(0.12, 0.12) * side
		var b := box.position + Vector2(0.88, 0.88) * side
		draw_line(a, b, P.SHADE, side * 0.2, true)
		draw_line(a, b, P.CORAL, side * 0.085, true)


const NAMES := ["star", "check", "lock", "unlock", "key", "door", "cash", "bag", "clock", "bolt", "trophy", "gear", "broom",
	"rooms", "warning", "find", "gift", "game", "ship", "paper", "guide", "heart", "home", "skull", "sword", "flask", "wind",
	"flame", "wave", "note", "save", "pin", "power", "ring", "arrow", "vacuum", "train", "crown", "hit", "bounce", "ultra",
	"cross", "again", "eye", "hand", "camera", "mail", "bell", "swing", "anchor", "flag", "case", "drum", "ball", "shell", "glass", "hammer", "magnet", "crate"]


static func paint(on: CanvasItem, what: String, box: Rect2, ink: Color) -> void:
	var s := box.size.x
	var o := box.position
	var w := maxf(1.4, s * 0.085)
	var at := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var line := func(points: Array, closed := false) -> void:
		var path := PackedVector2Array()
		for p: Array in points:
			path.append(o + Vector2(p[0], p[1]) * s)
		if closed:
			path.append(path[0])
		on.draw_polyline(path, ink, w, true)
	var fill := func(points: Array) -> void:
		var path := PackedVector2Array()
		for p: Array in points:
			path.append(o + Vector2(p[0], p[1]) * s)
		on.draw_colored_polygon(path, ink)
		on.draw_polyline(path + PackedVector2Array([path[0]]), ink, 0.8, true)
	var arc := func(x: float, y: float, r: float, from := 0.0, to := TAU) -> void:
		on.draw_arc(o + Vector2(x, y) * s, r * s, from, to, 28, ink, w, true)
	var dot := func(x: float, y: float, r: float) -> void:
		on.draw_circle(o + Vector2(x, y) * s, r * s, ink, true, -1.0, true)
	match what:
		"star":
			var tips := []
			for i in 10:
				var r := 0.46 if i % 2 == 0 else 0.2
				tips.append([0.5 + sin(PI * i / 5.0) * r, 0.52 - cos(PI * i / 5.0) * r])
			fill.call(tips)
		"check": line.call([[0.16, 0.54], [0.4, 0.78], [0.86, 0.24]])
		"lock", "unlock":
			var up := 0.0 if what == "lock" else -0.1
			fill.call([[0.2, 0.46], [0.8, 0.46], [0.8, 0.9], [0.2, 0.9]])
			line.call([[0.32, 0.46], [0.32, 0.32 + up]])
			arc.call(0.5, 0.32 + up, 0.18, PI, TAU)
			if what == "lock":
				line.call([[0.68, 0.46], [0.68, 0.32]])
		"key":
			arc.call(0.3, 0.36, 0.19)
			line.call([[0.43, 0.5], [0.86, 0.9]])
			line.call([[0.7, 0.74], [0.82, 0.62]])
			line.call([[0.83, 0.87], [0.93, 0.76]])
		"door":
			line.call([[0.24, 0.92], [0.24, 0.1], [0.76, 0.1], [0.76, 0.92]])
			line.call([[0.1, 0.92], [0.9, 0.92]])
			dot.call(0.62, 0.53, 0.06)
		"cash":
			arc.call(0.5, 0.5, 0.42)
			line.call([[0.65, 0.34], [0.5, 0.29], [0.37, 0.37], [0.42, 0.48], [0.58, 0.53], [0.63, 0.64], [0.5, 0.72], [0.35, 0.66]])
			line.call([[0.5, 0.2], [0.5, 0.8]])
		"bag":
			line.call([[0.3, 0.32], [0.14, 0.62], [0.2, 0.9], [0.8, 0.9], [0.86, 0.62], [0.7, 0.32]], true)
			line.call([[0.3, 0.32], [0.38, 0.12], [0.62, 0.12], [0.7, 0.32]])
		"clock":
			arc.call(0.5, 0.5, 0.42)
			line.call([[0.5, 0.24], [0.5, 0.52], [0.68, 0.62]])
		"bolt", "power": fill.call([[0.6, 0.04], [0.2, 0.56], [0.46, 0.56], [0.38, 0.96], [0.8, 0.42], [0.54, 0.42]])
		"trophy":
			fill.call([[0.28, 0.1], [0.72, 0.1], [0.68, 0.44], [0.56, 0.58], [0.44, 0.58], [0.32, 0.44]])
			arc.call(0.27, 0.26, 0.13, PI * 0.5, PI * 1.5)
			arc.call(0.73, 0.26, 0.13, -PI * 0.5, PI * 0.5)
			line.call([[0.5, 0.56], [0.5, 0.84]])
			line.call([[0.28, 0.88], [0.72, 0.88]])
		"gear":
			arc.call(0.5, 0.5, 0.26)
			dot.call(0.5, 0.5, 0.08)
			for i in 8:
				var way := Vector2.from_angle(TAU * i / 8.0)
				line.call([[0.5 + way.x * 0.28, 0.5 + way.y * 0.28], [0.5 + way.x * 0.44, 0.5 + way.y * 0.44]])
		"broom":
			line.call([[0.86, 0.08], [0.48, 0.54]])
			fill.call([[0.38, 0.46], [0.6, 0.64], [0.42, 0.92], [0.08, 0.76]])
		"rooms":
			for cell: Array in [[0.1, 0.1], [0.56, 0.1], [0.1, 0.56], [0.56, 0.56]]:
				line.call([[cell[0], cell[1]], [cell[0] + 0.34, cell[1]], [cell[0] + 0.34, cell[1] + 0.34], [cell[0], cell[1] + 0.34]], true)
		"warning":
			line.call([[0.5, 0.1], [0.94, 0.88], [0.06, 0.88]], true)
			line.call([[0.5, 0.38], [0.5, 0.62]])
			dot.call(0.5, 0.75, 0.055)
		"find":
			arc.call(0.42, 0.42, 0.28)
			line.call([[0.63, 0.63], [0.9, 0.9]])
		"gift":
			line.call([[0.08, 0.34], [0.92, 0.34], [0.92, 0.52], [0.08, 0.52]], true)
			line.call([[0.16, 0.52], [0.16, 0.92], [0.84, 0.92], [0.84, 0.52]])
			line.call([[0.5, 0.34], [0.5, 0.92]])
			arc.call(0.36, 0.21, 0.13)
			arc.call(0.64, 0.21, 0.13)
		"cross":
			line.call([[0.2, 0.2], [0.8, 0.8]])
			line.call([[0.8, 0.2], [0.2, 0.8]])
		"again":
			arc.call(0.5, 0.52, 0.34, -PI * 0.3, PI * 1.35)
			fill.call([[0.5, 0.02], [0.82, 0.2], [0.54, 0.4]])
		"eye":
			var top := []
			var low := []
			for i in 13:
				var x := 0.04 + 0.92 * i / 12.0
				top.append([x, 0.5 - 0.27 * sin(PI * i / 12.0)])
				low.append([x, 0.5 + 0.27 * sin(PI * i / 12.0)])
			line.call(top)
			line.call(low)
			dot.call(0.5, 0.5, 0.13)
		"hand":
			fill.call([[0.3, 0.92], [0.12, 0.6], [0.2, 0.54], [0.32, 0.64], [0.32, 0.12], [0.44, 0.12], [0.46, 0.44], [0.56, 0.42], [0.66, 0.46], [0.78, 0.5], [0.84, 0.6], [0.8, 0.78], [0.72, 0.92]])
		"camera":
			line.call([[0.06, 0.28], [0.3, 0.28], [0.38, 0.14], [0.62, 0.14], [0.7, 0.28], [0.94, 0.28], [0.94, 0.84], [0.06, 0.84]], true)
			arc.call(0.5, 0.54, 0.18)
		"mail":
			line.call([[0.08, 0.22], [0.92, 0.22], [0.92, 0.8], [0.08, 0.8]], true)
			line.call([[0.08, 0.24], [0.5, 0.56], [0.92, 0.24]])
		"bell":
			fill.call([[0.14, 0.72], [0.2, 0.44], [0.34, 0.26], [0.5, 0.2], [0.66, 0.26], [0.8, 0.44], [0.86, 0.72]])
			line.call([[0.06, 0.86], [0.94, 0.86]])
			dot.call(0.5, 0.12, 0.07)
		"swing":
			line.call([[0.14, 0.08], [0.86, 0.08]])
			line.call([[0.5, 0.08], [0.28, 0.68]])
			dot.call(0.26, 0.74, 0.14)
			arc.call(0.5, 0.08, 0.72, PI * 0.36, PI * 0.5)
		"anchor":
			arc.call(0.5, 0.18, 0.1)
			line.call([[0.5, 0.28], [0.5, 0.9]])
			line.call([[0.3, 0.42], [0.7, 0.42]])
			arc.call(0.5, 0.54, 0.36, PI * 0.06, PI * 0.94)
		"flag":
			line.call([[0.2, 0.06], [0.2, 0.94]])
			fill.call([[0.22, 0.1], [0.88, 0.3], [0.22, 0.52]])
		"case":
			line.call([[0.06, 0.32], [0.94, 0.32], [0.94, 0.86], [0.06, 0.86]], true)
			line.call([[0.34, 0.32], [0.34, 0.14], [0.66, 0.14], [0.66, 0.32]])
			line.call([[0.28, 0.32], [0.28, 0.86]])
			line.call([[0.72, 0.32], [0.72, 0.86]])
		"drum":
			line.call([[0.1, 0.36], [0.1, 0.8], [0.32, 0.92], [0.68, 0.92], [0.9, 0.8], [0.9, 0.36]])
			line.call([[0.1, 0.36], [0.32, 0.46], [0.68, 0.46], [0.9, 0.36], [0.68, 0.26], [0.32, 0.26]], true)
			line.call([[0.62, 0.34], [0.94, 0.06]])
		"ball":
			dot.call(0.5, 0.5, 0.4)
		"shell":
			line.call([[0.5, 0.88], [0.06, 0.5], [0.12, 0.28], [0.28, 0.14], [0.5, 0.08], [0.72, 0.14], [0.88, 0.28], [0.94, 0.5]], true)
			line.call([[0.5, 0.86], [0.28, 0.16]])
			line.call([[0.5, 0.86], [0.72, 0.16]])
			line.call([[0.5, 0.86], [0.5, 0.12]])
			line.call([[0.34, 0.92], [0.66, 0.92]])
		"crate":
			line.call([[0.04, 0.26], [0.96, 0.26], [0.96, 0.8], [0.04, 0.8]], true)
			for x: float in [0.24, 0.42, 0.6, 0.78]:
				line.call([[x, 0.38], [x, 0.68]])
		"glass":
			line.call([[0.14, 0.12], [0.86, 0.12], [0.86, 0.88], [0.14, 0.88]], true)
			line.call([[0.14, 0.5], [0.5, 0.5], [0.5, 0.88]])
		"hammer":
			fill.call([[0.16, 0.1], [0.84, 0.1], [0.84, 0.4], [0.16, 0.4]])
			line.call([[0.5, 0.4], [0.5, 0.94]])
		"magnet":
			arc.call(0.5, 0.42, 0.32, PI, TAU)
			line.call([[0.18, 0.42], [0.18, 0.86]])
			line.call([[0.82, 0.42], [0.82, 0.86]])
			line.call([[0.08, 0.7], [0.28, 0.7]])
			line.call([[0.72, 0.7], [0.92, 0.7]])
		"game":
			line.call([[0.28, 0.28], [0.72, 0.28], [0.92, 0.5], [0.86, 0.76], [0.66, 0.66], [0.34, 0.66], [0.14, 0.76], [0.08, 0.5]], true)
			line.call([[0.22, 0.47], [0.42, 0.47]])
			line.call([[0.32, 0.37], [0.32, 0.57]])
			dot.call(0.68, 0.46, 0.06)
		"ship":
			fill.call([[0.06, 0.6], [0.94, 0.6], [0.8, 0.86], [0.2, 0.86]])
			line.call([[0.28, 0.58], [0.28, 0.38], [0.72, 0.38], [0.72, 0.58]])
			line.call([[0.52, 0.38], [0.52, 0.14], [0.66, 0.14], [0.66, 0.38]])
		"paper":
			fill.call([[0.1, 0.34], [0.38, 0.16], [0.54, 0.42], [0.26, 0.6]])
			fill.call([[0.58, 0.18], [0.84, 0.26], [0.76, 0.52], [0.52, 0.44]])
			fill.call([[0.42, 0.62], [0.7, 0.58], [0.76, 0.84], [0.48, 0.9]])
		"guide":
			fill.call([[0.5, 0.06], [0.84, 0.92], [0.5, 0.72], [0.16, 0.92]])
		"arrow":
			line.call([[0.1, 0.5], [0.88, 0.5]])
			line.call([[0.6, 0.22], [0.88, 0.5], [0.6, 0.78]])
		"heart": fill.call([[0.5, 0.9], [0.1, 0.5], [0.08, 0.3], [0.2, 0.15], [0.36, 0.14], [0.5, 0.28], [0.64, 0.14], [0.8, 0.15], [0.92, 0.3], [0.9, 0.5]])
		"home":
			line.call([[0.06, 0.5], [0.5, 0.1], [0.94, 0.5]])
			line.call([[0.2, 0.42], [0.2, 0.9], [0.8, 0.9], [0.8, 0.42]])
			line.call([[0.42, 0.9], [0.42, 0.62], [0.58, 0.62], [0.58, 0.9]])
		"skull":
			arc.call(0.5, 0.42, 0.34, PI * 0.8, PI * 2.2)
			line.call([[0.23, 0.62], [0.32, 0.72], [0.32, 0.9], [0.68, 0.9], [0.68, 0.72], [0.77, 0.62]])
			dot.call(0.37, 0.46, 0.085)
			dot.call(0.63, 0.46, 0.085)
		"sword":
			line.call([[0.9, 0.1], [0.36, 0.64]])
			line.call([[0.2, 0.56], [0.44, 0.8]])
			line.call([[0.32, 0.68], [0.12, 0.88]])
		"flask":
			line.call([[0.4, 0.1], [0.4, 0.38], [0.16, 0.82], [0.24, 0.92], [0.76, 0.92], [0.84, 0.82], [0.6, 0.38], [0.6, 0.1]])
			line.call([[0.32, 0.1], [0.68, 0.1]])
			fill.call([[0.3, 0.64], [0.7, 0.64], [0.78, 0.84], [0.22, 0.84]])
		"wind":
			line.call([[0.06, 0.36], [0.6, 0.36]])
			arc.call(0.6, 0.23, 0.13, -PI * 0.9, PI * 0.5)
			line.call([[0.06, 0.58], [0.78, 0.58]])
			arc.call(0.78, 0.71, 0.13, -PI * 0.5, PI * 0.8)
		"flame": fill.call([[0.52, 0.04], [0.8, 0.42], [0.82, 0.66], [0.66, 0.9], [0.4, 0.92], [0.2, 0.74], [0.2, 0.5], [0.36, 0.36], [0.42, 0.52], [0.54, 0.4]])
		"wave":
			for y: float in [0.34, 0.62]:
				var path := []
				for i in 17:
					path.append([0.06 + 0.88 * i / 16.0, y - sin(i * PI / 4.0) * 0.1])
				line.call(path)
		"note":
			dot.call(0.3, 0.78, 0.13)
			line.call([[0.42, 0.78], [0.42, 0.14], [0.8, 0.26], [0.8, 0.46]])
		"save":
			line.call([[0.12, 0.12], [0.72, 0.12], [0.88, 0.28], [0.88, 0.88], [0.12, 0.88]], true)
			line.call([[0.3, 0.88], [0.3, 0.56], [0.7, 0.56], [0.7, 0.88]])
			line.call([[0.32, 0.12], [0.32, 0.32], [0.62, 0.32], [0.62, 0.12]])
		"pin":
			arc.call(0.5, 0.36, 0.26, PI * 0.86, PI * 2.14)
			line.call([[0.26, 0.47], [0.5, 0.94], [0.74, 0.47]])
			dot.call(0.5, 0.36, 0.09)
		"ring":
			arc.call(0.5, 0.5, 0.42)
			arc.call(0.5, 0.5, 0.2)
		"vacuum":
			fill.call([[0.34, 0.5], [0.84, 0.42], [0.92, 0.78], [0.3, 0.78]])
			line.call([[0.4, 0.5], [0.34, 0.16], [0.16, 0.2], [0.14, 0.72]])
			line.call([[0.04, 0.82], [0.26, 0.82]])
			dot.call(0.74, 0.82, 0.12)
		"train":
			line.call([[0.2, 0.14], [0.8, 0.14], [0.8, 0.72], [0.2, 0.72]], true)
			line.call([[0.2, 0.44], [0.8, 0.44]])
			dot.call(0.34, 0.58, 0.05)
			dot.call(0.66, 0.58, 0.05)
			line.call([[0.32, 0.74], [0.2, 0.92]])
			line.call([[0.68, 0.74], [0.8, 0.92]])
		"crown": fill.call([[0.06, 0.26], [0.3, 0.5], [0.5, 0.14], [0.7, 0.5], [0.94, 0.26], [0.84, 0.84], [0.16, 0.84]])
		"hit":
			for i in 8:
				var way := Vector2.from_angle(TAU * i / 8.0 + 0.2)
				var far := 0.46 if i % 2 == 0 else 0.34
				line.call([[0.5 + way.x * 0.18, 0.5 + way.y * 0.18], [0.5 + way.x * far, 0.5 + way.y * far]])
		"bounce":
			line.call([[0.08, 0.2], [0.34, 0.8], [0.6, 0.34], [0.8, 0.7]])
			dot.call(0.86, 0.62, 0.1)
		"ultra":
			fill.call([[0.5, 0.04], [0.62, 0.38], [0.96, 0.5], [0.62, 0.62], [0.5, 0.96], [0.38, 0.62], [0.04, 0.5], [0.38, 0.38]])
		_:
			arc.call(0.5, 0.5, 0.4)
