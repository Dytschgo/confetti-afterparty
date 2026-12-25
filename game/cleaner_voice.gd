extends Node

const Lines = preload("res://game/story_lines.gd")
signal line_started(id: StringName)

const EVENTS := {
	&"start": preload("res://assets/audio/night_shift/start.mp3"),
	&"dance": preload("res://assets/audio/night_shift/dance.mp3"),
	&"vacuum": preload("res://assets/audio/night_shift/vacuum.mp3"),
	&"skate": preload("res://assets/audio/night_shift/skate.mp3"),
	&"remote": preload("res://assets/audio/night_shift/remote.mp3"),
	&"fan": preload("res://assets/audio/night_shift/fan.mp3"),
	&"ending": preload("res://assets/audio/night_shift/ending.mp3"),
}
const BARKS := {
	&"bark_shoes": preload("res://assets/audio/night_shift/bark_shoes.mp3"),
	&"bark_foil": preload("res://assets/audio/night_shift/bark_foil.mp3"),
	&"bark_more": preload("res://assets/audio/night_shift/bark_more.mp3"),
	&"bark_invoice": preload("res://assets/audio/night_shift/bark_invoice.mp3"),
	&"bark_glitter": preload("res://assets/audio/night_shift/bark_glitter.mp3"),
	&"bark_moving": preload("res://assets/audio/night_shift/bark_moving.mp3"),
	&"bark_confetti_tip": preload("res://assets/audio/night_shift/bark_confetti_tip.mp3"),
	&"bark_cheap_gin": preload("res://assets/audio/night_shift/bark_cheap_gin.mp3"),
	&"bark_champagne": preload("res://assets/audio/night_shift/bark_champagne.mp3"),
	&"bark_touch_up": preload("res://assets/audio/night_shift/bark_touch_up.mp3"),
	&"bark_overtime": preload("res://assets/audio/night_shift/bark_overtime.mp3"),
	&"bark_sparkle": preload("res://assets/audio/night_shift/bark_sparkle.mp3"),
}
const AUDIO_DIR := "res://assets/audio/night_shift/"
const INITIAL_QUIET_MIN := 55.0
const INITIAL_QUIET_MAX := 85.0
const BARK_QUIET_MIN := 75.0
const BARK_QUIET_MAX := 110.0
const EVENT_QUIET_PAD := 30.0
const SCRIPT_FILES := ["res://assets/audio/voice_scripts_neon.json", "res://assets/audio/voice_scripts_muse.json"]
const MUSE_FALLBACK := {
	"cleaner_general_annoyed": [
		{"id":"bark_muse_01","text":"Who glues confetti to the ceiling? Seriously, who?"},
		{"id":"bark_muse_02","text":"Five hundred guests, zero bins used. Impressive, really."},
		{"id":"bark_muse_03","text":"Oh good, glitter mixed with champagne. My favourite."},
		{"id":"bark_muse_04","text":"They rented swans. Swans. Guess who cleans after swans."},
		{"id":"bark_muse_05","text":"Another shoe with no owner. The hotel eats feet."},
		{"id":"bark_muse_06","text":"Confetti in the vents. We will find it till spring."},
		{"id":"bark_muse_07","text":"Somebody signed the wall in lipstick. Classy bunch."},
		{"id":"bark_muse_08","text":"Three a.m. and I am fishing cake out of plants."},
		{"id":"bark_muse_09","text":"Rich people throw confetti like money grows indoors."},
		{"id":"bark_muse_10","text":"If I find one more feather boa, I am keeping it."},
	],
	"cleaner_minigame_happy": [
		{"id":"mg_ocean_departures_a","text":"Okay, this ship thing is actually kind of fun!"},
		{"id":"mg_ocean_departures_b","text":"Clear skies, open water. I could do this shift."},
		{"id":"mg_ocean_freight_a","text":"Stack it neat, ship it fast. Look at me go!"},
		{"id":"mg_ocean_freight_b","text":"Who knew hauling freight beats hauling trash bags?"},
		{"id":"mg_ocean_island_a","text":"Palm trees, no confetti. Can I live here now?"},
		{"id":"mg_ocean_island_b","text":"Island shift? Yes please. Somebody bring me juice."},
		{"id":"mg_neon_drums_a","text":"Oh, drums! Finally I get to bang something back!"},
		{"id":"mg_neon_drums_b","text":"Watch it, I am basically in the band now!"},
		{"id":"mg_neon_kart_a","text":"Out of my way, I have got places to zoom!"},
		{"id":"mg_neon_kart_b","text":"Night shift taught me to dodge everything fast!"},
		{"id":"mg_neon_pinball_a","text":"Pinball on company time? Do not mind if I do!"},
		{"id":"mg_neon_pinball_b","text":"Jackpot! Okay, that little ding was deeply satisfying."},
		{"id":"mg_orbital_ice_a","text":"Ice skating with a mop? I am basically a pro!"},
		{"id":"mg_orbital_ice_b","text":"Sliding around up here beats scrubbing floors anytime!"},
		{"id":"mg_orbital_eclipse_a","text":"Chasing an eclipse. Now this is my kind of overtime!"},
		{"id":"mg_orbital_eclipse_b","text":"Lights out, stars on. Gorgeous, and no glitter anywhere!"},
		{"id":"mg_orbital_twins_a","text":"Two moons, double trouble, double the fun though!"},
		{"id":"mg_orbital_twins_b","text":"Twins, huh? Even space cannot escape a double mess!"},
	],
	"cleaner_room_cleared": [
		{"id":"clear_01","text":"Done. Not a speck left standing."},
		{"id":"clear_02","text":"One hundred percent. Somebody frame this floor."},
		{"id":"clear_03","text":"Spotless. I win, confetti loses."},
		{"id":"clear_04","text":"That is a clean room. Pay me extra anyway."},
		{"id":"clear_05","text":"Finished. That floor has never looked this respected."},
		{"id":"clear_06","text":"Swept, bagged, gone. Beautiful, beautiful silence."},
		{"id":"clear_07","text":"Next mess, please. I am on a roll tonight."},
		{"id":"clear_08","text":"Clean enough to eat off. Please do not, though."},
	],
}
const STORY := {
	&"story_winter": "Snow indoors. Only it's paper. Somebody's making this stuff.",
	&"story_ocean": "This much cargo? Somebody's shipping it in.",
	&"story_neon": "No crowd throws this much. Somebody's supplying 'em.",
	&"encore_protest": "What the hell? I just cleaned that!",
	&"story_foundry": "Furnaces. Somebody's pressing this stuff fresh.",
	&"story_orbital": "Even the planets are littered. That's some reach.",
	&"story_tidal": "Tide keeps bringing more. From where?",
	&"story_express": "A whole train of it. It's all coming from somewhere.",
	&"story_aurora": "Last ballroom. Then I'm having words with whoever makes this.",
	&"story_valley_arrive": "Confetti Works. So that's where it all comes from.",
	&"story_valley_detonate": "Four factories down. Nobody's making more.",
	&"boss_intro": "I've got a billion pieces with your name on them.",
	&"boss_phase2": "Of course he can fly.",
	&"boss_victory": "That's me clocked out.",
}

