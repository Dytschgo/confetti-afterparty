extends SceneTree
## In-memory only. The same field and station code serves all eight contours.
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/scale/field.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const Surface = preload("res://game/campaign/room_surface.gd")
const Service = preload("res://game/scale/service_passage.gd")
const Station = preload("res://game/scale/service_station.gd")
const Records = preload("res://game/campaign/activity_record.gd")
const GardenPass = preload("res://game/scale/garden_pass.gd")
var t := Fixture.new("collection-maps")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	t.check(not Plan.Maps.LAYOUTS.has(Plan.SUNRISE) and Plan.Maps.LAYOUTS.size()==8,
			"Ballroom stays on its original gallery floor")
	for path: String in Plan.Maps.LAYOUTS.values():
		t.check(not ResourceLoader.has_cached(path),"field starts without "+path)
	var ocean := Plan.surface(Plan.OCEAN,true)
	t.check(ocean.hall==Plan.OCEAN and not ResourceLoader.has_cached(Plan.Maps.LAYOUTS[Plan.EXPRESS]),
			"Ocean can be mapped without loading Express")
	var overlay = load("res://ui/journey_overlay.gd")
	var layouts: Array = overlay.HALL_LAYOUTS
	for stage: int in Plan.Maps.LAYOUTS:
		var hall: String = Plan.Identity.HALLS[stage]
		var path: String = Plan.Maps.LAYOUTS[stage]
		t.check(path.get_base_dir().get_file()==("orbital" if hall=="orbit" else hall)
				and layouts.size()==Plan.Maps.LAYOUTS.size() and ResourceLoader.has_cached(path)
				and layouts[stage-1]==Plan.Maps.layout(stage),hall+" layout ready in its physical slot")
		_room(stage)
		await process_frame
	t.finish(self)

func _room(stage: int) -> void:
	var title: String = Plan.Identity.HALLS[stage]+" "
	var f := Field.new()
	if not t.check(f.setup_hall(stage,0,{},true,true) and f.fringe_recipe==Field.MAP_FRINGE \
			and f.floor_area.hall==stage and f.paths!=null,title+"mapped first visit"):
		return
	# Reach, counts and gates concern the whole hall, deliveries included.
	f.land_all()
	t.check(f.cols%Field.TILE_SPAN==0 and f.rows%Field.TILE_SPAN==0 and f.cell_count>Field.CELLS \
			and f.cell_count==f.rows*f.cols and f.cell_count<=Field.MAX_CELLS,title+"expanded whole chunks")
	var area: Surface = f.floor_area
	var forward := Plan.forward_door(stage)
	for point: Vector2 in [Vector2(0,8),Vector2(Plan.BACK_DOOR.x-1.33,9.3),
			Vector2(Plan.HOTEL_DOOR.x+1.33,9.3),Vector2(forward.x-1.33,-9.3),Vector2(forward.x,-8.8)]:
		t.check(_connected(f,point),title+"arrival or gate landing "+str(point))
	for label: String in area.landmarks:
		var at: Vector2 = area.landmarks[label]
		t.check(_connected(f,at),title+"connected "+label)
	t.check(area.targets.size()==(3 if stage in Plan.Maps.GAMES else 0),title+"registered instruments")
	for i in area.targets.size():
		var stand: Vector2 = area.landmarks["site_%d"%i]
		var eye := Vector3(stand.x,1.64,stand.y)
		var face := eye.direction_to(area.targets[i])
		t.check(area.console_at(eye,face)==i and area.console_at(eye,-face)==-1,title+"one facing control "+str(i))
		var from := Vector2(forward.x,-8.8)
		var walkable := true
		for step in 120:
			if from.distance_to(stand)<0.8:
				break
			var turn := f.paths.next_landmark(from,stand)
			if not turn.is_finite() or from==turn or not f.paths._walk_line(from,turn):
				walkable = false
				break
			from = turn
		t.check(walkable and from.distance_to(stand)<0.8, title+"follow the exit guide to cabinet "+str(i))
	if Plan.has_service(stage):
		_passage(stage,title)
	if stage==Plan.WINTER:
		_winter(f)
	var key: Vector2 = Plan.GUEST_KEYS[stage]
	var cover := f.grid_at(key.x,key.y)
	t.check(cover>=0 and f.remaining[cover]>0 and _connected(f,key),title+"recoverable guest key")
	var valid := true
	var count := 0
	var outside := -1
	var farthest := 0.0
	for c in f.cell_count:
		if not f.remaining[c]:
			continue
		count += f.remaining[c]
		var p := f.centers[c]
		if not area.open_floor(p,Station.BOOTH_MARGIN) or f.grid_at(p.x,p.y)!=c or f.paths.stance(p)<0:
			valid = false
			break
		var away := maxf(absf(p.x)-Plan.HALF_X,absf(p.y)-Plan.HALF_Z)
		if away>farthest and _connected(f,p):
			farthest = away
			outside = c
	t.check(valid and f.first[-1]==count and count==f.live_count and count==Plan.Identity.HALL_TOTALS[stage],
			title+"every assigned ID is on reachable, uncovered paving")
	if not t.check(outside>=0,title+"live paper in the extension"):
		return
	var p := f.centers[outside]
	var point := f.paths.next_step(p,false)
	t.check(point.is_finite() and area.same_area(p,point),title+"next exit turn stays within the contour")
	f.remaining.fill(0)
	f.remaining[outside] = 1
	f.live_count = 1
	var saved := f.snapshot()
	var wrong := saved.duplicate()
	wrong.map = "sunrise"
	t.check(not Field.new().setup_hall(stage,0,wrong,true,true),title+"wrong map cannot reinterpret the IDs")
	var restored := Field.new()
	if not t.check(saved.map==Plan.Identity.HALLS[stage] and restored.setup_hall(stage,0,saved,false,false) \
			and restored.first==f.first and restored.remaining==f.remaining and restored.centers==f.centers,
			title+"one staged far scrap keeps its position and ID after restore"):
		return
	var eye := Vector3(p.x,1.64,p.y)
	t.check(restored.pressure_depth(eye,p,0.6)[outside]==1 and restored.pull(eye,Vector3.DOWN,1)==1 \
			and restored.live_count==0 and restored.pull(eye,Vector3.DOWN,1)==0,title+"outside last scrap pays once")

