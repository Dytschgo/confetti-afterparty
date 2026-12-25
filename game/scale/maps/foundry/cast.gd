extends RefCounted
## Indexed, room-local castings. Parts are flushed by camera region or moving
## joint, never by bolt, tile, lamp or pane. All input colours are sRGB.
const Mould = preload("res://game/scale/maps/mould.gd")
const FINISH = preload("res://game/scale/maps/foundry/enamel.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const INK := Color("19172722")
const STONE := Color("50394b22")
const ROCK := Color("3a2e4522")
const BRICK := Color("bd553c22")
const IVORY := Color("f3d6b222")
const GREEN := Color("0b555c61")
const TEAL := Color("13817d65")
const BLUE := Color("273b5261")
const STEEL := Color("6778907d")
const OXIDE := Color("823c3378")
const COPPER := Color("d2663d83")
const BRONZE := Color("ab572783")
const GOLD := Color("ef993c88")
const EDGE := Color("ffda8a88")
const RED := Color("db253688")
const GLASS := Color("16c5ddc2")
const HONEY := Color("ff8a17c2")
const ROSE := Color("ea246ac2")
const INDIGO := Color("5253dec2")
const MINT := Color("53ffe5ff")
const HOT := Color("ff6b15ff")
const AMBER := Color("ffbd37ff")
const PEARL := Color("fff1bdff")
const WARM := Color("ffa660ff")
const GLAZE := """
shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never;
void fragment() {
	float edge = pow(1.0-clamp(abs(dot(VIEW,NORMAL)),0.,1.),3.);
	vec3 r = reflect(-VIEW,NORMAL);
	float streak = smoothstep(.91,.995,sin(8.0*r.x+3.0*r.y));
	vec3 colour = mix(COLOR.rgb, vec3(.99,.98,.92), .19+.51*streak);
	ALBEDO = OUTPUT_IS_SRGB ? colour : pow(colour,vec3(2.2));
	ALPHA = .095+edge*.35+streak*.12;
}
"""
const HALO := """
shader_type spatial;
render_mode blend_add, cull_disabled, unshaded, depth_draw_never, fog_disabled;
void fragment() {
	float r2 = dot(UV,UV);
	vec3 dye = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
	ALBEDO = dye;
	ALPHA = max(0.,exp(-4.8*r2)-.009)*COLOR.a;
}
"""

var low: bool
var frame := Transform3D.IDENTITY
var _paint := ShaderMaterial.new()
var _shade := StandardMaterial3D.new()
var _panes := ShaderMaterial.new()
var _flare := ShaderMaterial.new()
var _p := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _ix := PackedInt32Array()
var _uv := PackedVector2Array()
var _halos: Array[Transform3D] = []
var _tints: Array[Color] = []

func _init(simple: bool) -> void:
	low = simple
	_paint.shader = FINISH
	_paint.set_shader_parameter(&"detailed",not low)
	_shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shade.vertex_color_use_as_albedo = true
	_shade.vertex_color_is_srgb = true
	_shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not low:
		_panes.shader = Shader.new()
		_panes.shader.code = GLAZE
		_flare.shader = Shader.new()
		_flare.shader.code = HALO

func install(parent: Node3D, title: String, finish: Material = null) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _p
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_INDEX] = _ix
	if not _uv.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = _uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,finish if finish else _paint)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.name = title
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	_p = PackedVector3Array()
	_n = PackedVector3Array()
	_c = PackedColorArray()
	_ix = PackedInt32Array()
	_uv = PackedVector2Array()
	frame = Transform3D.IDENTITY
	return part

# Blender parts by node name.
static func meshes(scene: PackedScene) -> Dictionary:
	var model := scene.instantiate()
	var found := {}
	for part in model.find_children("*","MeshInstance3D",true,false):
		found[String(part.name)] = (part as MeshInstance3D).mesh
	model.free()
	return found

