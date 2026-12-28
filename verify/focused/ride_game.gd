extends "res://verify/focused/tour_contracts.gd"
## Staged Night Piston and fresh Express paper. Synthetic seat/door keys,
## fixed drive inputs and real GrandTour sweep, checkpoint and unload code.
const STEP := 1.0/60.0

func _initialize() -> void:
	var base := Fixture.arg("save-dir")
	folder = base.path_join("ride-game")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or base.is_empty() or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	t = Fixture.new("ride-game")
	_express.call_deferred()

func _express() -> void:
	for low in [false,true]:
		_trip(folder.path_join("low" if low else "normal"),low)
		await process_frame
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

func _open_express(path: String, low: bool) -> Game:
	set_meta("tour_settings",{"low_graphics":low})
	var g := _room(path)
	g.set_physics_process(false)
	t.check(g.low==low and g.tour.machine()==8 and g._near_station() and g._service_dock()
		and not g._inside_service(),"Express starts on foot at the station, low=%s"%low)
	return g

func _trip(path: String, low: bool) -> void:
	var seed := Tour.new()
	seed.root = path
	seed.stage = Tour.LAST
	seed.rank = 5
	seed.motor = 4
	seed.skills = [2,2,1]
	seed.medals = 255
	if not t.check(seed.save({}),"fresh 100M Express with manual transfer"):
		return
	var g := _open_express(path,low)
	if not t.check(g.parked_collector and g.parked_collector.visible and not g.parked_collector.blocks(Vector2(0,8)),"parked body clear of spawn"):
		g.free()
		return
	var walk := Vector2(0,8)
	for i in 40:
		walk = g._step_position(walk,(g.ride.pos-walk).limit_length(0.06))
		g._follow_surface(walk,STEP)
	g._update_hud()
	t.check(walk != Vector2(0,8) and g.ride.can_board(walk) and "Board Rail Collector" in g.hud._prompt_text,"actual walk ends at a boardable door")
	t.check(walk.distance_to(g.ride.pos)>0.7 and walk.distance_to(g.ride.pos)<=g.ride.REACH,"walk up to the side without walking through it")
	_key(g,KEY_F)
	g._show_target(false,false)
	t.check(g.aim_indicator.visible and g.last_brush.z>0.0,"start with a live on-foot hover")
	_key(g,KEY_V)
	t.check(not g.aim_indicator.visible and g.last_brush==Vector4.ZERO
		and g.view.ground_material.get_shader_parameter("brush")==Vector4.ZERO,"boarding clears the brush before the next draw")
	t.check(not g.parked_collector.visible,"no exterior over the driver's eye")
	if not t.check(g.ride!=null and g.ride.mounted and g.cab!=null and g.cab.visible,"V boards with cab visible"):
		g.free()
		return
	g._update_hud()
	t.check("Rail Collector" in g.hud.tool_label.text and "Rollers" in g.hud.lane_label.text and not "RMB" in g.hud.lane_label.text,"cab advertises its own intake")
	_test_cab_hints(g)
	g.save_failed = true
	g._update_hud()
	t.check("Unsaved" in g.hud.objective_label.text,"save warning overrides speed")
	g.save_failed = false
	g.ride.speed = 1.0
	g._begin_inspection()
	t.check(not g.cab.visible and not g.mount.visible and g.ride.speed == 0,"inspection parks and hides both tools")
	g._finish_inspection()
	t.check(g.cab.visible and not g.mount.visible and g.ride.mounted,"inspection restores just the cockpit")
	g.collector_audio.tick(STEP,2.0,1.0,false,true,false,false)
	t.check(g.collector_audio.drive.playing and g.collector_audio.rollers.playing,"drive and brush bus live before pause")
	var seat := g.eye.position
	_key(g,KEY_G)
	t.check(g.ride.mounted and not g._inside_service() and g.eye.position==seat,"G cannot teleport a seated driver to the service passage")
	for i in 36:
		g._drive_step(STEP,1.0,0.0,false)
	t.check(g.ride.speed>0 and g.eye.position.z<seat.z-0.5,"drive physics move the cab north")
	_key(g,KEY_ESCAPE)
	t.check(not g.collector_audio.drive.playing and not g.collector_audio.rollers.playing,"menu silences the entire drive")
	var old_pos := g.ride.pos
	var old_speed := g.ride.speed
	var old_eye := g.eye.transform
	_key(g,KEY_V)
	g.automated = false
	g._physics_process(0.5)
	g.automated = true
	t.check(not g.playing and g.ride.mounted and g.ride.pos==old_pos and g.ride.speed==old_speed
		and old_eye==g.eye.transform,"pause locks V, steering and cab camera")
	_key(g,KEY_ESCAPE)
	t.check(g.playing and g.ride.mounted and g.cab.visible,"resume remains seated")
	for i in 36:
		g._drive_step(STEP,1.0,0.28,false)
	t.check(absf(g.ride.steering)>0.01 and g.ride.pos.x>old_pos.x,"steer right while rolling")
	var n := g._sweep(false)
	if not t.check(n>=1000 and g.tour.bin==n and g.tour.removed==n and g.field.live_count==seed.total()-n,
			"collector picks up real Express paper once"):
		g.free()
		return
	t.check(g.collector_audio._load > 0 and g.collector_audio._hold > 0,"real pickup loads the roller sound")
	var hit := Vector2(g.field.last_hit.x,g.field.last_hit.z)
	t.check(hit.distance_to(g.ride.brush_center())<=0.49 and g.charge==1,"floor inlets drive normal charge and pickup")
	g.charge = g._charge_cost()
	_key(g,KEY_Q)
	t.check(g.iris.visible and bool(g.iris.mat.get_shader_parameter("windshield")) and g.tour.bin>n and g.charge==0, "productive mounted Q powers the windshield")
	n = g.tour.bin
	var before_stop := g.ride.pos
	for i in 32:
		g._drive_step(STEP,0.0,0.0,true)
	t.check(g.ride.speed==0.0 and g.ride.pos.distance_to(before_stop)<1.46,"brake to rest within the full-speed envelope")
	_key(g,KEY_V)
	t.check(not g.ride.mounted and not g.cab.visible and not g._inside_service(),"dismount to the walking rig")
	t.check(not g.iris.visible and g.pulse_time > 0.42,"dismount clears the glass seal without resetting the Q cooldown")
	t.check(not g.collector_audio.drive.playing and g.collector_audio._load == 0,"step off resets roller load")
	t.check(g.parked_collector.visible and g.parked_collector.position.is_equal_approx(Vector3(g.ride.pos.x,g.field.footing(g.ride.pos),g.ride.pos.y)),"dismount leaves the same machine on the bank")
	var parked_at := g.ride.pos
	_key(g,KEY_V)
	t.check(g.ride.mounted and g.ride.pos==parked_at and not g.parked_collector.visible,"reboard without a station warp")
	_key(g,KEY_V)
	var columns := g.field.snapshot()
	var due := g.tour.pending_cash()
	t.check(due==n/1000 and g.tour.cash==0 and g._checkpoint(),"checkpoint holds the unsold load")
	g.free()
	g = _open_express(path,low)
	t.check(g.tour.bin==n and g.tour.removed==n and g.field.snapshot()==columns and g.tour.pending_cash()==due
		and g.tour.cash==0,"reopen preserves every swept column and pending credit")
	_key(g,KEY_E)
	_key(g,KEY_E)
	t.check(g.tour.cash==due and g.tour.bin==0 and g.tour.pending_cash()==0,"two station taps yield one payment")
	g.free()
	g = _open_express(path,low)
	_key(g,KEY_E)
	t.check(g.tour.cash==due and g.tour.bin==0 and g.field.snapshot()==columns,"reopened payment cannot be repeated")
	# Behind the lounge reservation the walk mesh is open but the
	# vehicle is not allowed across the rail, even inside boarding reach.
	t.check(g.ride.setup(Vector2(9.20,4.60),0,g._ride_space),"park by the east lounge")
	var across := Vector2(9.95,3.20)
	g.eye.position = Vector3(across.x,1.64,across.y)
	g._sync_parked()
	g._update_hud()
	t.check(not g.ride.can_board(across) and not "Board Rail Collector" in g.hud._prompt_text,"no false prompt across the lounge")
	_key(g,KEY_V)
	t.check(not g.ride.mounted,"board key agrees with prompt")
	g.eye.position = Vector3(0,1.64,8)
	g.parked_collector.free()
	g.parked_collector = null
	_key(g,KEY_V)
	t.check(g.ride.mounted and g.ride.pos == Vector2(0,8) and g.parked_collector != null,"distant recall recreates the exterior")
	_key(g,KEY_V)
	t.check(not g.ride.mounted and g.parked_collector.visible and g.tour.cash == due,"recalled vehicle remains visible and preserves payment")
	g.free()
	print("RIDE_GAME ",JSON.stringify({"low":low,"taken":n,"paid":due,"press":hit}))

