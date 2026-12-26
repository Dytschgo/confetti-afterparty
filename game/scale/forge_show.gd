extends Node3D
## Three pressure seals and a molten hotel key. The caller owns the mask,
## rewards and clock. Every effect freezes while the player inspects a find.

const KEY_AT := Vector3(-0.13,5.0,-9.25)
const KEY_SCALE := 0.64
const BRASS := Color("ec9539")
const EDGE := Color("ffe392")
const STEEL := Color("39293d")
const HOT := Color("ff6822")
const ICE := Color("48ffe2")
const CASTING = preload("res://assets/props/rebuild/foundry_night_key.glb")
const ECHO_SECONDS := 1.6
# A thin, camera-facing impression of the seal, not a second floor plate.
# Cap its projected diameter when the player is standing right over it.
const ECHO := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float progress;
uniform float visibility_gain = 1.0;
varying vec2 local;
uniform bool reduced;
void vertex() {
	local = VERTEX.xy;
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float extent = min(0.54, max(0.0,-center.z)*0.245/PROJECTION_MATRIX[1][1]);
	// The same picture, up to 2.4 m nearer: the bank in front must not cut it,
	// and the vacuum in the hand still covers it.
	float nearer = max(0.4,1.0-2.4/max(0.1,length(center)));
	extent *= nearer;
	center *= nearer;
	MODELVIEW_MATRIX = mat4(vec4(extent,0.0,0.0,0.0),vec4(0.0,extent,0.0,0.0),
		vec4(0.0,0.0,1.0,0.0),vec4(center,1.0));
}
float stroke(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b-a;
	return length(p-a-ab*clamp(dot(p-a,ab)/dot(ab,ab),0.0,1.0));
}
void fragment() {
	float t = progress;
	vec2 p = vec2(local.x,-local.y);
	float r = length(p);
	float aa = max(fwidth(r),0.006);
	float a = atan(p.y,p.x+0.00001);
	float turn = reduced ? 0.0 : 0.58*smoothstep(0.0,0.64,t);
	float lift = smoothstep(0.0,0.18,t);
	float ring = 0.32+0.20*lift-0.10*smoothstep(0.62,1.0,t);
	float rim = abs(r-ring);
	float facet = cos(8.0*(a+turn));
	float teeth = max(abs(r-ring-0.09)-0.056,0.14*(0.75-facet));
	float tick = min(stroke(p,vec2(-0.25,-0.01),vec2(-0.07,-0.18)),
		stroke(p,vec2(-0.07,-0.18),vec2(0.26,0.19)));
	float gold = 1.0-smoothstep(0.025,0.025+aa,min(rim,teeth+0.025));
	float mark = 1.0-smoothstep(0.049,0.049+aa,tick);
	float edge = 1.0-smoothstep(0.064,0.064+aa,min(tick-0.034,min(rim,teeth+0.025)));
	float spark = 0.0;
	if (!reduced) {
		float spoke = pow(max(0.0,cos(a*12.0+turn)),24.0);
		spark = spoke*(1.0-smoothstep(0.02,0.13,abs(r-0.60-0.26*lift)))*(1.0-smoothstep(0.32,0.71,t));
	}
	vec3 color = mix(vec3(0.075,0.035,0.073),vec3(1.0,0.69,0.18),gold);
	color = mix(color,vec3(0.34,1.0,0.90),mark);
	ALBEDO = mix(color,vec3(1.0,0.91,0.58),spark);
	ALPHA = max(edge,spark)*(1.0-smoothstep(0.50,1.0,t))*visibility_gain;
}
"""
# A survey pin over the current pile surface. Its centre is 55 reference
# pixels above the sweep point, regardless of distance or camera pitch.
const NEEDLE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
uniform int plate_index;
uniform float lift = 0.0;
varying vec2 local;
void vertex() {
	local = VERTEX.xy*32.0;
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float unit = max(0.0,-center.z)/(360.0*abs(PROJECTION_MATRIX[1][1]));
	center.y += (51.0+lift)*unit;
	float extent = unit*32.0;
	MODELVIEW_MATRIX = mat4(vec4(extent,0.0,0.0,0.0),vec4(0.0,extent,0.0,0.0),
		vec4(0.0,0.0,1.0,0.0),vec4(center,1.0));
}
void fragment() {
	vec2 p = local-vec2(0.0,4.0);
	float aa = max(0.35,fwidth(local.x)*0.7);
	float diamond = abs(p.x)+abs(p.y);
	float tip = max(abs(p.y+30.0-abs(p.x)*0.57),abs(p.x)-6.0);
	float outline = min(diamond-24.0,tip-4.0);
	float rim = min(abs(diamond-17.5)-3.0,tip-1.5);
	vec3 enamel = vec3(0.065,0.046,0.071);
	vec3 brass = mix(vec3(0.97,0.53,0.12),vec3(1.0,0.94,0.55),
		smoothstep(-15.0,12.0,p.y-p.x));
	// One, two and three cuts echo the engravings on the actual plates.
	float slot = abs(p.x)-(plate_index==1 ? 2.7 : 0.0);
	if (plate_index==2) { slot = min(slot,abs(slot-5.4)); }
	float pip = max(abs(slot)-1.45,abs(p.y-0.22*p.x)-4.6);
	vec3 metal = mix(brass,enamel,smoothstep(-aa,aa,rim));
	ALBEDO = mix(vec3(0.39,1.0,0.91),metal,smoothstep(-aa,aa,pip));
	vec2 aim = abs(FRAGCOORD.xy-VIEWPORT_SIZE*0.5)*(720.0/VIEWPORT_SIZE.y);
	ALPHA = (1.0-smoothstep(-aa,aa,outline))*smoothstep(20.0,24.0,max(aim.x,aim.y));
}
"""
# The disc of paper a seal wants cleared, drawn over the piles. Its pin floats
# above and could be read as a badge on whatever stands behind it.
const SPOT := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
uniform bool reduced;
void fragment() {
	float r = length(UV-0.5)*2.0;
	float aa = fwidth(r)*1.2;
	float ring = smoothstep(0.80-aa,0.80,r)*(1.0-smoothstep(0.97,0.97+aa,r));
	float beat = reduced ? 0.0 : 0.16*sin(TIME*2.6);
	float spoke = step(0.5,fract(atan(UV.y-0.5,UV.x-0.5)*3.8197));
	float edge = smoothstep(0.70-aa,0.70,r)*(1.0-smoothstep(1.0-aa,1.0,r));
	ALBEDO = mix(vec3(0.065,0.046,0.071),vec3(1.0,0.72,0.20),ring*spoke);
	ALPHA = edge*(0.84+beat);
}
"""
# A thread from the pin down to that disc, so it never reads as a badge.
const THREAD := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
uniform float lift = 0.0;
// The door's name in screen shares. The thread passes behind it.
uniform vec4 plate = vec4(0.0);
varying vec2 local;
void vertex() {
	local = vec2(VERTEX.x*20.0,VERTEX.y);
	vec3 foot = MODELVIEW_MATRIX[3].xyz;
	float unit = max(0.0,-foot.z)/(360.0*abs(PROJECTION_MATRIX[1][1]));
	MODELVIEW_MATRIX = mat4(vec4(120.0*unit,0.0,0.0,0.0),vec4(0.0,(18.0+lift)*unit,0.0,0.0),
		vec4(0.0,0.0,1.0,0.0),vec4(foot,1.0));
}
void fragment() {
	if (all(greaterThan(SCREEN_UV,plate.xy)) && all(lessThan(SCREEN_UV,plate.zw))) {
		discard;
	}
	float x = abs(local.x)*6.0;
	float aa = max(0.3,fwidth(x));
	ALBEDO = mix(vec3(1.0,0.88,0.45),vec3(0.065,0.046,0.071),smoothstep(1.1,1.1+aa,x));
	ALPHA = (1.0-smoothstep(2.6,2.6+aa,x))*0.95;
}
"""
const METAL := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float age = 4.0;
uniform bool reduced;
void fragment() {
	float hit = 1.0-smoothstep(0.0,0.3,abs(age*1.1-UV.y));
	vec3 metal = COLOR.rgb;
	vec3 enamel = mix(vec3(0.14,1.0,0.86),vec3(1.0,0.41,0.055),step(0.5,UV.x));
	metal = mix(metal,enamel,abs(UV.x)*0.54);
	ALBEDO = mix(metal,vec3(1.0,0.96,0.7),hit*(reduced ? 0.40 : 0.91));
}
"""
# The Night Key keeps the lit brass, enamel and jewels of its Blender model.
const MOLTEN := """
shader_type spatial;
uniform float age = 4.0;
uniform bool reduced;
uniform vec3 dye : source_color;
uniform float metal;
uniform float rough;
uniform float glow;
varying float along;
void vertex() {
	along = VERTEX.x;
}
void fragment() {
	// The dark mould fills from bow to teeth, followed by a cooling edge.
	float d = (age-0.08)*8.0-3.6-along;
	float full = smoothstep(-0.1,0.1,d);
	float heat = (1.0-smoothstep(0.0,7.0,d))*0.56*step(0.0,d);
	float hit = (1.0-smoothstep(0.0,1.5,abs(d)))*(reduced ? 0.40 : 0.91);
	ALBEDO = mix(vec3(0.014,0.004,0.005),dye,full);
	METALLIC = metal*full;
	ROUGHNESS = mix(0.75,rough,full);
	EMISSION = mix(dye*glow*full,vec3(1.0,0.07,0.003),heat);
	EMISSION = mix(EMISSION,vec3(1.0,0.91,0.45),hit);
}
"""
const FLARE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float age = 4.0;
uniform bool cast_key;
void fragment() {
	vec2 p = UV*2.0-1.0;
	float t = clamp(age/(cast_key ? 1.7 : 0.87),0.0,1.0);
	float radius = length(p);
	float a = atan(p.y,p.x+0.00001);
	float r = 0.12+0.77*(1.0-pow(1.0-t,3.0));
	float filaments = pow(max(0.0,cos(a*24.0)),18.0);
	float d = abs(radius-r+0.038*abs(sin(6.0*a)));
	float crest = 1.0-smoothstep(0.006,0.038,d);
	float heat = 0.58*(1.0-smoothstep(0.0,0.25,d));
	float tail = smoothstep(0.0,0.15,t)*(1.0-smoothstep(0.58,1.0,t));
	float sparks = filaments*smoothstep(0.0,0.15,radius)*(1.0-smoothstep(0.0,0.32,d));
	ALBEDO = mix(vec3(1.0,0.20,0.02),vec3(1.0,0.95,0.56),crest);
	ALPHA = (heat+crest+sparks)*tail;
}
"""

