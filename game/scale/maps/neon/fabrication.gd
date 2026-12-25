extends RefCounted
## Opaque geometry is built in local metres and baked once per assembly.
## The moving pieces use the same finishes and keep their own local pivot.
const Mould = preload("res://game/scale/maps/mould.gd")
const FINISH = preload("res://game/scale/maps/neon/finish.gdshader")
const KIT = preload("res://assets/props/rebuild/neon_hall_kit.glb")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const FRONT := Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN)
const SIDE := Basis(Vector3.FORWARD,Vector3.RIGHT,Vector3.DOWN)
const INK := Color("10112a30")
const BLACK := Color("090a1430")
const PLUM := Color("37153830")
const NAVY := Color("232b5030")
const SLATE := Color("48547730")
const PETROL := Color("11466330")
const TEAL := Color("117a8930")
const MERLOT := Color("60143330")
const VELVET := Color("a0174730")
const RED := Color("ea284530")
const CREAM := Color("fff0d030")
const OCHRE := Color("f49f1f30")
const BRONZE := Color("b1652999")
const GOLD := Color("efa54299")
const GILT := Color("ffdc8199")
const STEEL := Color("a2bad499")
const CHROME := Color("e6ecffcf")
const PEACH := Color("ffac52ff")
const BULB := Color("fff2b4ff")
const CYAN := Color("4ceaffff")
const ICE := Color("c7fcffff")
const PINK := Color("ff438bff")
const LILAC := Color("b976ffff")
const MINT := Color("53ffd0ff")
const LENS := 1
const ACCENT := 2
# Round lamps have their own finish code, a hot face over a warm rim.
const GLOBE := 0.95

var low := false
var frame := Transform3D.IDENTITY
var _surfaces: Array[SurfaceTool] = []
var _pen: SurfaceTool
var _layer := 0
## Which of the surfaces have something on them.
var _drawn := [false,false,false]
var _props: SurfaceTool

func _init() -> void:
	for i in 3:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces.append(tool)
	_pen = _surfaces[0]

# Only NeonHall uses these two extra surfaces. Their material names and
# unmultiplied colours are the contract with the shared 24-pull encore.
func ribbon(layer := 0) -> void:
	_pen = _surfaces[layer]
	_layer = layer

func finish() -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = FINISH
	paint.set_shader_parameter(&"simple",low)
	return paint

func bake(parent: Node3D, title: String, show_ribbons := false) -> MeshInstance3D:
	var assembly := ArrayMesh.new()
	var paint := finish()
	for layer in (3 if show_ribbons else 1):
		var tool := _surfaces[layer]
		var coat: Material = paint
		if layer:
			var glass := StandardMaterial3D.new()
			glass.resource_name = "Lens" if layer == LENS else "Accent"
			glass.albedo_color = CYAN if layer == LENS else PINK
			glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			coat = glass
		if _drawn[layer]:
			tool.index()
			Mould.pour(tool,assembly,coat)
			_drawn[layer] = false
		tool.clear()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if _props:
		Mould.pour(_props,assembly,paint)
		_props = null
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = assembly
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	frame = Transform3D.IDENTITY
	ribbon()
	return part

# Props modelled with the hall's own finish codes. All of an assembly's props
# join one extra surface, however many paints they wear.
func place(art: PackedScene, variant: String, pose := Transform3D.IDENTITY) -> void:
	if _props == null:
		_props = SurfaceTool.new()
		_props.begin(Mesh.PRIMITIVE_TRIANGLES)
	var model := art.instantiate()
	_props.append_from(Mould.of((model.find_child(variant,true,false) as MeshInstance3D).mesh),0,frame*pose)
	model.free()

# Each exported prop is a single mesh with distinct metal, lacquer and lamp
# materials. Append its surfaces to the static exhibit to keep the same eight
# scene assemblies on Low and reduced motion, including the glass playfield.
func mount(exhibit: MeshInstance3D, art: PackedScene, pose: Transform3D, variant := "") -> void:
	mount_batch(exhibit,art,[pose],variant)


