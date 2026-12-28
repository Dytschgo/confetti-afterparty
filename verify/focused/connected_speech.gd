extends "res://verify/focused/connected_excursions.gd"
## Staged found works. Use the real three placement events and MP3 assets,
## replace the whole scene twice during speech, then reload the checkpoint.
var spoken: Array[StringName] = []
var finished: Array[StringName] = []
var overlap := false

func _initialize() -> void:
	t = Fixture.new("connected-speech")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]) \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_speech.call_deferred()

func _speech() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_open() and j.begin() and await _venue(0),"disposable Ballroom"):
		t.check(await _passage(),"three placements survive the lobby round trip")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	var drained := Time.get_ticks_msec()+440
	while Time.get_ticks_msec()<drained:
		await process_frame
		OS.delay_msec(8)
	t.finish(self)

func _passage() -> bool:
	j.hotel.settings.subtitles = true
	var v = g.voices
	v.line_started.connect(func(id: StringName): spoken.append(id))
	v.line_finished.connect(func(id: StringName): finished.append(id))
	# Start placements after the venue's introduction.
	g.commentator.stop()
	g._audio.pace.observe(0.0,false)
	g._audio.pace.observe(91.0,false)
	if not t.check(g.hunt.restore({"gallery_found":7}),"stage carried works"):
		return false
	g.link.refresh()
	t.check(not (g.notice_time>0 and g.notice=="Find three portraits under the paper"),
		"carrying works clears only a stale Ballroom introduction")
	g._message("Other feedback")
	g.link.refresh()
	t.check(g.notice_time>0 and g.notice=="Other feedback","new feedback survives a portrait refresh")
	for i in 3:
		var panel: Node3D = g.gallery.panels[i]
		g.eye.position = Vector3(16.25,1.64,panel.global_position.z)
		g.eye.look_at(panel.global_position)
		await _tap(KEY_E)
		g._physics_process(1.0/60)
		if not t.check(g.hunt.placed==(1<<(i+1))-1 and v.placed_mask()==g.hunt.placed and v.has_stream(v.ORDER[i]),"E hangs a real voiced work"):
			return false
	await _tap(KEY_E)
	if not t.check(spoken.size()==1 and v.is_speaking() and v.queue.is_empty() and g.pages.subtitles.line.text==v.caption(),"one live clip, later chatter dropped, no repeated E"):
		return false
	var initial_playback = v.speaker.get_stream_playback()
	# Pause through the live Settings screen and return to the SAME sentence.
	# Supplies must consult the new preference each time, including OFF.
	for enabled in [false,true]:
		await _tap(KEY_ESCAPE)
		if not await _choose(g.pages.menus,"SettingsButton"):
			return false
		var toggle := g.pages.menus.find_child("SubtitlesToggle",true,false) as CheckButton
		if not t.check(toggle and toggle.button_pressed!=enabled and v.speaker.stream_paused,
				"Settings starts with previous preference and frozen placement"):
			return false
		toggle.grab_focus()
		await _tap(KEY_SPACE)
		t.check(toggle.button_pressed==enabled and g.journey.hotel.settings.subtitles==enabled,
			"keyboard subtitle change reaches this visit")
		await _tap(KEY_ESCAPE)
		await _tap(KEY_ESCAPE)
		g._physics_process(1.0/60)
		var sub = g.pages.subtitles
		t.check(g.playing and v.is_speaking() and v.speaker.get_stream_playback()==initial_playback
			and v.current_id==v.ORDER[0] and spoken.size()==1 and v.queue.is_empty()
			and not g.cleaner.speaker.playing and not g.commentator.playing,
			"subtitle toggle does not skip, replay or overlap a placement")
		t.check(sub.visible==enabled and sub.painting()==(0 if enabled else -1)
			and sub.line.text==(v.caption() if enabled else "")
			and sub.speaker.text==("Cleaner" if enabled else ""),
			"resume restores only the requested caption and artwork")
		if not enabled:
			await _tap(KEY_B)
			t.check(g.pages.mode=="shop" and v.is_speaking() and not v.speaker.stream_paused
				and v.speaker.get_stream_playback()==initial_playback and not sub.visible,
				"caption-free Supplies keeps original sentence playing")
			await _tap(KEY_B)
			g._physics_process(1.0/60)
			t.check(g.playing and not sub.visible and sub.line.text.is_empty() and sub.painting()==-1,
				"no ghost caption after Supplies with subtitles off")
	await _tap(KEY_B)
	t.check(g.pages.mode=="shop" and not g.pages.subtitles.visible and not v.is_speaking()
		and v.speaker.stream_paused and v.speaker.get_stream_playback()==initial_playback
		and v.queue.is_empty(), "Supplies hides the painting without consuming the captioned voice")
	await _tap(KEY_B)
	g._physics_process(1.0/60)
	t.check(g.playing and v.is_speaking() and v.speaker.get_stream_playback()==initial_playback
		and spoken.size()==1 and v.queue.is_empty() and g.pages.subtitles.visible
		and g.pages.subtitles.painting()==0 and g.pages.subtitles.line.text==v.caption(),
		"the original voice and thumbnail return without delayed placements")
	await _tap(KEY_ESCAPE)
	if not t.check(v.speaker.stream_paused,"pause freezes the original voice"):
		return false
	if not await _choose(g.pages.menus,"OtherRoomsButton") or not await _choose(g.pages.menus,"Visit0") or not await _arrive(HOTEL_SCENE):
		return false
	var lobby = current_scene
	if not t.check(lobby.gallery_voice==v and v.is_speaking() and v.speaker.get_stream_playback()==initial_playback
			and lobby.pages.subtitles.line.text==v.caption() and lobby.sound._door_close_at>0,"same playback and subtitles, door sounds on arrival"):
		return false
	await _tap(KEY_ESCAPE)
	if not await _choose(lobby.pages.menus,"OtherRoomsButton") or not await _choose(lobby.pages.menus,"Visit2") or not await _arrive(VENUE_SCENE):
		return false
	g = current_scene
	if not t.check(g.voices==v and v.placed_mask()==7 and g.hunt.placed==7 and spoken.size()==1
			and g.sound._door_close_at>0 and not g.commentator.playing,"return keeps masks without restarting or overlapping"):
		return false
	g.cleaner.queue_line(&"ending",0.0)
	var limit := Time.get_ticks_msec()+17000
	while v.has_work() and Time.get_ticks_msec()<limit:
		await process_frame
		OS.delay_msec(9)
		if v.is_speaking() and (g.cleaner.speaker.playing or g.commentator.playing):
			overlap = true
	if not t.check(not v.has_work() and not overlap and spoken==[v.ORDER[0]] and finished==spoken,"the first picture finishes once and the other two stay quiet"):
		return false
	await _tap(KEY_ESCAPE)
	if not await _choose(g.pages.menus,"TitleButton") or not await _arrive(HOTEL_SCENE):
		return false
	if not t.check(not is_instance_valid(v) and not current_scene.gallery_voice,"title releases the old speaker"):
		return false
	if not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	g = current_scene
	return t.check(g.voices.placed_mask()==7 and not g.voices.has_work() and not g.save_failed,
			"cold Resume restores the three hung works in silence")
