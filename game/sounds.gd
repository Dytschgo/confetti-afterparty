extends Node

const Recorded = preload("res://game/recorded.gd")

signal cue_dispatched(id: StringName)

const Finish = preload("res://game/campaign/paper_finish.gd")
# Short, dry contact sounds share the existing World pool, player volume
# and pause policy. The motor itself carries the sustained load.
const CONTACTS := {
	Finish.STATIC_CLING: [&"paper_cling",preload("res://assets/audio/foley/paper_cling.wav"),0.27],
	Finish.GOLD: [&"paper_gold",preload("res://assets/audio/foley/paper_gold.wav"),0.23],
	Finish.FROST: [&"paper_crack",preload("res://assets/audio/foley/paper_crack.wav"),0.36],
	Finish.DAMP: [&"paper_peel",preload("res://assets/audio/foley/paper_peel.wav"),0.42],
	Finish.ARC: [&"paper_arc",preload("res://assets/audio/foley/paper_arc.wav"),0.27],
	Finish.ORBIT: [&"paper_lift",preload("res://assets/audio/foley/paper_lift.wav"),0.20],
	Finish.HEAT: [&"paper_ember",preload("res://assets/audio/foley/paper_ember.wav"),0.24],
	Finish.TIDE: [&"paper_peel",preload("res://assets/audio/foley/paper_peel.wav"),0.45],
	Finish.DRAFT: [&"paper_draft",preload("res://assets/audio/foley/paper_draft.wav"),0.24],
}
var _next_contact := 0.0
var _strain_until := 0.0
var _strain := 0.0

const FOLEY := {
	&"ui_focus": preload("res://assets/audio/foley/ui_focus.wav"),
	&"ui_click": preload("res://assets/audio/foley/ui_click.wav"),
	&"ui_back": preload("res://assets/audio/foley/ui_back.wav"),
	&"ui_denied": preload("res://assets/audio/foley/ui_denied.wav"),
	&"shop_vac_buy": preload("res://assets/audio/foley/shop_vac_buy.wav"),
	&"shop_upgrade": preload("res://assets/audio/foley/shop_upgrade.wav"),
	&"shop_denied": preload("res://assets/audio/foley/shop_denied.wav"),
	&"vac_start": preload("res://assets/audio/foley/vac_start.wav"),
	&"vac_idle": preload("res://assets/audio/foley/vac_idle.wav"),
	&"vac_loaded": preload("res://assets/audio/foley/vac_loaded.wav"),
	&"vac_stop": preload("res://assets/audio/foley/vac_stop.wav"),
	&"vac_paper": preload("res://assets/audio/foley/vac_paper.wav"),
	&"door_locked": preload("res://assets/audio/foley/door_locked.wav"),
	&"door_latch": preload("res://assets/audio/foley/door_latch.wav"),
	&"door_open": preload("res://assets/audio/foley/door_open.wav"),
	&"door_close": preload("res://assets/audio/foley/door_close.wav"),
	&"room_tone": preload("res://assets/audio/foley/room_tone.wav"),
}
## The quiet city side of the Lobby, and the hum behind the club bar.
const BEDS := [preload("res://assets/audio/hotel/lobby.wav"),preload("res://assets/audio/hotel/club.wav")]
const PAPER_VARIANTS := [FOLEY[&"vac_paper"],
	preload("res://assets/audio/foley/vac_paper_02.wav"),
	preload("res://assets/audio/foley/vac_paper_03.wav")]
const HAND_VARIANTS := [preload("res://assets/audio/foley/hand_paper.wav"),
	preload("res://assets/audio/foley/hand_paper_02.wav"),
	preload("res://assets/audio/foley/hand_paper_03.wav")]