const Forge = preload("res://game/scale/forge.gd")
var _forge: Forge
var _field
var _sites: Array[Vector2]
var _mask := 0
var _low := false
var _ages := [4.0,4.0,4.0,4.0]
var _plates: Array[MeshInstance3D] = []
var _markers: Array[MeshInstance3D] = []
var _spots: Array[MeshInstance3D] = []
var _threads: Array[MeshInstance3D] = []
var _lifts := [0.0,0.0,0.0]
## Lettering the pins must not cover: the name on the onward door.
var plaque: Node3D
var _aimed := false
## True while a menu lies over the hall. The hall itself does not pause the tree.
var covered := Callable()
var _echoes: Array[MeshInstance3D] = []
var _echo_gain: Array[float] = [1.0,1.0,1.0]
var _flares: Array[MeshInstance3D] = []
var _key: MeshInstance3D
# The chains start on the key's shackles and end at the sheaves of the arch.
const CHAIN_FOOT := 0.24
const CHAIN_LENGTH := 2.0
const EXTRA_CHAIN := 1.75
var _chains: MeshInstance3D
var _cast: Array[ShaderMaterial] = []
var _metal := Shader.new()
var _flare := Shader.new()

func setup(field, sites: Array[Vector2], mask: int, low: bool, forge: Forge) -> void:
	_forge = forge
	_field = field
	_sites = sites.duplicate()
	_mask = mask
	_low = low
	_metal.code = METAL
	_flare.code = FLARE
	var locator := Shader.new()
	locator.code = NEEDLE
	var imprint := Shader.new()
	imprint.code = ECHO
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*2.0
	for i in 3:
		var p := Vector3(sites[i].x,0.009,sites[i].y)
		var plate := _piece(_seal(i),p)
		plate.rotation.x = -PI/2.0
		_plates.append(plate)
		var marker := MeshInstance3D.new()
		var stamp := ShaderMaterial.new()
		stamp.shader = locator
		stamp.set_shader_parameter("plate_index",i)
		stamp.render_priority = 2
		marker.mesh = quad
		marker.material_override = stamp
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.extra_cull_margin = 3.0
		marker.position = p
		add_child(marker)
		_markers.append(marker)
		var spot := MeshInstance3D.new()
		var disc := PlaneMesh.new()
		disc.size = Vector2.ONE*2.42
		spot.name = "Spot"
		spot.mesh = _solid_mesh(disc)
		var glow := ShaderMaterial.new()
		glow.shader = Shader.new()
		glow.shader.code = SPOT
		glow.set_shader_parameter("reduced",low)
		spot.material_override = glow
		spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spot.position.y = 0.06
		marker.add_child(spot)
		_spots.append(spot)
		var thread := MeshInstance3D.new()
		var strip := QuadMesh.new()
		strip.size = Vector2(0.1,1)
		strip.center_offset = Vector3(0,0.5,0)
		var line := ShaderMaterial.new()
		line.shader = Shader.new()
		line.shader.code = THREAD
		thread.name = "Thread"
		thread.mesh = _solid_mesh(strip)
		thread.material_override = line
		thread.extra_cull_margin = 4.0
		thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(thread)
		_threads.append(thread)
		var echo := MeshInstance3D.new()
		var effect := ShaderMaterial.new()
		effect.shader = imprint
		effect.set_shader_parameter("reduced",low)
		echo.mesh = quad
		echo.material_override = effect
		echo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		echo.extra_cull_margin = 0.55
		echo.position = p
		echo.visible = false
		add_child(echo)
		_echoes.append(echo)
		if not low:
			_flash(p+Vector3.UP*0.055,false)
	_key = _casting()
	if not low:
		_flash(KEY_AT+Vector3.FORWARD*0.24,true)
	step(0.0)