# Pour a Blender part into the current batch, so a whole assembly still costs
# one draw. Its materials turn into the same finish codes as the colours above.
func cast(mesh: Mesh, at := Transform3D.IDENTITY) -> void:
	var pose := frame*at
	var turned := Transform3D(pose.basis.orthonormalized(),Vector3.ZERO)
	for i in mesh.get_surface_count():
		var arrays := Mould.arrays(mesh,i)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var paint := mesh.surface_get_material(i) as StandardMaterial3D
		var dye := Color(paint.albedo_color,STONE.a)
		if paint.emission_energy_multiplier>1.0:
			dye.a = PEARL.a
		elif paint.roughness<.17:
			dye.a = GLASS.a
		elif paint.metallic>.2:
			dye.a = GOLD.a
		var tints := PackedColorArray()
		tints.resize(points.size())
		tints.fill(dye)
		var first := _p.size()
		_p.append_array(pose*points)
		_n.append_array(turned*normals)
		_c.append_array(tints)
		for k: int in arrays[Mesh.ARRAY_INDEX]:
			_ix.append(first+k)

func glass(parent: Node3D, title: String) -> void:
	install(parent,title,_panes)

func distant(parent: Node3D, title: String) -> MeshInstance3D:
	return install(parent,title,_shade)

func _vertex(p: Vector3, n: Vector3, dye: Color) -> void:
	_p.append(frame*p)
	_n.append(frame.basis*n)
	_c.append(dye)

# Input perimeters turn counter-clockwise when viewed from outside. Reverse
# the triangles for Godot's clockwise front face while keeping smooth normals.
func _face(a: int, b: int, c: int, d: int) -> void:
	_ix.append(a)
	_ix.append(c)
	_ix.append(b)
	_ix.append(a)
	_ix.append(d)
	_ix.append(c)

func tri(a: Vector3, b: Vector3, c: Vector3, dye: Color) -> void:
	var normal := (b-a).cross(c-a).normalized()
	var i := _p.size()
	_vertex(a,normal,dye)
	_vertex(b,normal,dye)
	_vertex(c,normal,dye)
	_ix.append(i)
	_ix.append(i+2)
	_ix.append(i+1)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, dye: Color) -> void:
	var normal := (c-a).cross(d-b).normalized()
	var i := _p.size()
	_vertex(a,normal,dye)
	_vertex(b,normal,dye)
	_vertex(c,normal,dye)
	_vertex(d,normal,dye)
	_face(i,i+1,i+2,i+3)

func panel(at: Vector3, u: Vector3, v: Vector3, dye: Color) -> void:
	quad(at-u-v,at+u-v,at+u+v,at-u+v,dye)

func box(at: Vector3, size: Vector3, dye: Color, axes := Basis.IDENTITY) -> void:
	var x := axes.x*size.x*.5
	var y := axes.y*size.y*.5
	var z := axes.z*size.z*.5
	panel(at+x,y,z,dye)
	panel(at-x,z,y,dye)
	panel(at+y,z,x,dye)
	panel(at-y,x,z,dye)
	panel(at+z,x,y,dye)
	panel(at-z,y,x,dye)

func beam(a: Vector3, b: Vector3, width: float, dye: Color, height := 0.0) -> void:
	var delta := b-a
	var axis := delta.normalized()
	var x := (Y if absf(axis.y)<.995 else X).cross(axis).normalized()
	var h := width if height<=0.0 else height
	box((a+b)*.5,Vector3(width,h,delta.length()+.004),dye,Basis(x,axis.cross(x),axis))

func strip(a: Vector3, b: Vector3, width: float, dye: Color, normal := Y) -> void:
	var edge := normal.cross(b-a).normalized()*width*.5
	quad(a-edge,b-edge,b+edge,a+edge,dye)

# Flat band or annular sector. The two vectors include the radii.
func arc(at: Vector3, u: Vector3, v: Vector3, width: float, dye: Color,
		start := 0.0, span := TAU, steps := 48) -> void:
	var count := maxi(3,roundi(steps*.64)) if low else steps
	var p := u*cos(start)+v*sin(start)
	for i in count:
		var t := start+span*(i+1)/count
		var q := u*cos(t)+v*sin(t)
		var a := p.normalized()*width*.5
		var b := q.normalized()*width*.5
		quad(at+p-a,at+p+a,at+q+b,at+q-b,dye)
		p = q

