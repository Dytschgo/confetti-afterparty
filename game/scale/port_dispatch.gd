extends Node3D
## The terminal's two mail chutes are outside the 24 m paper grid.
## Presentation only. The caller owns the timing and payment for each chute.
const Plan = preload("res://game/campaign/hall_plan.gd")
const STOPS := Plan.MAIL_CHUTES
const REACH := 2.5
const READY := Color("ffac46")
const SENT := Color("62ffe3")
# From the far corner a 3.4 m/s walk to the closest chute can take
# over four seconds. Leave time to orient before moving.
const GUIDE_SECONDS := 6.0

# The winged letter sits above the crown, clear of the PORT MAIL sign.
# Its tail lights converge on the copper barrel, leaving the throat open.
const AIRMAIL := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float age;
uniform bool reduced;
varying vec2 local_xy;
void vertex() {
	local_xy = VERTEX.xy+vec2(0.0,2.04);
}
float line_ink(float d, float aa) {
	return 1.0-smoothstep(0.018,0.024+aa,abs(d));
}
void fragment() {
	vec2 p = vec2(abs(local_xy.x),local_xy.y);
	float aa = max(0.002,fwidth(local_xy.x)+fwidth(local_xy.y));
	float phase = reduced ? 0.66 : fract(age*0.86);
	vec2 letter = p-vec2(0.0,2.95);
	float outline = line_ink(max(letter.x-0.31,abs(letter.y)-0.18),aa);
	float fold = line_ink(letter.y-0.72*letter.x+0.058,aa)*step(letter.x,0.30);
	float bars = 0.0;
	for(int i=0; i<3; i++) {
		float k = float(i);
		float y = 0.103-0.10*k;
		float end_x = 0.90-0.13*k;
		float d = max(abs(letter.y-y)-0.027,max(0.38-letter.x,letter.x-end_x-0.75*(letter.y-y)));
		float beam = reduced ? 0.84 : 0.48+0.52*(1.0-smoothstep(0.04,0.33,abs(phase-0.12*k-0.14)));
		bars += beam*(1.0-smoothstep(0.0,aa,d));
	}
	vec2 mouth = p-vec2(0.0,1.24);
	float dist = length(mouth);
	float pulse = reduced ? 0.75 : 0.28+0.72*(1.0-smoothstep(0.04,0.32,abs(phase-0.64)));
	float rim = line_ink(dist-0.41,aa)+0.38*(1.0-smoothstep(0.0,0.14,abs(dist-0.41)));
	float dash = p.x-0.72-abs(mouth.y)*0.68;
	float arrows = max(line_ink(dash,aa),line_ink(dash-0.17,aa))* (1.0-smoothstep(0.16,0.20,abs(mouth.y)));
	float run = reduced ? 0.83 : 0.34+0.66*(1.0-smoothstep(0.0,0.34,abs(dash+phase*1.15-0.74)));
	vec3 aqua = vec3(0.14,0.96,1.0)*(bars+rim*pulse);
	vec3 gold = vec3(1.0,0.65,0.18)*(max(outline,fold)+arrows*run);
	// A navy stamp keeps the letter legible against the bright harbour sky.
	float stamp = 1.0-smoothstep(0.0,aa,max(letter.x-0.36,abs(letter.y)-0.23));
	vec3 ink = aqua+gold;
	ALBEDO = vec3(0.018,0.09,0.17)*stamp+ink;
	float opacity = max(stamp,max(ink.r,ink.g));
	ALPHA = min(1.0,opacity)*(reduced ? 1.0 : 1.0-smoothstep(5.58,6.0,age));
}
"""

class DispatchSack extends "res://game/unload_sack.gd":
	func prepare() -> void:
		_build_bag()
		slot = Vector3(0,1.24,-0.32)

	func send(camera: Camera3D, gauge: StandardMaterial3D) -> void:
		lamp = gauge
		_release(camera,true)

var lamps: Array[StandardMaterial3D] = []
var carrier := Node3D.new()
var bag := DispatchSack.new()
var paid := false
var guide_side := -1
var _guide_age := 0.0
var _low := false
var _guide_light := MeshInstance3D.new()
var _guide_paint := ShaderMaterial.new()

func setup(low := false) -> void:
	name = "PortDispatch"
	_low = low
	var chute := load("res://assets/props/port-dispatch.glb") as PackedScene
	var lens := SphereMesh.new()
	lens.radius = 0.072
	lens.height = 0.144
	lens.radial_segments = 16
	lens.rings = 8
	for i in STOPS.size():
		var stop := chute.instantiate() as Node3D
		add_child(stop)
		stop.name = "WestDispatch" if i == 0 else "EastDispatch"
		stop.position = Vector3(STOPS[i].x,0,STOPS[i].y)
		stop.rotation.y = PI*0.5 if i == 0 else -PI*0.5
		var label := Label3D.new()
		label.text = "PORT MAIL"
		label.font = preload("res://ui/ui_theme.gd").font(700,false,2)
		label.font_size = 72
		label.pixel_size = 0.90/label.font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_CENTER,-1,label.font_size).x
		label.modulate = Color("fff3d4")
		label.outline_size = 0
		label.position = Vector3(0,1.92,0.345)
		stop.add_child(label)
		var lamp := StandardMaterial3D.new()
		lamp.albedo_color = Color("faf3dd")
		lamp.emission_enabled = true
		lamp.emission = READY
		lamp.emission_energy_multiplier = 0.75
		lamps.append(lamp)
		var bulb := MeshInstance3D.new()
		bulb.mesh = lens
		bulb.material_override = lamp
		bulb.position = Vector3(0,2.245,0.26)
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stop.add_child(bulb)
	add_child(carrier)
	carrier.add_child(bag)
	bag.prepare()
	var face := QuadMesh.new()
	face.size = Vector2(2.28,2.86)
	_guide_paint.shader = Shader.new()
	_guide_paint.shader.code = AIRMAIL
	_guide_paint.set_shader_parameter("reduced",low)
	_guide_light.mesh = face
	_guide_light.material_override = _guide_paint
	_guide_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guide_light.hide()
	add_child(_guide_light)

func closest(eye: Vector3) -> int:
	var p := Vector2(eye.x,eye.z)
	return 0 if p.distance_squared_to(STOPS[0]) <= p.distance_squared_to(STOPS[1]) else 1

func target(side: int) -> Vector3:
	return Vector3(STOPS[side].x,1.24,STOPS[side].y)

func guide(side: int) -> void:
	if side < 0 or side >= STOPS.size() or bag.elapsed >= 0:
		clear_guide()
		return
	guide_side = side
	_guide_age = 0.0
	_guide_paint.set_shader_parameter("age",0.0)
	# Barrel studs project 336 mm. Keep the glow just outside the rim.
	_guide_light.position = target(side)+Vector3(0.36 if side == 0 else -0.36,0.80,0)
	_guide_light.rotation.y = PI*0.5 if side == 0 else -PI*0.5
	_guide_light.show()

func clear_guide() -> void:
	guide_side = -1
	_guide_age = 0.0
	_guide_light.hide()

func advance_guide(delta: float) -> void:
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

func send(side: int, camera: Camera3D, earned: bool) -> void:
	clear_guide()
	# The station sack flies into local +Z. Rotate its reference frame so
	# that the same toss and squeeze align with either side of the terminal.
	carrier.position = Vector3(STOPS[side].x,0,STOPS[side].y)
	carrier.rotation.y = -PI*0.5 if side == 0 else PI*0.5
	paid = earned
	lamps[side].emission = SENT
	bag.send(camera,lamps[side])

func tick(delta: float) -> bool:
	if not bag.tick(delta):
		return false
	bag.lamp.emission = READY
	return true