func reveal(mask: int) -> void:
	for i in 3:
		if (mask & (1<<i)) and not (_mask & (1<<i)):
			_ages[i] = 0.0
	if mask == 7 and _mask != 7:
		_ages[3] = 0.0
	_mask = mask
	step(0.0)

func strike_die() -> void:
	if _mask != 7:
		return
	# Reuse the press and its reduced-motion timing without rediscovering the key.
	_ages[2] = 0.0
	_echo_gain[2] = 1.0
	(_echoes[2].material_override as ShaderMaterial).set_shader_parameter("visibility_gain",1.0)
	step(0.0)

func engraving_position(i: int) -> Vector3:
	return _echoes[i].global_position

# The nozzle is a virtual world-space endpoint at the apparent tool depth.
# Compare projected centres so a distant seal beside the intake can yield
# just like a nearby one. Once handed off, never pop the check back in.
func clear_intake(camera: Camera3D, nozzle: Vector3) -> void:
	if camera.is_position_behind(nozzle):
		return
	var height := camera.get_viewport().get_visible_rect().size.y
	if height<=0.0:
		return
	var mouth := camera.unproject_position(nozzle)
	for i in 3:
		var age: float = _ages[i]
		if age<=0.40 or not _echoes[i].visible or _echo_gain[i]<=0.0:
			continue
		var source := engraving_position(i)
		if camera.is_position_behind(source):
			continue
		# The halo is an ellipse (Y radius 62% of X). The circular cog
		# accounts for roughly half the combined horizontal extent.
		var offset := mouth-camera.unproject_position(source)
		offset.y /= 0.81
		var gap := offset.length()
		var gain := handoff_gain(age,gap,height)
		if gain<_echo_gain[i]:
			_echo_gain[i] = gain
			(_echoes[i].material_override as ShaderMaterial).set_shader_parameter("visibility_gain",gain)

