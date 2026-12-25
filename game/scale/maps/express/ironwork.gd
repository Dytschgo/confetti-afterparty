extends RefCounted
## Bake static station details together, with one surface per finish per wing.
## All dimensions are metres. The front of a shop fitting is local +Z.
const Mould = preload("res://game/scale/maps/mould.gd")
const ENGINE = preload("res://assets/props/rebuild/express_locomotive.glb")
const COACH = preload("res://assets/props/rebuild/express_pullman.glb")
const KIT = preload("res://assets/props/rebuild/express_station_kit.glb")
const LAMPLIGHT = preload("res://game/scale/maps/express/lamplight.gdshader")
const PAINT := 0
const METAL := 1
const GLOW := 2
const FAR := 3
const GLASS := 4
const FLAME := 5
const INK := Color("111327")
const PINE := Color("103944")
const JADE := Color("157572")
const BRASS := Color("e79335")
const HONEY := Color("ffce72")
const AMBER := Color("ff9129")
const LAMP := Color("ffdb8a")
const MINT := Color("64ffcb")
const WINE := Color("5d152e")
const RUBY := Color("ca2548")
const ICE := Color("a8c7ec")
const BLUE := Color("35567f")

var low: bool
var frame := Transform3D.IDENTITY
var _surfaces: Array[SurfaceTool] = []
var _materials: Array[Material] = []
var _used := PackedByteArray()
var _stamps := [[],[],[],[],[],[]]
var _lanterns: Array = []

func _init(simple: bool) -> void:
	low = simple
	for i in 5:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.metallic = 0.52 if i == METAL else 0.03
		m.roughness = 0.26 if i == METAL else 0.66
		if i == FAR or i == GLOW:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if i == GLASS:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_color.a = 0.105
		_materials.append(m)
	var flame := ShaderMaterial.new()
	flame.shader = LAMPLIGHT
	_materials.append(flame)
	for i in _materials.size():
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces.append(surface)
		_used.append(0)

