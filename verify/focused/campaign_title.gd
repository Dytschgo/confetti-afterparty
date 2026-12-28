extends SceneTree

const Fixture = preload("res://verify/focused/fixture.gd")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Tour = preload("res://game/scale/tour.gd")
var t := Fixture.new("campaign-title")

const Supplies = preload("res://game/campaign/supplies.gd")

func _initialize() -> void:
	run.call_deferred()

func _title() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await process_frame
	await process_frame

func _button(id: String) -> Button:
	return current_scene.ui.get_button(id) as Button

func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

# A rendered title starts this after its first draw. Drive it explicitly
# headless, where the rehearsal's post-draw signal will never arrive.
func _interrupt_supplies() -> void:
	# Keep the script cached so the first step never races a disk read.
	var cached: Script = load("res://ui/campaign_shop.gd")
	var references := cached.get_reference_count()
	for phase: String in ["construction", "rehearsal", "detachment"]:
		var drawing := phase != "construction"
		var pages = current_scene.pages
		var prior: WeakRef = weakref(pages.game)
		pages._warm_shop()
		for frame in 30:
			await process_frame
			if pages.shop and (not drawing or pages.shop.visible):
				break
		t.check(pages.shop != null and pages.shop.visible == drawing, "reached Supplies " + phase)
		if phase == "rehearsal":
			_key(KEY_PAGEDOWN)
			t.check(_button("StartButton").has_focus(), "Page Down during rehearsal leaves New Game focused")
		if phase == "detachment":
			# RoomCard frees the old room one picture after removing it.
			var old := current_scene
			current_scene = null
			root.remove_child(old)
			RenderingServer.frame_post_draw.emit()
			t.check(not pages.shop.visible and not pages.menus, "a detached overlay stops after the draw")
			old.free()
		await _title()
		t.check(prior.get_ref() == null, "replacing the title releases the journey during " + phase)
		t.check(cached.get_reference_count() == references, "replacing the title releases Supplies during " + phase)

func _visit_during_rehearsal() -> void:
	var pages = current_scene.pages
	pages._ensure_shop()
	var shop = pages.shop
	for at_draw: bool in [false, true]:
		# An earlier draw listener can open the shop while its pending
		# one-shot callback is already being dispatched.
		if at_draw:
			RenderingServer.frame_post_draw.connect(_key.bind(KEY_B), CONNECT_ONE_SHOT)
		shop.rehearse(current_scene.journey)
		if not at_draw:
			_key(KEY_B)
			t.check(current_scene.mode == "shop" and shop.modulate.a == 1.0 and not shop.is_blocking_signals(),
				"B takes over the rehearsal immediately")
		RenderingServer.frame_post_draw.emit()
		t.check(pages.mode == "shop" and shop.is_visible_in_tree() and shop.find_child("Buy_vacuum", true, false).has_focus(),
			"B keeps Supplies open when pressed " + ("during the draw" if at_draw else "before the draw"))
		_key(KEY_B)
		t.check(current_scene.mode == "play" and not shop.visible, "B closes the real visit")

func _write(path: String, value: String) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(value)
	file.close()

