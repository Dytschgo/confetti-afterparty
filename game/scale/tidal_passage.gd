extends Node3D
## Dry galleries in the submerged return pipe. The outside loop feeds three
## strainers. Two pumps drain the through lane. Three raise the impeller.
const TITLE := "The Glass Undertow"
const CLUE := "Unjam three intakes"
const REWARD_NAME := "Pearl Impeller"
const IMPELLER := preload("res://assets/props/rebuild/hotel_pearl_impeller.glb")

const INK := Color("08172e")
const RAIL := Color("184563")
const METAL := Color("36718a")
const SEA := Color("18cec6")
const PEARL := Color("cafff6")
const BRASS := Color("da9151")
const GOLD := Color("ffe196")
const CORAL := Color("ff6681")
const R := 2.2
const UP := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK

var reef := preload("res://game/scale/marine_life.gd").new()
var _water_light := ShaderMaterial.new()
var _low := false
var _clock := 0.0
var _surfacing := 1.0
var _surface := SurfaceTool.new()
var _finish := StandardMaterial3D.new()
var _shutters: MeshInstance3D
var _current: MeshInstance3D
var _current_light: ShaderMaterial
var _raised := false
var _prize: Node3D
var _school: MeshInstance3D
var _rotors: Array[MeshInstance3D] = []
var _dim: StandardMaterial3D
var _flow := PackedFloat32Array([0.0,0.0,0.0])
var _speeds := PackedFloat32Array([0.0,0.0,0.0])

func areas(unlocked: bool) -> Array[Rect2]:
	var paths: Array[Rect2] = [
		Rect2(-1.76,-5.76,3.52,7.52),
		Rect2(-8.76,-5.76,17.52,3.52),
		Rect2(-8.76,-14.76,3.52,12.52),
		Rect2(5.24,-14.76,3.52,12.52),
		Rect2(-8.76,-14.76,17.52,3.52),
	]
	if unlocked:
		paths.append(Rect2(-1.76,-14.76,3.52,12.52))
	return paths

func piles() -> Array[Vector2]:
	return [Vector2(-7,-4), Vector2(-7,-13), Vector2(7,-4)]

func discovery() -> Vector2:
	return Vector2(0,-8.5)

func setup(low: bool) -> void:
	_low = low
	add_child(reef)
	reef.setup(low,true)
	_finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_finish.vertex_color_use_as_albedo = true
	_finish.vertex_color_is_srgb = true
	_finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	_dim = _finish.duplicate() as StandardMaterial3D
	_dim.albedo_color = Color("98a8ad")
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ocean()
	for z: float in [-4.0,-13.0]:
		for x: float in [-7.0,0.0,7.0]:
			var hub := Vector3(x,0,z)
			_hub(hub)
			if x != 0.0:
				_window(hub + X * signf(x) * R, Z)
			if x != 0.0 or z == -13.0:
				_window(hub + Z * (R if z == -4.0 else -R), X)
		for x: float in [-3.5,3.5]:
			_gallery(Vector3(x,0,z),Z,X,2.6,SEA)
	for x: float in [-7.0,0.0,7.0]:
		_gallery(Vector3(x,0,-8.5),X,Z,4.6,GOLD if x == 0.0 else SEA)
	_gallery(Vector3(0,0,0.2),X,Z,4.0,SEA)
	_window(Z * R,X)
	for site in piles():
		_strainer(site)
	var glasswork := _batch("Bathysphere")
	_water_light.shader = preload("res://game/scale/glass_light.gdshader")
	glasswork.material_override = _water_light
	# The gratings disappear at the same instant the movement area opens.
	for z: float in [-6.2,-10.8]:
		var base := Vector3(0,0,z)
		for i in range(-9,10):
			var offset := i * 0.22
			var h := 1.81 + sqrt(R * R - offset * offset)
			_box(base + X * offset + UP * h * 0.5,Vector3(0.09,h,0.11),RAIL)
		for i: int in [-1,1]:
			_bar(base + X * i * 1.95 + UP * 0.3,base + UP * 1.62,0.11,BRASS)
			_bar(base + X * i * 1.95 + UP * 2.55,base + UP * 1.62,0.11,BRASS)
		_disk(base + UP * 1.62 + Z * 0.07,X,UP,0.54,INK)
		_disk(base + UP * 1.62 - Z * 0.07,X,UP,0.54,INK)
		_ring(base + UP * 1.62 + Z * 0.08,X,UP,0.48,0.045,CORAL)
		_ring(base + UP * 1.62 - Z * 0.08,X,UP,0.48,0.045,CORAL)
		for side: int in [-1,1]:
			_bar(base + UP * 1.62 + Z * 0.12 * side - X * 0.27,base + UP * 1.62 + Z * 0.12 * side + X * 0.27,0.075,GOLD)
	_shutters = _batch("PressureGrates")
	_build_current()
	_prize = IMPELLER.instantiate() as Node3D
	_prize.name = "Discovery"
	add_child(_prize)
	_prize.position = Vector3(discovery().x,1.0,discovery().y)
	_prize.hide()
	for site in piles():
		var side := signf(site.x)
		_pinwheel(0.54,SEA)
		var rotor := _batch("Pump")
		rotor.position = Vector3(site.x + side * 1.94,1.65,site.y)
		rotor.rotation.y = -side * PI * 0.5
		_rotors.append(rotor)
	_shoal()
	_school = _batch("LanternRays")
	_school.position = Vector3(1,3,-19)