func mount(parent: Node3D, art: PackedScene, title: String, at: Vector3, scale_factor := 1.0) -> Node3D:
	var prop := art.instantiate() as Node3D
	prop.name = title
	prop.transform = frame*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale_factor),at)
	if prop is MeshInstance3D:
		(prop as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for part in prop.find_children("*","MeshInstance3D",true,false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(prop)
	return prop

static func meshes(scene: PackedScene) -> Dictionary:
	var model := scene.instantiate()
	var found := {}
	for part in model.find_children("*","MeshInstance3D",true,false):
		found[String(part.name)] = (part as MeshInstance3D).mesh
	model.free()
	return found

func _finish(paint: BaseMaterial3D) -> int:
	if paint.resource_name == "Lantern glass":
		return FLAME
	if paint.emission_enabled and paint.emission_energy_multiplier > 1.0:
		return GLOW
	return METAL if paint.metallic > 0.4 else PAINT

# Fold a Blender part into the current batches: its colours become vertex
# colours, so a whole exhibit still draws once per finish.
func stamp(model: Mesh, at := Transform3D.IDENTITY, tint := Color.TRANSPARENT) -> void:
	for i in model.get_surface_count():
		var paint := model.surface_get_material(i) as BaseMaterial3D
		var kind := _finish(paint)
		var data := Mould.arrays(model,i)
		var colors := PackedColorArray()
		colors.resize((data[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		colors.fill(tint if tint.a > 0.0 and kind == FLAME else paint.albedo_color)
		var plain := []
		plain.resize(Mesh.ARRAY_MAX)
		for channel: int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_INDEX]:
			plain[channel] = data[channel]
		plain[Mesh.ARRAY_COLOR] = colors
		_stamps[kind].append([Mould.from(plain),frame*at])

# The same folding for a part that is repeated as a MultiMesh. Whatever
# the current batches already hold stays for the next bake.
func fused(model: Mesh) -> Mesh:
	var held := [frame,_stamps,_used.duplicate()]
	frame = Transform3D.IDENTITY
	_stamps = [[],[],[],[],[],[]]
	_used.fill(0)
	stamp(model)
	var mesh := _commit()
	frame = held[0]
	_stamps = held[1]
	_used = held[2]
	return mesh

func repeat(parent: Node3D, title: String, mesh: Mesh, places: Array) -> void:
	if places.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i,places[i])
	var part := MultiMeshInstance3D.new()
	part.name = title
	part.multimesh = many
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)

func _commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for layer: Array in _layers():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,layer[0])
		mesh.surface_set_material(mesh.get_surface_count()-1,layer[1])
	return mesh

# The corners and the finish of each layer in use. Starts a new batch.
func _layers() -> Array:
	var layers := []
	for layer in _surfaces.size():
		var batch := _surfaces[layer] if _used[layer] else SurfaceTool.new()
		if _used[layer]:
			batch.index()
		elif _stamps[layer].is_empty():
			continue
		for part: Array in _stamps[layer]:
			batch.append_from(part[0],0,part[1])
		_stamps[layer].clear()
		layers.append([batch.commit_to_arrays(),_materials[layer]])
		if _used[layer]:
			batch.clear()
			batch.begin(Mesh.PRIMITIVE_TRIANGLES)
			_used[layer] = 0
	return layers

# Exhibits full of small parts thin out with distance.
static func _thinned(layers: Array) -> ArrayMesh:
	var source := ImporterMesh.new()
	for layer: Array in layers:
		source.add_surface(Mesh.PRIMITIVE_TRIANGLES,layer[0],[],{},layer[1])
	source.generate_lods(25,60,[])
	return source.get_mesh()

func bake(parent: Node3D, title: String, thin := false) -> MeshInstance3D:
	var unlit: bool = _used[PAINT] == 0 and _used[METAL] == 0 and _stamps[PAINT].is_empty() and _stamps[METAL].is_empty()
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = _thinned(_layers()) if thin else _commit()
	if unlit or low:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	frame = Transform3D.IDENTITY
	return part

# Accept a counterclockwise perimeter as seen from outside. Godot faces
# clockwise triangles, hence the reversed vertex order in both helpers.
func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, kind := PAINT) -> void:
	var s := _surfaces[kind]
	_used[kind] = 1
	s.set_color(tint)
	s.set_normal(frame.basis * (b-a).cross(d-a).normalized())
	var v0 := frame * a
	var v1 := frame * b
	var v2 := frame * c
	var v3 := frame * d
	s.add_vertex(v0)
	s.add_vertex(v2)
	s.add_vertex(v1)
	s.add_vertex(v0)
	s.add_vertex(v3)
	s.add_vertex(v2)

func tri(a: Vector3, b: Vector3, c: Vector3, tint: Color, kind := PAINT) -> void:
	var s := _surfaces[kind]
	_used[kind] = 1
	s.set_color(tint)
	s.set_normal(frame.basis * (b-a).cross(c-a).normalized())
	s.add_vertex(frame * a)
	s.add_vertex(frame * c)
	s.add_vertex(frame * b)

func panel(at: Vector3, u: Vector3, v: Vector3, tint: Color, kind := PAINT) -> void:
	face(at-u-v, at+u-v, at+u+v, at-u+v, tint, kind)

func box(at: Vector3, size: Vector3, tint: Color, kind := PAINT, basis := Basis.IDENTITY) -> void:
	var u := basis.x * (size.x * 0.5)
	var v := basis.y * (size.y * 0.5)
	var w := basis.z * (size.z * 0.5)
	panel(at+w, u, v, tint, kind)
	panel(at-w, -u, v, tint, kind)
	panel(at+u, -w, v, tint, kind)
	panel(at-u, w, v, tint, kind)
	panel(at+v, u, -w, tint, kind)
	panel(at-v, u, w, tint, kind)

func beam(a: Vector3, b: Vector3, width: float, depth: float, tint: Color, kind := METAL) -> void:
	var dx := b-a
	var x := dx.normalized()
	var z := x.cross(Vector3.BACK if absf(x.y) > 0.999 else Vector3.UP).normalized()
	box((a+b)*0.5, Vector3(dx.length()+0.006,width,depth), tint, kind, Basis(x,z.cross(x),z))

