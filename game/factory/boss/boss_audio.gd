extends Node
## Scene-local mix. The score and dialogue have dedicated players so rapid
## shots can never steal a music or speech voice. Cues play on the World bus,
## the score on Music and commentary on Voice (Master when a bus is missing).
## The two hotel speakers retain their gains. The Proprietor uses the voice bus.

signal subtitle(speaker: String, line: String)
signal cue_dispatched(id: StringName)

const Score = preload("res://game/factory/boss/boss_score.gd")
const VoiceLines = preload("res://game/voice_lines.gd")
const MUSIC_DIR := "res://assets/audio/room_music/"
const SFX_DIR := "res://assets/audio/boss/"
const NARRATOR := "Narrator"
const CLEANER := "Cleaner"
## Caption speaker -> recorded voice folder under res://assets/audio/.
const SPEAKERS := {"Narrator": "narrator", "Cleaner": "night_shift", "Proprietor":"proprietor"}
const BANTER = preload("res://game/factory/boss/combat_dialogue.json")
var _heard := {}
var _quiet := 0.0
const SFX_BUS := &"World"
const MUSIC_BUS := &"Music"
const VOICE_BUS := &"Voice"
const LINES := {
	&"boss_intro": [["Narrator", "At last, the man who makes the mess."], ["Cleaner", "I've got a billion pieces with your name on them."]],
	&"boss_hit": [["Cleaner", "There! Right in the clockwork."], ["Narrator", "The heart of the Works is made of paper."]],
	&"boss_phase2": [["Narrator", "From a single crease, two wings unfold."], ["Cleaner", "Of course he can fly."]],
	&"boss_danger": [["Cleaner", "One more hit and I'm part of the carpet."], ["Narrator", "Even a cleaner needs a moment to breathe."]],
	&"boss_victory": [["Cleaner", "That's me clocked out."], ["Narrator", "For the first time in years, the factory is quiet."]],
}

const RATE := 22050
const VOICES := 16
const CUES := [&"telegraph", &"crane", &"whoosh", &"slam", &"shockwave", &"sweep", &"tidal",
	&"punish", &"roar", &"hurt", &"boss_hit", &"hit_confirm", &"crit", &"flask", &"dodge", &"roll", &"jump",
	&"victory", &"defeat", &"click", &"lock", &"stagger", &"burst", &"blast", &"rift", &"seal",
	&"reload_latch", &"reload_eject", &"reload_slam", &"reload_rack", &"gust", &"riposte", &"swing", &"bite", &"boot",
	&"wind_thrust", &"wind_heavy", &"wind_sweep", &"wind_claw", &"wing_unfold", &"paper_cascade",
	&"step_1", &"step_2", &"step_3", &"land", &"breath", &"master_latch", &"last_chime"]
## Cues that tell the player what is coming. Speech and gunfire stay below them.
const WARNINGS := [&"telegraph", &"shockwave", &"wind_thrust", &"wind_heavy", &"wind_sweep", &"wind_claw", &"last_chime"]
## How long everything else steps back when one of these begins.
const CLEARS := {&"telegraph": 0.2, &"wind_thrust": 0.2, &"wind_heavy": 0.2, &"wind_sweep": 0.2, &"wind_claw": 0.25,
	&"shockwave": 0.45, &"wing_unfold": 1.0, &"last_chime": 0.22}
const CLEAR_DB := 3.5
## Nick's own weapon steps back further: bursts, hits and the beats of a reload
## are what covers the first moment of a warning.
const WEAPON_CLEAR_DB := 9.0
## And the band leaves a small gap, too short to hear as a dip.
const MUSIC_CLEAR_DB := 2.5
const BATTLE_TRIM_DB := -1.0
const ENTRANCE_GAIN_DB := 1.5
const WEAPON := [&"blast", &"burst", &"rift", &"hit_confirm", &"boss_hit", &"crit", &"bite", &"swing",
	&"reload_latch", &"reload_eject", &"reload_slam", &"reload_rack", &"click"]
## A warning during held fire lifts itself over the gun as well: the shots are
## one long noise, and a dip alone would leave it buried.
const OVER_FIRE_DB := 7.0
## The ring runs out of the slam that made it. Its first moment stands out and
## what is left of the slam makes room for it.
const EDGE_DB := 3.0
const EDGE_TIME := 0.15
const SLAM_TAIL_DB := -4.0
## Small sounds that carry news. Speech covers them less.
const NEWS := [&"breath", &"seal", &"wing_unfold", &"reload_latch"]
## A 3D voice straight ahead plays this much quieter than a flat one.
const PLACED_TRIM := 2.7
const PLACED := 8

