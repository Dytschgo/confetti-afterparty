extends "res://verify/focused/connected_effects.gd"
## A staged pre-ring kit, real campaign host, hotkeys, bag, doors and save.
## The two clears are staged. Every automatic pickup uses live paper.
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = Facts.Journey
const Cleaning = preload("res://game/campaign/cleaning_passives.gd")
const Flash = preload("res://game/campaign/cleaning_flash.gd")
const Ring = Journey.Kit.Belt.Ring

func _listen(id: StringName) -> void:
	if String(id).begins_with("passive_"):
		cues.append(id)

func _feedback(host, id: String) -> void:
	var display = host.pages.bar.cues
	var voice: AudioStreamPlayer = host.sound.passive_bank.voices.get(id)
	t.check(display.is_visible_in_tree() and display.active.has(id) and Ring.NAMES[id] in display.accessibility_name,
			id+" announces its name on activation")
	t.check(cues.count(StringName("passive_"+id))==1 and voice and voice.playing and voice.volume_db > -70 and voice.bus==&"World"
			and voice.stream.resource_path=="res://assets/audio/passives/"+id+".wav",id+" plays its own effect once")
	var before: float = display.flash(id)
	display._process(0.1)
	t.check((before==0.0 and display.flash(id)==0.0) if host._calm_effects() else (before>display.flash(id)),
			id+" follows the motion setting")

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	var args := OS.get_cmdline_user_args()
	if args.size()!=2 or "--save-dir="+path not in args or "--collection-06" not in args \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path) \
			or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("skill-cleaning")
	scene_changed.connect(func(): current_scene.set_physics_process(false))
	_run.call_deferred()

func _stage() -> bool:
	var j := Facts.open(Fixture.arg("save-dir"))
	if not j or not j.begin() or not j.kit.grant_free_upgrade("vacuum"):
		return false
	var kit := j.kit
	var belt := Journey.Kit.Belt.new()
	belt.collection = true
	for id in ["find","shock","magnet","overdrive"]:
		kit.levels[id] = 1
	kit.belt = belt
	return belt.configure(kit.levels) and belt.set_skill_level("solar_guillotine",3) \
			and Journey.Training.migrate(kit,j._stamps(),{}) and belt.find_phase()==3 and j.checkpoint()

func _run() -> void:
	if t.check(_stage(),"stage an imported kit with all six pairs"):
		change_scene_to_file("res://main.tscn")
		await scene_changed
		await process_frame
		if _choose(current_scene.ui,"ResumeButton") and _hotel():
			if _cross(current_scene) and _cross(current_scene) and await _arrive("res://game/scale/grand_tour.tscn"):
				await _hall()
	t.check(finished_route,"tested automatic contacts on both sides of the hotel doors")
	if current_scene:
		current_scene.process_mode = Node.PROCESS_MODE_DISABLED
		for player: AudioStreamPlayer in current_scene.find_children("*","AudioStreamPlayer",true,false):
			player.stop()
		current_scene.queue_free()
	await process_frame
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)

