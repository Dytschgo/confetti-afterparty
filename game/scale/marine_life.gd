extends Node3D
## The tunnel and the hall each have a clear orbit beyond their glazing.
const Reef = preload("res://game/scale/reef_school.gd")
const Whale = preload("res://assets/scale/tidal-whale.glb")
const WhaleSkin = preload("res://game/scale/whale_skin.gdshader")
var school := Reef.new()
var whales: Array[Node3D] = []
var skins: Array[ShaderMaterial] = []
var tunnel := false
const CALL = preload("res://assets/audio/marine/glass-current.wav")
const PASS_PERIOD := PI * 0.5 / 0.089
var voice: AudioStreamPlayer3D
var orbit_paused := false
var swim_time := 0.0
var last_pass := -1
var call_age := 0.0
var cooldown := 0.0
var _entry_angle := -0.025

func setup(low: bool, passage: bool, entry_angle := -0.025) -> void:
	name = "OuterReef"
	_entry_angle = entry_angle
	tunnel = passage
	if not tunnel:
		# One voice for both sides of the passage, even during a room switch.
		voice = AudioStreamPlayer3D.new()
		voice.name = "GlassCurrent"
		voice.bus = &"Ambience"
		voice.stream = CALL
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		voice.panning_strength = 0.66
		add_child(voice)
	add_child(school)
	school.setup(low,passage)
	for i in 2:
		var whale := Whale.instantiate() as Node3D
		add_child(whale)
		whale.name = "Humpback" if not i else "Calf"
		var skin := ShaderMaterial.new()
		skin.shader = WhaleSkin
		skin.set_shader_parameter("calf",i==1)
		for mesh in whale.find_children("*","MeshInstance3D",true,false):
			mesh.material_override = skin
			mesh.extra_cull_margin = 1.65
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		whales.append(whale)
		skins.append(skin)
	advance(0.0)

func advance(seconds: float) -> void:
	swim_time = seconds
	school.advance(seconds)
	for i in 2:
		var angle := seconds*0.089 + _entry_angle - i*0.402
		var breath := seconds*(1.68 if i==0 else 2.15)+i*2.2
		# Clear the northern jelly lanterns at entry. Follow the sloping light
		# down to the side portholes and surface on the return. The wider orbit
		# leaves the silver runners inshore of even the adult's reaching fins.
		var radius := (18.2 if tunnel else 22.9) + i*2.5
		var north := cos(angle)
		var shelf := smoothstep(0.06,0.97,north) if not tunnel else 0.0
		var depth := (3.6 if tunnel else 6.15 + 6.05*shelf) - i*1.56
		var center := Vector3(0,depth,-6.4 if tunnel else 0.0)
		var swim := Vector3(sin(angle)*radius,0.58*sin(seconds*0.39+i),-north*radius)
		var forward := Basis(Vector3.UP,-angle)
		var roll := 0.14*sin(seconds*0.58+i)-0.17
		var pitch := 0.11*cos(seconds*0.39+i)+0.042*sin(breath)
		if not tunnel:
			# Pitch follows the derivative of the depth curve, not a looping
			# nod disconnected from the real ascent and dive.
			var slope := clampf((north-0.06)/0.91,0.0,1.0)
			pitch -= atan(6.05*6.0*slope*(1.0-slope)*sin(angle)/(0.91*radius))
		var axes := forward*Basis(Vector3.BACK,pitch)*Basis(Vector3.RIGHT,roll)
		whales[i].transform = Transform3D(axes.scaled(Vector3.ONE*(0.59 if i else 1.0)),center+swim)
		skins[i].set_shader_parameter("cycle",breath)

# Each quarter orbit the pair crosses a window. Missed passes stay missed.
func take_pass() -> bool:
	var beat := swim_time + (_entry_angle + 0.025)/0.089 - 0.55
	var pass_id := floori(beat / PASS_PERIOD)
	if pass_id <= last_pass:
		return false
	last_pass = pass_id
	return beat - pass_id * PASS_PERIOD < 0.60

func mix_call(delta: float, pair: Array[Node3D], listener: Vector3, crossing: bool,
		active: bool, volume: float, dialogue: bool) -> void:
	if volume <= 0.0001:
		voice.stop()
	if not active:
		voice.stream_paused = true
		return
	voice.stream_paused = false
	call_age += delta
	cooldown = maxf(0.0,cooldown - delta)
	if volume <= 0.0001:
		return
	var start := crossing and cooldown <= 0.0 and not voice.playing
	if start:
		call_age = 0.0
		cooldown = 14.0
	if not start and not voice.playing:
		return
	# The answer rises at 3.35 s as the first note turns into reflections.
	var handoff := smoothstep(2.94,3.69,call_age)
	voice.global_position = pair[0].global_position.lerp(pair[1].global_position,handoff)
	var distance := listener.distance_to(voice.global_position)
	var gain := lerpf(0.80,0.31,smoothstep(6.0,39.0,distance))
	voice.volume_db = linear_to_db(clampf(volume,0.0,1.0)*gain*(0.36 if dialogue else 1.0))
	if start:
		voice.play()
