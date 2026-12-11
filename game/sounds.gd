extends Node

var clips := {}
var player: AudioStreamPlayer
var level := 0.75

func _ready() -> void:
	player = AudioStreamPlayer.new()
	player.max_polyphony = 6
	add_child(player)
	clips = {
		"paper": synth(0.16, 620.0, 0.67, 1),
		"sweep": synth(0.18, 151.0, 0.80, 2),
		"full": synth(0.23, 195.0, 0.12, 3),
		"money": synth(0.38, 523.25, 0.035, 4),
		"buy": synth(0.43, 392.0, 0.045, 5),
		"unload": synth(1.02, 103.0, 0.74, 6),
		"fan": synth(2.78, 44.0, 0.51, 7)}

func synth(duration: float, pitch: float, grit: float, seed_value: int) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var count := int(duration * wav.mix_rate)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var noise := 0.0
	for i in count:
		var t := i / float(wav.mix_rate)
		var note := pow(1.2599, floorf(t * 11.0)) if seed_value in [4, 5] else 1.0
		var phase := TAU * t * pitch * note * (0.86 + minf(0.40, t * 0.19))
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.26)
		var amplitude := minf(1.0, t * (8.0 if seed_value == 7 else 270.0)) * pow(maxf(0.0, 1.0 - t / duration), 1.2)
		var sample := lerpf(sin(phase) * 0.66 + sin(phase * 1.99) * 0.23, noise * 1.75, grit)
		pcm.encode_s16(i * 2, int(sample * amplitude * 13300))
	wav.data = pcm
	return wav

func play_effect(id: String) -> void:
	player.stream = clips[id]
	player.volume_db = linear_to_db(maxf(0.0001, level * (0.45 if id == "sweep" else 0.72)))
	player.pitch_scale = randf_range(0.92, 1.075) if id in ["paper", "sweep"] else 1.0
	player.play()

func set_level(value: float) -> void:
	level = value