func run() -> void:
	var folder := Fixture.arg("save-dir")
	if not folder.is_absolute_path() or FileAccess.file_exists(folder) or DirAccess.dir_exists_absolute(folder) or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	# Write this before the other walkthroughs so the two legacy profiles
	# have distinct file times even on second-resolution file systems.
	var side := Tour.new()
	side.root = folder.path_join("legacy-only/grand-tour-v1")
	side.stage = 1
	t.check(side.save({}), "legacy Tour-only fixture")
	root.size = Vector2i(1280,720)
	await _title()
	t.check(_button("ResumeButton").disabled and root.gui_get_focus_owner() == _button("StartButton"), "new profile focuses New Game")
	await _interrupt_supplies()
	# Behind the title the pause page is built once in advance.
	current_scene.pages._ensure_menus()
	current_scene.pages.menus.rehearse(current_scene.journey)
	t.check(root.gui_get_focus_owner() == _button("StartButton"), "building the pause page leaves New Game marked")
	current_scene._menu_action("settings")
	current_scene._menu_action("sensitivity", 1.4)
	current_scene.back()
	await _title()
	t.check(current_scene.journey.records.generation > 0 and is_equal_approx(current_scene.ledger.settings.sensitivity,1.4) and _button("ResumeButton").disabled, "settings alone cannot enable Resume")
	_button("StartButton").pressed.emit()
	t.check(current_scene.mode == "play" and current_scene.ledger.room == 0 and current_scene.ledger.campaign_started and current_scene.journey.kit.title()=="By hand", "New Game starts by hand in the lobby")
	_visit_during_rehearsal()
	# Warm return. Keep this speaker alive, unlike the cold _title() below.
	var warm_host = current_scene
	var warm_voice = warm_host.cleaner_voice
	var warm_starts: Array[StringName] = []
	warm_voice.line_started.connect(func(id: StringName): warm_starts.append(id))
	warm_voice.update(0.85)
	t.check(warm_starts == [&"start"] and warm_voice.speaker.playing, "first greeting began before pickup")
	var warm_playback = warm_voice.speaker.get_stream_playback()
	warm_host.back()
	warm_host.pages.find_child("TitleButton",true,false).pressed.emit()
	t.check(warm_host.mode == "title" and warm_voice.speaker.stream_paused and not _button("ResumeButton").disabled, "title holds the unfinished greeting")
	_button("ResumeButton").pressed.emit()
	t.check(current_scene == warm_host and warm_host.mode == "play" and warm_voice.speaker.playing and not warm_voice.speaker.stream_paused and warm_voice.speaker.get_stream_playback() == warm_playback, "Resume continues the same utterance")
	t.check(warm_voice.pending_id == &"", "Resume never queues a second start behind its own playback")
	# Simulate the end of that utterance and advance beyond its launch delay.
	warm_voice.speaker.stop()
	warm_voice.update(0.85)
	t.check(warm_starts == [&"start"], "a single greeting dispatch before the hand tutorial")
	await _title()
	t.check(not _button("ResumeButton").disabled and root.gui_get_focus_owner() == _button("ResumeButton"), "even a run before its first pickup can resume")
	_button("ResumeButton").pressed.emit()
	t.check(current_scene.started and current_scene.mode == "play" and current_scene.ledger.room == 0, "resume enables the actual gameplay save loop")
	var first: int = current_scene.ledger.take(current_scene.ledger.fields[0].points[0]).size()
	current_scene.back()
	await _title()
	t.check(first >= 1 and first <= Supplies.HANDFUL and current_scene.ledger.bag == first, "first hand pickup survives a restart")
	_button("ResumeButton").pressed.emit()
	current_scene._menu_action("settings")
	current_scene._menu_action("volume",0.0)
	current_scene.back()
	current_scene.checkpoint()
	await _title()
	await _restart_checks(folder)
	_legacy_checks(folder)
	await _split_recovery(folder)
	await _second_window(folder)
	await _busy_close(folder.path_join("campaigns/00000005"))
	current_scene.queue_free()
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

func _digests(dir: String) -> Array:
	return [FileAccess.get_sha256(dir.path_join("journey-0.save")), FileAccess.get_sha256(dir.path_join("journey-1.save"))]

func _restart(expected: String) -> bool:
	_button("StartButton").pressed.emit()
	if not t.check(current_scene.mode=="confirm_new" and _button("ConfirmButton")!=null,"restart requires confirmation"):
		return false
	_button("ConfirmButton").pressed.emit()
	for i in 20:
		await process_frame
		if current_scene and current_scene.mode=="play" and current_scene.started and current_scene.ledger.save_dir==expected:
			return t.check(true,"confirmed restart opens "+expected.get_file())
	return t.check(false,"restart never reached new Lobby")