# Positive Y axis. Allow a tapered cap for lamp glass, finials and spires.
func drum(at: Vector3, bottom: float, height: float, tint: Color, kind := METAL, sides := 10,
		top := -1.0, basis := Basis.IDENTITY, closed := true) -> void:
	var r := bottom if top < 0.0 else top
	var south := at - basis.y * (height*0.5)
	var north := at + basis.y * (height*0.5)
	var a := basis.x
	for i in range(1,sides+1):
		var theta := TAU*float(i)/float(sides)
		var b := basis.x*cos(theta) + basis.z*sin(theta)
		var sa := south+a*bottom
		var sb := south+b*bottom
		var na := north+a*r
		var nb := north+b*r
		if r > 0.0001:
			face(sa,na,nb,sb,tint,kind)
		else:
			tri(sa,north,sb,tint,kind)
		if closed:
			tri(south,sa,sb,tint,kind)
			if r > 0.0001:
				tri(north,nb,na,tint,kind)
		a = b

func arc(at: Vector3, axis: Vector3, rise: Vector3, first: float, last: float, segments: int,
		width: float, depth: float, tint: Color, kind := METAL) -> void:
	var a := at + axis*cos(first) + rise*sin(first)
	for i in range(1,segments+1):
		var t := lerpf(first,last,float(i)/float(segments))
		var b := at + axis*cos(t) + rise*sin(t)
		beam(a,b,width,depth,tint,kind)
		a = b

# Thin flush track and floor inlays are each a single quad, never a solid.
func line(a: Vector3, b: Vector3, width: float, tint: Color, kind := METAL) -> void:
	var side := Vector3.UP.cross(b-a).normalized() * width * 0.5
	face(a-side,b-side,b+side,a+side,tint,kind)

func ring(at: Vector3, rx: float, rz: float, width: float, tint: Color, kind := METAL, count := 48) -> void:
	var r := Vector3(rx,0,rz)
	var delta := Vector3(width*0.5,0,width*0.5)
	var a := Vector3.RIGHT
	for i in range(1,count+1):
		var theta := TAU*float(i)/float(count)
		var b := Vector3(cos(theta),0,sin(theta))
		face(at+a*(r-delta),at+b*(r-delta),at+b*(r+delta),at+a*(r+delta),tint,kind)
		a = b

func signboard(parent: Node3D, words: String, at: Vector3, pixels: float, tint := LAMP) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.font_size = 56
	label.outline_size = 0
	label.modulate = tint
	label.double_sided = false
	label.pixel_size = pixels
	label.transform = frame * Transform3D(Basis.IDENTITY,at)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)
	return label

# Rail and column lamps repeat one Blender lantern, .61 m tall from its foot.
func lantern(base: Vector3, scale_factor := 1.0) -> void:
	_lanterns.append(frame*Transform3D(Basis.from_scale(Vector3.ONE*scale_factor),base))

func light_lanterns(parent: Node3D) -> void:
	repeat_wings(parent,"Lanterns",fused(meshes(KIT)["StationLantern"]),_lanterns)
	_lanterns.clear()

# One MultiMesh per wing, so a view skips the wings behind the traveller.
func repeat_wings(parent: Node3D, title: String, mesh: Mesh, places: Array) -> void:
	var wings := {}
	for at: Transform3D in places:
		var p := at.origin
		var wing := "West" if p.x < -12.5 else ("Hall" if p.x < 12.5 else ("East" if p.z < 4.7 else "Summit"))
		if not wings.has(wing):
			wings[wing] = []
		wings[wing].append(at)
	for wing: String in wings:
		repeat(parent,title+wing,mesh,wings[wing])

