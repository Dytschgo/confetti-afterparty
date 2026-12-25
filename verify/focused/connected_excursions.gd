extends "res://verify/focused/connected_restart.gd"
## Stage only equipment, venue and approach poses. Use real keyboard edges
## in the connected scene, with deterministic ticks between key presses.
var g

func _initialize() -> void:
	t = Fixture.new("connected-excursions")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]) \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_excursions.call_deferred()

func _excursions() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_open() and j.begin(),"disposable journey"):
		if t.check(await _venue(5),"Resume at Aurora"):
			t.check(await _ice(),"wind expedition via E")
		if t.check(await _venue(7),"Resume at Tidal"):
			t.check(await _maintenance(),"full bag, station and service choices")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	# The Dummy mixer drains on the host clock, even under fixed simulation.
	var drained := Time.get_ticks_msec()+430
	while Time.get_ticks_msec()<drained:
		await process_frame
		OS.delay_msec(8)
	t.finish(self)

func _venue(stage: int) -> bool:
	j.kit.levels.vacuum = 1
	j.kit.levels.motor = 3 + stage
	j.kit.levels.shock = 1
	j.kit.levels.overdrive = 1
	j.kit.levels.magnet = 1
	if not j.kit.belt.configure(j.kit.levels):
		return false
	j.kit.serviced = true
	j.previous = stage + 1
	j.visited |= 1 << (stage + 2)
	j._select(stage + 2)
	if not j.checkpoint() or not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	g = current_scene
	j = g.journey
	g.set_physics_process(false)
	g._physics_process(1.0/60)
	return g.playing and not g.save_failed and j.current == stage+2

func _ice() -> bool:
	var p = g.polar
	g.eye.position = Vector3(3.71,1.64,7.5)
	g.eye.look_at(p.entry_label.global_position)
	g._update_hud()
	if not t.check(p.entry_label.visible and p.entry_label.text=="ARCTIC PASSAGE","distant passage sign"):
		return false
	g.eye.position = Vector3(3.71,1.64,8.45)
	g.eye.look_at(Vector3(4,1.87,10.2))
	var basis: Basis = g.eye.basis
	var seconds := j.pace().seconds
	g._update_hud()
	if not t.check(g.link.prompt()=="E  Arctic Shelf" and not p.entry_label.visible
			and p.entry_label.get_parent_node_3d().is_visible_in_tree() and g.eye.basis.is_equal_approx(basis),"HUD replaces only the near lettering"):
		return false
	g.eye.position.z = 7.5
	g._update_hud()
	if not t.check(p.entry_label.visible,"backing out restores the sign"):
		return false
	g.eye.position.z = 8.45
	g._update_hud()
	if not t.check(not p.entry_label.visible,"approach hides lettering again"):
		return false
	await _tap(KEY_E)
	if not t.check(p.outside and g.eye.basis.is_equal_approx(basis),"shelf entry leaves aim alone"):
		return false
	g.eye.position = p.ORIGIN + Vector3(0,1.64,8)
	await _tap(KEY_E)
	if not await _inactive():
		return false
	if not t.check(g.link.prompt().is_empty() and p.outside and not p.charged,"no remote action away from mast"):
		return false
	g.eye.position = p.ORIGIN + Vector3(p.WEATHER.x,1.64,p.WEATHER.y+1.9)
	if not t.check("Collect wind" in g.link.prompt(),"at mast"):
		return false
	await _tap(KEY_E)
	if not t.check(p.charged and g.link.prompt().is_empty() and "inside" in g.link.goal(),"wind stored once"):
		return false
	g.eye.position = p.ORIGIN + Vector3(p.HOME.x,1.64,p.HOME.y+0.45)
	g.eye.rotation = Vector3(-0.31,2.9,0)
	basis = g.eye.basis
	for i in 60:
		g._physics_process(1.0/60)
	if not t.check(p.crossed(g.eye.position) and p.outside and g.link.prompt()=="E  Return inside"
			and is_equal_approx(j.pace().seconds,seconds),"automatic crossing is disabled and the main clock pauses"):
		return false
	await _tap(KEY_E)
	if not t.check(not p.outside and p.seconds>59 and g.eye.basis.is_equal_approx(basis),"E returns with wind and preserves look direction"):
		return false
	g._physics_process(1.0/60)
	return t.check(j.pace().seconds>seconds and p.seconds<60 and p.entry_label.visible,"clocks and distant passage sign resume in the hall")

