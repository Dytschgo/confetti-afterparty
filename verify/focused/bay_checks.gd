extends "res://verify/focused/forge.gd"

var shutters := 0

func _cue(id: StringName) -> void:
	super._cue(id)
	if id == &"forge_shutter":
		shutters += 1

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	t = Fixture.new("bay-checks")
	var base := Fixture.arg("save-dir")
	var path := base.path_join("bay-checks")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	_run_bays.call_deferred(path)

func _run_bays(path: String) -> void:
	set_meta("tour_settings",{"volume":0.0,"low_graphics":false})
	var control := path.path_join("control")
	if _seed_bays(control,false):
		var g := _open(control)
		t.check(g.playing and g.foundry_bays == null and g.field.open_min_z == Field.MIN_Z,"unmarked Foundry keeps the entire room")
		t.check(g.seal_arc == null,"unmarked Foundry allocates no seal arc")
		for wall in [0.0,-4.0]:
			t.check(_cross(g,wall) < wall,"no invisible wall in control")
		g.free()
	await process_frame
	var normal := _bay_route(path.path_join("normal"),false)
	await process_frame
	var low := _bay_route(path.path_join("low"),true)
	t.check(not normal.is_empty() and normal == low,"Normal and Low match every settled column and seal checkpoint")
	for preset in [false,true]:
		await process_frame
		_after_quota(path.path_join("late-low" if preset else "late-normal"),preset)
	await create_timer(0.45).timeout
	t.finish(self)

# Match the post-quota capture, with only the north plate still covered.
func _late_save(path: String) -> bool:
	if not _seed_bays(path,true):
		return false
	var tour := Tour.new()
	var f := Field.new()
	if not t.check(tour.restore(path) and f.setup(tour.total(),tour.seed_value(),{},true,true),"stage Foundry depths"):
		return false
	tour.upgrades.empty = 4
	tour.elite = [1,3,2]
	f.live_count = 0
	for c in Field.CELLS:
		var depth := f.remaining[c]
		var north := f.centers[c].distance_squared_to(Forge.SITES[2])<=Forge.RADIUS*Forge.RADIUS
		f.remaining[c] = mini(depth,depth/5+1) if north else depth/6
		f.live_count += f.remaining[c]
	return t.check(tour.collect(tour.total()-f.live_count) and tour.removed>tour.quota() and tour.save(f.snapshot()),"save quota with a partial bin")

func _after_quota(path: String, low: bool) -> void:
	if not _late_save(path):
		return
	set_meta("tour_settings",{"volume":0.0,"low_graphics":low})
	cues = 0
	shutters = 0
	var g := _open(path)
	if not t.check(g.forge.mask==3 and g._charge_cost()==8 and g._near_station(),"two seals restored at station with Capacitor II"):
		g.free()
		return
	g._unload()
	t.check(g.transfer_armed and g.transfer_boost>0 and g.tour.bin==0,"earned Easy Empty from pending bag")
	for attempt in 8:
		if g.forge.mask==7 or not _aim_site(g,2):
			break
		_fire(g)
	if not t.check(g.forge.mask==7 and g.night_key_hint and cues==1 and g.field.live_count>0,"last seal after quota grants one Night Key"):
		g.free()
		return
	var before := g.tour.removed
	var cost := g._charge_cost()
	t.check(g.charge==cost and g.pulse_time>0 and not g.transfer_armed,"one new shot stored during recovery with Easy Empty ticking")
	g._discharge()
	g._update_hud()
	t.check(g.charge==cost and g.tour.removed==before and not g.hud.objective_label.text.contains("while moving"),"recovery blocks Q and hides action")
	g.automated = false
	for frame in 60:
		g._physics_process(1.0/60.0)
		if frame==40:
			t.check(g.pulse_time<=0 and g.seal_arc.active() and not g.hud.objective_label.text.contains("while moving"),"wait for seal handoff after recovery")
			_key_notice(g,true)
			t.check(g.hud.lane_label.text.contains("Easy Empty") and g.hud.lane_label.text.contains("+50%"),
				"discovery cannot displace Easy Empty during the handoff")
	g.automated = true
	t.check(g.transfer_boost>0 and g.hud.lane_label.text.contains("Easy Empty") and g.hud.lane_label.text.contains("+50%")
		and g.hud.objective_label.text.contains("Q while moving") and g.hud.objective_label.text.contains("+1 m")
		and g.hud._prompt_text==g._gate_hint(""),"post-quota cue coexists with boost and exit direction")
	var held := g.tour.bin
	g.tour.bin = g.tour.capacity()
	g._discharge()
	g._update_hud()
	t.check(g.charge==cost and g.tour.removed==before and not g.hud.objective_label.text.contains("while moving"),"full bag suppresses action without spending it")
	g.tour.bin = held
	# Beyond Gravity III's fallback reach, even with distant live scraps.
	g.eye.position = Vector3(0,40,5)
	g._discharge()
	g._update_hud()
	t.check(g.night_key_hint and g.charge==cost and g.pulse_time==0 and g.tour.removed==before
		and g.hud.objective_label.text.contains("Q while moving"),"miss preserves charge and moving cue")
	g.eye.position = Vector3(0,1.64,8)
	g._unload()
	g._update_hud()
	t.check(g.transfer_armed and g.hud.lane_label.text.contains("Ready") and g.hud.objective_label.text.contains("Q while moving"),
		"armed Easy Empty and moving cue have separate plates")
	var hit := g.field.nearest(Vector3(0,1.64,5))
	g.eye.position = hit + Vector3.UP*1.64
	g.eye.rotation = Vector3(-PI/2,0,0)
	g._discharge()
	g._update_hud()
	t.check(g.tour.removed>before and g.charge==0 and g.pulse_time>0 and is_equal_approx(g.pull_radius,6.0)
		and not g.night_key_hint and cues==1,"one productive boosted Q retires the hint")
	g.pulse_time = 0
	g.charge = cost
	g._update_hud()
	t.check(not g.hud.objective_label.text.contains("while moving") and g.hud.lane_label.text.contains("Easy Empty"),"fresh charge does not replay the moving cue")
	t.check(g._checkpoint(),"save spent Night Key prompt")
	g = _restore(g,path,Field.MIN_Z)
	g.charge = cost
	g._update_hud()
	t.check(not g.night_key_hint and not g.hud.lane_label.text.contains("while moving") and cues==1 and shutters==0,"reload keeps radius without discovery replay")
	g.free()