func mount_batch(exhibit: MeshInstance3D, art: PackedScene, poses: Array[Transform3D],
		variant: String, coat: Material = null) -> void:
	if poses.is_empty():
		return
	var model := art.instantiate() as Node3D
	var target := exhibit.mesh as ArrayMesh
	var source := model as MeshInstance3D
	var local := Transform3D.IDENTITY
	if source == null:
		source = (model.find_child(variant,true,false) if not variant.is_empty() else
			model.find_children("*","MeshInstance3D",true,false)[0]) as MeshInstance3D
		local = model.transform
	local *= source.transform
	for i in source.mesh.get_surface_count():
		var section := SurfaceTool.new()
		section.begin(Mesh.PRIMITIVE_TRIANGLES)
		for pose in poses:
			section.append_from(Mould.of(source.mesh),i,pose*local)
		Mould.pour(section,target,coat if coat else source.mesh.surface_get_material(i))
	model.free()

# Counterclockwise in the designer's frame, clockwise in the actual mesh.
func tri(a: Vector3,b: Vector3,c: Vector3,dye: Color) -> void:
	_pen.set_normal((frame.basis*(b-a).cross(c-a)).normalized())
	_drawn[_layer] = true
	_pen.set_color(dye)
	_pen.add_vertex(frame*a)
	_pen.add_vertex(frame*c)
	_pen.add_vertex(frame*b)

func face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,dye: Color) -> void:
	_pen.set_normal((frame.basis*(c-a).cross(d-b)).normalized())
	_drawn[_layer] = true
	_pen.set_color(dye)
	var p := frame*a
	var q := frame*c
	_pen.add_vertex(p)
	_pen.add_vertex(q)
	_pen.add_vertex(frame*b)
	_pen.add_vertex(p)
	_pen.add_vertex(frame*d)
	_pen.add_vertex(q)

func panel(at: Vector3, u: Vector3, v: Vector3, dye: Color) -> void:
	face(at-u-v,at+u-v,at+u+v,at-u+v,dye)

func block(at: Vector3,size: Vector3,dye: Color,axes := Basis.IDENTITY) -> void:
	var x := axes.x*size.x*0.5
	var y := axes.y*size.y*0.5
	var z := axes.z*size.z*0.5
	panel(at+x,y,z,dye)
	panel(at-x,z,y,dye)
	panel(at+y,z,x,dye)
	panel(at-y,x,z,dye)
	panel(at+z,x,y,dye)
	panel(at-z,y,x,dye)

func beam(a: Vector3,b: Vector3,width: float,dye: Color,height := 0.0) -> void:
	var axis := a.direction_to(b)
	var ref := X if absf(axis.y)>0.99 else Y
	var dims := Vector3(width,height if height>0.0 else width,a.distance_to(b)+0.004)
	block((a+b)*0.5,dims,dye,Basis.looking_at(axis,ref))

func stripe(a: Vector3,b: Vector3,width: float,dye: Color) -> void:
	var v := Y.cross(b-a).normalized()*width*0.5
	face(a-v,b-v,b+v,a+v,dye)

# Revolve a section about its vertical axis. Adjacent points can step
# inward to make a polished ledge, or down to make the inside of a rim.
# Normals are smooth round the axis and crisp along the section.
func turn(at: Vector3,profile: Array,paints: Array,n: int,axes := Basis.IDENTITY) -> void:
	var count := maxi(5,roundi(n*0.64)) if low else n
	var tilt := frame.basis*axes
	var a := Vector2(1,0)
	for i in count:
		var b := Vector2.from_angle(TAU*(i+1)/count)
		for j in paints.size():
			var start: Vector2 = profile[j]
			var stop: Vector2 = profile[j+1]
			var rise := stop.y-start.y
			var run := stop.x-start.x
			var na := (tilt*Vector3(a.x*run,rise,a.y*run)).cross(tilt*Vector3(-a.y,0,a.x)).normalized()
			var nb := (tilt*Vector3(b.x*run,rise,b.y*run)).cross(tilt*Vector3(-b.y,0,b.x)).normalized()
			var p := frame*(at+axes*Vector3(a.x*start.x,start.y,a.y*start.x))
			var q := frame*(at+axes*Vector3(a.x*stop.x,stop.y,a.y*stop.x))
			var r := frame*(at+axes*Vector3(b.x*stop.x,stop.y,b.y*stop.x))
			var s := frame*(at+axes*Vector3(b.x*start.x,start.y,b.y*start.x))
			_pen.set_color(paints[j])
			if stop.x != 0.0:
				_corner(p,na)
				_corner(r,nb)
				_corner(q,na)
			if start.x != 0.0:
				_corner(p,na)
				_corner(s,nb)
				_corner(r,nb)
		a = b