static func handoff_gain(age: float, gap: float, height: float) -> float:
	var overlap := 1.0-smoothstep(100.0,135.0,gap*720.0/height)
	return 1.0-overlap*smoothstep(0.40,0.58,age)

func beacon(i: int) -> Vector3:
	return _forge.target(_field,i)

# The trigger uses total mass in a 1.25 m disc. Even with 80% gone,
# the centre or a neighbour may still hold paper. Follow continued pulls.
func _surface(site: Vector2) -> float:
	var top: float = _field.height(site)
	for j in 8:
		top = maxf(top,_field.height(site+Vector2.RIGHT.rotated(j*TAU/8.0)*0.28))
	return top

# How far a pin rises, in the pin's reference pixels, to stand above the
# door's name instead of on it. The pin keeps pointing down at its seal.
func _clear_of_plaque(site: Vector3) -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not camera or not is_instance_valid(plaque) or camera.is_position_behind(site) or camera.is_position_behind(plaque.global_position):
		return 0.0
	var unit := 720.0/get_viewport().get_visible_rect().size.y
	var foot := camera.unproject_position(site)*unit
	var sign := _plaque_on(camera,unit)
	var pin := Rect2(foot+Vector2(-27,-83),Vector2(54,70)).grow(3)
	return clampf(pin.end.y-sign.position.y,0.0,150.0) if pin.intersects(sign) else 0.0

