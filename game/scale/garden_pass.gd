extends Node3D
## Staff pneumatic line. Both stops sit beyond the paper grid, between
## pilasters, with landings outside either trigger and inside player bounds.
const Plan = preload("res://game/campaign/hall_plan.gd")
const STOPS := Plan.GARDEN_ARCHES
const LANDINGS := [Vector2(-7.43,-7.85), Vector2(-1.52,8.5)]
const REACH := 2.30
var discovered := false
const GUIDE_SECONDS := 3.0
var guide_side := -1
var _guide_age := 0.0
var _guide_light := MeshInstance3D.new()
var _guide_paint := ShaderMaterial.new()
var _low := false

# One depth-tested light wash across the transfer lines and the flower.
# Coordinates match the brass fittings in scripts/blender/garden_pass.py.
const GUIDE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float age;
uniform bool reduced;
varying vec2 local_xy;
void vertex() {
	local_xy = VERTEX.xy + vec2(0.0,1.71);
}
void fragment() {
	vec2 p = vec2(abs(local_xy.x),local_xy.y);
	vec2 arc = vec2(p.x,max(0.0,p.y-1.85));
	float radial = abs(length(arc)-0.824);
	float along = p.y < 1.85 ? p.y : 1.85+0.824*atan(arc.y,arc.x+0.0001);
	float travel = reduced ? 1.0 : fract(age/1.4);
	float delta = travel*4.8-along;
	float head = 1.0-smoothstep(0.025,0.30,abs(delta));
	float tail = smoothstep(-0.18,0.0,delta)*(1.0-smoothstep(0.0,1.38,delta));
	float runner = reduced ? 0.72 : 0.18+0.75*head+0.4*tail;
	float rail = 1.0-smoothstep(0.028,0.153,radial);
	float edge = 1.0-smoothstep(0.0,0.032,radial);
	vec3 mint = vec3(0.13,0.95,0.70)*rail+vec3(0.65,0.55,0.13)*edge;
	// Keep the pressure dial clear where the illuminated pipe meets the brass.
	vec2 dial = p-vec2(0.822,1.11);
	mint *= smoothstep(0.13*0.13,0.17*0.17,dot(dial,dial));
	vec2 hub = p-vec2(0.0,2.668);
	float r = length(hub);
	float petals = pow(abs(cos(6.0*atan(hub.y,hub.x+0.0001))),8.0);
	float bloom = reduced ? 0.80 : 0.36+0.64*smoothstep(0.49,0.66,travel)*(1.0-smoothstep(0.71,1.0,travel));
	float halo = 1.0-smoothstep(0.0,0.115,abs(r-0.235));
	float rays = petals*smoothstep(0.16,0.25,r)*(1.0-smoothstep(0.25,0.36+0.20*bloom,r));
	vec3 honey = vec3(1.0,0.67,0.21)*(halo*0.77+rays);
	ALBEDO = mint*runner*smoothstep(0.20,0.38,p.y)+honey*bloom;
	ALPHA = reduced ? 1.0 : 1.0-smoothstep(2.60,3.0,age);
}
"""

# One unlit inset per doorway. Foreshortened hoops and lit floor rails give
# the impression of a tunnel without a second camera or an extra view pass.
const TUNNEL := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool moving;
varying vec2 local_xy;
void vertex() {
	local_xy = VERTEX.xy;
}
void fragment() {
	vec2 p = local_xy - vec2(0.0,1.15);
	float hoop = max(length(vec2(p.x,max(0.0,p.y-0.70))),-p.y*0.62);
	float light = 1.0-smoothstep(0.0,0.72,hoop);
	vec3 color = mix(vec3(0.026,0.112,0.145),vec3(0.19,0.77,0.66),light*light);
	float phase = moving ? TIME*0.21 : 0.0;
	float ring = fract(sqrt(max(0.0,hoop))*6.0-phase);
	float gleam = 1.0-smoothstep(0.015,0.075,abs(ring-0.5));
	float rail = 1.0-smoothstep(0.003,0.015,abs(abs(p.x)+p.y*0.38));
	color += vec3(0.46,0.71,0.52)*gleam*smoothstep(0.06,0.37,hoop);
	color += vec3(0.79,0.52,0.20)*rail;
	color += vec3(0.70,0.35,0.11)*(1.0-smoothstep(0.0,0.18,length(p)));
	ALBEDO = color;
}
"""

func setup(used: bool, low: bool) -> void:
	name = "GlasshouseExpress"
	discovered = used
	_low = low
	var art := load("res://assets/props/garden-pass.glb") as PackedScene
	var tunnel := _inset(low)
	for i in STOPS.size():
		var stop := art.instantiate() as Node3D
		stop.name = "NorthStop" if i == 0 else "StationStop"
		add_child(stop)
		stop.position = Vector3(STOPS[i].x,0,STOPS[i].y)
		stop.rotation.y = PI if i == 1 else 0.0
		var inset := MeshInstance3D.new()
		inset.mesh = tunnel
		inset.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stop.add_child(inset)
		_destination(stop,"STATION" if i == 0 else "NORTH GARDEN")
	var face := QuadMesh.new()
	face.size = Vector2(2.32,3.12)
	_guide_paint.shader = Shader.new()
	_guide_paint.shader.code = GUIDE
	_guide_paint.set_shader_parameter("reduced",low)
	_guide_light.mesh = face
	_guide_light.material_override = _guide_paint
	_guide_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guide_light.hide()
	add_child(_guide_light)