const PROGRESS_FOLEY := {
	&"full": preload("res://assets/audio/foley/bag_full.wav"),
	&"unload": preload("res://assets/audio/foley/station_dock.wav"),
	&"money": preload("res://assets/audio/foley/cash_commit.wav"),
	&"relic_found": preload("res://assets/audio/foley/relic_found.wav"),
	&"fan": preload("res://assets/audio/foley/fan_blast.wav"),
}
const WORLD_VOICE_CAP := 6
const RUSTLE_INTERVAL := 0.25
const PICKUP_WINDOW := 0.25
const LOAD_RELEASE := 0.20
const MOTOR_FADE := 0.08
const DOOR_TRAVEL := 0.75
const ROOM_FADE := 1.2
# Idle ratio, loaded ratio, loaded blend and cyclic pressure frequency.
# The connected hotel and Tour select the same profile for the equipped vacuum.
const DRIVE := [
	Vector4(1.00,1.00,0.88,0.0), Vector4(1.08,1.04,0.78,0.0),
	Vector4(0.96,1.13,0.84,0.0), Vector4(0.87,1.02,0.92,2.0),
	Vector4(0.84,0.89,1.00,0.0), Vector4(1.12,1.09,0.87,0.0),
	Vector4(0.81,0.92,0.98,1.8), Vector4(0.95,0.95,0.88,0.72),
	Vector4(0.78,0.84,1.00,4.0)]
var _machine := -1
var _drive := Vector4.ONE
var _speed := 1.0
var _pressure := 0.0
var _swell := 0.0
var _swell_target := 0.0
var _alternate := 0.0
var _alt_target := 0.0
var _surge := 0.0
var _kick := 0.0
var _cycle := 0.0

# Both layers of the Tour motor yield to the pressure break in blast.wav.
# The onset is also the frame at which the iris starts expanding.
class ShockDip:
	const ATTACK := 0.056
	const HOLD_END := 0.126
	const END := 0.38
	# The Void double strike rings out past the conventional motor recovery.
	const VOID_HOLD := 0.32
	const VOID_END := 0.62
	var _hold := HOLD_END
	var _end := END
	const FLOOR_GAIN := 0.32
	var gain := 1.0
	var _from := 1.0
	var _age := END

	func trigger(long_tail := false) -> void:
		_hold = VOID_HOLD if long_tail else HOLD_END
		_end = VOID_END if long_tail else END
		_from = gain
		_age = 0.0

	func reset() -> void:
		_age = _end
		gain = 1.0

	func advance(delta: float) -> void:
		if _age >= _end:
			return
		_age = minf(_end,_age + delta)
		if _age < ATTACK:
			gain = lerpf(_from,FLOOR_GAIN,smoothstep(0.0,ATTACK,_age))
		else:
			gain = lerpf(FLOOR_GAIN,1.0,smoothstep(_hold,_end,_age))

var _dip := ShockDip.new()

var clips := {}
var _ui: AudioStreamPlayer
var _world: Array[AudioStreamPlayer] = []
var _one_shot_gains: Dictionary[AudioStreamPlayer, float] = {}
var _fan: AudioStreamPlayer
var _aurora: AudioStreamPlayer
var _piston: AudioStreamPlayer
var _fan_mix := 0.0
var _fan_fading := false
var _idle: AudioStreamPlayer
var _loaded: AudioStreamPlayer
var _ambience: Array[AudioStreamPlayer] = []
var _level := 0.75
var _clock := 0.0
var _active := false
var _held := false
var _motor_mix := 0.0
var _load_mix := 0.0
var _batches: Array[Dictionary] = []
var _pickup_count := 0
var _next_rustle := 0.0
var _paper_variant := 0
var _hand_variant := 0
## Touring halls have their own ambience player in Encore.
var hotel_tone := true
var _room := 0
var _room_mix := 0.0
var _room_level := 0.0
var _room_proximity := 1.0
var _door_close_at := -1.0
var _door_gain := 1.0
var _voice_active := false
var _voice_mix := 0.0
var machine_bank := preload("res://game/campaign/machine_bank.gd").new()
var passive_bank := preload("res://game/campaign/passive_bank.gd").new()
const PASSIVE_GAIN := 0.66

func _ready() -> void:
	_ui = _new_player(&"UI")
	for index in WORLD_VOICE_CAP:
		_world.append(_new_player(&"World"))
	_idle = _new_player(&"World", FOLEY[&"vac_idle"])
	_loaded = _new_player(&"World", FOLEY[&"vac_loaded"])
	for index in (2 if hotel_tone else 0):
		var tone := _new_player(&"Ambience", BEDS[index])
		_ambience.append(tone)
	clips = {
		"paper": synth(0.16, 620.0, 0.67, 1),
		"full": synth(0.23, 195.0, 0.12, 3),
		"money": synth(0.38, 523.25, 0.035, 4),
		"buy": Recorded.clip("foley/buy") if Recorded.clip("foley/buy") else synth(0.43, 392.0, 0.045, 5),
		"unload": synth(1.02, 103.0, 0.74, 6),
		"fan": fan_start()}

