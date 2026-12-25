extends Node
## Sweep accents share the tonal centre of each alternating music bed.
const BANKS := [
	[preload("res://assets/audio/sweep/felt_flow.ogg"), preload("res://assets/audio/sweep/felt_ready.ogg"), preload("res://assets/audio/sweep/felt_clear.ogg")],
	[preload("res://assets/audio/sweep/glass_flow.ogg"), preload("res://assets/audio/sweep/glass_ready.ogg"), preload("res://assets/audio/sweep/glass_clear.ogg")],
	[preload("res://assets/audio/sweep/brass_flow.ogg"), preload("res://assets/audio/sweep/brass_ready.ogg"), preload("res://assets/audio/sweep/brass_clear.ogg")],
]
const HALLS := [0,1,2,2,1,1,2,1,0]
const NOTES := [0,3,7,12]
const GAIN := [0.19,0.29,0.48]
var players: Array[AudioStreamPlayer] = []
var level := 0.0
var bank := 0
var transpose := 0
var previous := 0
var finished := false
var duck := 1.0
var paused := false

func _ready() -> void:
	for i in GAIN.size():
		var player := AudioStreamPlayer.new()
		add_child(player)
		player.bus = &"Music"
		players.append(player)

func configure(stage: int, volume: float) -> void:
	for player in players:
		player.stop()
	bank = HALLS[clampi(stage,0,HALLS.size()-1)]
	transpose = -3 if stage % 2 else 0
	level = clampf(volume,0.0,1.0)
	duck = 1.0
	previous = 0
	finished = false
	paused = false

func set_level(volume: float) -> void:
	level = clampf(volume,0.0,1.0)
	_mix()

func tick(delta: float, speaking: bool) -> void:
	paused = false
	var gain := move_toward(duck,0.24 if speaking else 1.0,delta * (14.0 if speaking else 2.8))
	if gain == duck:
		return
	duck = gain
	_mix()

func _mix() -> void:
	for i in players.size():
		if level <= 0.0001:
			players[i].stop()
		elif players[i].playing:
			players[i].volume_db = linear_to_db(maxf(0.0001,level * duck * GAIN[i]))

func collect(chain: int, just_charged: bool, perfect: bool) -> void:
	if paused or finished:
		return
	var step := clampi(int(chain/6.0),0,4)
	var rising := step > previous
	previous = step
	finished = perfect
	if level <= 0.0001 or not (perfect or just_charged or rising):
		return
	# Only one new accent per pickup. Let the preceding note decay naturally.
	var cue := 2 if perfect else (1 if just_charged else 0)
	var player := players[cue]
	player.stream = BANKS[bank][cue]
	player.pitch_scale = pow(2.0,(transpose + (NOTES[step-1] if cue==0 else 0))/12.0)
	player.volume_db = linear_to_db(level * duck * GAIN[cue])
	player.play()

func pause() -> void:
	paused = true
	for player in players:
		player.stop()
