extends RefCounted
## A draw per architectural group, including its trim, glass and lamps.
## Vertex alpha is the opaque material ID used by finish.gdshader.
const Mould = preload("res://game/scale/maps/mould.gd")
const NIGHT := Color("08163222")
const INK := Color("11294222")
const BLUE := Color("14577522")
const TEAL := Color("12646c22")
const PLASTER := Color("c1a79022")
const STONE := Color("65799722")
const SLATE := Color("25457022")
const BRONZE := Color("96512766")
const GOLD := Color("efa54266")
const EDGE := Color("ffdd8766")
const GLASS := Color("ff9c3c99")
const LIGHT := Color("ffde8499")
const BULB := Color("fff1c599")
const AQUA := Color("69ffec99")
const FROST := Color("b1faff99")
const ICE := Color("188fcdcc")
const AZURE := Color("2264b9cc")
const MINT := Color("29dbcccc")
const SNOW := Color("daefffee")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const FACE := Basis(X,Z,-Y) # lathe axis points towards +Z
const FINISH := preload("res://game/scale/maps/aurora/finish.gdshader")
const FLARE := preload("res://game/scale/maps/aurora/flare.gdshader")
const KIT := preload("res://assets/props/rebuild/aurora_terrace_kit.glb")

var low: bool
var finish := ShaderMaterial.new()
var _batch := SurfaceTool.new()
var _glints := SurfaceTool.new()
var _kit := {}
var _lamps: Array[Transform3D] = []

func _init(simple: bool) -> void:
	low = simple
	finish.shader = FINISH
	finish.set_shader_parameter(&"fine",not low)
	_batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	_glints.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts := meshes(KIT)
	for title: String in parts:
		_kit[title] = _fused(parts[title])

static func ground(p: Vector2,y := 0.0) -> Vector3:
	return Vector3(p.x,y,p.y)

func flush(parent: Node3D, title: StringName, material: Material = null) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = title
	item.mesh = _batch.commit()
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.material_override = material if material else finish
	parent.add_child(item)
	_batch.clear()
	_batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	return item

# Callers give points in right-handed order. Godot uses a clockwise front.
func tri(a: Vector3, b: Vector3, c: Vector3, dye: Color) -> void:
	_batch.set_normal((b-a).cross(c-a).normalized())
	_batch.set_color(dye)
	_batch.add_vertex(a)
	_batch.add_vertex(c)
	_batch.add_vertex(b)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,dye: Color) -> void:
	_batch.set_normal((c-a).cross(d-b).normalized())
	_batch.set_color(dye)
	_batch.add_vertex(a)
	_batch.add_vertex(c)
	_batch.add_vertex(b)
	_batch.add_vertex(a)
	_batch.add_vertex(d)
	_batch.add_vertex(c)

func panel(at: Vector3, u: Vector3, v: Vector3, dye: Color) -> void:
	quad(at-u-v,at+u-v,at+u+v,at-u+v,dye)

func box(at: Vector3, size: Vector3, dye: Color, frame := Basis.IDENTITY) -> void:
	var a := frame.x*size.x*0.5
	var b := frame.y*size.y*0.5
	var c := frame.z*size.z*0.5
	panel(at+a,b,c,dye)
	panel(at-a,c,b,dye)
	panel(at+b,c,a,dye)
	panel(at-b,a,c,dye)
	panel(at+c,a,b,dye)
	panel(at-c,b,a,dye)

func beam(a: Vector3,b: Vector3,width: float,dye: Color,height := 0.0) -> void:
	var axis := a.direction_to(b)
	var frame := Basis.looking_at(axis,X if absf(axis.y)>0.98 else Y)
	box((a+b)*0.5,Vector3(width,height if height>0.0 else width,a.distance_to(b)+0.003),dye,frame)

# A narrow ribbon on a plane, e.g. a gold line in the glass, with no sides.
func line(a: Vector3,b: Vector3,width: float,dye: Color,normal := Y) -> void:
	var u := (b-a)*0.5
	panel((a+b)*0.5,u,normal.cross(u).normalized()*width*0.5,dye)