const VoiceLines = preload("res://game/voice_lines.gd")
var pace: VoiceLines
var _pending_age := 0.0

var speaker := AudioStreamPlayer.new()
var story_id: StringName = &""
var story_left := 0.0
var rng := RandomNumberGenerator.new()
var active := false
var pending_id: StringName = &""
var delay_left := 0.0
var quiet_left := 0.0
var irritation := 0.0
var last_bark := -1
var talking_ambient := false
var current_room_key := ""
var EXTENDED_BARKS: Dictionary = {}
var ROOM_BARKS: Dictionary = {}
var MINIGAME_BARKS: Dictionary = {}
var CLEAR_LINES: Array[StringName] = []
const MOMENTS := {
	&"garden_bloom": "Leave the petals. Just for a minute.",
	&"arena_encore": "I just did that bit.",
}
var CAPTIONS: Dictionary = MOMENTS.duplicate()
var _general_history: Array = []
var _clear_history: Array = []
var _room_history: Dictionary = {}
var _minigame_history: Dictionary = {}

func _ready() -> void:
	speaker.bus = &"Voice"
	add_child(speaker)
	rng.randomize()
	_load_voice_scripts()
	quiet_left = rng.randf_range(INITIAL_QUIET_MIN, INITIAL_QUIET_MAX)

func _load_voice_scripts() -> void:
	for script_path in SCRIPT_FILES:
		var file := FileAccess.open(script_path, FileAccess.READ)
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if not parsed is Dictionary:
			continue
		for entry: Variant in parsed.get("cleaner_general_annoyed", []):
			_register_entry(entry, EXTENDED_BARKS)
			_register_entry(entry, CAPTIONS)
		for room_key: String in parsed.get("cleaner_room_lines", {}):
			var pool: Array[StringName] = []
			for entry: Variant in parsed.cleaner_room_lines[room_key]:
				_register_entry(entry, CAPTIONS)
				pool.append(StringName(entry.id))
			ROOM_BARKS[room_key] = pool
		for entry: Variant in parsed.get("cleaner_minigame_happy", []):
			var id := StringName(entry.id)
			_register_entry(entry, CAPTIONS)
			var activity := str(id).trim_suffix("_a").trim_suffix("_b")
			if not MINIGAME_BARKS.has(activity):
				MINIGAME_BARKS[activity] = []
			MINIGAME_BARKS[activity].append(id)
		for entry: Variant in parsed.get("cleaner_room_cleared", []):
			_register_entry(entry, CAPTIONS)
			CLEAR_LINES.append(StringName(entry.id))
	_load_fallback_lines()