# A tapered cylinder with shared side vertices. Caps have flat end normals.
func rod(a: Vector3, b: Vector3, radius: float, dye: Color, sides := 12,
		tip := -1.0, caps := true) -> void:
	var axis := a.direction_to(b)
	var u := axis.cross(Y if absf(axis.y)<.96 else X).normalized()
	var v := axis.cross(u)
	var end_radius := radius if tip<0.0 else tip
	var taper := (radius-end_radius)/maxf(.00001,a.distance_to(b))
	var count := maxi(5,roundi(sides*.66)) if low else sides
	var first := _p.size()
	for i in count:
		var angle := TAU*i/count
		var ray := u*cos(angle)+v*sin(angle)
		var normal := (ray+axis*taper).normalized()
		_vertex(a+ray*radius,normal,dye)
		_vertex(b+ray*end_radius,normal,dye)
	for i in count:
		var j := first+i*2
		var k := first+((i+1)%count)*2
		_face(j,k,k+1,j+1)
	if not caps:
		return
	for end in 2:
		var r := end_radius if end==1 else radius
		if r<.00001:
			continue
		var center := b if end==1 else a
		var normal := axis if end==1 else -axis
		var rim := _p.size()
		for i in count:
			var angle := TAU*i/count
			_vertex(center+(u*cos(angle)+v*sin(angle))*r,normal,dye)
		for i in range(1,count-1):
			_ix.append(rim)
			_ix.append(rim+i+end)
			_ix.append(rim+i+1-end)

func disc(at: Vector3, radius: float, height: float, dye: Color, sides := 24, axis := Y) -> void:
	rod(at-axis*height*.5,at+axis*height*.5,radius,dye,sides)

# A smooth pipe bend, a wheel rim or an elliptical arch. The outside of the
# tube comes from the local tangent, so elliptical arches have even gauge.
func hoop(at: Vector3, u: Vector3, v: Vector3, gauge: float, dye: Color,
		start := 0.0, span := TAU, steps := 36, sides := 7) -> void:
	var count := maxi(3,roundi(steps*.67)) if low else steps
	var facets := maxi(4,sides-2) if low else sides
	var axis := u.cross(v).normalized()
	for i in count+1:
		var t := start+span*i/count
		var center := at+u*cos(t)+v*sin(t)
		var radial := (v*cos(t)-u*sin(t)).cross(axis).normalized()
		var first := _p.size()
		for j in facets:
			var theta := TAU*j/facets
			var n := radial*cos(theta)+axis*sin(theta)
			_vertex(center+n*gauge,n,dye)
		if i==0:
			continue
		for j in facets:
			var a := first+j
			var b := first+(j+1)%facets
			_face(a-facets,a,b,b-facets)

# Profile points are (radius, height) from bottom to top. A change of
# material at every shoulder is cheap and keeps turned highlights sharp.
func turn(at: Vector3, profile: Array, colours: Array, steps := 24, axes := Basis.IDENTITY) -> void:
	var count := maxi(5,roundi(steps*.67)) if low else steps
	for j in range(1,profile.size()):
		var a: Vector2 = profile[j-1]
		var b: Vector2 = profile[j]
		var slope := b-a
		var color: Color = colours[(j-1)%colours.size()]
		var first := _p.size()
		for i in count:
			var t := TAU*i/count
			var ray := axes.x*cos(t)+axes.z*sin(t)
			var normal := (ray*slope.y-axes.y*slope.x).normalized()
			_vertex(at+ray*a.x+axes.y*a.y,normal,color)
			_vertex(at+ray*b.x+axes.y*b.y,normal,color)
		for i in count:
			var p := first+i*2
			var q := first+((i+1)%count)*2
			_face(p,p+1,q+1,q)

