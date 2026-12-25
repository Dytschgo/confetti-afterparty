extends Node3D
## Twenty-four successful pulls within the streak window light the arena.
## The ledger owns all collection and payouts. Only the encore flag is saved.
const TARGET := 24
const DURATION := 3.0
const LOCAL_SECONDS := 1.72
const THEME := preload("res://ui/ui_theme.gd")
# Match the 24 marquee meters at the actual pickup point. A single envelope
# drives the sweep outward and back down. No blinking or camera overlay.
const LOCAL_DISPLAY := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float progress;
uniform bool low;
void fragment() {
	vec2 p = 2.0*UV-1.0;
	float t = progress;
	float rise = low ? 0.72 : 1.0-pow(1.0-min(1.0,t*1.73),3.0);
	float r = length(p);
	float aa = clamp(fwidth(r),0.003,0.035);
	float angle = atan(p.y,p.x+0.00001);
	float sector = (angle+3.14159265)*3.81971863;
	float axis = (floor(sector)+0.5)*0.26179939;
	float across = 0.5+0.5*cos(axis);
	float slot = abs(fract(sector)-0.5);
	float gap = 1.0-smoothstep(0.29,0.39,slot);
	// Twin banks light from the bottom centre towards the crown.
	float height = 0.5-0.5*sin(axis);
	float pulse = low ? 0.35 : 1.0-smoothstep(0.0,0.34,abs(1.8*t-height));
	float base = 0.24+0.21*rise;
	float amplitude = 0.10+0.085*(0.5+0.5*cos(axis*6.0))+0.19*pulse;
	float u = r-base;
	float span = smoothstep(-aa,aa,u)*(1.0-smoothstep(amplitude-aa,amplitude+aa,u));
	float meter = gap*span;
	if (!low) {
		meter *= 0.46+0.54*(1.0-smoothstep(0.31,0.48,abs(fract(u*22.0)-0.5)));
	}
	float cap = gap*(1.0-smoothstep(0.012,0.012+aa,abs(u-amplitude-0.041)));
	float rim = 1.0-smoothstep(0.006,0.006+aa,abs(u+0.03));
	float corona = (1.0-smoothstep(0.0,0.105,abs(u)))*0.20;
	vec3 gold = vec3(1.0,0.83,0.33);
	vec3 foil = mix(vec3(0.04,0.98,1.0),vec3(1.0,0.14,0.52),across);
	foil = mix(foil,gold,pulse*0.58);
	float envelope = smoothstep(0.0,0.10,t)*(1.0-smoothstep(0.51,1.0,t));
	ALBEDO = mix(foil,gold,cap);
	ALPHA = min(1.0,0.95*meter+cap+0.73*rim+corona)*envelope;
}
"""
const DISPLAY := """
shader_type spatial;
render_mode unshaded;
uniform float hits;
uniform float wave;
uniform bool low;
uniform float board = 0.0;
void fragment() {
	// A row of 24 meters, each with a continuous foot and seven LED segments.
	vec2 uv = vec2(UV.x,1.0-UV.y);
	vec2 coord = uv * vec2(24.0,8.0);
	vec2 cell = floor(coord);
	vec2 edge = abs(fract(coord)-0.5);
	float plate = 1.0-smoothstep(0.34,0.45,max(edge.x,edge.y));
	float active_bar = step(cell.x+1.0,hits);
	float peak = 4.5+1.8*sin(cell.x*0.94+wave*5.5)+1.1*cos(cell.x*2.2-wave*3.5);
	float head = (1.0-smoothstep(0.0,0.15,abs(uv.x-4.0*wave+0.16)))*step(24.0,hits);
	float level = smoothstep(cell.y-0.4,cell.y+0.4,peak+head*3.0);
	vec3 ink = vec3(0.009,0.016,0.045);
	vec3 color = mix(vec3(0.02,0.86,0.91),vec3(1.0,0.11,0.41),uv.x);
	color = mix(color,vec3(1.0,0.78,0.32),smoothstep(4.5,7.0,cell.y));
	float idle = cell.y < 1.0 ? 0.34 : 0.085;
	float power = mix(idle,mix(0.16,1.0,level),active_bar);
	if (!low) {
		color = mix(color,vec3(1.0,0.91,0.58),head);
		ink += 0.12*power*color;
	}
	// A line of words covers the meters. Two rows stay lit along the edges.
	float edge_row = step(cell.y,0.5)+step(6.5,cell.y);
	float words = 0.05+0.75*edge_row;
	power = mix(power,words,board);
	ALBEDO = ink+color*power*plate;
}
"""

# Run the bow wave across the authored lenses, roof hoops and truss fixtures.
# The two batches keep their original meshes and don't add a lighting pass.
const RIBBONS := """
shader_type spatial;
render_mode unshaded;
uniform vec3 original : source_color;
uniform vec3 final_tint : source_color;
uniform float wave;
varying float path;
void vertex() {
	vec3 p = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	path = clamp((p.z+11.0+abs(p.x)*0.44)/28.0,0.0,1.0);
}
void fragment() {
	float gap = 1.4*wave-0.2-path;
	float crest = 1.0-smoothstep(0.0,0.19,abs(gap));
	vec3 hue = mix(original,final_tint,smoothstep(-0.1,0.1,gap));
	ALBEDO = mix(hue,vec3(1.0,0.9,0.54),crest);
}
"""

var hits := 0
var discovered := false
var wave := 0.0
var screen := ShaderMaterial.new()
var caption := Label3D.new()
var digits := Label3D.new()
var ribbons: Array[ShaderMaterial] = []
var fills: Array[OmniLight3D] = []
var original_colors: Array[Color] = []
var _stage_energy: Array[float] = []
var reduced := false
var local_wave := MeshInstance3D.new()
var local_ink := ShaderMaterial.new()
## Pulls in a row since the lights came on. The sign counts them for fun.
var run := 0
var best := 0
var banner := Label3D.new()
var under := Label3D.new()
var streak_ring := MeshInstance3D.new()
var streak_ink := ShaderMaterial.new()
var _streak_glow := 0.0
var _prize: Node3D
# Twenty-four short strokes round the spot being swept, one for each pull.
const STREAK_RING := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float hits;
uniform float glow;
void fragment() {
	vec2 p = 2.0*UV-1.0;
	float r = length(p);
	float turn = fract(atan(p.x,-p.y)/6.2831853+1.0)*24.0;
	float mark = 1.0-smoothstep(0.30,0.38,abs(fract(turn)-0.5));
	float lit = step(floor(turn)+1.0,hits);
	float newest = lit*step(hits-1.5,floor(turn));
	float aa = max(fwidth(r),0.004);
	float band = smoothstep(0.80-aa,0.80,r)*(1.0-smoothstep(0.93+0.05*newest,0.93+0.05*newest+aa,r));
	vec3 tint = mix(vec3(0.05,0.85,0.95),vec3(1.0,0.16,0.50),hits/24.0);
	ALBEDO = mix(vec3(0.02,0.03,0.09),mix(tint,vec3(1.0,0.86,0.42),newest),lit);
	ALPHA = band*mark*mix(0.42,1.0,lit)*glow;
}
"""