func _load_fallback_lines() -> void:
	for entry: Variant in MUSE_FALLBACK.cleaner_general_annoyed:
		_register_entry(entry, EXTENDED_BARKS)
		_register_entry(entry, CAPTIONS)
	for entry: Variant in MUSE_FALLBACK.cleaner_minigame_happy:
		var id := StringName(entry.id)
		_register_entry(entry, CAPTIONS)
		var activity := str(id).trim_suffix("_a").trim_suffix("_b")
		if not MINIGAME_BARKS.has(activity):
			MINIGAME_BARKS[activity] = []
		if not MINIGAME_BARKS[activity].has(id):
			MINIGAME_BARKS[activity].append(id)
	for entry: Variant in MUSE_FALLBACK.cleaner_room_cleared:
		_register_entry(entry, CAPTIONS)
		if not CLEAR_LINES.has(StringName(entry.id)):
			CLEAR_LINES.append(StringName(entry.id))

func _register_entry(entry: Variant, target: Dictionary) -> void:
	if entry is Dictionary and entry.has("id") and entry.has("text"):
		target[StringName(entry.id)] = str(entry.text)

static func _script_entries() -> Array:
	var entries: Array = []
	for category in MUSE_FALLBACK:
		entries.append_array(MUSE_FALLBACK[category])
	for script_path in SCRIPT_FILES:
		var file := FileAccess.open(script_path, FileAccess.READ)
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			for category in ["cleaner_general_annoyed", "cleaner_room_lines", "cleaner_minigame_happy", "cleaner_room_cleared"]:
				var data: Variant = parsed.get(category, [])
				if data is Dictionary:
					for pool in data.values():
						entries.append_array(pool)
				elif data is Array:
					entries.append_array(data)
	return entries

static func caption_for(id: StringName) -> String:
	if MOMENTS.has(id):
		return MOMENTS[id]
	for entry: Variant in _script_entries():
		if StringName(entry.get("id", "")) == id:
			return str(entry.get("text", ""))
	return ""

func set_room_key(room_key: String) -> void:
	if room_key != current_room_key and not room_key.is_empty():
		quiet_left = maxf(quiet_left, rng.randf_range(INITIAL_QUIET_MIN, INITIAL_QUIET_MAX))
	current_room_key = room_key

func set_level(level: float) -> void:
	speaker.volume_db = linear_to_db(maxf(0.0001, level * 0.86))

func set_active(enabled: bool) -> void:
	active = enabled
	speaker.stream_paused = not active

func cancel_pending() -> void:
	pending_id = &""
	delay_left = 0.0

func clear() -> void:
	cancel_pending()
	story_left = 0.0
	speaker.stop()
	talking_ambient = false

func stop_ambient() -> void:
	if talking_ambient and speaker.playing:
		speaker.stop()
	talking_ambient = false

func _guided(id: StringName) -> bool:
	return id in [&"start", &"dance", &"vacuum"] or STORY.has(id)

func drop_reaction() -> void:
	if pace and not _guided(pending_id):
		cancel_pending()

func queue_line(id: StringName, delay: float) -> void:
	# A delayed aside must never take the slot of an instruction or answer.
	if pace and not _guided(id) and (pending_id != &"" or not pace.optional() or speaker.playing):
		return
	pending_id = id
	delay_left = delay
	_pending_age = 0.0

func story_tick(delta: float) -> void:
	if active and story_left > 0.0:
		story_left = maxf(0.0, story_left - delta)

func update(delta: float, blocked := false) -> void:
	if not active:
		return
	quiet_left = maxf(0.0, quiet_left - delta)
	story_tick(delta)
	if pending_id == &"":
		return
	delay_left = maxf(0.0, delay_left - delta)
	if pace:
		_pending_age += delta
		if _guided(pending_id):
			if not pace.guidance():
				return
		elif not pace.optional() or _pending_age > 3.0:
			cancel_pending()
			return
	if delay_left <= 0.0 and not speaker.playing and story_left <= 0.0 and not blocked:
		var id := pending_id
		pending_id = &""
		if STORY.has(id):
			play_story(id)
			return
		if EVENTS.has(id):
			play_line(id, EVENTS[id], false)
			quiet_left = maxf(quiet_left, speaker.stream.get_length() + EVENT_QUIET_PAD)
			return
		_play_extended(id, false)

