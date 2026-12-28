extends "res://game/scale/deliveries/show.gd"
## The clock strikes. The bell counts the hour and draws a ring of light on the
## floor, a planet and its train pass over, and paper sinks out of the sky
## behind the clock's hand: once round one orbit, then round the next.
## A cleared orbit answers with a few seconds of low gravity.
const Orbits = preload("res://game/scale/deliveries/orbital_recipe.gd")
const Worlds = preload("res://game/scale/orrery_worlds.gd")
const Paper = preload("res://game/buried/packed_pile_view.gd")
const Registry = preload("res://game/campaign/boost_registry.gd")
const BELL := preload("res://assets/audio/orbital/toll.wav")
const THUD := preload("res://assets/audio/orbital/escapement.wav")
const WEIGHT := preload("res://assets/audio/orbital/weight.wav")
const RUSTLE := preload("res://assets/audio/valley/paper_rain.wav")
const SWELL := preload("res://assets/audio/valley/awake.wav")
const HOURS := [4,8]
const HOUR_NAME := ["four","eight"]
## Radius of the light curtain per ring. The last one crosses both piers.
const CURTAIN := [3.0,6.2,9.4,24.5]
const FALL := 4.2
const SKY_HEIGHT := 15.0
const SKY_TURN := 0.96
const CLEAN := 0.04
const GRAVITY_SECONDS := 9.0
const GRAVITY_REACH := 4.4
const BOOST := &"low_gravity"
const ICE := Color("57ebff")