func setup(room: Node3D, restored: bool, low: bool) -> void:
	name = "ArenaShow"
	reduced = low
	var art := load("res://assets/props/arena-marquee.glb") as PackedScene
	var sign := art.instantiate() as Node3D
	add_child(sign)
	sign.position = Vector3(0,5.72,-10.39)
	var meters := MeshInstance3D.new()
	var face := QuadMesh.new()
	face.size = Vector2(5.04,1.40)
	screen.shader = Shader.new()
	screen.shader.code = DISPLAY
	screen.set_shader_parameter("low",low)
	face.material = screen
	meters.mesh = face
	meters.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	meters.position = Vector3(0.96,0,0.115)
	sign.add_child(meters)
	_label(sign,caption,0.30,0.31,Color("70faff"))
	_label(sign,digits,-0.19,0.43,Color("ffdf85"))
	_label(sign,banner,0.0,1.0,Color("ffdf85"))
	banner.position = Vector3(0,-0.02,0.15)
	banner.outline_size = 10
	banner.outline_modulate = Color("0b0820")
	banner.hide()
	_label(sign,under,-0.42,0.34,Color.WHITE)
	under.position = Vector3(0,-0.40,0.15)
	under.outline_size = 10
	under.outline_modulate = Color("0b0820")
	under.hide()
	if not low:
		for node in room.get_children():
			if node is OmniLight3D:
				fills.append(node)
				original_colors.append(node.light_color)
	# The room lighting pass inspects every mesh, including on restore.
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE*2.0
	local_wave.mesh = disc
	local_wave.hide()
	add_child(local_wave)
	streak_ink.shader = Shader.new()
	streak_ink.shader.code = STREAK_RING
	streak_ring.mesh = disc
	streak_ring.material_override = streak_ink
	streak_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streak_ring.hide()
	add_child(streak_ring)
	discovered = restored
	if restored:
		hits = TARGET
		wave = 1.0
		_start_show()
	else:
		local_ink.shader = Shader.new()
		local_ink.shader.code = LOCAL_DISPLAY
		local_ink.set_shader_parameter("low",low)
		local_wave.material_override = local_ink
		local_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_refresh()