func intake_progress(site: int, cleared: float, restored := false) -> void:
	# The last obstruction releases the clutch on just this pump.
	_flow[site] = 2.4 if cleared>=1.0 else 0.36 + 0.55*cleared
	if restored:
		_speeds[site] = _flow[site]
	_rotors[site].material_override = _finish if cleared>=1.0 else _dim

func _build_current() -> void:
	# Two opposing streams, visible from either crossing. Flush deck arrows
	# stay inside the brass edging, leaving a clean centre for the impeller.
	for direction: int in [-1,1]:
		for n in 11:
			var tip := Vector3(0.83*direction,0.019,-8.5 + (n-5)*0.8)
			for wing: int in [-1,1]:
				var tail := tip + Vector3(0.23*wing,0,-0.23*direction)
				var edge := Z * direction * 0.096
				_quad(tip,tail,tail-edge,tip-edge,PEARL if n%3==0 else SEA)
		for z: float in [-6.2,-10.8]:
			var post := Vector3(direction*1.95,0,z)
			_bar(post+UP*0.25,post+UP*1.72,0.063,SEA)
			_bar(post+UP*1.78,post+UP*1.94,0.067,GOLD)
	_current = _batch("CurrentLane")
	_current.hide()
	if not _low:
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float clock;
varying float travel;
void vertex() {
	travel = sign(VERTEX.x)*VERTEX.z;
}
void fragment() {
	float crest = pow(0.5+0.5*cos(1.6*travel-3.7*clock),4.0);
	ALBEDO = mix(COLOR.rgb,vec3(0.87,1.0,0.97),0.85*crest);
}
"""
		_current_light = ShaderMaterial.new()
		_current_light.shader = shader
		_current.material_override = _current_light

func open_lane() -> void:
	_shutters.hide()
	_current.show()

func reveal() -> void:
	if _raised:
		return
	_raised = true
	open_lane()
	_prize.show()
	_surfacing = 0.0 if is_visible_in_tree() else 1.0
	_impeller_pose()

func _impeller_pose() -> void:
	# The impeller spins up in the restored current, overshoots, then floats.
	var rise := smoothstep(0.0,0.48,_surfacing)
	var fall := smoothstep(0.48,0.80,_surfacing)
	var bob := smoothstep(0.80,1.0,_surfacing)
	var lift := -0.48+0.90*rise-0.50*fall+0.08*bob
	_prize.position.y = 1.0+lift*(0.45 if _low else 1.0)
	_prize.rotation.y = _clock*1.85
	_prize.rotation.z = sin(_clock*2.4)*0.18+(1.0-_surfacing)**2*(PI/3 if _low else TAU)

func tick(delta: float) -> void:
	_clock += delta
	reef.advance(_clock)
	_water_light.set_shader_parameter("seconds",_clock)
	if _prize.visible:
		_surfacing = minf(1.0,_surfacing+delta/1.05)
		_impeller_pose()
	for i in _rotors.size():
		_speeds[i] = move_toward(_speeds[i],_flow[i],delta*4.0)
		_rotors[i].rotation.z += delta*_speeds[i]*(0.48 if _low else 1.0)
	if _low:
		return
	if _current.visible:
		_current_light.set_shader_parameter("clock",_clock)
	_school.position.x = sin(_clock * 0.23) * 7.0
	_school.position.y = 3.25 + sin(_clock * 0.68) * 0.58
	_school.rotation.y = cos(_clock * 0.23) * 1.21

func _hub(p: Vector3) -> void:
	_deck(p,X,Z,R * 2,SEA)
	_box(p + UP * 4.13,Vector3(4.4,0.15,4.4),INK)
	for sx: int in [-1,1]:
		for sz: int in [-1,1]:
			var post := p + X * sx * 2.12 + Z * sz * 2.12
			_box(post + UP * 2.0,Vector3(0.24,4,0.24),RAIL)
			for y: float in [0.19,1.1,3.38]:
				_box(post + UP * y,Vector3(0.29,0.1,0.29),BRASS)
	_ring(p + UP * 4.0,X,Z,1.63,0.07,METAL)
	_ring(p + UP * 3.975,X,Z,1.46,0.037,SEA)
	_ring(p + UP * 3.94,X,Z,0.71,0.08,BRASS)
	_disk(p + UP * 3.93,X,Z,0.66,PEARL)
	for i in 8:
		var axis := (X + Z).normalized().rotated(UP,TAU * i / 8)
		_bar(p + UP * 4.0 + axis * 0.76,p + UP * 4.0 + axis * 1.4,0.04,RAIL)

func _window(p: Vector3, across: Vector3) -> void:
	_bar(p - across * R + UP * 0.22,p + across * R + UP * 0.22,0.44,INK)
	for height: float in [0.44,0.89,3.87]:
		_bar(p - across * R + UP * height,p + across * R + UP * height,0.07,BRASS)
	for i: int in [-1,1]:
		var stem := p + across * (1.65 * i)
		_bar(stem,stem + UP * 4,0.08,METAL)
		_bar(stem + UP * 2.7,stem + UP * 3.57,0.095,SEA)
		_bar(stem + UP * 3.42,stem + UP * 4.0 - across * i * 0.54,0.07,BRASS)

func _deck(p: Vector3, across: Vector3, along: Vector3, length: float, accent: Color) -> void:
	_box(p - UP * 0.11,across * 4.4 + along * length + UP * 0.22,INK)
	var steps := ceili(length / 0.92)
	var stride := length / steps
	for j in steps:
		var at := p + along * (stride * (j + 0.5) - length * 0.5)
		for i in range(-2,3):
			var shade := RAIL if (j + i) % 2 == 0 else Color("143b58")
			_box(at + across * i * 0.85,across * 0.838 + along * (stride - 0.018) + UP * 0.012,shade)
	for i: int in [-1,1]:
		_bar(p + across * i * 1.4 - along * length * 0.5,p + across * i * 1.4 + along * length * 0.5,0.026,accent)
		_bar(p + across * i * 1.49 - along * length * 0.5,p + across * i * 1.49 + along * length * 0.5,0.019,BRASS)

func _gallery(p: Vector3, across: Vector3, along: Vector3, length: float, accent: Color) -> void:
	_deck(p,across,along,length,accent)
	var end := along * length * 0.5
	for side: int in [-1,1]:
		var edge := p + across * side * 2.12
		_box(edge + UP * 0.22,across * 0.18 + along * length + UP * 0.44,INK)
		for y: float in [0.42,0.9,1.82]:
			_bar(edge - end + UP * y,edge + end + UP * y,0.065,BRASS if y == 0.9 else METAL)
		var rail := p + across * side * 1.07 + UP * 3.73
		_bar(rail - end,rail + end,0.047,accent)
	for i in range(-1,2):
		var center := p + end * i + UP * 1.82
		for side: int in [-1,1]:
			var leg := center + across * side * 2.12
			_bar(leg - UP * 1.82,leg,0.15,RAIL)
			_bar(leg - UP * 0.6,leg - UP * 0.15,0.175,accent)
		for j in 16:
			var a := j * PI / 16.0
			var b := (j + 1) * PI / 16.0
			var first := across * cos(a) + UP * sin(a)
			var last := across * cos(b) + UP * sin(b)
			_bar(center + first * 2.12,center + last * 2.12,0.131,BRASS if j % 4 == 0 else METAL)
			if i == 0:
				_bar(center + first * 2.031,center + last * 2.031,0.035,accent)
				# Thin, interrupted specular bands pick out the curved glazing.
				if j == 2 or j == 12:
					_quad(center + first * 2.16 - end,center + last * 2.16 - end,center + last * 2.16 + end,center + first * 2.16 + end,Color("3094ac"))

func _strainer(site: Vector2) -> void:
	var side := signf(site.x)
	var port := Vector3(site.x + side * 2.04,1.65,site.y)
	_disk(port,Z,UP,1.02,INK)
	_ring(port,Z,UP,1.02,0.12,BRASS)
	_ring(port - X * side * 0.04,Z,UP,0.88,0.05,PEARL)
	for i in 16:
		var direction := Z.rotated(X,TAU * i / 16)
		_bar(port + direction * 0.72,port + direction * 0.83,0.055,METAL)
	var pad := Vector3(site.x,0.025,site.y)
	_ring(pad,X,Z,1.2,0.029,BRASS)
	_ring(pad,X,Z,1.145,0.022,SEA)

func _pinwheel(radius: float, color: Color) -> void:
	for i in 6:
		var heading := TAU * i / 6
		var a := X.rotated(Z,heading)
		var b := X.rotated(Z,heading + 0.45)
		var c := X.rotated(Z,heading + 0.74)
		_quad(a * radius * 0.18,b * radius,c * radius,c * radius * 0.28 + Z * 0.04,color)
		_bar(b * radius,c * radius,0.026,GOLD)
	_disk(Z * 0.018,X,UP,radius * 0.32,BRASS)
	_disk(Z * 0.023,X,UP,radius * 0.23,PEARL)

func _ocean() -> void:
	var center := Vector3(0,0,-7)
	for i in 32:
		var a := center + X.rotated(UP,TAU * i / 32) * 29
		var b := center + X.rotated(UP,TAU * (i + 1) / 32) * 29
		_triangle(a - UP * 9,b - UP * 9,b + UP * 14,INK,INK,Color("158bb3"))
		_triangle(a - UP * 9,b + UP * 14,a + UP * 14,INK,Color("158bb3"),Color("158bb3"))
		_triangle(a + UP * 14,b + UP * 14,center + UP * 14,Color("158bb3"),Color("158bb3"),Color("92f6ef"))
		_triangle(a - UP * 9,b - UP * 9,center - UP * 9,INK,INK,INK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 72104
	for i in (40 if _low else 82):
		# A far ridge beyond both tail sweeps. The old tall columns at
		# 14.5–23 m passed right through the mother and calf.
		var root := center + X.rotated(UP,TAU * i / 82 * (2 if _low else 1)) * rng.randf_range(26.2,27.1)
		root.y = -7.5
		var tip := root + UP * rng.randf_range(5,12)
		_bar(root-UP*1.57,tip,1.5,Color("0c3051"))
		var tint := CORAL if i % 5 == 0 else SEA
		for j in 4:
			var branch := tip + X.rotated(UP,j * 1.6) * rng.randf_range(0.76,1.44) + UP * rng.randf_range(0.28,1.4)
			_bar(tip - UP * 1.3,branch,0.13,Color("336783"))
			_bar(branch,branch + UP * 0.27,0.09,tint)
			var bubble := branch + UP * rng.randf_range(0.7,3)
			_box(bubble,Vector3.ONE * rng.randf_range(0.032,0.096),Color("82d5ed"))

func _shoal() -> void:
	for i in 7:
		var p := Vector3(i * 1.03 - 3,sin(i * 1.8) * 0.82,-absf(i - 3) * 0.88)
		var size := 1.7 if i == 3 else 0.65
		for side: int in [-1,1]:
			var front := p + Z * size
			var wing := p + X * side * size * 1.24 - UP * size * 0.33
			var tail := p - Z * size * 0.77
			_triangle(front,wing,tail,SEA,Color("1681af"),INK)
			_bar(front,wing,size * 0.023,PEARL)
			_bar(tail,tail - Z * size,size * 0.025,SEA)

func _batch(label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = _surface.commit()
	node.material_override = _finish
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_surface.clear()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return node

func _disk(p: Vector3, u: Vector3, v: Vector3, radius: float, color: Color) -> void:
	for i in 24:
		var a := TAU * i / 24
		var b := TAU * (i+1) / 24
		_triangle(p,p + (cos(a) * u + sin(a) * v) * radius,p + (cos(b) * u + sin(b) * v) * radius,color,color,color)

func _ring(p: Vector3, u: Vector3, v: Vector3, radius: float, width: float, color: Color) -> void:
	for i in 24:
		var a := TAU * i / 24
		var b := TAU * (i+1) / 24
		_bar(p + (cos(a) * u + sin(a) * v) * radius,p + (cos(b) * u + sin(b) * v) * radius,width,color)

func _box(p: Vector3, size: Vector3, color: Color) -> void:
	_prism(p,X * size.x * 0.5,UP * size.y * 0.5,Z * size.z * 0.5,color)

func _bar(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var tangent := axis.cross(UP if absf(axis.y) < 0.95 else X).normalized()
	_prism((a+b) * 0.5,tangent * width * 0.5,axis.cross(tangent) * width * 0.5,(b-a) * 0.5,color)

func _prism(p: Vector3, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for i: int in [-1,1]:
		var q := p + a * i
		_quad(q+b+c,q+b-c,q-b-c,q-b+c,color.darkened(0.19))
		q = p + b * i
		_quad(q+a+c,q+a-c,q-a-c,q-a+c,color)
		q = p + c * i
		_quad(q+a+b,q+a-b,q-a-b,q-a+b,color.darkened(0.33))

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_triangle(a,b,c,color,color,color)
	_triangle(a,c,d,color,color,color)

func _triangle(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	_surface.set_color(ca)
	_surface.add_vertex(a)
	_surface.set_color(cb)
	_surface.add_vertex(b)
	_surface.set_color(cc)
	_surface.add_vertex(c)
