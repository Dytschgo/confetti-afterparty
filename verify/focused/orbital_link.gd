extends "res://verify/focused/service_routes.gd"
## Staged room entry and disc stance. Real sweeps, Annex navigation,
## inspection, return and save paths. Inherits the headless/Dummy guard.

func run() -> void:
	t = Fixture.new("orbital-link")
	for low in [false,true]:
		for lens_first in [false,true]:
			_pair(low,lens_first)
			await process_frame
		_legacy(low)
		await process_frame
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)

func _link_state(g: Game, bearing: int, radius: float) -> void:
	var clock := g.orbital_clock
	t.check(clock.bearing == bearing and clock.trail.visible == (bearing != 0),"only the outstanding task has a bearing")
	t.check(is_equal_approx(g._shock_radius(),radius),"exact Q radius")
	if bearing:
		t.check(clock.trail.basis.z.z*bearing > 0.99,"needle points down the correct aisle")

func _wake(g: Game) -> void:
	var clock := g.orbital_clock
	for i in 80:
		if clock.awake:
			break
		var c := -1
		for candidate in clock.cells:
			if g.field.remaining[candidate] > 0 and (c < 0 or g.field.remaining[candidate] > g.field.remaining[c]):
				c = candidate
		if c < 0:
			break
		var p := g.field.centers[c]
		g.eye.position = Vector3(p.x,1.64+g.field.footing(p),p.y)
		g.eye.rotation = Vector3(-1.56,0,0)
		if not t.check(g._sweep(false)>0,"collect occupied disc"):
			break
	t.check(clock.awake and clock.seal.visible and not clock.sparks.visible,"all stars cleared")
	t.check(g.tour.removed>0 and g.tour.bin == g.tour.removed,"count disc exactly once")

func _lens(g: Game) -> void:
	var home := g.eye.transform
	var before := g.field.snapshot()
	var held := g.tour.bin
	key(g,KEY_G)
	if not t.check(g._inside_service(),"G still boards at dock"):
		return
	key(g,KEY_F)
	t.check((-g.eye.basis.z).dot(g.eye.position.direction_to(Vector3(106,1.48,0)))>0.99999,"F points west at first corner")
	walk(g,Vector2(-6,0))
	key(g,KEY_F)
	t.check((-g.eye.basis.z).dot(g.eye.position.direction_to(Vector3(106,0.2,-4.5)))>0.99999,"F turns toward live west lab")
	clean(g,0)
	walk(g,Vector2(-6,-11))
	clean(g,1)
	walk(g,Vector2(6,-11))
	clean(g,2)
	walk(g,Vector2(6,0))
	walk(g,Vector2.ZERO)
	key(g,KEY_F)
	t.check((-g.eye.basis.z).dot(g.eye.position.direction_to(Vector3(112,0.2,-5.5)))>0.99999,"F targets Lens across open bridge")
	walk(g,Vector2(0,-5.5))
	key(g,KEY_E)
	if t.check(g.service.claimed and g.finds.current != null,"take the Lens"):
		g.finds.current.dismiss()
	key(g,KEY_R)
	t.check(not g._inside_service() and g.eye.transform.is_equal_approx(home),"return to dock with heading intact")
	t.check(g.field.snapshot()==before and g.tour.bin==held,"Annex never spends Pavilion paper")

func _pair(low: bool, lens_first: bool) -> void:
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
	var path := t.work_dir("pair-%s-%s"%[low,lens_first])
	if path.is_empty():
		return
	var seed := Tour.new()
	seed.root = path
	seed.stage = 4
	seed.rank = 4
	seed.skills = [2,1,1]
	seed.medals = 15
	seed.cash = 18
	t.check(seed.save({}),"fresh entry without either discovery")
	var g := open_game(path)
	var base := g._shock_radius()
	_link_state(g,0,base)
	if lens_first:
		_lens(g)
	else:
		_wake(g)
	var bearing := -1 if lens_first else 1
	var radius := base+1.0 if lens_first else base
	_link_state(g,bearing,radius)
	g.free()
	g = open_game(path)
	_link_state(g,bearing,radius)
	g._update_hud()
	var label := g.hud.objective_label.text
	t.check(label.begins_with("Sweep gold stars") if lens_first else label=="G   ·   Board Orrery Annex","remaining goal at dock: "+label)
	# Isolate text priority at quota. Only the HUD reads this synthetic count.
	var prior_removed := g.tour.removed
	g.tour.removed = g.tour.quota()
	g._update_hud()
	t.check(g.hud.objective_label.text == label,"late arrivals keep the remaining task at the dock")
	var home := g.eye.transform
	g.eye.position = Vector3(0,1.64+g.field.footing(Vector2.ZERO),0)
	g._update_hud()
	t.check(g.hud.objective_label.text == "Next room unlocked","gate takes priority outside the dock")
	g.tour.removed = prior_removed
	g._update_hud()
	t.check(g.hud.objective_label.text==("G   ·   Find gold stars" if lens_first else "G   ·   Find Orrery Annex"),"off-dock guide")
	var pos := g.eye.position
	key(g,KEY_G)
	t.check(not g._inside_service() and g.eye.position.is_equal_approx(pos),"far G guides without travel")
	# Independently reconstruct the marked disc. Do not call live_star to
	# compute the expected result of the key that invokes live_star.
	var target := Vector3(0,1.4,8)
	if lens_first:
		target = Vector3.INF
		var nearest := INF
		for cell in g.field.centers.size():
			var p := g.field.centers[cell]
			if not g.field.remaining[cell] or p.distance_squared_to(Vector2(0,5.65))>0.52*0.52:
				continue
			var tip := Vector3(p.x,(g.field.remaining[cell]-0.25)*g.field.rise,p.y)
			if pos.distance_squared_to(tip)<nearest:
				target = tip
				nearest = pos.distance_squared_to(tip)
	t.check(target.is_finite() and (-g.eye.basis.z).dot(pos.direction_to(target))>0.999999,"G aims at remaining task")
	g.eye.transform = home
	if lens_first:
		_wake(g)
	else:
		_lens(g)
	_link_state(g,0,base+1.0)
	var count := g.tour.removed
	g.free()
	g = open_game(path)
	_link_state(g,0,base+1.0)
	t.check(g.orbital_clock.awake and g.service.claimed,"both milestones restore")
	key(g,KEY_G)
	if t.check(g._inside_service(),"replay unrestricted"):
		t.check(not g.service.space.get_node("Discovery").visible,"no second Lens")
		key(g,KEY_I)
		if t.check(g.finds.current != null,"reinspect Lens"):
			g.finds.current.dismiss()
		key(g,KEY_G)
	_link_state(g,0,base+1.0)
	t.check(g.tour.cash==18 and g.tour.bin==count and g.field.live_count+count==seed.total(),"same cash, bag and live count")
	g.free()

