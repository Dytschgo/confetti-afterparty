extends MeshInstance3D
## One transient surface per automatic cast. The receipt and these marks use
## only points where paper actually entered the bag.
const COLORS := {"shock":Color("61e6ff"),"find":Color("89ffcb"),"supernova":Color("ff9d55")}
const LIFE := 0.86
const AFTERGLOW_LIFE := 0.52
const EDGE := Color("061a32")
const EMBER := Color("501a36")
const LIGHT := Color("fff6d7")
var _surface := ImmediateMesh.new()
var _ink := StandardMaterial3D.new()
var _id: String
var _points: Array[Vector3]
var _radius: float
var _age := 0.0
var _still := false
var _tempered := false
var _hub := Vector3.ZERO
var _eye := Vector3.INF

func play(host: Node3D, hit: Dictionary, reduced: bool, receipt, gain: int, tempered := false) -> void:
	if receipt:
		receipt.reduced = reduced
		receipt.show_cast(hit.taken,gain,hit.name)
	_id = hit.id
	_tempered = tempered and _id == "shock"
	_points = hit.points
	if _id == "disco_ball":
		for point in _points:
			_hub += point
		_hub /= _points.size()
	_radius = hit.radius
	_still = reduced
	_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ink.vertex_color_use_as_albedo = true
	_ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _surface
	host.add_child(self)
	_paint()

func _process(delta: float) -> void:
	_age += delta
	if _age >= (AFTERGLOW_LIFE if _id == "find" else LIFE):
		queue_free()
		return
	if not _still:
		_paint()

func _paint() -> void:
	var time := 0.48 if _still else _age / (AFTERGLOW_LIFE if _id == "find" else LIFE)
	if _id == "disco_ball" or _id == "supernova":
		var camera := get_viewport().get_camera_3d()
		if camera:
			_eye = to_local(camera.global_position)
	_surface.clear_surfaces()
	_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_ink)
	match _id:
		"shock": _shock(_points[0] + Vector3.UP * 0.13, time)
		"supernova": _nova(time)
		"disco_ball": _disco(time)
		"find":
			# Afterglow is still the original mint sweep on its own clock.
			var reach := _radius * (1.0 - 0.92 * pow(1.0 - time, 3.0))
			var opacity := 0.82 * (1.0 - smoothstep(0.32, 1.0, time))
			_band(_points[0] + Vector3.UP * 0.13, reach, 0.11, Color(COLORS.find, opacity), 32)
	_surface.surface_end()

func _band(center: Vector3, reach: float, width: float, color: Color, sides: int) -> void:
	var inner := maxf(0.03, reach - width)
	var a := Vector3.RIGHT
	for k in sides:
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + 1) / sides)
		_quad(center+a*reach,center+b*reach,center+b*inner,center+a*inner,color)
		a = b

# The front takes the true sweep radius. The scalloped inner edge and its
# slower echo stay visible from inside the ring when looking at the floor.
func _shock(center: Vector3, time: float) -> void:
	var color: Color = Color("ffce59") if _tempered else COLORS.shock
	var alpha := 1.0 - smoothstep(0.50, 1.0, time)
	var r := _radius * (1.0 - 0.9 * pow(1.0 - time, 3.0))
	var width := minf(0.24, r * 0.22)
	_band(center, r, width, Color(EDGE, 0.85 * alpha), 48)
	_band(center, r - width * 0.2, width * 0.58, Color(color, alpha), 48)
	var echo := r * (0.24 + time * 0.54)
	_band(center, echo, width * 0.54, Color(EDGE, 0.68 * alpha), 40)
	_band(center, echo - width * 0.13, width * 0.28, Color(color, alpha), 40)
	for i in 12:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12)
		var side := out.cross(Vector3.UP)
		var tip := center + out * (r - width * 0.3)
		var root := center + out * (r - width * 0.9)
		var arc := center + out * (r * (0.62 + 0.14 * time)) + side * (r * 0.13)
		_quad(tip, root - side * (r * 0.075), arc, root + side * (r * 0.064), Color(EDGE, 0.78 * alpha))
		_quad(tip, root - side * (r * 0.05), arc.lerp(tip, 0.14), root + side * (r * 0.04), Color(color, alpha))
		_quad(tip, root, arc.lerp(tip, 0.3), root + side * (r * 0.023), Color(LIGHT, alpha))