# Visit both edges of the station trigger without changing the saved ledger.
func _test_cab_hints(g: Game) -> void:
	var home := g.ride.pos
	var pos := g.eye.position
	var yaw := g.ride.yaw
	g.ride.speed = -0.012
	g._update_hud()
	t.check("parked" in g.hud.objective_label.text and not "Blast" in g.hud._prompt_text,"no negative zero or uncharged blast offered")
	g.ride.speed = -1.0
	g.charge = g._charge_cost()
	g._update_hud()
	t.check("Reverse" in g.hud.objective_label.text and "Blast" in g.hud._prompt_text,"speed identifies reverse and Q appears when usable")
	g.ride.speed = 0.0
	g.tour.bin = g.tour.capacity()
	g.ride.pos = Vector2(0,6.5)
	g.eye.position = Vector3(0,1.64,6.5)
	for step in 4:
		g.ride.yaw = step*PI*0.5
		g._update_hud()
		var direction: String = ["behind","left","ahead","right"][step]
		t.check(direction in g.hud.objective_label.text and "1.2 m" in g.hud.objective_label.text
			and "Rollers off" in g.hud.lane_label.text and not "Blast" in g.hud._prompt_text
			and not "Unload" in g.hud._prompt_text,"full collector shows cab-relative station direction "+direction)
	g.ride.speed = g.ride.TOP_SPEED
	g.ride.yaw = PI
	g._update_hud()
	t.check("Brake for station" in g.hud.objective_label.text and "Step off" not in g.hud._prompt_text
		and not g._near_station(),"brake cue arrives a full stopping distance before the counter")
	g.ride.yaw = 0.0
	g._update_hud()
	t.check("behind" in g.hud.objective_label.text,"no brake cue while driving away")
	g.ride.speed = 0.0
	g.ride.pos = Vector2(0,8)
	g.eye.position = Vector3(0,1.64,8)
	g._update_hud()
	t.check("Step off" in g.hud._prompt_text and g.ride.mounted and g.ride.step_off_point().is_finite(),"V only advertised for a safe stop")
	t.check("At station" in g.hud.objective_label.text and "E  Unload" in g.hud._prompt_text
		and "LMB" not in g.hud.lane_label.text and "Blast" not in g.hud._prompt_text,"full collector at counter offers only working controls")
	g.ride.pos = home
	g.ride.yaw = yaw
	g.eye.position = pos
	g.tour.bin = 0
	g.charge = 0
	g._update_hud()