static var _cache := {}

static func clear_cache() -> void:
	_cache.clear()

var effects_volume := 1.0:
	set(value):
		effects_volume = clampf(value, 0.0, 1.0)
		_mix_effects()

var _voices: Array[AudioStreamPlayer] = []
var _cursor := 0
## His voices sit where he is. Only the direction: the scene sets the distance.
var _placed: Array[AudioStreamPlayer3D] = []
var _placed_cursor := 0
var last: Node
var _later: Array = []
var _clear_left := 0.0
var _clear_mix := 0.0
var _gun_duck_left := 0.0
## Set while the next blow may kill: nobody answers the danger line then.
var critical := false
var _pace := VoiceLines.new()
var _beat := &""
var _music: AudioStreamPlayer
var _speech: AudioStreamPlayer
## Entrance and wing reveal. The battle score waits for its first bar.
## After the narrator's last words: the Lobby's own music, he is going home.
const HOME := MUSIC_DIR + "lobby.ogg"
const HOME_FADE := 3.5
const HOME_DB := -7.0
const STINGERS := {1: SFX_DIR + "score_arena.ogg", 2: SFX_DIR + "score_phase2.ogg"}
var _stinger: AudioStreamPlayer
var _entrance := false
var _home_wait := 0.0
## 0..1 while it fades in, below 0 when it is not playing.
var _home := -1.0
var _ultra: AudioStreamPlayer
var passive_bank := preload("res://game/campaign/passive_bank.gd").new()
var _paused := false
## The storm round the arena, felt in the pauses between two attacks. With the
## morning it gives way to the valley's own air.
const BED := preload("res://assets/audio/boss/storm.wav")
const MORNING := preload("res://assets/audio/valley/air.wav")
const BED_DB := -11.0
const MORNING_DB := -4.0
const BED_FADE := 2.5
var _bed_mix := 0.0
var _bed: AudioStreamPlayer
var _ultra_cache := {}
var _music_level := 1.0
var _speech_level := 1.0
var _gains := {"Narrator": 1.0, "Cleaner": 1.0}
var _speaking := ""
var _phase := 0
var _scores := {}
var _shared_score: AudioStreamOggVorbis
var _lines: Array = []
var _caption_left := 0.0
var _duck := 0.0
var _speech_mix := 0.0
var _since_blast := INF

func _ready() -> void:
	for i in VOICES:
		_voices.append(_player("BossCue%d" % i, SFX_BUS))
	for i in PLACED:
		var spot := AudioStreamPlayer3D.new()
		spot.name = "BossPlaced%d" % i
		spot.bus = SFX_BUS if AudioServer.get_bus_index(SFX_BUS) >= 0 else &"Master"
		spot.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		spot.attenuation_filter_cutoff_hz = 20500.0
		spot.panning_strength = 0.8
		# The claw is a short, spiky sound: it needs the room above.
		spot.max_db = 16.0
		add_child(spot)
		_placed.append(spot)
	_music = _player("BossBattleMusic", MUSIC_BUS)
	_stinger = _player("BossStinger", MUSIC_BUS)
	_speech = _player("BossCommentary", VOICE_BUS)
	_ultra = _player("BossUltraSfx", SFX_BUS)
	_bed = _player("BossBed", &"Ambience")
	_bed.stream = BED
	_bed.volume_db = -80.0
	set_levels(effects_volume, _music_level, _speech_level)
	# Keep first-use synthesis out of dodge, impact and victory frames.
	if effects_volume > 0.0:
		for cue: StringName in CUES:
			stream_for(cue)

