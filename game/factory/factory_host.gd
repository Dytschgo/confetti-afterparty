extends Node3D
## Coordinates the post-Aurora finale: Confetti Works valley -> Smiling Sun blackout
## -> The Proprietor Souls-like boss fight with Curtain Call -> Lobby return.
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const Card = preload("res://ui/room_card.gd")
const Controls = preload("res://game/controls.gd")
const Boss = preload("res://game/factory/boss/boss_scene.tscn")
const BossAudio = preload("res://game/factory/boss/boss_audio.gd")
const BossUltras = preload("res://game/factory/boss/boss_ultra_manager.gd")
const CleanerRig = preload("res://game/factory/boss/cleaner_rig.gd")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const Music = preload("res://game/room_music.gd")
const Cleaner = preload("res://game/cleaner_voice.gd")
const Narration = preload("res://game/narrator_voice.gd")
const VoiceLines = preload("res://game/voice_lines.gd")
const Subtitles = preload("res://ui/shift_subtitles.gd")
const Options = preload("res://game/options.gd")
const Sounds = preload("res://game/sounds.gd")

var _mode := "valley"
## The hotel's own settings when a campaign is open, so a change made here is
## still there in the next room.
var _settings: Dictionary = {}
var _settings_dirty := false
var _low := false
var _reduced := false
var _volume := 0.75
var _sensitivity := 1.0
var _confetti := 0
var _save_dir := ""
var _campaign_return := false
var _campaign_journey: Journey
var _campaign_jets := false
var _valley_save_failed := false
var _victory_save_failed := false
var _active: Node3D
var _staged_boss: Node3D
var _avatar_requested := false
var _avatar: PackedScene
var _warm_cue := -1
var _switching := false

# The valley's score and story voices. The boss scene mixes its own.
var _cleaner_gain := 1.2
var _narrator_gain := 1.5
var _subtitles := true
var _music: Music
var _nick: Cleaner
var _david: Narration
var _captions: Subtitles
var _story_nodes: Array[Node] = []
var _beats: Array = [] # [speaker, line id], spoken one at a time.
var _beat_wait := 0.0
var _told_detonator := false
var _told_aftermath := false


func _ready() -> void:
	Card.hold(self)
	# Campaign scenes disable auto_accept_quit; re-enable so window X / Alt+F4 always works here.
	get_tree().auto_accept_quit = not Card.busy()
	var cfg: Dictionary = get_tree().get_meta("factory_launch", {})
	if get_tree().has_meta("factory_launch"):
		get_tree().remove_meta("factory_launch")
	_mode = str(cfg.get("mode", "valley"))
	_low = bool(cfg.get("low", false))
	_reduced = bool(cfg.get("reduced", false))
	_confetti = int(cfg.get("confetti", 0))
	_save_dir = str(cfg.get("save_dir", ""))
	_campaign_return = bool(cfg.get("campaign_return", false))
	if _campaign_return and not _save_dir.is_empty():
		var session := cfg.get("journey") as Journey
		if session and session.profile.root == _save_dir and session.can_enter_factory():
			_campaign_journey = session
			_campaign_jets = bool(cfg.get("jets", false))
		else:
			_campaign_journey = _open_campaign_journey()
	if _campaign_journey != null:
		_settings = _campaign_journey.hotel.settings
	for key: String in Options.DEFAULTS:
		if cfg.has(key):
			_settings[key] = cfg[key]
		elif not _settings.has(key):
			_settings[key] = Options.DEFAULTS[key]
	if _campaign_journey == null:
		_settings.low_graphics = _low
		_settings.reduce_motion = _reduced
	_read_settings()
	Controls.install(get_tree())
	Options.apply(get_tree(), _settings)
	# Only the skills in the player's three sockets, as in the halls. The shop
	# gets the others ready one by one when it opens.
	await Card.beat("options", true)
	if _campaign_journey != null:
		var ready: Array[String] = []
		# The fight brings an Ultra even when no socket holds one.
		for id: String in _campaign_journey.kit.belt.equipped_ids() + BossUltras.loadout(_campaign_journey.kit.belt):
			if not id.is_empty() and not id in ready:
				ready.append(id)
		await Card.casts(get_tree(), ready)
	await Card.beat("casts", true)
	if _mode == "boss":
		# Coming back to the fight brings the paper that was taken along.
		if _confetti <= 0 and _campaign_journey and not _campaign_journey.boss_defeated:
			_confetti = _campaign_journey.fight_paper
		await _start_boss(_confetti if _confetti > 0 else Valley.LIMIT)
		Card.loaded(self)
	else:
		await Card.beat("settings", true)
		_start_valley(_confetti)


