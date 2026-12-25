extends Node3D
## The medusae share a clock with the outside shoal. Their bells expand,
## then contract ahead of the ribbon wake. All offsets are absolute so a
## paused room, a replay and a fresh visit start on the same pose.
const Batch = preload("res://game/scale/maps/tidal/brasswork.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const INK := Color("102a52")
const BRASS := Color("e49146")
const RIM := Color("ffce74")
const ROSE := Color("ff728f")
const PEARL := Color("ffe5bb")
const BLUE := Color("5caaff")
const ORCHID := Color("ff8fe0")
const CROWN := preload("res://assets/props/rebuild/tidal_jellyfish_crown.glb")
# Fluted ink-and-brass plinth with scallop pearl sconces, four fluted
# stays with collars and orchid strips, the mezzanine pressure collar and
# the crown-to-vault struts (scripts/blender/hero_tidal_reef.py).
const MOLDINGS := preload("res://assets/props/rebuild/tidal_tank_moldings.glb")
# Additive, so it never sorts against the acrylic or hides the medusae.
# Magenta at the lit crown and the floor, violet through the middle.
const BIOLUME := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform bool animated = true;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	float h = clamp((local.y-0.74)/6.62,0.0,1.0);
	float t = animated ? TIME : 0.0;
	vec3 violet = vec3(0.42,0.16,0.92);
	vec3 magenta = vec3(0.96,0.24,0.74);
	vec3 tint = mix(violet,magenta,smoothstep(0.45,1.0,h));
	tint = mix(tint,magenta,0.55*(1.0-smoothstep(0.0,0.16,h)));
	float rim = pow(1.0-clamp(abs(dot(NORMAL,VIEW)),0.0,1.0),1.7);
	float swirl = 0.5+0.5*sin(local.y*2.7-t*0.8+3.0*atan(local.x,local.z));
	float glow = 0.07+0.26*rim+0.05*swirl+0.10*smoothstep(0.82,1.0,h);
	ALBEDO = tint*glow;
}
"""
const BELL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float beat;
void vertex() {
	float wake = clamp(-VERTEX.y,0.0,2.8);
	float contraction = 0.065*sin(beat + wake*2.3);
	VERTEX.xz *= 1.0 + contraction;
	VERTEX.y *= 1.0 - contraction*0.56;
	VERTEX.xz += wake*vec2(0.10*sin(beat*0.81+wake*2.6),0.09*cos(beat+wake*1.9));
}
void fragment() {
	float edge = pow(1.0-clamp(abs(dot(NORMAL,VIEW)),0.0,1.0),2.0);
	vec3 light = COLOR.rgb + vec3(0.34,0.20,0.26)*edge;
	ALBEDO = OUTPUT_IS_SRGB ? light : pow(light,vec3(2.2));
}
"""
var _animals: Array[MeshInstance3D] = []
var _homes: Array[Vector3] = []
var _skins: Array[ShaderMaterial] = []
var _still := false

func setup(hub: Vector2, radius: float, low: bool, reduced: bool) -> void:
	name = "MoonJellies"
	position = Vector3(hub.x,0,hub.y)
	_still = reduced
	_vessel(radius,low,reduced)
	var shader := Shader.new()
	shader.code = BELL_SHADER
	var body := Batch.new()
	bell(low,body)
	ribbons(low,body)
	var source := body.install(self,"MoonBell",_skin(shader))
	_place(source,Vector3(-0.18,5.51,-0.14),1.03,-0.12)
	var offsets := [Vector3(-0.84,2.89,0.20),Vector3(0.88,3.61,0.26),
		Vector3(-0.72,6.63,0.32),Vector3(0.63,2.23,-0.79),Vector3(0.91,6.21,-0.54)]
	for i in (3 if low else offsets.size()):
		var calf := MeshInstance3D.new()
		calf.name = "Satellite%d" % (i+1)
		calf.mesh = source.mesh
		calf.material_override = _skin(shader)
		calf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(calf)
		_place(calf,offsets[i],0.46 if i==0 else 0.25+0.076*(i%3),0.31*cos(i*3.5))
	if not low:
		var gilt := OmniLight3D.new()
		gilt.name = "CrownGilt"
		gilt.position = Vector3(0,9.75,0)
		gilt.light_color = Color("ffcf8a")
		gilt.light_energy = 1.1
		gilt.omni_range = 5.6
		gilt.omni_attenuation = 0.9
		gilt.light_specular = 0.7
		add_child(gilt)
		var halo := OmniLight3D.new()
		halo.name = "MedusaBounce"
		halo.position = Vector3(0,3.37,0)
		halo.light_color = Color("fd91ce")
		halo.light_energy = 1.22
		halo.omni_range = 6.65
		halo.omni_attenuation = 0.83
		halo.light_specular = 0.53
		add_child(halo)

