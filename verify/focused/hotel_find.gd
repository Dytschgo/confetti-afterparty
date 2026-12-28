extends "res://verify/focused/connected_effects.gd"
## Reuse the headless, Dummy, nonexistent absolute --save-dir guard and input helpers.
## Stage five hand bags, a Lobby clear, a settled fan state, one surviving lane ID,
## and a door stance. No grant of Find, slot, cash or travel. No footage proof.
const TITLE := "res://main.tscn"

func _initialize() -> void:
	scene_changed.connect(func(): current_scene.set_physics_process(false))
	if not Fixture.flag("collection-06"):
		t = Fixture.new("hotel-find")
		super._initialize()
		return
	var path := Fixture.arg("save-dir")
	if OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path,"--collection-06"]) \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path) \
			or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("collection-find")
	_run.call_deferred()


func _run() -> void:
	await _load_title()
	t.check(await _find_route(),"completed Find return, second entry and fresh start")
	if current_scene:
		current_scene.process_mode = Node.PROCESS_MODE_DISABLED
		for player: AudioStreamPlayer in current_scene.find_children("*","AudioStreamPlayer",true,false):
			player.stop()
		current_scene.queue_free()
	await process_frame
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)


func _load_title() -> void:
	change_scene_to_file(TITLE)
	await scene_changed
	await process_frame
	await process_frame


