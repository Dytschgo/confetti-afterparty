extends Node3D
const Controls := preload("res://game/controls.gd")
## The door lives on the strip between the sweepable floor and the facade.
const DOOR := preload("res://assets/props/room-gate.glb")
const SURROUND := preload("res://assets/props/tour-portal.glb")
const FOUNDRY := preload("res://assets/props/foundry-portal.glb")
const LAMP_SWEEP := """
shader_type spatial;
render_mode unshaded;
uniform float front = -1.0;
uniform vec3 waiting : source_color;
uniform vec3 released : source_color;
varying float route;
void vertex() {
	// Cross the tread, climb both jambs and converge on the gold sun.
	route = VERTEX.y < 0.1 ? 0.3 * abs(VERTEX.x) :
		(VERTEX.y < 3.6 ? 0.5 + VERTEX.y : 5.5 - abs(VERTEX.x));
}
void fragment() {
	float approach = front - route;
	float flash = 1.0 - smoothstep(0.0,0.48,abs(approach));
	ALBEDO = mix(waiting * 0.56, released, smoothstep(-0.25,0.25,approach)) + flash * 0.58;
}
"""
const LOCKED := Color("ffd595")
const OPEN := Color("69ffdf")
const RANGE := 2.8
var title: Label3D
var status: Label3D
var beacon := StandardMaterial3D.new()
var unlocked := false
var glass := ShaderMaterial.new()
var pulse: Tween

func setup(destination: String, final: bool, foundry_plaque := false) -> void:
	position = Vector3(-7.43 if final else 0.0, 0.0, -10.53)
	var frame := DOOR.instantiate() as Node3D
	add_child(frame)
	var portal := (FOUNDRY if foundry_plaque else SURROUND).instantiate() as Node3D
	add_child(portal)
	glass.shader = Shader.new()
	glass.shader.code = LAMP_SWEEP
	glass.set_shader_parameter("waiting",LOCKED)
	glass.set_shader_parameter("released",OPEN)
	(portal.get_node("SignalGlass") as MeshInstance3D).material_override = glass
	if foundry_plaque:
		# Left-leaf enamel ticket keeps the destination clear of both
		# the notice above the final seal and the equipped Bellows.
		title = _lettering(destination.to_upper().replace(" ","\n"),1.23,0.00196)
		status = _lettering("",0.945,0.00182)
		title.position.x = -0.93
		status.position.x = -0.93
	else:
		title = _lettering(destination.to_upper(),2.26,0.00285)
		status = _lettering("",1.94,0.00235)
	title.modulate = Color("fff1cc")
	var lamp := MeshInstance3D.new()
	var strip := BoxMesh.new()
	strip.size = Vector3(0.035,2.85,0.025)
	beacon.emission_enabled = true
	beacon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	strip.material = beacon
	lamp.mesh = strip
	lamp.position = Vector3(0,1.5,0.30)
	add_child(lamp)

func _lettering(text: String, elevation: float, pitch: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = pitch
	label.outline_size = 8
	label.outline_modulate = Color("152529")
	label.position = Vector3(0,elevation,0.36)
	add_child(label)
	return label

func refresh(open: bool, full: bool) -> void:
	if open == unlocked and not status.text.is_empty():
		return
	unlocked = open
	if open:
		Controls.sign_key(status,"E","%s   ENTER")
	else:
		status.remove_from_group(Controls.SIGNS)
		status.text = "CLEAR 100%" if full else "CLEAR 70%"
	status.modulate = OPEN if open else LOCKED
	beacon.albedo_color = status.modulate
	beacon.emission = status.modulate
	if pulse and pulse.is_valid():
		pulse.kill()
	glass.set_shader_parameter("front",-1.0)
	beacon.emission_energy_multiplier = 1.0
	if open:
		pulse = create_tween()
		pulse.tween_method(_illuminate,-0.5,6.2,1.12).set_trans(Tween.TRANS_SINE)
		pulse.parallel().tween_property(beacon,"emission_energy_multiplier",2.5,0.18)
		pulse.tween_property(beacon,"emission_energy_multiplier",1.0,0.6)

func _illuminate(height: float) -> void:
	glass.set_shader_parameter("front",height)

func near(eye: Vector3) -> bool:
	return Vector2(eye.x-position.x,eye.z-position.z).length_squared() <= RANGE * RANGE