func _plaque_on(camera: Camera3D, unit: float) -> Rect2:
	var sign := Rect2(camera.unproject_position(plaque.to_global(Vector3(-0.9,0.17,0)))*unit,Vector2.ZERO)
	for corner: Vector3 in [Vector3(0.9,0.17,0),Vector3(-0.9,-0.36,0),Vector3(0.9,-0.36,0)]:
		sign = sign.expand(camera.unproject_position(plaque.to_global(corner))*unit)
	return sign

## The door's name as shares of the picture: left, top, right, bottom.
func _plate_share() -> Vector4:
	var camera := get_viewport().get_camera_3d()
	if not camera or not is_instance_valid(plaque) or camera.is_position_behind(plaque.global_position):
		return Vector4.ZERO
	var whole := get_viewport().get_visible_rect().size
	var sign := _plaque_on(camera,1.0).grow(whole.y/240.0)
	return Vector4(sign.position.x/whole.x,sign.position.y/whole.y,sign.end.x/whole.x,sign.end.y/whole.y)

# Every frame, also while the tree is paused: the first picture counts.
func _enter_tree() -> void:
	get_tree().process_frame.connect(_lift_pins)

func _exit_tree() -> void:
	get_tree().process_frame.disconnect(_lift_pins)

func _lift_pins() -> void:
	if not is_inside_tree():
		return
	var plate := _plate_share()
	for i in 3:
		# They ignore depth, so a menu would not cover them.
		var shown: bool = not (get_tree().paused or covered.is_valid() and covered.call())
		for part: MeshInstance3D in [_markers[i],_spots[i],_threads[i]]:
			RenderingServer.instance_set_visible(part.get_instance(),shown and part.is_visible_in_tree())
		if _markers[i].visible:
			var lift := _clear_of_plaque(_markers[i].global_position)
			# Out of the way at once, back down at leisure.
			var pace := 26.0 if lift > _lifts[i] else 9.0
			_lifts[i] = lerpf(_lifts[i],lift,1.0-exp(-get_process_delta_time()*pace)) if _aimed else lift
			(_markers[i].material_override as ShaderMaterial).set_shader_parameter("lift",_lifts[i])
			(_threads[i].material_override as ShaderMaterial).set_shader_parameter("lift",_lifts[i])
			(_threads[i].material_override as ShaderMaterial).set_shader_parameter("plate",plate)
	_aimed = is_instance_valid(plaque)

