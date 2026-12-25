extends AudioStreamPlayer
## Original stereo FM brass. Four panned notes (D F A C) answer the
## streak sound, then an open D chord as the roof wave reaches path 0
## at 3/7 seconds. The WAV peaks at 0.48 before the bus gain.
const ENCORE := preload("res://assets/audio/arena/encore.wav")
const GAIN := 0.38
var _level := 0.0
var _used := true
var _duck := 1.0

func _ready() -> void:
	bus = &"Music"
	stream = ENCORE
	max_polyphony = 1
	volume_db = -80.0

func configure(volume: float, already_found: bool) -> void:
	stop()
	_level = clampf(volume,0.0,1.0)
	_used = already_found
	_duck = 1.0

func set_level(volume: float) -> void:
	_level = clampf(volume,0.0,1.0)
	if _level <= 0.0001:
		stop()
	elif playing:
		volume_linear = _level*GAIN*_duck

func tick(delta: float, speaking: bool) -> void:
	if _used and not playing:
		return
	var gain := move_toward(_duck,0.24 if speaking else 1.0,delta*(14.0 if speaking else 2.8))
	if gain != _duck:
		_duck = gain
		if playing:
			volume_linear = _level*GAIN*_duck

func celebrate() -> bool:
	if _used:
		return false
	_used = true
	if _level <= 0.0001:
		return false
	volume_linear = _level*GAIN*_duck
	play()
	return true

const Recorded = preload("res://game/recorded.gd")
const DRUM_RATE := 24000
static var _kit: Array[AudioStreamWAV] = []
static var _groove: AudioStreamWAV

static func drums() -> Array[AudioStreamWAV]:
	if _kit.is_empty():
		for pad in 4:
			_kit.append(_drum(pad))
	return _kit

static func _drum(pad: int) -> AudioStreamWAV:
	var take := Recorded.clip("arena/" + ["drum_kick", "drum_snare", "drum_tom", "drum_cymbal"][pad])
	if take:
		return take
	var sizes := [0.37,0.27,0.42,1.25]
	var length: float = sizes[pad]
	var frames := roundi(DRUM_RATE*length)
	var pcm := PackedByteArray()
	pcm.resize(frames*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 18543+pad
	var previous := 0.0
	for i in frames:
		var t := float(i)/DRUM_RATE
		var white := rng.randf_range(-1.0,1.0)
		var high := (white-previous)*0.5
		previous = white
		var sample := 0.0
		match pad:
			0:
				var phase := TAU*(47.0*t+3.2*(1.0-exp(-45.0*t)))
				sample = 0.9*sin(phase)*exp(-t*15.5)+0.13*high*exp(-t*245.0)
			1:
				sample = 0.58*(white*0.44+high*0.56)*exp(-t*17.0)
				sample += 0.36*sin(TAU*184.0*t)*exp(-t*48.0)+0.10*sin(TAU*348.0*t)*exp(-t*32.0)
			2:
				var phase := TAU*(118.0*t+1.8*(1.0-exp(-22.0*t)))
				sample = 0.64*sin(phase)*exp(-t*10.5)+0.25*sin(phase*1.61)*exp(-t*18.0)
				sample += 0.09*high*exp(-t*130.0)
			3:
				var metal := sin(TAU*3911.0*t)*sin(TAU*5827.0*t)+sin(TAU*2311.0*t)*sin(TAU*6481.0*t)
				sample = 0.24*metal*exp(-t*6.2)+0.47*high*exp(-t*4.6)
		var envelope := minf(1.0,t*1250.0)*minf(1.0,(length-t)*95.0)
		pcm.encode_s16(i*2,roundi(clampf(sample*envelope,-1.0,1.0)*32767.0))
	return _pcm(pcm)

## The room music has one stereo mix in older tours. Add a quiet rhythm
## bed there, using the same instruments and tempo as the lesson.
static func groove() -> AudioStreamWAV:
	if _groove:
		return _groove
	var beat := roundi(DRUM_RATE*0.54)
	var frames := 8*beat
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var cues := drums()
	var pattern := [[0.0,0,0.64],[1.0,1,0.40],[2.0,0,0.55],[2.5,0,0.32],[3.0,1,0.46],
		[4.0,0,0.64],[5.0,1,0.40],[6.0,0,0.53],[6.5,2,0.45],[7.0,1,0.50],[7.5,3,0.32]]
	for hit in pattern:
		var sample: PackedByteArray = cues[hit[1]].data
		var begin := roundi(float(hit[0])*beat)
		for i in sample.size()/2:
			samples[(begin+i)%frames] += sample.decode_s16(i*2)/32768.0*float(hit[2])
	var pcm := PackedByteArray()
	pcm.resize(frames*2)
	for i in frames:
		pcm.encode_s16(i*2,roundi(clampf(samples[i],-1.0,1.0)*32767.0))
	_groove = _pcm(pcm)
	_groove.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_groove.loop_end = frames
	return _groove

static func _pcm(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = DRUM_RATE
	wav.data = data
	return wav