func _restart_checks(folder: String) -> void:
	var handful: int = current_scene.ledger.bag
	var old := _digests(folder)
	t.check(not old.has(""),"both combined checkpoints exist")
	_button("StartButton").pressed.emit()
	if not t.check(current_scene.mode == "confirm_new" and root.gui_get_focus_owner()==_button("CancelButton"),"cancel has first focus"):
		return
	_button("CancelButton").pressed.emit()
	t.check(current_scene.mode=="title" and not DirAccess.dir_exists_absolute(folder.path_join("campaigns")) and _digests(folder)==old,"cancel leaves original checkpoints unchanged")
	var fresh := folder.path_join("campaigns/00000001")
	if not await _restart(fresh):
		return
	var j = current_scene.journey
	t.check(j.current==0 and j.kit.count==0 and j.kit.cash==0 and j.kit.title()=="By hand" and j.removed()==0,"restart resets run and begins by hand")
	t.check(j.milestone.lifetime==handful and j.milestone.new_games==1,"new campaign retains historical cleanup count")
	t.check(j.hotel.settings.volume==0.0 and is_equal_approx(j.hotel.settings.sensitivity,1.4),"settings survive restart")
	DirAccess.make_dir_absolute(folder.path_join("campaigns/.new-interrupted"))
	_write(fresh.path_join("journey-0.save.writing-dead"),"interrupted")
	await _title()
	t.check(current_scene.ledger.save_dir==fresh and not current_scene.campaign.tour_ready and not _button("ResumeButton").disabled,"partial writes and prior saves never hijack Resume")
	_button("ResumeButton").pressed.emit()
	if not t.check(current_scene.mode=="play" and current_scene.ledger.room==0,"resume new Lobby"):
		return
	current_scene.ledger.take(current_scene.ledger.fields[0].points[0])
	current_scene.back()
	var before := _digests(fresh)
	t.check(not before.has("") and not j.checkpoint() and j.restart(4819).is_empty() and before==_digests(fresh),"stale session cannot checkpoint or restart")
	t.check(_digests(folder)==old,"earlier campaign remains unchanged")
	await _title()
	var second := folder.path_join("campaigns/00000002")
	if not await _restart(second):
		return
	for i in 2:
		_write(second.path_join("journey-%d.save"%i),"interrupted")
	var damaged := _digests(second)
	await _title()
	t.check(_button("ResumeButton").disabled and current_scene.journey.blocked and not current_scene.campaign_error.is_empty(),"two damaged records block Resume")
	current_scene._menu_action("settings")
	current_scene._menu_action("volume",0.3)
	current_scene.back()
	t.check(_digests(second)==damaged and _digests(fresh)==before,"settings cannot overwrite damaged slots or earlier games")

func _split_recovery(folder: String) -> void:
	var base := folder.path_join("campaigns/00000003")
	var survivor := Tour.new()
	survivor.root = base.path_join("grand-tour-v1")
	survivor.stage = 1
	survivor.cash = 767
	t.check(survivor.save({}),"legacy Tour with damaged hotel")
	for i in 2:
		_write(base.path_join("shift-%d.save"%i),"damaged hotel")
	await _title()
	if not t.check(current_scene.journey.imported and current_scene.campaign.tour_ready and not _button("ResumeButton").disabled,"old Winter Garden can resume"):
		return
	current_scene._menu_action("settings")
	current_scene._menu_action("sensitivity",1.95)
	current_scene.back()
	t.check(not current_scene.dirty and current_scene.journey.records.generation==1,"settings checkpoint migrates into a combined slot")
	await _title()
	t.check(current_scene.journey.current==3 and current_scene.journey.kit.cash==767 and is_equal_approx(current_scene.ledger.settings.sensitivity,1.95),"cold restore keeps Winter Garden wallet and settings")
	for i in 2:
		t.check(FileAccess.get_file_as_string(base.path_join("shift-%d.save"%i))=="damaged hotel","split sources intact %d"%i)