func _new_player(bus: StringName, stream: AudioStream = null) -> AudioStreamPlayer:
	var source := AudioStreamPlayer.new()
	source.bus = bus
	source.stream = stream
	source.volume_db = -80.0
	add_child(source)
	return source

func fan_start() -> AudioStreamSynchronized:
	var layers := AudioStreamSynchronized.new()
	layers.stream_count = 2
	layers.set_sync_stream(0, synth(2.78, 44.0, 0.51, 7))
	layers.set_sync_stream_volume(0, -7.0)
	layers.set_sync_stream(1, preload("res://assets/audio/night_shift/fan-mechanical.mp3"))
	layers.set_sync_stream_volume(1, -3.0)
	return layers

## Every place uses the same few clips; they are calculated once.
static var _made := {}

func synth(duration: float, pitch: float, grit: float, seed_value: int) -> AudioStreamWAV:
	if _made.has(seed_value):
		return _made[seed_value]
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var count := int(duration * wav.mix_rate)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var noise := 0.0
	for i in count:
		var t := i / float(wav.mix_rate)
		var note := pow(1.2599, floorf(t * 11.0)) if seed_value in [4, 5] else 1.0
		var phase := TAU * t * pitch * note * (0.86 + minf(0.40, t * 0.19))
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.26)
		var amplitude := minf(1.0, t * (8.0 if seed_value == 7 else 270.0)) * pow(maxf(0.0, 1.0 - t / duration), 1.2)
		var sample := lerpf(sin(phase) * 0.66 + sin(phase * 1.99) * 0.23, noise * 1.75, grit)
		pcm.encode_s16(i * 2, int(sample * amplitude * 13300))
	wav.data = pcm
	_made[seed_value] = wav
	return wav

func play_effect(id: String, gain := 1.0) -> void:
	var cue := StringName(id)
	if cue == &"paper":
		var stream: AudioStreamWAV = HAND_VARIANTS[_hand_variant]
		_hand_variant = (_hand_variant + 1) % HAND_VARIANTS.size()
		_play_world(cue, stream, 0.72 * gain, randf_range(0.93, 1.07))
	elif cue == &"fan":
		if is_instance_valid(_fan) and _fan.playing:
			return
		_fan_mix = 1.0
		_fan_fading = false
		_fan = _play_world(cue, PROGRESS_FOLEY[cue], 1.35 * clampf(gain, 0.32, 1.0))
		_update_loop_gains()
	else:
		var stream: AudioStream = PROGRESS_FOLEY.get(cue, clips.get(id))
		_play_world(cue, stream, 0.72 * gain)

func _sync_bank() -> void:
	var speech := 1.0 if _voice_active else _voice_mix
	machine_bank.sync(_active, _level, speech)
	passive_bank.mix(_level * PASSIVE_GAIN, speech)

func play_passive(id: String) -> void:
	if not _active:
		return
	if passive_bank.play(self, id, _level * PASSIVE_GAIN, 1.0 if _voice_active else _voice_mix):
		shockwave()
		cue_dispatched.emit(StringName("passive_" + id))

func stop_passives() -> void:
	passive_bank.stop()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		stop_passives()

# Only completed drives have a matching machine clip. Stock tunes and
# the first fitting of a split drive use the existing upgrade sound.
func motor_fitting(kit: RefCounted) -> void:
	if not kit.level("motor"):
		play_upgrade(mini(kit.motor_steps,4))
	elif kit.part_index("motor"):
		play_upgrade(4)
	else:
		machine_cue(&"motor",kit.level("motor"))

func machine_cue(slot: StringName, tier: int) -> void:
	if machine_bank.play(self,slot,tier,_active,_level,1.0 if _voice_active else _voice_mix):
		# Tab may already have queued a click in the receipt's first mix block.
		if slot == &"motor" and _ui.playing and _ui.stream == FOLEY[&"ui_focus"]:
			_ui.stop()
		cue_dispatched.emit(&"shop_upgrade" if slot == &"motor" else slot)