func step(delta: float, _eye := Vector3.INF) -> void:
	for i in 3:
		var found := (_mask & (1<<i)) != 0
		var marker := _markers[i]
		# Match the guide's shutter gate. Ignore occluding paper only in open bays.
		marker.visible = not found and _sites[i].y >= _field.open_min_z
		if marker.visible:
			marker.position = beacon(i)
		_plates[i].visible = found
		if found:
			_tick(i,[_plates[i].material_override],delta)
	_key.visible = _mask == 7
	_chains.visible = _key.visible
	if _key.visible:
		_tick(3,_cast,delta)
		var age: float = _ages[3]
		# Release the mould, hit the stop and swing on the long axis.
		var drop := clampf((age-0.78)/0.30,0.0,1.0)
		var impact := maxf(0.0,age-1.08)
		var decay := exp(-5.8*impact)
		_key.position.y = 0.47*(1.0-drop*drop)+0.12*absf(sin(16.0*impact))*decay
		_key.rotation.x = 0.0 if _low else -0.4*sin(13.0*impact)*decay
		_chains.position.y = _key.position.y+CHAIN_FOOT
		_chains.scale.y = (CHAIN_LENGTH+EXTRA_CHAIN-_key.position.y)/CHAIN_LENGTH

func _tick(i: int, paints: Array, delta: float) -> void:
	var age: float = minf(4.0,_ages[i]+delta)
	if _ages[i] >= 4.0:
		return
	_ages[i] = age
	for paint: ShaderMaterial in paints:
		paint.set_shader_parameter("age",age)
	if i < 3:
		var echo := _echoes[i]
		echo.visible = age < ECHO_SECONDS
		if echo.visible:
			var t := age/ECHO_SECONDS
			var rise := smoothstep(0.0,0.24,t)*(1.0-smoothstep(0.38,1.0,t))
			echo.position.y = _surface(_sites[i])+0.48+rise*(0.17 if _low else 0.34)
			(echo.material_override as ShaderMaterial).set_shader_parameter("progress",t)
	if not _low:
		var flash := _flares[i]
		flash.visible = age < (1.7 if i == 3 else 0.87)
		if flash.visible:
			(flash.material_override as ShaderMaterial).set_shader_parameter("age",age)