const RAIN := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// x: landing time, y: seed, z: fall height. Times in seconds of the strike.
uniform float now = -100.0;
uniform float span = 4.2;
uniform float sway = 1.0;
varying vec3 dye;
varying vec3 facing;
void vertex() {
	float u = (now-INSTANCE_CUSTOM.x)/span+1.0;
	if (u <= 0.0 || u >= 1.0) {
		VERTEX = vec3(0.0);
	} else {
		float s = INSTANCE_CUSTOM.y;
		// It hangs at first and settles gently: a sixth of the weight.
		float h = pow(1.0-u,1.35);
		float a = (2.1+1.7*fract(s*7.3))*now+s*43.0;
		float b = (1.3+1.1*fract(s*3.1))*now+s*17.0;
		mat3 turn = mat3(vec3(cos(a),0.0,-sin(a)),vec3(0.0,1.0,0.0),vec3(sin(a),0.0,cos(a)))
			* mat3(vec3(1.0,0.0,0.0),vec3(0.0,cos(b),sin(b)),vec3(0.0,-sin(b),cos(b)));
		float size = (0.050+0.034*fract(s*11.7))*smoothstep(0.0,0.07,u);
		vec3 path = vec3(0.0,INSTANCE_CUSTOM.z*h,0.0);
		path.xz += sway*vec2(sin(now*0.9+s*31.0),cos(now*0.7+s*23.0))*0.55*sqrt(h);
		// A sheet right in front of the eye would hide the whole orbit.
		size *= smoothstep(0.5,2.2,distance((MODEL_MATRIX*vec4(path,1.0)).xyz,CAMERA_POSITION_WORLD));
		vec3 q = turn*(VERTEX*vec3(size,1.0,size*(0.62+0.38*fract(s*5.9))))+path;
		VERTEX = q;
		facing = turn*vec3(0.0,1.0,0.0);
	}
	dye = COLOR.rgb;
}
void fragment() {
	float light = 0.72+0.34*abs(facing.y)+0.10*facing.x;
	vec3 c = mix(dye,vec3(1.0),0.16)*light;
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
"""
const LIGHT := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 tint : source_color;
uniform float drawn = 0.0;
uniform float energy = 0.0;
uniform float lead = -1.0;
uniform float radius = 3.0;
uniform float half_width = 1.0;
uniform float tall = 2.2;
uniform bool flat_band = false;
// Two curtains at once: down both sides, meeting in the south.
uniform bool twin = false;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment() {
	float turn = fract(atan(world.x,-world.z)/6.2831853);
	if (twin) turn = 1.0-abs(1.0-2.0*turn);
	// The outer orbit only shows where it crosses the two piers.
	float deck = 1.0;
	if (radius > 20.0) {
		float off = world.x < 0.0 ? abs(world.z+1.1)/3.4 : abs(world.z+7.0)/2.7;
		if (off > 1.0) discard;
		deck = 1.0-smoothstep(0.8,1.0,off);
	}
	// Neither wells nor the floating garden are cut by the light.
	if (length(world.xz-vec2(-6.1,-1.1)) < 2.75 || length(world.xz-vec2(6.1,1.45)) < 2.25
		|| length(world.xz-vec2(17.4,-17.55)) < 4.5) discard;
	float shown = 1.0-smoothstep(drawn-0.012,drawn,turn-0.0001);
	float a;
	if (flat_band) {
		float d = abs(length(world.xz)-radius)/half_width;
		if (d > 1.15) discard;
		a = 0.10*(1.0-smoothstep(0.9,1.1,d))+0.42*exp(-pow((d-1.0)*9.0,2.0));
	} else {
		float y = clamp(world.y/tall,0.0,1.0);
		a = pow(1.0-y,2.6)*0.44+0.5*exp(-y*26.0);
	}
	float behind = fract(lead-turn);
	float beam = lead < 0.0 ? 0.0 : twin ? exp(-abs(lead-turn)*16.0) : exp(-behind*16.0)+exp(-(1.0-behind)*60.0);
	ALBEDO = tint*(0.75+1.1*beam);
	ALPHA = clamp(a*deck*energy*shown*(0.72+1.1*beam),0.0,1.0);
}
"""
const RING := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
float hash(vec2 p) { return fract(sin(dot(p,vec2(41.3,289.1)))*43758.5); }
void fragment() {
	vec2 p = UV*2.0-1.0;
	float r = length(p);
	float a = atan(p.y,p.x);
	float band = smoothstep(0.52,0.56,r)*(1.0-smoothstep(0.95,1.0,r));
	band *= 0.55+0.45*sin(r*74.0)*sin(r*23.0+1.0);
	float fleck = hash(floor(vec2(r*46.0,a*38.0)));
	vec3 c = fleck < 0.25 ? vec3(1.0,0.45,0.60) : fleck < 0.5 ? vec3(1.0,0.86,0.50)
		: fleck < 0.75 ? vec3(0.42,0.92,0.84) : vec3(0.62,0.72,1.0);
	c = mix(vec3(0.95,0.86,0.74),c,0.55);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
	ALPHA = band*0.92;
}
"""
const MOTES := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec3 heart;
uniform float now = 0.0;
uniform float amount = 0.0;
varying vec3 dye;
void vertex() {
	float s = INSTANCE_CUSTOM.x;
	float life = fract(now*(0.13+0.08*fract(s*3.7))+s*9.1);
	float r = mix(4.6,0.7,life*life)*(0.55+0.45*fract(s*5.3));
	float a = s*61.0+now*0.55+life*2.0;
	float t = now*1.9+s*37.0;
	mat3 turn = mat3(vec3(cos(t),sin(t),0.0),vec3(-sin(t),cos(t),0.0),vec3(0.0,0.0,1.0))
		* mat3(vec3(1.0,0.0,0.0),vec3(0.0,cos(t*0.7),sin(t*0.7)),vec3(0.0,-sin(t*0.7),cos(t*0.7)));
	float size = 0.052*amount*smoothstep(0.0,0.12,life)*(1.0-smoothstep(0.82,1.0,life));
	VERTEX = turn*(VERTEX*vec3(size,1.0,size*0.7));
	VERTEX += heart+vec3(cos(a)*r,0.05+1.25*life+0.12*sin(t*0.6),sin(a)*r);
	dye = COLOR.rgb*(0.8+0.25*abs(turn[1].y));
}
void fragment() { ALBEDO = OUTPUT_IS_SRGB ? dye : pow(dye,vec3(2.2)); }
"""

var _still := false
var _clock: Node3D
var _hall: Node3D
var _cells: Array[PackedInt32Array] = []
var _full := PackedInt32Array()
var _landed: Array[bool] = [false,false,false,false]
var _done: Array[bool] = [false,false,false,false]
var _wave := -1
var _bells := 0
var _rustle := 0.0
var _rain := MultiMeshInstance3D.new()
var _drops := ShaderMaterial.new()
var _queue := PackedInt32Array()
var _queue_time := PackedFloat32Array()
var _buffer := PackedFloat32Array()
var _filled := 0
var _dyes := PackedColorArray()
var _lights: Array[Array] = []
var _glow: OmniLight3D
var _train := Node3D.new()
var _bodies := Worlds.new()
var _passing := -1.0
var _sky := 0.0
var _sky_goal := 0.0
var _gravity := 0.0
var _pull := 0.0
var _motes := MultiMeshInstance3D.new()
var _floating := ShaderMaterial.new()
var _time := 0.0
var _seen_pulse := -1
var _check := 0.0
var _turn_ring := 0
var _round_pulse := -1
var _finished := false
var _percent := 0
var _nearest := Vector2.INF

func setup(tour_host: Node3D, low_graphics: bool, reduced_motion: bool, started: int) -> void:
	super(tour_host,low_graphics,reduced_motion,started)
	var journey = host.get("journey")
	_still = journey != null and journey.hotel.settings.get("reduce_motion",false) == true
	_clock = host.orbital_clock
	_hall = host.room.map_view
	_finished = host.field.live_count == 0
	for color in Paper.COLORS:
		_dyes.append(color.lightened(0.30))
	Registry.register(BOOST,{"label":"Low Gravity","short":"Gravity","icon":"res://assets/art/boosts/boost_reach.png",
		"color":ICE,"speed_pct":25,"power_pct":25,"reach_m":0.6,"duration":GRAVITY_SECONDS,"vfx_tag":&"reach"})
	_map_rings(started)
	_build_rain()
	_build_lights()
	await Card.beat("orbit lights")
	_build_motes()
	# The reduced-motion show has an empty train. Give it the same
	# lifetime as the show even when none of the planets are built.
	_train.name = "PlanetTrain"
	_train.hide()
	add_child(_train)
	if not _still:
		await _build_train()
	_sky = started*SKY_TURN if not _still else 0.0
	_sky_goal = _sky
	if _hall and _hall.has_method("turn_sky"):
		_hall.turn_sky(_sky)
	if _clock:
		_clock.dial.post = _post(started)
		_clock.dial._mark = _clock.dial.post
		_clock.dial._draw_hands()

static func _post(started: int) -> float:
	return HOURS[started]/12.0 if started < HOURS.size() else 1.0

# Which columns make up each ring, and how much paper it brings. The recipe
# answers the same for ever, so a reload knows which rings are already clear.
func _map_rings(started: int) -> void:
	var field = host.field
	var found: Array = field.get_meta(&"survey") if field.has_meta(&"survey") else survey(field)
	field.remove_meta(&"survey")
	_cells = found[0]
	_full = found[1]
	for ring in 4:
		_landed[ring] = ring/2 < started
		_done[ring] = _landed[ring] and _left(ring) <= _full[ring]*CLEAN

## A tenth of a second of arithmetic. grand_tour.gd runs it beside the card.
static func survey(field) -> Array:
	var started: int = field.released
	var cells: Array[PackedInt32Array] = []
	for ring in 4:
		cells.append(PackedInt32Array())
	var full := PackedInt32Array([0,0,0,0])
	for c in field.cell_count:
		var most: int = field.first[c+1]-field.first[c]
		# Paper that still waits is known; only landed waves are worked out.
		if not most or not started and not field._held[0][c] and not field._held[1][c]:
			continue
		var p: Vector2 = field.centers[c]
		var ring := Orbits.ring_at(p)
		if ring < 0:
			continue
		var coming := floori(most*field.recipe.share(ring/2,p))
		if coming:
			cells[ring].append(c)
			full[ring] += coming
	return [cells,full]

func _left(ring: int) -> int:
	var n := 0
	var remaining: PackedInt32Array = host.field.remaining
	for c in _cells[ring]:
		n += remaining[c]
	return n

func _build_rain() -> void:
	_drops.shader = Shader.new()
	_drops.shader.code = RAIN
	_drops.set_shader_parameter(&"span",FALL)
	_drops.set_shader_parameter(&"sway",0.25 if _still else 1.0)
	var mesh := Paper.piece_mesh(8)
	mesh.surface_set_material(0,_drops)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = 7000 if low else 24000
	many.custom_aabb = AABB(Vector3(-29,-1,-14),Vector3(60,SKY_HEIGHT+6,27))
	_rain.multimesh = many
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.hide()
	add_child(_rain)

func _build_lights() -> void:
	var shader := Shader.new()
	shader.code = LIGHT
	for ring in 4:
		var paints: Array = []
		var tube := CylinderMesh.new()
		tube.top_radius = CURTAIN[ring]
		tube.bottom_radius = CURTAIN[ring]
		tube.height = 3.4 if ring == 3 else 2.2
		tube.cap_top = false
		tube.cap_bottom = false
		tube.radial_segments = 96
		tube.rings = 1
		var band := PlaneMesh.new()
		band.size = Vector2.ONE*(CURTAIN[ring]+3.0)*2.0
		for mesh: Mesh in [tube,band]:
			if ring == 3 and mesh == band:
				continue
			var paint := ShaderMaterial.new()
			paint.shader = shader
			paint.set_shader_parameter(&"tint",ICE)
			paint.set_shader_parameter(&"radius",CURTAIN[ring])
			paint.set_shader_parameter(&"twin",ring == 2)
			paint.set_shader_parameter(&"half_width",1.2)
			paint.set_shader_parameter(&"tall",tube.height)
			paint.set_shader_parameter(&"flat_band",mesh == band)
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.material_override = paint
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.position.y = 0.04 if mesh == band else tube.height*0.5
			node.hide()
			add_child(node)
			paints.append([node,paint])
		_lights.append(paints)
	if not low:
		_glow = OmniLight3D.new()
		_glow.light_color = ICE
		_glow.omni_range = 7.5
		_glow.light_energy = 0.0
		_glow.shadow_enabled = false
		_glow.hide()
		add_child(_glow)

func _build_motes() -> void:
	_floating.shader = Shader.new()
	_floating.shader.code = MOTES
	var mesh := Paper.piece_mesh(8)
	mesh.surface_set_material(0,_floating)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = 160 if low else 420
	many.custom_aabb = AABB(Vector3(-32,-2,-16),Vector3(64,12,32))
	for i in many.instance_count:
		many.set_instance_transform(i,Transform3D.IDENTITY)
		many.set_instance_color(i,_dyes[i%_dyes.size()])
		many.set_instance_custom_data(i,Color(fposmod(i*0.61803,1.0),0,0,0))
	_motes.multimesh = many
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes.hide()
	add_child(_motes)

# Planet, moon and sun in one line. They stand on a wheel whose axle runs
# east to west through the court, so the train rises behind the counter,
# crosses overhead and sets behind the great dial.
func _build_train() -> void:
	var rows := [[Worlds.ICE,6.4,0.0,46.0],[Worlds.MOON,2.5,0.40,48.0],[Worlds.SUN,3.4,0.70,50.0]]
	for row: Array in rows:
		await Card.beat("planet")
		var body: Node3D = _bodies.make(row[0],row[1],low or row[0] != Worlds.ICE)
		var spoke := Node3D.new()
		spoke.rotation.x = row[2]
		body.position = Vector3(0,row[3],0)
		body.rotation.z = 0.35
		spoke.add_child(body)
		_train.add_child(spoke)
		if row[0] == Worlds.ICE:
			var disc := PlaneMesh.new()
			disc.size = Vector2.ONE*27.0
			var paint := ShaderMaterial.new()
			paint.shader = Shader.new()
			paint.shader.code = RING
			disc.material = paint
			var ring := MeshInstance3D.new()
			ring.mesh = disc
			ring.rotation = Vector3(0.62,0,0.30)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(ring)

## Eight strikes are quicker and come from two sides at once.
func seconds(wave: int) -> float:
	return 19.0 if wave == 0 else 14.0

func warning(_wave_index: int) -> float:
	return 5.0

func line(wave: int) -> String:
	return "The clock strikes %s   ·   Paper from the sky" % HOUR_NAME[wave]

func begin(wave: int) -> void:
	_wave = wave
	_bells = 0
	_rustle = 0.0
	_drops.set_shader_parameter(&"now",-100.0)
	var landing: PackedInt32Array = host.field._landing
	var fronts: PackedFloat32Array = host.field._landing_front
	var many := _rain.multimesh
	var n := many.instance_count
	_queue.resize(n)
	_queue_time.resize(n)
	for i in n:
		# An even walk through the landing order keeps the curtain equally dense.
		var at := int(float(i)*landing.size()/n)
		_queue[i] = landing[at]
		_queue_time[i] = fronts[at]*seconds(wave)
	_buffer.resize(n*20)
	_filled = 0
	_passing = 0.0
	if not _still:
		_train.show()
		_sky_goal += SKY_TURN

# Spread over the warning so that no single frame carries the whole load.
func _fill(limit: int) -> void:
	var field = host.field
	var n := _queue.size()
	if _filled >= n:
		return
	var held: PackedInt32Array = field._held[_wave]
	var stop := mini(n,_filled+limit)
	for i in range(_filled,stop):
		var c := _queue[i]
		var p: Vector2 = field.centers[c]
		var s := fposmod(i*0.754877,1.0)
		var top: float = (field.remaining[c]+held[c])*field.rise
		var o := i*20
		_buffer[o] = 1.0
		_buffer[o+3] = p.x+(fposmod(s*17.0,1.0)-0.5)*0.4
		_buffer[o+5] = 1.0
		_buffer[o+7] = top*fposmod(s*29.0,1.0)
		_buffer[o+10] = 1.0
		_buffer[o+11] = p.y+(fposmod(s*13.0,1.0)-0.5)*0.4
		var dye := _dyes[(i*5+int(s*13.0))%_dyes.size()]
		_buffer[o+12] = dye.r
		_buffer[o+13] = dye.g
		_buffer[o+14] = dye.b
		_buffer[o+15] = 1.0
		_buffer[o+16] = _queue_time[i]+fposmod(s*41.0,1.0)*0.5
		_buffer[o+17] = s
		_buffer[o+18] = SKY_HEIGHT*(0.82+0.3*fposmod(s*7.0,1.0))
	_filled = stop
	if stop == n:
		_rain.multimesh.buffer = _buffer
		_rain.show()

## False while the bells still count down to the fall.
var _falling := false

func advance(wave: int, t: float, delta: float) -> void:
	var now := t*seconds(wave)
	var first := wave*2
	_falling = t >= 0.0
	if t < 0.0:
		var gone := now+warning(wave)
		_fill(ceili(_queue.size()*delta/2.5))
		var tolls: int = HOURS[wave]
		var due := clampi(floori(gone/(4.3/tolls))+1,0,tolls)
		if due > _bells:
			_bells = due
			_toll(_bells == tolls)
		_light(first,clampf(gone/4.3,0.0,1.0),1.0,-1.0)
	else:
		_fill(_queue.size())
		var half := clampi(int(t*2.0),0,1)
		var turn := fposmod(t*2.0,1.0) if t < 1.0 else 1.0
		if half == 1 and not _landed[first]:
			_landed[first] = true
			_light(first,1.0,0.0,-1.0)
			_toll(true)
		_light(first+half,1.0,1.0,minf(turn/0.86,1.0) if wave else turn/0.86 if turn < 0.86 else -1.0)
		# With two curtains the hand walks with the eastern one, to the south.
		_clock.dial.guide(fposmod(turn/0.86*(0.5 if wave else 1.0),1.0) if turn < 0.86 else 0.5 if wave else 0.999)
		_rustle -= delta
		if _rustle <= 0.0:
			_rustle = randf_range(1.45,1.85)
			host.sound._play_world(&"strike_rain",RUSTLE,2.4,randf_range(0.85,1.08))
	# Paper is in the air before the first of it lands.
	_drops.set_shader_parameter(&"now",now)
	if _glow and t >= 0.0:
		var ring := first+clampi(int(t*2.0),0,1)
		var angle := minf(fposmod(t*2.0,1.0)/0.86,1.0)*TAU*(0.5 if wave else 1.0)
		var r: float = CURTAIN[ring]
		_glow.visible = ring < 3
		_glow.position = Vector3(sin(angle)*r,2.6,-cos(angle)*r)
		_glow.light_energy = 2.2

func finish(wave: int) -> void:
	for ring in [wave*2,wave*2+1]:
		_landed[ring] = true
		_light(ring,1.0,0.0,-1.0)
	_rain.hide()
	if _glow:
		_glow.hide()
	_wave = -1
	_clock.dial.release(_post(wave+1))

func _toll(deep: bool) -> void:
	var duck := 0.50 if host._audio and host._audio.speaking() else 1.0
	host.sound._play_world(&"strike_bell",BELL,0.36*duck,0.84 if deep else 1.0)
	host.sound._play_world(&"strike_weight",THUD,0.50*duck,0.86 if deep else 1.0)
	host.sound._play_world(&"strike_low",WEIGHT,0.55*duck,0.86 if deep else 1.0)

func _light(ring: int, drawn: float, energy: float, lead: float) -> void:
	for pair: Array in _lights[ring]:
		pair[0].visible = energy > 0.0
		pair[1].set_shader_parameter(&"drawn",drawn)
		pair[1].set_shader_parameter(&"energy",energy)
		pair[1].set_shader_parameter(&"lead",lead)

## How long the woken clock keeps the goal line to itself.
var _cue := 9.0

func _process(delta: float) -> void:
	if not host or not host.playing:
		return
	if _clock and _clock.awake and _cue > 0.0:
		_cue -= delta
	_time += delta
	_move_sky(delta)
	if host.field.live_count == 0:
		if not _finished:
			_finished = true
			_done.fill(true)
			_midnight()
	elif host.field.pulse != _seen_pulse:
		_check -= delta
		if _check <= 0.0:
			# One ring a frame. Paper taken half way round calls for another round.
			if _turn_ring == 0:
				_round_pulse = host.field.pulse
			_count_ring(_turn_ring)
			_turn_ring = (_turn_ring+1)%4
			_check = 0.02 if _turn_ring else 0.25
			if _turn_ring == 0:
				_seen_pulse = _round_pulse
	_float(delta)

func _move_sky(delta: float) -> void:
	if absf(_sky_goal-_sky) > 0.0005:
		_sky += (_sky_goal-_sky)*(1.0-exp(-0.17*delta))
		_hall.turn_sky(_sky)
	if _passing < 0.0 or _still:
		return
	_passing += delta/26.0
	if _passing >= 1.0:
		_passing = -1.0
		_train.hide()
		return
	_bodies.tick(delta*3.0)
	# From below the south rail to below the north one.
	_train.rotation.x = lerpf(1.95,-2.75,_passing)

func _current() -> int:
	for ring in 4:
		if _landed[ring] and not _done[ring]:
			return ring
	return -1

func _count_rings() -> void:
	for ring in 4:
		_count_ring(ring)

func _count_ring(ring: int) -> void:
	if not _landed[ring] or _done[ring]:
		return
	var left := _left(ring)
	if left <= _full[ring]*CLEAN:
		_done[ring] = true
		_reward()
	elif ring == _current():
		_percent = clampi(int(100.0*(1.0-float(left)/_full[ring])),0,99)
		_seek(ring)

# The nearest paper of this orbit, for the arrow.
func _seek(ring: int) -> void:
	var from := Vector2(host.eye.position.x,host.eye.position.z)
	var remaining: PackedInt32Array = host.field.remaining
	var centers: PackedVector2Array = host.field.centers
	var near := INF
	_nearest = Vector2.INF
	for c in _cells[ring]:
		if remaining[c]:
			var d := from.distance_squared_to(centers[c])
			if d < near:
				near = d
				_nearest = centers[c]

func _reward() -> void:
	_gravity = GRAVITY_SECONDS
	host._message("Orbit clear   ·   Low gravity")
	host.sound._play_world(&"low_gravity",SWELL,0.55,1.18)
	host.dirty = true
	if host.journey:
		host.journey.boosts.grant(BOOST,GRAVITY_SECONDS)
		host.journey.boosts.apply_to_kit(host.journey.kit,host.journey.milestone)

# While gravity is off, paper around the player rises and drifts to the held
# vacuum by itself, on top of what the nozzle takes.
func _float(delta: float) -> void:
	_gravity = maxf(0.0,_gravity-delta)
	var amount := smoothstep(0.0,1.2,_gravity)
	_motes.visible = amount > 0.0
	if amount <= 0.0:
		return
	var eye: Vector3 = host.eye.global_position
	_floating.set_shader_parameter(&"heart",Vector3(eye.x,eye.y-1.64,eye.z))
	_floating.set_shader_parameter(&"now",_time)
	_floating.set_shader_parameter(&"amount",amount)
	_pull -= delta
	if _pull > 0.0:
		return
	_pull = 0.15
	if not host.journey or not host._vacuum_owned() or not host._suction_down() or not host._can_draw_paper() \
			or host._inside_service() or host._in_gallery() or host._on_ice() or host.ride.mounted or host.shopping:
		return
	var field = host.field
	var limit := mini(int(host.journey.kit.power(24)*0.8),host.tour.capacity()-host.tour.bin)
	if limit <= 0:
		return
	field.taken.clear()
	field.dirty_prefix = 0
	var count: int = field._take_disc(eye,Vector3(eye.x,0,eye.z),limit,GRAVITY_REACH,false)
	if count <= 0:
		return
	if not host.tour.collect(count):
		push_error("Invalid low gravity collection")
		return
	host.journey.commit_main_pickup()
	host.dirty = true
	host.view.apply_pull(false,false,true)
	for item: Array in host.view._flights:
		if item[2] == 0.0:
			item[3] *= 2.6
	if host.updraft:
		host.updraft.refresh()
	if host.link:
		host.link.refresh()
	host._after_skill_pickup()

# The last piece is gone and the gold hand reaches twelve.
func _midnight() -> void:
	_toll(true)
	host.sound._play_world(&"low_gravity",SWELL,0.6,0.9)
	if not _still:
		_passing = 0.0
		_train.show()

## The goal line sends the eyes to the sky.
func sky_cue() -> bool:
	return _wave >= 0 and not _sweeping()

## One action and what it gives. Empty once the strikes are over.
func goal() -> String:
	if _wave >= 0 and not _falling:
		return "Look up: two curtains gather over the rim" if _wave else "Look up: a ring of paper gathers"
	if _wave >= 0 and not _sweeping():
		return "Look up: two curtains close round the rim" if _wave else "Look up: paper is falling in a ring"
	var ring := _current()
	if ring >= 0:
		return "Clear the %s for low gravity   %d%%" % [["inner orbit","middle orbit","rim","two piers"][ring],_percent]
	var started: int = host.field.released
	# The clock says what it wants as soon as it wakes. Then the annex may speak,
	# but only for the first tenth.
	if started < HOURS.size() and (started > 0 or host.tour.removed*10 > host.field.total \
			or _clock.awake and (_cue > 0.0 or host.service.claimed)):
		var left := maxi(1,host.field.floor_left()-int(host.field.total*host.field.recipe.trigger(started)))
		return "Clear %s: the clock strikes %s" % ["%dM" % ceili(left/1e6) if left >= 1000000 else host.short_count(left).replace(".0k","k"),HOUR_NAME[started]]
	return ""

## The first orbit of this strike is down and can be swept while the next one falls.
func _sweeping() -> bool:
	return _landed[_wave*2] and _current() >= 0

## Where the rest of the orbit lies. Silent while the player stands in it.
func waypoint() -> Vector2:
	if _wave >= 0 and not _sweeping() or _current() < 0 or not _nearest.is_finite():
		return Vector2.INF
	var from := Vector2(host.eye.position.x,host.eye.position.z)
	return _nearest if from.distance_to(_nearest) > 3.0 else Vector2.INF
