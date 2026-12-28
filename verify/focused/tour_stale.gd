extends "res://verify/focused/connected_restart.gd"
## Stage the existing 5M Ocean profile. Only the second writer is model-driven.
## The stale window uses ordinary keyboard input through the live pause panel.

func _initialize() -> void:
	t = Fixture.new("tour-stale")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or OS.get_cmdline_user_args() != PackedStringArray(["--save-dir="+path]) \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_stale_case.call_deferred()

func _stale_case() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_stage(),"5M Ocean profile with held paper"):
		t.check(await _second_writer(),"same-folder sale survives deliberate return to title")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func _second_writer() -> bool:
	if not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	var live = current_scene
	var old: Journey = live.journey
	var due := old.kit.pending()
	if not t.check(live.playing and old.current==4 and old.kit.count==held and due>0
			and _open() and j!=old and j.records.generation==old.records.generation
			and j.records.folder==old.records.folder and j.kit.pending()==due,
			"peer reads the active Tour checkpoint before Escape"):
		return false
	if not t.check(j.tour.unload()==due and j.kit.cash==wallet+due and j.checkpoint(),
			"peer commits the existing sale without a restart"):
		return false
	var hashes := _hashes()
	var generation := j.records.generation
	if not t.check(not hashes.has("") and generation==old.records.generation+1,"two real slots and a newer peer"):
		return false
	await _tap(KEY_ESCAPE)
	await process_frame
	if not t.check(is_instance_valid(live) and current_scene==live and not live.playing and live.pages.mode=="pause"
			and live.pages.warned_retired() and live.pages.error.is_visible_in_tree()
			and old.kit.count==held and old.kit.cash==wallet and hashes==_hashes(),
			"first conflict stays paused with visible warning, no overwrite or automatic exit"):
		return false
	if not await _choose(live.pages.menus,"TitleButton") or not await _arrive(HOTEL_SCENE):
		return false
	var latest: Journey = current_scene.journey
	return t.check(current_scene.mode=="title" and not has_meta("journey_session")
			and root.gui_get_focus_owner()==current_scene.ui.get_button("ResumeButton")
			and latest!=old and latest!=j and latest.current==4 and latest.records.folder==path
			and latest.records.generation==generation and latest.milestone.lifetime==5000000
			and latest.kit.cash==wallet+due and latest.kit.count==0 and latest.kit.pending()==0
			and hashes==_hashes() and not DirAccess.dir_exists_absolute(path.path_join("campaigns")),
			"Main menu opens the newer Ocean sale with both slots intact, no new run")
