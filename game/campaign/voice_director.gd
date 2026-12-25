extends RefCounted
## Coordinate the hotel speakers without owning their playback or saved history.
const Ledger = preload("res://game/ledger.gd")
const Field = preload("res://game/paper_field.gd")
const CleanerVoice = preload("res://game/cleaner_voice.gd")
const NarratorVoice = preload("res://game/narrator_voice.gd")
const GalleryVoice = preload("res://game/campaign/gallery_voice.gd")
const VoiceLines = preload("res://game/voice_lines.gd")
const Subtitles = preload("res://ui/shift_subtitles.gd")
const RoomMusic = preload("res://game/room_music.gd")
const Sounds = preload("res://game/sounds.gd")

var _cleaner: CleanerVoice
var _narrator: NarratorVoice
var _gallery: GalleryVoice
var _subtitles: Subtitles
var _music: RoomMusic
var _sound: Sounds
var _ledger: Ledger
var _room := -1
var pace := VoiceLines.new()
var _clear_room_seen := -1
var _reaction := ""
var _heard := {}


func _init(cleaner: CleanerVoice, narrator: NarratorVoice, gallery: GalleryVoice,
		subtitles: Subtitles, music: RoomMusic, sound: Sounds) -> void:
	_cleaner = cleaner
	_narrator = narrator
	_gallery = gallery
	_subtitles = subtitles
	_music = music
	_sound = sound
	if gallery:
		if gallery.pace:
			pace = gallery.pace
		else:
			gallery.pace = pace
	cleaner.pace = pace


func greet(ledger: Ledger) -> bool:
	_ledger = ledger
	_room = ledger.room
	_cleaner.set_room_key("after_hours" if _room > 0 else "lobby")
	if _ledger_room_cleared():
		_clear_room_seen = _room
	if ledger.room != 0 or ledger.fields[0].left != Field.LOBBY:
		return false
	_cleaner.queue_line(&"start", 0.8)
	if ledger.bag_units() == 0 and ledger.cash == 0 and ledger.level("vacuum") == 0:
		_narrator.queue_cue(&"hand_pickup", 0.45, true, false)
	return true


func update(delta: float, show_subtitles: bool, photo_busy: bool, fan_active: bool, report := false) -> bool:
	if _room != _current_ledger_room():
		_room = _current_ledger_room()
		_cleaner.set_room_key("after_hours" if _room > 0 else "lobby")
		if _ledger_room_cleared():
			_clear_room_seen = _room
	var speaker := _cleaner.speaker
	if _cleaner.active:
		pace.observe(delta,_busy())
	_narrator.story_tick(delta)
	if report or photo_busy:
		_cleaner.drop_reaction()
	if report:
		_cleaner.story_tick(delta)
	elif _gallery:
		_gallery.update(delta, speaker.playing or _cleaner.story_left > 0.0 or _narrator.blocks_cleaner())
	if _subtitles:
		_subtitles.update_voices(show_subtitles, _cleaner, _narrator, _gallery)
	if not photo_busy and not report:
		var busy := _gallery != null and _gallery.blocks_voice()
		_narrator.update(delta, speaker.playing or busy or not pace.guidance(), _cleaner.pending_id != &"")
		_cleaner.update(delta, _narrator.blocks_cleaner() or busy)
		var free := pace.optional() and not busy and not _busy() and _cleaner.pending_id == &"" and _narrator.pending_id == &""
		if _ledger_room_cleared() and _clear_room_seen != _room and not (_room > 0 and _ledger.ending):
			_clear_room_seen = _room
			if free:
				_cleaner.play_room_cleared()
		elif free and not _reaction.is_empty() and _narrator.active:
			_narrator.play_extra_category(_reaction)
	_reaction = ""
	if _cleaner.active:
		pace.observe(0.0,_busy())
	var narrator_talking := _narrator.is_audible() or (_gallery != null and _gallery.is_speaking())
	var cleaner_talking := speaker.playing and not speaker.stream_paused
	_music.set_ducked(speaker.playing or narrator_talking or fan_active)
	var talking := cleaner_talking or narrator_talking
	_sound.set_voice_active(talking)
	return talking

func _current_ledger_room() -> int:
	return _ledger.room if _ledger != null else _room

func _ledger_room_cleared() -> bool:
	return _ledger != null and _room >= 0 and _room < _ledger.fields.size() \
			and _ledger.fields[_room].left <= 0

func on_key_found() -> void:
	_queue_extra("key")

func on_boost_picked() -> void:
	_queue_extra("boost")

func on_upgrade_bought() -> void:
	if _cleaner.pending_id == &"vacuum" or (_narrator.pending_id == &"vacuum_sweep" or _narrator.current_id == &"vacuum_sweep"):
		return
	_queue_extra("upgrade")

func _busy() -> bool:
	return _cleaner.speaker.playing or _cleaner.story_left > 0.0 or _narrator.speaker.playing \
		or _narrator.story_busy() or (_gallery != null and _gallery.is_speaking())

func _queue_extra(category: String) -> void:
	if VoiceLines.turn("narrator", category, _heard) and pace.optional() and _cleaner.active:
		_reaction = category
		_cleaner.quiet_left = maxf(_cleaner.quiet_left,0.25)
