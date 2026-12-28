extends SceneTree
## Headless Dummy check for the Sunrise pedestal lines.
## godot --headless --audio-driver Dummy --path . --script res://verify/focused/gallery_voice.gd

const Fixture = preload("res://verify/focused/fixture.gd")
const GalleryVoice = preload("res://game/campaign/gallery_voice.gd")
const Sounds = preload("res://game/sounds.gd")

var t := Fixture.new("gallery-voice")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	run.call_deferred()

func run() -> void:
	check_lines()
	check_mask_and_reopen()
	check_missing_and_silent()
	check_no_overlap()
	await Sounds.drain(self)
	t.finish(self)

func check_lines() -> void:
	t.check(GalleryVoice.ORDER.size() == 3 and GalleryVoice.LINES.size() == 3,
		"three placement lines, one per picture")
	var notes := FileAccess.get_file_as_string("res://assets/audio/gallery/NOTES.md")
	var seen := {}
	var banned := ["first", "second", "third", "finally", "last"]
	for index in GalleryVoice.ORDER.size():
		var id := GalleryVoice.id_for(index)
		var spec: Dictionary = GalleryVoice.LINES[id]
		var text := str(spec.text)
		var path := GalleryVoice.asset_path(id)
		var speaker: StringName = spec.speaker
		var expected: StringName = &"narrator" if index == 1 else &"cleaner"
		t.check(speaker == expected, "picture %d uses %s" % [index, expected])
		t.check(text == GalleryVoice.text_for(index) and not text.contains("["),
			"picture %d quip is the placement caption" % index)
		t.check(not seen.has(text) and text.length() > 20 and text.length() < 140, "picture %d quip is distinct and short" % index)
		seen[text] = true
		var lower := text.to_lower()
		var clean := true
		for word in banned:
			if lower.contains(word):
				clean = false
		t.check(clean, "picture %d quip does not depend on placement order" % index)
		t.check(path == "res://assets/audio/gallery/" + str(spec.file) and path.ends_with(".mp3"),
			"picture %d clip path is res://assets/audio/gallery/%s" % [index, spec.file])
		t.check(notes.contains(text) and notes.contains(str(spec.file)) and notes.contains(str(spec.direction)),
			"notes record the exact %s line" % id)
	t.check(GalleryVoice.text_for(0).contains("goose") and GalleryVoice.text_for(0).contains("popper"),
		"popper line names the goose and the popper")
	t.check(GalleryVoice.text_for(1).contains("absconded") and GalleryVoice.text_for(1).contains("monocle"),
		"the guest has lost his monocle")
	t.check(GalleryVoice.text_for(2).contains("celebrated") and GalleryVoice.text_for(2).contains("personally"),
		"the cleaner takes his celebration personally")
	var voice := GalleryVoice.new()
	root.add_child(voice)
	t.check(voice.speaker.bus == &"Voice" and AudioServer.get_bus_index(&"Voice") > 0,
		"pedestal lines use the Voice bus")
	for id in GalleryVoice.ORDER:
		var clip = load(GalleryVoice.asset_path(id))
		t.check(voice.has_stream(id) and clip is AudioStreamMP3 and not clip.loop and clip.get_length() > 1.5 and clip.get_length() < 6.0, "%s is an imported one-shot" % id)
	voice.free()

func check_mask_and_reopen() -> void:
	var voice := open_voice()
	voice.load_placed(5)
	t.check(voice.place(0) == "" and voice.place(2) == "" and voice.is_placed(0) and voice.is_placed(2),
		"mask 5 keeps the goose and the bulldog silent")
	var monocle := voice.place(1)
	t.check(monocle == GalleryVoice.text_for(1) and voice.placed_mask() == 7,
		"the open pedestal still accepts the monocle picture")
	t.check(voice.place(1) == "", "a second placement of the same picture is silent")
	var mask := voice.placed_mask()
	voice.load_placed(mask)
	t.check(voice.queue.size() == 1 and voice.queue[0] == &"place_monocle",
		"saving the mask during this visit does not drop the unplayed line")
	voice.free()
	var reopened := open_voice()
	reopened.load_placed(mask)
	t.check(reopened.place(0) == "" and reopened.place(1) == "" and reopened.place(2) == "" and reopened.queue.is_empty(),
		"a new visit with the saved mask plays nothing again")
	t.check(reopened.place(-1) == "" and reopened.place(3) == "", "a bad picture index is ignored")
	reopened.load_placed(8)
	t.check(reopened.place(0) == GalleryVoice.text_for(0), "bits above the three pictures are ignored")
	reopened.free()
	var fresh := open_voice()
	fresh.load_placed(-1)
	t.check(fresh.place(0) == "" and fresh.place(1) == "" and fresh.place(2) == "",
		"a full mask stays silent")
	fresh.free()