func _winter(f: Field) -> void:
	var stops := ["North Garden","Station Walk"]
	for side in GardenPass.LANDINGS.size():
		var landing: Vector2 = GardenPass.LANDINGS[side]
		var approach := landing.move_toward(GardenPass.STOPS[side],1.1)
		t.check(f.floor_area.landmarks.get(stops[side])==landing and _connected(f,landing) \
				and _connected(f,approach) and approach.distance_to(GardenPass.STOPS[side])<=GardenPass.REACH,
				"Winter ride landing and return approach "+stops[side])
	# The press brings its own Winter scenery. Keep it out of the field-only check.
	var Press = load("res://game/campaign/winter_press.gd")
	var bar = Press.new()
	root.add_child(bar)
	if t.check(bar.setup(f,true,{},true) and bar._pad_left>0,"mapped Winter press has paper to clear"):
		for jar: Vector2 in Press.JARS:
			t.check(_connected(f,jar+Vector2(0,0.62)),"accessible glass "+str(jar))
	bar.free()

func _connected(f: Field, point: Vector2) -> bool:
	return Plan.contains_player(f.floor_area.hall,point,f.floor_area) and Station.accessible(point,true) \
			and f.paths.stance(point)>=0

func _passage(stage: int, title: String) -> void:
	var s := Service.new()
	s.setup(stage,{},true)
	for site in 3:
		t.check(not s.win_game(site) and s.win_game(site,true) and not s.win_game(site,true),
				title+"one hall win before passage construction "+str(site))
	s.collect()
	t.check(not s.claimed and not s.can_claim(Vector3.ZERO),title+"the prize requires the passage")
	var state := {}
	s.save_to(state)
	s.free()
	var next := Service.new()
	next.setup(stage,state,true)
	t.check(Records.bits(stage+Plan.Identity.HOTEL_COUNT,state)==Records.ALL and next.completed()==3 \
			and not next.claimed and not next.win_game(2,true),title+"reload leaves the prize unclaimed")
	next.free()