func _read_settings() -> void:
	_volume = clampf(float(_settings.volume), 0.0, 1.0)
	_sensitivity = clampf(float(_settings.sensitivity), 0.1, 4.0)
	_cleaner_gain = float(_settings.cleaner_gain)
	_narrator_gain = float(_settings.narrator_gain)
	_subtitles = bool(_settings.subtitles)


func _setting_changed(id: String, value: Variant) -> void:
	if not Options.DEFAULTS.has(id):
		return
	Options.change(get_tree(), _settings, id, value)
	_settings_dirty = true
	_read_settings()
	if id == "low_graphics":
		_low = bool(value) # Read when the next area is built.
		if _active is Valley:
			_active._message("Low graphics: from the next area on")
	elif id == "reduce_motion":
		_reduced = bool(value)
		_active.set_reduced_motion(_reduced)
	if not _active is Valley:
		_active.set_audio_preferences(_volume, _cleaner_gain, _narrator_gain, _subtitles)
		_active.set_sensitivity(_sensitivity)
	else:
		_active.set_settings(_volume, _sensitivity)
		_music.set_level(_volume)
		_nick.set_level(_volume * _cleaner_gain)
		_david.set_level(_volume * _narrator_gain)


func _save_settings() -> void:
	if _settings_dirty and _campaign_journey != null and _campaign_journey.checkpoint():
		_settings_dirty = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not Card.busy():
		_save_settings()


## Where the player is now, for the door in the Lobby. Written when they leave.
func _note_place(place: int) -> void:
	if _campaign_journey != null:
		_campaign_journey.last_finale = place
		_settings_dirty = true


## The hall to go back to, for the menus. Empty without one.
func _hall_title() -> String:
	if _campaign_journey == null or not _campaign_return or _campaign_journey.last_hall() == 0:
		return ""
	return _campaign_journey.title(_campaign_journey.last_hall())


func _start_valley(starting_confetti: int) -> void:
	_clear_active()
	_note_place(Journey.WORKS)
	Controls.scope = "rooms"
	var valley := Valley.new()
	if _campaign_journey:
		valley.attach_campaign(_campaign_journey, _campaign_jets)
	valley.configure(starting_confetti, _low, _reduced)
	valley.set_settings(_volume, _sensitivity)
	valley.blackout_complete.connect(_on_valley_blackout)
	valley.exit_to_lobby.connect(_return_to_lobby)
	valley.leave_requested.connect(_leave_game)
	valley.hud.settings = _settings
	valley.hud.hall = _hall_title()
	valley.hud.setting_changed.connect(_setting_changed)
	_active = valley
	await Card.beat("valley", true)
	add_child(valley)
	_start_valley_story()


func _start_valley_story() -> void:
	_music = Music.new()
	# Before it enters the tree, or it starts with a bar of the Lobby's song.
	_music.set_room(Music.VALLEY)
	add_child(_music)
	_music.set_level(_volume)
	_music.set_active(true)
	_nick = Cleaner.new()
	add_child(_nick)
	_nick.set_level(_volume * _cleaner_gain)
	_david = Narration.new()
	add_child(_david)
	_david.set_level(_volume * _narrator_gain)
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	_captions = Subtitles.new()
	layer.add_child(_captions)
	_captions.lift(122)
	_story_nodes = [_music, _nick, _david, layer]
	_beats.clear()
	_tell(_nick, &"story_valley_arrive")
	_tell(_david, &"story_valley_arrive")
	_beat_wait = 1.2
	_told_detonator = false
	_told_aftermath = false


func _tell(speaker: Node, id: StringName) -> void:
	if VoiceLines.on("narrator" if speaker == _david else "cleaner", id):
		_beats.append([speaker, id])


func _process(delta: float) -> void:
	if _nick == null or not is_instance_valid(_active):
		return
	var valley := _active as Valley
	var paused := valley._paused or valley.shopping
	_music.set_active(not paused)
	_nick.set_active(not paused)
	_david.set_active(not paused)
	if paused:
		_captions.clear()
		return
	if valley.phase in ["sunset", "blackout"]:
		_prepare_boss(valley)
	if valley.phase == "chain" and valley.factories_destroyed == 0:
		# Don't start queued arrival banter during the plunger close-up.
		_beats.clear()
	if not _told_detonator and (valley.phase == "chain" or valley.factories_destroyed > 0):
		_told_detonator = true
		_beats.clear()
		_tell(_david, &"story_valley_detonator")
		_beat_wait = 0.0
	if not _told_aftermath and valley.factories_destroyed == 4:
		_told_aftermath = true
		_tell(_nick, &"story_valley_detonate")
	if valley.phase == "blackout":
		# Nobody talks over the stare.
		_beats.clear()
	_nick.update(delta)
	_david.story_tick(delta)
	if not _beats.is_empty() and _nick.story_left <= 0.0 and not _david.story_busy():
		_beat_wait -= delta
		if _beat_wait <= 0.0:
			var beat: Array = _beats.pop_front()
			beat[0].play_story(beat[1])
			_beat_wait = 0.12 if _told_detonator else 0.35
	var speaking := (_nick.speaker.playing and _volume * _cleaner_gain > 0.0001) \
		or (_david.speaker.playing and not _david.is_muted())
	# Quiet for the waking stare as well, right up to the fight.
	_music.set_ducked(speaking or valley.phase == "blackout")
	valley.audio.set_voice_active(speaking, delta)
	valley.spoken = speaking or not _beats.is_empty()
	var who := "Narrator"
	var words := _david.story_caption()
	if words.is_empty():
		who = "Cleaner"
		words = _nick.story_caption()
	if _subtitles and not words.is_empty():
		_captions._show_line(who, words)
	else:
		_captions.clear()


