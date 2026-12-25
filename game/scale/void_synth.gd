extends Node
## Two Night piston loops plus one shared ability channel for all tools.
const IGNITION := preload("res://assets/audio/void/ignition.wav")
const IGNITION_GAIN := 0.88
const INTRO_ATTACK_GAIN := IGNITION_GAIN * 0.5
const INTRO_ATTACK_SECONDS := 0.25
const INTRO_RECOVERY_SECONDS := 0.10
const IGNITION_COOLDOWN := 1.0
const CORE := preload("res://assets/audio/void/core.wav")
const LIFT := preload("res://assets/audio/void/lift.wav")
const BLAST := preload("res://assets/audio/void/blast.wav")
const SUNFIRE := preload("res://assets/audio/arcane/sunfire.wav")
const SHOCKS := [
	BLAST,
	preload("res://assets/audio/arcane/seal_1.wav"),
	preload("res://assets/audio/arcane/seal_2.wav"),
	preload("res://assets/audio/arcane/seal_3.wav"),
	preload("res://assets/audio/arcane/seal_4.wav"),
]
const WIND := preload("res://assets/audio/void/wind.wav")
const BODY_GAIN := 0.52
const LIFT_GAIN := 0.39
const WIND_GAIN := 0.46
const BLAST_GAIN := 0.72
const Sounds := preload("res://game/sounds.gd")
var _dip := Sounds.ShockDip.new()
var core := AudioStreamPlayer.new()
var lift := AudioStreamPlayer.new()
var ability := AudioStreamPlayer.new()
var enabled := false
var level := 0.0
var body := 0.0
var pressure := 0.0
var duck := 1.0
var _held := false
var _cooldown := 0.0
var _peak := 0.0
var _hold := 0.0
var _accent_gain := WIND_GAIN
# Let the initial draw hit at full strength, then make space for the next
# piston strokes. A quick release keeps both the oscillator and its age.
var _draw_age := 0.0
const SETTLE_START := 1.40
const SETTLE_END := 2.95

func _ready() -> void:
	_setup(core,CORE)
	_setup(lift,LIFT)
	add_child(ability)
	ability.bus = &"World"
	ability.volume_db = -80.0

func blast(tier := 0, gilded := false) -> void:
	if enabled and level > 0.0001:
		# Replacing ignition must not lift both rotors before the Q strike.
		_dip.gain = _motor_gain()
		_dip.trigger(true)
	# Mix each cast into the same channel, including when it replaces ignition.
	# The highest Void tier stays under the original blast's sample ceiling.
	var rank := clampi(tier,0,SHOCKS.size()-1)
	var gain := BLAST_GAIN if enabled else WIND_GAIN
	if rank > 0:
		gain = 0.705+0.015*rank if enabled else 0.57+0.03*rank
	_accent(SUNFIRE if gilded and rank == 4 else SHOCKS[rank],gain)

func wind() -> void:
	_accent(WIND)

func _accent(clip: AudioStreamWAV, gain := WIND_GAIN) -> void:
	if level <= 0.0001:
		return
	_accent_gain = gain
	ability.stream = clip
	_mix()
	ability.play()

func _setup(player: AudioStreamPlayer, clip: AudioStreamWAV) -> void:
	add_child(player)
	var stream := clip.duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = roundi(stream.get_length()*stream.mix_rate)
	player.bus = &"World"
	player.stream = stream
	player.volume_db = -80.0

func configure(stage: int, rank: int, motor: int, volume: float) -> void:
	equip(stage == 8 and rank == 5 and motor >= 3, volume)

func equip(active: bool, volume: float) -> void:
	pause()
	enabled = active
	set_level(volume)

func set_level(value: float) -> void:
	level = clampf(value,0.0,1.0)
	if level <= 0.0001:
		pause()
	else:
		_mix()

func pause() -> void:
	_dip.reset()
	_draw_age = 0.0
	_held = false
	_cooldown = 0.0
	core.stop()
	lift.stop()
	ability.stop()
	ability.volume_db = -80.0
	core.volume_db = -80.0
	lift.volume_db = -80.0
	body = 0.0
	pressure = 0.0
	_hold = 0.0
	_peak = 0.0
	duck = 1.0

