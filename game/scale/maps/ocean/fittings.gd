extends RefCounted
## Indexed geometry in the current rigid frame. Commit once per architectural
## section, or per independently moving assembly. No per-fastener nodes.
const Lettering = preload("res://game/lettering.gd")
const Mould = preload("res://game/scale/maps/mould.gd")
const CONSOLE_SHELL := preload("res://assets/props/rebuild/ocean_console_shell.glb")
const FINISH := preload("enamel.gdshader")
const ROCK := preload("shore_rock.gdshader")
# Blender kits from scripts/blender/polish_ocean.py, placed with cast().
const MOORINGS := preload("res://assets/props/rebuild/ocean_moorings.glb")
const ROCKS := preload("res://assets/props/rebuild/ocean_shore_rocks.glb")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const INK := Color("10263d")
const NAVY := Color("153d61")
const BLUE := Color("21649b")
const TEAL := Color("118784")
const SEA := Color("49c6bc")
const RED := Color("cf3833")
const ORANGE := Color("ff7925")
const YELLOW := Color("ffb632")
const IVORY := Color("ffebc9")
const WHITE := Color("fff9e9")
const SAND := Color("dfbe95")
const STEEL := Color("537082")
const IRON := Color("304861")
const TYRE := Color("182632")
const OAK := Color("955032")
const CORD := Color("eab778")
const GOLD := Color("edaa46aa")
const BRASS := Color("b66b2faa")
const EDGE := Color("ffda86aa")
const LAMP := Color("ffebaf30")
const GLOW := Color("ffad3530")
const LIGHT := Color("84fff130")
const WATER := -1.20
const SIDES := [-1,1]

var low: bool
var frame := Transform3D.IDENTITY
var _paint := ShaderMaterial.new()
var _matte := ShaderMaterial.new()
var _stone := ShaderMaterial.new()
var _moulds := {}
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func _init(economy: bool) -> void:
	low = economy
	_paint.shader = FINISH
	_paint.set_shader_parameter(&"simple",low)
	# Leaves and rock carry no enamel streaks.
	_matte.shader = FINISH
	_matte.set_shader_parameter(&"simple",true)
	_stone.shader = ROCK
	_stone.set_shader_parameter(&"simple",low)


static func xyz(point: Vector2, y := 0.0) -> Vector3:
	return Vector3(point.x,y,point.y)


func commit(host: Node3D, title: String, finish: Material = null) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	Mould.note(mesh,arrays,finish if finish else _paint)
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
	_vertices = PackedVector3Array()
	_normals = PackedVector3Array()
	_colors = PackedColorArray()
	_indices = PackedInt32Array()
	return part


# Bake scene-space vertices into the existing assemblies and keep the
# Blender materials on their own surfaces.
static func append_art(mesh: ArrayMesh, art: PackedScene, pose: Transform3D, variant := "") -> void:
	var model := art.instantiate() as Node3D
	var source := model as MeshInstance3D
	if source == null:
		source = (model.find_child(variant,true,false) if not variant.is_empty() else
			model.find_children("*","MeshInstance3D",true,false)[0]) as MeshInstance3D
		pose *= model.transform
	for i in source.mesh.get_surface_count():
		var section := SurfaceTool.new()
		section.begin(Mesh.PRIMITIVE_TRIANGLES)
		section.append_from(Mould.of(source.mesh),i,pose*source.transform)
		Mould.pour(section,mesh,source.mesh.surface_get_material(i))
	model.free()


static func art_instance(host: Node3D, art: PackedScene, title: String, pose: Transform3D,
		variant := "", layers := 1) -> MeshInstance3D:
	# A free-standing prop keeps its imported distance levels and prepared paint.
	var model := art.instantiate() as Node3D
	var part := model as MeshInstance3D
	if not part:
		part = (model.find_child(variant,true,false) if variant else
			model.find_children("*","MeshInstance3D",true,false)[0]) as MeshInstance3D
		pose *= model.transform
		part.get_parent().remove_child(part)
		model.free()
	part.name = title
	part.transform = pose*part.transform
	part.layers = layers
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
	return part


