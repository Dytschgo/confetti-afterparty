extends SceneTree
## The job of each tide in the real hall: bottles on the crest, shells between
## the fronts, the gold trail round the tank. Goal line, arrow, bonus, and what
## happens to a job nobody does. Headless.
const Fixture = preload("res://verify/focused/fixture.gd")
const Hall = preload("res://game/scale/grand_tour.gd")
const Front = preload("res://game/scale/deliveries/tidal_recipe.gd")
const Errand = preload("res://game/scale/deliveries/tidal_errand.gd")
const DT := 1.0/60.0
var t := Fixture.new("tidal-jobs")
var j
var hall
var job

func _initialize() -> void:
	_run.call_deferred()

func _goal() -> String:
	return hall._campaign_goal(hall.link.goal())

func _live(seconds: float) -> void:
	for i in int(seconds/DT):
		hall.deliveries.tick(DT)
		hall.deliveries.show_node._process(DT)

func _stand(p: Vector2, to: Vector3) -> void:
	hall.eye.position = Vector3(p.x,1.64,p.y)
	hall.eye.basis = Basis.looking_at(to-hall.eye.position)

func _start(wave: int) -> void:
	while hall.field.released < wave:
		hall.field.release_wave()
		hall.field.land(2.0)
	while hall.field.floor_left() > hall.field.total*0.04:
		hall.field.gather(Vector3(0,1.6,5),200000)
	hall.tour.removed = hall.tour.total()-hall.field.live_count
	hall.deliveries.start()
	hall.tool.set_suction_active(false)

func _end() -> void:
	while hall.deliveries.active():
		_live(1.0)
	_live(8.0)

## Every side of a shell, at a walk and at a sprint, with the eyes ahead and the
## aim off. Asks the errand itself, so nothing is taken and the tide stands still.
func _grips() -> void:
	var at: Vector3 = job.items[0].node.global_position
	t.check(at.y > -0.5 and at.y < 2.5,"the shells lie on the floor, not under it")
	var spot := Vector2(at.x,at.z)
	var walked := true
	var drawn := true
	for i in 16:
		var way := Vector2.from_angle(TAU*i/16.0)
		hall.tool.set_suction_active(false)
		for pace: float in [3.4,7.0]:
			# Past it with 0.9 m to spare, looking straight ahead, vacuum off.
			var ticks := 0
			for k in int(6.0/pace/DT):
				var p: Vector2 = spot+way.orthogonal()*0.9+way*(k*DT*pace-3.0)
				_stand(p,Vector3(p.x+way.x,1.64,p.y+way.y))
				ticks += int(job.touched(at))
			walked = walked and ticks >= 5
		hall.tool.set_suction_active(true)
		for far: float in [1.2,2.0,3.0]:
			for off: float in [-20.0,20.0]:
				for down: float in [0.0,0.4,1.2]:
					var look := way.rotated(deg_to_rad(off))
					var p := spot-way*far
					_stand(p,Vector3(p.x+look.x,1.64-down,p.y+look.y))
					drawn = drawn and job.touched(at)
	t.check(walked,"walking or sprinting past a shell takes it, from sixteen sides")
	t.check(drawn,"a running vacuum takes it with the aim 20 degrees off, level or down")
	_stand(spot+Vector2(0,3),Vector3(spot.x,1.64,spot.y+9))
	t.check(not job.touched(at),"but not behind the visitor's back")
	_stand(spot+Vector2(0,7),at)
	t.check(not job.touched(at),"nor from across the hall")
	hall.tool.set_suction_active(false)

