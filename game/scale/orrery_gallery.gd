extends Node3D
## The gallery is local to OrbitalPassage. No collision, lab state or new
## lights. One static mesh and two instanced wheel sizes share a finish.

const CENTRE := Vector3(0, 0, -5.5)
const DRIVE := Vector3(2.90, -0.89, -5.45)
const MODULE := 0.095
const CROWN := 24
const PINION := 16
const CENTRES := (CROWN + PINION) * MODULE * 0.5

# Vertex alpha selects enamel, metal or opaline glass. The material stays
# opaque, even along the overlapping edges of the window mouldings.
const NIGHT := Color("17203b22")
const BLUE := Color("28446822")
const TEAL := Color("22606522")
const SLATE := Color("566e9322")
const INDIGO := Color("34396722")
const AZURE := Color("49799822")
const BRONZE := Color("9e573688")
const COPPER := Color("cd785088")
const BRASS := Color("e6a65c88")
const CHAMPAGNE := Color("ffda9488")
const STEEL := Color("95b8c988")
const OPAL := Color("ffe6acff")
const ICE := Color("82dcdcff")
const GLASS := Color("568baeff")
const FINISH := """
shader_type spatial;
void fragment() {
	vec3 ink = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	float glass = step(0.8, COLOR.a);
	float metal = step(0.4, COLOR.a) - glass;
	ALBEDO = ink * (1.0 - glass * 0.68);
	METALLIC = 0.07 + metal * 0.31;
	ROUGHNESS = 0.63 - metal * 0.28 - glass * 0.30;
	EMISSION = ink * (0.08 + metal * 0.07 + glass * 0.81);
}
"""

var _low := false
var _finish := ShaderMaterial.new()
var _batch: SurfaceTool
var _crowns: MultiMesh
var _pinions: MultiMesh
var _angle := 0.0

func setup(low: bool) -> void:
	_low = low
	var shader := Shader.new()
	shader.code = FINISH
	_finish.shader = shader
	_begin()
	_lantern_roof()
	_windows()
	_marquetry()
	_balustrades()
	_foundations()
	var hall := MeshInstance3D.new()
	hall.name = "MeridianHall"
	hall.mesh = _end()
	hall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hall)
	_crowns = _wheel_bank(CROWN, 2)
	_pinions = _wheel_bank(PINION, 4)
	tick(0.0)

func tick(delta: float) -> void:
	# Both contacts are on quarter turns. The pinions start half a tooth
	# ahead, run backwards at 24/16 speed and repeat after two crown turns.
	_angle = fposmod(_angle + delta * (0.082 if _low else 0.16), 2.0 * TAU)
	for i in 2:
		var side := 2 * i - 1
		var pivot := Vector3(DRIVE.x * side, DRIVE.y, DRIVE.z)
		var spin := _angle * side
		var counter := Basis(Vector3.UP, (PI - spin * CROWN) / PINION)
		_crowns.set_instance_transform(i, Transform3D(Basis(Vector3.UP, spin), pivot))
		_pinions.set_instance_transform(2 * i, Transform3D(counter, pivot + Vector3.FORWARD * CENTRES))
		_pinions.set_instance_transform(2 * i + 1, Transform3D(counter, pivot + Vector3.BACK * CENTRES))

func _wheel_bank(teeth: int, count: int) -> MultiMesh:
	_begin()
	_wheel(teeth)
	var bank := MultiMesh.new()
	bank.transform_format = MultiMesh.TRANSFORM_3D
	bank.mesh = _end()
	bank.instance_count = count
	var wheels := MultiMeshInstance3D.new()
	wheels.name = "CrownWheels" if teeth == CROWN else "Pinions"
	wheels.multimesh = bank
	wheels.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wheels)
	return bank