func _player(label: String, bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = label
	player.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	add_child(player)
	return player

func set_levels(effects: float, music: float, voice: float) -> void:
	effects_volume = effects
	_music_level = clampf(music, 0.0, 1.0)
	_speech_level = clampf(voice, 0.0, 1.0)
	if _music == null:
		return
	_mix_speech()
	if _speech_level <= 0.0:
		_speech.stop()
	if _music_level <= 0.0:
		_music.stop()
		_stinger.stop()
	elif _phase > 0 and not _music.playing:
		play_music(_phase)
	_mix_music()

## Per-speaker commentary gains (0..2) on top of the voice level.
func set_voice_gains(cleaner: float, narrator: float) -> void:
	_gains[CLEANER] = clampf(cleaner, 0.0, 2.0)
	_gains[NARRATOR] = clampf(narrator, 0.0, 2.0)
	if _speech != null:
		_mix_speech()

func speaker_level(speaker: String) -> float:
	return _speech_level * float(_gains.get(speaker, 1.0))

func _mix_speech() -> void:
	var level := speaker_level(_speaking) if not _speaking.is_empty() else _speech_level
	_speech.volume_db = linear_to_db(maxf(level, 0.00001))

func _mix_music() -> void:
	var trim := -6.0 if _music.stream is AudioStreamWAV else BATTLE_TRIM_DB
	if _home >= 0.0:
		trim = HOME_DB + linear_to_db(maxf(0.001, _home))
	_music.volume_db = linear_to_db(maxf(_music_level, 0.00001)) + trim - _duck - MUSIC_CLEAR_DB * _clear_mix
	_stinger.volume_db = linear_to_db(maxf(_music_level, 0.00001)) + (ENTRANCE_GAIN_DB if _entrance else 0.0) - 0.6 * _duck - MUSIC_CLEAR_DB * _clear_mix

## A single trigger can layer Curtain Call, blast, hit and crit over an Ultra.
## Ride those tails together, including sounds already playing when a line starts.
func combat_level() -> float:
	return effects_volume * db_to_linear(-1.5 * _duck)

## The same for the gun itself, which plays its own sounds: it steps back for a
## warning like every other sound of Nick's.
func weapon_level() -> float:
	return combat_level() * db_to_linear(-WEAPON_CLEAR_DB * _clear_mix)

func _ultra_gain_db() -> float:
	return linear_to_db(effects_volume) - 1.5 * _duck

func _cue_level_db(voice: Node) -> float:
	var db := linear_to_db(combat_level()) + float(voice.get_meta(&"gain", 0.0))
	if voice.get_meta(&"warning", false):
		db += 0.9 * _duck
		if voice.get_meta(&"edge", false):
			db += EDGE_DB * (1.0 - smoothstep(EDGE_TIME, EDGE_TIME + 0.05, voice.get_playback_position()))
	elif voice.get_meta(&"news", false):
		db += 0.8 * _duck
		if voice.get_meta(&"weapon", false):
			db -= WEAPON_CLEAR_DB * _clear_mix
	elif not voice.get_meta(&"hurt", false):
		db -= (WEAPON_CLEAR_DB if voice.get_meta(&"weapon", false) else CLEAR_DB) * _clear_mix
	if voice.get_meta(&"spent", false):
		db += SLAM_TAIL_DB
	if _gun_duck_left > 0.0 and voice.get_meta(&"shot", false):
		db -= 7.0 * smoothstep(0.0, 0.12, _gun_duck_left)
	if voice.get_meta(&"shot_tail", false):
		db -= 4.0 * smoothstep(0.045, 0.135, voice.get_playback_position())
	return db

func _every_voice() -> Array:
	return Array(_voices) + Array(_placed)

func _passive_level() -> float:
	# Keep the Proprietor's attack warnings above the player's own feedback.
	return effects_volume * db_to_linear(-WEAPON_CLEAR_DB * _clear_mix)

func _passive_speech() -> float:
	return 1.0 if _speech and _speech.playing and speaker_level(_speaking) > 0.0 else _speech_mix

func play_passive(id: String) -> void:
	if not _paused and passive_bank.play(self, id, _passive_level(), _passive_speech()):
		cue_dispatched.emit(StringName("passive_" + id))

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		passive_bank.stop()

func _mix_effects() -> void:
	passive_bank.mix(_passive_level(), _passive_speech())
	for v: Node in _every_voice():
		if effects_volume <= 0.0:
			v.stop()
		elif v.playing:
			v.volume_db = _cue_level_db(v)
	if _ultra != null:
		if effects_volume <= 0.0:
			_ultra.stop()
		else:
			_ultra.volume_db = _ultra_gain_db()

func set_paused(paused: bool) -> void:
	_paused = paused
	if paused:
		passive_bank.stop()
	for player: Node in _every_voice():
		player.stream_paused = paused
	_music.stream_paused = paused
	_stinger.stream_paused = paused
	_speech.stream_paused = paused
	if _ultra != null:
		_ultra.stream_paused = paused
		_bed.stream_paused = paused

func prepare_music() -> void:
	# Prepare both arrangements before combat, including offline builds.
	if _scores.is_empty():
		for number in [1, 2]:
			_scores[number] = _score_for(number)

## Announce a phase. The caller starts the battle score with play_music when
## the fight begins. False without a recording: start the score at once.
func announce(phase: int) -> bool:
	var path: String = STINGERS[phase]
	if not ResourceLoader.exists(path):
		return false
	_phase = 0
	_entrance = phase == 1
	_music.stop()
	if _music_level > 0.0:
		_stinger.stream = load(path)
		_mix_music()
		_stinger.play()
	return true

## Peace comes in quietly once the fight has rung out.
func play_ending(wait: float) -> void:
	_home_wait = wait

func _step_home(delta: float) -> void:
	if _home_wait > 0.0:
		_home_wait -= delta
		if _home_wait <= 0.0 and _music_level > 0.0 and ResourceLoader.exists(HOME):
			_home = 0.0
			_music.stream = load(HOME)
			_music.pitch_scale = 1.0
			_mix_music()
			_music.play()
	elif _home >= 0.0:
		_home = minf(1.0, _home + delta / HOME_FADE)

func play_music(phase: int) -> void:
	_phase = phase
	_home = -1.0
	_home_wait = 0.0
	if _music_level <= 0.0:
		return
	prepare_music()
	var score := _scores[phase] as AudioStream
	# If the same recording covers both phases, lift its tempo without
	# restarting it at the wing reveal.
	_music.pitch_scale = 1.06 if phase == 2 and _scores[1] == score else 1.0
	if _music.stream == score and _music.playing:
		return
	_music.stream = score
	_mix_music()
	_music.play()

func _score_for(number: int) -> AudioStream:
	for filename: String in ["boss_phase%d.ogg" % number, "boss.ogg"]:
		if filename == "boss.ogg" and _shared_score != null:
			return _shared_score
		var path := MUSIC_DIR + filename
		var ogg: AudioStreamOggVorbis
		if ResourceLoader.exists(path):
			var source := load(path) as AudioStreamOggVorbis
			if source != null:
				ogg = source.duplicate() as AudioStreamOggVorbis
		if ogg == null and FileAccess.file_exists(path):
			ogg = AudioStreamOggVorbis.load_from_file(path)
		if ogg != null and ogg.get_length() > 0.0:
			ogg.loop = true
			if filename == "boss.ogg":
				_shared_score = ogg
			return ogg
	return Score.render_loop(number)

func remark(id: String, wait := 0.0, story := false) -> void:
	if not story and (critical or _heard.has(id) or _quiet>0.0 or _speech.playing or _caption_left > 0.0):
		return
	_quiet = 13.0
	if story:
		_lines.clear()
	var line: Dictionary = BANTER.data[id]
	_heard[id] = true
	_lines.append([line.speaker,line.text,StringName(id)])
	_caption_left = maxf(_caption_left,wait)
	if _caption_left <= 0.0 and not _speech.playing:
		_next_line()

func callout(beat: StringName, wait := 0.0) -> void:
	if beat in [&"boss_hit", &"boss_danger"] and (not _pace.optional() or _speech.playing or _caption_left > 0.0):
		return
	# These can land mid-sentence. Keep the current recording and its
	# caption together, but drop any queued banter.
	if beat == &"boss_victory" and _beat == &"boss_danger":
		# He has just won: no more talk about dying.
		_speech.stop()
		_caption_left = 0.0
	if beat in [&"boss_phase2", &"boss_victory", &"boss_danger"]:
		_lines.clear()
	elif beat != &"boss_hit":
		_speech.stop()
		_lines.clear()
		_caption_left = 0.0
	for entry: Array in LINES[beat]:
		if VoiceLines.on(String(entry[0]).to_lower(), beat):
			_lines.append([entry[0], entry[1], beat])
	if wait > 0.0:
		_caption_left = maxf(_caption_left, wait)
	if _caption_left <= 0.0 and not _speech.playing:
		_next_line()

func _next_line() -> void:
	if _lines.is_empty():
		subtitle.emit("", "")
		return
	var entry: Array = _lines.pop_front()
	if critical and entry[2] == &"boss_danger" and entry[0] == NARRATOR:
		_next_line()
		return
	_beat = entry[2]
	var speaker := String(entry[0])
	var line := String(entry[1])
	var path := "res://assets/audio/%s/%s.mp3" % [SPEAKERS.get(speaker, "narrator"), entry[2]]
	var clip: AudioStreamMP3
	_speaking = speaker
	_mix_speech()
	if speaker_level(speaker) > 0.0:
		if ResourceLoader.exists(path):
			clip = load(path) as AudioStreamMP3
		if clip == null and FileAccess.file_exists(path):
			clip = AudioStreamMP3.load_from_file(path)
	if clip != null:
		if clip.loop:
			clip = clip.duplicate() as AudioStreamMP3
			clip.loop = false
		_speech.stream = clip
		_speech.play()
		_caption_left = 0.8
	else:
		_caption_left = clampf(line.length() / 16.0, 1.65, 3.5)
	_pace.observe(0.0,true)
	subtitle.emit(speaker, line)

func step(delta: float) -> void:
	_quiet = maxf(0.0,_quiet-delta)
	_pace.observe(delta,_speech.playing or _caption_left > 0.0)
	_since_blast += delta
	_gun_duck_left = maxf(0.0, _gun_duck_left - delta)
	_clear_left = maxf(0.0, _clear_left - delta)
	_clear_mix = move_toward(_clear_mix, float(_clear_left > 0.0), delta / (0.03 if _clear_left > 0.0 else 0.18))
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] -= delta
		if _later[i][0] <= 0.0:
			var due: Array = _later.pop_at(i)
			play(due[1], due[2], due[3])
	if _caption_left > 0.0:
		_caption_left = maxf(0.0, _caption_left - delta)
		if _caption_left <= 0.0:
			if _speech.playing:
				_caption_left = 0.05
			else:
				_next_line()
	var speaking := _speech.playing and speaker_level(_speaking) > 0.0
	_speech_mix = move_toward(_speech_mix, float(speaking), delta / (0.085 if speaking else 0.48))
	_duck = 5.5 * smoothstep(0.0, 1.0, _speech_mix)
	if effects_volume > 0.0:
		_mix_effects()
	_step_home(delta)
	_mix_music()
	_mix_bed(delta)

