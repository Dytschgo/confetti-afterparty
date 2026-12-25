extends SceneTree
## Staged cleared contracts. Exercise the real gate callbacks, alternating saves,
## room build, existing cue bus and HUD, without requiring a desktop.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
var t := Fixture.new("skill-reveal")
var cues: Array[StringName] = []

func _initialize():
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _cue(id: StringName):
	cues.append(id)

func _open(folder: String) -> Game:
	var g := Game.new()
	g.origin_path = folder
	g.automated = true
	root.add_child(g)
	g.set_physics_process(false)
	g.sound.cue_dispatched.connect(_cue)
	return g

func _press(g: Game, method: StringName, branch: int) -> bool:
	for button: Button in g.overlay.find_children("*","Button",true,false):
		if button.disabled or not button.is_visible_in_tree():
			continue
		for hook in button.pressed.get_connections():
			var call_to: Callable = hook.callable
			if call_to.get_object()==g and call_to.get_method()==method and call_to.get_bound_arguments()==[branch]:
				button.pressed.emit()
				return true
	return false

func _layout(g: Game):
	var card := g.skill_reveal
	card.set_process(false)
	card._process(0.4)
	for frame in 4:
		await process_frame
	card._process(0.0)
	var bounds := card.get_global_rect()
	t.check(Rect2(0,0,1280,720).encloses(bounds) and bounds.end.x<420 and bounds.end.y<325,"inside upper-left safe area")
	for other: Control in [g.hud.objective_panel,g.hud.prompt_panel,g.hud.notice_panel,g.hud.progress_panel,g.hud.bag_panel]:
		t.check(not other.is_visible_in_tree() or not bounds.intersects(other.get_global_rect()),"clear of "+str(other.name))
	for child: Control in card.find_children("*","Control",true,false):
		t.check(child.mouse_filter==Control.MOUSE_FILTER_IGNORE and child.focus_mode==Control.FOCUS_NONE,"passive "+str(child.name))
		t.check(bounds.grow(1).encloses(child.get_global_rect()),"inside plate "+str(child.name))
		if child is Label:
			var width := child.get_theme_font("font").get_string_size(child.text,HORIZONTAL_ALIGNMENT_LEFT,-1,child.get_theme_font_size("font_size")).x
			t.check(width<=child.size.x+1,"untruncated "+child.text)

func _case(path: String, stage: int, branch: int, fail_write := false):
	var s := Tour.new()
	s.root = path
	s.stage = stage
	if stage == 1:
		s.skills[branch] = 1
		s.rank = 1
	elif stage == 7:
		s.skills = [2,1,1]
		s.rank = 4
	s.medals = (1<<(stage+1))-1
	s.cash = 365
	s.motor = 2
	s.removed = s.total()
	for id in s.upgrades:
		s.upgrades[id] = 1
	var f := Field.new()
	if not t.check(f.setup(s.total(),s.seed_value(),{},true,true),"base field"):
		return
	f.remaining.fill(0)
	f.live_count = 0
	f.lost_key = true
	var data := f.snapshot()
	if stage == 0:
		data.gallery_mask = 7
		s.claim_ticket.stamp(0,7)
	if not t.check(s.save(data),"isolated save"):
		return
	var g := _open(path)
	g.eye.position = g.gate.position + Vector3(0,1.64,2)
	cues.clear()
	if not t.check(g._try_gate() and _press(g,&"_confirm",branch) and g.confirming,"gate confirmation"):
		g.free()
		return
	t.check(not g.skill_reveal.visible and not cues.has(&"shop_upgrade"),"preview silent")
	if fail_write:
		# No valid transfer can start from this alternate path.
		g.origin_path = path.path_join("absent")
	if not t.check(_press(g,&"_advance",branch),"activate bound confirmation"):
		g.free()
		return
	var saved := Tour.new()
	t.check(saved.restore(path),"read committed state")
	if fail_write:
		t.check(saved.stage==stage and not g.playing and not g.skill_reveal.visible and not cues.has(&"shop_upgrade"),"failed transition has no reward")
		g.free()
		return
	t.check(g.playing and not g.overlay.visible and g.tour.stage==stage+1 and saved.stage==stage+1,"next room accepts play")
	t.check(saved.upgrades==s.upgrades and saved.medals==s.medals and saved.claim_ticket.state==s.claim_ticket.state,"retained kit, medals and claim")
	var card := g.skill_reveal
	if branch<0:
		t.check(not card.visible and not cues.has(&"shop_upgrade") and saved.cash==365 and saved.motor==2 and saved.rank==s.rank,"ordinary travel")
	else:
		var tier := int(s.skills[branch])+1
		t.check(saved.skills[branch]==tier and saved.rank==s.rank+1 and saved.cash==0 and saved.motor==0,"one promotion")
		t.check(card.visible and card.is_processing() and cues.count(&"shop_upgrade")==1,"one active receipt and one chord tone")
		t.check(card.perk.text==Tour.PERKS[branch][tier-1] and card.benefit.text==Game.BENEFITS[branch][tier-1] and Tour.BRANCHES[branch].to_upper() in card.title.text and ("%d/2"%tier) in card.title.text,"earned branch and tier")
		t.check(("Claim 101" in card.kept.text)==s.claim_ticket.stamped(),"claim shown only if stamped")
		await _layout(g)
		g._advance(branch)
		t.check(cues.count(&"shop_upgrade")==1 and g.tour.generation==saved.generation,"repeat press at spawn cannot duplicate")
		if branch == 0:
			g._menu()
			g._resume()
		elif branch == 1:
			g._begin_inspection()
			g._finish_inspection()
		elif stage == 7:
			g._load_stage()
		else:
			card._process(3.3)
		t.check(not card.visible and not card.is_processing(),"no stale award")
	g.free()
	await process_frame
	cues.clear()
	g = _open(path)
	t.check(g.playing and not g.skill_reveal.visible and not cues.has(&"shop_upgrade") and g.tour.skills==saved.skills,"restore never replays")
	g.free()

func _run():
	var base := Fixture.arg("save-dir")
	var path := base.path_join("skill-reveal")
	if not base.is_absolute_path() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	root.content_scale_size = Vector2i(1280,720)
	root.size = Vector2i(1280,720)
	for stage in [0,1]:
		set_meta("tour_settings",{"low_graphics":stage==1})
		for branch in 3:
			await _case(path.path_join("room%d-%d"%[stage,branch]),stage,branch)
	await _case(path.path_join("last"),7,2)
	await _case(path.path_join("carry"),0,-1)
	await _case(path.path_join("failed"),0,0,true)
	await create_timer(0.4).timeout
	t.finish(self)