func _wheel(teeth: int) -> void:
	var large := teeth == CROWN
	var pitch := teeth * MODULE * 0.5
	var inner := pitch * 0.73
	var metal := BRASS if large else COPPER
	var edge := CHAMPAGNE if large else BRASS
	var step_angle := TAU / teeth
	var cuts := [-0.31, -0.13, 0.13, 0.31, 0.69]
	# A continuous cut perimeter, with a bevel around both the tip and
	# root of every tooth. All possible viewpoints are above the wheels.
	for i in teeth:
		var ray := _radial((i - 0.31) * step_angle)
		var radius := pitch - 0.09
		for j in range(1, 5):
			var next := _radial((i + float(cuts[j])) * step_angle)
			var r := pitch + (0.07 if j < 3 else -0.09)
			var a := ray * radius
			var b := next * r
			var u := a + Vector3.UP * 0.084
			var v := b + Vector3.UP * 0.084
			var p := ray * (radius - 0.023) + Vector3.UP * 0.112
			var q := next * (r - 0.023) + Vector3.UP * 0.112
			var s := ray * inner + Vector3.UP * 0.112
			var t := next * inner + Vector3.UP * 0.112
			_quad(u, a - Vector3.UP * 0.128, b - Vector3.UP * 0.128, v, BRONZE if j != 2 else metal)
			if not _low:
				_quad(p, u, v, q, edge)
			else:
				p = u
				q = v
			_quad(s, p, q, t, metal)
			_quad(s - Vector3.UP * 0.24, s, t, t - Vector3.UP * 0.24, BRONZE)
			ray = next
			radius = r
	# The spokes narrow at the hub and flare at the rim. The one pale
	# timing mark makes a revolution readable even from the entrance.
	var spokes := 6 if large else 4
	for i in spokes:
		var axes := Basis(Vector3.UP, i * TAU / spokes)
		var a := axes.x * 0.13
		var b := axes.x * (inner + 0.032)
		var c := axes.z * 0.064
		var d := axes.z * (0.116 if large else 0.094)
		var up := Vector3.UP * 0.076
		_quad(a + c + up, b + d + up, b - d + up, a - c + up, metal)
		_quad(a + c - up, b + d - up, b + d + up, a + c + up, BRONZE)
		_quad(a - c + up, b - d + up, b - d - up, a - c - up, BRONZE)
		_panel((a + b) * 0.5 + Vector3.UP * 0.081, (b - a) * 0.37, -axes.z * 0.026, TEAL if large else BLUE)
		var at := axes.x * (inner + 0.074) + Vector3.UP * 0.117
		_panel(at, axes.x * 0.034, -axes.z * 0.042, OPAL if i == 0 else NIGHT)
		if not _low:
			_stud(at, axes.x, -axes.z, 0.034, edge)
	_turn(Vector3.ZERO, [
		Vector2(0.245, 0.09), Vector2(0.245, -0.13),
	], [BRONZE], 8 if _low else 12)
	_turn(Vector3.ZERO, [
		Vector2(0, 0.186), Vector2(0.084, 0.186), Vector2(0.105, 0.152),
		Vector2(0.165, 0.152), Vector2(0.182, 0.122), Vector2(0.21, 0.122), Vector2(0.245, 0.09)
	], [edge, BRONZE, TEAL, metal, edge, metal], 8 if _low else 12)
	if not _low:
		_turn(Vector3.ZERO, [Vector2(inner + 0.014, 0.117), Vector2(inner + 0.032, 0.117)], [BRONZE], teeth * 2)

