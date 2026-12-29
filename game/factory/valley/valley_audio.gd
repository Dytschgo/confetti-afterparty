extends Node
## Campaign effects plus authored multi-voice cues for the detonator chain,
## sunset storm swell, and Smiling Sun awakening riser.
const Card = preload("res://ui/room_card.gd")
const Sounds = preload("res://game/sounds.gd")
const VoidSynth = preload("res://game/scale/void_synth.gd")
const CollectorAudio = preload("res://game/scale/collector_audio.gd")
const VALLEY_DIR := "res://assets/audio/valley/"
const BOSS_DIR := "res://assets/audio/boss/"
const RATE := 22050
const LOCAL_VOICES := 6
const SPEECH_TRIM_DB := 13.0

var volume := 0.75
var campaign: Sounds
var _void: VoidSynth
var _local: AudioStreamPlayer
var _local_voices: Array[AudioStreamPlayer] = []
var _local_cursor := 0
var _burst_idx := 0
var _clips: Dictionary = {}
var _suspended := false
var _speech_mix := 0.0
var _blast_attack: AudioStreamPlayer
var _speaking := false
var _collector: CollectorAudio
## Paper keeps falling between the four blasts and into the sunset.
var _rain: AudioStreamPlayer
var _rain_level := 0.0
var _rain_hold := 0.0
## The nearest workshop still running.
var _mill: AudioStreamPlayer3D
var _mill_at := Vector3.INF
var _mill_level := 0.0
## A small musical step for each lock. Pick-up lies below all of them.
const LOCK_STEPS := [0, 2, 4, 7]
const PICKUP_PITCH := 0.63
const LATCH_DELAY := 0.12
var _later: Array[Array] = [] # [seconds left, cue, pitch, trim]
## The score of the giant waking. It carries the reveal and the stare alone.
const AWAKEN := "res://assets/audio/boss/score_awaken.ogg"
const AWAKEN_DIP_DB := 2.0
var _awaken: AudioStreamPlayer
## A breeze in the woods and far water, in place of the hotel's room tone.
## Made by scripts/audio/valley_air.py.
const AIR := preload("res://assets/audio/valley/air.wav")
const AIR_DB := -2.5
var _air: AudioStreamPlayer


## Loads the recordings, a part per picture while the loading card shows.
func build() -> void:
	# Skip only on true headless dummy test runs; keep Movie Maker mixed audio live!
	if DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy" \
			and not get_tree().has_meta("record_room_mix"):
		return
	campaign = Sounds.new()
	campaign.hotel_tone = false
	await Card.beat("sounds made", true)
	add_child(campaign)
	await Card.beat("sounds", true)
	_void = VoidSynth.new()
	add_child(_void)
	_collector = CollectorAudio.new()
	add_child(_collector)
	await Card.beat("synth", true)
	for i in LOCAL_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = &"World" if AudioServer.get_bus_index("World") >= 0 else &"Master"
		add_child(p)
		_local_voices.append(p)
	_local = _local_voices[0]
	_clips.tick = _load_wav("tick.wav")
	if _clips.tick == null:
		_clips.tick = _tone(0.095, 1140, 680, 0.01)
	_clips.take = _load_wav("take.wav")
	if _clips.take == null:
		_clips.take = _tone(0.37, 430, 1210, 0.01)
	for i in 4:
		var wav := _load_wav("blast_%d.wav" % i)
		_clips["burst_%d" % i] = wav if wav != null else _tone(1.55, 121 + i * 8, 26, 0.73)
	_clips.burst = _clips["burst_0"]
	var sunset_wav := _load_wav("sunset_swell.wav")
	_clips.sunset = sunset_wav if sunset_wav != null else _tone(3.2, 68, 92, 0.08)
	var awake_wav := _load_wav("awake.wav")
	_clips.awake = awake_wav if awake_wav != null else _tone(3.65, 53, 97, 0.05)
	for i in 3:
		_clips["step_%d" % (i + 1)] = _load_wav("step_%d.wav" % (i + 1), BOSS_DIR)
	_clips.land = _load_wav("land.wav", BOSS_DIR)
	_clips.bolt = _load_wav("bolt.wav")
	_clips.latch = _load_wav("reload_latch.wav", BOSS_DIR)
	_clips.catch = _load_wav("reload_slam.wav", BOSS_DIR)
	_clips.unfurl = _load_wav("wing_unfold.wav", BOSS_DIR)
	_clips.light = _load_wav("seal.wav", BOSS_DIR)
	_clips.gate = _load_wav("lock.wav", BOSS_DIR)
	await Card.beat("clips", true)
	_rain = AudioStreamPlayer.new()
	_rain.bus = _local.bus
	_rain.stream = _looped(_load_wav("paper_rain.wav"))
	add_child(_rain)
	_mill = AudioStreamPlayer3D.new()
	_mill.bus = _local.bus
	_mill.stream = _looped(_load_wav("mill_loop.wav"))
	_mill.unit_size = 9.0
	_mill.max_distance = 60.0
	_mill.max_db = 0.0
	add_child(_mill)
	_air = AudioStreamPlayer.new()
	_air.bus = &"Ambience"
	_air.stream = AIR
	add_child(_air)
	_air.play()
	set_volume(volume)
	campaign.set_active(true)


