extends Node
## Three bounded World voices. The shared game mixer still owns paper,
## speech, sales and Q. All presets use the same prerecorded source waves.
const TRACTION := preload("res://assets/audio/collector/traction.wav")
const BRUSHES := preload("res://assets/audio/collector/brushes.wav")
const BRAKE := preload("res://assets/audio/collector/brake.wav")
const Ride = preload("res://game/scale/ride_collector.gd")
var drive := AudioStreamPlayer.new()
var rollers := AudioStreamPlayer.new()
var vent := AudioStreamPlayer.new()
var _level := 0.0
var _drive := 0.0
var _spin := 0.0
var _load := 0.0
var _hold := 0.0
var _duck := 1.0
var _vent_gain := 0.0
var _braking := false
var _lockout := 0.0
var _last_speed := 0.0

func _ready() -> void:
	_bind(drive,TRACTION,true)
	_bind(rollers,BRUSHES,true)
	_bind(vent,BRAKE,false)

func _bind(player: AudioStreamPlayer, source: AudioStreamWAV, loop: bool) -> void:
	add_child(player)
	var clip := source.duplicate() as AudioStreamWAV
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
	clip.loop_begin = 0
	clip.loop_end = roundi(clip.get_length()*clip.mix_rate)
	player.stream = clip
	player.bus = &"World"
	player.volume_db = -80.0

func set_level(level: float) -> void:
	_level = clampf(level,0.0,1.0)
	if _level <= 0.0001:
		pause()
	else:
		_mix()

func pause() -> void:
	for player: AudioStreamPlayer in [drive,rollers,vent]:
		player.stop()
		player.volume_db = -80.0
	_drive = 0.0
	_spin = 0.0
	_load = 0.0
	_hold = 0.0
	_duck = 1.0
	_vent_gain = 0.0
	_braking = false
	_lockout = 0.0
	_last_speed = 0.0

func collect(count: int, limit: int) -> void:
	if _level <= 0.0001 or count <= 0 or limit <= 0:
		return
	_load = sqrt(clampf(float(count)/limit,0.0,1.0))
	_hold = 0.11

func tick(delta: float, speed: float, throttle: float, braking: bool, held: bool,
		speaking: bool, blasting: bool) -> void:
	if _level <= 0.0001 or delta <= 0.0:
		return
	var travel := clampf(absf(speed)/Ride.TOP_SPEED,0.0,1.0)
	var powered := travel > 0.0 and not braking and throttle*speed > 0.0
	var target := sqrt(travel)*(1.0 if powered else 0.47)
	_drive = move_toward(_drive,target,delta*8.0)
	drive.pitch_scale = 0.72+0.71*travel
	# Keep the short load pulse audible even when a successful tap lasts one tick.
	_spin = move_toward(_spin,float(held or _hold>0.0),delta*(17.0 if held or _hold>0.0 else 6.0))
	_hold = maxf(0.0,_hold-delta)
	if _hold == 0.0:
		_load = move_toward(_load,0.0,delta*6.0)
	rollers.pitch_scale = 0.72+0.39*_spin-0.17*_load
	var duck := 0.19 if speaking else (0.28 if blasting else 1.0)
	_duck = move_toward(_duck,duck,delta*(35.0 if duck < _duck else 4.0))
	_lockout = maxf(0.0,_lockout-delta)
	var entry := maxf(travel,_last_speed)
	var release := braking and not _braking and entry>0.11 and _lockout==0.0
	if release:
		_lockout = 0.45
		_vent_gain = 0.16+0.24*entry
		vent.pitch_scale = 1.0+0.16*entry
	_braking = braking
	_last_speed = travel
	_mix()
	if release:
		vent.play()
	_run(drive,_drive>0.0)
	_run(rollers,_spin>0.0)

func _run(player: AudioStreamPlayer, active: bool) -> void:
	if active and not player.playing:
		player.play()
	elif not active and player.playing:
		player.stop()

func _mix() -> void:
	var gain := _level*_duck
	drive.volume_linear = gain*0.32*_drive
	rollers.volume_linear = gain*(0.21+0.22*_load)*_spin
	vent.volume_linear = gain*_vent_gain