func _casting() -> MeshInstance3D:
	# Keep the drop and the chain lengths in the casting's own metres.
	var hanger := Node3D.new()
	hanger.position = KEY_AT
	hanger.scale = Vector3.ONE*KEY_SCALE
	add_child(hanger)
	var model := CASTING.instantiate()
	var node := model.find_child("NightKey",true,false) as MeshInstance3D
	node.owner = null
	node.reparent(hanger,false)
	var brackets := model.find_child("KeyBrackets",true,false) as MeshInstance3D
	_chains = model.find_child("KeyChains",true,false)
	for part: MeshInstance3D in [brackets,_chains]:
		part.owner = null
		part.reparent(hanger,false)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The bracket feet still reach back to the north arch.
	brackets.position.y = EXTRA_CHAIN
	brackets.scale.z = 1.0/KEY_SCALE
	model.free()
	var shader := Shader.new()
	shader.code = MOLTEN
	for i in node.mesh.get_surface_count():
		var source := node.mesh.surface_get_material(i) as StandardMaterial3D
		var paint := ShaderMaterial.new()
		paint.shader = shader
		paint.set_shader_parameter("reduced",_low)
		paint.set_shader_parameter("dye",source.albedo_color)
		paint.set_shader_parameter("metal",source.metallic)
		paint.set_shader_parameter("rough",source.roughness)
		paint.set_shader_parameter("glow",source.emission_energy_multiplier)
		node.set_surface_override_material(i,paint)
		_cast.append(paint)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _piece(mesh: Mesh, p: Vector3, key := false, glow := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var paint := ShaderMaterial.new()
	paint.shader = _flare if glow else _metal
	if glow:
		paint.set_shader_parameter("cast_key",key)
	else:
		paint.set_shader_parameter("reduced",_low)
	node.material_override = paint
	node.mesh = mesh
	node.position = p
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _flash(p: Vector3, key: bool) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(8.4,3.9)*KEY_SCALE if key else Vector2.ONE*2.3
	var flare := _piece(quad,p,key,true)
	flare.visible = false
	if not key:
		flare.rotation.x = -PI/2.0
	_flares.append(flare)

# Every part of one object shares a single opaque surface. Vertex colours
# carve the bright chamfer, dark recess and bevel into the cast metal.
var _batch: SurfaceTool

func _begin() -> void:
	_batch = SurfaceTool.new()
	_batch.begin(Mesh.PRIMITIVE_TRIANGLES)

func _face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,ink: Color) -> void:
	_batch.set_color(ink)
	for p: Vector3 in [a,b,c,a,c,d]:
		_batch.set_uv(Vector2(1.0 if ink == HOT else (-1.0 if ink == ICE else 0.0),Vector2(p.x,p.y).length()))
		_batch.add_vertex(p)

func _bar(at: Vector3, width: float, height: float, depth: float, ink: Color, angle := 0.0) -> void:
	var x := Vector3(cos(angle),sin(angle),0)*width*0.5
	var y := Vector3(-sin(angle),cos(angle),0)*height*0.5
	var z := Vector3.BACK*depth*0.5
	_face(at-x-y+z,at+x-y+z,at+x+y+z,at-x+y+z,ink)
	_face(at-x-y-z,at+x-y-z,at+x+y-z,at-x+y-z,ink)
	for signum in [-1,1]:
		var u := at+x*float(signum)
		var v := at+y*float(signum)
		_face(u-y-z,u+y-z,u+y+z,u-y+z,ink.darkened(0.42))
		_face(v-x-z,v+x-z,v+x+z,v-x+z,ink.lightened(0.28) if signum>0 else ink.darkened(0.36))

func _ring(at: Vector3, inner: float, outer: float, depth: float, ink: Color, sides: int) -> void:
	var z := Vector3.BACK*depth*0.5
	for i in sides:
		var a := Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/sides)
		var b := Vector3.RIGHT.rotated(Vector3.BACK,TAU*(i+1)/sides)
		var u := at+a*outer
		var v := at+b*outer
		var l := at+a*inner
		var r := at+b*inner
		_face(u+z,v+z,r+z,l+z,ink)
		_face(u-z,v-z,r-z,l-z,ink)
		_face(u+z,u-z,v-z,v+z,ink.darkened(0.25-0.23*a.y))
		_face(l+z,l-z,r-z,r+z,ink.darkened(0.26+0.21*a.y))

static func _solid_mesh(plain: PrimitiveMesh) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,plain.get_mesh_arrays())
	return mesh

func _seal(index: int) -> Mesh:
	_begin()
	_ring(Vector3.ZERO,0.001,0.19,0.016,STEEL,16)
	_ring(Vector3.BACK*0.01,0.155,0.178,0.009,BRASS,16)
	_ring(Vector3.BACK*0.01,0.118,0.126,0.008,ICE,24)
	for j in 8:
		var a := j*TAU/8.0
		_bar(Vector3(0.141*cos(a),0.141*sin(a),0.012),0.015,0.013,0.009,EDGE,a)
		_bar(Vector3(0.260*cos(a),0.260*sin(a),-0.002),0.135,0.012,0.005,HOT,a)
	for j in index+1:
		_bar(Vector3((j-index*0.5)*0.046,0,0.014),0.024,0.125,0.014,EDGE,-0.22)
	return _batch.commit()