func _looped(wav: AudioStreamWAV) -> AudioStreamWAV:
	if wav == null:
		return null
	var clip := wav.duplicate() as AudioStreamWAV
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	clip.loop_begin = 0
	clip.loop_end = roundi(clip.get_length() * clip.mix_rate)
	return clip


func _load_wav(filename: String, folder := VALLEY_DIR) -> AudioStreamWAV:
	var path := folder + filename
	var wav: AudioStreamWAV = null
	if ResourceLoader.exists(path):
		wav = load(path) as AudioStreamWAV
	if wav == null and FileAccess.file_exists(path):
		wav = AudioStreamWAV.load_from_file(path)
	return wav


func _tone(seconds: float, start: float, end: float, noise: float) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	var samples := roundi(seconds * RATE)
	var bytes := PackedByteArray()
	bytes.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var phase := 0.0
	for i in samples:
		var t := float(i) / samples
		phase += TAU * lerpf(start, end, t) / RATE
		var wave := 0.7 * sin(phase) + 0.2 * sin(phase * 3) + 0.1 * sin(phase * 5)
		wave = lerpf(wave, rng.randf_range(-1, 1), noise)
		var envelope := minf(1, t * 85) * pow(1 - t, 1.65)
		bytes.encode_s16(i * 2, roundi(wave * envelope * 15700))
	clip.data = bytes
	return clip


func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	if campaign:
		campaign.set_level(volume)
		_void.set_level(volume)
		_collector.set_level(volume)
	_sync_local_volume()


func set_voice_active(speaking: bool, delta: float) -> void:
	_speaking = speaking
	if campaign:
		campaign.set_voice_active(speaking)
	# The blast tails overlap one another and the swell starts between lines.
	# Ride the active voices too, so a new line stays clear over an existing cue.
	var mix := move_toward(_speech_mix, float(speaking), delta / (0.07 if speaking else 0.40))
	if mix != _speech_mix or _blast_attack != null:
		_speech_mix = mix
		_sync_local_volume()


## False when there is no such recording: then the old swells play instead.
func awaken() -> bool:
	if _local == null or not ResourceLoader.exists(AWAKEN):
		return false
	if _awaken == null:
		_awaken = AudioStreamPlayer.new()
		_awaken.bus = _local.bus
		_awaken.stream = load(AWAKEN)
		add_child(_awaken)
	_sync_local_volume()
	if volume > 0.001:
		_awaken.play()
	return true


func _local_db() -> float:
	return linear_to_db(maxf(0.0001, volume)) - SPEECH_TRIM_DB * _speech_mix


