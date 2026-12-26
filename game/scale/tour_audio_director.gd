extends RefCounted
## Coordinates venue introductions, gallery dialogue, campaign beats and ducking.
## Players stay on their original scene or journey so travel preserves playback.

const Tour = preload("res://game/scale/tour.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Voices = preload("res://game/campaign/gallery_voice.gd")
const Music = preload("res://game/room_music.gd")
const Cleaner = preload("res://game/cleaner_voice.gd")
const VenueIdentity = preload("res://game/campaign/venue_identity.gd")
const Sounds = preload("res://game/sounds.gd")
const Organ = preload("res://game/scale/organ_surprise.gd")
const GalleryFoley = preload("res://game/scale/gallery_foley.gd")
const VoiceLines = preload("res://game/voice_lines.gd")
const Subtitles = preload("res://ui/shift_subtitles.gd")

var journey: Journey
var voices: Voices
var void_synth := preload("res://game/scale/void_synth.gd").new()
var collector_audio := preload("res://game/scale/collector_audio.gd").new()
var sound := Sounds.new()
var encore := preload("res://game/scale/encore.gd").new()
var score_fx := preload("res://game/scale/sweep_sound.gd").new()
var arena_chime := preload("res://game/scale/arena_chime.gd").new()
var music := Music.new()
var cleaner := Cleaner.new()
var intro_dirty := false
var _intro_waiting := false
var commentator := AudioStreamPlayer.new()
## Campaign story beats. Nick's use the cleaner, David's use this narrator.
const Narration = preload("res://game/narrator_voice.gd")
const ARRIVAL_LINES := {1:&"story_winter", 2:&"story_ocean", 3:&"story_neon", 4:&"story_orbital",
	5:&"story_aurora", 6:&"story_foundry", 7:&"story_tidal", 8:&"story_express"}
var story := Narration.new()
var _arrival_line: StringName = &""
var _encore_lap := -1
var _encore_reply := false
var pace := VoiceLines.new()
var _games_seen := 0
var _clear_line_played := false
var _reaction := ""
var _heard := {}

func setup(host: Node, session: Journey, settings: Dictionary, on_line: Callable) -> void:
	journey = session
	var volume := float(settings.get("volume", 0.75))
	sound.hotel_tone = false
	host.add_child(sound)
	host.add_child(void_synth)
	host.add_child(collector_audio)
	host.add_child(encore)
	host.add_child(score_fx)
	host.add_child(arena_chime)
	collector_audio.set_level(volume)
	if journey:
		music = journey.audio.score(host, music)
	else:
		host.add_child(music)
	host.add_child(cleaner)
	cleaner.set_level(volume * float(settings.get("cleaner_gain", 1.2)))
	host.add_child(story)
	story.set_level(volume * float(settings.get("narrator_gain", 1.5)))
	cleaner.line_started.connect(on_line)
	story.line_started.connect(on_line)
	commentator.bus = &"Voice"
	host.add_child(commentator)
	commentator.volume_db = linear_to_db(maxf(0.0001, volume * float(settings.get("narrator_gain", 1.5)) * 0.86))
	sound.set_level(volume)
	music.set_level(volume)

func attach_gallery(host: Node, settings: Dictionary) -> void:
	voices = journey.audio.attach(host, settings, true)

func configure_hall(room: Node3D, stage: int, volume: float, low: bool, discovered: bool) -> void:
	music.share = 1.0
	encore.load_hall(room, stage, volume, low)
	score_fx.configure(stage, volume)
	arena_chime.configure(volume, discovered)

func enter_room(tour: Tour, games: int, express_playtest: bool) -> void:
	music.set_room(tour.stage + 2)
	cleaner.clear()
	cleaner.set_room_key(str(VenueIdentity.HALLS[tour.stage]))
	story.clear()
	if voices:
		if voices.pace:
			pace = voices.pace
		else:
			voices.pace = pace
	cleaner.pace = pace
	_games_seen = games
	_encore_reply = false
	_reaction = ""
	var already_clean := tour.removed == tour.total()
	_clear_line_played = already_clean
	_arrival_line = &""
	if not already_clean and _story_on() and ARRIVAL_LINES.has(tour.stage) \
			and not journey.hotel.narrator_seen.has(str(ARRIVAL_LINES[tour.stage])):
		_arrival_line = ARRIVAL_LINES[tour.stage]
	cleaner.irritation = float(tour.stage) / Tour.LAST
	commentator.stop()
	intro_dirty = false
	_intro_waiting = false
	if not express_playtest and not tour.introduction_started and tour.removed == 0 and commentator.volume_db > -79.9:
		_intro_waiting = (voices != null and voices.has_work()) or not pace.guidance()
		if not _intro_waiting:
			start_introduction(tour)

func start_introduction(tour: Tour) -> void:
	_intro_waiting = false
	commentator.stream = load("res://assets/audio/narrator/tour_%d.mp3" % tour.stage)
	commentator.play()
	pace.observe(0.0,true)
	tour.introduction_started = true
	intro_dirty = true

func _story_on() -> bool:
	return journey != null and journey.collection

func on_story_line(id: StringName) -> void:
	if id == &"encore_protest":
		_encore_reply = true
	elif not str(id).begins_with("story_"):
		return
	# Each beat plays once per campaign and is saved with the next checkpoint.
	if _story_on() and journey.hotel.mark_narrator_seen(id):
		intro_dirty = true

# Consume each change once, even when it falls inside a quiet interval.
# A minigame win gets one reaction. Never stack the two speakers.
func _advance_story(delta: float, tour: Tour, games: int, cleared: bool, volume: float) -> void:
	story.story_tick(delta)
	var won := games & ~_games_seen
	_games_seen |= games
	var clear := cleared and not _clear_line_played
	_clear_line_played = _clear_line_played or clear
	var reaction := _reaction
	_reaction = ""
	if cleared:
		_arrival_line = &""
	if _intro_waiting or _busy() or cleaner.pending_id != &"" or (voices and voices.has_work()):
		return
	if _arrival_line != &"":
		if pace.guidance():
			cleaner.queue_line(_arrival_line,0.0)
			_arrival_line = &""
		return
	if not (pace.guidance() if _encore_reply else pace.optional()):
		return
	if journey and journey.hotel:
		story.set_level(volume * float(journey.hotel.settings.get("narrator_gain", 1.5)))
	if _encore_reply:
		_encore_reply = false
		story.play_story(&"encore_bonus")
		pace.hold_guidance = true
	elif clear:
		if _story_on() and tour.stage == 5 and journey.can_enter_factory() and not journey.hotel.narrator_seen.has("story_aurora_door"):
			story.play_story(&"story_aurora_door")
		else:
			cleaner.play_room_cleared()
	elif won:
		if _story_on() and not journey.hotel.narrator_seen.has("story_minigame_win"):
			story.play_story(&"story_minigame_win")
		else:
			for bit in 32:
				if won & (1 << bit):
					var activity := _minigame_for(tour.stage, bit % 3)
					if not activity.is_empty():
						cleaner.play_minigame_happy(activity)
					break
	elif not reaction.is_empty():
		story.play_extra_category(reaction)

func _busy() -> bool:
	return speaking() or story.story_busy() or cleaner.story_left > 0.0

func _minigame_for(stage: int, index: int) -> String:
	var activities := {
		2:["ocean_departures", "ocean_freight", "ocean_island"],
		3:["neon_drums", "neon_kart", "neon_pinball"],
		4:["orbital_ice", "orbital_eclipse", "orbital_twins"],
		6:["foundry_glassworks", "foundry_sunpress", "foundry_crane"],
		7:["tidal_whale", "tidal_pearl", "tidal_wreck"],
		8:["express_junction", "express_velvet", "express_summit"],
	}
	var pool: Array = activities.get(stage, [])
	return str(pool[index]) if index >= 0 and index < pool.size() else ""

func on_first_encore(tour: Tour) -> void:
	if tour.stage != 3 or _encore_lap == tour.laps:
		return
	if _story_on() and journey.hotel.narrator_seen.has("encore_protest"):
		return
	_encore_lap = tour.laps
	_arrival_line = &""
	cleaner.queue_line(&"encore_protest",0.6)

func on_hall_event(id: StringName) -> void:
	if pace.optional() and cleaner.active and not _busy() and cleaner.pending_id == &"" and not (voices and voices.has_work()):
		cleaner.queue_line(id,0.6)

func on_key_found() -> void:
	_queue_extra("key")

func on_boost_picked() -> void:
	_queue_extra("boost")

func on_upgrade_bought() -> void:
	_queue_extra("upgrade")

func _queue_extra(category: String) -> void:
	if VoiceLines.turn("narrator", category, _heard) and pace.optional() and cleaner.active:
		_reaction = category

# The shared subtitle lane only knows recorded lines. Story beats may still be
# waiting for their recording, so they are captioned from their own text.
func caption_voices(subtitles: Subtitles, playing: bool) -> void:
	var enabled: bool = playing and journey.hotel.settings.get("subtitles", true)
	var who := "Narrator"
	var words := story.story_caption()
	if words.is_empty():
		who = "Cleaner"
		words = cleaner.story_caption()
	if enabled and not words.is_empty():
		subtitles._show_line(who, words)
	else:
		subtitles.update_voices(enabled, cleaner, commentator, voices)

func _advance_voices(delta: float) -> void:
	# Key, boost and story lines have a separate player from the introduction.
	# Wait for both the clip and its caption before starting a portrait line.
	var occupied := commentator.playing or story.speaker.playing or story.story_busy()
	# Start a fresh pair even if a stray remark was already playing at the shot.
	if cleaner.pending_id == &"encore_protest" and pace.silent < VoiceLines.PAIR_BREAK:
		occupied = true
	if voices:
		voices.update(delta, occupied or cleaner.speaker.playing or cleaner.story_left > 0.0 or cleaner.pending_id != &"")
	cleaner.update(delta, occupied or (voices != null and voices.blocks_voice()))

func tick(delta: float, tour: Tour, games: int, cleared: bool, volume: float, organ: Organ, eye: Camera3D) -> bool:
	pace.observe(delta,_busy())
	if _intro_waiting and pace.guidance() and (voices == null or not voices.has_work()) and not cleaner.speaker.playing and cleaner.story_left <= 0.0:
		start_introduction(tour)
	_advance_voices(delta)
	_advance_story(delta, tour, games, cleared, volume)
	pace.observe(0.0,_busy())
	var dialogue := speaking()
	if organ:
		organ.tick(delta, eye, volume, dialogue)
	music.set_ducked(dialogue)
	encore.tick(delta, dialogue)
	score_fx.tick(delta, dialogue)
	arena_chime.tick(delta, dialogue)
	sound.set_voice_active(dialogue)
	return dialogue

func entry_playing() -> bool:
	return journey != null and commentator.playing and not commentator.stream_paused and commentator.volume_db > -79.9

func speaking() -> bool:
	return commentator.playing or cleaner.speaker.playing or story.speaker.playing \
			or (voices != null and voices.is_speaking())

func collect_effects(count: int, limit: int, mounted: bool, burst: bool, intake_active: bool) -> void:
	if mounted:
		if not burst:
			collector_audio.collect(count, limit)
	elif intake_active:
		void_synth.collect(count, limit)

func on_collection(tour: Tour, burst: bool, perfect: bool) -> void:
	cleaner.irritation = clampf((float(tour.stage) + float(tour.removed) / maxi(1, tour.quota())) / Tour.LAST, 0, 1)
	# _advance_story handles the same clear for vacuum, skill and drone pickups.
	cleaner.on_collection(not _reaction.is_empty() or speaking() or story.story_busy() or burst or perfect or (voices != null and voices.has_work()))

func pause_tools() -> void:
	sound.set_vacuum_intent(false)
	void_synth.pause()
	collector_audio.pause()

## Inside the moving train: its wheels in place of the platform, softer music.
func board(inside: bool) -> void:
	encore.board(inside)
	music.share = 0.72 if inside else 1.0

func leave_hall() -> void:
	_arrival_line = &""
	commentator.stop()

func skip_narration() -> void:
	commentator.stop()
	story.clear()

# Finish a line over a report, shop or game without scheduling the next
# speaker or advancing the field. Caption clocks follow the same audio.
func finish_line(delta: float, subtitles: Subtitles, show_captions: bool) -> void:
	story.story_tick(delta)
	cleaner.story_tick(delta)
	if cleaner.active:
		pace.observe(delta,_busy())
	if show_captions:
		caption_voices(subtitles, true)
		music.set_ducked(speaking())
		sound.set_voice_active(speaking())

func pause(allow_speech: bool, report: bool, gallery_foley: GalleryFoley, organ: Organ) -> void:
	_reaction = ""
	cleaner.drop_reaction()
	if gallery_foley:
		gallery_foley.stop()
	if organ:
		organ.pause()
	encore.pause()
	score_fx.pause()
	arena_chime.stop()
	void_synth.pause()
	collector_audio.pause()
	sound.set_active(false)
	var finish := allow_speech or report
	cleaner.set_active(finish)
	story.set_active(finish)
	commentator.stream_paused = not finish
	if report:
		music.set_ducked(speaking())
	music.set_active(report)

func resume() -> void:
	if voices:
		voices.set_active(true)
	sound.set_active(true)
	cleaner.set_active(true)
	story.set_active(true)
	commentator.stream_paused = false
	music.set_active(true)
