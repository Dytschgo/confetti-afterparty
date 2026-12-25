extends Node
## Placement lines for the three Sunrise Ballroom pictures.
## Call load_placed once when the gallery opens, with the campaign mask of
## pictures already on pedestals. Call place when a picture is set down.
## A bit already in that mask never speaks again. In a live visit, only
## a placement made during a free turn can speak. All placements count.

signal line_started(id: StringName)
signal line_finished(id: StringName)
signal line_skipped(id: StringName)
signal caption_changed(text: String)

const AUDIO_DIR := "res://assets/audio/gallery/"
const LEVEL_SCALE := 0.86
const TURN_GAP := 0.35
const MISSING_HOLD := 2.6
const ORDER: Array[StringName] = [
	&"place_popper",
	&"place_monocle",
	&"place_broom",
]
const LINES := {
	&"place_popper": {
		"file": "place_popper.mp3",
		"speaker": &"cleaner",
		"direction": "[dry, low, restrained, deadpan]",
		"text": "One popper. The goose has already lawyered up.",
	},
	&"place_monocle": {
		"file": "place_monocle.mp3",
		"speaker": &"narrator",
		"direction": "[quietly gleeful, measured, wry]",
		"text": "Oh, splendid. The monocle has absconded without him.",
	},
	&"place_broom": {
		"file": "place_broom.mp3",
		"speaker": &"cleaner",
		"direction": "[dry, weary, deadpan]",
		"text": "Someone celebrated him. He has taken it personally.",
	},
}

const VoiceLines = preload("res://game/voice_lines.gd")
var pace: VoiceLines
var speaker := AudioStreamPlayer.new()
var streams := {}
var queue: Array[StringName] = []
var restored := 0
var accepted := 0
var active := true
var master := 0.75
var cleaner_gain := 1.0
var narrator_gain := 1.0
var current_id: StringName = &""
var post_gap_left := 0.0
var caption_text := ""
var caption_left := 0.0

func _ready() -> void:
	speaker.bus = &"Voice"
	speaker.volume_db = -80.0
	add_child(speaker)
	reload_streams()

static func asset_path(id: StringName) -> String:
	if not LINES.has(id):
		return ""
	return AUDIO_DIR + str(LINES[id].file)

static func id_for(index: int) -> StringName:
	if index < 0 or index >= ORDER.size():
		return &""
	return ORDER[index]

static func text_for(index: int) -> String:
	var id := id_for(index)
	return str(LINES[id].text) if id != &"" else ""

func reload_streams() -> void:
	streams.clear()
	for id in ORDER:
		var path := asset_path(id)
		if ResourceLoader.exists(path):
			var loaded := ResourceLoader.load(path)
			if loaded is AudioStream and _usable(loaded):
				streams[id] = loaded

func set_stream(id: StringName, stream: AudioStream) -> void:
	if not LINES.has(id):
		return
	if stream == null or not _usable(stream):
		streams.erase(id)
	else:
		streams[id] = stream

func has_stream(id: StringName) -> bool:
	return streams.has(id) and streams[id] != null and _usable(streams[id])

func set_level(volume: float, cleaner := 1.0, narrator := 1.0) -> void:
	master = clampf(volume, 0.0, 2.0)
	cleaner_gain = clampf(cleaner, 0.0, 2.0)
	narrator_gain = clampf(narrator, 0.0, 2.0)
	_apply_volume()

func set_active(enabled: bool) -> void:
	active = enabled
	if not active and pace:
		queue.clear()
	speaker.stream_paused = not active

func load_placed(mask: int) -> void:
	# Pictures already on pedestals before this visit. A line accepted
	# earlier in this same visit stays queued if it has not played yet.
	var persisted := mask & 7
	var kept: Array[StringName] = []
	for id in queue:
		var bit := _bit(id)
		if bit != 0 and (persisted & bit) != 0 and (accepted & bit) == 0:
			continue
		kept.append(id)
	queue.clear()
	queue.append_array(kept)
	restored = persisted & ~accepted

func placed_mask() -> int:
	return (restored | accepted) & 7

func is_placed(index: int) -> bool:
	if index < 0 or index >= ORDER.size():
		return false
	var bit := 1 << index
	return (restored & bit) != 0 or (accepted & bit) != 0

func place(index: int) -> String:
	var id := id_for(index)
	if id == &"" or is_placed(index) or queue.has(id) or current_id == id:
		return ""
	accepted |= 1 << index
	# Placing the picture counts even if the moment passes in silence.
	if not pace or (pace.optional() and queue.is_empty() and not blocks_voice()):
		queue.append(id)
	return text_for(index)

func caption() -> String:
	return caption_text

func is_speaking() -> bool:
	return speaker.playing and not speaker.stream_paused and current_id != &""

func has_work() -> bool:
	return not queue.is_empty() or current_id!=&"" or caption_left>0.0 or blocks_voice()

func blocks_voice() -> bool:
	return speaker.playing or post_gap_left > 0.0

func clear() -> void:
	queue.clear()
	current_id = &""
	post_gap_left = 0.0
	caption_left = 0.0
	_end_caption()
	speaker.stop()

func update(delta: float, voice_busy := false) -> bool:
	if not active:
		return false
	delta = maxf(0.0, delta)
	if pace and (voice_busy or not pace.optional()):
		queue.clear()
	if current_id != &"" and not speaker.playing:
		var finished := current_id
		current_id = &""
		post_gap_left = TURN_GAP
		_end_caption()
		line_finished.emit(finished)
	if post_gap_left > 0.0:
		post_gap_left = maxf(0.0, post_gap_left - delta)
		if post_gap_left <= 0.0001:
			post_gap_left = 0.0
	if caption_left > 0.0:
		caption_left = maxf(0.0, caption_left - delta)
		if caption_left <= 0.0001:
			caption_left = 0.0
			_end_caption()
	if speaker.playing or post_gap_left > 0.0 or caption_left > 0.0 or queue.is_empty() or voice_busy:
		return false
	var id: StringName = queue.pop_front()
	if not has_stream(id) or _silent_for(id):
		_begin_caption(id, MISSING_HOLD)
		line_skipped.emit(id)
		return false
	current_id = id
	speaker.stream = streams[id]
	_apply_volume()
	speaker.play()
	_begin_caption(id, 0.0)
	line_started.emit(id)
	return true

func _bit(id: StringName) -> int:
	var index := ORDER.find(id)
	return 0 if index < 0 else (1 << index)

func _usable(stream: AudioStream) -> bool:
	if stream == null or stream.get_length() <= 0.0:
		return false
	if stream is AudioStreamMP3 and stream.loop:
		return false
	if stream is AudioStreamWAV and stream.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		return false
	return true

func _gain_for(id: StringName) -> float:
	var who: StringName = LINES[id].speaker
	var gain := narrator_gain if who == &"narrator" else cleaner_gain
	return master * gain

func _silent_for(id: StringName) -> bool:
	return _gain_for(id) <= 0.0001

func _apply_volume() -> void:
	if current_id == &"":
		return
	if _silent_for(current_id):
		speaker.volume_db = -80.0
	else:
		speaker.volume_db = linear_to_db(maxf(0.0001, _gain_for(current_id) * LEVEL_SCALE))

func _begin_caption(id: StringName, hold: float) -> void:
	caption_text = str(LINES[id].text)
	caption_left = hold
	caption_changed.emit(caption_text)

func _end_caption() -> void:
	caption_left = 0.0
	if caption_text == "":
		return
	caption_text = ""
	caption_changed.emit("")