func _prepare_boss(valley: Valley) -> void:
	# Boss is already preloaded. Nick's avatar is fetched dynamically by
	# CleanerRig, so retain it until the staged rig has instantiated it.
	if _warm_cue < 0:
		_warm_cue = 0
		if ResourceLoader.exists(CleanerRig.AVATAR_PATH):
			_avatar_requested = ResourceLoader.load_threaded_request(CleanerRig.AVATAR_PATH) == OK
	if _avatar_requested:
		var status := ResourceLoader.load_threaded_get_status(CleanerRig.AVATAR_PATH)
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_finish_avatar_load()
	if _volume > 0.0 and _warm_cue < BossAudio.CUES.size():
		BossAudio.stream_for(BossAudio.CUES[_warm_cue])
		_warm_cue += 1
	if valley.phase != "blackout" or _avatar_requested:
		return
	if _staged_boss == null:
		# Both worlds share the viewport. Retire the hidden sunset sky before
		# registering the arena environment under the full-screen portrait.
		for sky: WorldEnvironment in valley.world.find_children("*", "WorldEnvironment", false, false):
			sky.environment = null
		_staged_boss = _make_boss(valley.collected_confetti)
		_staged_boss.staged = true
		add_child(_staged_boss)
	else:
		_staged_boss.prepare_next()


func _finish_avatar_load() -> void:
	if _avatar_requested:
		_avatar = ResourceLoader.load_threaded_get(CleanerRig.AVATAR_PATH) as PackedScene
		_avatar_requested = false


func _exit_tree() -> void:
	_finish_avatar_load()


func _on_valley_blackout(collected_confetti: int) -> void:
	if _switching:
		return
	if _campaign_return and not _save_dir.is_empty():
		if _campaign_journey == null or not _campaign_journey.record_valley_cleared(collected_confetti):
			_valley_save_failed = true
			push_warning("FactoryHost: could not persist the Confetti Works checkpoint to " + _save_dir)
	var ammo := collected_confetti if collected_confetti > 0 else Valley.LIMIT
	call_deferred("_start_boss", ammo)


func _make_boss(confetti_ammo: int) -> Node3D:
	var boss: Node3D = Boss.instantiate()
	boss.configure(confetti_ammo, _low, _reduced)
	if _campaign_journey != null:
		boss.set_ultras(BossUltras.loadout(_campaign_journey.kit.belt))
		boss.help = _campaign_journey.kit.boss_help
		boss.losses = int(_campaign_journey.proprietor.get("losses", 0))
		boss.crown_waits = not _campaign_journey.boss_defeated
	boss.settings = _settings
	boss.last_hall = _hall_title()
	boss.from_works = _campaign_journey != null and _campaign_return
	boss.fight_lost.connect(_on_fight_lost)
	boss.setting_changed.connect(_setting_changed)
	boss.set_audio_preferences(_volume, _cleaner_gain, _narrator_gain, _subtitles)
	boss.set_sensitivity(_sensitivity)
	if _campaign_return and not _save_dir.is_empty():
		boss.victory_reached.connect(_persist_victory)
	boss.boss_defeated.connect(_on_boss_defeated)
	boss.exit_to_lobby.connect(_return_to_lobby)
	boss.leave_requested.connect(_leave_game)
	return boss


func _start_boss(confetti_ammo: int) -> void:
	_finish_avatar_load()
	_clear_active()
	_note_place(Journey.FIGHT)
	Controls.scope = "fight"
	if _staged_boss:
		_active = _staged_boss
		_staged_boss = null
		_active.configure(confetti_ammo, _low, _reduced)
		_active.start_encounter()
	else:
		_active = _make_boss(confetti_ammo)
		_active.staged = true
		add_child(_active)
		# One part per picture while the loading card shows.
		while not _active.prepared():
			_active.prepare_next()
			await Card.beat("fight", true)
		_active.start_encounter()
	_avatar = null