func ball(at: Vector3, radii: Vector3, dye: Color, steps := 12, rows := 7) -> void:
	var count := maxi(5,roundi(steps*.67)) if low else steps
	var levels := maxi(4,roundi(rows*.65)) if low else rows
	for j in levels+1:
		var phi := PI*(float(j)/levels-.5)
		var first := _p.size()
		for i in count:
			var angle := TAU*i/count
			var ray := Vector3(cos(angle)*cos(phi),sin(phi),sin(angle)*cos(phi))
			_vertex(at+ray*radii,(ray/radii).normalized(),dye)
		if j==0:
			continue
		for i in count:
			var a := first+i
			var b := first+(i+1)%count
			_face(a-count,a,b,b-count)

# Embossed solar insignia. Two differently lit facets form each tapered ray.
func sun(at: Vector3, radius: float, u := X, v := Y, rays := 12) -> void:
	var axis := u.cross(v).normalized()
	for i in rays:
		var angle := TAU*i/rays
		var r := (u*cos(angle)+v*sin(angle))*radius
		var s := (v*cos(angle)-u*sin(angle))*radius*.107
		var foot := at+r*.30
		var tip := at+r*(1.0 if i%2==0 else .78)
		var crest := at+r*.47+axis*radius*.086
		tri(foot-s,tip,crest,EDGE)
		tri(crest,tip,foot+s,GOLD)
		tri(foot-s,crest,foot+s,BRONZE)
	disc(at+axis*radius*.039,radius*.363,radius*.078,BRONZE,24,axis)
	disc(at+axis*radius*.083,radius*.326,radius*.042,EDGE,24,axis)
	disc(at+axis*radius*.107,radius*.282,radius*.048,GOLD,24,axis)

func jewel(at: Vector3, radius: float, dye := MINT) -> void:
	var u := X*radius
	var v := Y*radius
	quad(at-u,at-v,at+u,at+v,GOLD)
	var q := at+Z*.009
	quad(q-u*.74,q-v*.74,q+u*.74,q+v*.74,GREEN)
	var p := q+Z*.005
	quad(p-u*.53,p-v*.53,p+u*.53,p+v*.53,dye)

func label(parent: Node3D, title: String, at: Vector3, size: float, ink := PEARL) -> void:
	var signboard := Label3D.new()
	signboard.name = title.replace(" ","")+"Plate"
	signboard.text = title
	signboard.pixel_size = size
	signboard.font_size = 64
	signboard.outline_size = 3
	signboard.modulate = Color(ink,1.0)
	signboard.double_sided = false
	signboard.transform = frame*Transform3D(Basis.IDENTITY,at)
	signboard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(signboard)

func lamp(parent: Node3D, at: Vector3, dye: Color, reach: float, energy: float) -> void:
	var bulb := OmniLight3D.new()
	bulb.position = frame*at
	bulb.light_color = Color(dye,1.0)
	bulb.light_energy = energy
	bulb.omni_range = reach
	bulb.omni_attenuation = 1.08
	bulb.light_specular = .56
	bulb.shadow_enabled = false
	parent.add_child(bulb)

# Local additive falloff for hot metal. All halos in the room share a draw,
# respect the depth buffer and stay fixed in their own plane in reduced mode.
func glow(center: Vector3, u: Vector3, v: Vector3, dye: Color, strength: float) -> void:
	if low:
		return
	_halos.append(frame*Transform3D(Basis(u,v,u.cross(v).normalized()),center))
	_tints.append(Color(dye,strength))

func install_glow(parent: Node3D) -> void:
	if _halos.is_empty():
		return
	for i in _halos.size():
		var t := _halos[i]
		quad(t.origin-t.basis.x-t.basis.y,t.origin+t.basis.x-t.basis.y,
			t.origin+t.basis.x+t.basis.y,t.origin-t.basis.x+t.basis.y,_tints[i])
		_uv.append(Vector2(-1,-1))
		_uv.append(Vector2(1,-1))
		_uv.append(Vector2(1,1))
		_uv.append(Vector2(-1,1))
	install(parent,"MoltenLight",_flare)
	_halos.clear()
	_tints.clear()