func _hotel() -> bool:
	var h = current_scene
	var j: Journey = h.journey
	var k := j.kit
	var l := j.hotel
	var field: Journey.Paper = l.fields[0]
	h.sound.cue_dispatched.connect(_listen)
	if not t.check(k.belt.find_phase()==3 and k.belt.equipped_ids()==["","",""],"cold Resume carries all pairs with empty sockets"):
		return false
	l.position = Vector3.ZERO
	h.update_pose()
	var left := field.left
	_tap(KEY_Q)
	_tap(KEY_C)
	_tap(KEY_X)
	t.check(left==field.left and not k.count and k.belt.ready("shock"),"empty keys never cast automatic passives")
	_tap(KEY_F)
	var after := k.count
	t.check(h.scan.visible and after>0 and after==left-field.left and after<=k.capacity(),"Afterglow scans and makes one legal pickup")
	k.unload()
	_tap(KEY_F)
	t.check(k.count==0 and field.left==left-after,"repeated F cannot harvest while the marks are visible")
	h.scan.clear()
	_tap(KEY_F)
	t.check(h.scan.visible and not k.count and k.belt.effects.sweep_wait>0.0,"dismissing markers cannot refresh the sweep")
	t.check(j.checkpoint(),"save the eight-second pickup timer")
	var resume := Facts.open(Fixture.arg("save-dir"))
	t.check(resume and resume.kit.belt.effects.sweep_wait==k.belt.effects.sweep_wait,"reloading preserves the sweep timer")
	h.scan.advance(8.1)
	k.belt.tick(8.1)
	t.check(k.belt.effects.sweep_wait==0.0,"a new scan can sweep after eight seconds")
	t.check(cues.is_empty() and h.pages.bar.cues.active.is_empty(),"empty keys and Afterglow do not announce a passive")
	var caught := false
	for p in field.points:
		if p.length_squared()>16.0 or not field.has_exposed(p,l.radius(),false,l.loose_exclusion(),h.camera.global_position):
			continue
		left = field.left
		h.collect(p)
		if k.count>0:
			caught = true
			t.check(k.count==left-field.left and not k.belt.ready("shock") and k.count<=k.capacity(),
					"an ordinary vacuum hit triggers a capacity-limited Shockwave")
			break
	t.check(caught,"live hotel pulse")
	_check_burst(h,"shock")
	k.unload()
	for id in ["supernova","disco_ball"]:
		k.belt.tick(0.5)
		left = field.left
		var n: int = h._smart_sweep_hotel(k.power())
		t.check(n>0 and n==left-field.left and n==k.count and not k.belt.ready(id),"independent "+id+" deposits exactly its own paper")
		_check_burst(h,id)
		k.unload()
	var display = h.pages.bar.cues
	t.check(display.active.size()==3 and cues.size()==3,"three rapid pickups keep all three names")
	display._process(display.LIFE)
	t.check(display.active.is_empty() and display.accessibility_name.is_empty(),"brief names expire before the cooldowns")
	k.belt.tick(h.pages.bar.SHOWN)
	h.pages.update_strip(true)
	h.pages.bar._process(0.06)
	h.pages.update_strip(true)
	t.check(not h.pages.bar.is_visible_in_tree() and h.pages.bar.accessibility_name.is_empty(),
			"empty shelf clears after the last automatic hit, even during cooldown")
	k.belt.tick(100.0)
	var eye: Vector3 = h.camera.global_position
	var point := Vector2.INF
	for i in 64:
		var p := Vector2.from_angle(i*TAU/64.0)*3.8
		if not field.has_exposed(p,l.radius(),false,l.loose_exclusion(),eye) \
				and field.has_exposed(p,l.radius()+Journey.Kit.Belt.Passives.EXTRA_REACH,false,l.loose_exclusion(),eye):
			point = p
			break
	if t.check(point.is_finite(),"an exposed pile just outside the stock brush"):
		l.settings.reduce_motion = true
		var widened: PackedInt32Array = h._take_aimed(point,eye)
		_feedback(h,"magnet")
		t.check(display.active.get("magnet",{}).get("still",false),"reduced motion keeps a static Magnet cue")
		l.settings.reduce_motion = false
		t.check(widened.size()>0 and k.belt.radius_bonus()>0.0 and not k.belt.ready("magnet"),
				"Magnet starts only on a real wider pickup")
		var bar = h.pages.bar
		bar._process(0.06)
		t.check(bar.is_visible_in_tree() and bar._passives==[["magnet",1.0,12]]
				and bar.accessibility_name=="Magnet active","Magnet wakes the hidden shelf")
		_tap(KEY_ESCAPE)
		t.check(h.pages.mode=="pause" and display.active.is_empty() and not h.sound.passive_bank.voices["magnet"].playing,
				"pause dismisses live names and sound")
		_tap(KEY_ESCAPE)
		t.check(display.active.is_empty() and cues.size()==4,"resume does not replay Magnet")
		k.belt.tick(6.0)
		bar._process(0.06)
		t.check(bar._passives==[["magnet",0.5,6]],"Magnet's ring and countdown drain together")
		k.belt.tick(6.0)
		bar._process(0.06)
		t.check(not bar.is_visible_in_tree() and bar._passives.is_empty(),"Magnet clears on expiry")
	k.unload()
	t.check(j.finish_autosave(),"hotel automatic pickups finish saving")
	return true