func _sync_local_volume() -> void:
	if _air != null:
		_air.volume_db = linear_to_db(maxf(0.0001, volume)) + AIR_DB - 8.0 * _speech_mix
	var db := _local_db()
	if _awaken != null:
		_awaken.volume_db = linear_to_db(maxf(0.0001, volume)) - AWAKEN_DIP_DB * _speech_mix
		if volume <= 0.001:
			_awaken.stop()
	for p in _local_voices:
		p.volume_db = db + float(p.get_meta(&"trim", 0.0)) + _lock_lift(p.stream)
		if volume <= 0.001:
			p.stop()
	# Blasts are 1.08 s apart. Only the newest voice gets a short attack
	# through the duck, then its tail rejoins the other voices at -13 dB.
	if _blast_attack != null:
		var age := _blast_attack.get_playback_position()
		if not _blast_attack.playing or age >= 0.22:
			_blast_attack = null
		else:
			_blast_attack.volume_db = db + 10.0 * _speech_mix * (1.0 - smoothstep(0.08, 0.22, age))


func configure_engine(machine: int, motor: int) -> void:
	if campaign:
		campaign.configure_tour_engine(machine, motor)
		_void.equip(machine == 8 and motor >= 3, volume)


# A core tap or its latch must still tell the player they hit the mark.
func _lock_lift(stream: AudioStream) -> float:
	if stream and (stream in [_clips.get("take"), _clips.get("bolt"), _clips.get("latch")]):
		return 6.0 * _speech_mix
	return 0.0


func _play_local(stream: AudioStream, pitch := 1.0, blast := false, trim := 0.0) -> void:
	if _local_voices.is_empty() or stream == null or volume <= 0.001:
		return
	var slot := _local_cursor
	for i in _local_voices.size():
		var cand := (_local_cursor + i) % _local_voices.size()
		if not _local_voices[cand].playing:
			slot = cand
			break
	_local_cursor = (slot + 1) % _local_voices.size()
	var p := _local_voices[slot]
	if blast or p == _blast_attack:
		_blast_attack = p if blast else null
	p.stream = stream
	p.pitch_scale = pitch
	p.set_meta(&"trim", trim)
	p.volume_db = _local_db() + trim + _lock_lift(stream) + (10.0 * _speech_mix if blast else 0.0)
	p.play()


func _process(delta: float) -> void:
	if _rain == null or _suspended:
		return
	for item: Array in _later.duplicate():
		item[0] -= delta
		if item[0] <= 0.0:
			_later.erase(item)
			if item[1] == "forge":
				campaign.play_forge(int(item[2]))
			else:
				cue(item[1], item[2], item[3])
	_rain_hold = maxf(0.0, _rain_hold - delta)
	_rain_level = move_toward(_rain_level, 1.0 if _rain_hold > 0.0 else 0.0, delta / (0.25 if _rain_hold > 0.0 else 2.4))
	_run(_rain, _rain_level * db_to_linear(-3.0 - 5.0 * _speech_mix))
	# Fade out, move to the next workshop, fade back in.
	var here := _mill_at.is_finite() and _mill.global_position.is_equal_approx(_mill_at)
	_mill_level = move_toward(_mill_level, float(here), delta / 0.6)
	if not here and _mill_level == 0.0 and _mill_at.is_finite():
		_mill.global_position = _mill_at
	_run(_mill, _mill_level * db_to_linear(-6.0 - 6.0 * _speech_mix))


func _run(player: Node, gain: float) -> void:
	var on: bool = gain * volume > 0.001 and player.stream != null
	player.volume_db = linear_to_db(maxf(0.0001, gain * volume))
	if on and not player.playing:
		player.play()
	elif not on and player.playing:
		player.stop()


## Each blast shakes more paper loose.
func paper_rain(seconds: float) -> void:
	_rain_hold = maxf(_rain_hold, seconds)


func mill_near(at: Vector3, effort := 1.0) -> void:
	_mill_at = at
	if _mill:
		_mill.pitch_scale = move_toward(_mill.pitch_scale, clampf(0.8 + 0.2 * effort, 0.8, 1.35), 0.02)


func collector(dt: float, speed: float, throttle: float, working: bool) -> void:
	if not campaign or _suspended:
		return
	var braking := absf(speed) > 0.05 and throttle * speed <= 0.0
	_collector.tick(dt, speed * CollectorAudio.Ride.TOP_SPEED, throttle, braking, working, _speaking, false)


func collector_load(count: int, limit: int) -> void:
	if campaign and not _suspended:
		_collector.collect(count, limit)


