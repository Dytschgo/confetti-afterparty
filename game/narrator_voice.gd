extends Node

const Lines = preload("res://game/story_lines.gd")
signal line_started(id: StringName)
signal line_finished(id: StringName)
signal line_skipped(id: StringName)

const AUDIO_DIR := "res://assets/audio/narrator/"
const SCRIPT_FILES := ["res://assets/audio/voice_scripts_neon.json", "res://assets/audio/voice_scripts_muse.json"]
const MUSE_FALLBACK := [
	{"id":"nar_key_01","text":"A key emerges from the confetti. New territory awaits the weary creature."},
	{"id":"nar_key_02","text":"He grasps the small brass key. His range expands, as does his workload."},
	{"id":"nar_key_03","text":"Remarkable. A single key opens a whole new wilderness of mess."},
	{"id":"nar_clear_01","text":"The room gleams at last. The creature stands triumphant among the bin bags."},
	{"id":"nar_clear_02","text":"And so, another habitat is restored. He surveys his work with quiet pride."},
	{"id":"nar_clear_03","text":"One hundred percent clean. A rare and splendid victory for our nocturnal cleaner."},
	{"id":"nar_boost_01","text":"A boost. The creature quickens, as if startled by his own energy."},
	{"id":"nar_boost_02","text":"He seizes the boost. Watch how swiftly the tired beast becomes the hunter."},
	{"id":"nar_game_01","text":"Curious. Presented with play, the grumbling creature begins to smile."},
	{"id":"nar_game_02","text":"Extraordinary. Amid the neon and noise, the cleaner appears to be having fun."},
]
const ORDER: Array[StringName] = [
	&"hand_pickup",
	&"station_unload",
	&"buy_vacuum",
	&"vacuum_sweep",
	&"dance_aside",
]
const LINES := {
	&"hand_pickup": {
		"file": "hand_pickup.mp3",
		"text": "Here we observe the night-shift cleaner. Aim at a piece of confetti and hold left click. A promising start.",
		"direction": "[warm, quietly delighted]",
	},
	&"station_unload": {
		"file": "station_unload.mp3",
		"text": "Press E at the cleanup station to turn that bag into cash. A rare reward in this habitat.",
		"direction": "[measured, amused]",
	},
	&"buy_vacuum": {
		"file": "buy_vacuum.mp3",
		"text": "One hundred and eight dollars. A remarkable adaptation becomes possible. Press B at the station to buy the Lobby Vac.",
		"direction": "[with growing delight]",
	},
	&"vacuum_sweep": {
		"file": "vacuum_sweep.mp3",
		"text": "The Lobby Vac in its natural habitat. Hold left click and sweep wide. Oh, splendid. It may even help.",
		"direction": "[warm, dry amusement]",
	},
	&"dance_aside": {
		"file": "dance_aside.mp3",
		"text": "Behold, The After Hours. A truly magnificent mess. For those of us who needn't clean it.",
		"direction": "[quiet delight, dry humour]",
	},
}
## Campaign story beats. Separate from the five tutorial LINES: they are
## optional recordings, captioned on a timer until their MP3 is added.
const STORY := {
	&"encore_bonus": "The crowd wants an encore. Sweep up their confetti and you get a bonus.",
	&"story_minigame_win": "Observe. The cleaner has won a game. He celebrates by returning, at once, to work.",
	&"story_aurora_door": "The last ballroom is spotless. And there, a door marked Confetti Works. He looks thrilled.",
	&"story_valley_arrive": "Confetti Works. The breeding ground. Every piece he ever swept was born here.",
	&"story_valley_detonator": "He has found the detonator. Nature offers few finer sights.",
	&"boss_intro": "At last, the man who makes the mess.",
	&"boss_phase2": "From a single crease, two wings unfold.",
	&"boss_victory": "For the first time in years, the factory is quiet.",
}
const TURN_GAP := 0.35
const SKIP_GAP := 0.15
const LEVEL_SCALE := 0.86

