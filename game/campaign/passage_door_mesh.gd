extends RefCounted
## Local metres, +Z toward the player. Two opaque batches per doorway, with the
## lettering parented to the sliding one. The reception plates are built here.
const Mould = preload("res://game/scale/maps/mould.gd")
const INK := Color("13202a")
const BRONZE := Color("89502c")
const GOLD := Color("d69b56")
const EDGE := Color("ffe1a0")
const METAL := 1
const GLASS := 2
const WORKS := 12
const KIT := preload("res://assets/props/rebuild/hotel_passage_door.glb")
static var _parts: Dictionary[String,ArrayMesh] = {}
# Lacquer and glass follow the destination, including on the return journey.
const ENAMEL := ["17504c", "442849", "723b32", "18523e", "174860", "30215b",
		"1e365d", "234455", "632d29", "093e54", "522037", "293942"]
const LENS := ["ffcf84", "ff72ac", "ffae63", "a5ffbf", "7fddff", "fc65ff",
		"9dbdff", "64ffce", "ff773e", "5af6ff", "ffc480", "fff0bc"]
var _batch := SurfaceTool.new()


# Reception uses the same lacquer and metal as the destination plates.
# The two shoes sit on the key rack's 2.4275 m cornice. The tent card
# beside the plunger is an independent batch so it can be put away.
func reception_plate(small: bool) -> ArrayMesh:
	_batch.clear()
	_batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.74 if small else 3.92
	var h := 0.15 if small else 0.49
	var z := 0.03 if small else 0.124
	var edge := 0.006 if small else 0.022
	var lacquer := Color(ENAMEL[0])
	if small:
		_box(0,-0.078,0.77,0.024,-0.059,0.068,INK)
		_box(0,-0.071,0.764,0.006,0.068,0.071,GOLD,METAL)
	else:
		for side: float in [-1,1]:
			_box(side*1.44,-0.270,0.074,0.16,-0.052,0.014,GOLD,METAL)
			_box(side*1.44,-0.343,0.192,0.035,-0.074,0.057,BRONZE,METAL)
			_box(side*1.44,-0.316,0.131,0.022,-0.061,0.034,GOLD,METAL)
	_box(0,0,w,h,-z*0.52,z-edge,INK)
	_face(0,0,w,h,edge*2.4,z,BRONZE,METAL)
	_face(0,0,w-edge*2,h-edge*2,edge*2.2,z+0.001,GOLD,METAL)
	_face(0,0,w-edge*3.5,h-edge*3.5,edge*2,z+0.002,lacquer)
	for side: float in [-1,1]:
		var x := side*(w*0.5-edge*5.0)
		_face(x,0,edge*3,edge*3,edge*0.4,z+0.003,GOLD,METAL,PI*0.25)
		_face(x,0,edge*1.4,edge*1.4,0,z+0.004,EDGE,GLASS,PI*0.25)
		if not small:
			for i in range(-1,2):
				var length := 0.22 if i==0 else 0.15
				_face(x-side*(0.09+length*0.5),i*0.063,length,0.016,0,z+0.003,GOLD,METAL)
	return _batch.commit()


# The doorway parts are modelled once in scripts/blender/polish_hotel.py. They
# carry roles instead of colours, so dye() paints them for a room and target.
static func _part(title: String) -> ArrayMesh:
	if _parts.is_empty():
		var kit := KIT.instantiate()
		for model: MeshInstance3D in kit.find_children("*","MeshInstance3D",true,false):
			_parts[String(model.name)] = model.mesh
		kit.free()
	return _parts[title]


# In Tour the facade is only a metre-high rail between columns. The backing
# bridges both reveals above it, including Tidal's wider porthole.
static func sill(room: int) -> float:
	return 3.0 if room < 2 else (3.56 if room == 9 else 3.26)


# On the south wall the head has room for an open sunrise fanlight.
static func casing(room: int, south: bool) -> ArrayMesh:
	if room < 2:
		return _part("CasingHotel")
	return _part(("CasingTidal" if room == 9 else "CasingTour") + ("South" if south else ""))


## One batch per leaf: the shared slab, pull and plaque with this emblem.
static func leaf(target: int) -> ArrayMesh:
	var title := "Leaf%d" % target
	_part("Leaf")
	if not _parts.has(title):
		var batch := SurfaceTool.new()
		batch.append_from(Mould.of(_parts.Leaf),0,Transform3D.IDENTITY)
		batch.append_from(Mould.of(_parts["Crest%d" % target]),0,Transform3D.IDENTITY)
		_parts[title] = batch.commit()
	return _parts[title]


## Works is the only destination outside the numbered rooms' own palette.
static func dye(finish: ShaderMaterial, room: int, target: int) -> void:
	finish.set_shader_parameter("enamel",Color(ENAMEL[mini(target,11)]))
	finish.set_shader_parameter("glass",Color(LENS[mini(target,11)]))
	finish.set_shader_parameter("room_enamel",Color(ENAMEL[room]))
	finish.set_shader_parameter("room_glass",Color(LENS[room]))


# Clockwise faces with explicit normals, so the trim catches the room lights.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	_batch.set_normal(normal)
	for v: Vector3 in [a, b, c, a, c, d]:
		_batch.add_vertex(v)


func _box(x: float, y: float, w: float, h: float, rear: float, front: float,
		dye: Color, kind := 0) -> void:
	_batch.set_color(dye)
	_batch.set_uv(Vector2(kind, 0))
	var a := Vector3(x - w * 0.5, y + h * 0.5, front)
	var b := a + Vector3.RIGHT * w
	var c := b + Vector3.DOWN * h
	var d := a + Vector3.DOWN * h
	var z := Vector3.FORWARD * (front - rear)
	_quad(a, b, c, d, Vector3.BACK)
	_quad(d + z, c + z, b + z, a + z, Vector3.FORWARD)
	_quad(a, a + z, b + z, b, Vector3.UP)
	_quad(b, b + z, c + z, c, Vector3.RIGHT)
	_quad(c, c + z, d + z, d, Vector3.DOWN)
	_quad(d, d + z, a + z, a, Vector3.LEFT)


func _face(x: float, y: float, w: float, h: float, r: float, z: float,
		dye: Color, kind := 0, angle := 0.0) -> void:
	_batch.set_color(dye)
	_batch.set_uv(Vector2(kind, 0))
	var p := Vector3(x, y, z)
	var u := Vector3(cos(angle), sin(angle), 0) * w * 0.5
	var v := Vector3(-sin(angle), cos(angle), 0) * h * 0.5
	if r == 0:
		_quad(p - u + v, p + u + v, p + u - v, p - u - v, Vector3.BACK)
		return
	var a := u.limit_length(maxf(0, w * 0.5 - r))
	var b := v.limit_length(maxf(0, h * 0.5 - r))
	_batch.set_normal(Vector3.BACK)
	var corners := [v - a, v + a, u + b, u - b, a - v, -a - v, -u - b, -u + b]
	for i in 8:
		if corners[i] != corners[(i + 1) % 8]:
			_batch.add_vertex(p)
			_batch.add_vertex(p + corners[i])
			_batch.add_vertex(p + corners[(i + 1) % 8])
