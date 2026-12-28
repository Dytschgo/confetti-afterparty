extends "res://verify/focused/connected_restart.gd"
## The last Ballroom handoff crosses one million before any save or second tick.
const STEP := 1.0 / 60.0
const Counts = preload("res://ui/shift_counts.gd")

func _initialize() -> void:
	t = Fixture.new("same-draw")
	path = Fixture.arg("save-dir")
	var args := PackedStringArray(["--save-dir="+path])
	if Fixture.flag("next-step"):
		args.append("--next-step")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or OS.get_cmdline_user_args()!=args or not path.is_absolute_path() \
			or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_trial.call_deferred()

func _stage() -> bool:
	if not _open() or not j.begin() or not _hotel():
		return false
	var floor := Field.new()
	if not floor.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	while lifetime < 999999:
		if not _lot(floor,mini(j.kit.capacity(),999999-lifetime)) or j.tour.unload()<=0:
			return false
	return j.checkpoint(floor.snapshot()) and _open()

func _trial() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_stage(),"earned 999,999 from both hotel rooms and Ballroom, no held units"):
		t.check(await _probe(),"real pickup followed by checkpoint, cold title and Resume")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func _line_up(g) -> bool:
	# Only the sightline is staged. Respect field furniture redirects.
	var f: Field = g.field
	for c in Field.CELLS:
		if not f.remaining[c]:
			continue
		var target: Vector2 = f.centers[c]
		var at := target + target.direction_to(Vector2.ZERO) * 1.1
		if at.x>10.0 or not g.room.contains_player(at) or not g.station.can_walk(at):
			continue
		g.eye.position = Vector3(at.x,1.64+f.footing(at),at.y)
		g.eye.look_at(Vector3(target.x,f.height(target),target.y))
		if f.aim(g.eye.position,-g.eye.basis.z,g._base_reach(false)).is_finite():
			return true
	return false

func _probe() -> bool:
	if not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	var g = current_scene
	var live: Journey = g.journey
	if not t.check(live.current==2 and live.milestone.lifetime==999999 and live.kit.count==0 and g.field.live_count==1901 and _line_up(g),"armed threshold, reticle hits real paper"):
		return false
	var generation: int = live.records.generation
	var initial: int = live.removed()
	var clock: float = live.pace().seconds
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = root.get_visible_rect().size/2
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		Input.parse_input_event(click)
		Input.flush_buffered_events()
	g._physics_process(STEP)
	var taken: int = live.kit.count
	if not t.check(taken>0 and taken<1901 and g.field.live_count==1901-taken and live.removed()==initial+taken and g.dirty and live.records.generation==generation,"one uncheckpointed, non-final LMB pulse"):
		return false
	lifetime += taken
	var value := live.kit.pending()
	var money := live.kit.cash
	t.check(g.hud.bag_value.text==Counts.pair(taken,live.kit.capacity(),true) and g.hud.cleaned_value.text==Counts.pair(initial+taken,1000000),"room and bag HUD agree on that pulse")
	t.check(live.milestone.lifetime==lifetime,"lifetime counted on the pickup tick")
	t.check(live.pace().removed==initial+taken,"room graph credited in current bin")
	t.check(is_equal_approx(live.pace().seconds,clock+STEP),"clock advanced once")
	if Fixture.flag("next-step"):
		g._physics_process(STEP)
		t.check(live.milestone.lifetime==lifetime and live.pace().removed==live.removed() and live.kit.count==taken,"next idle tick leaves initial award unchanged")
	# No await here. Esc must reconcile totals even before the next simulation step.
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	g._input(esc)
	esc.pressed = false
	g._input(esc)
	if not t.check(g.pages.mode=="pause" and not g.save_failed and live.records.generation>generation and live.milestone.lifetime==lifetime and live.pace().removed==initial+taken,"pause immediately commits exactly the live count"):
		return false
	if not t.check(g.link.checkpoint() and live.milestone.lifetime==lifetime,"duplicate checkpoint adds nothing"):
		return false
	if not await _choose(g.pages.menus,"TitleButton") or not await _arrive(HOTEL_SCENE) or not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	var reopened: Journey = current_scene.journey
	return t.check(reopened!=live and reopened.current==2 and reopened.kit.cash==money and reopened.kit.count==taken and reopened.kit.pending()==value and reopened.removed()==initial+taken and reopened.pace().removed==initial+taken and reopened.milestone.lifetime==lifetime,"cold scene Resume preserves sale value and the exact count")