var speaker := AudioStreamPlayer.new()
var streams := {}
var seen := {}
var active := false
var muted := false
var level := 0.75
var pending_id: StringName = &""
var current_id: StringName = &""
var delay_left := 0.0
var wait_for_cleaner := true
var preferred_first := false
var post_gap_left := 0.0
var story_id: StringName = &""
var story_left := 0.0
var EXTRA_LINES: Dictionary = {}
var _extra_history: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	speaker.bus = &"Voice"
	add_child(speaker)
	_apply_volume()
	_rng.randomize()
	_load_extra_lines()
	reload_streams()

func _load_extra_lines() -> void:
	for script_path in SCRIPT_FILES:
		var file := FileAccess.open(script_path, FileAccess.READ)
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if not parsed is Dictionary:
			continue
		for category in ["narrator_lines", "narrator_general"]:
			for entry: Variant in parsed.get(category, []):
				if entry is Dictionary and entry.has("id") and entry.has("text"):
					EXTRA_LINES[StringName(entry.id)] = str(entry.text)
	for entry: Dictionary in MUSE_FALLBACK:
		EXTRA_LINES[StringName(entry.id)] = str(entry.text)

static func caption_for(id: StringName) -> String:
	for entry: Dictionary in MUSE_FALLBACK:
		if StringName(entry.id) == id:
			return str(entry.text)
	for script_path in SCRIPT_FILES:
		var file := FileAccess.open(script_path, FileAccess.READ)
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if not parsed is Dictionary:
			continue
		for category in ["narrator_lines", "narrator_general"]:
			for entry: Variant in parsed.get(category, []):
				if entry is Dictionary and StringName(entry.get("id", "")) == id:
					return str(entry.get("text", ""))
	return ""

static func asset_path(id: StringName) -> String:
	return AUDIO_DIR + str(LINES[id].file) if LINES.has(id) else ""

static func stage_rank(id: StringName) -> int:
	return ORDER.find(id)

func reload_streams() -> void:
	streams.clear()
	for id in ORDER:
		var path := asset_path(id)
		if ResourceLoader.exists(path):
			var loaded := ResourceLoader.load(path)
			if loaded is AudioStream and loaded.get_length() > 0.0:
				streams[id] = loaded

func set_stream(id: StringName, stream: AudioStream) -> void:
	if not LINES.has(id):
		return
	if stream == null:
		streams.erase(id)
	else:
		streams[id] = stream

func has_stream(id: StringName) -> bool:
	return streams.has(id) and streams[id] != null

func has_all_recordings() -> bool:
	for id in ORDER:
		var mp3 := streams.get(id) as AudioStreamMP3
		if mp3 == null or mp3.resource_path != asset_path(id) or mp3.get_length() <= 0.0 or mp3.loop:
			return false
	return true

func set_level(value: float) -> void:
	level = clampf(value, 0.0, 2.0)
	_apply_volume()

func set_muted(enabled: bool) -> void:
	muted = enabled
	_apply_volume()
	if muted:
		if current_id != &"" and speaker.playing:
			var skipped := current_id
			speaker.stop()
			current_id = &""
			line_skipped.emit(skipped)
		cancel_pending()
		post_gap_left = 0.0

func is_muted() -> bool:
	return muted or level <= 0.0001

func _apply_volume() -> void:
	speaker.volume_db = -80.0 if is_muted() else linear_to_db(maxf(0.0001, level * LEVEL_SCALE))

func set_active(enabled: bool) -> void:
	active = enabled
	speaker.stream_paused = not active

func load_seen(ids: Array) -> void:
	seen.clear()
	for raw in ids:
		var id := StringName(str(raw))
		if LINES.has(id):
			seen[id] = true

func is_seen(id: StringName) -> bool:
	return bool(seen.get(id, false))

func mark_seen(id: StringName) -> bool:
	if not LINES.has(id) or is_seen(id):
		return false
	seen[id] = true
	return true