func _check_burst(h, id: String) -> void:
	_feedback(h,id)
	var bar = h.pages.bar
	h.pages.update_strip(true)
	bar._process(0.06)
	t.check(bar.is_visible_in_tree() and [id,1.0,0] in bar._passives
			and Journey.Kit.Belt.Ring.NAMES[id]+" active" in bar.accessibility_name,
			id+" appears on the live HUD with all three sockets empty")
	for flash in h.get_children():
		if flash is Flash and flash._id==id:
			var before: AABB = flash.mesh.get_aabb()
			flash._process(Flash.LIFE*0.5)
			t.check(before.has_surface() and flash.mesh.get_aabb()!=before and not flash.is_queued_for_deletion(),
					id+" expands during its burst")
			flash._process(Flash.LIFE*0.5)
			t.check(flash.is_queued_for_deletion(),id+" expires after its burst")
			return
	t.check(false,id+" created a cleaning flash")

func _hall() -> void:
	var g = current_scene
	var j: Journey = g.journey
	var k := j.kit
	var f: Journey.Field = g.field
	cues.clear()
	g.sound.cue_dispatched.connect(_listen)
	t.check(g.playing and not g.scan.visible and k.belt.find_phase()==3,"hall inherits the build, not old markers")
	t.check(g.pages.bar.cues.active.is_empty() and g.sound.passive_bank.voices.values().all(func(v): return not v.playing),
			"carried cooldowns stay silent when entering the hall")
	var point: Vector3 = f.nearest(g.eye.position)
	g.eye.position = point+Vector3.UP*1.64
	g.eye.rotation = Vector3(-PI*0.5,0,0)
	var left := f.live_count
	_tap(KEY_F)
	t.check(g.scan.visible and k.count>0 and k.count==left-f.live_count and j.tour.removed==k.count,
			"Afterglow uses the hall's counted inventory and renderer")
	k.unload()
	left = f.live_count
	var hit: int = g._sweep(false)
	t.check(hit>0 and k.count>hit and not k.belt.ready("shock") and k.count==left-f.live_count,
			"real hall vacuum and automatic Shockwave agree with the field")
	_feedback(g,"shock")
	for id in ["supernova","disco_ball"]:
		k.unload()
		k.belt.tick(0.5)
		left = f.live_count
		var n: int = g._smart_sweep(k.power())
		t.check(n>0 and k.count==n and n==left-f.live_count and not k.belt.ready(id),"live hall "+id+" commits every hop once")
		_feedback(g,id)
	for i in 3:
		k.unload()
		g.eye.position = f.nearest(g.eye.position)+Vector3.UP*1.64
		t.check(g._sweep(false)>0,"productive hall pull %d"%(i+1))
	_feedback(g,"overdrive")
	t.check(k.belt.equip(0,"annihilator") and k.belt.equip(1,"prism_ricochet")
			and k.belt.activate_skill("annihilator") and k.belt.activate_skill("prism_ricochet"),"two equipped skills begin recovery")
	k.belt.tick(0.05)
	_feedback(g,"time_warp")
	# A first Garden ride can ready Shockwave while its earlier name is still up.
	k.unload()
	k.belt.tick(Cleaning.LOOK_AGAIN)
	t.check(k.belt.grant_garden() and g._smart_sweep(k.power())>0 and not k.belt.ready("shock")
			and g.pages.bar.cues.active.get("shock",{}).get("age",-1.0)==0.0
			and cues.count(&"passive_shock")==2,"Garden restarts the name and sound once: %s" % [cues])
	k.unload()
	k.belt.tick(100.0)
	g.pages.bar.cues._process(g.pages.bar.cues.LIFE)
	t.check(k.deposit(k.capacity()),"fill the test bag")
	left = f.live_count
	t.check(not g._smart_sweep(k.power()) and k.belt.ready("shock") and f.live_count==left,
			"a full bag never consumes a ready sweep")
	t.check(cues.size()==6 and g.pages.bar.cues.active.is_empty(),"a full bag stays quiet")
	k.unload()
	t.check(g._smart_sweep(k.power())>0 and g._checkpoint(),"save a real hall sweep")
	var disk := Facts.open(Fixture.arg("save-dir"))
	t.check(disk!=null and disk.current==2 and disk.tour.removed==f.total-f.live_count and disk.kit.count==k.count
			and not disk.kit.belt.ready("shock"),"cold restore includes every hop, the bag and the cooldown")
	for flash in g.get_children():
		if flash is Flash:
			flash._process(1.0)
	await process_frame
	finished_route = true
