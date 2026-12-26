extends Node3D
## The garden's own works. Four warm springs lie under the paper, one below
## each wind rose. Uncover one and its corner thaws. Its sap runs along a brass
## channel in the floor as far as the channel is clear, so the player sweeps it
## a way to its jar on the press. Every juice is pressed by another touch: pump,
## hold, strike on the swing, crack the ice. The glass clips to the vacuum while
## the juice lasts and spring spreads through the hall. With all four running
## and most of the floor clear, the cherry blooms.
const Controls = preload("res://game/controls.gd")
const OneTask = preload("res://game/campaign/one_task.gd")
const Lettering = preload("res://game/lettering.gd")
const Layout = preload("res://game/scale/maps/winter/layout.gd")
const Registry = preload("res://game/campaign/boost_registry.gd")
const PRESS_ART := preload("res://assets/props/rebuild/winter_juice_press.glb")
const SPRING_ART := preload("res://assets/props/rebuild/winter_spring.glb")
const GLASS_ART := preload("res://assets/props/rebuild/winter_juice_glass.glb")
const SPARKLE := preload("res://assets/audio/winter/bottle_sparkle.wav")
const JAR_FULL := preload("res://assets/audio/winter/tonic_winter.wav")
const CLIP_ON := preload("res://assets/audio/winter/tonic_citrus.wav")
## What each juice does, by ear: the nozzle opens, the wheels run, the motor
## winds up, the ice sings.
const FEEL := [preload("res://assets/audio/machine/magnet_1.wav"),preload("res://assets/audio/collector/traction.wav"),
	preload("res://assets/audio/machine/overdrive_1.wav"),preload("res://assets/audio/sweep/glass_clear.ogg")]
const FEEL_GAIN := [0.62,0.26,0.55,0.40]
const RATCHET := preload("res://assets/audio/arcade/ratchet.wav")
const PUFF := preload("res://assets/audio/arcade/plunger.wav")
const DRINK := preload("res://assets/audio/boss/flask.wav")
const BLOOM := preload("res://assets/audio/valley/sunset_swell.wav")
const RUNNING := preload("res://assets/audio/winter/spring.wav")
const FALLS := preload("res://assets/audio/winter/waterfall.wav")
const COUNT := 4
const ALL := 15
const NAMES := ["leaf","rose","citrus","frost"]
const PRIZES := ["wider suction","faster steps","stronger pull","all three at once"]
const HUES := [Color("5fe79a"),Color("ff85ad"),Color("ffab35"),Color("8fe6ff")]
const BOOSTS := [&"garden_leaf",&"garden_rose",&"garden_citrus",&"garden_frost"]
const FULL_BLOOM := &"garden_bloom"
const SECONDS := 45.0
## Paper within this far of a spring keeps it shut, down to the last tenth.
const RADIUS := 1.45
const LEFT_OPEN := 0.10
const BLOOM_AT := 0.75
const STROKES := 3
const STROKE := 0.62
const REACH := 1.55
## The sap in metres a second, and the depth of paper that dams it.
const SAP_SPEED := 5.0
const DAM := 0.05
const LEAF := 0
const ROSE := 1
const CITRUS := 2
const FROST := 3
const HOLD_SECONDS := 2.2
const SWING := 1.6
const TAPS := 7.0
const JAR_X := [-0.94,-0.62,0.62,0.94]
const HEAD_UP := 0.70
const HEAD_DOWN := 0.44
const BEADS := 60
# Open paving from each spring to the foot of the press.
const CHANNELS := [
	[Vector2(0,4.60),Vector2(-0.9,3.5),Vector2(-1.9,2.2),Vector2(-2.6,1.2),Vector2(-2.75,0.62)],
	[Vector2(-13.45,-0.56),Vector2(-11.0,-1.0),Vector2(-8.2,-1.05),Vector2(-6.0,-0.6),Vector2(-4.28,-0.12)],
	[Vector2(13.24,-0.52),Vector2(10.4,-0.95),Vector2(6.0,-1.15),Vector2(2.0,-0.65),Vector2(-1.92,0.10)],
	[Vector2(6.72,-15.62),Vector2(4.5,-14.6),Vector2(3.45,-12.0),Vector2(3.35,-8.6),Vector2(2.4,-4.4),
		Vector2(-0.6,-1.7),Vector2(-2.35,-1.15),Vector2(-2.5,-0.62)]]