func _run() -> void:
	j = load("res://game/campaign/journey.gd").new()
	var profile = load("res://game/campaign.gd").new()
	profile.open(Fixture.arg("save-dir"),true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819,profile.hotel_path)
	profile.check_hotel(hotel)
	j.collection = true
	j.open(profile,hotel)
	j.begin()
	j.visited = 2047
	hotel.settings["low_graphics"] = true
	hotel.settings["volume"] = 0.0
	j._select(9)
	set_meta("journey_session",j)
	hall = Hall.new()
	root.add_child(hall)
	current_scene = hall
	await process_frame
	hall.set_physics_process(false)
	hall._resume()
	hall.tidal_crossing.taken = true
	hall.tidal_crossing.set_process(false)
	hall.field.recipe.clam_waits = false
	hall.deliveries.show_node.set_process(false)
	job = hall.deliveries.show_node.errand
	_live(0.2)
	t.check(job.items.is_empty() and not job._ribbon.visible,"nothing of a job shows before the tide")
	# Every mark lies on open floor, away from rails and fittings.
	var clear := true
	for p: Vector2 in Errand.SHELLS:
		clear = clear and hall.room.contains_player(p)
	for i in Errand.PIECES+1:
		clear = clear and hall.room.contains_player(Errand.trail(float(i)/Errand.PIECES))
	t.check(clear,"shells and trail lie where a visitor can stand")
	var steps := true
	for i in Errand.PIECES:
		steps = steps and Front.reach(Front.EBB,Errand.trail(float(i+1)/Errand.PIECES)) > Front.reach(Front.EBB,Errand.trail(float(i)/Errand.PIECES))
	t.check(steps,"the ebb takes the trail from its start to its end")
	var dry := true
	for i in range(1,Errand.SHELLS.size()):
		dry = dry and Front.reach(Front.SPRING,Errand.SHELLS[i]) > Front.reach(Front.SPRING,Errand.SHELLS[i-1])
	t.check(dry,"the closing fronts take the outer shells first")
	t.check(Errand.money(1050000) == "1.05M" and Errand.money(1200000) == "1.2M" and Errand.money(400000) == "400k","money is written short")

	_start(0)
	_live(12.0)
	t.check(not job.open and _goal().begins_with("Tide 1 of 4: vacuum"),"the first tide is about its lines")
	_end()

	# The bottles: hold the vacuum on each.
	_start(1)
	_stand(Vector2(4,5),Vector3(4,1.6,9))
	_live(9.0)
	t.check(_goal().begins_with("Vacuum the bottles: $") and _goal().ends_with("all: double"),"the second tide asks for bottles (%s)" % _goal())
	t.check(_goal().length() <= 45,"in one short line")
	t.check(hall.link.guidance() != Vector2.ZERO,"the arrow shows one")
	var cash: int = hall.tour.cash
	for i in 3:
		var item = job.items[i]
		var at: Vector3 = item.node.global_position
		_stand(Vector2(at.x-2.0,at.z),at)
		_live(0.6)
		t.check(item.state == 0,"bottle %d needs the vacuum" % i)
		hall.tool.set_suction_active(true)
		_live(0.2)
		t.check(item.state == 0,"and a steady hand")
		_live(0.4)
		t.check(item.state == 1,"then it comes along")
		hall.tool.set_suction_active(false)
	_live(0.1)
	var full: int = job.worth()
	t.check(hall.tour.cash == cash+full and hall.deliveries.show_node.tips == full,"all three pay the whole bonus (%d)" % full)
	t.check(hall.notice.begins_with("All 3 bottles"),"and say so")
	t.check(_goal().begins_with("Tide 2 of 4: vacuum"),"then the wave lines have the word")
	_end()

	# The shells, half of them.
	_start(2)
	t.check(_goal().begins_with("Walk over the shells: $") and _goal().length() <= 45,"the third tide asks for shells (%s)" % _goal())
	cash = hall.tour.cash
	_grips()
	for i: int in [1,0,2]:
		var p: Vector2 = Errand.SHELLS[i]
		hall.tool.set_suction_active(true)
		_stand(p+Vector2(0,1.8),job.items[i].node.position)
		_live(0.5)
		t.check(job.items[i].state > 0,"shell %d comes along" % i)
		hall.tool.set_suction_active(false)
	t.check("Shells 3/6" in _goal(),"the goal counts them")
	_stand(Vector2(0,9.2),Vector3(0,1.6,12))
	_live(20.0)
	t.check(job.open,"the last shell waits for the crest")
	_live(11.0)
	t.check(not job.open and hall.tour.cash == cash+2*full/4,"three of six pay a quarter")
	t.check(hall.notice.begins_with("3 of 6 shells"),"and the notice counts them")
	_end()
	t.check(job.items.is_empty(),"nothing is left lying about")

	# The trail in one lap, with the vacuum held.
	_start(3)
	var whole: PackedFloat32Array = job.lit.duplicate()
	for i in job.lit.size()-10:
		job.lit[i] = 0.0
	t.check(not "double" in _goal() and job.attainable()==10 and _goal().length() <= 45,"what the water took is no longer promised (%s)" % _goal())
	job.lit = whole
	t.check(_goal().begins_with("Vacuum the gold trail: ") and "all pays double" in _goal() and _goal().length() <= 45,"the last tide asks for the trail (%s)" % _goal())
	cash = hall.tour.cash
	hall.tool.set_suction_active(true)
	for i in 48:
		var here := Errand.trail(minf(1.0,float(i)/47.0))
		var ahead := Errand.trail(minf(1.0,float(i+4)/47.0))
		_stand(here,Vector3(ahead.x,0.0,ahead.y+0.01))
		_live(0.25)
	t.check(not job.open and hall.tour.cash == cash+4*full,"one lap in twelve seconds pays the whole bonus")
	hall.tool.set_suction_active(false)
	_end()
	t.check(not job._ribbon.visible and hall.field.released == 4,"the ribbon is gone after the tide")
	t.finish(self)
