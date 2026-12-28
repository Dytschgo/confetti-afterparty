extends SceneTree
## Time the work performed on each loading frame separately from the first
## live frames. Run windowed with --disable-vsync to include rendering.
## Default is the fully equipped campaign. --kit=empty, --kit=sample and
## --kit=all exercise an empty belt, the legacy belt and every practice cast.
const Boss = preload("res://game/factory/boss/boss_scene.gd")
const Belt = preload("res://game/campaign/ability_belt.gd")
const Pace = preload("res://verify/focused/boss_pace.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("boss-entry")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if Fixture.flag("cancel"):
		_cancel_load()
		t.finish(self)
		return
	var boss := Boss.new()
	boss.configure(0, Fixture.flag("low"), false)
	var kit := Fixture.arg("kit")
	if kit.is_empty():
		kit = "ring"
	if kit == "ring":
		boss.bring_belt(Pace.make_belt("full"))
	elif kit in ["sample", "empty"]:
		var belt := Belt.new()
		belt.collection = true
		if kit == "sample":
			belt.configure({"shock": 1, "overdrive": 6, "magnet": 1})
			belt.set_skill_level("annihilator", 3)
			belt.set_skill_level("chrono_singularity", 2)
			belt.equip(0, "annihilator")
			belt.equip(1, "chrono_singularity")
			belt.equip(2, "overdrive")
			belt.training = {"annihilator":1, "shock":1, "magnet":1, "overdrive":1}
		boss.bring_belt(belt)
	boss.staged = true
	var request := Time.get_ticks_usec()
	root.add_child(boss)
	print("ENTRY requests %.2f" % [(Time.get_ticks_usec()-request)/1000.0])
	boss.set_process(false)
	var worst := 0
	while not boss.prepared():
		var label: StringName = boss._build_jobs[0].get_method()
		var start := Time.get_ticks_usec()
		boss.prepare_next()
		var work := Time.get_ticks_usec() - start
		await process_frame
		print("ENTRY %s cpu %.2f frame %.2f" % [label, work / 1000.0, (Time.get_ticks_usec() - start) / 1000.0])
	t.check(not boss._built and not boss._audio._music.playing, "no score or input before the reveal")
	t.check(boss._asset_job == -1, "loading finished before the first attempt")
	t.check(boss._arena._built and boss._rig._built and boss._rig._legs.size() == 2
			and boss._rig._forearms.size() == 2 and not is_instance_valid(boss._rig._limb_art),
			"the staged duelist has both arms and legs and released the source model")
	t.check(not boss._rig._wings.visible and boss._ultras._pool.values().all(func(vfx: Node3D) -> bool: return not vfx.visible),
			"the entrance does not show wings or effects from a rehearsal")
	t.check(not boss._hud.visible and boss._hud.layer == Boss.Hud.FIGHT_LAYER and boss._hud._view.is_empty(),
			"rehearsal leaves no HUD or stale ammo feedback on the loading card")
	if kit == "ring":
		t.check(boss._ultras._pool.keys() == Pace.ACTIVE_SLOTS and boss._loadout.passives == Pace.PASSIVE_SLOTS,
				"only the three equipped Ultras and two passives cross into the arena")
		for id: String in Pace.ACTIVE_SLOTS + Pace.PASSIVE_SLOTS:
			t.check(ResourceLoader.has_cached(Boss.Hud.Glow.A.DIR + "skill_" + id + ".png"),
					"staged skill art before reveal: " + id)
	elif kit == "sample":
		t.check(boss._ultras._pool.keys() == ["annihilator", "chrono_singularity"], "only equipped casts were staged")
	elif kit == "empty":
		t.check(boss._ultras._pool.is_empty(), "no unearned casts were staged")
	var start := Time.get_ticks_usec()
	boss.start_encounter()
	print("ENTRY reveal %.2f" % [(Time.get_ticks_usec() - start) / 1000.0])
	t.check(boss._audio._stinger.playing, "the entrance cue starts at the reveal")
	for i in 210:
		start = Time.get_ticks_usec()
		boss.step(1.0 / 60.0)
		var cpu := Time.get_ticks_usec() - start
		await process_frame
		var elapsed := Time.get_ticks_usec() - start
		if elapsed > worst:
			worst = elapsed
			print("WORST frame %d %.2f (step %.2f)" % [i, worst / 1000.0, cpu / 1000.0])
		if i in [72, 205] and Fixture.flag("capture") and DisplayServer.get_name() != "headless":
			var path := Fixture.arg("out").path_join("entry-%d.png" % i)
			t.check(root.get_texture().get_image().save_png(path) == OK, "capture staged entrance")
	t.check(boss._audio._music.playing and boss._state == Boss.FIGHT, "the score takes over in combat")
	# A timer in simulated seconds can expire before the mixer processes
	# even one stop. Observe the playbacks without keeping them alive.
	var pending: Array[WeakRef] = []
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for player in boss.find_children("*", kind, true, false):
			if player.has_stream_playback():
				pending.append(weakref(player.get_stream_playback()))
	boss._audio.stop_all()
	boss.free()
	var deadline := Time.get_ticks_msec() + 4000
	var playing := func(ref: WeakRef) -> bool: return ref.get_ref() != null
	while pending.any(playing) and Time.get_ticks_msec() < deadline:
		await process_frame
	t.check(not pending.any(playing), "mixer released the entrance, voice and music playbacks")
	await process_frame
	_cancel_load(true)
	t.finish(self)


func _cancel_load(during_assembly := false) -> void:
	var next := Boss.new()
	next.bring_belt(Pace.make_belt("full"))
	next.staged = true
	root.add_child(next)
	t.check(next._asset_job != -1 and not next._built, "the fight can be left while it is loading")
	var source: WeakRef
	if during_assembly:
		while not next.prepared() and not (next._rig and is_instance_valid(next._rig._limb_art)):
			next.prepare_next()
		if next._rig and is_instance_valid(next._rig._limb_art):
			source = weakref(next._rig._limb_art)
	root.remove_child(next)
	t.check(next._asset_job == -1 and not next._built, "leaving the loading card joins the reader without starting combat")
	next.free()
	if during_assembly:
		t.check(source != null and source.get_ref() == null, "aborted assembly releases its temporary limb model")
