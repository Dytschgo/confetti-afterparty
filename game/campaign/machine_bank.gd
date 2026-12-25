extends RefCounted
## One dedicated receipt voice (UI), two independent activation voices (World).
## All are direct children of Sounds, so its existing stop_all handles teardown.
const MOTOR := [
	preload("res://assets/audio/machine/motor_1.wav"),
	preload("res://assets/audio/machine/motor_2.wav"),
	preload("res://assets/audio/machine/motor_3.wav"),
	preload("res://assets/audio/machine/motor_4.wav"),
	preload("res://assets/audio/machine/motor_5.wav"),
	preload("res://assets/audio/machine/motor_6.wav"),
	preload("res://assets/audio/machine/motor_7.wav"),
	preload("res://assets/audio/machine/motor_8.wav"),
	preload("res://assets/audio/machine/motor_9.wav"),
	preload("res://assets/audio/machine/motor_10.wav"),
	preload("res://assets/audio/machine/motor_11.wav")
]
const OVERDRIVE := [
	preload("res://assets/audio/machine/overdrive_1.wav"),
	preload("res://assets/audio/machine/overdrive_2.wav"),
	preload("res://assets/audio/machine/overdrive_3.wav"),
	preload("res://assets/audio/machine/overdrive_4.wav")
]
const MAGNET := [
	preload("res://assets/audio/machine/magnet_1.wav"),
	preload("res://assets/audio/machine/magnet_2.wav"),
	preload("res://assets/audio/machine/magnet_3.wav"),
	preload("res://assets/audio/machine/magnet_4.wav")
]
const BANK := {&"motor":MOTOR, &"overdrive":OVERDRIVE, &"magnet":MAGNET}
## The shop receipt can wait for a sentence. A boost just pressed cannot.
const SPEECH := {&"motor":0.24, &"overdrive":0.8, &"magnet":0.8}
const GAIN := {&"motor":0.50, &"overdrive":0.53, &"magnet":0.57}
## A boost speaks first: its opening is heard in full, then it makes room.
const OPENING := 0.10
const SETTLE := 0.04
var voices: Dictionary = {}
var _age: Dictionary = {}


## True while an opening is still being mixed down.
func tick(delta: float) -> bool:
	var mixing := not _age.is_empty()
	for slot in _age.keys():
		_age[slot] += delta
		if _age[slot] >= OPENING + SETTLE:
			_age.erase(slot)
	return mixing


func sync(active: bool, level: float, speech: float) -> void:
	for slot in voices:
		var player: AudioStreamPlayer = voices[slot]
		if level <= 0.0001 or (slot != &"motor" and not active):
			player.stop()
			player.volume_db = -80.0
		else:
			player.volume_linear = level*float(GAIN[slot])*lerpf(1.0,float(SPEECH[slot]),speech*_room(slot))


func _room(slot: StringName) -> float:
	return clampf((float(_age[slot])-OPENING)/SETTLE,0.0,1.0) if _age.has(slot) else 1.0


func play(parent: Node, slot: StringName, tier: int, active: bool, level: float, speech: float) -> bool:
	if not BANK.has(slot) or tier < 1 or tier > BANK[slot].size():
		return false
	if level <= 0.0001 or (slot != &"motor" and not active):
		return false
	if not voices.has(slot):
		var voice := AudioStreamPlayer.new()
		voice.name = "Machine_"+String(slot)
		voice.bus = &"UI" if slot == &"motor" else &"World"
		voice.max_polyphony = 1
		parent.add_child(voice)
		voices[slot] = voice
	var player: AudioStreamPlayer = voices[slot]
	player.stop()
	player.stream = BANK[slot][tier-1]
	if slot != &"motor":
		_age[slot] = 0.0
	sync(active,level,speech)
	player.play()
	return true
