extends Node3D
## Station sounds from the hall's own recordings, placed on the tracks. They
## stop with the pause menu and step back while anyone is speaking.
const CLIPS := {
	"bell": preload("res://assets/audio/express/station_bell.wav"),
	"whistle": preload("res://assets/audio/express/steam_whistle.wav"),
	"brake": preload("res://assets/audio/arcade/brake.wav"),
	"steam": preload("res://assets/audio/mail/puff.wav"),
	"couple": preload("res://assets/audio/arcade/coupling.wav"),
	"paper": preload("res://assets/audio/boss/paper_cascade.wav"),
}
## The recordings are quiet next to those of the other halls.
const LIFT := 1.35
const RAIL = preload("res://assets/audio/arcade/rail.wav")
const VOICES := 6
var _game: Node
var _players: Array[AudioStreamPlayer3D] = []
var _gains := PackedFloat32Array()
var _ends := PackedFloat32Array()
var _rolling: AudioStreamPlayer3D
var _speed := 0.0
var _duck := 1.0
var _next := 0

func setup(host: Node) -> void:
	_game = host
	name = "StationFoley"
	for i in VOICES:
		_players.append(_player())
		_gains.append(0.0)
		_ends.append(0.0)
	_rolling = _player()
	var loop := RAIL.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = roundi(RAIL.get_length()*RAIL.mix_rate)-1
	_rolling.stream = loop

func _player() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = &"World"
	p.unit_size = 26.0
	p.max_distance = 90.0
	p.attenuation_filter_cutoff_hz = 9000.0
	add_child(p)
	return p

## Ends after so many seconds with a short fade. 0 plays the whole clip.
func cue(id: String, at: Vector3, gain: float, pitch := 1.0, seconds := 0.0) -> void:
	if not is_instance_valid(_game) or _game.volume <= 0.0001:
		return
	var i := _next
	_next = (_next+1)%VOICES
	var p := _players[i]
	p.stop()
	p.stream = CLIPS[id]
	# Carry the platform signals across the hall, even from the far siding.
	p.unit_size = 35.0 if id == "whistle" or id == "bell" else 26.0
	p.position = at
	p.pitch_scale = pitch
	gain *= LIFT
	_gains[i] = gain
	_ends[i] = seconds if seconds > 0.0 else 99.0
	p.volume_linear = clampf(_game.volume,0.0,1.0)*gain*_attenuation(p)
	p.stream_paused = false
	p.play()

func _attenuation(p: AudioStreamPlayer3D) -> float:
	return maxf(0.78,_duck) if p.stream == CLIPS.whistle or p.stream == CLIPS.bell else _duck

func roll(at: Vector3, speed: float) -> void:
	_rolling.position = at
	_speed = speed

func tick(delta: float) -> void:
	var paused: bool = not _game.playing
	for p in _players+[_rolling]:
		if p.stream_paused != paused:
			p.stream_paused = paused
	if paused:
		return
	var speaking: bool = _game.commentator.playing or _game.cleaner.speaker.playing or _game.voices.is_speaking()
	_duck = move_toward(_duck,0.52 if speaking else 1.0,delta/(0.06 if speaking else 0.35))
	var level := clampf(_game.volume,0.0,1.0)
	for i in VOICES:
		if _players[i].playing:
			_ends[i] -= delta
			if _ends[i] <= 0.0:
				_players[i].stop()
			else:
				_players[i].volume_linear = level*_attenuation(_players[i])*_gains[i]*clampf(_ends[i]/0.22,0.0,1.0)
	var loud := clampf(_speed/7.0,0.0,1.0)
	if loud > 0.01 and level > 0.0:
		if not _rolling.playing:
			_rolling.play()
		_rolling.volume_linear = level*_duck*0.62*LIFT*loud
		_rolling.pitch_scale = 0.72+0.40*loud
	elif _rolling.playing:
		_rolling.stop()
