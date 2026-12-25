extends AudioStreamPlayer
## The model lands on the downbeat. Bake once when the game loads so the
## pickup itself only starts a single non-looping voice on the World bus.
const Recorded = preload("res://game/recorded.gd")
const RATE := 22050
const LAND := 0.24
const LENGTH := 1.28
static var _cue: AudioStreamWAV

func _ready() -> void:
	bus = &"World"
	if _cue == null:
		_cue = _record()
	stream = _cue

func play_drop(volume: float, dialogue: bool) -> void:
	if volume <= 0.0001:
		stop()
		return
	volume_db = linear_to_db(minf(volume,1.0) * (0.20 if dialogue else 0.67))
	play()

static func _record() -> AudioStreamWAV:
	var take := Recorded.clip("foley/relic_drop")
	if take:
		return take
	var samples := PackedFloat32Array()
	samples.resize(roundi(LENGTH*RATE))
	# A little rush of air under two bright ascending pickup notes.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1968
	var air := 0.0
	for i in roundi((LAND+0.10)*RATE):
		var t := float(i)/RATE
		var lift := smoothstep(0.0,LAND,t)
		air = lerpf(air,rng.randf_range(-1.0,1.0),0.08+0.24*lift)
		samples[i] = 0.20*air*lift*(1.0-smoothstep(LAND,LAND+0.10,t))
	_bell(samples,0.0,698.46,0.13)
	_bell(samples,0.108,880.0,0.12)
	# A descending kick resolves to F2. The second harmonic carries the
	# impact on small speakers, with a much shorter wooden attack above.
	for i in roundi(0.56*RATE):
		var t := float(i)/RATE
		var phase := TAU*(87.307*t + 2.8*(1.0-exp(-61.0*t)))
		var hit := 0.51*sin(phase) + 0.17*sin(phase*2.0) + 0.22*sin(phase*4.1)*exp(-74.0*t)
		samples[roundi(LAND*RATE)+i] += hit*smoothstep(0.0,0.002,t)*exp(-13.0*t)
	# A rolled F6 voicing shares its pitches with both room scores.
	_horn(samples,LAND,174.61,0.137)
	_horn(samples,LAND+0.018,261.63,0.105)
	_horn(samples,LAND+0.031,440.0,0.081)
	_bell(samples,LAND,1174.66,0.109)
	_bell(samples,LAND+0.095,1396.91,0.080)
	_bell(samples,LAND+0.230,2093.0,0.051)
	var data := PackedByteArray()
	data.resize(samples.size()*2)
	for i in samples.size():
		var fade := 1.0-smoothstep(LENGTH-0.15,LENGTH,float(i)/RATE)
		data.encode_s16(i*2,roundi(21800.0*samples[i]*fade))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = data
	return clip

static func _horn(samples: PackedFloat32Array, start: float, hz: float, gain: float) -> void:
	var offset := roundi(start*RATE)
	for i in roundi(0.77*RATE):
		var t := float(i)/RATE
		var phase := TAU*hz*(t-0.00063*(1.0-exp(-40.0*t)))
		var envelope := smoothstep(0.0,0.048,t)*(1.0-smoothstep(0.09,0.77,t))
		var brass := sin(phase)+(0.54*sin(2*phase)+0.24*sin(3*phase)+0.12*sin(4*phase))*envelope
		samples[offset+i] += brass*gain*envelope

static func _bell(samples: PackedFloat32Array, start: float, hz: float, gain: float) -> void:
	var offset := roundi(start*RATE)
	for i in mini(roundi(0.80*RATE),samples.size()-offset):
		var t := float(i)/RATE
		var phase := TAU*hz*t
		var tone := sin(phase)+0.25*sin(2.68*phase)*exp(-14.0*t)+0.16*sin(1.004*phase)
		samples[offset+i] += tone*gain*smoothstep(0.0,0.002,t)*exp(-8.3*t)*(1.0-smoothstep(0.66,0.80,t))