# V1 used the inset 192x144 footprint and 32-bit counters. Also exercise
# V2 before tower relief. Both fixtures have real partially spent paper.
func _legacy(low: bool) -> void:
	var path := t.work_dir("legacy-%s"%low)
	if path.is_empty():
		return
	var seed := Tour.new()
	seed.root = path
	seed.stage = 4
	seed.medals = 15
	seed.rank = 4
	seed.skills = [2,1,1]
	seed.cash = 18
	var old := preload("res://game/scale/field.gd").new()
	old.layout = 1 if low else 2
	if not t.check(old.setup(seed.total(),seed.seed_value()),"build pre-relief field"):
		return
	var n := old.pull(Vector3(0,4,0),Vector3.DOWN,113,0.45,6.0)
	if not t.check(n==113 and seed.collect(n),"occupied central column with unbanked pickup"):
		return
	var saved := old.snapshot()
	if not t.check(not saved.has("service") and not saved.has("relief") and seed.save(saved),"save populated field without service key"):
		return
	var g := open_game(path)
	if not t.check(g.ready_to_save and g.service!=null and g.field.snapshot()==saved,"old footprint and columns restored"):
		g.free()
		return
	var base := g._shock_radius()
	_link_state(g,0,base)
	t.check(g.service.live==PackedInt32Array([640,640,640]) and not g.service.claimed and not g.orbital_clock.awake,"missing side data grants nothing")
	var home := g.eye.transform
	key(g,KEY_G)
	var v := g.service
	var blocked := v.local_point(v.move_player(g.eye.position,Vector2(0,-5.5)))
	t.check(v.inside and blocked.y >= -1.10001 and blocked.y < -0.97,"locked bridge blocks long step")
	key(g,KEY_G)
	t.check(g.eye.transform.is_equal_approx(home),"legacy locked return")
	g.free()

	# Stage only the three lab clears, relying on actual E for ownership.
	var open_job := saved.duplicate()
	open_job.service = [0,0,0,false]
	if not t.check(seed.save(open_job),"open bridge, Lens not taken"):
		return
	g = open_game(path)
	_link_state(g,0,base)
	home = g.eye.transform
	key(g,KEY_G)
	v = g.service
	t.check(v.inside and not v.claimed and v.space.lab_lit==7 and v.space.get_node("Discovery").is_visible_in_tree(),"unclaimed Lens remains available")
	walk(g,v.space.discovery())
	var seq := g.tour.generation
	key(g,KEY_E)
	if not t.check(v.claimed and g.finds.current!=null and g.tour.generation==seq+1,"E checkpoints a single Lens"):
		g.free()
		return
	g.finds.current.dismiss()
	key(g,KEY_E)
	t.check(g.finds.current==null and g.tour.generation==seq+1,"duplicate E ignored")
	_link_state(g,-1,base+1.0)
	walk(g,Vector2.ZERO)
	key(g,KEY_R)
	t.check(g.eye.transform.is_equal_approx(home) and g.field.snapshot()==saved,"span crossed both ways, exact return and paper")
	g.free()

	g = open_game(path)
	_link_state(g,-1,base+1.0)
	t.check(g.service.claimed and g.service.live.count(0)==3 and not g.orbital_clock.awake,"Lens alone persists")
	home = g.eye.transform
	key(g,KEY_G)
	t.check(not g.service.space.get_node("Discovery").visible,"claimed Lens stays absent")
	walk(g,g.service.space.discovery())
	seq = g.tour.generation
	key(g,KEY_E)
	t.check(not g.finds.current and g.tour.generation==seq,"cannot reclaim after reopen")
	key(g,KEY_G)
	t.check(g.eye.transform.is_equal_approx(home) and g.field.snapshot()==saved and g.field.live_count+n==seed.total()
			and g.tour.cash==18 and g.tour.bin==n and g.tour.removed==n,"no material or cash created on legacy round trip")
	g.free()