func _foundations() -> void:
	# Both trains sit on deep longitudinal girders, clear of the moving
	# 3.10 m span even at maximum tooth extension (inner limit x = 1.69).
	for side: int in [-1, 1]:
		var axle := Vector3(side * DRIVE.x, 0, DRIVE.z)
		_box(axle - Vector3.UP * 2.92, Vector3(0.40, 0.52, 8.25), BLUE)
		_box(axle - Vector3.UP * 2.65, Vector3(0.19, 0.033, 8.16), BRONZE)
		for i in range(-1, 2):
			var at := axle + Vector3.BACK * i * CENTRES
			_turn(at, [
				Vector2(0.17, -0.98), Vector2(0.17, -1.34), Vector2(0.27, -1.40),
				Vector2(0.27, -1.49), Vector2(0.21, -1.53), Vector2(0.21, -2.40),
				Vector2(0.38, -2.56), Vector2(0.38, -2.85)
			], [COPPER, BRASS, ICE, SLATE, BLUE, COPPER, NIGHT], 6 if _low else 10)
			_box(at + Vector3(0.88 * side, -2.98, 0), Vector3(2.43, 0.36, 0.32), SLATE)
			_strut(at + Vector3(side * 1.70, -0.37, 0), at + Vector3(side * 0.66, -2.94, 0), 0.15, 0.20, BLUE)
		for end: int in [-1, 1]:
			var post := axle + Vector3.BACK * end * 3.54
			_box(post - Vector3.UP * 2.16, Vector3(0.52, 3.68, 0.51), NIGHT)
			_box(post - Vector3.UP * 0.34, Vector3(0.61, 0.15, 0.61), BRONZE)
			_box(post - Vector3.UP * 0.24, Vector3(0.55, 0.06, 0.55), BRASS)
			_box(post - Vector3.UP * 0.19, Vector3(0.31, 0.075, 0.31), GLASS)
			_box(post - Vector3.UP * 0.14, Vector3(0.15, 0.052, 0.15), ICE)
			_strut(post - Vector3.UP * 0.52, post + Vector3(0, -0.52, end * 0.57), 0.38, 0.21, SLATE)

func _lantern_roof() -> void:
	# The existing transverse girders support the rim. The coffered shade
	# rises towards the spindle, leaving the central orrery in open air.
	var n := 24 if _low else 48
	_turn(CENTRE, [
		Vector2(5.50, 6.89), Vector2(5.50, 6.27), Vector2(5.57, 6.21),
		Vector2(5.57, 6.12), Vector2(5.45, 6.04), Vector2(5.45, 5.92),
		Vector2(5.36, 5.85), Vector2(5.19, 5.85), Vector2(5.11, 5.94),
		Vector2(5.11, 6.10), Vector2(5.04, 6.15), Vector2(5.04, 6.22),
		Vector2(1.02, 6.68)
	], [BLUE, BRASS, BRONZE, CHAMPAGNE, NIGHT, BRASS, NIGHT, OPAL, TEAL, BRASS, BLUE, NIGHT], n)
	_turn(CENTRE, [
		Vector2(1.10, 6.76), Vector2(1.10, 6.53), Vector2(0.99, 6.43),
		Vector2(0.89, 6.43), Vector2(0.83, 6.51), Vector2(0.55, 6.51),
		Vector2(0.46, 6.26), Vector2(0.32, 6.17), Vector2(0.27, 6.17),
		Vector2(0.27, 6.00), Vector2(0.21, 5.96), Vector2(0, 5.96)
	], [BRONZE, BRASS, CHAMPAGNE, GLASS, TEAL, BLUE, BRASS, OPAL, BRONZE, CHAMPAGNE, NIGHT], 12 if _low else 24)
	for i in 12:
		var ray := Basis(Vector3.UP, TAU * i / 12)
		var inside := CENTRE + ray * Vector3(1.03, 6.59, 0)
		var outside := CENTRE + ray * Vector3(5.11, 6.11, 0)
		_strut(inside, outside, 0.17, 0.18, BLUE)
		_strut(inside - Vector3.UP * 0.098, outside - Vector3.UP * 0.098, 0.065, 0.038, BRASS)
		var leaf := ray * Basis(Vector3.UP, PI / 12)
		var root := CENTRE + leaf * Vector3(1.18, 6.602, 0)
		var tip := CENTRE + leaf * Vector3(4.91, 6.174, 0)
		var fold := CENTRE + leaf * Vector3(3.83, 6.298, 0)
		var wing := leaf.z * 0.61
		_tri(root, fold - wing, tip, TEAL if i % 2 == 0 else INDIGO)
		_tri(root, tip, fold + wing, AZURE if i % 2 == 0 else SLATE)
		_quad(root.lerp(tip, 0.35) - Vector3.UP * 0.012, fold - wing * 0.17 - Vector3.UP * 0.012,
			tip.lerp(root, 0.06) - Vector3.UP * 0.012, fold + wing * 0.17 - Vector3.UP * 0.012, GLASS)
		var key := CENTRE + ray * Vector3(5.29, 5.91, 0)
		_box(key, Vector3(0.43, 0.32, 0.29), BRONZE, ray)
		_box(key - Vector3.UP * 0.148, Vector3(0.35, 0.095, 0.24), BRASS, ray)
		_stud(key - Vector3.UP * 0.196, ray.x, ray.z, 0.085, OPAL)
		if not _low:
			for j in range(1, 5):
				var tick_axes := ray * Basis(Vector3.UP, j * TAU / 60)
				var mark := CENTRE + tick_axes * Vector3(5.263, 5.843, 0)
				_panel(mark, tick_axes.x * 0.055, tick_axes.z * 0.024, CHAMPAGNE)

