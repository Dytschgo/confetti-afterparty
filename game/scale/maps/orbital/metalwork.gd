extends RefCounted
## All opaque joinery in a stationary or moving assembly shares a draw.
## Vertex alpha selects the finish, so a lantern and its brass cage can
## share an opaque mesh even where the parts overlap. The Blender castings in
## scripts/blender/polish_orbital.py carry the same alphas, plus one for opal.
const NIGHT := Color("111c3422")
const INK := Color("1c2f5022")
const BLUE := Color("36597722")
const ENAMEL := Color("15717c22")
const PEARL := Color("d7e3e422")
const COPPER := Color("a2664288")
const BRASS := Color("e7ad6388")
const EDGE := Color("ffdf9b88")
const STEEL := Color("89a7bf88")
const ICE := Color("6de7f4ff")
const HONEY := Color("ffc779ff")
const MILK := Color("fff4daff")
const LIGHT := """
shader_type spatial;
void fragment() {
	// Edge samples extrapolate a painted gradient below zero.
	vec3 paint = max(COLOR.rgb, vec3(0.));
	vec3 dye = OUTPUT_IS_SRGB ? paint : pow(paint, vec3(2.2));
	float lamp = step(0.84, COLOR.a);
	float opal = step(0.66, COLOR.a) - lamp;
	float metal = step(0.40, COLOR.a) - opal - lamp;
	// Lit from within: full at the middle, falling away to a coloured rim.
	float heart = clamp(dot(NORMAL,VIEW),0.0,1.0);
	ALBEDO = dye * (1. - 0.77 * lamp - 0.35 * opal);
	METALLIC = 0.10 + 0.48 * metal;
	ROUGHNESS = 0.52 - 0.31 * metal - 0.15 * lamp - 0.32 * opal;
	vec3 sky = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL),0.0)).xyz;
	float gleam = 1.0 - smoothstep(.015,.135,abs(sky.y-.39+.21*sky.z));
	EMISSION = dye * (0.055 + (.17 + .37*gleam) * metal + 0.88 * lamp);
	EMISSION += opal * mix(dye * dye * 0.34, dye * 0.98, heart * heart);
}
"""
var _finish := ShaderMaterial.new()
var _mesh := SurfaceTool.new()
var _low: bool

func _init(low: bool) -> void:
	_low = low
	_finish.shader = Shader.new()
	_finish.shader.code = LIGHT
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)

func attach(parent: Node3D, title: StringName, paint: Material = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = _mesh.commit()
	part.material_override = paint if paint else _finish
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	_mesh.clear()
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	return part

static func meshes(scene: PackedScene) -> Dictionary:
	var model := scene.instantiate()
	var found := {}
	for part in model.find_children("*","MeshInstance3D",true,false):
		found[String(part.name)] = (part as MeshInstance3D).mesh
	model.free()
	return found

## A Blender casting in the hall's shared finish.
func cast(parent: Node3D, title: String, mesh: Mesh, place: Transform3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh
	part.material_override = _finish
	part.transform = place
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

## One draw for every copy. Without a paint the mesh keeps its own materials.
static func repeat(parent: Node3D, title: String, mesh: Mesh, places: Array, paint: Material = null) -> void:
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
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)

func castings(parent: Node3D, title: String, mesh: Mesh, places: Array) -> void:
	repeat(parent,title,mesh,places,_finish)

func triangle(a: Vector3, b: Vector3, c: Vector3, dye: Color) -> void:
	_mesh.set_color(dye)
	_mesh.set_normal((b - a).cross(c - a).normalized())
	_mesh.add_vertex(a)
	_mesh.add_vertex(c)
	_mesh.add_vertex(b)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, dye: Color) -> void:
	_mesh.set_color(dye)
	_mesh.set_normal((c - a).cross(d - b).normalized())
	_mesh.add_vertex(a)
	_mesh.add_vertex(c)
	_mesh.add_vertex(b)
	_mesh.add_vertex(a)
	_mesh.add_vertex(d)
	_mesh.add_vertex(c)

func panel(at: Vector3, u: Vector3, v: Vector3, dye: Color) -> void:
	quad(at-u-v, at+u-v, at+u+v, at-u+v, dye)

func box(at: Vector3, size: Vector3, dye: Color, axes := Basis.IDENTITY) -> void:
	var x := axes.x * size.x * 0.5
	var y := axes.y * size.y * 0.5
	var z := axes.z * size.z * 0.5
	panel(at+x, y, z, dye)
	panel(at-x, z, y, dye)
	panel(at+y, z, x, dye)
	panel(at-y, x, z, dye)
	panel(at+z, x, y, dye)
	panel(at-z, y, x, dye)

func beam(a: Vector3, b: Vector3, width: float, dye: Color, depth := 0.0) -> void:
	var axis := a.direction_to(b)
	var up := Vector3.RIGHT if absf(axis.y) > 0.97 else Vector3.UP
	box((a+b)*0.5, Vector3(width, depth if depth > 0.0 else width, a.distance_to(b)+0.008),
			dye, Basis.looking_at(axis, up))