func _mix_bed(delta: float) -> void:
	var due: AudioStream = MORNING if _home >= 0.0 else BED if _phase > 0 else null
	_bed_mix = move_toward(_bed_mix, 1.0 if due != null and _bed.stream == due else 0.0, delta / BED_FADE)
	if due != null and _bed_mix <= 0.0 and _bed.stream != due:
		_bed.stream = due
	var trim := MORNING_DB if _bed.stream == MORNING else BED_DB
	_bed.volume_db = linear_to_db(maxf(effects_volume * _bed_mix, 0.00001)) + trim - _duck
	var heard := _bed_mix > 0.0 and effects_volume > 0.0
	if heard != _bed.playing:
		_bed.playing = heard

## Play a cue once the fight has run on for `wait` seconds.
func later(wait: float, cue: StringName, gain_db := 0.0, pitch := 1.0) -> void:
	_later.append([wait, cue, gain_db, pitch])

## `at`: where it happens. Leave it out for everything that is Nick's own.
func play(cue: StringName, gain_db := 0.0, pitch := 1.0, at := Vector3.INF) -> void:
	if effects_volume <= 0.0 or _voices.is_empty():
		return
	var stream := stream_for(cue)
	if stream == null:
		return
	var voice: Node
	if at.is_finite():
		voice = _placed[_free(_placed, _placed_cursor)]
		_placed_cursor = (_placed.find(voice) + 1) % PLACED
		voice.global_position = at
	else:
		voice = _voices[_free(_voices, _cursor)]
		_cursor = (_voices.find(voice) + 1) % VOICES
	last = voice
	voice.stream = stream
	# Preserve the opening crack. Rapid follow-ups join the quieter tails
	# immediately, without lowering the boss's tells or the reload beats.
	var shot := cue in [&"blast", &"burst", &"hit_confirm", &"boss_hit", &"crit", &"rift"]
	var repeat_shot := shot and _since_blast < 0.32
	if cue in [&"blast", &"burst"]:
		_since_blast = 0.0
	if repeat_shot:
		# One gun, not a stack of guns: held fire keeps his warnings audible.
		gain_db -= 6.0
	if at.is_finite():
		gain_db += PLACED_TRIM
	_clear_left = maxf(_clear_left, float(CLEARS.get(cue, 0.0)))
	# Make space in the gun and its tails for these sharp attacks.
	if cue in [&"wind_claw", &"shockwave", &"slam"]:
		_gun_duck_left = maxf(_gun_duck_left, 0.36 if cue == &"wind_claw" else 0.5)
	if cue in WARNINGS and _since_blast < 0.32:
		# Claw and ring already have a strong opening edge. A second
		# full lift here drove both through the master limiter.
		if cue not in [&"wind_claw", &"shockwave"]:
			gain_db += OVER_FIRE_DB
	if cue == &"shockwave":
		for other: Node in _every_voice():
			if other.playing and other.get_meta(&"cue", &"") == &"slam":
				other.set_meta(&"spent", true)
	voice.set_meta(&"cue", cue)
	voice.set_meta(&"spent", false)
	voice.set_meta(&"edge", cue == &"shockwave")
	voice.set_meta(&"warning", cue in WARNINGS)
	voice.set_meta(&"news", cue in NEWS)
	voice.set_meta(&"hurt", cue == &"hurt")
	voice.set_meta(&"shot", shot)
	voice.set_meta(&"weapon", cue in WEAPON)
	voice.set_meta(&"shot_tail", shot and not repeat_shot)
	voice.set_meta(&"gain", gain_db)
	voice.volume_db = _cue_level_db(voice)
	voice.pitch_scale = pitch
	voice.play()