func _windows() -> void:
	# The middle two bays of each wall belong to the moving exhibits.
	# Recess the joinery behind them and keep the return panel clear.
	for face in 4:
		var axes := Basis(Vector3.UP, face * PI / 2)
		var wall := CENTRE - axes.z * (8.46 if face % 2 == 0 else 9.75)
		var pitch := (19.56 if face % 2 == 0 else 16.84) / 6.0
		var light := ICE if face == 1 else OPAL
		var run := 19.22 if face % 2 == 0 else 15.56
		_box(wall + axes * Vector3(0, -0.70, 0.36), Vector3(run, 0.88, 0.35), BLUE, axes)
		_box(wall + axes * Vector3(0, -0.24, 0.39), Vector3(run, 0.09, 0.41), BRASS, axes)
		_box(wall + axes * Vector3(0, 6.60, 0.39), Vector3(run, 0.46, 0.39), BLUE, axes)
		_box(wall + axes * Vector3(0, 6.36, 0.42), Vector3(run, 0.065, 0.46), BRASS, axes)
		for side: int in [-1, 1]:
			for j: int in [1, 2]:
				var pier := wall + axes.x * (side * j * pitch)
				_pier(pier, axes, light, j == 2)
			var foot := wall + axes * Vector3(side * 2 * pitch, 5.12, 0.59)
			var direction := (foot - CENTRE).slide(Vector3.UP).normalized()
			var joint := CENTRE + direction * 5.44 + Vector3.UP * 6.21
			var elbow := foot.lerp(joint, 0.32) + Vector3.UP * 0.49
			_strut(foot, elbow, 0.33, 0.36, BLUE)
			_strut(elbow, joint, 0.32, 0.34, BLUE)
			_strut(foot - Vector3.UP * 0.17, joint - Vector3.UP * 0.14, 0.095, 0.10, BRASS)
			if not _low:
				_constellation(wall + axes * Vector3(side * 1.52 * pitch, 3.10, 0.128), axes, side)

