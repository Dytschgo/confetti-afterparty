extends AudioStreamPlayer
## The Procurement, The Annual General Meeting and The Consequences.
## Original mono responses for the incident gallery. A single player keeps
## repeated inspections from stacking over the room score and commentary.
const Recorded = preload("res://game/recorded.gd")
const RATE := 22050
const LENGTHS := [0.35,0.67,0.87]
var _clips: Array[AudioStreamWAV] = []

func _ready() -> void:
	bus = &"World"
	for exhibit in LENGTHS.size():
		_clips.append(_record(exhibit))

func play_exhibit(index: int, volume: float, dialogue: bool) -> void:
	if index < 0 or index >= _clips.size():
		return
	if volume <= 0.0001:
		stop()
		return
	volume_db = linear_to_db(minf(volume,1.0)*(0.17 if dialogue else 0.56))
	if playing and stream == _clips[index]:
		return
	stream = _clips[index]
	play()

func _record(index: int) -> AudioStreamWAV:
	var take := Recorded.clip("gallery/" + ["exhibit_goose", "exhibit_cork", "exhibit_sale"][index])
	if take:
		return take
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	var count := roundi(LENGTHS[index]*RATE)
	var pcm := PackedByteArray()
	pcm.resize(count*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 913
	var phase := 0.0
	var air := 0.0
	for i in count:
		var t := float(i)/RATE
		var sample := 0.0
		match index:
			0:
				# Two nasal reeds beating against each other as the goose
				# pinches the note up, then lets the last syllable squeak.
				var pitch := 302.0 + 141.0*smoothstep(0,0.075,t) - 116.0*smoothstep(0.09,0.24,t)
				pitch += 242.0*smoothstep(0.23,0.30,t)
				phase += TAU*pitch/RATE
				var pinch := 1.0 - 0.8*exp(-1700.0*(t-0.213)*(t-0.213))
				sample = sin(phase+0.53*sin(phase)) + 0.46*sin(2*phase) + 0.28*sin(phase*3.023)
				sample *= 0.55*pinch*smoothstep(0.0,0.018,t)*(1.0-smoothstep(0.26,0.35,t))
			1:
				# Cork, fizz and the chairman's monocle pinging off the table.
				phase += TAU*(164.0 + 870.0*exp(-84.0*t))/RATE
				var noise := rng.randf_range(-1.0,1.0)
				air = lerpf(air,noise,0.25)
				sample = 1.05*sin(phase)*exp(-27.0*t) + 0.39*(noise-air)*exp(-12.0*t)
				if t > 0.175:
					var s := t-0.175
					var ring := TAU*1396.91*s
					sample += (sin(ring)+0.29*sin(2.62*ring))*0.42*exp(-8.4*s)*smoothstep(0,0.003,s)
			2:
				# A muted brass sigh. Drop from F to D-flat and let the
				# second note sag progressively as the air runs out.
				var sag := smoothstep(0.41,0.86,t)
				phase += TAU*(174.61-36.02*smoothstep(0.224,0.29,t)-30.0*sag)/RATE
				var breath := 1.0-smoothstep(0.19,0.24,t)+smoothstep(0.256,0.30,t)
				sample = sin(phase)+0.62*sin(phase*2)+0.30*sin(phase*3)+0.17*sin(phase*5)
				sample *= 0.49*breath*smoothstep(0.0,0.026,t)*(1.0-sag)
		var fade := smoothstep(0,0.001,t)*(1.0-smoothstep(LENGTHS[index]-0.018,LENGTHS[index],t))
		pcm.encode_s16(i*2,roundi(11300.0*sample*fade))
	clip.data = pcm
	return clip