# An enamel destination board across the two spring ferrules. Keep the
# luminous guide (z=.18) behind the face, including at oblique approaches.
func _destination(stop: Node3D, destination: String) -> void:
	var words := destination.split(" ")
	var half_height := 0.316 if words.size() > 1 else 0.19
	var sign := Label3D.new()
	sign.text = destination
	sign.font = preload("res://ui/ui_theme.gd").font(700,false,2)
	sign.font_size = 64
	sign.width = 0.0
	for word in words:
		var span := sign.font.get_string_size(word,HORIZONTAL_ALIGNMENT_CENTER,-1,sign.font_size)
		sign.width = maxf(sign.width,ceilf(span.x)+8.0)
	# Wrap only at the space so the complete destination remains addressable.
	sign.autowrap_mode = TextServer.AUTOWRAP_WORD
	var text_height := words.size()*sign.font.get_height(sign.font_size)
	sign.pixel_size = minf(1.05/sign.width,(2.0*half_height-0.084)/text_height)
	sign.position = Vector3(0,1.85,0.200)
	sign.outline_size = 0
	sign.modulate = Color("fff2bd")
	stop.add_child(sign)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Both the bracket and the stamped frame share one opaque surface.
	var brass := Color("e2b366")
	var shadow := Color("735330")
	var jade := Color("092d32")
	_stamp(surface,0.745,0.019,0.008,0.122,0.154,shadow,brass)
	_stamp(surface,0.613,half_height,0.070,0.115,0.186,shadow,brass)
	_stamp(surface,0.591,half_height-0.022,0.058,0.185,0.194,Color("ffdc94"),jade)
	var enamel := StandardMaterial3D.new()
	enamel.vertex_color_use_as_albedo = true
	enamel.vertex_color_is_srgb = true
	enamel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.set_material(enamel)
	var plate := MeshInstance3D.new()
	plate.name = "DestinationPlate"
	plate.mesh = surface.commit()
	plate.position.y = sign.position.y
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stop.add_child(plate)

func _stamp(tool: SurfaceTool, x: float, y: float, cut: float, back: float, face: float, edge: Color, fill: Color) -> void:
	var rim := [Vector2(-x+cut,y),Vector2(x-cut,y),Vector2(x,y-cut),Vector2(x,-y+cut),
			Vector2(x-cut,-y),Vector2(-x+cut,-y),Vector2(-x,-y+cut),Vector2(-x,y-cut)]
	var depth := Vector3.FORWARD*(face-back)
	for i in rim.size():
		var p: Vector2 = rim[i]
		var q: Vector2 = rim[(i+1)%rim.size()]
		var a := Vector3(p.x,p.y,face)
		var b := Vector3(q.x,q.y,face)
		tool.set_color(fill)
		for point in [Vector3(0,0,face),a,b]:
			tool.add_vertex(point)
		tool.set_color(edge)
		for point in [a,a+depth,b,b,a+depth,b+depth]:
			tool.add_vertex(point)

func guide(side: int) -> void:
	if side < 0 or side >= STOPS.size():
		clear_guide()
		return
	guide_side = side
	_guide_age = 0.0
	_guide_paint.set_shader_parameter("age",0.0)
	var stop: Vector2 = STOPS[side]
	# Both faces sit just ahead of the 165 mm gauge rims.
	_guide_light.position = Vector3(stop.x,1.71,stop.y+(0.18 if side == 0 else -0.18))
	_guide_light.show()

func clear_guide() -> void:
	guide_side = -1
	_guide_age = 0.0
	_guide_light.hide()

func tick(delta: float) -> void:
	if guide_side < 0:
		return
	_guide_age += delta
	if _guide_age >= GUIDE_SECONDS or is_equal_approx(_guide_age,GUIDE_SECONDS):
		clear_guide()
	elif not _low:
		_guide_paint.set_shader_parameter("age",_guide_age)

func endpoint(eye: Vector3) -> int:
	var p := Vector2(eye.x,eye.z)
	for i in STOPS.size():
		if p.distance_squared_to(STOPS[i]) <= REACH*REACH:
			return i
	return -1

func _inset(low: bool) -> ArrayMesh:
	var shader := Shader.new()
	shader.code = TUNNEL
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("moving",not low)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(mat)
	var rim := PackedVector3Array([Vector3(-0.71,0,0),Vector3(0.71,0,0)])
	for j in 25:
		var a := PI*j/24.0
		rim.append(Vector3(0.71*cos(a),1.85+0.71*sin(a),0))
	for j in rim.size():
		mesh.add_vertex(Vector3(0,1.15,0))
		mesh.add_vertex(rim[j])
		mesh.add_vertex(rim[(j+1)%rim.size()])
	return mesh.commit()