func collector_stop() -> void:
	if campaign:
		_collector.pause()


static func lock_pitch(done: int, tap: int) -> float:
	return pow(2.0, (LOCK_STEPS[clampi(done, 0, 3)] + 2 * tap) / 12.0)


func pick_up() -> void:
	cue("take", PICKUP_PITCH)


## Good tap 0, 1 or 2 on a core, with `done` workshops armed before it.
## The second and third play the same recording, so they are 3 dB down.
func lock_tap(done: int, tap: int) -> void:
	cue("take", lock_pitch(done, tap), -1.0 if tap == 0 else -4.0)
	# The workshop bolt gives the lowest lock an edge behind its chime.
	if done == 0:
		cue("bolt", 1.0 + 0.04 * tap, -5.0 if tap == 0 else -8.0)
	else:
		cue("catch", 0.78 + 0.05 * done, -9.0 if tap == 0 else -12.0)


## The third good tap closes the charge. Every workshop closes a step higher
## and with more brass; the last one shuts the whole gate.
func armed(count: int) -> void:
	_later.append([LATCH_DELAY, "latch", 0.8 * lock_pitch(count - 1, 0), -2.0])
	_later.append([LATCH_DELAY + 0.03, "catch", 0.62 + 0.04 * count, -7.0])
	_later.append([LATCH_DELAY, "forge", mini(count, 3) if count < 4 else 3, 0.0])
	if count >= 4:
		_later.append([LATCH_DELAY + 0.11, "gate", 0.62, -5.0])
		_later.append([LATCH_DELAY + 0.42, "forge", 1, 0.0])


## Outside again: the flags unfurl and the citadel lights a lock.
func settled(count: int) -> void:
	_later.append([0.9, "unfurl", 0.9, -2.0])
	_later.append([1.7, "light", lock_pitch(count - 1, 0), 2.0])


func cue(key: String, pitch := 1.0, trim := 0.0) -> void:
	if not campaign:
		return
	if key == "burst":
		var k := "burst_%d" % (_burst_idx % 4)
		_burst_idx += 1
		_play_local(_clips.get(k, _clips.get("burst")), 1.0, true)
	elif _clips.has(key):
		_play_local(_clips[key], pitch, key.begins_with("burst_"), trim)
	elif key in ["paper", "full", "unload", "money"]:
		campaign.play_effect(key)
	elif key in ["ui_click", "ui_focus", "shop_denied", "shop_vac_buy"]:
		play_ui(StringName(key))


func play_ui(key: StringName) -> void:
	if campaign:
		campaign.play_ui(key)


func purchase(id: String, tier: int, fitted_vacuum: bool, kit: RefCounted = null) -> void:
	if not campaign:
		return
	if fitted_vacuum:
		campaign.play_ui(&"shop_vac_buy")
	elif id == "motor" and kit:
		campaign.motor_fitting(kit)
	elif id == "motor":
		campaign.machine_cue(&"motor", tier)
	else:
		campaign.play_upgrade(tier)


func ability(id: String, tier: int, sunfire := false) -> void:
	if not campaign:
		return
	if id == "shock":
		campaign.shockwave(_void.enabled or tier == 4)
		_void.blast(tier, sunfire)
	else:
		campaign.machine_cue(StringName(id), mini(tier, 4))


func vacuum(active: bool, loaded: bool, dt: float, count := 1, limit := 1,
		surge := false, alt := false, piston := false) -> void:
	if not campaign or _suspended:
		return
	campaign.set_vacuum_intent(active)
	if loaded:
		campaign.vacuum_pickup(count, limit, alt, surge, -1.0, piston)
		_void.collect(count, limit)
	_void.tick(dt, active, _speaking, _speaking)


func suspend(value: bool) -> void:
	if _suspended == value:
		return
	_suspended = value
	if not campaign:
		return
	campaign.set_active(not value)
	if value:
		_void.pause()
		_collector.pause()
	_rain.stream_paused = value
	_mill.stream_paused = value
	_air.stream_paused = value
	if _awaken != null:
		_awaken.stream_paused = value
	for p in _local_voices:
		p.stream_paused = value