func _damaged_pairs(folder: String) -> void:
	var home := folder.path_join("mixed-damage")
	var tracking := home.path_join("grand-tour-v1")
	DirAccess.make_dir_recursive_absolute(tracking)
	var guest := Ledger.new()
	t.check(guest.setup(4819,home), "recovery hotel fixture")
	guest.take(guest.fields[0].points[0])
	t.check(guest.save_game(),"healthy hotel")
	for i in 2:
		_write(tracking.path_join("tour-%d.save" % i), "damaged tour")
	var branch := Campaign.new()
	branch.open(home,true)
	branch.check_hotel(guest)
	t.check(branch.has_progress(guest) and not branch.tour_ready and branch.tour_damaged
			and branch.tour_path == tracking.path_join("recovered") and not branch.recovery_blocked,
			"two damaged Tour slots leave the hotel playable and isolate the next crossing")
	var recovered := Tour.new()
	recovered.root = branch.tour_path
	guest.prefer_tour = true
	t.check(guest.save_game() and recovered.save({}), "cross into a separate Ballroom checkpoint")
	var retry := Campaign.new()
	retry.open(home,true)
	retry.check_hotel(guest)
	t.check(retry.has_progress(guest) and retry.tour_ready and retry.tour_path==branch.tour_path,
		"the separate Tour can resume")
	for i in 2:
		t.check(FileAccess.get_file_as_string(tracking.path_join("tour-%d.save" % i))=="damaged tour","unreadable originals stay untouched")
		_write(branch.tour_path.path_join("tour-%d.save" % i), "bad copy")
	var blocked := Campaign.new()
	blocked.open(home,true)
	blocked.check_hotel(guest)
	t.check(blocked.recovery_blocked and blocked.has_progress(guest) and not blocked.tour_ready,"both sets of damaged Tour slots are protected")
	var other := folder.path_join("hotel-damage")
	var survivor := Tour.new()
	survivor.root = other.path_join("grand-tour-v1")
	survivor.stage = 1
	t.check(survivor.save({}),"healthy Winter Garden")
	for i in 2:
		_write(other.path_join("shift-%d.save" % i), "damaged lobby")
	var empty := Ledger.new()
	t.check(empty.setup(4819,other),"load damaged hotel metadata")
	var tour_only := Campaign.new()
	tour_only.open(other,true)
	tour_only.check_hotel(empty)
	t.check(tour_only.hotel_damaged and tour_only.tour_ready and tour_only.has_progress(empty)
			and not tour_only.warning().is_empty(), "a valid Tour is resumable despite both hotel slots being damaged")

func _legacy_checks(folder: String) -> void:
	var old_root := folder.path_join("legacy-only")
	_write(old_root.path_join("grand-tour-v1/tour-0.save"), "partial")
	var campaign := Campaign.new()
	campaign.open(old_root,true)
	var ledger := Ledger.new()
	t.check(ledger.setup(4819,old_root), "legacy hotel slot absent")
	campaign.check_hotel(ledger)
	t.check(campaign.has_progress(ledger) and campaign.tour_ready, "Tour-only save survives a damaged alternate slot")
	# Make a newer, unfinished legacy hotel alongside the independent Tour.
	ledger.take(ledger.fields[0].points[0])
	t.check(ledger.save_game(), "write a newer hotel among legacy saves")
	var mixed := Campaign.new()
	mixed.open(old_root,true)
	mixed.check_hotel(ledger)
	t.check(mixed.has_progress(ledger) and not mixed.tour_ready, "newer unfinished hotel wins a split history")
	mixed.mark_route(ledger,true,false)
	ledger.room = 1
	ledger.ending = true
	t.check(ledger.save_game(), "legacy hotel reaches the fan ending")
	var before_crossing := Campaign.new()
	before_crossing.open(old_root,true)
	var persisted := Ledger.new()
	persisted.setup(4819,old_root)
	before_crossing.check_hotel(persisted)
	t.check(not before_crossing.tour_ready and persisted.route_known and before_crossing.has_progress(persisted),
		"reopen after fan ending stays in the newer hotel until the rear doors are used")
	before_crossing.mark_route(ledger,true,true)
	t.check(ledger.save_game(), "rear crossing explicitly selects the Tour")
	var remembered := Ledger.new()
	remembered.setup(4819, old_root)
	var route := Campaign.new()
	route.open(old_root,true)
	route.check_hotel(remembered)
	t.check(route.tour_ready, "explicit crossing wins even if the hotel slot is newer")
	_damaged_pairs(folder)
	var legacy := Ledger.new()
	t.check(legacy.setup(4819,folder.path_join("old-hotel")), "legacy hotel fixture")
	legacy.take(legacy.fields[0].points[0])
	t.check(legacy.save_game() and not legacy.snapshot().has("campaign_started") and legacy.has_progress(), "legacy hotel pickup needs no new save key")
	var blocked := Campaign.new()
	blocked.open(legacy.save_dir,true)
	_write(blocked.base, "no directory here")
	t.check(not blocked.restart(legacy,4819,0,0) and legacy.latest().bag == 1, "failed restart keeps the last good hotel slot")