func _smart_pick(pool: Array, history: Array, no_repeat := 3) -> StringName:
	if pool.is_empty():
		return &""
	var recent := mini(no_repeat, maxi(0, pool.size() - 1))
	var excluded: Array = history.slice(maxi(0, history.size() - recent), history.size()) if recent > 0 else []
	var candidates: Array = pool.filter(func(id): return not excluded.has(id))
	if candidates.is_empty():
		candidates = pool.duplicate()
	var picked := StringName(candidates[rng.randi_range(0, candidates.size() - 1)])
	history.append(picked)
	while history.size() > no_repeat:
		history.pop_front()
	return picked

func _has_audio(id: StringName) -> bool:
	return BARKS.has(id) or ResourceLoader.exists(AUDIO_DIR + str(id) + ".mp3")

func on_collection(blocked := false) -> void:
	if not active or blocked or (pace and not pace.ambient()) or quiet_left > 0.0 or pending_id != &"" or speaker.playing or story_left > 0.0:
		return
	var id: StringName
	var room_pool: Array = []
	for rid in ROOM_BARKS.get(current_room_key, []):
		if _has_audio(rid):
			room_pool.append(rid)
	if not room_pool.is_empty() and rng.randf() < 0.45:
		if not _room_history.has(current_room_key):
			_room_history[current_room_key] = []
		var history: Array = _room_history[current_room_key]
		id = _smart_pick(room_pool, history)
	else:
		var general: Array = BARKS.keys()
		for eid in EXTENDED_BARKS.keys():
			if _has_audio(eid):
				general.append(eid)
		id = _smart_pick(general, _general_history)
	if irritation > 0.0:
		quiet_left = rng.randf_range(BARK_QUIET_MIN, BARK_QUIET_MAX)
	_play_extended(id, true)

func _play_extended(id: StringName, ambient: bool) -> void:
	var caption := str(CAPTIONS.get(id, EXTENDED_BARKS.get(id, "")))
	var clip: AudioStream
	if BARKS.has(id):
		clip = BARKS[id]
	else:
		var path := AUDIO_DIR + str(id) + ".mp3"
		if ResourceLoader.exists(path):
			clip = ResourceLoader.load(path) as AudioStream
	if clip != null and clip.get_length() > 0.0:
		story_id = id
		story_left = clip.get_length()
		play_line(id, clip, ambient)
		quiet_left = rng.randf_range(BARK_QUIET_MIN, BARK_QUIET_MAX) if ambient else maxf(quiet_left, story_left + EVENT_QUIET_PAD)
	else:
		speaker.stop()
		talking_ambient = ambient
		story_id = id
		story_left = Lines.read_seconds(caption)
		line_started.emit(id)
		quiet_left = rng.randf_range(BARK_QUIET_MIN, BARK_QUIET_MAX) if ambient else maxf(quiet_left, story_left + EVENT_QUIET_PAD)

func play_room_cleared() -> void:
	var id := _smart_pick(CLEAR_LINES, _clear_history)
	if id != &"":
		queue_line(id, 0.25)

func play_minigame_happy(activity_id: String) -> void:
	var key := activity_id if activity_id.begins_with("mg_") else "mg_" + activity_id
	var pool: Array = MINIGAME_BARKS.get(key, [])
	if pool.is_empty():
		var prefix := key + "_"
		for id in CAPTIONS:
			if str(id).begins_with("mg_") and str(id).begins_with(prefix):
				pool.append(id)
	if not _minigame_history.has(key):
		_minigame_history[key] = []
	var history: Array = _minigame_history[key]
	var id := _smart_pick(pool, history)
	if id != &"":
		queue_line(id, 0.2)

static func story_path(id: StringName) -> String:
	return AUDIO_DIR + str(id) + ".mp3"

static func story_stream(id: StringName) -> AudioStream:
	return Lines.clip(story_path(id)) if STORY.has(id) else null

func play_story(id: StringName) -> void:
	if not STORY.has(id):
		return
	story_id = id
	var clip := story_stream(id)
	if clip:
		story_left = clip.get_length()
		play_line(id, clip, false)
	else:
		speaker.stop()
		talking_ambient = false
		story_left = Lines.read_seconds(STORY[id])
		line_started.emit(id)
	quiet_left = maxf(quiet_left, story_left + EVENT_QUIET_PAD)

func story_caption() -> String:
	if story_left <= 0.0:
		return ""
	return str(STORY.get(story_id, CAPTIONS.get(story_id, EXTENDED_BARKS.get(story_id, ""))))

func story_busy() -> bool:
	return story_left > 0.0 or STORY.has(pending_id)

func play_line(id: StringName, stream: AudioStream, ambient: bool) -> void:
	speaker.stream = stream
	speaker.play()
	talking_ambient = ambient
	line_started.emit(id)