const CHANNEL := """
shader_type spatial;
// A brass gutter set in the paving. UV.x runs in metres from the spring.
uniform vec3 hue : source_color;
uniform float run = 0.0;
uniform float now = 0.0;
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	vec4 h = fract(sin(vec4(dot(i,vec2(127.1,311.7)),dot(i+vec2(1.0,0.0),vec2(127.1,311.7)),dot(i+vec2(0.0,1.0),vec2(127.1,311.7)),dot(i+vec2(1.0),vec2(127.1,311.7))))*43758.5);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void fragment() {
	float side = abs(UV.y*2.0-1.0);
	float aa = fwidth(side)+0.001;
	float rim = smoothstep(0.62-aa,0.62+aa,side);
	float wet = (1.0-rim)*(1.0-smoothstep(run-0.35,run,UV.x));
	float s = n2(vec2(UV.x*5.0-now*3.4,UV.y*3.0))*0.6+n2(vec2(UV.x*12.0-now*5.2,UV.y*6.0))*0.4;
	float seam = 1.0-smoothstep(0.0,0.03+fwidth(UV.x),abs(fract(UV.x/0.55)-0.5)*0.55);
	vec3 brass = vec3(0.84,0.50,0.16)*(1.0-0.35*seam);
	vec3 dry = mix(vec3(0.030,0.050,0.058),vec3(0.45,0.58,0.70),0.30*n2(UV*vec2(7.0,3.0)));
	vec3 sap = hue*(0.55+0.75*s);
	float head = (1.0-rim)*exp(-pow((UV.x-run)*2.6,2.0))*step(0.01,run);
	ALBEDO = mix(mix(dry,sap*0.6,wet),brass,rim);
	METALLIC = rim*0.75;
	ROUGHNESS = mix(mix(0.6,0.12,wet),0.34,rim);
	EMISSION = sap*wet*0.55+hue*head*0.8+brass*rim*0.10;
}
"""
const STEAM := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// Warm air finds its way up through the paper above a buried spring.
uniform vec3 hue : source_color;
uniform float now = 0.0;
uniform float strength = 1.0;
uniform float seed = 0.0;
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	vec4 h = fract(sin(vec4(dot(i,vec2(127.1,311.7)),dot(i+vec2(1.0,0.0),vec2(127.1,311.7)),dot(i+vec2(0.0,1.0),vec2(127.1,311.7)),dot(i+vec2(1.0),vec2(127.1,311.7))))*43758.5);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void vertex() {
	// Turn about the upright only.
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD-at;
	float a = atan(to.x,to.z);
	vec3 side = vec3(cos(a),0.0,-sin(a));
	VERTEX = side*VERTEX.x+vec3(0.0,VERTEX.y,0.0);
	NORMAL = vec3(sin(a),0.0,cos(a));
}
void fragment() {
	float y = 1.0-UV.y;
	float t = now*0.5;
	vec2 p = vec2((UV.x-0.5)*2.0,y);
	p.x += (n2(vec2(y*2.6-t*1.4,seed))-0.5)*0.75*y;
	float wide = mix(0.20,0.72,pow(y,0.8));
	float body = exp(-pow(p.x/wide,2.0)*2.4);
	float wisp = n2(vec2(p.x*3.4,y*3.6-t*2.2)+seed)*0.6+n2(vec2(p.x*8.0,y*8.0-t*3.6)+seed)*0.4;
	float puff = smoothstep(0.24,0.62,wisp);
	float a = body*(0.28+0.95*puff)*smoothstep(0.0,0.07,y)*pow(1.0-y,0.8);
	a *= 1.0-smoothstep(0.75,1.0,abs(p.x));
	vec3 c = mix(hue,vec3(1.0),0.10+0.55*puff*body+0.20*y);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(1.5));
	ALPHA = clamp(a*1.15*strength,0.0,0.92);
}
"""
# A bubbling fountain a hand high. UV.y runs from the mouth over the crest
# and down to the basin.
const FOUNTAIN := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 hue : source_color;
uniform float now = 0.0;
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	vec4 h = fract(sin(vec4(dot(i,vec2(127.1,311.7)),dot(i+vec2(1.0,0.0),vec2(127.1,311.7)),dot(i+vec2(0.0,1.0),vec2(127.1,311.7)),dot(i+vec2(1.0),vec2(127.1,311.7))))*43758.5);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void vertex() {
	float a = UV.x*TAU;
	float swell = 0.10*sin(a*3.0+now*3.0)+0.07*sin(a*7.0-now*5.0);
	VERTEX.xz *= 1.0+swell*smoothstep(0.25,0.9,UV.y);
	VERTEX.y *= 1.0+0.07*sin(now*4.3)+0.05*sin(now*7.1+a);
}
void fragment() {
	float fall = n2(vec2(UV.x*26.0,UV.y*3.4-now*2.6))*0.62+n2(vec2(UV.x*52.0,UV.y*7.0-now*4.4))*0.38;
	float foam = smoothstep(0.52,0.80,fall)+0.8*(1.0-smoothstep(0.0,0.13,abs(UV.y-0.42)))+smoothstep(0.90,1.0,UV.y);
	// The sheet breaks into threads on its way down.
	if (UV.y > 0.50 && UV.y < 0.93 && fall < 0.36) discard;
	vec3 c = mix(hue*mix(0.55,1.0,fall),vec3(1.0),clamp(foam,0.0,1.0)*0.72);
	ALBEDO = c*0.8;
	EMISSION = c*0.20;
	ROUGHNESS = 0.10;
	SPECULAR = 0.7;
}
"""
const SAP := """
shader_type spatial;
// Juice in a glass column: deep at the walls, lit through the middle, with a
// pale skin on top and a few bubbles on their way up.
uniform vec3 hue : source_color;
uniform float now = 0.0;
varying vec3 at;
varying float up;
void vertex() {
	at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	up = NORMAL.y;
}
void fragment() {
	float face = clamp(dot(NORMAL,VIEW),0.0,1.0);
	float glow = pow(face,1.6);
	float bubbles = 0.0;
	for (int i = 0; i < 2; i++) {
		float k = float(i);
		vec2 g = vec2(UV.x*(9.0+k*5.0),at.y*(13.0+k*8.0)-now*(0.5+k*0.35));
		vec2 cell = floor(g);
		float h = fract(sin(dot(cell,vec2(12.98,78.23)))*43758.5);
		vec2 q = fract(g)-vec2(0.3+0.4*h,0.5);
		bubbles += step(0.62,h)*(1.0-smoothstep(0.08,0.17,length(q)));
	}
	vec3 c = mix(hue*hue*0.62,hue,glow);
	c = mix(c,mix(hue,vec3(1.0),0.55),clamp(bubbles*0.75*face,0.0,1.0));
	c = mix(c,mix(hue,vec3(1.0),0.45),step(0.7,up));
	ALBEDO = c;
	EMISSION = c*(0.16+0.42*glow);
	ROUGHNESS = 0.10;
}
"""
const RING := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Lies on the paper round a buried spring and closes as the paper goes.
uniform vec3 hue : source_color;
uniform float share = 0.0;
uniform float now = 0.0;
uniform float strength = 1.0;
void fragment() {
	float side = abs(UV.y*2.0-1.0);
	float dash = smoothstep(0.30,0.36,abs(fract(UV.x*24.0)-0.5)*2.0);
	float done = step(UV.x,share);
	float line = 1.0-smoothstep(mix(0.30,0.62,done),mix(0.45,0.80,done),side);
	float glow = (1.0-smoothstep(0.0,1.0,side))*0.35;
	float run = 0.75+0.25*sin(UV.x*TAU*3.0-now*2.2);
	// A dark edge keeps it legible on paper of its own colour.
	float core = max(line*mix(dash*run,1.0,done),0.0);
	float edge = 1.0-smoothstep(0.62,0.98,side);
	vec3 bright = mix(hue,vec3(1.0),0.25+0.50*done);
	vec3 c = mix(hue*vec3(0.20,0.24,0.30),bright,core);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.0));
	ALPHA = clamp(max(core,edge*0.62),0.0,1.0)*mix(0.7,1.0,strength);
}
"""

var open := 0
var pressed := 0
var bloomed := false
## The juice under the plate, or -1, and how many strokes it has had.
var pressing := -1
var strokes := 0
## How far that juice is pressed, 0 to 1.
var work := 0.0
var _hall
var _field
var _low := false
var _still := false
var _thaw
var _finish: Material
var _cells: Array[PackedInt32Array] = []
var _full := PackedInt32Array()
var _left := PackedInt32Array()
var _seen := PackedInt32Array([-1,-1,-1,-1])
var _turn := 0
var _beat := 0
var _posed := PackedFloat32Array([-1,-1,-1,-1])
var _flow := PackedFloat32Array([0,0,0,0])
var _jar := PackedFloat32Array([0,0,0,0])
var _unfold := PackedFloat32Array([0,0,0,0])
var _lengths := PackedFloat32Array()
var _channels: Array[ShaderMaterial] = []
var _steam: Array[MeshInstance3D] = []
var _beads: Array[MeshInstance3D] = []
var _petals: Array[MultiMesh] = []
var _shaders := {}
var _domes: Array[MeshInstance3D] = []
var _tags: Array[Label3D] = []
var _saps: Array[MeshInstance3D] = []
var _paints: Array[ShaderMaterial] = []
var _wheel: Node3D
var _head: Node3D
var _stream: MeshInstance3D
var _stand: Node3D
var _stand_sap: MeshInstance3D
var _glass: Node3D
var _glass_sap: MeshInstance3D
var _charms: Array[Node3D] = []
var _worn := -1
var _fly := -1.0
var _stroke := -1.0
var _again := false
var _gain := 0.0
var _swing := 0.0
var _jolt := 0.0
var _assist := 0.0
var _click := 0.0
var _pour := 0.0
var _near := false
var _player := Vector3.ZERO
# The way of each channel, 0.12 m a step, and whether paper dams its sap.
var _ways: Array[PackedVector2Array] = []
var _dammed := PackedFloat32Array([0,0,0,0])
var _laid := PackedInt32Array([-1,-1,-1,-1])
var _ice: MeshInstance3D
var _spin := 0.0
var _clock := 0.0
var _target := -1
var _voices: Array[AudioStreamPlayer] = []
var _water: Array[AudioStreamPlayer3D] = []
var _duck := 1.0

static func valid(saved: Variant) -> bool:
	if not saved is Array or saved.size() != 3:
		return false
	for n in saved:
		if not (n is int or n is float) or not is_finite(n) or n != int(n) or n < 0 or n > ALL:
			return false
	return int(saved[1]) & ~int(saved[0]) == 0 and saved[2] <= 1 and (saved[2] == 0 or saved[0] == ALL)

static func register() -> void:
	for i in COUNT:
		var hue: Color = HUES[i]
		Registry.register(BOOSTS[i],{"label":["Leaf Juice","Rose Juice","Citrus Juice","Frost Juice"][i],
			"short":["Leaf","Rose","Citrus","Frost"][i],"color":hue,"duration":SECONDS,
			"icon":"res://assets/art/boosts/boost_%s.png" % ["reach","speed","power","all"][i],
			"speed_pct":[0,60,0,40][i],"power_pct":[15,15,70,45][i],"reach_m":[0.8,0.0,0.0,0.6][i],
			"vfx_tag":[&"reach",&"all",&"speed",&"venue"][i]})
	Registry.register(FULL_BLOOM,{"label":"Full Bloom","short":"Bloom","color":Color("ffa9c6"),"duration":60.0,
		"icon":"res://assets/art/boosts/boost_all.png","speed_pct":50,"power_pct":70,"reach_m":0.8,"vfx_tag":&"all"})

func snapshot() -> Array:
	return [open,pressed,int(bloomed)]

## What setup() left to build when it was asked for `steps`. Call each, in order.
var rest: Array[Callable] = []
## Where the paper round a spring lies once its middle is bare.
var _rim: Array[Vector2] = [Vector2.INF,Vector2.INF,Vector2.INF,Vector2.INF]

func setup(hall, field, low: bool, still: bool, saved: Variant = null, steps := false) -> void:
	name = "GardenWorks"
	_hall = hall
	_field = field
	_low = low
	_still = still or low
	register()
	if saved != null:
		open = int(saved[0])
		pressed = int(saved[1])
		bloomed = int(saved[2]) == 1
	_map()
	if field.live_count == 0:
		open = ALL
		pressed = ALL
		bloomed = true
	var garden = hall.room.map_view if hall.get("room") else null
	var snow: Array[Callable] = []
	if garden and garden.get("thaw"):
		_thaw = garden.thaw
		_finish = garden.finish
		snow = _thaw.begin(open,pressed,bloomed,1.0-float(field.live_count)/field.total,steps)
		if not steps:
			_thaw.sweep(field,true)
	else:
		_finish = Layout.Craft.new(low).finish
	for i in COUNT:
		if open & (1 << i):
			_flow[i] = 1.0
			_unfold[i] = 1.0
			_jar[i] = 0.0 if pressed & (1 << i) else 1.0
	for i in 3:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"World"
		add_child(voice)
		_voices.append(voice)
	for i in COUNT:
		var source := AudioStreamPlayer3D.new()
		var spring: Vector2 = Layout.SPRINGS[i]
		source.stream = FALLS if i == 3 else RUNNING
		source.position = Vector3(6.4,1.4,-9.8) if i == 3 else Vector3(spring.x,0.35,spring.y)
		source.unit_size = 8.0 if i == 3 else 4.0
		source.max_db = -10.0
		source.max_distance = 30.0 if i == 3 else 16.0
		source.bus = &"World"
		add_child(source)
		_water.append(source)
	rest = [_build_channels,_build_springs,_build_press,_build_glass,_pose.bind(0.0)]
	if steps and _thaw:
		# The whole floor once: a picture of its own behind the card.
		rest.push_front(_thaw.sweep.bind(field,true))
		rest = snow+rest
	if not steps:
		for part in rest:
			part.call()
		rest.clear()

# The paper above each spring, and how much of it there was.
func _map() -> void:
	_full.resize(COUNT)
	_left.resize(COUNT)
	for i in COUNT:
		var cells := PackedInt32Array()
		var at: Vector2 = Layout.SPRINGS[i]
		var near := Rect2i(Vector2i(((at-Vector2(_field.min_x+RADIUS,_field.min_z+RADIUS))/_field.PITCH).floor()),
				Vector2i.ONE*(ceili(RADIUS*2.0/_field.PITCH)+2)).intersection(Rect2i(0,0,_field.cols,_field.rows))
		for row in range(near.position.y,near.end.y):
			for col in range(near.position.x,near.end.x):
				var c: int = row*_field.cols+col
				if _field.first[c+1] > _field.first[c] and _field.centers[c].distance_squared_to(at) <= RADIUS*RADIUS:
					cells.append(c)
					_full[i] += _field.first[c+1]-_field.first[c]
		_cells.append(cells)
		_count(i)
		if _uncovered(i):
			open |= 1 << i

func _count(i: int) -> void:
	var n := 0
	var middle := 0
	var sides := PackedInt32Array([0,0,0,0,0,0,0,0])
	var at: Vector2 = Layout.SPRINGS[i]
	var remaining: PackedInt32Array = _field.remaining
	for c in _cells[i]:
		var paper := remaining[c]
		if paper:
			n += paper
			var off: Vector2 = _field.centers[c]-at
			if off.length_squared() < 0.36:
				middle += paper
			else:
				sides[posmod(roundi(off.angle()/(TAU/8.0)),8)] += paper
	_left[i] = n
	# The middle is bare and the rest lies round the edge: point there.
	_rim[i] = Vector2.INF
	if n and middle*20 < n:
		var most := 0
		for k in 8:
			if sides[k] > sides[most]:
				most = k
		_rim[i] = at+Vector2.from_angle(most*TAU/8.0)*RADIUS*0.8
	_seen[i] = _field.pulse

func _uncovered(i: int) -> bool:
	return _left[i] <= _full[i]*LEFT_OPEN

## 0 to 1: how far the paper above a spring is cleared.
func cleared(i: int) -> float:
	return clampf((1.0-float(_left[i])/maxf(1.0,_full[i]))/(1.0-LEFT_OPEN),0.0,1.0)

func tick(delta: float, player: Vector3) -> void:
	_player = player
	_near = at_press(Vector2(player.x,player.z))
	_clock = fmod(_clock+delta,3600.0)
	# One spring every other tick is quick enough for the eye.
	_beat = (_beat+1)%(COUNT*2)
	@warning_ignore("integer_division")
	_turn = _beat/2
	if _beat%2 == 0 and _seen[_turn] != _field.pulse and not open & (1 << _turn):
		var had := _left[_turn]
		_count(_turn)
		if _left[_turn] != had:
			_lay_beads(_turn)
		if _uncovered(_turn):
			_wake(_turn)
	if _beat%2 == 0 and running() == _turn and _laid[_turn] != _field.pulse:
		_lay_path(_turn)
	if not bloomed and (open == ALL and _field.live_count <= _field.total*(1.0-BLOOM_AT) or _field.live_count == 0):
		_bloom()
	if _thaw:
		# Shares its ticks with nothing: the springs are counted on the others.
		if _beat%2:
			_thaw.sweep(_field)
		_thaw.step(delta)
	_advance(delta)
	_aim(Vector2(player.x,player.z))
	_pose(delta)

func _wake(i: int) -> void:
	open |= 1 << i
	if _thaw:
		_thaw.wake(i)
	_play(0,SPARKLE,0.44,[1.0,1.12,1.06,0.94][i])
	_say("The %s spring runs" % NAMES[i])

func _bloom() -> void:
	open = ALL
	bloomed = true
	if _thaw:
		for i in COUNT:
			_thaw.wake(i)
		_thaw.bloom()
	_play(0,BLOOM,0.38)
	if _hall and _hall.get("_audio"):
		_hall._audio.on_hall_event(&"garden_bloom")
	if _field.live_count:
		_grant(FULL_BLOOM)
		_say("Full bloom   ·   Everything stronger for 60 s")

func _say(words: String) -> void:
	if _hall and _hall.has_method("_message"):
		_hall._message(words)
		_hall.dirty = true

func _grant(id: StringName) -> void:
	var journey = _hall.get("journey") if _hall else null
	if journey:
		journey.boosts.grant(id)

func _advance(delta: float) -> void:
	for i in COUNT:
		if not open & (1 << i):
			continue
		_unfold[i] = minf(1.0,_unfold[i]+delta/1.1)
		if _flow[i] < 1.0:
			_run_sap(i,delta)
		elif not pressed & (1 << i) and i != pressing and _jar[i] < 1.0:
			_jar[i] = minf(1.0,_jar[i]+delta/0.9)
			if _jar[i] >= 1.0:
				_play(1,JAR_FULL,0.30)
	_jolt = maxf(0.0,_jolt-delta/0.16)
	_pour = maxf(0.0,_pour-delta)
	var before := work
	match ready_jar():
		LEAF:
			_drive(delta)
			if pressing == LEAF:
				work = (strokes+smoothstep(0.25,0.95,maxf(0.0,_stroke)))/STROKES
				if _stroke < 0.0 and strokes and strokes < STROKES and _held():
					_push()
		ROSE:
			# Slow and even. Let go and the plate creeps back up.
			if pressing == ROSE:
				work = clampf(work+(delta/HOLD_SECONDS if _held() else -delta/5.0),0.0,1.0)
				_click -= delta*float(work > before)
				if _click <= 0.0:
					_click = 0.21
					_play(2,RATCHET,0.24,0.80+0.35*work)
		CITRUS:
			# The wheel swings by itself. Struck at the top it gives most.
			if _near and _stroke < 0.0:
				_swing = fmod(_swing+delta/SWING,1.0)
			if _stroke >= 0.0:
				var old := _stroke
				_stroke += delta/0.42
				if old < 0.34 and _stroke >= 0.34:
					_play(1,PUFF,0.42 if _gain > 0.2 else 0.20,1.10 if _gain > 0.2 else 0.74)
				work = minf(1.0,work+_gain*delta/0.42)
				if _stroke >= 1.0:
					_stroke = -1.0
					_swing = 0.5
		FROST:
			if pressing == FROST:
				# Holding the key taps on its own, a little slower.
				_assist = _assist+delta if _held() else 0.0
				if _assist > 0.30:
					_assist = 0.0
					_crack()
				if work < 1.0:
					work = maxf(0.0,work-delta*0.09)
	if work > before:
		_pour = 0.16
	if pressing >= 0 and work >= 0.999:
		_serve()
	if _fly >= 0.0:
		_fly += delta/0.45
		if _fly >= 1.0:
			_fly = -1.0
			_play(1,CLIP_ON,0.26)
			_play(2,FEEL[_worn],FEEL_GAIN[_worn])

# Sap runs down a clear channel and waits behind paper that lies on it.
func _run_sap(i: int, delta: float) -> void:
	var way := _ways[i]
	var size := _lengths[i]
	var run := _flow[i]*size
	var ahead := way[clampi(ceili((run+0.20)/size*(way.size()-1)),0,way.size()-1)]
	if _field.live_count and _field.height(ahead) > DAM:
		_dammed[i] = 0.7
		return
	_dammed[i] = maxf(0.0,_dammed[i]-delta)
	_flow[i] = minf(1.0,(run+SAP_SPEED*delta)/size)

# The whole pump stroke of the leaf press: down, puff, up.
func _drive(delta: float) -> void:
	if _stroke < 0.0:
		return
	var before := _stroke
	_stroke += delta/STROKE
	if before < 0.34 and _stroke >= 0.34:
		_play(1,PUFF,0.36,0.92+0.08*strokes)
	if _stroke >= 1.0:
		_stroke = -1.0
		strokes += 1
		if _again and strokes < STROKES:
			_again = false
			_push()

func _held() -> bool:
	return _near and Controls.down(KEY_E) and (_hall == null or _hall.get("playing") != false)

## The jar that is full and waits at the press, or the one being pressed.
func ready_jar() -> int:
	if pressing >= 0:
		return pressing
	for i in COUNT:
		if open & ~pressed & (1 << i) and _jar[i] >= 1.0:
			return i
	return -1

## The spring whose sap is on its way to the press, or -1.
func running() -> int:
	for i in COUNT:
		if open & ~pressed & (1 << i) and _jar[i] < 1.0 and i != pressing:
			return i
	return -1

## Where that sap has got to.
func sap_at(i: int) -> Vector2:
	return _ways[i][clampi(roundi(_flow[i]*(_ways[i].size()-1)),0,_ways[i].size()-1)]

static func at_press(p: Vector2) -> bool:
	var box := Rect2(Layout.PRESS-Layout.PRESS_SIZE*0.5,Layout.PRESS_SIZE)
	return p.distance_to(p.clamp(box.position,box.end)) <= REACH

func _top() -> bool:
	return cos(_swing*TAU) > 0.25

func prompt(player: Vector3) -> String:
	var i := ready_jar()
	if i < 0 or _field.live_count == 0 or not at_press(Vector2(player.x,player.z)):
		return ""
	match i:
		LEAF:
			return "E  Pump the press   ·   %d/%d" % [strokes+int(_stroke >= 0.0),STROKES]
		ROSE:
			return "E  Hold to squeeze slowly   ·   %d%%" % floori(work*100.0)
		CITRUS:
			return "E  %s   ·   %d%%" % ["Strike now" if _stroke < 0.0 and _top() else "Strike when the plate is up",roundi(work*100.0)]
	return "E  Tap to crack the ice   ·   %d%%" % floori(work*100.0)

## One press of the key, in the way this juice wants it.
func pump(player: Vector3) -> bool:
	if prompt(player).is_empty():
		return false
	if pressing < 0:
		pressing = ready_jar()
		strokes = 0
		work = 0.0
		_click = 0.0
	match pressing:
		LEAF:
			if _stroke >= 0.0:
				_again = strokes+1 < STROKES
			else:
				_push()
		CITRUS:
			if _stroke < 0.0:
				_gain = 0.34 if _top() else 0.10
				_stroke = 0.0
				_play(2,RATCHET,0.42,1.12 if _gain > 0.2 else 0.85)
		FROST:
			_assist = 0.0
			_crack()
	return true

func _push() -> void:
	_stroke = 0.0
	_play(2,RATCHET,0.42,0.94+0.07*strokes)

func _crack() -> void:
	work = minf(1.0,work+1.0/TAPS)
	_jolt = 1.0
	_play(1,SPARKLE,0.20,0.62+0.5*work)
	_play(2,PUFF,0.30,1.25+0.4*work)

func _serve() -> void:
	var i := pressing
	pressed |= 1 << i
	pressing = -1
	strokes = 0
	work = 0.0
	_stroke = -1.0
	_again = false
	_jar[i] = 0.0
	_worn = i
	_fly = 0.0
	if _thaw:
		_thaw.sip(i)
	_play(0,DRINK,0.50)
	_grant(BOOSTS[i])
	_say("%s for %d s   ·   Spring spreads" % [PRIZES[i][0].to_upper()+PRIZES[i].substr(1),int(SECONDS)])

# One place at a time. It stays the goal until it is done, so walking about
# never swaps it; of the springs still shut the nearest one comes first.
func _aim(p: Vector2) -> void:
	if _target >= 0 and not open & (1 << _target):
		return
	_target = -1
	var best := INF
	for i in COUNT:
		if not open & (1 << i):
			# From the hall's middle all three wings are as far; go west to north.
			var d: float = p.distance_to(Layout.SPRINGS[i])+i*0.6
			if d < best:
				best = d
				_target = i

## The tree in flower is worth a look before the way out.
func rank() -> int:
	return OneTask.Rank.EVENT if _flowering() else OneTask.Rank.JOB

## Whoever stands at a full jar is told how to press it, not to look up.
func _flowering() -> bool:
	return _thaw and bloomed and _thaw.crown < 1.0 and prompt(_player).is_empty()

## The one thing to do now. It only asks for what the garden takes this moment.
func goal() -> String:
	if _flowering():
		return "Look up: the cherry tree blooms"
	var jar := ready_jar()
	if jar >= 0:
		return "Press the %s juice: %s" % [NAMES[jar],PRIZES[jar]]
	var i := running()
	if i >= 0:
		var words := "Clear the %s channel: sap to the press" if _dammed[i] > 0.0 else "Follow the %s sap: its jar fills next"
		return (words+"   %d%%") % [NAMES[i],_way_done(i)]
	if _target >= 0:
		var job := "Sweep round the %s spring: %s" if _rim[_target].is_finite() else "Uncover the %s spring: %s"
		return job % [NAMES[_target],PRIZES[_target]]
	if not bloomed:
		return "Clean to %d%%: the cherry tree blooms" % roundi(BLOOM_AT*100.0)
	return ""

# The channel is nine tenths of the way, the jar the last one.
func _way_done(i: int) -> int:
	return floori((_flow[i]*0.9+_jar[i]*0.1)*100.0)

func waypoint() -> Vector2:
	if _thaw and bloomed and _thaw.crown < 1.0:
		return Layout.TREE
	if ready_jar() >= 0:
		return Layout.PRESS+Vector2(0,1.35)
	var i := running()
	if i >= 0:
		return sap_at(i) if _flow[i] < 0.97 else Layout.PRESS+Vector2(0,1.35)
	if _target < 0:
		return Vector2.INF
	return _rim[_target] if _rim[_target].is_finite() else Layout.SPRINGS[_target]

func _play(slot: int, stream: AudioStream, gain: float, pitch := 1.0) -> void:
	var volume := float(_hall.volume) if _hall and "volume" in _hall else 0.0
	if volume <= 0.0:
		return
	_voices[slot].stream = stream
	_voices[slot].pitch_scale = pitch
	_voices[slot].volume_linear = volume*gain*maxf(_duck,0.65)
	_voices[slot].play()

# The northern spring feeds the falls. Offset the other three so their
# splashes never line up, even when a save opens the whole garden at once.
func _process(delta: float) -> void:
	if not _thaw:
		return
	var heard: bool = _hall.playing and _hall.volume > 0.0
	var speaking: bool = _hall._audio and _hall._audio.speaking()
	_duck = move_toward(_duck,0.36 if speaking else 1.0,delta/(0.06 if speaking else 0.35))
	for i in COUNT:
		var source := _water[i]
		source.stream_paused = not heard
		if heard and open & (1 << i):
			var level: float = 0.50*_thaw.falls if i == 3 else 0.50*_flow[i]
			source.volume_linear = _hall.volume*level*_duck
			if not source.playing:
				source.play(1.9*i if i != 3 else 0.0)

# -- What it looks like -------------------------------------------------------

func _pose(delta: float) -> void:
	var now := 0.0 if _still else _clock
	for i in COUNT:
		var awake := open & (1 << i) != 0
		var steam := _steam[i]
		# Steam marks a buried spring, then rides on the head of its sap.
		var led := awake and i == running() and _flow[i] < 1.0
		var shown := not awake or led
		steam.visible = shown
		_beads[i].visible = shown
		var tag := _tags[i]
		# Up close or two beds away the number would float over tool and flowers.
		var far := Vector2(_player.x,_player.z).distance_to(sap_at(i) if led else Layout.SPRINGS[i])
		# From across the garden the spring of the goal has its name over the steam.
		# One thing at a time: not while a sap runs or a jar waits at the press.
		var seeking := running() < 0 and ready_jar() < 0
		var named := seeking and far >= 6.5 and not awake and i == _target
		tag.visible = named or far < 6.5 and (led or not awake and cleared(i) > 0.02)
		if shown:
			var at: Vector2 = sap_at(i) if led else Layout.SPRINGS[i]
			var paint := steam.material_override as ShaderMaterial
			var main := led or seeking and i == _target
			paint.set_shader_parameter(&"now",now)
			paint.set_shader_parameter(&"strength",1.0 if main else 0.62)
			var ring := _beads[i].material_override as ShaderMaterial
			ring.set_shader_parameter(&"now",now)
			ring.set_shader_parameter(&"share",0.0 if led else cleared(i))
			ring.set_shader_parameter(&"strength",1.0 if main else 0.0)
			var y: float = _field.height(at)
			var off: Vector2 = at-Layout.SPRINGS[i]
			steam.position = Vector3(off.x,lerpf(steam.position.y,y,1.0-exp(-6.0*delta)) if delta else y,off.y)
			steam.scale = Vector3.ONE*(0.6 if led else 1.0)
			if named:
				tag.text = "%s spring" % NAMES[i].capitalize()
				tag.position = steam.position+Vector3(0,1.7,0)
				tag.pixel_size = 0.0022*clampf(far/4.0,1.6,5.0)
			elif tag.visible:
				tag.text = "%s %d%%" % ["Sap" if led else NAMES[i].capitalize(),_way_done(i) if led else floori(cleared(i)*100.0)]
				# As large to the eye near by as from four metres, and as high.
				var gap := clampf(Vector2(_player.x,_player.z).distance_to(at)/4.0,0.35,1.2)
				# To the left of the steam: the vacuum is in the lower right.
				var side := Vector2(at.x-_player.x,at.y-_player.z).normalized().orthogonal()*0.75*gap
				tag.position = steam.position+Vector3(side.x,0.85*minf(1.0,gap+0.1),side.y)
				tag.pixel_size = 0.0040*gap
				# The goal line says the same number: no half a label behind it.
				var eye := get_viewport().get_camera_3d() if is_inside_tree() else null
				if eye and led and not eye.is_position_behind(tag.global_position):
					var spot := eye.unproject_position(tag.global_position)
					var frame := get_viewport().get_visible_rect().size
					tag.visible = spot.y > frame.y*0.21 or spot.x > frame.x*0.42
		if awake:
			_channels[i].set_shader_parameter(&"run",_flow[i]*(_lengths[i]+0.4))
			_channels[i].set_shader_parameter(&"now",now)
			(_domes[i].material_override as ShaderMaterial).set_shader_parameter(&"now",now)
		if _posed[i] != _unfold[i]:
			_unfurl(i,awake)
		_saps[i].visible = _jar[i] > 0.01
		_saps[i].scale.y = maxf(0.001,_jar[i])
	for sap in _paints:
		sap.set_shader_parameter(&"now",now)
	# The plate shows the touch each juice wants, and the wheel turns with it.
	var t := maxf(0.0,_stroke)
	var down := smoothstep(0.0,0.42,t)*(1.0-smoothstep(0.55,1.0,t))
	var jar := ready_jar()
	match jar:
		ROSE:
			down = work if pressing == ROSE else 0.0
		CITRUS:
			down = lerpf(0.45-0.45*cos(_swing*TAU),1.0,down) if _near else 0.0
		FROST:
			down = 0.10+0.62*work+0.16*_jolt if pressing == FROST else 0.0
	_ice.visible = jar == FROST
	if _ice.visible:
		_ice.scale = Vector3(1.0-0.25*work,1.0-0.9*work,1.0-0.25*work)
		_ice.rotation.y = 0.35*floorf(work*TAPS)
	var plate := 0.925+lerpf(HEAD_UP,HEAD_DOWN,down)
	if not is_equal_approx(_head.position.y,plate) or not delta:
		_head.position.y = plate
		_wheel.position.y = 2.31-0.10*down
		_spin = down*5.0
		_wheel.rotation.y = _spin
		_head.rotation.y = _spin
	var busy := pressing >= 0
	_stream.visible = busy and _pour > 0.0
	_stand.visible = busy
	if busy:
		_jar[pressing] = 1.0-work*0.98
		_tint(_stand_sap,pressing)
		_tint(_stream,pressing)
		_stand_sap.scale.y = maxf(0.001,work)
	_pose_glass(delta)

func _unfurl(i: int, awake: bool) -> void:
	var out := _unfold[i]
	_posed[i] = out
	var spring := 1.0-exp(-4.5*out)*cos(8.0*out) if out > 0.0 else 0.0
	for k in 8:
		var turn := Basis(Vector3.UP,k*TAU/8.0)
		_petals[i].set_instance_transform(k,Transform3D(turn*Basis(Vector3.RIGHT,lerpf(-1.42,-0.30,spring)),
				turn*Vector3(0,0,0.13)+Vector3(0,0.030,0)))
	_domes[i].visible = awake
	_domes[i].scale = Vector3(0.6+0.4*spring,spring+0.001,0.6+0.4*spring)

func _tint(part: MeshInstance3D, i: int) -> void:
	if part.material_override != _paints[i]:
		part.material_override = _paints[i]

# The glass rides on the machine and empties with the timer.
func _pose_glass(delta: float) -> void:
	if not _glass:
		return
	var journey = _hall.get("journey")
	var left := 0.0
	if _worn >= 0 and journey:
		left = journey.boosts.remaining(BOOSTS[_worn])/SECONDS
		if left <= 0.0:
			_worn = -1
			for i in COUNT:
				if journey.boosts.has(BOOSTS[i]):
					_worn = i
	_glass.visible = _worn >= 0
	if _worn < 0:
		return
	_tint(_glass_sap,_worn)
	_glass_sap.scale.y = clampf(left,0.02,1.0)
	for i in COUNT:
		_charms[i].visible = i == _worn
	if not _still:
		_charms[_worn].rotate_object_local(Vector3.UP,delta*(1.6+7.0*float(_hall.get("sweeping_last_tick") == true)))
	var land := clampf(_fly,0.0,1.0) if _fly >= 0.0 else 1.0
	var bump := 1.0+0.35*sin(PI*land)*float(_fly >= 0.0)
	_glass.position = GLASS_AT+Vector3(-0.35,0.55,-0.5)*pow(1.0-land,2.0)
	_glass.scale = Vector3.ONE*GLASS_SCALE*bump

const GLASS_AT := Vector3(-0.02,0.70,0.10)
const GLASS_SCALE := 1.25

func _part(art: Node, title: String, parent: Node3D, finish: Material = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = (art.find_child(title,true,false) as MeshInstance3D).mesh
	part.material_override = finish if finish else _finish
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

# The four springs share each shader, so it is compiled once.
func _shader(code: String) -> ShaderMaterial:
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	var paint := ShaderMaterial.new()
	paint.shader = _shaders[code]
	return paint

func _build_channels() -> void:
	for i in COUNT:
		var curve := Curve2D.new()
		var stops: Array = CHANNELS[i]
		for k in stops.size():
			var tangent := Vector2.ZERO
			if k > 0 and k < stops.size()-1:
				tangent = (stops[k+1]-stops[k-1])/6.0
			curve.add_point(stops[k],-tangent,tangent)
		curve.bake_interval = 0.12
		var points := curve.get_baked_points()
		_ways.append(points)
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		var along := 0.0
		for k in points.size():
			var way := points[maxi(0,k-1)].direction_to(points[mini(points.size()-1,k+1)])
			var side := way.orthogonal()*0.085
			if k:
				along += points[k].distance_to(points[k-1])
			for s: float in [-1.0,1.0]:
				tool.set_uv(Vector2(along,s*0.5+0.5))
				var p := points[k]+side*s
				tool.add_vertex(Vector3(p.x,0.006,p.y))
			if k:
				var b := k*2
				for id: int in [b-2,b-1,b,b,b-1,b+1]:
					tool.add_index(id)
		_lengths.append(along)
		var paint := _shader(CHANNEL)
		paint.set_shader_parameter(&"hue",HUES[i])
		_channels.append(paint)
		var part := MeshInstance3D.new()
		part.name = "Channel%d" % i
		part.mesh = tool.commit()
		part.material_override = paint
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)

func _build_springs() -> void:
	var art := SPRING_ART.instantiate()
	var plume := QuadMesh.new()
	plume.size = Vector2(2.0,3.7)
	plume.center_offset = Vector3(0,1.85,0)
	var fountain := _fountain(16 if _low else 28)
	for i in COUNT:
		var hue: Color = HUES[i]
		var root := Node3D.new()
		root.name = "Spring%d" % i
		root.position = Vector3(Layout.SPRINGS[i].x,0.004,Layout.SPRINGS[i].y)
		add_child(root)
		_part(art,"SpringGrate",root)
		var ring := MultiMesh.new()
		ring.transform_format = MultiMesh.TRANSFORM_3D
		ring.mesh = (art.find_child("SpringPetal%d" % i,true,false) as MeshInstance3D).mesh
		ring.instance_count = 8
		var petals := MultiMeshInstance3D.new()
		petals.name = "Petals"
		petals.multimesh = ring
		petals.material_override = _finish
		petals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		petals.custom_aabb = AABB(Vector3(-0.4,0,-0.4),Vector3(0.8,0.35,0.8))
		root.add_child(petals)
		_petals.append(ring)
		var water := MeshInstance3D.new()
		water.name = "Water"
		water.mesh = fountain
		water.position.y = 0.03
		water.material_override = _shader(FOUNTAIN)
		(water.material_override as ShaderMaterial).set_shader_parameter(&"hue",hue)
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(water)
		_domes.append(water)
		var steam := MeshInstance3D.new()
		steam.name = "Steam"
		steam.mesh = plume
		steam.material_override = _shader(STEAM)
		(steam.material_override as ShaderMaterial).set_shader_parameter(&"hue",hue)
		(steam.material_override as ShaderMaterial).set_shader_parameter(&"seed",i*17.3)
		steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# It turns to the eye in its shader, so its box has to fit every way.
		steam.custom_aabb = AABB(Vector3(-1.0,0,-1.0),Vector3(2.0,3.7,2.0))
		root.add_child(steam)
		_steam.append(steam)
		var tag := Label3D.new()
		tag.font = preload("res://ui/ui_theme.gd").font(700,true)
		tag.font_size = 72
		tag.pixel_size = 0.0042
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.outline_size = 26
		tag.outline_modulate = Color("0b2a33")
		tag.modulate = hue.lerp(Color.WHITE,0.75)
		# Over the steam it stands in, and over the hose in the player's hand.
		tag.no_depth_test = true
		tag.render_priority = 3
		tag.outline_render_priority = 2
		root.add_child(tag)
		_tags.append(tag)
		var hoop := MeshInstance3D.new()
		hoop.name = "Ring%d" % i
		hoop.mesh = ArrayMesh.new()
		hoop.material_override = _shader(RING)
		(hoop.material_override as ShaderMaterial).set_shader_parameter(&"hue",hue)
		hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(hoop)
		_beads.append(hoop)
		_lay_beads(i)
	art.free()

# A ring on top of the paper shows how much has to go. It starts away from
# the press, so it closes in front of a player who comes from there.
func _lay_beads(i: int) -> void:
	var at: Vector2 = Layout.SPRINGS[i]
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var ids := PackedInt32Array()
	for k in BEADS+1:
		var way := Vector2.from_angle(k*TAU/BEADS)
		var p := at+way*RADIUS
		# The higher of the drift under either edge, so that it never cuts in.
		var y: float = maxf(_field.height(p),maxf(_field.height(p+way*0.085),_field.height(p-way*0.085)))+0.09
		for s in 2:
			var q := p+way*(s*2-1)*0.085
			points.append(Vector3(q.x,y,q.y))
			uvs.append(Vector2(float(k)/BEADS,s))
		if k:
			var b := k*2
			ids.append_array([b-2,b-1,b,b,b-1,b+1])
	_ribbon(i,points,uvs,ids)

func _ribbon(i: int, points: PackedVector3Array, uvs: PackedVector2Array, ids: PackedInt32Array) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = ids
	var mesh := _beads[i].mesh as ArrayMesh
	mesh.clear_surfaces()
	if ids:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)

# The buried rest of a channel, drawn on top of the paper that has to go.
func _lay_path(i: int) -> void:
	_laid[i] = _field.pulse
	var way := _ways[i]
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var ids := PackedInt32Array()
	for k in range(floori(_flow[i]*(way.size()-1)),way.size(),2):
		var p := way[k]
		var side := way[maxi(0,k-2)].direction_to(way[mini(way.size()-1,k+2)]).orthogonal()*0.10
		var y: float = _field.height(p)+0.06
		points.append(Vector3(p.x-side.x,y,p.y-side.y))
		points.append(Vector3(p.x+side.x,y,p.y+side.y))
		uvs.append(Vector2(k*0.0125,0))
		uvs.append(Vector2(k*0.0125,1))
		var b := points.size()-2
		if b:
			ids.append_array([b-2,b-1,b,b,b-1,b+1])
	_ribbon(i,points,uvs,ids)

# Up the middle, over a soft crest and down into the basin.
static func _fountain(sides: int) -> ArrayMesh:
	var line := [Vector2(0.026,0.0),Vector2(0.024,0.12),Vector2(0.030,0.22),Vector2(0.050,0.275),
		Vector2(0.080,0.285),Vector2(0.106,0.255),Vector2(0.124,0.19),Vector2(0.137,0.11),Vector2(0.146,0.03),
		Vector2(0.160,0.012),Vector2(0.185,0.010)]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in line.size():
		for n in sides+1:
			var a := n*TAU/sides
			tool.set_uv(Vector2(float(n)/sides,float(k)/(line.size()-1)))
			tool.add_vertex(Vector3(cos(a)*line[k].x,line[k].y,sin(a)*line[k].x))
			if k and n:
				var b := k*(sides+1)+n
				for id: int in [b-1,b-sides-1,b,b-1,b-sides-2,b-sides-1]:
					tool.add_index(id)
	tool.generate_normals()
	return tool.commit()

func _build_press() -> void:
	var art := PRESS_ART.instantiate()
	var press := Node3D.new()
	press.name = "JuicePress"
	press.position = Vector3(Layout.PRESS.x,0,Layout.PRESS.y)
	add_child(press)
	_part(art,"PressBody",press)
	_wheel = _part(art,"PressWheel",press)
	_head = _part(art,"PressHead",press)
	var column := CylinderMesh.new()
	column.top_radius = 0.112
	column.bottom_radius = 0.112
	column.height = 0.60
	column.radial_segments = 12 if _low else 20
	column.rings = 1
	for i in COUNT:
		var sap := _shader(SAP)
		sap.set_shader_parameter(&"hue",HUES[i])
		_paints.append(sap)
		var holder := Node3D.new()
		holder.position = Vector3(JAR_X[i],0.978,-0.02)
		press.add_child(holder)
		_saps.append(_column(holder,column,i))
	_glaze(_part(art,"PressGlass",press))
	var sign := Label3D.new()
	sign.text = "THE LAST SIP"
	sign.font = preload("res://ui/ui_theme.gd").font(700,false,2)
	sign.font_size = 64
	Lettering.fit(sign,func() -> void:
		sign.pixel_size = 0.50/sign.font.get_string_size(sign.text,HORIZONTAL_ALIGNMENT_CENTER,-1,64).x)
	sign.modulate = Color("ffe3a6")
	sign.outline_size = 0
	sign.double_sided = false
	sign.position = Vector3(0,0.52,0.5745)
	press.add_child(sign)
	var thread := CylinderMesh.new()
	thread.top_radius = 0.010
	thread.bottom_radius = 0.007
	thread.height = 0.13
	thread.radial_segments = 8
	_stream = MeshInstance3D.new()
	_stream.mesh = thread
	_stream.position = Vector3(0,1.145,0.505)
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	press.add_child(_stream)
	art.free()
	# What it is, on the beam either side of the screw: the counter starts half
	# under paper.
	for word: String in ["JUICE","PRESS"]:
		var plate := sign.duplicate() as Label3D
		plate.text = word
		plate.pixel_size = 0.00072
		plate.position = Vector3(-0.172 if word == "JUICE" else 0.172,2.082,0.128)
		press.add_child(plate)
	# A lid of ice on the fruit when the frost juice waits.
	var lid := SphereMesh.new()
	lid.radius = 0.25
	lid.height = 0.42
	lid.radial_segments = 9
	lid.rings = 3
	_ice = MeshInstance3D.new()
	_ice.name = "IceLid"
	_ice.mesh = lid
	_ice.position = Vector3(0,1.33,0)
	var cold := StandardMaterial3D.new()
	cold.albedo_color = Color(0.72,0.90,1.0,0.72)
	cold.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cold.roughness = 0.12
	cold.rim_enabled = true
	cold.emission_enabled = true
	cold.emission = Color("3d7fa6")
	cold.emission_energy_multiplier = 0.35
	_ice.material_override = cold
	_ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	press.add_child(_ice)
	# The glass that will ride on the machine fills under the spout first.
	_stand = _new_glass(press,false)
	_stand.position = Vector3(0,0.975,0.50)
	_stand.scale = Vector3.ONE*0.62
	_stand_sap = _stand.get_node("Sap/Column")

func _column(holder: Node3D, mesh: CylinderMesh, i: int) -> MeshInstance3D:
	# Stands on its foot, so scaling lowers the level.
	var part := MeshInstance3D.new()
	var foot := ArrayMesh.new()
	var arrays := mesh.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for k in points.size():
		points[k].y += mesh.height*0.5
	arrays[Mesh.ARRAY_VERTEX] = points
	foot.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	part.name = "Column"
	part.mesh = foot
	part.material_override = _paints[i]
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(part)
	return part

var _pane: StandardMaterial3D

func _glaze(part: MeshInstance3D) -> void:
	if not _pane:
		_pane = StandardMaterial3D.new()
		_pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_pane.albedo_color = Color(0.80,0.95,1.0,0.17)
		_pane.roughness = 0.04
		_pane.metallic_specular = 0.9
		_pane.rim_enabled = true
		_pane.rim = 0.8
		_pane.rim_tint = 0.2
	part.material_override = _pane

func _new_glass(parent: Node3D, charms: bool) -> Node3D:
	var art := GLASS_ART.instantiate()
	var glass := Node3D.new()
	glass.name = "JuiceGlass"
	parent.add_child(glass)
	_part(art,"GlassFrame",glass)
	var column := CylinderMesh.new()
	column.top_radius = 0.053
	column.bottom_radius = 0.053
	column.height = 0.165
	column.radial_segments = 16
	column.rings = 1
	var holder := Node3D.new()
	holder.name = "Sap"
	holder.position.y = 0.016
	glass.add_child(holder)
	_column(holder,column,0)
	if charms:
		for i in COUNT:
			var charm := _part(art,"GlassCharm%d" % i,glass)
			charm.position.y = 0.262
			_charms.append(charm)
	_glaze(_part(art,"GlassBulb",glass))
	art.free()
	return glass

func _build_glass() -> void:
	var upgrades = _hall.get("upgrades") if _hall else null
	if not upgrades or not upgrades._model:
		return
	_glass = _new_glass(upgrades._model,true)
	_glass_sap = _glass.get_node("Sap/Column")
	# Frost belongs to the room, never to what the player holds.
	for part in _glass.find_children("*","MeshInstance3D",true,false):
		if (part as MeshInstance3D).material_override == _finish:
			var warm := ShaderMaterial.new()
			warm.shader = (_finish as ShaderMaterial).shader
			(part as MeshInstance3D).material_override = warm
	var journey = _hall.get("journey")
	if journey:
		for i in COUNT:
			if journey.boosts.has(BOOSTS[i]):
				_worn = i

# The machine outlives this room.
func _exit_tree() -> void:
	if is_instance_valid(_glass):
		_glass.queue_free()