func _free(pool: Array, from: int) -> int:
	for i in pool.size():
		var candidate := (from + i) % pool.size()
		if not pool[candidate].playing:
			return candidate
	return from

## Reads the sound of an Ultra ahead of its first cast.
func prepare_ultra(id: String) -> AudioStream:
	var path := "res://assets/audio/skills/ultra_%s.wav" % id
	if not _ultra_cache.has(id) and ResourceLoader.exists(path):
		_ultra_cache[id] = ResourceLoader.load(path)
	return _ultra_cache.get(id)

func play_ultra_sfx(id: String, effect := {}) -> void:
	if effects_volume <= 0.0 or _ultra == null:
		return
	var stream := prepare_ultra(id)
	if stream == null:
		return
	_ultra.stop()
	_ultra.stream = stream
	_ultra.volume_db = _ultra_gain_db()
	_ultra.pitch_scale = 1.0
	_ultra.play()
	if effect.get("mastered", false):
		play(&"master_latch", -4.0)
	elif int(effect.get("tier", 0)) >= 3:
		play(&"seal", -7.0, 0.80)

func stop_all() -> void:
	passive_bank.stop()
	_pace = VoiceLines.new()
	_later.clear()
	_home = -1.0
	_home_wait = 0.0
	_clear_left = 0.0
	_clear_mix = 0.0
	_gun_duck_left = 0.0
	for v: Node in _every_voice():
		v.stop()
	if _ultra != null:
		_ultra.stop()
		_bed.stop()
	_bed_mix = 0.0
	_phase = 0
	_duck = 0.0
	_speech_mix = 0.0
	_since_blast = INF
	_music.stop()
	_stinger.stop()
	_speech.stop()
	_lines.clear()
	_caption_left = 0.0
	subtitle.emit("", "")