# Revolve an ordered radius/height profile about frame.y. A zero radius
# terminates a fan instead of leaving degenerate triangles at the pole.
func turn(at: Vector3,profile: Array,paints: Array,steps: int,frame := Basis.IDENTITY) -> void:
	var n := maxi(5,roundi(steps*0.67)) if low else steps
	var u := frame.x
	for i in n:
		var angle := TAU*(i+1)/n
		var v := frame.x*cos(angle)+frame.z*sin(angle)
		for k in paints.size():
			var p: Vector2 = profile[k]
			var q: Vector2 = profile[k+1]
			var a := at+frame.y*p.y
			var b := at+frame.y*q.y
			if p.x == 0.0:
				tri(a,b+u*q.x,b+v*q.x,paints[k])
			elif q.x == 0.0:
				tri(a+u*p.x,b,a+v*p.x,paints[k])
			else:
				quad(a+u*p.x,b+u*q.x,b+v*q.x,a+v*p.x,paints[k])
		u = v

func drum(at: Vector3,r: float,h: float,dye: Color,frame := Basis.IDENTITY,n := 24) -> void:
	turn(at,[Vector2(0,-h*0.5),Vector2(r,-h*0.5),Vector2(r,h*0.5),Vector2(0,h*0.5)],
			[dye,dye,dye],n,frame)

func hoop(at: Vector3,r: float,thick: float,h: float,dye: Color,frame := Basis.IDENTITY,n := 48) -> void:
	var a := r-thick*0.5
	var b := r+thick*0.5
	turn(at,[Vector2(b,-h*0.5),Vector2(b,h*0.5),Vector2(a,h*0.5),Vector2(a,-h*0.5),
			Vector2(b,-h*0.5)],[dye,dye,dye,dye],n,frame)

func ball(at: Vector3,r: float,dye: Color,n := 10) -> void:
	turn(at,[Vector2(0,-r),Vector2(0.71,-0.71)*r,Vector2(r,0),
			Vector2(0.71,0.71)*r,Vector2(0,r)],[dye,dye,dye,dye],n)

# Face normal = u cross v. Either axis can be scaled for an ellipse.
func arc(at: Vector3,u: Vector3,v: Vector3,r: float,width: float,dye: Color,
		start := 0.0,sweep := TAU,steps := 48) -> void:
	var count := maxi(4,ceili(steps*absf(sweep)/TAU*(0.72 if low else 1.0)))
	var a := u*cos(start)+v*sin(start)
	var inner := r-width*0.5
	var outer := r+width*0.5
	for i in count:
		var t := start+sweep*(i+1)/count
		var b := u*cos(t)+v*sin(t)
		if is_zero_approx(inner):
			tri(at,at+outer*a,at+outer*b,dye)
		else:
			quad(at+inner*a,at+outer*a,at+outer*b,at+inner*b,dye)
		a = b

func rose(at: Vector3,u: Vector3,v: Vector3,r: float,bright := EDGE,dark := BRONZE) -> void:
	for i in 8:
		var theta := TAU*i/8.0
		var dir := u*cos(theta)+v*sin(theta)
		var bit := (-u*sin(theta)+v*cos(theta))*r*0.108
		var tip := at+dir*r*(1.0 if i%2==0 else 0.56)
		var root := at+dir*r*0.27
		tri(at,tip,root+bit,bright)
		tri(at,root-bit,tip,dark)

# The folded signal flags share the brasswork draw. Each selvage follows
# the cloth all the way out to its split point.
func pennant(at: Vector3,dir: Vector3,length_m: float,dye: Color) -> void:
	var n := 7 if low else 14
	var across := Y.cross(dir)
	var last := at
	var half := 0.121*length_m
	for i in n:
		var u := (i+1.0)/n
		var center := at+length_m*(dir*u+Y*0.039*sin(u*8.3)+across*0.082*sin(10.0*u))
		var radius := (0.121-0.045*u)*length_m
		var a := last+Y*half
		var b := last-Y*half
		var c := center-Y*radius
		var d := center+Y*radius
		if i==n-1:
			tri(a,last,d,dye)
			tri(b,c,last,dye)
		else:
			quad(a,b,c,d,dye)
		beam(a,d,0.012*length_m,GOLD)
		beam(b,c,0.012*length_m,GOLD)
		last = center
		half = radius

