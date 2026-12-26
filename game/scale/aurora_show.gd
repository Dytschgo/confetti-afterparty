extends Node3D
const ThemeKit = preload("res://ui/ui_theme.gd")
## Each new band draws power from the room's existing removal counter.
## All three pleated light curtains share one surface and one local clock.
const STEPS := [1000000,15000000,35000000,65000000,100000000]
const DURATION := 1.6
const OneTask = preload("res://game/campaign/one_task.gd")
const Farewell = preload("res://game/scale/maps/aurora/farewell.gd")
const STRIPS := 96
const SILK := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float phase;
uniform float level;
varying float layer;
void vertex() {
	layer = UV2.x;
	float u = UV.x;
	float wave = 8.6*u + layer*2.3 + phase*0.42;
	VERTEX.z += 0.95*sin(wave)+0.37*cos(2.3*wave);
	VERTEX.y += 0.60*cos(wave)+0.23*sin(u*23.0-phase*0.63+layer);
}
void fragment() {
	float u = UV.x;
	float v = UV.y;
	float shift = u + phase*0.018 + 0.013*sin(u*26.0 - phase*0.48 + layer);
	float ray = 0.65+0.18*cos(shift*320.0)+0.12*sin(shift*832.0)+0.05*cos(shift*1320.0);
	float breath = 0.68+0.32*sin(shift*22.0-layer+phase*0.4);
	float rise = smoothstep(0.0,0.065,v)*(1.0-smoothstep(0.055,0.92,v));
	float edge = smoothstep(0.0,0.10,min(u,1.0-u));
	float seam = 1.0-smoothstep(0.0,0.026,abs(v-0.055));
	float blend = smoothstep(0.05,0.72,v+0.16*sin(shift*10.0+layer));
	vec3 base = mix(vec3(0.05,1.0,0.61),vec3(0.03,0.62,1.0),layer*0.5);
	vec3 hue = mix(base,vec3(0.88,0.16,0.86),blend);
	hue = mix(hue,vec3(1.0,0.76,0.28),smoothstep(3.0,5.0,level)*breath*(1.0-blend));
	float bright = clamp(0.62+0.13*level-0.18*layer,0.0,1.0);
	ALBEDO = hue*(rise*ray*breath+0.38*seam)+vec3(0.15,0.22,0.20)*seam;
	ALPHA = edge*bright;
}
"""
const ICE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform float age;
uniform bool reduced;
void fragment() {
	vec2 p = UV*2.0-1.0;
	float r = length(p);
	float angle = atan(p.y,p.x+0.00001);
	float wave = reduced ? 0.50 : 0.24+0.64*age;
	float d = abs(r-wave);
	float fine = 1.0-smoothstep(0.0,0.016,d);
	float trail = smoothstep(0.72,1.0,cos(angle*12.0))*(1.0-smoothstep(0.0,0.115,d));
	vec3 tint = mix(vec3(0.05,1.0,0.69),vec3(0.75,0.27,1.0),0.5+0.5*cos(angle*3.0));
	ALBEDO = tint*(fine*0.75+trail*0.7+0.23*(1.0-smoothstep(0.0,0.19,d)));
	ALPHA = 1.0-smoothstep(0.45,1.0,age);
}
"""

var tier := 0
var phase := 0.0
var _cleared := 0
var curtain := MeshInstance3D.new()
var echo := MeshInstance3D.new()
var _silk := ShaderMaterial.new()
var _ice := ShaderMaterial.new()
var _age := DURATION
var _low := false
var farewell: Farewell

## The end of the tour, once the hall is there to show it in.
func prepare_finale(host: Node3D, calm: bool) -> void:
	farewell = Farewell.new()
	add_child(farewell)
	farewell.setup(host,calm)
	if tier == STEPS.size():
		farewell.rest()

## One action and what it gives. The numbers are the steps above.
func goal(curtains := true) -> String:
	if rank() == OneTask.Rank.EVENT:
		return farewell.words()
	match tier:
		0: return "Clear %s: light the sky" % _left()
		1: return "Clear %s: raise the lights" % _left()
		2: return "Clear %s: %s" % [_left(),"bring the sky down" if curtains else "a brighter sky"]
		3: return "Clear %s: %s" % [_left(),"three columns of light" if curtains else "gold in the sky"]
	return "Clear the floor: open the Works"

## What is still to go, as in the other halls.
func _left() -> String:
	var left := maxi(1,STEPS[tier]-_cleared)
	return "%dM" % ceili(left/1e6) if left > 1000000 else _plain(ThemeKit.short_count(left))

## 1M and 901k, not 1.00M and 901.0k.
static func _plain(text: String) -> String:
	return text.left(-1).rstrip("0").rstrip(".")+text.right(1) if text.contains(".") else text

func rank() -> int:
	return OneTask.Rank.EVENT if farewell and farewell.calling() else OneTask.Rank.JOB

func waypoint() -> Vector2:
	return farewell.below() if rank() == OneTask.Rank.EVENT else Vector2.INF

## A fact for the message. The goal line says what to do.
func news() -> String:
	match tier:
		1: return "You lit the sky"
		3: return "The lights rise"
		4: return "Gold in the sky"
	return ""

func _tier(removed: int) -> int:
	_cleared = removed
	var result := 0
	for threshold in STEPS:
		if removed >= threshold:
			result += 1
	return result

func setup(removed: int, low: bool) -> void:
	name = "AuroraShow"
	_low = low
	tier = _tier(removed)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band in 3:
		var start := band*(STRIPS+1)*2
		for i in STRIPS+1:
			var u := float(i)/STRIPS
			for edge in 2:
				surface.set_uv(Vector2(u,edge))
				surface.set_uv2(Vector2(band,0))
				surface.add_vertex(Vector3(23.6*u-11.8,4.4+band*0.65+edge*3.3,-8.95+band*6.3))
			if i:
				var n := start+2*i
				for index in [n-2,n-1,n,n,n-1,n+1]:
					surface.add_index(index)
	curtain.mesh = surface.commit()
	curtain.extra_cull_margin = 1.5
	_install(curtain,_silk,SILK)
	_silk.set_shader_parameter("level",float(tier))
	curtain.visible = tier > 0
	var floor_wave := PlaneMesh.new()
	floor_wave.size = Vector2.ONE*3.6
	echo.mesh = floor_wave
	_install(echo,_ice,ICE)
	_ice.set_shader_parameter("reduced",low)
	echo.hide()

func _install(node: MeshInstance3D, mat: ShaderMaterial, code: String) -> void:
	mat.shader = Shader.new()
	mat.shader.code = code
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func collect(removed: int, hit: Vector3) -> bool:
	var before := tier
	tier = _tier(removed)
	if tier == 0:
		return false
	if before != tier:
		curtain.show()
		_silk.set_shader_parameter("level",float(tier))
		if tier == STEPS.size() and farewell:
			farewell.start()
	# Keep the ring on the paving. Remaining paper naturally occludes it.
	echo.position = Vector3(hit.x,0.009,hit.z)
	_age = 0.0
	_ice.set_shader_parameter("age",0.0)
	echo.show()
	return before != tier

func tick(delta: float) -> void:
	if tier == 0:
		return
	if farewell:
		farewell.tick(delta)
	if not _low:
		phase += delta
		_silk.set_shader_parameter("phase",phase)
	if echo.visible:
		_age = minf(DURATION,_age+delta)
		_ice.set_shader_parameter("age",_age/DURATION)
		echo.visible = _age < DURATION