func _label(sign: Node3D, label: Label3D, y: float, size: float, tint: Color) -> void:
	label.font = THEME.font(700,true,1)
	label.font_size = 96
	label.pixel_size = size/96.0
	label.outline_size = 0
	label.position = Vector3(-2.54,y,0.12)
	label.modulate = tint
	sign.add_child(label)

func _refresh() -> void:
	var counting := discovered and run > 1 # One pull is no streak yet.
	caption.text = "STREAK" if counting or not discovered else "ENCORE"
	digits.text = str(run) if counting else "%02d / 24" % hits
	screen.set_shader_parameter("hits",float((run-1)%TARGET+1 if counting else hits))
	if not discovered:
		streak_ink.set_shader_parameter("hits",float(hits))

## Words across the whole sign, for the band's encores: one big line, and
## below it a small one that says what it means.
func announce(words: String, tint: Color, meaning := "") -> void:
	banner.text = words
	banner.modulate = tint
	var width: float = banner.font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,banner.font_size).x
	banner.pixel_size = minf((0.80 if meaning else 1.02 if words.length() > 1 else 1.5)/96.0,6.6/maxf(1.0,width))
	banner.position.y = 0.20 if meaning else -0.02
	under.text = meaning
	width = under.font.get_string_size(meaning,HORIZONTAL_ALIGNMENT_LEFT,-1,under.font_size).x
	under.pixel_size = minf(0.40/96.0,5.9/maxf(1.0,width))
	under.visible = not meaning.is_empty()
	banner.show()
	caption.hide()
	digits.hide()
	screen.set_shader_parameter("board",1.0)

func release() -> void:
	banner.hide()
	under.hide()
	caption.show()
	digits.show()
	screen.set_shader_parameter("board",0.0)

## A finished game sends its prize out onto the floor.
func won(site: int, host: Node3D) -> void:
	if site == 0:
		encore()
	if not _prize:
		_prize = load("res://game/scale/deliveries/neon_prize.gd").new()
		add_child(_prize)
		_prize.setup(host,reduced)
	_prize.launch(site)

func reset_streak() -> void:
	if discovered:
		if run:
			run = 0
			_refresh()
		return
	if hits:
		hits = 0
		_refresh()

func collect(hit := Vector3.INF) -> bool:
	if discovered:
		run += 1
		best = maxi(best,run)
		_refresh()
		return false
	hits += 1
	discovered = hits == TARGET
	_refresh()
	_follow_streak(hit)
	if discovered:
		wave = 0.0
		_strike(hit)
		_start_show()
	return discovered