# Root, major third, fifth, octave. Reuse the single UI voice.
func play_upgrade(tier: int) -> void:
	var semitones: int = [0, 4, 7, 12][clampi(tier, 1, 4) - 1]
	_play_one_shot(_ui, &"shop_upgrade", FOLEY[&"shop_upgrade"], 0.85, pow(2.0, semitones / 12.0))

const FORGE_HITS := [preload("res://assets/audio/forge/plate_1.wav"),
	preload("res://assets/audio/forge/plate_2.wav"), preload("res://assets/audio/forge/gold_key.wav")]
const FORGE_SHUTTER := preload("res://assets/audio/forge/shutter.wav")

func play_forge(plates: int) -> void:
	_play_world(&"forge", FORGE_HITS[plates - 1], 0.85)

func play_shutter() -> void:
	_play_world(&"forge_shutter", FORGE_SHUTTER, 0.60)

const AURORA_SURGE := preload("res://assets/audio/aurora/surge.wav")
const AURORA_GAIN := 0.48
const PISTON_STRIKE := preload("res://assets/audio/void/piston_strike.wav")
const PISTON_GAIN := 0.42
var _piston_gain := PISTON_GAIN
var _piston_at := -INF

func aurora_surge() -> void:
	if _machine != 5 or not _active or _level <= 0.0001:
		return
	# The 1.2 s recharge outlasts this 475 ms A–D answer. Use a pooled
	# World slot, leaving the separate Shockwave channel uninterrupted.
	_aurora = _play_world(&"aurora_surge", AURORA_SURGE, AURORA_GAIN)
	_update_accents()

func _update_accents() -> void:
	if _aurora:
		_aurora = _mix_accent(_aurora,5,AURORA_GAIN)
	if _piston:
		_piston = _mix_accent(_piston,8,_piston_gain)

func _mix_accent(player: AudioStreamPlayer, machine: int, gain: float) -> AudioStreamPlayer:
	if not player.playing or not _active or _level <= 0.0001 or _machine != machine:
		player.stop()
		return null
	_set_gain(player,gain*lerpf(1.0,0.24,_voice_mix))
	return player

func play_ui(id: StringName) -> void:
	# Only hover yields to receipts. Back, denials and purchases stay immediate.
	if id == &"ui_focus":
		var motor: AudioStreamPlayer = machine_bank.voices.get(&"motor")
		if motor != null and motor.playing:
			return
		if _ui.playing and (_ui.stream == FOLEY[&"shop_upgrade"]
				or _ui.stream == FOLEY[&"shop_vac_buy"]):
			return
	_play_one_shot(_ui, id, FOLEY[id], 0.85, 1.0)

func play_door(id: StringName, distance: float) -> void:
	var gain := clampf(1.0 - distance / 8.0, 0.32, 1.0)
	_play_world(id, FOLEY[id], gain)
	if id == &"door_open":
		_door_close_at = _clock + DOOR_TRAVEL
		_door_gain = gain

func _play_world(id: StringName, stream: AudioStream, gain: float, pitch := 1.0) -> AudioStreamPlayer:
	var slot := 0
	for index in _world.size():
		if not _world[index].playing and not _world[index].stream_paused:
			slot = index
			break
	var source: AudioStreamPlayer = _world.pop_at(slot)
	_world.append(source)
	if _skill_voices.erase(source):
		source.stream_paused = false
	if source == _fan:
		_fan = null
	if source == _aurora:
		_aurora = null
	if source == _piston:
		_piston = null
	_play_one_shot(source, id, stream, gain, pitch)
	return source

func _play_one_shot(source: AudioStreamPlayer, id: StringName, stream: AudioStream, gain: float, pitch: float) -> void:
	source.stop()
	source.stream = stream
	source.pitch_scale = pitch
	_one_shot_gains[source] = gain
	_set_gain(source, gain)
	source.play()
	cue_dispatched.emit(id)

func set_level(value: float) -> void:
	_level = clampf(value, 0.0, 1.0)
	_sync_bank()
	if _level <= 0.0001:
		_dip.reset()
	for source in _one_shot_gains:
		_set_gain(source, _one_shot_gains[source])
	_mix_skills()
	_update_loop_gains()

func set_active(active: bool) -> void:
	if active == _active:
		return
	_active = active
	_sync_bank()
	for voice in _skill_voices:
		if voice.playing or voice.stream_paused:
			voice.stream_paused = not active
	if active:
		_start_room_tone()
	else:
		stop_passives()
		set_vacuum_intent(false)
		_update_accents()
		_door_close_at = -1.0
		_fan_fading = true