func mark_through(id: StringName) -> Array[StringName]:
	var added: Array[StringName] = []
	var limit := stage_rank(id)
	if limit < 0:
		return added
	for index in range(limit + 1):
		var step_id := ORDER[index]
		if mark_seen(step_id):
			added.append(step_id)
	return added

func sync_progress(ledger) -> Array[StringName]:
	var added: Array[StringName] = []
	var lobby_cleaned: int = ledger.fields[0].points.size() - ledger.fields[0].left
	var wall_owned: bool = ledger.kit != null
	var dance_visited: bool = ledger.room > 0 \
		or ledger.fields[1].left < ledger.fields[1].points.size() \
		or (not wall_owned and (ledger.relic or ledger.remote)) \
		or ledger.fan or ledger.ending
	if dance_visited:
		added.append_array(mark_through(&"dance_aside"))
	elif ledger.level("vacuum") > 0:
		added.append_array(mark_through(&"vacuum_sweep"))
	else:
		if ledger.cash > 0:
			added.append_array(mark_through(&"station_unload"))
		elif lobby_cleaned > 0 or ledger.bag_units() > 0:
			if mark_seen(&"hand_pickup"):
				added.append(&"hand_pickup")
	return added

func queue_cue(id: StringName, delay: float, wait_cleaner := true, prefer_first := false) -> bool:
	if not LINES.has(id) or is_seen(id) or muted:
		return false
	var rank := stage_rank(id)
	if pending_id != &"" and rank <= stage_rank(pending_id):
		return false
	if current_id != &"" and rank <= stage_rank(current_id):
		return false
	# A later milestone supersedes queued advice only. Let an active sentence finish.
	pending_id = id
	delay_left = maxf(0.0, delay)
	wait_for_cleaner = wait_cleaner
	preferred_first = prefer_first
	return true

func cancel_cue(id: StringName, mark_done := true) -> bool:
	var changed := false
	if pending_id == id:
		cancel_pending()
		changed = true
	if mark_done and mark_seen(id):
		changed = true
	return changed

func skip() -> bool:
	# A paused Supplies line still owns its stream even though Godot
	# reports playing=false. Retire it before considering a queued line.
	if current_id != &"" and (speaker.playing or speaker.stream_paused):
		var skipped := current_id
		speaker.stop()
		current_id = &""
		post_gap_left = SKIP_GAP
		line_skipped.emit(skipped)
		return true
	# Reactions use the story clock, separate from tutorial history. Tab
	# ends what the player is hearing, leaving any later cue in the queue.
	if story_id != &"" and (story_busy() or speaker.playing):
		var skipped := story_id
		speaker.stop()
		story_left = 0.0
		story_id = &""
		post_gap_left = SKIP_GAP
		line_skipped.emit(skipped)
		return true
	if pending_id != &"":
		var skipped := pending_id
		mark_seen(skipped)
		cancel_pending()
		line_skipped.emit(skipped)
		return true
	return false

func cancel_pending() -> void:
	pending_id = &""
	delay_left = 0.0
	wait_for_cleaner = true
	preferred_first = false

static func story_path(id: StringName) -> String:
	return AUDIO_DIR + str(id) + ".mp3"

static func story_stream(id: StringName) -> AudioStream:
	return Lines.clip(story_path(id)) if STORY.has(id) else null

## Speak or caption one story beat. The host checks that no one else is talking
## and calls story_tick while the line runs.
func play_story(id: StringName) -> bool:
	if not STORY.has(id):
		return false
	story_id = id
	var clip := story_stream(id)
	speaker.stop()
	if clip:
		story_left = clip.get_length()
		speaker.stream = clip
		_apply_volume()
		speaker.play()
		speaker.stream_paused = not active
	else:
		story_left = Lines.read_seconds(STORY[id])
	line_started.emit(id)
	return true