func _inactive() -> bool:
	for key in [KEY_X,KEY_C]:
		await _tap(key)
	return t.check(j.kit.belt.ready("overdrive") and j.kit.belt.ready("magnet")
			and "main floor" in g.notice,"cannot spend C/X on a detached job")

func _maintenance() -> bool:
	var s = g.service
	var n := j.kit.capacity()
	cursor = 0
	lifetime = j.milestone.lifetime
	if not t.check(_lot(g.field,n) and j.kit.belt.grant_shock() and g.link.checkpoint(),"staged full main bin, ready Q"):
		return false
	var cash := j.kit.cash
	var seconds := j.pace().seconds
	var bin_due := j.kit.pending()
	g.eye.position = Vector3(0,1.64,8.3)
	g.eye.look_at(g.station.slot)
	if not t.check(g._near_station() and g._service_dock() and g.link.prompt()=="E  Unload","slot selects sale"):
		return false
	g.eye.look_at(g.service_beacon.aim_point())
	if not t.check(g.link.prompt()=="E  "+s.title,"turning to the actual sign selects boarding with the same cargo"):
		return false
	var pose: Transform3D = g.eye.transform
	await _tap(KEY_E)
	if not t.check(s.inside and g.eye.basis.is_equal_approx(pose.basis)
			and j.kit.count==n and j.kit.cash==cash and j.kit.pending()==bin_due,"no camera turn or sale when boarding") or not await _inactive():
		return false
	var entry: Vector3 = g.eye.position
	for i in 60:
		g._physics_process(1.0/60)
	if not t.check(is_equal_approx(seconds,j.pace().seconds) and g._can_draw_paper()
			and str(s.SIZE) in g.hud.gate_label.text,"service-specific local cap, no hall time"):
		return false
	for i in 3:
		g.eye.position = s.OFFSET + Vector3(s.sites[i].x,1.64,s.sites[i].y+0.32)
		g.eye.look_at(s.point(i))
		if not t.check(s.target(g.eye,g._brush_reach(false))==i,"aim at a live maintenance pile"):
			return false
		if i==0:
			await _tap(KEY_Q)
			if not t.check(s.live[0]==0 and not j.kit.belt.ready("shock") and j.pace().shock_uses==1
					and j.pace().shock_times()==[int(round(seconds*1000000))] and g.pages.receipt.pending_delta==0,"Q clears one site only, without consuming cargo space"):
				return false
		else:
			for k in 24:
				if s.live[i] and not g._sweep(false):
					return t.check(false,"primary failed with full bag")
		if not t.check(s.live[i]==0 and j.kit.count==n and j.kit.pending()==bin_due and j.kit.cash==cash,"service sweep preserves freight"):
			return false
	var prize: Vector3 = s.space.get_node("Discovery").global_position
	g.eye.position = Vector3(prize.x,1.64,prize.z+1.22)
	g.eye.look_at(g.eye.position+Vector3.BACK)
	await _tap(KEY_E)
	if not t.check(not s.claimed and s.prize not in g.link.prompt(),"no award when facing away"):
		return false
	g.eye.look_at(prize)
	if not t.check(s.prize in g.link.prompt(),"look at actual prize"):
		return false
	g.pages.show_cast(25,0)
	g.pages.arrow.show()
	await _tap(KEY_E)
	if not t.check(s.claimed and not g.playing and g.finds.current and not g.pages.receipt.visible
			and not g.pages.arrow.visible and not g.pages.fatigue.visible,"inspection clears all active overlays"):
		return false
	await _tap(KEY_ESCAPE)
	g.eye.position = entry
	g.eye.rotation = Vector3(-0.35,1.8,0)
	var heading: Basis = g.eye.basis
	await _tap(KEY_E)
	if not t.check(not s.inside and g.eye.position.is_equal_approx(pose.origin) and g.eye.basis.is_equal_approx(heading)
			and j.kit.count==n and j.milestone.lifetime==lifetime+3*s.SIZE and not g.save_failed,"return without steering and credit exactly the maintenance work"):
		return false
	g.eye.look_at(g.station.slot)
	await _tap(KEY_E)
	return t.check(not s.inside and j.kit.count==0 and j.kit.cash==cash+bin_due,"same station still sells the original load")
