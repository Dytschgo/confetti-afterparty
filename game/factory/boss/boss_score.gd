extends RefCounted
## Eight bars in D minor. Render once per arrangement, then the audio thread
## loops the PCM directly. No beat scheduling or mixing on combat frames.
const RATE := 16800
const ROOTS := [38, 34, 41, 36, 38, 34, 31, 33]
const THIRDS := [3, 4, 4, 4, 3, 4, 3, 4]
const MOTIF := [0, 7, 12, 7, 0, 12, 7, 12]
const KICKS := [0, 6, 8, 11]
const DOUBLE_KICKS := [0, 2, 3, 6, 8, 10, 11, 14]

static func _pitch(note: int) -> float:
	return TAU * 440.0 * pow(2.0, (note - 69) / 12.0)

static func render_loop(phase: int) -> AudioStreamWAV:
	var wings := phase == 2
	# Integral sixteenths at 144 / 160 BPM keep the wrap exactly on beat.
	var tick := 1575 if wings else 1750
	var frames := ROOTS.size() * 16 * tick
	var pcm := PackedByteArray()
	pcm.resize(frames * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1207 + phase
	var last_noise := 0.0
	var kick_time := 1.0
	var snare_time := 1.0
	var hat_time := 1.0
	var cursor := 0
	for bar in ROOTS.size():
		var root := int(ROOTS[bar])
		var bass := _pitch(root)
		var third := _pitch(root + int(THIRDS[bar]) + 12)
		var fifth := _pitch(root + 19)
		for beat in 16:
			if beat in (DOUBLE_KICKS if wings else KICKS):
				kick_time = 0.0
			if beat == 4 or beat == 12 or (bar % 4 == 3 and beat >= 14):
				snare_time = 0.0
			if wings or beat % 2 == 0:
				hat_time = 0.0
			var stride := 1 if wings else 2
			var note := int(MOTIF[(beat / stride) % 8])
			if beat >= 12 and bar % 2 == 1:
				note = int(THIRDS[bar]) + (12 if beat >= 14 else 0)
			var lead := _pitch(root + note + 24)
			var accent := 1.0 if beat % 4 < 2 else 0.78
			for j in tick:
				var t := float(beat * tick + j) / RATE
				var bar_pos := float(beat * tick + j) / (16 * tick)
				var bow := minf(1.0, minf(bar_pos * 15.0, (1.0 - bar_pos) * 18.0))
				var chord := sin(third * t) + sin(fifth * t) + sin(bass * t * 2.005)
				var strings := bow * (chord * 0.085 + sin(third * t * 2.007) * 0.034)
				# Palm-muted fifths, bowed harmony and a moving upper register.
				var pluck := float((beat % stride) * tick + j) / (tick * stride)
				var env := minf(1.0, pluck * 40.0) * (1.0 - pluck) * accent
				var p := bass * pluck * tick * stride / RATE
				var riff := tanh(2.3 * sin(p) + sin(p * 1.5) + 0.42 * sin(p * 3.0))
				var melody := sin(lead * pluck * tick * stride / RATE) * env
				var noise := rng.randf_range(-1.0, 1.0)
				var hats := (noise - last_noise) * exp(-hat_time * 49.0) * 0.13
				last_noise = noise
				var snare := (noise * 0.39 + sin(snare_time * 1181.0) * 0.21) * exp(-snare_time * 19.0)
				var kick := sin(314.0 * kick_time + 11.0 * (1.0 - exp(-kick_time * 51.0))) * exp(-kick_time * 15.0)
				var center := riff * env * 0.36 + kick * 0.59 + snare
				var left := center + strings + hats * 0.7 + melody * 0.12
				var right := center + strings * 0.65 + hats + melody * 0.21
				pcm.encode_s16(cursor, int(31000.0 * tanh(left * 1.35)))
				pcm.encode_s16(cursor + 2, int(31000.0 * tanh(right * 1.35)))
				cursor += 4
				kick_time += 1.0 / RATE
				snare_time += 1.0 / RATE
				hat_time += 1.0 / RATE
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = RATE
	wav.data = pcm
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frames
	return wav