func _smart_pick(pool: Array, history: Array, no_repeat := 3) -> StringName:
	if pool.is_empty():
		return &""
	var recent := mini(no_repeat, maxi(0, pool.size() - 1))
	var excluded: Array = history.slice(maxi(0, history.size() - recent), history.size()) if recent > 0 else []
	var candidates: Array = pool.filter(func(id): return not excluded.has(id))
	if candidates.is_empty():
		candidates = pool.duplicate()
	var id := StringName(candidates[_rng.randi_range(0, candidates.size() - 1)])
	history.append(id)
	while history.size() > no_repeat:
		history.pop_front()
	return id

## Speak an optional, shuffled reaction without marking tutorial progress.
func play_extra_category(category: String) -> bool:
	if speaker.playing or current_id != &"" or pending_id != &"" or story_left > 0.0:
		return false
	var pool: Array[StringName] = []
	for id in EXTRA_LINES:
		var value := str(id)
		if category.begins_with("nar_room_"):
			if value == category:
				pool.append(id)
		elif value.begins_with("nar_%s_" % category):
			pool.append(id)
	if pool.is_empty():
		return false
	if not _extra_history.has(category):
		_extra_history[category] = []
	var history: Array = _extra_history[category]
	var id := _smart_pick(pool, history)
	story_id = id
	var path := AUDIO_DIR + str(id) + ".mp3"
	var clip: AudioStream = ResourceLoader.load(path) as AudioStream if ResourceLoader.exists(path) else null
	speaker.stop()
	if clip != null and clip.get_length() > 0.0:
		story_left = clip.get_length()
		speaker.stream = clip
		_apply_volume()
		speaker.play()
		speaker.stream_paused = not active
	else:
		story_left = Lines.read_seconds(str(EXTRA_LINES[id]))
	line_started.emit(id)
	return true

func story_tick(delta: float) -> void:
	if active and story_left > 0.0:
		story_left = maxf(0.0, story_left - delta)

func story_caption() -> String:
	return str(STORY.get(story_id, EXTRA_LINES.get(story_id, ""))) if story_left > 0.0 else ""

func story_busy() -> bool:
	return story_left > 0.0

func clear() -> void:
	cancel_pending()
	story_left = 0.0
	story_id = &""
	current_id = &""
	post_gap_left = 0.0
	speaker.stop()

func is_speaking() -> bool:
	return speaker.playing and not speaker.stream_paused

func is_audible() -> bool:
	return is_speaking() and not is_muted()

func current_length() -> float:
	return speaker.stream.get_length() if speaker.stream != null else 0.0

func has_priority_pending() -> bool:
	return pending_id != &"" and preferred_first and not muted and has_stream(pending_id)

func blocks_cleaner() -> bool:
	return speaker.playing or story_busy() or post_gap_left > 0.0 or has_priority_pending()

func suppresses_ambient() -> bool:
	return blocks_cleaner() or (pending_id != &"" and not muted and has_stream(pending_id))

func update(delta: float, cleaner_playing := false, cleaner_story_pending := false) -> bool:
	if not active:
		return false
	if current_id != &"" and not speaker.playing:
		var finished := current_id
		current_id = &""
		post_gap_left = TURN_GAP
		line_finished.emit(finished)
	if not speaker.playing and post_gap_left > 0.0:
		post_gap_left = maxf(0.0, post_gap_left - delta)
	if pending_id == &"" or speaker.playing or story_busy():
		return false
	if muted:
		cancel_pending()
		return false
	if cleaner_playing:
		return false
	if wait_for_cleaner and cleaner_story_pending:
		return false
	delay_left = maxf(0.0, delay_left - delta)
	if delay_left > 0.0:
		return false
	var id := pending_id
	pending_id = &""
	wait_for_cleaner = true
	preferred_first = false
	if not has_stream(id):
		return false
	mark_seen(id)
	current_id = id
	speaker.stream = streams[id]
	_apply_volume()
	speaker.play()
	line_started.emit(id)
	return true
