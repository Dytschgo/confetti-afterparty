extends RefCounted
## Static pressure-vessel fittings. All parts of a finish share one indexed
## surface. Coordinates are room-local metres and colours are sRGB swatches.
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colours := PackedColorArray()
var _indices := PackedInt32Array()

func _vertex(p: Vector3, normal: Vector3, tint: Color) -> void:
	_points.append(p)
	_normals.append(normal)
	_colours.append(tint)

func triangle(a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	var n := (b-a).cross(c-a)
	if n.length_squared() < 1.0e-14:
		return
	n = n.normalized()
	var i := _points.size()
	_vertex(a,n,colour)
	_vertex(b,n,colour)
	_vertex(c,n,colour)
	_indices.append(i)
	_indices.append(i+2)
	_indices.append(i+1)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color) -> void:
	var n := (b-a).cross(d-a).normalized()
	var i := _points.size()
	_vertex(a,n,colour)
	_vertex(b,n,colour)
	_vertex(c,n,colour)
	_vertex(d,n,colour)
	_face(i,i+1,i+2,i+3)

func _face(a: int, b: int, c: int, d: int) -> void:
	# The visible side is clockwise in Godot.
	_indices.append(a)
	_indices.append(c)
	_indices.append(b)
	_indices.append(a)
	_indices.append(d)
	_indices.append(c)

func post(a: Vector3, b: Vector3, radius: float, tint: Color, sides := 8,
		end_radius := -1.0, closed := false) -> void:
	var length := a.distance_to(b)
	if length < 0.00001:
		return
	var axis := (b-a)/length
	var u := axis.cross(Vector3.UP if absf(axis.y)<0.96 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var lip := radius if end_radius<0.0 else end_radius
	var taper := (radius-lip)/length
	var first := _points.size()
	for i in sides:
		var angle := TAU*i/sides
		var ray := u*cos(angle)+v*sin(angle)
		var normal := (ray+axis*taper).normalized()
		_vertex(a+ray*radius,normal,tint)
		_vertex(b+ray*lip,normal,tint)
	for i in sides:
		var p := first+2*i
		var q := first+2*((i+1)%sides)
		_face(p,q,q+1,p+1)
		if closed:
			triangle(a,_points[q],_points[p],tint)
			triangle(b,_points[p+1],_points[q+1],tint)

func beam(a: Vector3, b: Vector3, width: float, height: float, colour: Color) -> void:
	var axis := a.direction_to(b)
	var side := axis.cross(Vector3.UP if absf(axis.y)<0.98 else Vector3.RIGHT).normalized()
	var u := side*width*0.5
	var v := axis.cross(side)*height*0.5
	quad(a+u-v,b+u-v,b-u-v,a-u-v,colour)
	quad(a-u+v,b-u+v,b+u+v,a+u+v,colour)
	quad(a-u-v,b-u-v,b-u+v,a-u+v,colour)
	quad(a+u+v,b+u+v,b+u-v,a+u-v,colour)
	quad(a-u-v,a-u+v,a+u+v,a+u-v,colour)
	quad(b-u-v,b+u-v,b+u+v,b-u+v,colour)

## Swept ellipse. The two axes include the semi-diameters. Adjacent
## segments share their rings, so even a close view has no end seams.
func hoop(origin: Vector3, u: Vector3, v: Vector3, gauge: float, colour: Color,
		segments := 32, sides := 6, start := 0.0, span := TAU) -> void:
	var plane := u.cross(v).normalized()
	var first := _points.size()
	for i in segments+1:
		var angle := start+span*i/segments
		var center := origin+u*cos(angle)+v*sin(angle)
		var outward := (v*cos(angle)-u*sin(angle)).cross(plane).normalized()
		for j in sides:
			var turn := TAU*j/sides
			var normal := outward*cos(turn)+plane*sin(turn)
			_vertex(center+normal*gauge,normal,colour)
		if i==0:
			continue
		var ring := first+(i-1)*sides
		for j in sides:
			var p := ring+j
			var q := ring+(j+1)%sides
			_face(p,p+sides,q+sides,q)

func install(host: Node3D, title: String, finish: Material) -> MeshInstance3D:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _points
	data[Mesh.ARRAY_NORMAL] = _normals
	data[Mesh.ARRAY_COLOR] = _colours
	data[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	mesh.surface_set_material(0,finish)
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
	return part

func pearl(center: Vector3, radii: Vector3, tint: Color, segments := 12, rows := 6) -> void:
	var first := _points.size()
	for row in rows+1:
		var lat := PI*(float(row)/rows-0.5)
		for col in segments:
			var lon := TAU*col/segments
			var ray := Vector3(cos(lat)*cos(lon),sin(lat),cos(lat)*sin(lon))
			_vertex(center+radii*ray,(ray/radii).normalized(),tint)
		if row==0:
			continue
		var start := first+(row-1)*segments
		for col in segments:
			var p := start+col
			var q := start+(col+1)%segments
			_face(p,p+segments,q+segments,q)

static func finish(metal: float, gloss: float, lit := true) -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.vertex_color_use_as_albedo = true
	ink.vertex_color_is_srgb = true
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.roughness = gloss
	ink.metallic = metal
	if not lit:
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return ink

static func acrylic(density: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float density;
varying vec3 at;
void vertex() {
	at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	float rim = pow(1.0-clamp(abs(dot(NORMAL,VIEW)),0.0,1.0),3.0);
	vec3 reflected = reflect(-VIEW,NORMAL);
	float lacquer = smoothstep(0.986,1.0,abs(sin(dot(reflected,vec3(3.0,0.31,1.0)) + at.y*0.06)));
	vec3 glaze = mix(COLOR.rgb,vec3(0.64,0.98,1.0),0.48*rim+0.46*lacquer);
	ALBEDO = OUTPUT_IS_SRGB ? glaze : pow(glaze,vec3(2.2));
	ALPHA = density*(0.18+0.52*rim+0.30*lacquer);
}
"""
	material.set_shader_parameter("density",density)
	return material