func _seed_bays(path: String, enabled: bool) -> bool:
	var tour := Tour.new()
	tour.root = path
	tour.stage = 6
	tour.rank = 5
	tour.skills = [2,2,1]
	tour.medals = 63
	tour.motor = 4
	tour.upgrades.shock = 4
	tour.upgrades.bag = 4
	if not t.check(tour.save({}),"seed isolated stage 6 save"):
		return false
	if enabled:
		var marker := FileAccess.open(path.path_join("foundry-bays.opt-in"),FileAccess.WRITE)
		if not t.check(marker != null,"create opt-in before setup"):
			return false
		marker.close()
	return true

func _cross(g: Game, wall: float) -> float:
	return g._step_position(Vector2(-8,wall+0.60),Vector2(0,-1.20)).y

func _behind(f: Field, wall: float) -> PackedInt32Array:
	return f.remaining.slice(0,roundi((wall-Field.MIN_Z)/Field.PITCH)*Field.WIDTH)

func _fire(g: Game) -> void:
	g.charge = g._charge_cost()
	g.pulse_time = 0.0
	g._discharge()

func _blocked(g: Game, wall: float) -> void:
	t.check(is_equal_approx(_cross(g,wall),wall+0.30),"shutter preserves player radius on a long step")
	var origin := Vector3(2.05,4.8,wall+0.45)
	var ray := Vector3(0,-4.8,-2.45).normalized()
	var reach := g.tour.reach()
	# Prove this exact ray would hit live paper without a shutter.
	var copy := Field.new()
	if not t.check(copy.setup(g.tour.total(),g.tour.seed_value(),g.field.snapshot(),true,true),"clone exact remaining paper"):
		return
	var hit := copy.aim(origin,ray,reach)
	t.check(hit.is_finite() and hit.z < wall,"unrestricted ray reaches hidden paper")
	t.check(not g.field.aim(origin,ray,reach).is_finite(),"aim stops at shutter")
	t.check(g.field.pull(origin,ray,1000,5.0,reach) == 0,"direct pull misses behind shutter")
	var before := g.tour.removed
	g.eye.position = origin
	g.eye.look_at(origin+ray)
	_fire(g)
	t.check(g.tour.removed == before and g.charge == g._charge_cost() and g.pulse_time == 0.0,"blocked Q keeps charge and has no recovery")
	# Exhaust just the open side on the disposable copy. A nearest search
	# must now fail even with a full room of inaccessible IDs in range.
	copy.open_min_z = wall
	var locked := _behind(copy,wall)
	var drained := copy.pull(origin,Vector3.DOWN,copy.live_count,40.0,reach)
	t.check(drained > 0 and copy.live_count > 0 and locked == _behind(copy,wall),"wide pull preserves every locked column")
	t.check(not copy.nearest(origin).is_finite(),"nearest skips all locked rows")
	copy.open_min_z = Field.MIN_Z
	t.check(copy.nearest(origin).is_finite(),"opening makes remaining paper discoverable")

