extends Node
## Two layers over the ballroom's own recording, one for each of the last two
## portraits, and the velvet in front of it until the curtains open. The notes
## of every bar come from the recording (sunrise.ogg: D major, 26 bars, 108.47
## beats a minute), so a layer can join at any bar. All sounds are recorded.
const Recorded := preload("res://game/recorded.gd")
const Organ := preload("res://game/scale/organ_surprise.gd")
const TRACK := 2
const BEAT := 60.0 / 108.466
const FIRST_BEAT := 0.435
const BARS := 26
# Bass and two upper notes of each bar, as semitones over D.
const HARMONY := [
	[0, 4, 12], [9, 4, 11], [4, 4, 11], [5, 5, 12], [5, 5, 11], [5, 5, 11], [0, 4, 12],
	[9, 9, 4], [4, 4, 4], [5, 5, 12], [5, 5, 12], [7, 7, 11], [9, 4, 9], [4, 4, 12],
	[0, 4, 7], [5, 9, 5], [5, 5, 12], [7, 7, 2], [7, 2, 4], [9, 9, 12], [9, 4, 12],
	[5, 9, 12], [5, 9, 5], [7, 7, 2], [0, 7, 11], [4, 11, 4],
]
## The pipe was recorded on the B flat below middle C, eight semitones over D.
const PIPE_TUNE := -8
## The glass rings A over E. Seven semitones over D.
const GLASS_TUNE := -7
const VELVET_HZ := 1900.0
const OPEN_HZ := 19000.0

## Set by sunrise_show.gd. 0 to 1.
var glass := 0.0
var pipes := 0.0
var velvet := 0.0
var level := 1.0
var speaking := false
var organ: Organ

var _music: Node
var _filter := AudioEffectLowPassFilter.new()
var _pipe: Array[AudioStreamPlayer3D] = []
var _glass: Array[AudioStreamPlayer] = []
var _turn := 0
var _ring := 0
var _last := -1
var _duck := 1.0


func setup(music: Node, instrument: Organ) -> void:
	_music = music
	organ = instrument
	var note := Recorded.clip("arena/organ_pipe")
	for i in 8:
		var voice := AudioStreamPlayer3D.new()
		voice.stream = note
		voice.bus = &"Music"
		voice.unit_size = 13.0
		voice.max_db = -4.0
		voice.attenuation_filter_cutoff_hz = 20500.0
		voice.position = Vector3(-26.0 / 7.0, 3.0, -10.4)
		add_child(voice)
		_pipe.append(voice)
	var chime := Recorded.clip("winter/bottle_sparkle")
	for i in 4:
		var voice := AudioStreamPlayer.new()
		voice.stream = chime
		voice.bus = &"Music"
		add_child(voice)
		_glass.append(voice)
	var bus := AudioServer.get_bus_index(&"Music")
	if bus >= 0:
		AudioServer.add_bus_effect(bus, _filter)
	_veil()


func _exit_tree() -> void:
	var bus := AudioServer.get_bus_index(&"Music")
	if bus < 0:
		return
	for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
		if AudioServer.get_bus_effect(bus, i) == _filter:
			AudioServer.remove_bus_effect(bus, i)


func _veil() -> void:
	_filter.cutoff_hz = OPEN_HZ * pow(VELVET_HZ / OPEN_HZ, velvet)
	var bus := AudioServer.get_bus_index(&"Music")
	for i in AudioServer.get_bus_effect_count(bus) if bus >= 0 else 0:
		if AudioServer.get_bus_effect(bus, i) == _filter:
			AudioServer.set_bus_effect_enabled(bus, i, velvet > 0.002)


## Counted beat of the recording now playing, or -1.
func beat() -> int:
	var slot: int = _music._slots.find(TRACK) if _music else -1
	if slot < 0:
		return -1
	var player: AudioStreamPlayer = _music._players[slot]
	if not player.playing or player.stream_paused:
		return -1
	var at := player.get_playback_position() + AudioServer.get_time_since_last_mix()
	return posmod(floori((at - FIRST_BEAT) / BEAT), BARS * 4)


static func chord(bar: int) -> Array:
	return HARMONY[posmod(bar, BARS)]


func tick(delta: float) -> void:
	_duck = move_toward(_duck, 0.2 if speaking else 1.0, delta * (10.0 if speaking else 2.5))
	_veil()
	var now := beat()
	if now == _last or now < 0:
		return
	_last = now
	var notes := chord(now / 4)
	match now % 4:
		0:
			_blow(notes[0] - 12, 0.95)
			_blow(notes[1], 0.55)
			_blow(notes[2], 0.50)
			_strike(notes[1] + 12, 0.8)
			if organ and pipes > 0.0:
				organ.breathe()
		1:
			_strike(notes[2] + 12, 0.45)
		2:
			_blow(notes[0], 0.60)
			_blow(notes[2], 0.45)
			_strike(notes[0] + 12, 0.6)
		3:
			_blow(notes[1], 0.40)
			_strike(notes[1] + 24, 0.35)


## Everything the hall has, for the third portrait.
func finale() -> void:
	var notes := chord(maxi(_last, 0) / 4)
	for note: int in [notes[0] - 12, notes[0], notes[1], notes[2], notes[1] + 12]:
		_blow(note, 1.25)
	_strike(notes[0] + 12, 1.2)
	_strike(notes[1] + 12, 1.0)


## A single glass note that belongs to the bar now playing.
func chime(step: int) -> void:
	var notes := chord(maxi(_last, 0) / 4)
	_ring_glass(notes[step % 3] + 12 * (1 + step / 3), 0.9)


func _blow(note: int, strength: float) -> void:
	if pipes <= 0.0 or level <= 0.0001:
		return
	var voice := _pipe[_turn]
	_turn = (_turn + 1) % _pipe.size()
	voice.pitch_scale = pow(2.0, (note + PIPE_TUNE) / 12.0)
	voice.volume_db = linear_to_db(0.22 * strength * pipes * level * _duck)
	voice.play()


func _strike(note: int, strength: float) -> void:
	if glass > 0.0:
		_ring_glass(note, strength * glass)


func _ring_glass(note: int, strength: float) -> void:
	if level <= 0.0001:
		return
	var voice := _glass[_ring]
	_ring = (_ring + 1) % _glass.size()
	voice.pitch_scale = pow(2.0, (note + GLASS_TUNE - 12) / 12.0)
	voice.volume_db = linear_to_db(maxf(0.0001, 0.108 * strength * level * _duck))
	voice.play()


func hush() -> void:
	for voice in _pipe:
		voice.stop()
	for voice in _glass:
		voice.stop()