# A chain of eight-point bursts, with the light running from pile to pile.
func _nova(time: float) -> void:
	for i in _points.size():
		var delay := i * 0.16
		var at := _points[i] + Vector3.UP * 0.15
		if i:
			var start := _points[i - 1] + Vector3.UP * 0.15
			var travel := smoothstep(delay - 0.14, delay, time)
			if travel > 0.0:
				_beam(start, start.lerp(at, travel), COLORS.supernova, 1.0 - smoothstep(0.48, 0.96, time))
		if time < delay:
			continue
		var phase := (time - delay) / (1.0 - delay)
		var alpha := 1.0 - smoothstep(0.42, 1.0, phase)
		var radius := _radius * (1.0 - 0.86 * pow(1.0 - phase, 4.0))
		var core := 0.14 + 0.24 * sin(phase * PI)
		for ray in 8:
			var turn := ray * TAU / 8 + i * 0.32
			var axis := Vector3.RIGHT.rotated(Vector3.UP, turn) * radius
			var side := axis.cross(Vector3.UP) * 0.13
			var root := at + axis * core
			var tip := at + axis * (1.0 if ray % 2 == 0 else 0.66)
			var top := at + Vector3.UP * (0.3 + 0.34 * sin(phase * PI))
			_quad(at, root + side, tip, root - side, Color(EMBER, 0.9 * alpha))
			_quad(at, root + side * 0.7, tip.lerp(root, 0.12), root - side * 0.7, Color(COLORS.supernova, alpha))
			_quad(top, root + side * 0.29, tip.lerp(root, 0.36), root - side * 0.29, Color(LIGHT, alpha))

# Mirrors cast a different colour on every pile. Each pool is a quartet of
# rotating dance-floor tiles, still recognisable when the ball is out of view.
func _disco(phase: float) -> void:
	# When the piles surround the cleaner, rise above the first-person camera.
	var hub := _hub + Vector3.UP * (2.35 + 0.45 * smoothstep(0.0, 0.46, phase))
	var alpha := 1.0 - smoothstep(0.53, 1.0, phase)
	_mirrors(hub, phase)
	for i in _points.size():
		var at := _points[i] + Vector3.UP * 0.13
		var color := Color.from_hsv(fposmod(0.86 + 0.21 * i, 1.0), 0.72, 1.0)
		_beam(hub, at, color, alpha)
		var radius := _radius * (0.4 + 0.6 * smoothstep(0.0, 0.40, phase))
		for j in 4:
			var x := Vector3.RIGHT.rotated(Vector3.UP, j * PI * 0.5 + phase + i) * radius * 0.63
			var y := x.cross(Vector3.UP)
			var tile := at + (x + y) * 0.56
			var u := (x + y) * 0.48
			var v := (x - y) * 0.48
			_quad(tile-u, tile+v, tile+u, tile-v, Color(EDGE, alpha * 0.78))
			var lit := 0.5 + 0.5 * cos(phase * TAU + j * PI)
			_quad(tile-u*0.8, tile+v*0.8, tile+u*0.8, tile-v*0.8, Color(color.lerp(LIGHT, lit * 0.72), alpha))

# A small, faceted source for the beams. Reuse the same surface and keep
# its angle and brightness constant on reduced motion.
func _mirrors(hub: Vector3, phase: float) -> void:
	var alpha := 0.95*(1.0-smoothstep(0.40,1.0,phase))
	var size := 0.30
	for band in 6:
		var a := Vector3.RIGHT.rotated(Vector3.FORWARD,(band-3)*PI/6.0)*size
		var b := Vector3.RIGHT.rotated(Vector3.FORWARD,(band-2)*PI/6.0)*size
		for tile in 12:
			var angle := tile*TAU/12.0+phase*0.85
			var next := angle+TAU/12.0
			var gleam := 0.5+0.5*cos(3.0*angle+band*2.2)
			var value := 0.29 + gleam * 0.5 + 0.21 * ((band + tile) % 2)
			var tint := Color.from_hsv(fposmod(0.54+band*0.07+0.04*tile,1.0),0.72-0.7*gleam,value,alpha)
			_quad(hub+a.rotated(Vector3.UP,angle),hub+a.rotated(Vector3.UP,next),
					hub+b.rotated(Vector3.UP,next),hub+b.rotated(Vector3.UP,angle),tint)

func _beam(from: Vector3, to: Vector3, color: Color, alpha: float) -> void:
	var axis := from.direction_to(to)
	# Turn each ribbon towards the eye, even when seen edge-on down the aisle.
	var normal := from.direction_to(_eye) if _eye.is_finite() else Vector3.UP
	var side := axis.cross(normal).normalized()
	_quad(from-side*0.055,from+side*0.055,to+side*0.12,to-side*0.12,Color(EDGE,0.7*alpha))
	_quad(from-side*0.033,from+side*0.033,to+side*0.083,to-side*0.083,Color(color,alpha))
	_quad(from-side*0.012,from+side*0.012,to+side*0.023,to-side*0.023,Color(LIGHT,alpha))

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_surface.surface_set_color(color)
	_surface.surface_add_vertex(a)
	_surface.surface_add_vertex(b)
	_surface.surface_add_vertex(c)
	_surface.surface_add_vertex(a)
	_surface.surface_add_vertex(c)
	_surface.surface_add_vertex(d)
