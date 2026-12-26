extends Node3D
## Two faces of one clock: the great dial behind the eclipse, and the compass
## clock in the middle of the floor. One turn of the gold hand is the whole
## hall, so it reads as "how clean". The blue ring marks the next strike.
const PARTS = preload("res://assets/props/rebuild/orbital_strike_clock.glb")
const Eclipse = preload("res://game/scale/maps/orbital/eclipse.gd")
const TRACK := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform float progress = 0.0;
void fragment() {
	vec2 p = UV*2.0-1.0;
	float r = length(p)*4.62;
	float turn = fract(atan(p.x,-p.y)/6.2831853);
	if (abs(r-4.36) > 0.105) discard;
	float cell = fract(turn*60.0);
	float gap = smoothstep(0.03,0.07,min(cell,1.0-cell));
	float lit = 1.0-smoothstep(progress-0.002,progress+0.002,turn);
	float edge = 1.0-smoothstep(0.075,0.095,abs(r-4.36));
	vec3 c = mix(vec3(0.05,0.075,0.17),vec3(1.0,0.76,0.28),lit)*gap*edge;
	c += vec3(0.012,0.02,0.05);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
"""
const FIGURES := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform float progress = 0.0;
varying float hour;
void vertex() {
	hour = floor(fract(atan(VERTEX.x,VERTEX.y)/6.2831853+1.0/24.0)*12.0);
}
void fragment() {
	// XII is lit last, by a clean floor.
	float due = hour < 0.5 ? 12.0 : hour;
	float lit = step(due/12.0,progress+0.0005);
	vec3 c = mix(vec3(0.86,0.83,0.76),vec3(1.0,0.86,0.42),lit);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
"""
var running := false
var progress := 0.0
## Where the blue ring rests, in turns. It leaves its post during a strike.
var post := 1.0
var _shown := 0.0
var _mark := 1.0
var _guide := -1.0
var _big: Node3D
var _marker: Node3D
var _small: Node3D
var _track := ShaderMaterial.new()
var _figures := ShaderMaterial.new()

func setup(done: float, awake: bool, low: bool) -> void:
	name = "StrikeDial"
	var model := PARTS.instantiate()
	var part := {}
	for node in model.find_children("*","MeshInstance3D",true,false):
		part[String(node.name)] = (node as MeshInstance3D).mesh
	model.free()
	var face := Node3D.new()
	face.position = Eclipse.DIAL+Vector3.BACK*0.45*Eclipse.DIAL_SCALE
	face.scale = Vector3.ONE*Eclipse.DIAL_SCALE
	add_child(face)
	_put(face,part.DialMedals)
	var figures := _put(face,part.DialFigures)
	_figures.shader = Shader.new()
	_figures.shader.code = FIGURES
	figures.material_override = _figures
	var ring := QuadMesh.new()
	ring.size = Vector2.ONE*9.24
	_track.shader = Shader.new()
	_track.shader.code = TRACK
	var arc := _put(face,ring)
	arc.material_override = _track
	arc.position.z = -0.09
	_marker = _put(face,part.DialStrike)
	_big = _put(face,part.DialHand)
	_big.position.z = 0.17
	# It stands in front of a black sun, so its metal carries light of its own.
	var hand := _big as MeshInstance3D
	for i in hand.mesh.get_surface_count():
		var metal := hand.mesh.surface_get_material(i).duplicate() as StandardMaterial3D
		if not metal.emission_enabled or metal.emission_energy_multiplier < 1.0:
			metal.emission_enabled = true
			metal.emission = metal.albedo_color
			metal.emission_energy_multiplier = 0.55
		hand.set_surface_override_material(i,metal)
	var flat := Node3D.new()
	flat.rotation.x = -PI/2
	add_child(flat)
	_put(flat,part.FloorDial).position.z = 0.003
	_small = _put(flat,part.FloorHand)
	_small.position.z = 0.003
	running = awake
	progress = done
	_shown = done if awake else 0.0
	_mark = post
	_draw_hands()

func _put(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

## During a strike both small hand and blue ring lead the falling paper round.
func guide(turn: float) -> void:
	_guide = turn

func release(next_post: float) -> void:
	_guide = -1.0
	post = next_post

func tick(delta: float) -> void:
	var goal := progress if running else 0.0
	_shown = move_toward(lerpf(_shown,goal,1.0-exp(-3.2*delta)),goal,delta*0.004)
	if _guide >= 0.0:
		_mark = _guide
	else:
		# Always the short way forward to its post, never backwards.
		var ahead := fposmod(post-_mark,1.0)
		_mark = fposmod(_mark+minf(ahead,maxf(ahead*2.4,0.02)*delta),1.0)
	_draw_hands()

func _draw_hands() -> void:
	_big.rotation.z = -TAU*_shown
	_marker.position = Vector3(sin(TAU*_mark),cos(TAU*_mark),0)*3.30+Vector3.BACK*0.05
	_small.rotation.z = -TAU*(_mark if _guide >= 0.0 else _shown)
	_track.set_shader_parameter(&"progress",_shown)
	_figures.set_shader_parameter(&"progress",_shown)