func _pier(at: Vector3, axes: Basis, light: Color, lantern: bool) -> void:
	_box(at + axes * Vector3(0, 2.32, 0.31), Vector3(0.42, 5.53, 0.26), NIGHT, axes)
	_box(at + axes * Vector3(0, 2.32, 0.43), Vector3(0.24, 5.41, 0.14), TEAL, axes)
	_box(at + axes * Vector3(0, 0.11, 0.39), Vector3(0.57, 0.73, 0.49), BLUE, axes)
	_box(at + axes * Vector3(0, 0.48, 0.41), Vector3(0.58, 0.11, 0.52), BRASS, axes)
	_box(at + axes * Vector3(0, 5.14, 0.42), Vector3(0.64, 0.51, 0.46), BLUE, axes)
	_box(at + axes * Vector3(0, 4.91, 0.44), Vector3(0.66, 0.09, 0.49), BRASS, axes)
	for side: int in [-1, 1]:
		var u := axes.x * side
		var flute := at + axes * Vector3(0.16 * side, 2.70, 0.449)
		_panel(flute, axes.x * 0.019, axes.y * 2.18, BRASS)
		var spring := at + axes * Vector3(0.16 * side, 5.28, 0.46)
		var crown := spring + u * 0.87 + axes.y * 1.09
		_strut(spring, crown, 0.23, 0.21, BLUE)
		_strut(spring + axes.z * 0.125, crown + axes.z * 0.125, 0.042, 0.043, BRASS)
		if not _low:
			_stud(at + axes * Vector3(0.20 * side, 5.16, 0.65), axes.x, axes.y, 0.064, CHAMPAGNE)
	if lantern:
		var lamp := at + axes * Vector3(0, 2.50, 0.61)
		_box(lamp, Vector3(0.37, 1.68, 0.33), BRONZE, axes)
		_box(lamp + axes.z * 0.12, Vector3(0.29, 1.56, 0.30), light, axes)
		_box(lamp + axes.z * 0.278, Vector3(0.045, 1.69, 0.045), BRASS, axes)
		for side: int in [-1, 1]:
			var cap := lamp + axes.y * side * 0.82 + axes.z * 0.054
			_box(cap, Vector3(0.46, 0.13, 0.51), BRASS, axes)
			_box(cap + axes.y * side * 0.114, Vector3(0.32, 0.115, 0.36), BLUE, axes)
			_box(cap + axes.y * side * 0.208, Vector3(0.18, 0.09, 0.24), COPPER, axes)

func _constellation(at: Vector3, axes: Basis, side: int) -> void:
	var points := [Vector2(-0.87, 0.17), Vector2(-0.46, 0.64), Vector2(-0.12, 0.02),
		Vector2(0.51, -0.40), Vector2(0.84, -0.15), Vector2(0.57, 0.48)]
	var last := Vector3.ZERO
	for i in points.size():
		var point: Vector2 = points[i]
		var star := at + axes * Vector3(point.x * side, point.y, 0)
		if i > 0:
			var delta := star - last
			_panel((star + last) * 0.5, delta * 0.50, axes.z.cross(delta).normalized() * 0.009, AZURE)
		last = star
		star += axes.z * 0.007
		var u := axes.x * (0.10 if i == 2 else 0.048)
		var v := axes.y * u.length() * 1.54
		_quad(star - u, star - v, star + u, star + v, OPAL if i == 2 else ICE)

func _marquetry() -> void:
	# Two independent radii keep the inside rail clear at the four turns.
	# The three operating pads retain their own stars, indices and ticks.
	var y := 0.005
	for side: int in [-1, 1]:
		var x := side * 7.49
		_band(Vector3(x, y, -9.48), Vector3(x, y, -1.70), Vector3.RIGHT, Vector3.RIGHT)
		x = side * 4.50
		_band(Vector3(x, y, -9.33), Vector3(x, y, -1.57), Vector3.RIGHT, Vector3.RIGHT)
		for end: int in [-1, 1]:
			var outer := Vector3(side * 4.55, y, -1.70 if end > 0 else -9.48)
			var inner := Vector3(side * 4.18, y, -1.57 if end > 0 else -9.33)
			_bend(outer, side, end, 2.94)
			_bend(inner, side, end, 0.32)
			_bend(outer, side, end, 0.51)
			_fan(outer, side, end)
			var z := inner.z + 0.32 * end
			_band(Vector3(side * 1.66, y, z), Vector3(inner.x, y, z), Vector3.BACK, Vector3.BACK)
	for z: float in [1.24, -12.42]:
		_band(Vector3(-4.55, y, z), Vector3(4.55, y, z), Vector3.BACK, Vector3.BACK)
	for pad: Vector3 in [Vector3(-6, y, -4.5), Vector3(0, y, -11), Vector3(6, y, -4.5)]:
		for i in 4:
			var axes := Basis(Vector3.UP, (i + 0.5) * PI / 2)
			var at := pad + axes.x * 1.53
			_quad(at - axes.x * 0.17, at + axes.z * 0.15, at + axes.x * 0.30, at - axes.z * 0.15, BLUE)
			_stud(at, axes.x, -axes.z, 0.076, BRASS)
			if not _low:
				for side: int in [-1, 1]:
					var mark := at + axes.z * 0.24 * side
					_panel(mark, axes.x * 0.094, -axes.z * 0.022, BRONZE)