func _skin(shader: Shader) -> ShaderMaterial:
	var coat := ShaderMaterial.new()
	coat.shader = shader
	_skins.append(coat)
	return coat

func _place(node: MeshInstance3D, at: Vector3, size: float, tilt: float) -> void:
	node.position = at
	node.rotation.z = tilt
	node.scale = Vector3.ONE*size
	node.extra_cull_margin = 0.39
	_animals.append(node)
	_homes.append(at)

func advance(seconds: float) -> void:
	var t := 0.0 if _still else seconds
	for i in _animals.size():
		var beat := t*(1.41+i*0.064)+i*2.04
		_skins[i].set_shader_parameter("beat",beat)
		var sway := 0.048*sin(t*0.43+i)
		_animals[i].position = _homes[i]+Vector3(sway,0.12*sin(beat-0.6),0.042*cos(t*0.54+i))

func _vessel(radius: float, low: bool, reduced: bool) -> void:
	var light := Batch.new()
	var glass := Batch.new()
	var water := Batch.new()
	var r := radius-0.105
	# Violet acrylic over a glowing bioluminescent column. The sculpted
	# crown seats on the rim; its lid glows from below, so no dark cap.
	glass.post(Y*0.66,Y*7.53,r,Color("6c3fc8"),48)
	water.post(Y*0.74,Y*7.36,r-0.05,Color.WHITE,32 if low else 48)
	var moldings := MOLDINGS.instantiate() as Node3D
	moldings.name = "PlinthAndStays"
	add_child(moldings)
	for mesh in moldings.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in (38 if low else 99):
		var ray := X.rotated(Y,i*2.39996)
		var bubble := ray*(1.42+0.12*sin(i*4.83))+Y*(0.84+fposmod(i*0.497,6.37))
		light.pearl(bubble,Vector3.ONE*(0.008+0.008*(i%3)),ORCHID if i%4 else PEARL,5,3)
	light.install(self,"MotherOfPearl",Batch.finish(0,0.36,false))
	glass.install(self,"Cylinder",Batch.acrylic(0.49))
	var glow := ShaderMaterial.new()
	glow.shader = Shader.new()
	glow.shader.code = BIOLUME
	glow.set_shader_parameter("animated",not (low or reduced))
	water.install(self,"BioluminescentWater",glow)
	var crown := CROWN.instantiate() as Node3D
	crown.name = "ScallopCrown"
	add_child(crown)
	for mesh in crown.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _rim(a: float, t: float) -> Vector3:
	var flare := 0.81*sin(t*PI*0.54)*(1.0+0.033*cos(12.0*a)*t)
	return Vector3(cos(a)*flare,0.54*cos(t*PI*0.5)+0.075*cos(12.0*a)*t*t,sin(a)*flare)

## The fluted bell and its trailing ribbons, also worn by the jellyfish of
## the Sunken Grand. The rim has radius 0.81 at y = 0; ribbons hang below.
static func bell(low: bool, mesh: Batch) -> void:
	var slices := 36 if low else 60
	var steps := 5 if low else 8
	for i in slices:
		var a := TAU*i/slices
		var b := TAU*(i+1)/slices
		for j in steps:
			var t := j/float(steps)
			var next := (j+1)/float(steps)
			var color := Color("ae71ff").lerp(ROSE,t).lightened(0.19+0.18*cos(12.0*(a+b)*0.5))
			if j==0:
				mesh.triangle(_rim(a,0),_rim(a,next),_rim(b,next),color)
			else:
				mesh.quad(_rim(a,t),_rim(a,next),_rim(b,next),_rim(b,t),color)
			if (i*12)%slices==0:
				mesh.post(_rim(a,t),_rim(a,next),0.011,PEARL,5)
		mesh.post(_rim(a,1.0),_rim(b,1.0),0.021,PEARL,5)
	mesh.pearl(-Y*0.02,Vector3(0.50,0.13,0.50),PEARL)

static func ribbons(low: bool, mesh: Batch) -> void:
	for tentacle in (7 if low else 12):
		var seed := 2.40*tentacle
		var length := 1.09+0.91*(0.5+0.5*cos(3.12*tentacle))
		var prior := Vector3.ZERO
		var previous_side := Vector3.ZERO
		for i in 15:
			var t := i/14.0
			var ray := X.rotated(Y,seed+3.17*t)
			var root := ray*(0.41-0.19*t)+X*(0.091*sin(t*14.3+seed))-Y*t*length
			var edge := ray.cross(Y)*(0.056+0.022*sin(19.0*t))*(1.0-0.84*t)
			if i>0:
				var colour := PEARL.lerp(ROSE if tentacle%2 else BLUE,t)
				mesh.quad(prior-previous_side,prior+previous_side,root+edge,root-edge,colour)
				mesh.post(prior+previous_side,root+edge,0.009,PEARL,4)
			prior = root
			previous_side = edge