# A second title is allowed to restart while the first window is still open.
func _second_window(folder: String) -> void:
	await _title()
	var first := folder.path_join("campaigns/00000004")
	if not await _restart(first):
		return
	var other := Campaign.new()
	other.open(folder,true)
	var ledger := Ledger.new()
	if not t.check(ledger.setup(218,other.hotel_path),"second window reads the same Lobby"):
		return
	other.check_hotel(ledger)
	var next := preload("res://game/campaign/journey.gd").new()
	if not t.check(next.open(other,ledger),"second window opens the same campaign"):
		return
	var active := next.restart(666)
	if not t.check(active==folder.path_join("campaigns/00000005"),"second window commits the replacement"):
		return
	var old := _digests(first)
	var fresh := _digests(active)
	current_scene.ledger.take(current_scene.ledger.fields[0].points[0])
	current_scene.back()
	t.check(current_scene.dirty and current_scene.pages.warned_retired(),"a stale window warns before leaving")
	var button := current_scene.pages.find_child("TitleButton",true,false) as Button
	if not t.check(button!=null,"explicit Main menu action after the warning"):
		return
	button.pressed.emit()
	for i in 30:
		await process_frame
		if current_scene and current_scene.mode=="title" and current_scene.ledger.save_dir==active:
			break
	t.check(current_scene and current_scene.mode=="title" and current_scene.ledger.save_dir==active and
			not _button("ResumeButton").disabled, "Main menu reopens the latest run")
	t.check(_digests(first)==old and _digests(active)==fresh,"no write to either run by the retired window")
	# Both copies now resume the same new slot. No folder changes this time.
	_button("ResumeButton").pressed.emit()
	var peer = preload("res://game/campaign/journey.gd").new()
	var profile := Campaign.new()
	profile.open(folder,true)
	var other_ledger := Ledger.new()
	if not t.check(other_ledger.setup(218,profile.hotel_path),"peer reads the same folder"):
		return
	profile.check_hotel(other_ledger)
	if not t.check(peer.open(profile,other_ledger),"peer opens active slot"):
		return
	var held: int = peer.hotel.take(peer.hotel.fields[0].points[0]).size()
	if not t.check(held>=1 and held<=Supplies.HANDFUL and peer.kit.count==held
			and peer.checkpoint(),"peer saves a pickup from the restored model"):
		return
	var replaced := _digests(active)
	current_scene.ledger.take(current_scene.ledger.fields[0].points[1])
	current_scene.close_game()
	if not t.check(current_scene.mode=="pause" and not current_scene.closing and current_scene.dirty and
			current_scene.pages.warned_retired(),"first window close warns about a later slot before quitting"):
		return
	t.check(_digests(active)==replaced,"window close leaves the peer checkpoint intact")
	current_scene.pages.find_child("TitleButton",true,false).pressed.emit()
	for i in 30:
		await process_frame
		if current_scene and current_scene.mode=="title":
			break
	t.check(current_scene and current_scene.mode=="title" and current_scene.ledger.bag==held and
			current_scene.journey.records.generation==peer.records.generation and _digests(active)==replaced,
			"explicit Main menu after a conflict reloads the newer slot without writing")

	if current_scene and current_scene.mode=="title" and peer.records.generation==2:
		await _waiting_title(peer,active)
	else:
		t.check(false,"peer fixture reached generation two")