func check_missing_and_silent() -> void:
	var voice := open_voice()
	var skipped: Array[StringName] = []
	var captions: Array[String] = []
	voice.line_skipped.connect(func(id: StringName): skipped.append(id))
	voice.caption_changed.connect(func(text: String): captions.append(text))
	t.check(voice.place(0) == GalleryVoice.text_for(0), "placement is accepted before a recording exists")
	t.check(not voice.update(0.0, false) and not voice.is_speaking() and not voice.blocks_voice(),
		"a missing clip does not play or hold the Voice bus")
	t.check(skipped == [&"place_popper"] and voice.caption() == GalleryVoice.text_for(0),
		"a missing clip still shows its caption")
	voice.set_stream(&"place_monocle", silent_wav(0.8))
	voice.place(1)
	voice.update(0.0, true)
	t.check(not voice.is_speaking() and voice.queue.size() == 1,
		"the next line waits while another voice is busy and while the caption is up")
	voice.update(GalleryVoice.MISSING_HOLD, false)
	t.check(voice.is_speaking() and voice.current_id == &"place_monocle" and voice.speaker.bus == &"Voice",
		"after the caption hold, the recorded line uses the Voice bus")
	voice.set_level(1.0, 1.0, 0.5)
	t.check(is_equal_approx(voice.speaker.volume_db, linear_to_db(0.5 * GalleryVoice.LEVEL_SCALE)),
		"narrator pedestal lines follow narrator gain on the shared volume")
	voice.set_level(1.0, 1.0, 0.0)
	t.check(voice.speaker.playing and voice.speaker.stream != null and voice.speaker.volume_db == -80.0,
		"dropping this speaker's gain silences the clip without stopping it")
	voice.free()
	var muted := open_voice()
	muted.set_stream(&"place_broom", silent_wav(0.6))
	muted.set_level(0.0, 1.0, 1.0)
	muted.place(2)
	muted.update(0.0, false)
	t.check(not muted.speaker.playing and muted.caption() == GalleryVoice.text_for(2) and not muted.blocks_voice(),
		"zero master volume shows the caption and does not stall")
	muted.free()
	t.check(captions.size() >= 1 and captions[0] == GalleryVoice.text_for(0),
		"the missing-clip caption is the goose line")

func check_no_overlap() -> void:
	var voice := open_voice()
	var started: Array[StringName] = []
	var finished: Array[StringName] = []
	voice.line_started.connect(func(id: StringName): started.append(id))
	voice.line_finished.connect(func(id: StringName): finished.append(id))
	voice.set_level(1.0, 0.5, 0.25)
	for index in [2, 0, 1]:
		voice.set_stream(GalleryVoice.id_for(index), silent_wav(1.0))
	t.check(voice.place(2) == GalleryVoice.text_for(2) and voice.place(0) != "" and voice.place(1) != "",
		"any placement order is accepted")
	t.check(voice.update(0.0, true) == false and started.is_empty(),
		"a busy Voice bus delays the first pedestal line")
	t.check(voice.update(0.0, false) and voice.current_id == &"place_broom" and voice.blocks_voice(),
		"the bulldog speaks first when it was placed first")
	t.check(is_equal_approx(voice.speaker.volume_db, linear_to_db(0.5 * GalleryVoice.LEVEL_SCALE)),
		"cleaner pedestal lines follow cleaner gain on the shared volume")
	var first_stream := voice.speaker.stream
	voice.place(2)
	voice.update(0.2, false)
	t.check(voice.speaker.playing and voice.speaker.stream == first_stream and voice.current_id == &"place_broom" and started == [&"place_broom"],
		"placing again does not cut or restart the bulldog line")
	voice.set_active(false)
	voice.update(5.0, false)
	t.check(voice.speaker.stream_paused and voice.current_id == &"place_broom" and started.size() == 1,
		"leaving the gallery pauses the line instead of skipping it")
	voice.set_active(true)
	t.check(not voice.speaker.stream_paused and voice.is_speaking(), "returning resumes the same clip")
	voice.speaker.stop()
	voice.update(0.0, false)
	t.check(finished == [&"place_broom"] and voice.blocks_voice() and not voice.is_speaking(),
		"the tail gap keeps the bus after the clip ends")
	voice.update(GalleryVoice.TURN_GAP, true)
	t.check(started.size() == 1 and not voice.is_speaking(),
		"the next picture waits if Nick or the narrator takes the bus during the gap")
	voice.update(0.0, false)
	t.check(started == [&"place_broom", &"place_popper"] and voice.current_id == &"place_popper",
		"the goose follows the bulldog without speaking over the gap")
	voice.speaker.stop()
	voice.update(0.0, false)
	voice.update(GalleryVoice.TURN_GAP, false)
	t.check(started == [&"place_broom", &"place_popper", &"place_monocle"] and voice.current_id == &"place_monocle",
		"the narrator closes the queue and does not overlap the cleaner")
	t.check(is_equal_approx(voice.speaker.volume_db, linear_to_db(0.25 * GalleryVoice.LEVEL_SCALE)),
		"the monocle line uses the narrator gain, not the cleaner gain")
	voice.speaker.stop()
	voice.update(0.0, false)
	voice.update(GalleryVoice.TURN_GAP, false)
	t.check(voice.queue.is_empty() and not voice.blocks_voice() and voice.place(0) == "" and voice.place(1) == "" and voice.place(2) == "",
		"finished pictures do not enqueue again")
	voice.free()

func open_voice() -> GalleryVoice:
	var voice := GalleryVoice.new()
	root.add_child(voice)
	voice.set_level(1.0, 1.0, 1.0)
	for id in GalleryVoice.ORDER:
		voice.set_stream(id, null)
	return voice

func silent_wav(seconds: float) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 11025
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	var data := PackedByteArray()
	data.resize(int(seconds * wav.mix_rate) * 2)
	wav.data = data
	return wav