func _aim_site(g: Game, index: int) -> bool:
	var point := _target(g.field,Forge.SITES[index])
	if not point.is_finite():
		return false
	g.eye.position = Vector3(point.x,g.field.height(point)+1.64,point.y)
	g.eye.rotation = Vector3(-PI/2,0,0)
	return true

func _key_notice(g: Game, discovery: bool) -> void:
	var notice := g.hud.notice_label.text
	var lane := g.hud.lane_label.text
	t.check(g.hud.notice_panel.visible and g.hud.lane_panel.visible and notice.count("Night Key")==1
		and not lane.contains("Night Key") and not g.hud.objective_label.text.contains("Night Key"),
		"only one visible Night Key label")
	t.check(not notice.contains("Q") and not notice.contains("+1 m") and not lane.contains("G")
		and notice.contains("G to view")==discovery,"discovery teaches G once and leaves Q to the dedicated hint")

func _check_arc(g: Game) -> void:
	for scale_factor in [1.0,1.5,3.0]:
		var height: float = 720.0*scale_factor
		t.check(Game.ForgeShow.handoff_gain(0.4,0,height)==1.0,"check stays visible through initial confirmation")
		t.check(Game.ForgeShow.handoff_gain(0.58,100*scale_factor,height)==0.0,"near check yields at intake contact")
		t.check(Game.ForgeShow.handoff_gain(0.7,135*scale_factor,height)==1.0,"clear check stays unchanged")
		t.check(is_equal_approx(Game.ForgeShow.handoff_gain(0.49,117.5*scale_factor,height),0.75),"soft handoff tracks viewport height")
	var arc := g.seal_arc
	if not t.check(arc != null and arc.active(),"earning a seal starts its arc"):
		return
	var mesh := arc.get_node_or_null("SealFiligree") as MeshInstance3D
	if not t.check(mesh != null and mesh.visible,"seal filigree visible at launch"):
		return
	var material := mesh.get_active_material(0) as ShaderMaterial
	if not t.check(material != null,"seal arc has a shader material"):
		return
	t.check(material.render_priority>0 and material.shader.code.contains("depth_test_disabled"),
		"nozzle feedback overlays the foreground tool")
	var start := g.flight_target()
	arc.advance(0.32,start)
	t.check(arc.endpoint.is_equal_approx(start) and is_equal_approx(float(material.get_shader_parameter("age")),0.32),"arc follows the vacuum during flight")
	# Exercise the actual paused branch without the automated-input guard.
	g.playing = false
	g.automated = false
	for frame in 65:
		g._physics_process(1.0/60.0)
	g.automated = true
	g.playing = true
	t.check(arc.active() and is_equal_approx(float(material.get_shader_parameter("age")),0.32),"pause freezes arc past its normal lifetime")
	var moved := start + Vector3(0.43,0.12,-0.18)
	# Match arc-2-40, where the discovery used to repeat G and Q on two plates.
	arc.advance(40.0/60.0-0.32,moved)
	if g.forge.mask==7:
		g._update_hud()
		_key_notice(g,true)
		t.check(g.hud.lane_label.text.contains("Aimed skills") and g.hud.lane_label.text.contains("+1 m"),
			"handoff shows the earned reach without advertising a premature cast")
	arc.advance(0.69-40.0/60.0,moved)
	var shader_target: Vector3 = material.get_shader_parameter("intake_point")
	t.check(arc.active() and arc.endpoint.is_equal_approx(moved) and shader_target.is_equal_approx(moved),"contact flare tracks the moved nozzle in the shader")
	arc.advance(0.26,moved)
	t.check(arc.active() and mesh.visible,"arc remains visible at 0.95 seconds")
	arc.advance(0.02,moved)
	t.check(not arc.active() and not mesh.visible,"arc retires by 0.97 seconds")

func _restore(g: Game, path: String, wall: float) -> Game:
	var remaining := g.field.remaining.duplicate()
	var removed := g.tour.removed
	var held := g.tour.bin
	var mask := g.forge.mask
	var heard := cues
	var lifts := shutters
	var radius := g._shock_radius()
	g.free()
	var reopened := _open(path)
	t.check(reopened.field.remaining == remaining and reopened.tour.removed == removed and reopened.tour.bin == held,"restore exact field, collected and held counts")
	t.check(reopened.forge.mask == mask and cues == heard and reopened.field.open_min_z == wall,"restore earned shutters immediately and silently")
	t.check(shutters == lifts and is_equal_approx(reopened._shock_radius(),radius),"restore shock reach without replaying shutter audio")
	t.check(reopened.seal_arc != null and not reopened.seal_arc.active(),"restore without replaying a seal arc")
	return reopened