## Fade the score and Ultra together. The killing blow and the current
## sentence can finish while victory takes over the commentary queue.
func fade_battle(progress: float) -> void:
	_phase = 0
	if progress >= 1.0:
		_music.stop()
		_stinger.stop()
		_ultra.stop()
		return
	var trim := linear_to_db(1.0 - progress)
	_music.volume_db += trim
	_ultra.volume_db += trim

static func stream_for(cue: StringName) -> AudioStreamWAV:
	if cue == &"last_chime":
		return preload("res://assets/audio/express/station_bell.wav")
	if _cache.has(cue):
		return _cache[cue] as AudioStreamWAV
	var path := SFX_DIR + String(cue) + ".wav"
	var wav: AudioStreamWAV = null
	if ResourceLoader.exists(path):
		wav = load(path) as AudioStreamWAV
	if wav == null and FileAccess.file_exists(path):
		wav = AudioStreamWAV.load_from_file(path)
	if wav != null:
		_cache[cue] = wav
		return wav
	var samples := _synth(cue)
	if samples.is_empty():
		return null
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	_cache[cue] = wav
	return wav

static func _env(t: float, attack: float, length: float) -> float:
	if t < attack:
		return t / maxf(attack, 0.0001)
	return clampf(1.0 - (t - attack) / maxf(length - attack, 0.0001), 0.0, 1.0)

