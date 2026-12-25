extends Node3D
## Presentation only. The campaign owns all input, scores, paper and saves.
## Each sound starts with its 60 Hz clip. The synth tail can outlast the pose.

signal paper_bloom(origin: Transform3D, finale: bool)
## One cosmetic closure beat, even if a slow frame crosses the entire clip.
signal paper_sealed
## The pose is free for another input, even when the echoes are still audible.
signal sequence_ended

const CLIPS := [&"Idle", &"Burst", &"Charge", &"Finale", &"Recover", &"Reload"]
const BEATS := {&"Burst": 3.0 / 60.0, &"Finale": 6.0 / 60.0, &"Reload": 64.0 / 60.0}
const BURSTS := [
	preload("res://game/curtain_call/audio/burst_1.wav"),
	preload("res://game/curtain_call/audio/burst_2.wav"),
	preload("res://game/curtain_call/audio/burst_3.wav")
]
const CUES := {
	&"Charge": preload("res://game/curtain_call/audio/charge.wav"),
	&"Finale": preload("res://game/curtain_call/audio/finale.wav"),
	&"Recover": preload("res://game/curtain_call/audio/recover.wav"),
	&"Reload": preload("res://game/curtain_call/audio/reload.wav")
}
## Five half-second bursts can overlap the last two finale tails. Prefer a
## free voice even when an older echo precedes several short cues.
const MAX_VOICES := 8
## Leave room for overlapping decays. The sum of the separate peak
## envelopes at the shortest action intervals is about 1.26 at unity.
const MIX_GAIN := 0.70
var _voices: Array[AudioStreamPlayer] = []
var _cursor := 0
var _since_burst := INF
@export_range(0.0, 1.0) var effects_volume := 1.0:
	set(value):
		effects_volume = clampf(value,0.0,1.0)
		for voice in _voices:
			if effects_volume == 0.0:
				voice.stop()
			else:
				voice.volume_db = _cue_level_db(voice, voice.get_playback_position())
@export var reduced_motion := false

var _player: AnimationPlayer
var _anchor: Node3D
var _take := 0
var _clip: StringName = &""
var _time := 0.0
var _sent := false
var _length := 0.0
var _serial := 0
var _recover := false
## Opt-in arena timing. Keep marker positions in authored clip seconds so
## standalone playback and cancellation inside signal handlers stay intact.
var burst_interval := 0.0
var active_reload_time := 0.0
var _rate := 1.0

func _ready() -> void:
	set_process(false)
	_player = $Artwork.find_child("AnimationPlayer",true,false) as AnimationPlayer
	_anchor = $Artwork.find_child("PaperOrigin",true,false) as Node3D
	if _player == null or _anchor == null:
		push_error("Curtain Call needs AnimationPlayer and PaperOrigin")
		return
	for clip in CLIPS:
		if not _player.has_animation(clip):
			push_error("Curtain Call missing clip "+str(clip))
			return
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var bus := &"World" if AudioServer.get_bus_index(&"World") >= 0 else &"Master"
	for i in MAX_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.name = "CurtainCallAudio%d" % (i+1)
		voice.bus = bus
		add_child(voice)
		_voices.append(voice)
	_begin(&"Idle")
	set_process(true)

func busy() -> bool:
	return _clip != &"Idle"

func play_burst() -> bool:
	if busy():
		return false
	_begin(&"Burst")
	return true

func play_finale() -> bool:
	if busy():
		return false
	_recover = false
	_begin(&"Charge")
	return true

## Recover shares its first pose with the last frame of Charge. The finale
## already settles to idle on its own. Switching branches only at the shared
## pose prevents a second wind-up or a discontinuity in the handle.
func cancel_charge() -> bool:
	if _clip != &"Charge" or _recover:
		return false
	_recover = true
	return true

func play_reload() -> bool:
	if busy():
		return false
	_begin(&"Reload")
	return true

func reset_to_idle() -> void:
	if not _clip.is_empty():
		for voice in _voices:
			voice.stop()
		_cursor = 0
		_since_burst = INF
		_begin(&"Idle")

func _cue_level_db(voice: AudioStreamPlayer, age: float) -> float:
	var db := linear_to_db(effects_volume * MIX_GAIN)
	if voice.stream in BURSTS:
		# The authored crack lands at frame three. Use audio time so the
		# arena's accelerated animation cannot pull down the crack early.
		var tail := 1.0 if voice.get_meta(&"repeat_shot", false) else smoothstep(0.08, 0.16, age)
		db -= 4.0 * tail
	return db

func _play_cue(cue: AudioStream, offset: float) -> void:
	if effects_volume <= 0.0 or offset >= cue.get_length():
		return
	var slot := _cursor
	for i in MAX_VOICES:
		var candidate := (_cursor + i) % MAX_VOICES
		if not _voices[candidate].playing:
			slot = candidate
			break
	_cursor = (slot + 1) % MAX_VOICES
	var voice := _voices[slot]
	voice.stream = cue
	voice.pitch_scale = _rate if _clip == &"Reload" else 1.0
	if _clip == &"Burst":
		voice.set_meta(&"repeat_shot", _since_burst < 0.32)
		_since_burst = 0.0
	voice.volume_db = _cue_level_db(voice, offset)
	voice.play(offset)

func _begin(clip: StringName, offset := 0.0) -> void:
	_serial += 1
	_clip = clip
	_time = 0.0
	_sent = false
	_length = maxf(0.001,_player.get_animation(clip).length)
	_rate = 1.0
	if clip == &"Burst" and burst_interval > 0.0:
		_rate = _length / burst_interval
	elif clip == &"Reload" and active_reload_time > 0.0:
		_rate = _length / active_reload_time
	_player.play(clip,0.0)
	_player.seek(0.0,true)
	if clip == &"Idle":
		return
	var cue: AudioStream
	if clip == &"Burst":
		cue = BURSTS[_take]
		_take = (_take + 1) % BURSTS.size()
	else:
		cue = CUES[clip]
	_play_cue(cue,offset)

func _process(delta: float) -> void:
	_since_burst += delta
	for voice in _voices:
		if voice.playing and voice.stream in BURSTS:
			voice.volume_db = _cue_level_db(voice, voice.get_playback_position())
	# Carry excess frame time over phase boundaries. At low frame rates
	# sample the marker itself before advancing the rest of the frame.
	var left := delta
	while left > 0.0:
		if _clip == &"Idle":
			_time = 0.0 if reduced_motion else fmod(_time + left,_length)
			_player.seek(_time,true)
			return
		var sample := minf(_time + left * _rate,_length)
		if not _sent and BEATS.has(_clip) and sample >= float(BEATS[_clip]):
			_sent = true
			_player.seek(float(BEATS[_clip]),true)
			var serial := _serial
			if _clip == &"Reload":
				paper_sealed.emit()
			else:
				paper_bloom.emit(_anchor.global_transform,_clip == &"Finale")
			if not is_inside_tree() or is_queued_for_deletion() or serial != _serial:
				return
		left -= (sample - _time) / _rate
		_time = sample
		_player.seek(_time,true)
		if _time < _length:
			return
		if _clip == &"Charge":
			_begin(&"Recover" if _recover else &"Finale",maxf(0.0,left))
		else:
			_begin(&"Idle")
		if _clip == &"Idle":
			sequence_ended.emit()
			# A held trigger may already have started another clip. Carry the
			# fractional frame into it so cadence doesn't depend on frame rate.
			if not is_inside_tree() or is_queued_for_deletion() or _clip == &"Idle":
				return