static func meshes(scene: PackedScene) -> Dictionary:
	var model := scene.instantiate()
	var found := {}
	for item in model.find_children("*","MeshInstance3D",true,false):
		found[String(item.name)] = (item as MeshInstance3D).mesh
	model.free()
	return found

# The material ID a Blender finish has in finish.gdshader.
static func _finish_id(paint: BaseMaterial3D) -> float:
	if paint.resource_name == "Lantern glass":
		return 0.54
	if paint.resource_name == "Snow":
		return SNOW.a
	if paint.emission_enabled and paint.emission_energy_multiplier > 1.0:
		return LIGHT.a
	return GOLD.a if paint.metallic > 0.4 else INK.a

# Fold a Blender part into one vertex-coloured surface, so it draws once in
# the shared finish. It keeps levels of detail of its own.
func _fused(model: Mesh) -> Mesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in model.get_surface_count():
		var paint := model.surface_get_material(i) as BaseMaterial3D
		var dye := Color(paint.albedo_color,_finish_id(paint))
		var data := Mould.arrays(model,i)
		var first := points.size()
		points.append_array(data[Mesh.ARRAY_VERTEX])
		normals.append_array(data[Mesh.ARRAY_NORMAL])
		colors.resize(points.size())
		for j in range(first,points.size()):
			colors[j] = dye
		for index: int in data[Mesh.ARRAY_INDEX]:
			indices.append(first+index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var source := ImporterMesh.new()
	source.add_surface(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},finish)
	source.generate_lods(25,60,[])
	return source.get_mesh()

# One part of the terrace kit, standing on its own.
func place(parent: Node3D,title: String,at := Vector3.ZERO) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = title
	item.mesh = _kit[title]
	item.position = at
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

# Repeats a kit part, or any other mesh, as a single draw.
func repeat(parent: Node3D,title: String,shape: Variant,places: Array) -> void:
	if places.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = shape if shape is Mesh else _kit[shape]
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i,places[i])
	var item := MultiMeshInstance3D.new()
	item.name = title
	item.multimesh = many
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)

# A sibling of the Midnight Express lantern. The caller supplies the
# supporting post or wall bracket. The origin is the base of the lamp.
func lamp(at: Vector3,scale := 1.0) -> void:
	_lamps.append(Transform3D(Basis.from_scale(Vector3.ONE*scale),at))
	glow(at+Y*0.232*scale,0.76*scale,Color("ff9c34"))

# Each part of the hall keeps its own lamps, so a view skips the others.
func lanterns(parent: Node3D,title: String) -> void:
	repeat(parent,title,"TerraceLamp",_lamps)
	_lamps.clear()

# These tiny, depth-tested halos are separate from the opaque lanterns.
# Expand the quads towards the camera in the vertex shader in world metres.
func glow(at: Vector3,r: float,tint: Color) -> void:
	if low:
		return
	_glints.set_color(tint)
	for uv: Vector2 in [Vector2(-1,-1),Vector2(1,1),Vector2(1,-1),
			Vector2(-1,-1),Vector2(-1,1),Vector2(1,1)]:
		_glints.set_uv(uv)
		_glints.set_uv2(Vector2(r,0))
		_glints.add_vertex(at)

func lights(parent: Node3D) -> void:
	if low:
		return
	var part := MeshInstance3D.new()
	part.name = "Lamplight"
	part.mesh = _glints.commit()
	_glints.clear()
	part.extra_cull_margin = 2.5
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = FLARE
	part.material_override = mat
	parent.add_child(part)

func pool(parent: Node3D,at: Vector3,tint: Color,r: float,energy: float) -> void:
	if low:
		return
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tint
	light.omni_range = r
	light.omni_attenuation = 1.05
	light.light_energy = energy
	light.light_specular = 0.64
	parent.add_child(light)
