extends Node
## One track slot per venue, matching physical venue IDs (`tour.stage + 2` for halls):
##  0: lobby.ogg   (Hotel Lobby)
##  1: dance.ogg   (The After Hours)
##  2: sunrise.ogg (Sunrise Ballroom, stage 0)
##  3: winter.ogg  (Winter Garden, stage 1)
##  4: ocean.ogg   (Ocean Terminal, stage 2)
##  5: neon.ogg    (Neon Arena, stage 3; NEON := 5)
##  6: orbital.ogg (Orbital Pavilion, stage 4)
##  7: aurora.ogg  (Aurora Grand Finale, stage 5)
##  8: foundry.ogg (Ember Foundry, stage 6)
##  9: tidal.ogg   (Tidal Observatory, stage 7)
## 10: express.ogg (Midnight Express, stage 8)
## 11: valley.ogg  (Confetti Works; VALLEY := 11)
## A slot whose Ogg is not on disk yet borrows the Lobby or club bed.
## Players are made on a venue's first visit, so the hotel only holds two.

const AUDIO_DIR := "res://assets/audio/room_music/"
const FILES := [
	"lobby.ogg",
	"dance.ogg",
	"sunrise.ogg",
	"winter.ogg",
	"ocean.ogg",
	"neon.ogg",
	"orbital.ogg",
	"aurora.ogg",
	"foundry.ogg",
	"tidal.ogg",
	"express.ogg",
	"valley.ogg",
]
const NEON := 5
const VALLEY := 11
# The two beds that are always present. Also the fallback for a missing slot.
const TRACKS := [
	preload("res://assets/audio/room_music/lobby.ogg"),
	preload("res://assets/audio/room_music/dance.ogg"),
]
# Full-track EBU R128 trims in FILES order, referenced to the Lobby (-14.2 LUFS).
# Apply per player so a crossfade never changes the level of the outgoing song.
const TRIM_DB := [0.0, 0.0, -2.1, -1.2, -1.2, -0.8, -1.8, -2.2, -1.2, -2.3, -2.3, -1.2]
const MAX_GAIN := 0.385
const DUCK_GAIN := 0.30
## The night train starts softly. It would vanish under its own introduction.
const DUCKS := {10: 0.45}
const CROSSFADE_SECONDS := 1.2
const MIN_GAIN := 0.0001
# Stage Drums lift the arena bed by up to this fraction. Dialogue still ducks it.
const INTENSITY_BOOST := 0.8
const INTENSITY_SECONDS := 0.5

var _players: Array[AudioStreamPlayer] = []
var _slots: Array[int] = []      # venue index of each player
var _weights: Array[float] = []  # crossfade weight of each player
var _room := 0
var _level := 1.0
var _ducked := false
## Part of the room's music that is heard, for places inside a room.
var share := 1.0
## The title screen: nothing else sounds there, so the song may.
var front := false
const FRONT_LIFT := 1.9
var _active := false
var _gain := 0.0
var _intensity := 0.0
var _intensity_mix := 0.0

static func track_path(index: int) -> String:
	return AUDIO_DIR + str(FILES[index])

## The stream a venue plays today: its own recording, or a shared bed.
static func track_for(index: int) -> AudioStream:
	var path := track_path(index)
	if ResourceLoader.exists(path):
		var stream := ResourceLoader.load(path) as AudioStream
		if stream:
			if stream is AudioStreamOggVorbis:
				stream.loop = true
			return stream
	return TRACKS[index % TRACKS.size()]

func _ready() -> void:
	for index in TRACKS.size():
		_add(index)
	_add(_room)
	for i in _players.size():
		_weights[i] = 1.0 if _slots[i] == _room else 0.0

func _add(index: int) -> void:
	if index in _slots:
		return
	var player := AudioStreamPlayer.new()
	player.bus = &"Music"
	player.stream = track_for(index)
	player.volume_db = linear_to_db(MIN_GAIN)
	add_child(player)
	_players.append(player)
	_slots.append(index)
	_weights.append(0.0)

func set_room(index: int) -> void:
	if index < 0 or index >= FILES.size():
		return
	_room = index
	if _room != NEON:
		_intensity = 0.0
	if not _players.is_empty():
		_add(index)

func set_level(value: float) -> void:
	_level = clampf(value, 0.0, 1.0)

## Reactive layer for the Neon Arena's Stage Drums. 0 is the ordinary mix.
func set_intensity(level: float) -> void:
	_intensity = clampf(level, 0.0, 1.0)

func set_ducked(ducked: bool) -> void:
	_ducked = ducked

func set_active(enabled: bool) -> void:
	_active = enabled

# Venues sharing a fallback bed hand the playhead over instead of restarting it.
func _start(i: int) -> void:
	var from := 0.0
	for other in _players.size():
		if other != i and _players[other].playing and _players[other].stream == _players[i].stream:
			from = _players[other].get_playback_position()
			break
	_players[i].play(from)

func _process(delta: float) -> void:
	var fade := delta / CROSSFADE_SECONDS
	for i in _weights.size():
		_weights[i] = move_toward(_weights[i], 1.0 if _slots[i] == _room else 0.0, fade)
	var target_gain := MAX_GAIN * _level if _active else 0.0
	target_gain *= FRONT_LIFT if front else share
	if _ducked:
		target_gain *= float(DUCKS.get(_room, DUCK_GAIN))
	# Make space for dialogue quickly and bring the music back in gently.
	var ramp_seconds := 0.08 if target_gain < _gain else 0.35
	_gain = move_toward(_gain, target_gain, delta * MAX_GAIN / ramp_seconds)
	_intensity_mix = move_toward(_intensity_mix, _intensity, delta / INTENSITY_SECONDS)

	for i in _players.size():
		var player := _players[i]
		var room_gain := _weights[i] * db_to_linear(TRIM_DB[_slots[i]])
		if room_gain == 0.0 and _slots[i] != _room:
			if player.playing:
				player.stop()
			continue
		var lift := 1.0 + INTENSITY_BOOST * _intensity_mix if _slots[i] == NEON else 1.0
		player.volume_db = linear_to_db(maxf(MIN_GAIN, _gain * room_gain * lift))
		if _active and not player.playing:
			_start(i)
		player.stream_paused = not _active and _gain == 0.0
