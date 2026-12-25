extends Node3D
## The crucible's sounds, from the hall's own recordings, placed where they
## happen. They stop with the pause menu and step back while anyone speaks.
const CLIPS := {
	"bell": preload("res://assets/audio/arcade/anvil.wav"),
	"ignite": preload("res://assets/audio/arcade/launch.wav"),
	"ratchet": preload("res://assets/audio/arcade/ratchet.wav"),
	"couple": preload("res://assets/audio/arcade/coupling.wav"),
	"steam": preload("res://assets/audio/mail/puff.wav"),
	"seat": preload("res://assets/audio/winter/bottle_sparkle.wav"),
	"paper": preload("res://assets/audio/boss/paper_cascade.wav"),
}
## Beds that run as long as the machine does.
const BEDS := {
	"hoist": preload("res://assets/audio/arcade/hoist.wav"),
	"molten": preload("res://assets/audio/forge/glass_flow.wav"),
}
const VOICES := 5
var _game: Node
var _players: Array[AudioStreamPlayer3D] = []
var _gains := PackedFloat32Array()
var _ends := PackedFloat32Array()
var _beds := {}
var _want := {}
var _duck := 1.0
var _next := 0

func setup(host: Node) -> void:
	_game = host
	name = "CrucibleFoley"
	for i in VOICES:
		_players.append(_player())
		_gains.append(0.0)
		_ends.append(0.0)
	for id: String in BEDS:
		var loop := (BEDS[id] as AudioStreamWAV).duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_begin = 0
		loop.loop_end = roundi(loop.get_length()*loop.mix_rate)-1
		var p := _player()
		p.stream = loop
		p.volume_linear = 0.0
		_beds[id] = p
		_want[id] = 0.0

func _player() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = &"World"
	p.unit_size = 14.0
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
	p.position = at
	p.pitch_scale = pitch
	_gains[i] = gain
	_ends[i] = seconds if seconds > 0.0 else 99.0
	p.volume_linear = clampf(_game.volume,0.0,1.0)*gain*_attenuation(p)
	p.stream_paused = false
	p.play()

func _attenuation(p: AudioStreamPlayer3D) -> float:
	return maxf(0.58,_duck) if p.stream == CLIPS.seat else _duck

func bed(id: String, at: Vector3, gain: float, pitch := 1.0) -> void:
	_beds[id].position = at
	_beds[id].pitch_scale = pitch
	_want[id] = gain

func tick(delta: float) -> void:
	var paused: bool = not _game.playing
	for p: AudioStreamPlayer3D in _players+_beds.values():
		if p.stream_paused != paused:
			p.stream_paused = paused
	if paused:
		return
	var speaking: bool = _game._audio.speaking()
	_duck = move_toward(_duck,0.28 if speaking else 1.0,delta/(0.06 if speaking else 0.35))
	var level := clampf(_game.volume,0.0,1.0)*_duck
	for i in VOICES:
		if _players[i].playing:
			_ends[i] -= delta
			if _ends[i] <= 0.0:
				_players[i].stop()
			else:
				_players[i].volume_linear = clampf(_game.volume,0.0,1.0)*_attenuation(_players[i])*_gains[i]*clampf(_ends[i]/0.22,0.0,1.0)
	for id: String in _beds:
		var p: AudioStreamPlayer3D = _beds[id]
		var goal: float = _want[id]*level
		if goal <= 0.001 and p.volume_linear <= 0.002:
			if p.playing:
				p.stop()
			continue
		if not p.playing:
			p.volume_linear = 0.0
			p.play()
		p.volume_linear = move_toward(p.volume_linear,goal,delta*1.8)