static func _buffer(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	return out

static func _synth(cue: StringName) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cue)
	match cue:
		&"burst":
			return _mix(_thud(0.115, 185.0, 78.0, 0.38, rng), _noise_sweep(0.06, 0.29, 0.95, 0.25, rng))
		&"rift":
			return _mix(_thud(0.92, 148.0, 42.0, 0.72, rng), _tone_glide(0.6, 1260.0, 78.0, 0.21, [1.0, 1.51, 2.02], rng, 0.0))
		&"seal":
			return _mix(_noise_sweep(0.066, 0.44, 0.92, 0.24, rng), _tone_glide(0.125, 1260.0, 720.0, 0.26, [1.0, 2.34], rng, 0.0))
		&"master_latch":
			# A struck brass catch, followed by its spring snapping home.
			var brass := _tone_glide(0.38, 1160.0, 1140.0, 0.32, [1.0, 2.71, 4.23], rng, 0.0)
			var latch := _mix(_thud(0.085, 400.0, 92.0, 0.38, rng), _noise_sweep(0.04, 0.38, 0.94, 0.2, rng))
			return _mix(brass, _mix(latch, _delay(latch, 0.071)))
		&"telegraph":
			return _tone_glide(0.55, 660.0, 990.0, 0.32, [1.0, 2.01, 3.02], rng, 0.0)
		&"crane":
			return _mix(_flutter(0.42, 0.55, 28.0, rng), _noise_sweep(0.28, 0.32, 0.08, 0.65, rng))
		&"whoosh":
			return _noise_sweep(0.35, 0.5, 0.15, 0.6, rng)
		&"slam":
			return _mix(_thud(1.0, 112.0, 38.0, 0.86, rng), _noise_sweep(0.19, 0.48, 0.7, 0.08, rng))
		&"shockwave":
			return _noise_sweep(0.8, 0.45, 0.05, 0.2, rng)
		&"sweep":
			var a := _noise_sweep(1.1, 0.42, 0.7, 0.2, rng)
			var b := _tone_glide(1.1, 1320.0, 880.0, 0.12, [1.0, 1.5], rng, 6.0)
			return _mix(a, b)
		&"tidal":
			return _mix(_flutter(1.4, 0.45, 22.0, rng), _noise_sweep(1.4, 0.3, 0.08, 0.3, rng))
		&"boot":
			return _mix(_thud(0.34, 92.0, 36.0, 0.8, rng), _noise_sweep(0.05, 0.22, 0.5, 0.1, rng))
		&"punish":
			return _tone_glide(0.8, 880.0, 1320.0, 0.25, [1.0, 2.0, 2.99], rng, 9.0)
		&"roar":
			return _mix(_roar(1.8, rng), _flutter(1.2, 0.36, 12.0, rng))
		&"hurt":
			return _mix(_thud(0.35, 180.0, 90.0, 0.6, rng), _tone_glide(0.3, 220.0, 196.0, 0.25, [1.0, 1.06], rng, 0.0))
		&"boss_hit":
			return _tone_glide(0.09, 1250.0, 1100.0, 0.22, [1.0, 2.7], rng, 0.0)
		&"crit":
			return _tone_glide(0.12, 1568.0, 2093.0, 0.24, [1.0, 1.335, 2.0], rng, 0.0)
		&"swing":
			return _mix(_noise_sweep(0.30, 0.55, 0.06, 0.5, rng), _thud(0.24, 95.0, 48.0, 0.22, rng))
		&"bite":
			return _mix(_thud(0.42, 150.0, 44.0, 0.85, rng), _noise_sweep(0.16, 0.6, 0.9, 0.15, rng))
		&"flask":
			return _glug(0.7, rng)
		&"dodge":
			return _mix(_noise_sweep(0.28, 0.38, 0.4, 0.9, rng), _thud(0.22, 125.0, 46.0, 0.33, rng))
		&"victory":
			return _mix(_arpeggio([523.25, 659.25, 783.99, 1046.5, 1318.5], 0.16, 2.4, 0.52), _mix(_thud(0.88, 175.0, 46.0, 0.58, rng), _flutter(1.1, 0.48, 19.0, rng)))
		&"defeat":
			return _arpeggio([392.0, 311.13, 233.08], 0.38, 1.7, 0.3)
		&"click":
			return _tone_glide(0.05, 2400.0, 1800.0, 0.2, [1.0], rng, 0.0)
		&"lock":
			return _mix(_tone_glide(0.06, 1700.0, 1700.0, 0.2, [1.0], rng, 0.0), _delay(_tone_glide(0.06, 2200.0, 2200.0, 0.2, [1.0], rng, 0.0), 0.06))
		&"stagger":
			return _mix(_thud(0.7, 140.0, 60.0, 0.7, rng), _tone_glide(0.6, 520.0, 260.0, 0.18, [1.0, 2.0], rng, 0.0))
		&"gust":
			return _mix(_flutter(0.9, 0.5, 16.0, rng), _noise_sweep(0.9, 0.42, 0.12, 0.35, rng))
		&"riposte":
			var surge := _mix(_thud(1.1, 160.0, 36.0, 0.8, rng), _tone_glide(0.9, 520.0, 1560.0, 0.2, [1.0, 1.5, 2.0], rng, 0.0))
			return _mix(surge, _delay(_arpeggio([783.99, 1046.5, 1318.5, 1567.98], 0.07, 1.0, 0.32), 0.08))
	return PackedFloat32Array()