# A bar with chamfered edges between two mitred corners. The mitres are the
# sideways directions of both end cuts, so neighbouring bars share an edge.
func rail(a: Vector3, b: Vector3, from: Vector3, to: Vector3, width: float, height: float,
		dye: Color, open := false, shut := false) -> void:
	var w := width*0.5
	var h := height*0.5
	var c := minf(w,h)*0.5
	var outline: Array[Vector2] = [Vector2(w,-h+c),Vector2(w,h-c),Vector2(w-c,h),Vector2(-w+c,h),
		Vector2(-w,h-c),Vector2(-w,-h+c),Vector2(-w+c,-h),Vector2(w-c,-h)]
	for i in outline.size():
		var p := outline[i-1]
		var q := outline[i]
		quad(a+from*p.x+Vector3.UP*p.y, a+from*q.x+Vector3.UP*q.y,
			b+to*q.x+Vector3.UP*q.y, b+to*p.x+Vector3.UP*p.y, dye)
		if open:
			triangle(a,a+from*q.x+Vector3.UP*q.y,a+from*p.x+Vector3.UP*p.y,dye)
		if shut:
			triangle(b,b+to*p.x+Vector3.UP*p.y,b+to*q.x+Vector3.UP*q.y,dye)

# Revolved sections around local Y. Exterior profiles run from bottom to
# top, so an inward step makes an upward-facing shoulder.
func turn(at: Vector3, profile: Array, dyes: Array, n: int, axes := Basis.IDENTITY) -> void:
	var count := maxi(6, n * 2 / 3) if _low else n
	var a := axes.x
	for i in count:
		var angle := TAU*(i+1)/count
		var b := axes.x*cos(angle) + axes.z*sin(angle)
		for j in dyes.size():
			var start: Vector2 = profile[j]
			var stop: Vector2 = profile[j+1]
			var p := at + axes.y*start.y
			var q := at + axes.y*stop.y
			if start.x == 0.0:
				triangle(p, q+a*stop.x, q+b*stop.x, dyes[j])
			elif stop.x == 0.0:
				triangle(p+a*start.x, q, p+b*start.x, dyes[j])
			else:
				quad(p+a*start.x, q+a*stop.x, q+b*stop.x, p+b*start.x, dyes[j])
		a = b

func ring(at: Vector3, radius: float, width: float, height: float, dye: Color,
		axes := Basis.IDENTITY, n := 48) -> void:
	var outer := radius + width * 0.5
	var inner := radius - width * 0.5
	var h := height * 0.5
	turn(at, [Vector2(outer,-h),Vector2(outer,h),Vector2(inner,h),
			Vector2(inner,-h),Vector2(outer,-h)], [dye,dye,dye,dye], n, axes)

# A flat inlay has no side faces and never protrudes above the paper.
func arc(at: Vector3, radius: float, width: float, dye: Color,
		start := 0.0, sweep := TAU, axes := Basis.IDENTITY, n := 64) -> void:
	var count := maxi(3, ceili(n * sweep / TAU * (0.67 if _low else 1.0)))
	var a := axes.x*cos(start) + axes.z*sin(start)
	var outer := radius + width * 0.5
	var inner := radius - width * 0.5
	for i in count:
		var angle := start + sweep*(i+1)/count
		var b := axes.x*cos(angle) + axes.z*sin(angle)
		quad(at+a*outer, at+a*inner, at+b*inner, at+b*outer, dye)
		a = b

func star(at: Vector3, radius: float, dye: Color, axes := Basis.IDENTITY) -> void:
	for i in 8:
		var arm := axes * Basis(Vector3.UP, i * PI/4)
		var root := at + arm.x * radius * 0.19
		var tip := at + arm.x * radius * (1.0 if i%2 == 0 else 0.58)
		var flank := arm.z * radius * 0.076
		quad(at, root+flank, tip, root-flank, dye)

func orb(at: Vector3, radius: float, dye: Color, n := 12) -> void:
	var run := [Vector2(0,-radius)]
	var paint := []
	for i in range(1,6):
		var angle := PI*i/6
		run.append(Vector2(sin(angle),-cos(angle))*radius)
		paint.append(dye)
	run.append(Vector2(0,radius))
	paint.append(dye)
	turn(at,run,paint,n)

func post(at: Vector3, height: float, radius: float, dye: Color) -> void:
	var foot := minf(1.0,height*0.55)
	var cap := minf(1.0,height*0.66)
	turn(at, [Vector2(radius*1.45,-0.14),Vector2(radius*1.45,0.16),Vector2(radius*1.25,0.24),
		Vector2(radius*1.25,0.66*foot),Vector2(radius*1.35,0.72*foot),Vector2(radius*1.35,0.81*foot),
		Vector2(radius,0.90*foot),Vector2(radius*0.92,height-0.59*cap),Vector2(radius*1.28,height-0.47*cap),
		Vector2(radius*1.28,height-0.39*cap),Vector2(radius*1.57,height-0.16*cap),
		Vector2(radius*1.57,height),Vector2(0,height)],
		[INK,BRASS,dye,COPPER,BRASS,EDGE,dye,BRASS,EDGE,COPPER,BRASS,BLUE],16)
	if not _low:
		for i in 8:
			var radial := Vector3.RIGHT.rotated(Vector3.UP,i*PI/4)
			beam(at+radial*radius+Vector3.UP*0.86*foot,
				at+radial*radius*0.92+Vector3.UP*(height-0.55*cap),radius*0.083,BRASS)

func accent(parent: Node3D, at: Vector3, dye: Color, reach: float, strength: float) -> void:
	if _low:
		return
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = dye
	light.omni_range = reach
	light.light_energy = strength
	light.light_specular = 0.52
	light.shadow_enabled = false
	parent.add_child(light)