func _bend(at: Vector3, side: int, end: int, radius: float) -> void:
	var n := 6 if _low or radius < 1.0 else 12
	var a := Vector3.RIGHT * side
	for i in n:
		var angle := (i + 1) * PI * 0.5 / n
		var b := Vector3(side * cos(angle), 0, end * sin(angle))
		_band(at + a * radius, at + b * radius, a, b)
		a = b

func _band(a: Vector3, b: Vector3, u: Vector3, v: Vector3) -> void:
	# The central brass strip and its two enamel edges meet edge to edge.
	if u.cross(b - a).y < 0.0:
		u = -u
		v = -v
	_quad(a - u * 0.065, a - u * 0.018, b - v * 0.018, b - v * 0.065, BLUE)
	_quad(a - u * 0.018, a + u * 0.018, b + v * 0.018, b - v * 0.018, BRASS)
	_quad(a + u * 0.018, a + u * 0.065, b + v * 0.065, b + v * 0.018, BLUE)

func _fan(at: Vector3, side: int, end: int) -> void:
	for i in 7:
		var angle := (i + 1) * PI / 16.0
		var ray := Vector3(cos(angle) * side, 0, sin(angle) * end)
		var half_width := Vector3.UP.cross(ray) * 0.11
		var root := at + ray * 0.65
		var mid := at + ray * 1.45
		var tip := at + ray * (2.53 - 0.17 * absi(i - 3))
		_tri(root, mid - half_width, tip, BRASS if i == 3 else SLATE)
		_tri(root, tip, mid + half_width, BRONZE if i == 3 else BLUE)
		if not _low:
			_stud(at + ray * 2.71, ray, Vector3.UP.cross(ray), 0.041, BRASS)

func _balustrades() -> void:
	# Reuse the exact spans of the fixed parapets. The lift has its own
	# rising handrails, so nothing here projects into its travel.
	for side: int in [-1, 1]:
		_rail(Vector3(4.29 * side, 0, -1.50), Vector3(4.29 * side, 0, -9.40), true)
		_rail(Vector3(7.70 * side, 0, 1.45), Vector3(7.70 * side, 0, -12.55), false)
		for z: float in [-1.46, -9.44]:
			_rail(Vector3(1.55 * side, 0, z), Vector3(4.25 * side, 0, z), true)
	for z: float in [1.45, -12.55]:
		_rail(Vector3(-7.70, 0, z), Vector3(7.70, 0, z), false)

func _rail(a: Vector3, b: Vector3, inner: bool) -> void:
	var n := ceili(a.distance_to(b) / 1.6)
	var along := a.direction_to(b)
	var axes := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	var at := (a + b) * 0.5
	if inner:
		_box(at - Vector3.UP * 0.175, Vector3(a.distance_to(b) - 0.16, 0.22, 0.175), BLUE, axes)
		_box(at - Vector3.UP * 0.266, Vector3(a.distance_to(b) - 0.14, 0.044, 0.211), BRASS, axes)
	for i in n:
		var post := a.lerp(b, float(i) / n)
		# At the corners the perpendicular rails share the same capital.
		if i > 0 or absf(along.z) > 0.5:
			_finial(post, axes)
		if inner:
			var centre := a.lerp(b, (i + 0.5) / n)
			_box(centre + Vector3.UP * 0.19, Vector3(0.16, 0.38, 0.11), TEAL, axes)
			_box(centre + Vector3.UP * 0.19, Vector3(0.105, 0.16, 0.13), BRASS, axes)
			for side: int in [-1, 1]:
				var anchor := centre + along * 0.059 * side + Vector3.UP * 0.125
				_strut(anchor, centre + along * side * 0.49 + Vector3.UP * 0.39, 0.043, 0.043, COPPER)
	if absf(along.z) > 0.5:
		_finial(b, axes)