func _bay_route(path: String, low: bool) -> Array:
	if not _seed_bays(path,true):
		return []
	set_meta("tour_settings",{"volume":0.0,"low_graphics":low})
	cues = 0
	shutters = 0
	var g := _open(path)
	if not t.check(g.playing and g.low == low and g.foundry_bays != null and g.forge.mask == 0,"marked stage starts with both shutters down"):
		g.free()
		return []
	t.check(g.seal_arc != null and not g.seal_arc.active(),"marked Foundry starts with an idle seal arc")
	var trace := []
	var base_radius := g._shock_radius()
	var walls := PackedFloat32Array([0.0,-4.0,Field.MIN_Z])
	for i in 3:
		var wall := walls[i]
		t.check(g.field.open_min_z == wall,"correct floor boundary before plate %d"%(i+1))
		if i < 2:
			_blocked(g,wall)
		var hidden := _behind(g.field,wall)
		var old_mask := g.forge.mask
		t.check(_aim_site(g,i) and g._sweep(false) > 0,"first sweep reaches current plate")
		var counts := _measure(g.field,Forge.SITES[i])
		t.check(counts.y < counts.x and counts.y*5 > counts.x and g.forge.mask == old_mask,"partial progress does not open shutter early")
		t.check(g.seal_arc != null and not g.seal_arc.active(),"partial sweep does not fire seal arc")
		t.check(g._checkpoint(),"save partial progress")
		g = _restore(g,path,wall)
		t.check(shutters == i,"partial sweep keeps shutters silent")
		for attempt in 16:
			if g.forge.mask != old_mask or not _aim_site(g,i):
				break
			_fire(g)
		t.check(g.forge.mask == (1 << (i+1))-1 and cues == i+1,"one earned plate and one cue per discovery")
		_check_arc(g)
		t.check(is_equal_approx(g.pull_radius,base_radius+i/3.0),"unlocking shot uses previously earned reach")
		t.check(is_equal_approx(g._shock_radius(),base_radius+(i+1)/3.0),"each new seal adds one third metre to the next Q")
		if i == 2:
			t.check(g.night_key_hint,"unlocking shot does not consume the Night Key hint")
			g._update_hud()
			t.check(not g.hud.lane_label.text.contains("while moving"),"no cast prompt during recovery")
			g.pulse_time = 0.0
			g._update_hud()
			_key_notice(g,true)
			t.check(g.hud.lane_label.text.contains("while moving"),"moving Q cue when ready")
			var held := g.tour.bin
			g.tour.bin = g.tour.capacity()
			g._update_hud()
			t.check(not g.hud.lane_label.text.contains("while moving"),"no cast prompt for full bag")
			g.tour.bin = held
			t.check(g.charge >= g._charge_cost(),"casting the Night Key with the last charge readies a new Q")
		t.check(hidden == _behind(g.field,wall),"shockwaves never bleed into next bay")
		t.check(g.field.live_count+g.tour.removed == g.tour.total() and g.tour.bin == g.tour.removed,"all paper accounted for")
		trace.append(g.field.remaining.duplicate())
		if i < 2:
			g._advance_bays(0.25)
			t.check(g.field.open_min_z == wall and _cross(g,wall) >= wall,"shutter still blocks during lift")
			for tick in 65:
				g._advance_bays(1.0/60.0)
			t.check(g.field.open_min_z == walls[i+1] and _cross(g,wall) < wall,"player crosses lifted shutter")
		t.check(shutters == mini(i+1,2),"one shutter cue per lift and none for the Night Key")
		g = _restore(g,path,walls[mini(i+1,2)])
	t.check(not g.night_key_hint,"old discovery hint stays retired on reload")
	t.check(g.forge_show._key.visible and cues == 3,"Night Key remains visible without repeating a discovery")
	g._guide_forge()
	g._update_hud()
	_key_notice(g,false)
	t.check(g.hud.lane_label.text.contains("Aimed skills") and g.hud.lane_label.text.contains("+1 m"),
		"inspecting the key keeps one label and the reach bonus")
	g.notice_time = 0.0
	g._update_hud()
	var lane := g.hud.lane_label.text
	t.check(not g.hud.notice_panel.visible and lane.contains("G") and lane.contains("Night Key") and lane.contains("Q +1 m"),
		"ordinary G and Q guidance returns when the inspection notice expires")
	g.free()
	return trace
