extends Node3D
## A short automatic voluntary at the Sunrise Ballroom's north gallery.
## Coordinates follow pipe_organ() in scripts/blender/tour_stories.py.
const Recorded = preload("res://game/recorded.gd")
const PIPE := [-8,8,-6,6,-4,4,0]
# D major ninth from the D below middle C, the key of the hall's own recording.
# The pipe itself was recorded on B flat.
const SEMITONES := [-8,-4,-1,3,6,-1,4]
const STEPS := [0,1,2,3,5,6,8]
const STEP := 15.0/82.0
const LENGTH := 2.4
const RATE := 22050
const GLOW := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform float elapsed;
uniform float intensity;
uniform float awake = 0.0;
void fragment() {
	float t = elapsed - UV.x;
	float stroke = smoothstep(-0.035,0.02,t)*(1.0-smoothstep(0.02,0.27,t));
	ALBEDO = vec3(1.0,0.78,0.42);
	// Woken by the third portrait the pipes keep a glow and breathe with the bar.
	ALPHA = (stroke+awake*(0.34+0.30*exp(-1.6*max(elapsed,0.0))))*UV.y*intensity;
}
"""

var _pipes := MeshInstance3D.new()
var _shine := ShaderMaterial.new()
var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0
var _elapsed := -1.0
var _armed := true
var _rest := 0.0
var _duck := 1.0
## 1 once the bulldog hangs in the gallery. sunrise_score.gd then plays the pipes.
var awake := 0.0
var companion: Node

func setup(low: bool) -> void:
	name = "BallroomOrgan"
	position = Vector3(-26.0/7.0,0,-10.78)
	var stop := _flute_stop()
	for i in 4:
		var voice := AudioStreamPlayer3D.new()
		voice.stream = stop
		voice.bus = &"Music"
		voice.unit_size = 3.0
		voice.max_db = -9.0
		voice.max_distance = 12.0
		add_child(voice)
		_voices.append(voice)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PIPE.size():
		_register(surface,PIPE[i],STEPS[i]*STEP,low)
	_shine.shader = Shader.new()
	_shine.shader.code = GLOW
	_shine.set_shader_parameter("intensity",0.68 if low else 1.0)
	_pipes.mesh = surface.commit()
	_pipes.material_override = _shine
	_pipes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pipes.hide()
	add_child(_pipes)

# An original stopped flute sample with a brief upper harmonic at the attack.
# One 30 KiB waveform supplies the whole phrase. No audio thread generation.
func _flute_stop() -> AudioStreamWAV:
	var take := Recorded.clip("arena/organ_pipe")
	if take:
		return take
	var stop := AudioStreamWAV.new()
	stop.format = AudioStreamWAV.FORMAT_16_BITS
	stop.mix_rate = RATE
	var data := PackedByteArray()
	var n := roundi(0.68*RATE)
	data.resize(2*n)
	for i in n:
		var t := float(i)/RATE
		var a := TAU*233.08188*t
		var note := sin(a)+0.19*sin(3*a)+0.08*sin(5*a)+0.14*exp(-26*t)*sin(2*a)
		var envelope := smoothstep(0.0,0.034,t)*(1.0-smoothstep(0.19,0.68,t))
		data.encode_s16(2*i,roundi(11600.0*note*envelope))
	stop.data = data
	return stop

# The single additive mesh sits 2 mm above each pipe. The wave travels
# from its lip to its gold collar, where four tapered highlights meet.
func _register(st: SurfaceTool, pipe: int, onset: float, low: bool) -> void:
	var x := 0.125*pipe
	var y := maxf(3.07,3.35+0.67*cos(pipe*0.747)+0.33*cos(pipe*0.325))
	var lip := 2.18+0.055*absi(pipe)
	for segment in 6:
		for corner: Vector2i in [Vector2i(0,0),Vector2i(1,0),Vector2i(1,1),Vector2i(0,0),Vector2i(1,1),Vector2i(0,1)]:
			var angle := (segment+corner.x-3)*TAU/12
			st.set_uv(Vector2(onset+corner.y*0.32,0.32+0.55*cos(angle)*cos(angle)))
			st.add_vertex(Vector3(x+0.060*sin(angle),lerpf(lip,y-0.108,corner.y),0.265+0.060*cos(angle)))
	if low:
		return
	var center := Vector3(x,y-0.086,0.329)
	for arm in 4:
		var direction := Vector3.RIGHT.rotated(Vector3.BACK,arm*PI/2)
		var side := direction.cross(Vector3.BACK)*0.026
		st.set_uv(Vector2(onset+0.32,0.0))
		st.add_vertex(center+direction*(0.17 if arm%2 else 0.11))
		st.set_uv(Vector2(onset+0.32,0.95))
		st.add_vertex(center+side)
		st.add_vertex(center-side)

func wake(amount: float) -> void:
	awake = clampf(amount,0.0,1.0)
	_shine.set_shader_parameter("awake",awake)
	if awake > 0.0:
		_pipes.show()
	elif _elapsed < 0.0:
		_pipes.hide()

## A new bar of the organ part: the light runs up the pipes once more.
func breathe() -> void:
	if awake > 0.0:
		_elapsed = 0.0
		_next = STEPS.size()

func pause() -> void:
	if companion:
		companion.hush()
	# A spatial player queues its start until the next physics frame. Stop
	# pending notes too, then continue at the next beat when ticks resume.
	for voice in _voices:
		voice.stop()

func tick(delta: float, eye: Camera3D, level: float, speaking: bool) -> void:
	_rest = maxf(0.0,_rest-delta)
	if _elapsed < 0:
		var toward := global_position+Vector3(0,2.15,0.42)-eye.global_position
		var distance := Vector2(toward.x,toward.z).length_squared()
		if distance > 5.8*5.8:
			_armed = true
		if awake > 0.0 or not _armed or _rest > 0 or distance > 3.8*3.8 or speaking:
			return
		if -eye.global_basis.z.dot(toward.normalized()) < 0.50:
			return
		_armed = false
		_next = 0
		_elapsed = 0.0
		_pipes.show()
	else:
		_elapsed += delta
	if _elapsed >= LENGTH:
		_pipes.visible = awake > 0.0
		_elapsed = -1.0
		_rest = 18.0
		return
	_shine.set_shader_parameter("elapsed",_elapsed)
	_duck = move_toward(_duck,0.20 if speaking else 1.0,delta*(12.0 if speaking else 3.0))
	var db := linear_to_db(maxf(0.0001,0.35*level*_duck))
	for voice in _voices:
		voice.volume_db = db
	while _next < STEPS.size() and STEPS[_next]*STEP <= _elapsed:
		var i := _next
		_next += 1
		# Skip missed notes on a long frame instead of starting a chord.
		if level <= 0.0001 or _elapsed-STEPS[i]*STEP >= STEP:
			continue
		var voice := _voices[i%_voices.size()]
		voice.position = Vector3(PIPE[i]*0.125,2.12+0.055*abs(PIPE[i]),0.335)
		voice.pitch_scale = pow(2.0,SEMITONES[i]/12.0)
		voice.play()