# Pour one piece of a Blender kit into the current section. Its dyes are the
# enamel's own. Parts dyed "f0" take the shell colour. Low uses the coarse
# twin where the kit has one.
func cast(kit: PackedScene, title: String, at: Transform3D, shell := WHITE) -> void:
	if not _moulds.has(kit):
		var pieces := {}
		var model := kit.instantiate()
		for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			pieces[String(part.name)] = part.mesh
		model.free()
		_moulds[kit] = pieces
	var kinds: Dictionary = _moulds[kit]
	var arrays := Mould.arrays(kinds[title+"Low" if low and kinds.has(title+"Low") else title],0)
	var pose := frame*at
	var first := _vertices.size()
	_vertices.append_array(pose*(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	_normals.append_array(Transform3D(pose.basis.inverse().transposed(),Vector3.ZERO)
		*(arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array))
	var dyes: PackedColorArray = arrays[Mesh.ARRAY_COLOR].duplicate()
	for i in dyes.size():
		var dye := dyes[i]
		if dye.a>0.90 and dye.a<0.97:
			var k := dye.r*1.25
			dyes[i] = Color(minf(shell.r*k,1.0),minf(shell.g*k,1.0),minf(shell.b*k,1.0),shell.a)
	_colors.append_array(dyes)
	for i in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
		_indices.append(first+i)


func _point(p: Vector3, n: Vector3, tint: Color) -> void:
	_vertices.append(frame*p)
	_normals.append(frame.basis*n)
	_colors.append(tint)


# Godot uses clockwise face indices. Author the corners with the right-hand
# rule so each face's outward normal stays explicit, even on a sloping roof.
func _face(i: int, j: int, k: int, l: int) -> void:
	_indices.append(i)
	_indices.append(k)
	_indices.append(j)
	_indices.append(i)
	_indices.append(l)
	_indices.append(k)


func tri(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var normal := (b-a).cross(c-a)
	if normal.length_squared()<1.0e-14:
		return
	normal = normal.normalized()
	var i := _vertices.size()
	_point(a,normal,tint)
	_point(b,normal,tint)
	_point(c,normal,tint)
	_indices.append(i)
	_indices.append(i+2)
	_indices.append(i+1)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var normal := (c-a).cross(d-b).normalized()
	var first := _vertices.size()
	_point(a,normal,tint)
	_point(b,normal,tint)
	_point(c,normal,tint)
	_point(d,normal,tint)
	_face(first,first+1,first+2,first+3)


func panel(center: Vector3, u: Vector3, v: Vector3, tint: Color) -> void:
	quad(center-u-v,center+u-v,center+u+v,center-u+v,tint)


func box(at: Vector3, size: Vector3, tint: Color, basis := Basis.IDENTITY) -> void:
	var u := basis.x*(size.x*0.5)
	var v := basis.y*(size.y*0.5)
	var w := basis.z*(size.z*0.5)
	panel(at+w,u,v,tint)
	panel(at-w,v,u,tint)
	panel(at+u,v,w,tint)
	panel(at-u,w,v,tint)
	panel(at+v,w,u,tint)
	panel(at-v,u,w,tint)


func beam(a: Vector3, b: Vector3, width: float, tint: Color, height := -1.0) -> void:
	var length := a.distance_to(b)
	if length<0.00001:
		return
	var axis := (b-a)/length
	var ref := X if absf(axis.y)>0.985 else Y
	box((a+b)*0.5,Vector3(width,width if height<0.0 else height,length),
		tint,Basis.looking_at(axis,ref))


# Closed, tapered rod with smooth sides and flat, independently lit caps.
func rod(a: Vector3, b: Vector3, r: float, tint: Color, tip := -1.0, segments := 10,
		caps := true) -> void:
	var length := a.distance_to(b)
	if length<0.00001:
		return
	var axis := (b-a)/length
	var u := axis.cross(X if absf(axis.y)>0.96 else Y).normalized()
	var v := axis.cross(u)
	var r2 := r if tip<0.0 else tip
	var taper := axis*((r-r2)/length)
	var count := maxi(5,roundi(segments*0.67)) if low else segments
	var first := _vertices.size()
	for i in count:
		var angle := TAU*i/count
		var ray := u*cos(angle)+v*sin(angle)
		var normal := (ray+taper).normalized()
		_point(a+ray*r,normal,tint)
		_point(b+ray*r2,normal,tint)
		if caps:
			_point(a+ray*r,-axis,tint)
			_point(b+ray*r2,axis,tint)
	var step := 4 if caps else 2
	for i in count:
		var p := first+i*step
		var q := first+((i+1)%count)*step
		_face(p,q,q+1,p+1)
		if caps and i>0 and i<count-1:
			_indices.append(first+2)
			_indices.append(p+2)
			_indices.append(q+2)
			_indices.append(first+3)
			_indices.append(q+3)
			_indices.append(p+3)


func drum(at: Vector3, r: float, h: float, tint: Color, sides := 18, top := -1.0) -> void:
	rod(at,at+Y*h,r,tint,top,sides)


func arc(at: Vector3, u: Vector3, v: Vector3, thickness: float, tint: Color,
		n := 24, start := 0.0, span := TAU) -> void:
	var plane := u.cross(v).normalized()
	var steps := maxi(4,roundi(n*0.67)) if low else n
	var sides := 4 if low else 6
	var first := _vertices.size()
	for i in steps+1:
		var a := start+span*i/steps
		var p := at+u*cos(a)+v*sin(a)
		var radial := (v*cos(a)-u*sin(a)).cross(plane).normalized()
		for j in sides:
			var angle := TAU*j/sides
			var normal := radial*cos(angle)+plane*sin(angle)
			_point(p+normal*thickness,normal,tint)
		if i==0:
			continue
		var row := first+(i-1)*sides
		for j in sides:
			var p0 := row+j
			var p1 := row+(j+1)%sides
			_face(p0,p0+sides,p1+sides,p1)


func ball(at: Vector3, radii: Vector3, tint: Color, n := 12) -> void:
	var count := maxi(6,roundi(n*0.60)) if low else n
	var rows := maxi(4,ceili(count*0.5))
	var first := _vertices.size()
	for i in rows+1:
		var phi := PI*(float(i)/rows-0.5)
		for j in count:
			var angle := TAU*j/count
			var ray := Vector3(cos(angle)*cos(phi),sin(phi),sin(angle)*cos(phi))
			_point(at+radii*ray,(ray/radii).normalized(),tint)
		if i==0:
			continue
		var row := first+(i-1)*count
		for j in count:
			var p := row+j
			var q := row+(j+1)%count
			_face(p,p+count,q+count,q)


# A curved cornice or an arch cut from a sheet, with two concentric radii.
func band(at: Vector3, u: Vector3, v: Vector3, width: float, tint: Color,
		steps := 32, start := 0.0, span := TAU) -> void:
	var outer := at+u*cos(start)+v*sin(start)
	var inner := outer-outer.direction_to(at)*width
	for i in range(1,steps+1):
		var a := start+span*i/steps
		var p := at+u*cos(a)+v*sin(a)
		var q := p-p.direction_to(at)*width
		quad(outer,inner,q,p,tint)
		outer = p
		inner = q


func label(host: Node3D, words: String, center: Vector3, width: float, tint: Color,
		basis := Basis.IDENTITY, max_height := 0.26) -> void:
	var glyphs := Label3D.new()
	glyphs.font = ThemeDB.fallback_font
	glyphs.font_size = 80
	glyphs.text = words
	glyphs.outline_size = 0
	glyphs.double_sided = false
	# On the meshes alpha selects a material. The lettering is opaque.
	glyphs.modulate = Color(tint,1.0)
	Lettering.fit(glyphs,func() -> void:
		glyphs.pixel_size = minf(max_height/80.0,
			width/glyphs.font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,80).x))
	glyphs.transform = frame*Transform3D(basis,center)
	glyphs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(glyphs)


func anchor(at: Vector3, radius: float, tint: Color) -> void:
	arc(at+Y*radius*0.74,X*radius*0.18,Y*radius*0.18,0.058*radius,tint,14)
	rod(at+Y*radius*0.60,at-Y*radius*0.72,0.074*radius,tint)
	rod(at+Vector3(-0.41,0.33,0)*radius,at+Vector3(0.41,0.33,0)*radius,
		0.057*radius,tint)
	arc(at-Y*radius*0.09,X*radius*0.68,Y*radius*0.64,0.068*radius,tint,14,PI,PI)
	for s: int in SIDES:
		tri(at+Vector3(s*0.66,0.22,0)*radius,at+Vector3(s*0.40,-0.20,0)*radius,
			at+Vector3(s*0.88,-0.20,0)*radius,tint)


func wheel(at: Vector3, r: float, tint: Color) -> void:
	arc(at,X*r*0.75,Y*r*0.75,r*0.075,tint,22)
	for i in 8:
		var d := X*cos(i*PI/4.0)+Y*sin(i*PI/4.0)
		rod(at,at+d*r,r*0.046,tint,-1.0,7)
		ball(at+d*r,Vector3.ONE*r*0.076,tint,7)
	rod(at-Z*r*0.13,at+Z*r*0.14,r*0.23,GOLD,-1.0,14)


func life_ring(at: Vector3, r: float) -> void:
	cast(MOORINGS,"LifeRing",Transform3D(Basis.from_scale(Vector3.ONE*r),at))


func lantern(at: Vector3, size := 1.0) -> void:
	cast(MOORINGS,"Lantern",Transform3D(Basis.from_scale(Vector3.ONE*size),at))


static func sag(a: Vector3, b: Vector3, drop: float, t: float) -> Vector3:
	return a.lerp(b,t)-Y*(4.0*drop*t*(1.0-t))


func cable(a: Vector3, b: Vector3, drop: float, radius: float, tint: Color, n := 8) -> void:
	var start := a
	var steps := maxi(3,n >> 1) if low else n
	for i in range(1,steps+1):
		var end := sag(a,b,drop,float(i)/steps)
		rod(start,end,radius,tint,-1.0,6,false)
		start = end


func bunting(a: Vector3, b: Vector3, drop: float, count: int, size: float) -> void:
	cable(a,b,drop,0.018,CORD,count*2)
	for i in count:
		var top := sag(a,b,drop,(i+0.5)/count)
		var right := a.direction_to(b)*size*0.50
		var down := (-Y+Vector3(0.18,0,0.20)*sin(2.2*i))*size*1.17
		var mid := top+down*0.5
		var side := right.cross(down).normalized()*0.007
		match i%6:
			0:
				quad(top-right,top+right,top+right+down,top-right+down,RED)
				panel(mid+side,right,-down*0.093,WHITE)
				panel(mid+side*2.0,right*0.20,-down*0.50,WHITE)
			1:
				for row in 3:
					for col in 3:
						var p := top+right*((col-1)*0.6667)+down*((row+0.5)/3.0)
						panel(p,right/3.0,-down/6.0,BLUE if (row+col)%2 else WHITE)
			2:
				tri(top-right,top+right,top+right+down,YELLOW)
				tri(top-right,top+right+down,top-right+down,RED)
			3:
				panel(mid,right,-down*0.50,WHITE)
				panel(mid+side,right*0.44,-down*0.5,BLUE)
			4:
				for j in 5:
					panel(top+down*(0.1+j*0.2),right,-down*0.10,BLUE if j%2==0 else WHITE)
			_:
				tri(top-right,top+right,top+down*1.2,TEAL)
				tri(top-right*0.90,top+side+right*0.90,mid+side,IVORY)


# A physical control board, front bezel on z=0. Its local +Z points to
# the player. Labels are depth-tested, mounted on the back of the console.
func console(host: Node3D, location: Vector2, site: int) -> void:
	var prev := frame
	frame = Transform3D(Basis(Y,-PI*0.5 if site==2 else 0.0),xyz(location))
	var titles := ["GRAND DEPARTURES","FREIGHT YARD","LIGHTHOUSE ISLAND"]
	var tasks := ["BAGGAGE SORTER","CARGO CRANE","MAIL SKIFF"]
	var variant: String = ["Sorter","Freight","Helm"][site]
	art_instance(host,CONSOLE_SHELL,variant+"Shell",frame,variant)
	label(host,tasks[site],Vector3(0,0.61,-0.024),1.05,WHITE,Basis.IDENTITY,0.137)
	label(host,titles[site],Vector3(0,1.53,-0.569),0.98,WHITE,Basis.IDENTITY,0.157)
	for s: int in SIDES:
		for i in 2:
			var p := Vector3(s*(0.57+0.15*i),1.103,-0.18)
			drum(p,0.064,0.025,GOLD,10)
			drum(p+Y*0.025,0.046,0.023,LIGHT if i==0 else GLOW,10)
	if site==2:
		rod(Vector3(0,1.20,-0.59),Vector3(0,1.23,-0.135),0.095,BRASS)
		wheel(Vector3(0,1.235,-0.088),0.275,OAK)
	else:
		for s: int in (SIDES if site==1 else [0]):
			var o := Vector3(s*0.38,1.125,-0.29)
			drum(o,0.115,0.064,STEEL,14,0.078)
			var tip := o+Vector3(0.048*s,0.234,0.113)
			rod(o,tip,0.028,GOLD)
			ball(tip,Vector3.ONE*0.078,BLUE if s>0 else RED)
		if site==0:
			for i in 3:
				var p := Vector3((i-1)*0.46,1.17,-0.464)
				drum(p,0.076,0.033,GOLD,14)
				drum(p+Y*0.033,0.059,0.023,[GLOW,LIGHT,LAMP][i],14)
		else:
			var dial := Vector3(0,1.21,-0.422)
			rod(dial-Z*0.046,dial,0.164,BRASS,-1,20)
			rod(dial,dial+Z*0.013,0.136,LAMP,-1,20)
			beam(dial+Z*0.023,dial+Vector3(0.068,0.091,0.023),0.014,RED)
	# The illuminated sight stud coincides with the activation point.
	rod(Vector3(0,1.046,-0.092),Vector3(0,1.225,-0.047),0.047,BRASS)
	rod(Vector3(0,1.23,-0.086),Vector3(0,1.23,-0.007),0.056,INK,-1,16)
	rod(Vector3(0,1.23,-0.007),Vector3(0,1.23,0),0.038,LIGHT,-1,16)
	frame = prev


# One rock standing on its foot. Every kind fits the unit circle, so size.x
# and size.z are its reach. Commit it with _stone.
func rock(title: String, foot: Vector3, size: Vector3, turn: float, tint: Color) -> void:
	cast(ROCKS,title,Transform3D(Basis(Y,turn)*Basis.from_scale(size),foot),tint)
