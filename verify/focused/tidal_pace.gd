extends SceneTree
## How long a player spends in the Tidal Observatory. A simulated player runs
## the real play loop: turns at a human speed, walks to the nearest paper, holds
## the vacuum, casts skills when rested and unloads a full bag. It skips the
## games, so their time comes on top. Headless, faster than real time.
##   --save-dir=<new> --gear=lean|mid|rich [--skip-crossing] [--no-tide]
const Fixture = preload("res://verify/focused/fixture.gd")
const Hall = preload("res://game/scale/grand_tour.gd")
const Staged = preload("res://verify/fixtures/staged_skills.gd")
const GEAR := {
	"lean":{"vacuum":1,"motor":8,"bag":11,"pull":4,"speed":4,"wide":4,"reach":4,"walk":4,"sprint":4},
	"mid":{"vacuum":1,"motor":9,"bag":12,"pull":5,"speed":5,"wide":5,"reach":5,"walk":5,"sprint":5},
	"rich":{"vacuum":1,"motor":11,"bag":13,"pull":7,"speed":7,"wide":7,"reach":7,"walk":6,"sprint":6}}
# Shockwave is automatic. Lean keeps only the passive, the other two
# profiles also cast the two skills that unlocked it on their old C/X keys.
const BUILDS := {
	"lean":{"annihilator":3,"typhoon_drones":3,"shock":1},
	"mid":{"annihilator":3,"typhoon_drones":3,"shock":2},
	"rich":{"annihilator":4,"typhoon_drones":4,"shock":3}}
const DT := 1.0/30.0
const TURN := 2.6
const LIMIT := 900.0
var t := Fixture.new("tidal-pace")
var hall
var down := {}
var banned := {}
var idle := 0.0
var counted := 0
var clock := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _hold(code: int, on: bool) -> void:
	if down.get(code,false) == on:
		return
	down[code] = on
	var e: InputEvent
	if code == MOUSE_BUTTON_LEFT:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
	else:
		e = InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _face(target: Vector3) -> float:
	var eye: Camera3D = hall.eye
	var d := target-eye.position
	var yaw := wrapf(atan2(-d.x,-d.z)-eye.rotation.y,-PI,PI)
	var pitch := clampf(atan2(d.y,Vector2(d.x,d.z).length()),-1.2,1.0)-eye.rotation.x
	eye.rotation.y += clampf(yaw,-TURN*DT,TURN*DT)
	eye.rotation.x += clampf(pitch,-TURN*DT,TURN*DT)
	return absf(yaw)

## The heap worth going for: how much one brush width holds there, against the
## time to turn and walk to it. The final scraps are simply the nearest ones.
func _choose(eye: Camera3D) -> Vector3:
	var field = hall.field
	var bins := {}
	var step := 1.2
	for z in range(1,field.rows,3):
		for x in range(1,field.cols,3):
			var c: int = z*field.cols+x
			var n: int = field.remaining[c]
			if n:
				var p: Vector2 = field.centers[c]
				var key := Vector2i((p/step).floor())
				var was: Vector3 = bins.get(key,Vector3.ZERO)
				bins[key] = was+Vector3(p.x*n,p.y*n,n)
	var here := Vector2(eye.position.x,eye.position.z)
	var ahead := Vector2(-sin(eye.rotation.y),-cos(eye.rotation.y))
	var enough: float = hall.tour.power(24)*8.0
	var best := 0.0
	var spot := Vector2.INF
	for key: Vector2i in bins:
		if banned.get(key,0.0) > clock:
			continue
		var sum: Vector3 = bins[key]
		var at := Vector2(sum.x,sum.y)/sum.z
		var away := at-here
		var seconds: float = 0.5+absf(ahead.angle_to(away))/TURN+maxf(0.0,away.length()-3.5)/3.5
		if not field.floor_area.same_area(here,at):
			seconds += 2.5
		var score := minf(sum.z*9.0,enough)/seconds
		if score > best:
			best = score
			spot = at
	if not spot.is_finite():
		return field.nearest(eye.position)
	if float(field.floor_left())/field.total < 0.004:
		return field.nearest(eye.position)
	return Vector3(spot.x,maxf(0.0,minf(field.height(spot)*0.8,eye.position.y-0.3)),spot.y)