func set_room(index: int) -> void:
	if index == _room:
		return
	stop_passives()
	set_vacuum_intent(false)
	_fan_fading = true
	_room = index
	if _active:
		_start_room_tone()
	else:
		_room_mix = float(index)

func _start_room_tone() -> void:
	if _ambience.is_empty():
		return
	if not _ambience[_room].playing:
		_ambience[_room].play(float(_room) * 0.75)
	cue_dispatched.emit(&"room_tone")

func set_voice_active(active: bool) -> void:
	if _voice_active != active:
		_voice_active = active
		_sync_bank()

func set_room_tone_distance(distance: float) -> void:
	_room_proximity = clampf(1.0 - distance / 50.0, 0.70, 1.0)

func configure_tour_engine(machine: int, motor: int) -> void:
	_dip.reset()
	_swell = 0.0
	_swell_target = 0.0
	_machine = clampi(machine,0,DRIVE.size()-1)
	_update_accents()
	_drive = DRIVE[_machine]
	_speed = 1.0 + 0.035*clampi(motor,0,4)
	if not _held:
		_cycle = 0.0
		_surge = 0.0
		_kick = 0.0
		_alternate = 0.0
		_alt_target = 0.0
		_pressure = 0.0
	_update_loop_gains()

const CAST_ACCENTS := {
	"annihilator": preload("res://assets/audio/casts/annihilator.wav"),
	"solar_guillotine": preload("res://assets/audio/casts/solar_guillotine.wav"),
	"chrono_singularity": preload("res://assets/audio/casts/chrono_singularity.wav"),
	"typhoon_drones": preload("res://assets/audio/casts/typhoon_drones.wav"),
	"prism_ricochet": preload("res://assets/audio/casts/prism_ricochet.wav"),
	"phantom_express": preload("res://assets/audio/casts/phantom_express.wav"),
}
var _skill_sfx_cache := {}
var _skill_voices: Dictionary[AudioStreamPlayer, float] = {}

func play_skill_sfx(id: String, stage: int) -> void:
	if not _active or _level <= 0.0001:
		return
	var tier := clampi(stage, 1, 6)
	var key := "%s_t%d" % [id, tier]
	var accent: AudioStream = CAST_ACCENTS.get(id)
	var stream: AudioStream = _skill_sfx_cache.get(key)
	if stream == null:
		var path := "res://assets/audio/skills/%s_t%d.wav" % [id, tier]
		if ResourceLoader.exists(path):
			stream = ResourceLoader.load(path)
			if accent and stream:
				# One pooled voice per cast. Keep the original tier texture
				# underneath the paper, mechanism and impact transients.
				var layers := AudioStreamSynchronized.new()
				layers.stream_count = 2
				layers.set_sync_stream(0, accent)
				layers.set_sync_stream(1, stream)
				layers.set_sync_stream_volume(1, -24.0 if id == "chrono_singularity" else -20.0)
				stream = layers
			if stream != null:
				_skill_sfx_cache[key] = stream
	if stream != null:
		shockwave(tier >= 4)
		var gain := lerpf(0.64, 0.82, float(tier - 1) / 5.0)
		var length := accent.get_length() if accent else stream.get_length()
		var pitch := 1.0
		# The drones' pickup beat is fixed at 0.36s throughout deployment.
		if accent and id != "typhoon_drones":
			var duration := SkillRegistry.cast_duration(id, tier)
			if duration > 0.0:
				pitch = clampf(length / duration, 0.6, 1.5)
		var voice := _play_world(StringName("skill_" + key), stream, gain, pitch)
		_skill_voices[voice] = length
		_mix_skills()

# A discovery line can start in the middle of a cast. Follow the existing
# speech envelope and soften the abrupt ends of the sustained skill tones.
func _mix_skills() -> void:
	for voice in _skill_voices:
		if voice.playing:
			var left := _skill_voices[voice] - voice.get_playback_position()
			if left <= 0.0:
				voice.stop()
				continue
			var gain := _one_shot_gains[voice] * lerpf(1.0, 0.33, _voice_mix)
			_set_gain(voice, gain * smoothstep(0.0, 0.18, left))