func pillar(base: Vector3, height: float, width := 0.19) -> void:
	var count := 8 if low else 12
	drum(base+Vector3.UP*height*0.5,width,height,PINE,METAL,count,width*0.86)
	drum(base+Vector3.UP*0.37,width*1.34,0.74,JADE,METAL,count,width*1.21)
	drum(base+Vector3.UP*(height-0.32),width*0.94,0.62,JADE,METAL,count,width*1.82)
	for h: float in [0.10,0.74,height-0.64,height-0.10]:
		drum(base+Vector3.UP*h,width*(1.77 if h > height-0.3 else 1.39),0.102,BRASS,METAL,count)
	if not low:
		for j in 6:
			var offset := Vector3.RIGHT.rotated(Vector3.UP,j*TAU/6.0)*width
			beam(base+offset+Vector3.UP*0.81,base+offset*0.88+Vector3.UP*(height-0.65),0.024,0.023,Color("43928b"))

func crest(at: Vector3, size: float) -> void:
	# A recurring winged diamond appears on the cases, piers and clock.
	var x := Vector3.RIGHT*size
	var y := Vector3.UP*size
	var z := Vector3.BACK*0.009
	face(at-y,at+x,at+y,at-x,HONEY,METAL)
	face(at-y*0.6+z,at+x*0.6+z,at+y*0.6+z,at-x*0.6+z,PINE,PAINT)
	for side: int in [-1,1]:
		for i in 3:
			var a := at+x*side*(1.06-i*0.20)+y*(0.20-0.26*i)
			beam(a,a+x*side*(1.55-0.21*i)+y*0.38,0.115*size,0.035,HONEY)

func filigree(a: Vector3, b: Vector3, drop: Vector3, bays: int, tint := HONEY, pendants := false) -> void:
	# One cast-iron valance shared by the siding parapets and the chalet
	# gable: twin rails, a Warren zigzag and a rosette in every bay.
	beam(a,b,0.055,0.06,tint)
	beam(a+drop,b+drop,0.045,0.05,tint)
	var span := (b-a)/float(bays)
	var u := span.normalized()
	var r := (drop-u*drop.dot(u)).normalized()
	var radius := minf(span.length(),drop.length())*0.26
	for i in bays:
		var top := a+span*float(i)
		if i%2 == 0:
			beam(top,top+span+drop,0.03,0.035,tint)
		else:
			beam(top+drop,top+span,0.03,0.035,tint)
		if not low:
			arc(top+span*0.5+drop*0.5,u*radius,r*radius,0,TAU,8,0.024,0.03,tint)
	for i in bays+1:
		var node := a+span*float(i)+drop
		if pendants and (not low or i%2 == 0):
			drum(node+Vector3.DOWN*0.07,0.032,0.14,tint,METAL,6,0.0,Basis(Vector3.RIGHT,PI))

func bouquet(at: Vector3, phase: float) -> void:
	# Overhanging ferns and jewel pansies, in the +Z direction of the sill.
	var colors := [Color("fb5796"),Color("ffdc86"),Color("cb2665"),Color("e1abfc")]
	var count := 7 if low else 14
	box(at-Vector3.UP*0.142,Vector3(0.78,0.224,0.277),JADE,METAL)
	box(at-Vector3.UP*0.055,Vector3(0.837,0.057,0.311),BRASS,METAL)
	for i in count:
		var t := float(i)*2.4+phase
		var tip := at+Vector3(cos(t)*0.394,0.21*sin(t*0.54),0.17+0.13*sin(t))
		if i%3 == 0:
			tip.y -= 0.521
			tip.z += 0.237
		var stem := at+Vector3(0,0.067,0.161)
		var leaf := stem.lerp(tip,0.57)+Vector3.RIGHT*0.109
		tri(stem,leaf,tip,Color("66aa51"))
		tri(stem,tip,leaf,Color("368056"))
		var tint: Color = colors[i%colors.size()]
		for petal in 5:
			var a := t+TAU*float(petal)/5.0
			var axis := Vector3(cos(a),sin(a),0)
			var across := Vector3.BACK.cross(axis)
			face(tip,tip+axis*0.061-across*0.042,tip+axis*0.11,tip+axis*0.061+across*0.042,tint)
		var center := tip+Vector3.BACK*0.009
		panel(center,Vector3.RIGHT*0.024,Vector3.UP*0.024,HONEY,GLOW)