func _wait_for_title(before: int) -> bool:
	for i in 30:
		await process_frame
		if current_scene and current_scene.get_instance_id()!=before and current_scene.mode=="title":
			return true
	return t.check(false,"waiting title did not refresh its copy")

func _waiting_title(peer, active: String) -> void:
	# Write only inside this test's disposable profile. A valid checksum
	# with a bad wallet must not promise a newer resumable game.
	var older = current_scene.journey
	var held: int = older.kit.count
	var lock_dir := active.path_join(".journey-publish")
	var live := lock_dir.path_join("%d-0123456789abcdef01234567"%OS.get_process_id())
	var unchanged := _digests(active)
	if not t.check(DirAccess.make_dir_recursive_absolute(live)==OK,"pause peer before publish"):
		return
	_button("ResumeButton").pressed.emit()
	var alert := current_scene.ui.find_child("CampaignError",true,false) as Label
	if not t.check(current_scene.mode=="title" and not current_scene.switching and alert!=null
			and alert.is_visible_in_tree() and alert.text.contains("retry") and current_scene.journey==older
			and _digests(active)==unchanged,"wait on title during a live publication without replacing or saving"):
		return
	if not t.check(DirAccess.remove_absolute(live)==OK and DirAccess.remove_absolute(lock_dir)==OK,
			"peer released claim"):
		return
	if not t.check(peer.hotel._commit_pickup(PackedInt32Array([4])).size()==1 and peer.checkpoint()
			and peer.records.generation==3,"same-folder peer writes generation three"):
		return
	var odd := active.path_join("journey-1.save")
	var intact := FileAccess.get_file_as_string(odd)
	var impossible: Dictionary = peer.records._read(odd)
	impossible.kit.cash += 1
	var raw := JSON.stringify(impossible,"",false,true)
	_write(odd,raw.sha256_text()+"\n"+raw)
	t.check(not older.records.current() and not older.records.superseded and older.kit.count==held,
			"an inconsistent peer wallet blocks writing without advertising a new game")
	_write(odd,intact)
	if not t.check(peer.checkpoint() and peer.records.generation==4,"peer writes generation four"):
		return
	_write(active.path_join("journey-0.save"),"interrupted")
	var files := _digests(active)
	var scene_id := current_scene.get_instance_id()
	_button("ResumeButton").pressed.emit()
	if not t.check(older.records.superseded and older.kit.count==held and older.records.generation==2,
			"bad slot zero does not hide valid newer slot one or replace the active models"):
		return
	if not await _wait_for_title(scene_id):
		return
	var loaded = current_scene.journey
	if not t.check(loaded.records.generation==3 and loaded.records.damaged and loaded.kit.count==held+1
			and _digests(active)==files,"waiting title reopens the peer survivor read-only"):
		return
	# The peer may also write between opening and confirming New Game.
	_button("StartButton").pressed.emit()
	if not t.check(current_scene.mode=="confirm_new","new-game confirmation on the recovered record"):
		return
	var copy = preload("res://game/campaign/journey.gd").new()
	var ledger := Ledger.new()
	if not t.check(ledger.setup(218,active) and copy.open(loaded.profile,ledger)
			and copy.hotel._commit_pickup(PackedInt32Array([6])).size()==1 and copy.checkpoint(),
			"peer commits while confirmation is open"):
		return
	scene_id = current_scene.get_instance_id()
	files = _digests(active)
	_button("ConfirmButton").pressed.emit()
	if not await _wait_for_title(scene_id):
		return
	t.check(current_scene.journey.kit.count==held+2 and current_scene.journey.records.generation==4
			and current_scene.ledger.save_dir==active and _digests(active)==files
			and not DirAccess.dir_exists_absolute(active.get_base_dir().path_join("00000006")),
			"refresh stale confirmation without a surprise restart")