func shockwave(long_tail := false) -> void:
	if _machine >= 0 and _active and _level > 0.0001:
		_dip.trigger(long_tail)

func set_vacuum_intent(held: bool) -> void:
	if held:
		if not _active or _held:
			return
		_held = true
		# Reverse a release envelope in place. A fresh spin-up would double
		# the idle loop and mask the first paper transient after a short gap.
		for source in _world:
			if source.playing and source.stream == FOLEY[&"vac_stop"]:
				source.stop()
		if _motor_mix > 0.0 and _idle.playing:
			return
		_play_world(&"vac_start", FOLEY[&"vac_start"], 0.48, _drive.x*_speed)
		_idle.play()
		cue_dispatched.emit(&"vac_idle")
	elif _held:
		_held = false
		_strain_until = 0.0
		_swell_target = 0.0
		_batches.clear()
		_pickup_count = 0
		_pressure = 0.0
		_kick = 0.0
		_play_world(&"vac_stop", FOLEY[&"vac_stop"], 0.46, _drive.x*_speed)

func paper_contact(kind: int, pulling := false) -> void:
	if not _active or _level<=0.0001:
		return
	_strain_until = _clock+0.24 if pulling else 0.0
	if pulling or _clock<_next_contact or not CONTACTS.has(kind):
		return
	var clip: Array = CONTACTS[kind]
	var pitch := 0.83 if kind==Finish.TIDE else 1.0
	_play_world(clip[0],clip[1],float(clip[2])*lerpf(1.0,0.44,_voice_mix),pitch)
	_next_contact = _clock+(0.40 if Finish.stuck(kind) else 0.68)

func vacuum_pickup(count: int, limit := 0, alt := false, surge := false, tide := -1.0, piston_strike := false) -> void:
	# A committed charged tap can be shorter than a motor tick. Keep its
	# attack independent of the paper rustle throttle and the Q channel.
	if piston_strike and _machine == 8 and alt and surge and count > 0 and _active and _level > 0.0001:
		# The first stroke cracks. Those that follow straight on are softer.
		_piston_gain = PISTON_GAIN * (0.72 if _clock - _piston_at < 1.2 else 1.0)
		_piston_at = _clock
		_piston = _play_world(&"piston_strike", PISTON_STRIKE, _piston_gain)
		_update_accents()
	var pressure := sqrt(clampf(float(count)/maxi(1,limit),0.0,1.0))
	if _held:
		if _machine >= 0:
			_pressure = pressure
			_alt_target = float(alt)
			# Follow the very same confirmed wave as the intake. Fade
			# through neutral on dry stretches and on the standard brush.
			_swell_target = 2.0*clampf(tide,0.0,1.0)-1.0 if _machine==7 and alt and tide>=0.0 else 0.0
			if surge:
				_kick = 1.0
		_pickup_count += count
		if not _batches.is_empty() and _batches[-1].at == _clock:
			_batches[-1].count += count
		else:
			_batches.append({"at": _clock, "count": count})
		if not _loaded.playing:
			_loaded.play()
			cue_dispatched.emit(&"vac_loaded")
	if _clock < _next_rustle:
		return
	_next_rustle = _clock + RUSTLE_INTERVAL
	var gain := minf(0.75, 0.32 + 0.08 * sqrt(count)) * lerpf(1.0, 0.50, _voice_mix)
	if _machine >= 0:
		gain = lerpf(0.32,0.75,pressure) * lerpf(1.0,0.50,_voice_mix)
	_play_world(&"vac_paper", PAPER_VARIANTS[_paper_variant], gain, randf_range(0.93, 1.07))
	_paper_variant = (_paper_variant + 1) % PAPER_VARIANTS.size()