## Bell-like partials gliding between two pitches.
static func _tone_glide(seconds: float, from_hz: float, to_hz: float, amp: float, partials: Array, rng: RandomNumberGenerator, tremolo: float) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var phase := []
	for i in partials.size():
		phase.append(rng.randf() * TAU)
	var acc := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var k := t / seconds
		var hz := lerpf(from_hz, to_hz, k)
		acc += TAU * hz / RATE
		var v := 0.0
		for p in partials.size():
			v += sin(acc * float(partials[p]) + float(phase[p])) / float(p + 1)
		var trem := 1.0 if tremolo <= 0.0 else 0.75 + 0.25 * sin(t * TAU * tremolo)
		out[i] = v * amp * _env(t, 0.008, seconds) * trem
	return out

static func _noise_sweep(seconds: float, amp: float, from_cut: float, to_cut: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var low := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var cut := lerpf(from_cut, to_cut, t / seconds)
		low += (rng.randf_range(-1.0, 1.0) - low) * cut
		var swell := sin(PI * clampf(t / seconds, 0.0, 1.0))
		out[i] = low * amp * swell * 1.8
	return out

static func _flutter(seconds: float, amp: float, rate_hz: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var low := 0.0
	for i in out.size():
		var t := float(i) / RATE
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.35
		var gate := maxf(0.0, sin(t * TAU * rate_hz * (1.0 + 0.2 * sin(t * 7.0))))
		out[i] = low * gate * amp * _env(t, 0.03, seconds) * 1.6
	return out

static func _thud(seconds: float, from_hz: float, to_hz: float, amp: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var acc := 0.0
	var low := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var hz := lerpf(from_hz, to_hz, minf(1.0, t * 4.0))
		acc += TAU * hz / RATE
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.08
		var body := sin(acc) * exp(-t * 4.5)
		var crack := low * exp(-t * 14.0) * 2.0
		out[i] = (body + crack) * amp * minf(1.0, (seconds - t) * 65.0)
	return out

static func _roar(seconds: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var acc := 0.0
	var low := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var hz := 72.0 + 10.0 * sin(t * TAU * 5.5) + t * 8.0
		acc += hz / RATE
		var saw := 2.0 * (acc - floorf(acc)) - 1.0
		var fifth := sin(acc * TAU * 1.5)
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.12
		var env := _env(t, 0.25, seconds)
		out[i] = (saw * 0.45 + fifth * 0.25 + low * 0.6) * env * 0.7
	return out

static func _glug(seconds: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var pops := 5
	for p in pops:
		var start := int((0.06 + float(p) * 0.12 + rng.randf_range(-0.02, 0.02)) * RATE)
		var hz := rng.randf_range(280.0, 520.0)
		var acc := 0.0
		for j in int(0.1 * RATE):
			var idx := start + j
			if idx >= out.size():
				break
			var t := float(j) / RATE
			acc += TAU * hz * (1.0 + t * 6.0) / RATE
			out[idx] += sin(acc) * exp(-t * 30.0) * 0.45
	return out

static func _arpeggio(notes: Array, spacing: float, seconds: float, amp: float) -> PackedFloat32Array:
	var out := _buffer(seconds)
	for n in notes.size():
		var hz := float(notes[n])
		var start := int(float(n) * spacing * RATE)
		var acc := 0.0
		for j in range(start, out.size()):
			var t := float(j - start) / RATE
			acc += TAU * hz / RATE
			var v := sin(acc) + 0.4 * sin(acc * 2.0) + 0.2 * sin(acc * 3.01)
			out[j] += v * amp * exp(-t * 2.2) * minf(1.0, t * 200.0) * 0.5
	return out

static func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := a.duplicate()
	if b.size() > out.size():
		out.resize(b.size())
	for i in b.size():
		out[i] += b[i]
	return out

static func _delay(a: PackedFloat32Array, seconds: float) -> PackedFloat32Array:
	var shift := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(a.size() + shift)
	for i in a.size():
		out[i + shift] = a[i]
	return out