func _busy_close(active: String) -> void:
	if not t.check(current_scene.mode=="title" and current_scene.ledger.save_dir==active
			and current_scene.journey.records.generation==4,"current profile before the blocked write"):
		return
	var claim := active.path_join(current_scene.journey.records.CLAIM)
	if not t.check(not DirAccess.dir_exists_absolute(claim) and not FileAccess.file_exists(claim),
			"only enter a vacant, disposable test path"):
		return
	_button("ResumeButton").pressed.emit()
	var old := _digests(active)
	var paper: int = current_scene.journey.kit.count
	if not t.check(current_scene.ledger._commit_pickup(PackedInt32Array([12])).size()==1,
			"first local pickup before interrupted close"):
		return
	_write(claim,"storage temporarily unavailable")
	current_scene.close_game()
	if not t.check(not current_scene.closing and current_scene.dirty and current_scene.mode=="pause"
			and current_scene.pages.warned_exit("quit") and not current_scene.pages.warned_exit("title")
			and not current_scene.pages.warned_retired() and _digests(active)==old,
			"ordinary write failure keeps the first close open and does not imply a peer save"):
		return
	current_scene._process(1.30)
	if not t.check(current_scene.dirty and current_scene.pages.warned_exit("quit") and _digests(active)==old,
			"automatic retries leave time to read the quit warning"):
		return
	current_scene.pages.find_child("TitleButton",true,false).pressed.emit()
	if not t.check(current_scene.mode=="pause" and current_scene.pages.warned_exit("title")
			and not current_scene.pages.warned_exit("quit") and _digests(active)==old,
			"a different button cannot silently discard a pickup"):
		return
	current_scene._process(1.30)
	if not t.check(current_scene.dirty and current_scene.pages.warned_exit("title") and _digests(active)==old,
			"automatic retries leave time to read the title warning"):
		return
	if not t.check(FileAccess.get_file_as_string(claim)=="storage temporarily unavailable"
			and DirAccess.remove_absolute(claim)==OK,"restore the disposable test storage"):
		return
	current_scene.pages.find_child("TitleButton",true,false).pressed.emit()
	t.check(current_scene.mode=="title" and not current_scene.dirty and _digests(active)!=old,
			"retry saves the local pickup when storage returns")
	await _title()
	if not t.check(current_scene.journey.kit.count==paper+1,"the retried pickup survives cold Resume"):
		return
	_button("ResumeButton").pressed.emit()
	old = _digests(active)
	if not t.check(current_scene.ledger._commit_pickup(PackedInt32Array([17])).size()==1,
			"second local pickup before persistent write failure"):
		return
	_write(claim,"still blocked")
	current_scene.back()
	var scene_id := current_scene.get_instance_id()
	var button := current_scene.pages.find_child("TitleButton",true,false) as Button
	button.pressed.emit()
	if not t.check(current_scene.mode=="pause" and current_scene.pages.warned_exit("title"),
			"Main menu warns first even on a persistent failure"):
		return
	current_scene._process(1.30)
	if not t.check(current_scene.dirty and current_scene.pages.warned_exit("title") and _digests(active)==old,
			"automatic retries leave time to read the title warning"):
		return
	button.pressed.emit()
	if not await _wait_for_title(scene_id):
		return
	t.check(current_scene.journey.kit.count==paper+1 and _digests(active)==old
			and FileAccess.get_file_as_string(claim)=="still blocked",
			"explicit second press discards only the unsaved pickup and reloads the real title")