func _process(delta: float) -> void:
	_clock += delta
	_strain = move_toward(_strain,float(_held and _clock<_strain_until),delta*13.0)
	if _door_close_at >= 0.0 and _clock >= _door_close_at:
		_door_close_at = -1.0
		_play_world(&"door_close", FOLEY[&"door_close"], _door_gain)
	var recovering := not _voice_active and _voice_mix > 0.0
	_voice_mix = move_toward(_voice_mix, float(_voice_active), delta / (0.08 if _voice_active else 0.35))
	_mix_skills()
	if machine_bank.tick(delta) or recovering:
		_sync_bank()
	if _fan != null and _fan_fading:
		_fan_mix = move_toward(_fan_mix, 0.0, delta / MOTOR_FADE)
		if _fan_mix == 0.0:
			_fan.stop()
			_fan = null
	_motor_mix = move_toward(_motor_mix, float(_held), delta / MOTOR_FADE)
	while not _batches.is_empty() and _clock - _batches[0].at >= PICKUP_WINDOW:
		_pickup_count -= int(_batches.pop_front().count)
	var load_target := minf(float(_pickup_count) / 18.0, 1.0)
	if _machine >= 0:
		_dip.advance(delta)
		load_target = _pressure if _pickup_count > 0 else 0.0
		_cycle = fposmod(_cycle + TAU*_drive.w*_speed*delta,TAU)
		_alternate = move_toward(_alternate,_alt_target if _held else 0.0,delta/0.08)
		_swell = lerpf(_swell,_swell_target if load_target>0 else 0.0,1.0-exp(-32.0*delta))
		_surge = move_toward(_surge,_kick,delta/0.045)
		_kick = move_toward(_kick,0.0,delta/0.32)
	_load_mix = move_toward(_load_mix, load_target, delta / (0.045 if load_target > _load_mix else LOAD_RELEASE))
	if not _held and _motor_mix == 0.0:
		_dip.reset()
		if _idle.playing:
			_idle.stop()
		_load_mix = 0.0
	if _pickup_count == 0 and _load_mix == 0.0 and _loaded.playing:
		_loaded.stop()
	_room_mix = move_toward(_room_mix, float(_room), delta / ROOM_FADE)
	_room_level = move_toward(_room_level, float(_active), delta / 0.18)
	for index in _ambience.size():
		if (not _active and _room_level == 0.0) or (index != _room and _room_mix == float(_room)):
			if _ambience[index].playing:
				_ambience[index].stop()
	_update_loop_gains()

func _update_loop_gains() -> void:
	_update_accents()
	var duck := lerpf(1.0, 0.45, _voice_mix)
	if _fan != null:
		# The broadband blast masks the cleaner more strongly than the vacuum.
		var fan_duck := lerpf(1.0, 0.10, _voice_mix)
		_set_gain(_fan, _one_shot_gains[_fan] * _fan_mix * fan_duck)
	var blend := _load_mix
	if _machine >= 0:
		# Reuse both loops. All pressure modulation subtracts from the
		# existing gain ceiling, including the alternating piston stroke.
		var stroke := (0.5-0.5*cos(_cycle))*_load_mix
		var drive := _speed*(0.91+0.09*_motor_mix+0.05*_alternate*_load_mix+0.11*_surge)
		drive *= 1.0 + 0.085*_swell*_load_mix
		drive *= 1.0 - 0.13*_strain
		_idle.pitch_scale = _drive.x*drive*(1.0-0.05*_load_mix)
		_loaded.pitch_scale = _drive.y*drive*(1.0-0.05*stroke)
		blend *= _drive.z * (1.0-0.19*stroke)
	_set_gain(_idle, 0.42 * _motor_mix * (1.0 - 0.45 * _load_mix) * duck * _dip.gain)
	_set_gain(_loaded, 0.63 * _motor_mix * blend * duck * _dip.gain)
	for index in _ambience.size():
		var room_weight := _room_mix if index == 1 else 1.0 - _room_mix
		_set_gain(_ambience[index], 0.80 * _room_level * room_weight * _room_proximity * duck)

func _set_gain(source: AudioStreamPlayer, gain: float) -> void:
	source.volume_db = linear_to_db(maxf(0.0001, _level * gain))

func stop_all() -> void:
	set_active(false)
	_dip.reset()
	for source: AudioStreamPlayer in get_children():
		source.stop()
	_fan = null

# Stopping a player queues work for the mixer. Give the mixer time to
# release both streams of a synchronized cast before audio teardown.
static func drain(tree: SceneTree) -> void:
	var start := Time.get_ticks_msec()
	await tree.create_timer(0.30, true, false, true).timeout
	if AudioServer.get_driver_name() == "Dummy":
		# Fixed FPS can advance faster than the mixer's wall clock.
		OS.delay_msec(maxi(0, 300 - (Time.get_ticks_msec() - start)))
		await tree.process_frame