## What the tide's own job asks for now.
func _mark(errand, here: Vector2) -> Vector3:
	var best := Vector3.INF
	if errand.wave == 3:
		var i: int = errand.next_piece()
		if i >= 0:
			var p: Vector2 = errand._path[mini(i+1,errand._path.size()-1)]
			return Vector3(p.x,errand._ground(p),p.y)
		return best
	for item in errand.items:
		if item.state == 0 and item.node.visible:
			var p: Vector3 = item.node.position
			if errand.wave == 2:
				return p
			if Vector2(p.x,p.z).distance_to(here) < Vector2(best.x,best.z).distance_to(here):
				best = p
	return best

func _run() -> void:
	var gear: String = Fixture.arg("gear","mid")
	var j = load("res://game/campaign/journey.gd").new()
	var profile = load("res://game/campaign.gd").new()
	profile.open(Fixture.arg("save-dir"),true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819,profile.hotel_path)
	profile.check_hotel(hotel)
	j.collection = true
	j.open(profile,hotel)
	j.begin()
	j.visited = 2047
	j.kit.cash = 900000000
	var equipped := Staged.equipment(j,GEAR[gear]) and Staged.prepare(j,BUILDS[gear])
	if gear == "lean":
		equipped = equipped and j.fit_skill("",0) and j.fit_skill("",1)
	else:
		equipped = equipped and j.fit_skill("annihilator",1) and j.fit_skill("typhoon_drones",2)
	if not equipped:
		push_error("Could not prepare Tidal loadout "+gear)
		quit(1)
		return
	print("PACE gear=%s motor=%d SP=%d skills=%s" % [gear,j.kit.level("motor"),j.skill_rewards().spent,j.kit.belt.equipped_ids()])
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
	if Fixture.flag("no-tide"):
		hall.field.land_all()
	var next_cast := [6.0,14.0,22.0]
	var target := Vector3.INF
	var retarget := 0.0
	var stuck := 0.0
	var detour := -9.0
	var jam := Vector2.INF
	var jams := 0
	var spot := Vector2.ZERO
	var marks := [0.75,0.5,0.25,0.1,0.01]
	var tides := 0
	var job := 0.0
	var paid := 0
	var unload := 0
	var crossed := 0.0
	var had := 0
	var dry := 0.0
	var longest := 0.0
	var dry_sum := 0.0
	var real := Time.get_ticks_msec()
	while clock < LIMIT and hall.field.live_count > 0:
		clock += DT
		if not hall.playing:
			if hall.finds.current and hall.finds.current.has_method("take"):
				hall.finds.current.take()
			elif hall.finds.current:
				hall.finds.current.dismiss()
			hall._resume()
		var eye: Camera3D = hall.eye
		var full: bool = j.kit.count >= j.kit.capacity()
		var here := Vector2(eye.position.x,eye.position.z)
		var crossing = hall.get("tidal_crossing")
		var visiting: bool = crossing != null and not Fixture.flag("skip-crossing") and crossing.wanted()
		if visiting:
			_hold(MOUSE_BUTTON_LEFT,false)
			var way: Vector2 = crossing.route(here)
			var off := _face(Vector3(way.x,1.4,way.y))
			_hold(KEY_W,off < 0.5)
			crossed += DT
			if crossing.prompt(eye):
				hall.link.key(KEY_E)
		elif full:
			_hold(MOUSE_BUTTON_LEFT,false)
			var way: Vector2 = hall.field.paths.next_step(here,true)
			if clock < detour-2.4:
				# Just turned away from a rail: a step or two that way first.
				_hold(KEY_W,true)
			else:
				var off := _face(Vector3(way.x,1.4,way.y))
				_hold(KEY_W,off < 0.6 and not hall._near_station())
			if hall._near_station() and not j.unloading():
				hall.link.key(KEY_E)
				unload += 1
		else:
			retarget -= DT
			if retarget <= 0.0:
				retarget = 0.4
				target = _choose(eye)
			var errand = hall.deliveries.show_node.get("errand") if hall.deliveries else null
			if errand and errand.open and not Fixture.flag("no-jobs"):
				var mark := _mark(errand,here)
				if mark.is_finite():
					target = mark
					job += DT
			if target.is_finite():
				var spot2 := Vector2(target.x,target.z)
				var open: bool = hall.field.floor_area.clear_sight(Vector3(here.x,1.6,here.y),target)
				var near: bool = open and spot2.distance_to(here) < minf(hall._brush_reach(false)*0.8,3.2 if errand and errand.open else INF)
				var way: Vector2 = spot2 if near or (open and clock > detour) else hall.field.paths.next_landmark(here,spot2)
				var off := _face(target if open and clock > detour else Vector3(way.x,target.y,way.y))
				if clock <= detour:
					near = false
				_hold(KEY_W,not near and off < 0.9)
				_hold(MOUSE_BUTTON_LEFT,true)
				idle = idle+DT if near and hall.tour.removed == counted else 0.0
				counted = hall.tour.removed
				if idle > 1.0:
					banned[Vector2i((spot2/1.2).floor())] = clock+5.0
					idle = 0.0
					retarget = 0.0
			for i in 3:
				if clock > next_cast[i] and not j.kit.belt.equipped_id(i).is_empty():
					next_cast[i] = clock+4.0
					hall.link.key([KEY_Q,KEY_C,KEY_X][i])
		stuck = stuck+DT if here.distance_to(spot) < 0.4 and down.get(KEY_W,false) else 0.0
		if stuck == 0.0:
			spot = here
		if stuck > 1.2:
			# A rail in the way: walk round it on the floor plan.
			if clock <= detour+1.0:
				eye.rotation.y += 1.4
			detour = clock+3.0
			stuck = 0.0
			# Wedged in the same corner again: turn to other paper for a while.
			jams = jams+1 if here.distance_to(jam) < 1.0 else 0
			jam = here
			if jams >= 2 and target.is_finite():
				var bin := Vector2i((Vector2(target.x,target.z)/1.2).floor())
				for dz in range(-2,3):
					for dx in range(-2,3):
						banned[bin+Vector2i(dx,dz)] = clock+15.0
				retarget = 0.0
		hall.room.advance_landmark(DT)
		hall._physics_process(DT)
		# These run on the frame clock, which is far slower than this one.
		for part in [hall.get("tidal_crossing"),hall.deliveries.show_node if hall.deliveries else null]:
			if part:
				part.set_process(false)
				part._process(DT)
		if int(clock/DT)%30 == 0:
			await process_frame
		# Time without a single new scrap, apart from the walk and the unloading.
		if hall.tour.removed != had or visiting or full or j.unloading():
			dry = 0.0
			had = hall.tour.removed
		else:
			dry += DT
			dry_sum += DT if dry > 1.0 else 0.0
			longest = maxf(longest,dry)
		var left: float = float(hall.field.live_count)/hall.field.total
		while not marks.is_empty() and left <= marks[0]:
			print("PACE gear=%s left=%d%% at %.0f s" % [gear,int(marks[0]*100),clock])
			marks.pop_front()
		if Fixture.flag("trace") and int(clock/DT)%240 == 0:
			print("PACE %4.0f s  at %s  to %s  bag %d%%  left %.1f%%  lmb %s w %s  '%s'" % [clock,here.snapped(Vector2(.1,.1)),target.snapped(Vector3(.1,.1,.1)),100.0*j.kit.count/j.kit.capacity(),left*100,down.get(MOUSE_BUTTON_LEFT),down.get(KEY_W),hall.hud._prompt_text])
		if hall.deliveries and hall.deliveries.show_node.tips > paid:
			paid = hall.deliveries.show_node.tips
			print("PACE gear=%s bonus at %.0f s: %s" % [gear,clock,hall.notice])
		if hall.field.released > tides:
			tides = hall.field.released
			print("PACE gear=%s tide %d at %.0f s, %.0f%% of the hall still to clean" % [gear,tides,clock,left*100])
	print("PACE gear=%s done=%s seconds=%.0f minutes=%.2f unloads=%d crossing=%.0f jobs=%.0f dry=%.0f longest_dry=%.1f left=%d real=%.0f" % [gear,hall.field.live_count==0,clock,clock/60.0,unload,crossed,job,dry_sum,longest,
			hall.field.live_count,(Time.get_ticks_msec()-real)/1000.0])
	quit()