func _corner(at: Vector3,n: Vector3) -> void:
	_pen.set_normal(n)
	_drawn[_layer] = true
	_pen.add_vertex(at)

func drum(at: Vector3,radius: float,height: float,dye: Color,n := 12,axes := Basis.IDENTITY) -> void:
	var h := height*0.5
	turn(at,[Vector2(0,-h),Vector2(radius,-h),Vector2(radius,h),Vector2(0,h)],[dye,dye,dye],n,axes)

func ring(at: Vector3,radius: float,width: float,height: float,dye: Color,n := 32,axes := Basis.IDENTITY) -> void:
	var h := height*0.5
	var outer := radius+width*0.5
	var inner := radius-width*0.5
	turn(at,[Vector2(outer,-h),Vector2(outer,h),Vector2(inner,h),Vector2(inner,-h),Vector2(outer,-h)],
			[dye,dye,dye,dye],n,axes)

# Smooth globes. The shader gives them a hot face and a warm rim.
func bulb(at: Vector3,radius: float,dye := BULB) -> void:
	sphere(at,radius,Color(dye,GLOBE) if dye.a>=0.9 else dye,14 if radius>0.08 else 8)

# A silver ball needs smooth normals all the way to the poles. Supply
# explicit normals so the reflections don't split across the meridians.
func sphere(at: Vector3,radius: float,dye: Color,n := 24) -> void:
	var count := maxi(8,roundi(n*0.66)) if low else n
	var rows := ceili(count*0.5)
	var down := -Y
	var across := X
	_pen.set_color(dye)
	for i in count:
		var t := TAU*(i+1)/count
		var next := X*cos(t) + Z*sin(t)
		var a := down
		var b := down
		for j in rows:
			var angle := PI*(j+1)/rows
			var c := next*sin(angle) - Y*cos(angle)
			var d := across*sin(angle) - Y*cos(angle)
			if j > 0:
				_round_vertex(at,a,radius)
				_round_vertex(at,b,radius)
				_round_vertex(at,d,radius)
			if j+1 < rows:
				_round_vertex(at,b,radius)
				_round_vertex(at,c,radius)
				_round_vertex(at,d,radius)
			a = d
			b = c
		across = next

func _round_vertex(at: Vector3,n: Vector3,radius: float) -> void:
	_pen.set_normal((frame.basis*n).normalized())
	_drawn[_layer] = true
	_pen.add_vertex(frame*(at+n*radius))

# A hollow strip in an arbitrary plane, for proscenia and raised lettering.
func arc(at: Vector3,u: Vector3,v: Vector3,start: float,end: float,width: float,
		depth: float,dye: Color,n := 28) -> void:
	var count := maxi(4,roundi(n*0.66)) if low else n
	var z := u.cross(v).normalized()*depth*0.5
	var a := at + u*cos(start) + v*sin(start)
	var w := (a-at).normalized()*width*0.5
	for i in count:
		var theta := lerpf(start,end,float(i+1)/count)
		var b := at + u*cos(theta) + v*sin(theta)
		var h := (b-at).normalized()*width*0.5
		face(a-w+z,a+w+z,b+h+z,b-h+z,dye)
		face(a+w-z,a-w-z,b-h-z,b+h-z,dye)
		face(a+w+z,a+w-z,b+h-z,b+h+z,dye)
		face(a-w-z,a-w+z,b-h+z,b-h-z,dye)
		if i == 0:
			face(a-w-z,a+w-z,a+w+z,a-w+z,dye)
		if i == count-1:
			face(b-h+z,b+h+z,b+h-z,b-h-z,dye)
		a = b
		w = h

