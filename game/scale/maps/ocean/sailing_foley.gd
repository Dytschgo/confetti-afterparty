extends Node3D
## Harbour sounds from the game's own recordings, placed out on the water. They
## stop with the pause menu and step back while anyone is speaking.
const CLIPS := {
	"horn": preload("res://assets/audio/marine/liner_signal.wav"),
	"departure": preload("res://assets/audio/marine/liner_departure.wav"),
	"steam": preload("res://assets/audio/mail/puff.wav"),
	"hoist": preload("res://assets/audio/arcade/hoist.wav"),
	"land": preload("res://assets/audio/arcade/coupling.wav"),
	"wave": preload("res://assets/audio/arcade/wake.wav"),
	"paper": preload("res://assets/audio/boss/paper_cascade.wav"),
}
## The crane and the wave are endless loops: seconds until they have died away.
const LASTS := {"hoist": 5.2, "wave": 6.4}
const FALL := 1.2
const VOICES := 6
var _game: Node
var _players: Array[AudioStreamPlayer3D] = []
var _gains := PackedFloat32Array()
var _left := PackedFloat32Array()
var _duck := 1.0
var _next := 0


func setup(host: Node) -> void:
	_game = host
	name = "SailingFoley"
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"World"
		p.unit_size = 24.0
		p.max_distance = 180.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_players.append(p)
		_gains.append(0.0)
		_left.append(INF)


func cue(id: String, at: Vector3, gain: float, pitch := 1.0) -> void:
	if _game.volume <= 0.0001:
		return
	var p := _players[_next]
	_gains[_next] = gain
	_left[_next] = LASTS.get(id,INF)
	_next = (_next+1)%VOICES
	p.stop()
	p.stream = CLIPS[id]
	# Horns carry farther than the quay machinery. Keep the far salutes audible.
	p.unit_size = 48.0 if id == "horn" or id == "departure" else 24.0
	p.position = at
	p.pitch_scale = pitch
	p.volume_linear = clampf(_game.volume,0.0,1.0)*gain*_attenuation(p)
	p.play()


func _attenuation(p: AudioStreamPlayer3D) -> float:
	return maxf(0.54,_duck) if p.stream == CLIPS.horn or p.stream == CLIPS.departure else _duck


func _process(delta: float) -> void:
	var paused: bool = not _game.playing
	var speaking: bool = _game.commentator.playing or _game.cleaner.speaker.playing or _game.voices.is_speaking()
	_duck = move_toward(_duck,0.32 if speaking else 1.0,delta/(0.06 if speaking else 0.35))
	for i in VOICES:
		var p := _players[i]
		if p.stream_paused != paused:
			p.stream_paused = paused
		if p.playing:
			if not paused:
				_left[i] -= delta
				if _left[i] <= 0.0:
					p.stop()
					continue
			p.volume_linear = clampf(_game.volume,0.0,1.0)*_gains[i]*_attenuation(p)*minf(1.0,_left[i]/FALL)