func collect(count: int, limit: int) -> void:
	if not enabled or level <= 0.0001 or count <= 0 or limit <= 0:
		return
	_peak = sqrt(clampf(float(count)/limit,0.0,1.0))
	_hold = 0.145

func tick(delta: float, held: bool, speaking: bool, entry_voice := false) -> void:
	if level <= 0.0001:
		return
	duck = move_toward(duck,0.22 if speaking else 1.0,delta*(25.0 if speaking else 3.5))
	if not enabled:
		if ability.playing:
			_mix()
		return
	# Share the accent voice. Q and wind always win, including on the first tick.
	_cooldown = maxf(0.0,_cooldown-delta)
	_held = held
	var start := held and body == 0.0 and _cooldown == 0.0 and not ability.playing
	if not held:
		_hold = 0.0
	var target := _peak if _hold > 0.0 else 0.0
	_hold = maxf(0.0,_hold-delta)
	body = move_toward(body,1.0 if held else 0.0,delta/(0.065 if held else 0.19))
	pressure = move_toward(pressure,target,delta/(0.045 if target > pressure else 0.18))
	if held:
		_draw_age = minf(SETTLE_END,_draw_age+delta)
	elif body == 0.0 and pressure == 0.0:
		_draw_age = 0.0
	if start:
		_cooldown = IGNITION_COOLDOWN
		# Only a new start underneath the room introduction shares its first
		# 250 ms with the speaker. Keep the two rotors and all Q hits intact.
		_accent(IGNITION,INTRO_ATTACK_GAIN if speaking and entry_voice else IGNITION_GAIN)
	elif ability.stream == IGNITION and _accent_gain < IGNITION_GAIN:
		var release := delta
		if speaking and entry_voice:
			release = clampf(IGNITION_COOLDOWN - _cooldown - INTRO_ATTACK_SECONDS,0.0,delta)
		var slope := (IGNITION_GAIN - INTRO_ATTACK_GAIN) / INTRO_RECOVERY_SECONDS
		_accent_gain = move_toward(_accent_gain,IGNITION_GAIN,release * slope)
	_dip.advance(delta)
	# Q can precede the first held tick. Let its dip advance in silence.
	if not held and body == 0.0 and pressure == 0.0 and ability.stream == IGNITION:
		ability.stop()
	_mix()
	# Keep the running oscillator through a quick re-press. Restart only from silence.
	if body > 0.0 and not core.playing:
		core.play()
	elif body == 0.0 and core.playing:
		core.stop()
	if pressure > 0.0 and not lift.playing:
		lift.play()
	elif pressure == 0.0 and lift.playing:
		lift.stop()

func _motor_gain() -> float:
	if ability.stream == IGNITION and ability.playing:
		var age := IGNITION_COOLDOWN - _cooldown
		return _dip.gain * lerpf(0.38,1.0,smoothstep(0.33,0.66,age))
	return _dip.gain

func _mix() -> void:
	var accent_gain := _accent_gain
	var motor_gain := _motor_gain()
	if ability.stream == IGNITION:
		accent_gain = _accent_gain if _held else _accent_gain * body
	# Trim only the motor above the floor of the Q dip. The full attack,
	# later strikes and shimmer are on a separate, unchanged channel.
	var pocket := Sounds.ShockDip.FLOOR_GAIN
	var trim := smoothstep(SETTLE_START,SETTLE_END,_draw_age) * maxf(0.0,motor_gain-pocket)/(1.0-pocket)
	ability.volume_db = linear_to_db(maxf(0.0001,level*duck*accent_gain))
	core.volume_db = linear_to_db(maxf(0.0001,level*duck*body*BODY_GAIN*(motor_gain-0.53*trim)))
	lift.volume_db = linear_to_db(maxf(0.0001,level*duck*pressure*LIFT_GAIN*(motor_gain-0.40*trim)))