# Extruded silhouette with an outline in local XY. Reversing reflected
# polygons keeps culling correct on the opposite wing of a motif.
func relief(at: Vector3,shape: PackedVector2Array,depth: float,dye: Color,axes := Basis.IDENTITY) -> void:
	var path := shape.duplicate()
	if Geometry2D.is_polygon_clockwise(path):
		path.reverse()
	var ids := Geometry2D.triangulate_polygon(path)
	var vertices := PackedVector3Array()
	for p in path:
		vertices.append(at+axes.x*p.x+axes.y*p.y)
	var z := axes.z*depth*0.5
	for i in range(0,ids.size(),3):
		var a := vertices[ids[i]]
		var b := vertices[ids[i+1]]
		var c := vertices[ids[i+2]]
		tri(a+z,b+z,c+z,dye)
		tri(c-z,b-z,a-z,dye)
	for i in vertices.size():
		var a := vertices[i-1]
		var b := vertices[i]
		face(a-z,b-z,b+z,a+z,dye)

func star(at: Vector3,radius: float,depth: float,dye: Color,axes := Basis.IDENTITY) -> void:
	var shape := PackedVector2Array()
	for i in 10:
		shape.append(Vector2.from_angle(PI*0.5+i*PI*0.2)*radius*(1.0 if i%2 == 0 else 0.48))
	relief(at,shape,depth,dye,axes)

# Build a continuous tube. Project the previous section onto the new
# tangent plane, avoiding twists at the crests of the two pinball returns.
func tube(path: PackedVector3Array,radius: float,dye: Color,facets := 8) -> void:
	var n := maxi(4,facets-3) if low else facets
	var edge := PackedVector3Array()
	var side := X
	for i in path.size():
		var p := path[i]
		var tangent := path[maxi(0,i-1)].direction_to(path[mini(i+1,path.size()-1)])
		if absf(side.dot(tangent))>0.995:
			side = Y if absf(tangent.y)<0.95 else Z
		var up := tangent.cross(side).normalized()
		side = up.cross(tangent)
		var section := PackedVector3Array()
		for j in n:
			var a := TAU*j/n
			section.append(p+radius*(side*cos(a)+up*sin(a)))
		if i>0:
			for j in n:
				face(edge[j-1],edge[j],section[j],section[j-1],dye)
		edge = section

func on_floor(p: Vector2,elevation := 0.0) -> Vector3:
	return Vector3(p.x,elevation,p.y)

# The walls of a floor island run out to its surveyed edge. No separate
# decorative collider is needed for the curves or clipped corners.
func plinth(loop: PackedVector2Array,bottom: float,top: float,dye: Color,cap := true) -> void:
	var path := loop.duplicate()
	if Geometry2D.is_polygon_clockwise(path):
		path.reverse()
	for i in path.size():
		var a := path[i-1]
		var b := path[i]
		face(on_floor(a,bottom),on_floor(a,top),on_floor(b,top),on_floor(b,bottom),dye)
	if cap:
		var ids := Geometry2D.triangulate_polygon(path)
		for i in range(0,ids.size(),3):
			tri(on_floor(path[ids[i]],top),on_floor(path[ids[i+2]],top),on_floor(path[ids[i+1]],top),dye)

func post(at: Vector3,height := 1.05,lit := true) -> void:
	turn(at,[Vector2(0.12,0),Vector2(0.12,0.05),Vector2(0.105,0.075),Vector2(0.067,0.15),Vector2(0.05,height-0.17),
			Vector2(0.064,height-0.13),Vector2(0.088,height-0.10),Vector2(0.088,height-0.02),
			Vector2(0.07,height),Vector2(0,height)],
			[GOLD,GILT,GOLD,BRONZE,GILT,GILT,GOLD,GILT,GILT],14)
	if lit:
		bulb(at+Y*(height+0.076),0.1)

func lettering(parent: Node3D,words: String,at: Vector3,height: float,tint := BULB) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = 80
	label.pixel_size = height/80.0
	label.modulate = tint
	label.outline_size = 0
	label.double_sided = false
	label.transform = frame*Transform3D(Basis.IDENTITY,at)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)

func glow(parent: Node3D,at: Vector3,tint: Color,reach: float,power: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = power
	lamp.light_specular = 0.65
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.35
	lamp.shadow_enabled = false
	parent.add_child(lamp)