## The count goes where the player looks: round the spot being swept.
func _follow_streak(hit: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	if discovered or not hit.is_finite() or camera == null:
		_streak_glow = 0.0
		streak_ring.hide()
		return
	var distance := camera.global_position.distance_to(hit)
	if distance < 0.6:
		return
	var center := hit.move_toward(camera.global_position,minf(0.30,0.2*distance))
	streak_ring.global_transform = preload("res://game/scale/pulse_iris.gd").deck_pose(camera,center,minf(0.95,0.32*distance),2.0)
	streak_ring.show()
	_streak_glow = 1.0
	streak_ink.set_shader_parameter("glow",1.0)

func _strike(hit: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	if not hit.is_finite() or camera == null:
		return
	# Seat the display just above the picked face. Keep the centre open and
	# bound the angle at close range. Turning away leaves it in the room.
	var sight := camera.global_position-hit
	var distance := sight.length()
	if distance < 0.30:
		return
	var offset := minf(0.28,0.16*distance)
	var radius := minf(1.72,(distance-offset)*0.54)
	var center := hit+sight.normalized()*offset
	local_wave.global_transform = preload("res://game/scale/pulse_iris.gd").deck_pose(camera,center,radius,2.0)
	local_wave.show()

func stage_intensity(intensity: float) -> void:
	if _stage_energy.is_empty():
		for lamp in fills:
			_stage_energy.append(lamp.light_energy)
	for i in fills.size():
		fills[i].light_energy = _stage_energy[i]*(1.0+0.8*intensity)

func encore() -> void:
	# The concert can play again without completing or erasing a clean streak.
	wave = 1.0 if reduced else 0.0
	_start_show()

func _start_show() -> void:
	if not reduced and ribbons.is_empty():
		var shader := Shader.new()
		shader.code = RIBBONS
		# The old hall has one batch. The three new wings use separate
		# meshes, but only explicitly named lighting strips join the show.
		var legacy := get_parent().find_child("NeonHall",true,false) as MeshInstance3D
		var parts: Array = [legacy] if legacy else get_parent().find_children("*","MeshInstance3D",true,false)
		for part in parts:
			var hall := part as MeshInstance3D
			if not hall.mesh:
				continue
			for i in hall.mesh.get_surface_count():
				var lens := hall.get_active_material(i) as StandardMaterial3D
				if lens and lens.resource_name in ["Lens","Accent"]:
					var mat := ShaderMaterial.new()
					mat.shader = shader
					mat.set_shader_parameter("original",lens.albedo_color)
					mat.set_shader_parameter("final_tint",Color("ffc85a") if lens.resource_name == "Lens" else Color("65ffcc"))
					hall.set_surface_override_material(i,mat)
					ribbons.append(mat)
	_illuminate()

func tick(delta: float) -> void:
	if _streak_glow > 0.0:
		_streak_glow = maxf(0.0,_streak_glow-delta*1.1)
		streak_ink.set_shader_parameter("glow",smoothstep(0.0,0.5,_streak_glow))
		streak_ring.visible = _streak_glow > 0.0
	if (not discovered and ribbons.is_empty()) or wave >= 1.0:
		return
	wave = minf(1.0,wave+delta/DURATION)
	_illuminate()

func _illuminate() -> void:
	screen.set_shader_parameter("wave",wave)
	if local_wave.visible:
		var progress := minf(1.0,wave*DURATION/LOCAL_SECONDS)
		local_ink.set_shader_parameter("progress",progress)
		if progress >= 1.0:
			local_wave.hide()
	for mat in ribbons:
		mat.set_shader_parameter("wave",wave)
	for i in fills.size():
		var lamp := fills[i]
		var travel := (lamp.position.z+11.0)/22.0
		var phase := wave*1.4-0.2-travel
		var strength := 1.0-smoothstep(0.0,0.23,absf(phase))
		var tint := Color("ffbc65") if lamp.position.x < 0 else Color("74ffde")
		var settled := original_colors[i].lerp(tint,0.35*smoothstep(-0.1,0.1,phase))
		lamp.light_color = settled.lerp(tint,0.66*strength)