func _finial(post: Vector3, axes: Basis) -> void:
	var at := post + Vector3.UP * 0.807
	_box(at, Vector3(0.149, 0.12, 0.14), BRONZE, axes)
	_stud(at + Vector3.UP * 0.061, axes.x, -axes.z, 0.066, CHAMPAGNE)
	if not _low:
		_box(at - Vector3.UP * 0.084, Vector3(0.13, 0.054, 0.115), BRASS, axes)

# Local +Y is the axis of revolution. In profile order, an increasing
# radius faces up, a decreasing radius faces down and a descent faces out.
func _turn(at: Vector3, profile: Array, colours: Array, divisions: int) -> void:
	var a := Vector3.RIGHT
	for i in divisions:
		var b := _radial(TAU * (i + 1) / divisions)
		for j in colours.size():
			var p: Vector2 = profile[j]
			var q: Vector2 = profile[j + 1]
			var start := at + Vector3.UP * p.y
			var finish := at + Vector3.UP * q.y
			if p.x == 0.0:
				_tri(start, finish + a * q.x, finish + b * q.x, colours[j])
			elif q.x == 0.0:
				_tri(start + a * p.x, finish, start + b * p.x, colours[j])
			else:
				_quad(start + a * p.x, finish + a * q.x, finish + b * q.x, start + b * p.x, colours[j])
		a = b

func _radial(angle: float) -> Vector3:
	return Vector3(cos(angle), 0, -sin(angle))

func _begin() -> void:
	_batch = SurfaceTool.new()
	_batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	_batch.set_material(_finish)

func _end() -> ArrayMesh:
	var mesh := _batch.commit()
	_batch = null
	return mesh

func _tri(a: Vector3, b: Vector3, c: Vector3, ink: Color) -> void:
	_batch.set_normal((b - a).cross(c - a).normalized())
	_batch.set_color(ink)
	_batch.add_vertex(a)
	_batch.add_vertex(c)
	_batch.add_vertex(b)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ink: Color) -> void:
	_batch.set_normal((c - a).cross(d - b).normalized())
	_batch.set_color(ink)
	_batch.add_vertex(a)
	_batch.add_vertex(c)
	_batch.add_vertex(b)
	_batch.add_vertex(a)
	_batch.add_vertex(d)
	_batch.add_vertex(c)

func _panel(at: Vector3, u: Vector3, v: Vector3, ink: Color) -> void:
	_quad(at - u - v, at + u - v, at + u + v, at - u + v, ink)

func _box(at: Vector3, size: Vector3, ink: Color, axes := Basis.IDENTITY) -> void:
	var u := axes.x * size.x * 0.5
	var v := axes.y * size.y * 0.5
	var w := axes.z * size.z * 0.5
	_panel(at + u, v, w, ink)
	_panel(at - u, w, v, ink)
	_panel(at + v, w, u, ink)
	_panel(at - v, u, w, ink)
	_panel(at + w, u, v, ink)
	_panel(at - w, v, u, ink)

func _strut(a: Vector3, b: Vector3, width: float, height: float, ink: Color) -> void:
	var step := b - a
	var up := Vector3.RIGHT if absf(step.normalized().y) > 0.97 else Vector3.UP
	_box((a + b) * 0.5, Vector3(width, height, step.length() + 0.012), ink, Basis.looking_at(step, up))

func _stud(at: Vector3, u: Vector3, v: Vector3, size: float, ink: Color) -> void:
	var apex := at + u.cross(v) * size * 0.58
	var a := at + u * size
	for i in 6:
		var angle := (i + 1) * PI / 3.0
		var b := at + (u * cos(angle) + v * sin(angle)) * size
		_tri(a, b, apex, ink)
		a = b
