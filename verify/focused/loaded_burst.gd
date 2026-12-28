extends "res://verify/focused/gallery_burst.gd"

# Recorded from the previous Windows playtest logic at da2c1ff. The same
# scripted look turn should still collect the exact same paper, including IDs.
# The current Express floor follows its parking bay, so it has no fixed result.
# Both graphics presets must still leave the very same paper.
var _apron := ""
const AFTER_Q := {
	0:"106c36ecba8345e8f271dd69060020ce801b48da40471e5715ab519d8ad533d0",
	8:"0b20ebe535b330a690cc9303309cbd10e01a23f04a007dff2b24f057419dad6d",
}

# Re-run the former centre-only route as an explicit control. The held
# brush can clear extra scraps before the cast, so its own deterministic
# reference is separate. Both passes must still dispatch the same Q.
class CentreOnly extends Game:
	func _held_floor_brush(_alt: bool) -> bool:
		return false

const SUNRISE_EDGE_Q := "4977fcd99c2129e364b00c895b4ab36cbc163d600e9e6cc3d2703e7990a3a25b"

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	t = Fixture.new("loaded-burst")
	_loaded.call_deferred()

func _loaded() -> void:
	var base := Fixture.arg("save-dir").path_join("loaded-burst")
	if Fixture.arg("save-dir").is_empty() or DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(base)!=OK:
		quit(2)
		return
	for stage in [8,0]:
		for low in [false,true]:
			# Centre-only Sunrise and the pre-relocation Express layout are
			# fixed controls. Repeat both on the current, furnished layout too.
			_trial(base.path_join("control-%d-%s"%[stage,low]),stage,low,true)
			_trial(base.path_join("%s-%s"%[stage,low]),stage,low)
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func _trial(path: String, stage: int, low: bool, control := false) -> void:
	var starter := Tour.new()
	starter.stage = stage
	starter.motor = 4
	if stage:
		starter.medals = 255
		starter.rank = 5
		starter.skills = [2,2,1]
		starter.elite = [0,0,1]
	starter.root = path
	if not t.check(starter.save({}),"stage contract"):
		return
	set_meta("tour_settings",{"volume":0.0,"sensitivity":1.0,"low_graphics":low})
	var g: Game = CentreOnly.new() if control and stage==0 else Game.new()
	var edge := stage == 0 and not control
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	if control and stage==8:
		# Keep the original exact-ID trace as a control. Only the clearance
		# mapping differs. Reset both CPU and presentation bindings together.
		g.view.release()
		g.field = Game.Field.new()
		t.check(g.field.setup(g.tour.total(),g.tour.seed_value(),{},true,true),"legacy Express reference grid")
		g.view = Game.View.new()
		g.view.setup(g.field,g.get_world_3d().scenario,low)
		for deck in g.encore.paving:
			g.view.bind_deck(deck)
	var apron := stage == 8 and not control
	if stage == 8:
		t.check((g.field.access!=null)==apron,"reserved floor and legacy control kept distinct")
	g.field.lost_key = true
	g.lost_key.display()
	# Stage only the initial 20 banked sweeps in Sunrise. Both traces earn
	# the final charge during this hold. No Q input is injected until tick 146.
	if stage == 0:
		g.charge = 20
	t.check(g.playing and g.low==low and g.tour.total()==(100000000 if stage else 1000000),"loaded room and graphics preset")
	for i in 146:
		if i>=25:
			_pose_turn(g,i)
			if i==25:
				_primary(true)
		g._physics_process(DT)
	_pose_turn(g,146)
	var prior := g.view._flights.duplicate(true)
	var removed := g.tour.removed
	var bin := g.tour.bin
	var cash := g.tour.cash
	var before := g.field.remaining.duplicate()
	t.check(removed==(1846152 if stage else (60559 if edge else 49140)) and g.charge==g._charge_cost() and prior.size()>=120,"charged under sustained load")
	_tap(KEY_Q)
	var launched := g.view.flying-prior.size()
	var take := g.field.last_take
	t.check(g.charge==0 and g.iris.visible and g.tour.cash==cash,"one charge consumed without payout")
	t.check(take==(931392 if stage else 30576) and g.tour.removed==removed+take and g.tour.bin==bin+take and g.tour.total()==g.tour.removed+g.field.live_count,"pickup, field and bag agree")
	var expected_hash: String = _apron if apron else (SUNRISE_EDGE_Q if edge else AFTER_Q[stage])
	var trace: String = g.field.snapshot().columns.sha256_text()
	print("LOADED stage=",stage," apron=",apron," trace=",trace)
	if apron and not low:
		_apron = trace
		expected_hash = trace
	t.check(trace==expected_hash,"exact per-column result after Q")
	t.check(g.view._flights.slice(0,prior.size())==prior,"no interrupted ordinary flights")
	t.check(launched>=(64 if stage else 59) and g.view.flying<=256,"Q has room within the 256 path cap")
	var bare := {}
	var committed := {}
	for j in range(0,g.field.taken.size(),3):
		var c := g.field.taken[j]
		var first := g.field.taken[j+1]
		var count := g.field.taken[j+2]
		committed[first+count-1] = true
		if before[c]>0 and g.field.remaining[c]==0:
			bare[c] = true
	var largest := _largest(bare.duplicate())
	var express := 540 if apron else 507
	t.check(bare.size()==(express if stage else (82 if edge else 74)) and largest==(express if stage else (67 if edge else 57)),"connected cleared floor matches the active sweep")
	var socket := g.flight_target()
	var confirmed := true
	var paths := {}
	for item in g.view._flights.slice(prior.size()):
		confirmed = confirmed and item.size()==18 and committed.erase(item[0]) and g.view.flight_position(item,socket,1.0).is_equal_approx(socket)
		paths[item[0]] = true
	t.check(confirmed and paths.size()==launched,"all Q paths use unique confirmed top IDs and reach intake")
	print("LOADED stage=",stage," control=",control," before_q=",removed," low=",low," prior=",prior.size()," launched=",launched," Q_take=",take," newly_bare=",bare.size()," connected=",largest)
	_tap(KEY_Q)
	t.check(g.tour.removed==removed+take and g.view.flying==prior.size()+launched,"immediate repeat cannot duplicate the effect or payment")
	# Finish the turn with suction still down. Check expected survivors by ID
	# through slot compaction, allowing each new normal pulse to use free slots.
	var continuous := true
	var peak := g.view.flying
	var response := 0.0
	var quiet := true
	for i in range(146,210):
		var expected := {}
		for item in g.view._flights:
			if item[2]+DT<item[3]:
				expected[item[0]] = item[2]+DT
		_pose_turn(g,i)
		g._physics_process(DT)
		# A paid Q while LMB is already held used to have zero wrist impact.
		# Remove the normal side lean to isolate the cast from the scripted turn.
		var lean := g.tool.sweep_load.y
		var basis := Basis.from_euler(Vector3(0,-.042*lean,-.093*lean))*g.tool.vacuum_rest.basis
		var kick := (basis.inverse()*g.tool.vacuum.basis).get_euler().x
		if i == 148:
			response = kick
		if i >= 158 or low:
			quiet = quiet and absf(kick) < .00001
		peak = maxi(peak,g.view.flying)
		var live := {}
		for item in g.view._flights:
			live[item[0]] = item[2]
		for id: int in expected:
			if live.get(id,-1.0)!=expected[id]:
				continuous = false
		if live.size()!=g.view.flying:
			continuous = false
	_primary(false)
	t.check(quiet and (low or response > .005),"held Q wrist response at 50 ms %.5f rad, settled by 200 ms" % response)
	t.check(continuous and peak<=256,"held input preserves path ages and unique IDs through Q")
	t.check(g.tour.removed>removed+take,"ordinary collection continues after Q")
	var final_count := g.tour.removed
	for i in 50:
		g._physics_process(DT)
	t.check(g.view.flying==0 and not g.iris.visible and g.tour.removed==final_count,"release drains without duplicate transaction")
	g.free()

func _pose_turn(g: Game, i: int) -> void:
	var step := clampf((i-25.0)/145.0,0,1)
	var p := Vector2(2.7+step*2.61,6-step*7.25)
	g.eye.position = Vector3(p.x,1.64+g.field.footing(p),p.y)
	g.eye.rotation = Vector3(-1.0,smoothstep(132,150,i)*1.35,0)