func _find_route() -> bool:
	var h = current_scene
	if not _choose(h.ui,"StartButton"):
		return false
	var l = h.ledger
	var k = h.journey.kit
	var fresh_belt: Dictionary = k.belt.snapshot().duplicate(true)
	var initial := fresh_belt
	var starter := Fixture.flag("collection-06")
	_tap(KEY_F)
	if starter:
		t.check(not k.level("find") and not k.cash and h.journey.skill_points()==2 and not k.level("vacuum")
				and not h.scan.visible, "Find starts locked with two SP available before the first pickup")
		_tap(KEY_B)
		var shop = h.pages.shop
		if not _choose(shop,"SkillTreeTab"):
			return false
		t.check(shop.find_child("AbilitiesTab",true,false)==null and shop._tree.selected=="find"
				and shop._tree.state("find")=="ready" and not h.scan.visible, "the tree starts on affordable Find")
		shop.train("shock")
		t.check(not k.level("shock") and not k.cash and h.journey.skill_points()==2
				and k.belt.snapshot()==initial,"a locked purchase cannot spend or bind")
		shop._tree.select("find")
		shop._tree.train_button.pressed.emit()
		t.check(k.level("find")==1 and h.journey.skill_points()==1 and not k.cash
				and k.belt.equipped_ids()==["","",""],"train Find for one SP before owning the vacuum")
		initial = k.belt.snapshot().duplicate(true)
		_tap(KEY_B)
		if not t.check(h.mode=="play","B closes the tree"):
			return false
		_tap(KEY_F)
		t.check(h.scan.visible and h.scan.multimesh.visible_instance_count==l.fields[0].left,
				"F marks the full opening Lobby without cash or vacuum")
	else:
		t.check(not k.level("find") and not h.scan.visible,"classic Lobby Find absent before buying")
	for i in 5:
		var ids := PackedInt32Array(range(i*18,(i+1)*18))
		if not t.check(l._commit_pickup(ids).size()==18 and l.begin_unload() and l.step_unload(3.0,true)==18,
				"stage Lobby hand-bag sale %d"%(i+1)):
			return false
	h.rebuild_paper()
	var earned: int = k.cash
	_tap(KEY_B)
	if starter:
		if not _choose(h.pages.shop,"SkillTreeTab") or not _choose(h.pages.shop,"Node_find"):
			return false
	elif not _choose(h.pages.shop,"AbilitiesTab") or not _choose(h.pages.shop,"Buy_find"):
		return false
	_tap(KEY_B)
	h._process(0.05)
	t.check(k.level("find")==1 and k.cash==(earned if starter else 45) and not k.level("vacuum")
			and k.belt.snapshot()==initial and not h.pages.bar.is_visible_in_tree(),
			"Find uses no belt slot and charges only in the classic shop")
	_tap(KEY_F)
	t.check(h.scan.visible and h.scan.multimesh.visible_instance_count==l.fields[0].left,
			"Lobby marks survivors only after the staged sales")
	if not _cross(h):
		return false
	if not t.check(h.journey.current==1 and k.level("find")==1 and not h.scan.visible,
			"After Hours inherits ownership, never the Lobby markers"):
		return false
	_tap(KEY_F)
	t.check(h.scan.visible and h.scan.multimesh.visible_instance_count==l.fields[1].left,
			"After Hours F works before fan and before reload")
	# Clear the first activation through an actual pause before staging the late mask.
	_tap(KEY_ESCAPE)
	_tap(KEY_ESCAPE)
	var f = l.fields[1]
	var last: int = f.pile_begin+88
	var alive := PackedByteArray()
	alive.resize(f.points.size())
	alive[last] = 1
	f.restore(alive)
	if not t.check(h.mode=="play" and not h.scan.visible and h.journey.earn("skate")
			and h.journey.earn("remote") and l.fan_on(),"stage one settled fan-lane survivor"):
		return false
	h.rebuild_paper()
	h.update_signs()
	var cash: int = k.cash
	_tap(KEY_F)
	h.checkpoint()
	if not t.check(not h.dirty and h.scan.visible and h.scan.multimesh.visible_instance_count==1
			and not has_meta("journey_session"),"checkpoint one active club marker without session handoff"):
		return false
	await _load_title()
	h = current_scene
	if not _choose(h.ui,"ResumeButton"):
		return false
	if not t.check(h.journey.kit!=k and h.journey.current==1 and h.ledger.room==1
			and h.journey.kit.level("find")==1 and h.journey.kit.cash==cash
			and h.ledger.fan and h.ledger.fields[1].left==1 and h.ledger.fields[1].alive[last]
			and not h.scan.visible,"cold After Hours Resume keeps Find and the live ID with no active scan"):
		return false
	k = h.journey.kit
	l = h.ledger
	var pose: Transform3D = h.camera.global_transform
	var expected: Vector2 = l.fields[1].points[last]
	_edge(KEY_F)
	if not t.check(h.scan.visible and h.scan.multimesh.visible_instance_count==1,
			"one press after cold Resume marks just the one live scrap"):
		_edge(KEY_F,false)
		return false
	# Dummy has no renderer buffer on some builds. Assert the source independently.
	t.check(h.scan._papers==l.fields[1] and h.scan._live==1 and l.fields[1].alive==alive
			and expected.is_equal_approx(l.fields[1].lane_destination(last)),
			"Find binds the current settled lane survivor, not the old pile")
	if not h.scan.multimesh.buffer.is_empty():
		var mark: Vector3 = h.scan.multimesh.get_instance_transform(0).origin
		t.check(Vector2(mark.x,mark.z).distance_to(expected)<0.001 and mark.y>0.0,
				"readable marker transform agrees with the settled address")
	else:
		print("Hotel Find: Dummy exposes no marker transform readback")
	for i in 79:
		h._physics_process(0.1)
		if i%10==5:
			_edge(KEY_F,true,true)
	t.check(h.scan.visible,"held Find remains at 7.9 seconds")
	h._physics_process(0.11)
	_edge(KEY_F,true,true)
	_edge(KEY_F,false)
	t.check(not h.scan.visible and h.scan.multimesh.visible_instance_count==0
			and h.camera.global_transform.is_equal_approx(pose)
			and k.count==0 and k.cash==cash and l.fields[1].alive==alive and k.belt.snapshot()==initial,
			"held F and repeat events do not extend eight seconds, rotate, pick up, charge or spend")
	t.check(h.context_text().begins_with("F"),"last club survivor offers F again after expiry away from the door")
	var door = h.venue.doors.back
	var at: Vector2 = door.approach()
	l.position = Vector3(at.x,0,at.y)
	l.yaw = door.rotation.y
	l.pitch = 0.0
	h.update_pose()
	var prompt: String = h.context_text()
	t.check(prompt.begins_with("E") and prompt.contains(door.destination),
			"return door outranks the last-scrap F reminder")
	_tap(KEY_F)
	t.check(h.scan.visible and h.context_text()==prompt,"door prompt survives a fresh Find press")
	_tap(KEY_E)
	if not t.check(h.mode=="door" and h.door_target==0 and not h.scan.visible,
			"E opens the Lobby return and dismisses the scan") or not _choose(h.pages.menus,"TravelButton"):
		return false
	_tap(KEY_F)
	t.check(h.journey.current==0 and k.level("find")==1 and l.fields[0].left==0
			and not h.scan.visible,"cleared Lobby has no phantom After Hours marker")
	door = h.venue.doors.forward
	at = door.approach()
	l.position = Vector3(at.x,0,at.y)
	l.yaw = door.rotation.y
	l.pitch = 0.0
	h.update_pose()
	_tap(KEY_E)
	if not _choose(h.pages.menus,"TravelButton"):
		return false
	_tap(KEY_F)
	t.check(h.journey.current==1 and h.scan.visible and h.scan.multimesh.visible_instance_count==1
			and k.level("find")==1 and k.belt.snapshot()==initial and k.cash==cash,
			"second club entry retains the same utility, survivor and wallet")
	await _load_title()
	h = current_scene
	var old_dir: String = h.ledger.save_dir
	if not _choose(h.ui,"StartButton") or not _choose(h.ui,"ConfirmButton"):
		return false
	for i in 24:
		await process_frame
		if current_scene and current_scene.mode=="play" and current_scene.started:
			var fresh = current_scene
			_tap(KEY_F)
			t.check(fresh.journey.current==0 and fresh.ledger.save_dir!=old_dir and fresh.journey.kit!=k,
					"confirmed New Game starts a separate Lobby run")
			t.check(not fresh.journey.kit.level("find") and not fresh.scan.visible
					and fresh.scan.multimesh.visible_instance_count==0,"New Game F stays locked before training")
			if starter:
				var rewards: Dictionary = fresh.journey.skill_rewards()
				t.check(rewards.start==2 and rewards.sets==2 and rewards.earned==4 and not rewards.spent,
						"New Game keeps the Skate and Remote set alongside the two starting SP")
			return t.check(fresh.journey.kit.belt.snapshot()==fresh_belt,
					"New Game has the original untrained belt")
	return t.check(false,"fresh game did not enter play")