## Counted for the offer to begin at the second half. Written with the next
## checkpoint: leaving, winning or closing the window.
func _on_fight_lost() -> void:
	if _campaign_journey != null:
		_campaign_journey.note_proprietor_loss()
		_settings_dirty = true


func _on_boss_defeated(summary: Dictionary) -> void:
	if _switching:
		return
	if _victory_save_failed:
		_persist_victory(summary)
	_return_to_lobby()


func _open_campaign_journey() -> Journey:
	var profile := Campaign.new()
	profile.open(_save_dir, true)
	var ledger := Ledger.new()
	if not ledger.setup(4819, profile.hotel_path):
		return null
	profile.check_hotel(ledger)
	var journey := Journey.new()
	journey.collection = true
	if not journey.open(profile, ledger):
		return null
	return journey


func _persist_victory(summary: Dictionary) -> void:
	if _campaign_journey == null:
		_campaign_journey = _open_campaign_journey()
	var first := _campaign_journey != null and not _campaign_journey.boss_defeated
	if _campaign_journey == null:
		_victory_save_failed = true
	elif first:
		_victory_save_failed = not _campaign_journey.record_proprietor_victory(summary)
	elif _campaign_journey.note_proprietor_win(summary) or _victory_save_failed:
		# A better win than the one on the plaque.
		_victory_save_failed = not _campaign_journey.checkpoint()
	if first and not _victory_save_failed:
		get_tree().set_meta("factory_notice", "The Proprietor's Crown hangs above Lost & Found.")
	if _victory_save_failed:
		push_warning("FactoryHost: could not persist Proprietor victory to " + _save_dir)


func _return_to_lobby() -> void:
	_return_to(0)


## The Lobby, or a hall the player has been in.
func _return_to(room: int) -> void:
	if _switching:
		return
	_switching = true
	_save_settings()
	_clear_active()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _campaign_return and not _save_dir.is_empty():
		# Reuse the live checkpoint. Reloading every cleared venue from disk
		# here used to freeze the victory menu for several seconds.
		var journey := _campaign_journey if _campaign_journey != null else _open_campaign_journey()
		if journey != null:
			if room and journey.current == room:
				journey.last_finale = 0
			elif journey.current != 0:
				journey.travel(0, {}, false, journey.last_finale)
			if room and journey.current != room:
				journey.travel(room)
			if journey.current == 0:
				room = 0 # The way to the hall could not be saved.
			if journey.current == room and (room >= 2 or journey.hotel.room == 0):
				if room >= 2:
					journey.audio.opening = true
				get_tree().set_meta("journey_session", journey)
				if _victory_save_failed:
					get_tree().set_meta("factory_notice", "Victory could not be saved — check your save folder.")
				elif _valley_save_failed and not journey.valley_cleared and not journey.boss_defeated:
					get_tree().set_meta("factory_notice", "The Confetti Works checkpoint could not be saved.")
				if room >= 2:
					Card.go(get_tree(), Card.HALL, room)
					return
	Card.go(get_tree(), Card.HOTEL, 0)


## From the fight back to the paper and the Help Stand. The host starts anew
## behind the card, as it does from a hall.
func _back_to_works() -> void:
	_switching = true
	_save_settings()
	get_tree().set_meta("factory_launch", {
		"mode": "valley", "low": _low, "reduced": _reduced, "volume": _volume,
		"sensitivity": _sensitivity, "cleaner_gain": _cleaner_gain, "narrator_gain": _narrator_gain,
		"subtitles": _subtitles, "confetti": 0, "save_dir": _save_dir,
		"journey": _campaign_journey, "campaign_return": true})
	_clear_active()
	Card.go(get_tree(), Card.FACTORY, Card.WORKS)


## Main menu, Quit game or the last hall. The campaign is opened again from its save, just as
## it is when the player leaves from a hall.
func _leave_game(id: String) -> void:
	if _switching:
		return
	if id == "works":
		if _victory_save_failed:
			_persist_victory(_active._victory_summary)
		_back_to_works()
		return
	if id == "hall":
		if _victory_save_failed:
			_persist_victory(_active._victory_summary)
		_return_to(_campaign_journey.last_hall())
		return
	_switching = true
	if _victory_save_failed:
		_persist_victory(_active._victory_summary)
	_save_settings()
	_clear_active()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if id == "title":
		Card.go(get_tree(), Card.HOTEL, 0)
	else:
		await Sounds.drain(get_tree())
		get_tree().quit()


func _clear_active() -> void:
	for node in _story_nodes:
		node.queue_free()
	_story_nodes.clear()
	_beats.clear()
	_nick = null
	if _active and is_instance_valid(_active):
		remove_child(_active)
		_active.queue_free()
	_active = null
