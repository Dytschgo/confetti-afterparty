extends SceneTree
## A disposable, in-memory geometry and paper check. No profile is opened.
const Fixture = preload("res://verify/focused/fixture.gd")
const Layout = preload("res://game/scale/maps/tidal/layout.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const Field = preload("res://game/scale/field.gd")
const Station = preload("res://game/scale/service_station.gd")
const GuestKey = preload("res://game/scale/lost_key.gd")
const STAGE := 7
const DOCK := Vector2(0,8)
const CROSS := Vector2(0,-5.76)
var t := Fixture.new("map-tidal")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var area := Plan.surface(STAGE,true)
	if not t.check(area.hall==STAGE and area.islands.size()==3 and area.targets.size()==3,
			"catalog supplies two coral wells, a tank and three controls"):
		t.finish(self)
		return
	_paths(area)
	_paper()
	for low in [true,false]:
		_mesh(area,low)
	t.finish(self)

func _walk(area: Plan.Surface, points: Array[Vector2]) -> bool:
	for i in range(1,points.size()):
		var a := points[i-1]
		var b := points[i]
		if not area.same_area(a,b):
			return false
		var steps := maxi(1,ceili(a.distance_to(b)/0.10))
		for j in steps+1:
			var p := a.lerp(b,float(j)/steps)
			if not Plan.contains_player(STAGE,p,area) or not Station.accessible(p,true) \
					or p.distance_to(Plan.SERVICE)<0.46:
				return false
	return true

func _paths(area: Plan.Surface) -> void:
	var sites := area.landmarks
	var north := Vector2(-1.33,-9.30)
	var west := Vector2(-8.76,9.30)
	var east := Vector2(8.76,9.30)
	t.check(Station.in_reach(DOCK) and _walk(area,[west,Vector2(-7.43,8.85),DOCK,
			Vector2(7.43,8.85),east]),"both return landings join the station and Glass Undertow dock")
	t.check(_walk(area,[north,Vector2(0,-8.85),CROSS]),"north landing clears its jamb and meets both inner walks")
	t.check(_walk(area,[DOCK,sites["Shell mosaic"],sites["site_1"],Vector2(-2.17,2.32),
			sites["West spiral"],GuestKey.SITES[STAGE],CROSS]),"west inside path passes the pearl cabinet and guest key")
	t.check(_walk(area,[DOCK,sites["site_1"],Vector2(2.45,1.58),sites["East spiral"],
			Vector2(3.05,-2.47),Vector2(1.78,-4.95),CROSS]),"east inside path turns behind the tank")
	t.check(_walk(area,[west,sites["Whale return"],sites["Whale window"],sites["site_0"],
			Vector2(-9.20,-3.50),Vector2(-8.0,-6.80),sites["Northwest fanlight"],
			Vector2(-4.40,-8.50),north]),"whale walk threads both booths and reaches the north threshold")
	t.check(_walk(area,[DOCK,sites["Stern lounge"],Vector2(5.25,8.85),east,sites["Wreck return"],sites["site_2"],
			sites["Liner window"],Vector2(9.10,-4.85),Vector2(7.95,-7.33),Vector2(4.10,-7.40),CROSS]),
			"stern lounge to the submersible, liner and north crossing")
	t.check(not area.same_area(sites["Whale return"],sites["West spiral"]) \
			and not area.same_area(sites["Wreck return"],sites["East spiral"]) \
			and not area.same_area(sites["West spiral"],sites["East spiral"]),
			"no walk or suction shortcut through either reef well or the central tank")
	for i in 3:
		var p: Vector2 = sites["site_%d" % i]
		var console := area.targets[i]
		var eye := Vector3(p.x,1.64,p.y)
		var edge := console.move_toward(eye,0.50)
		t.check(eye.distance_to(console)<2.3 and area.clear_sight(eye,edge)
				and not Plan.contains_player(STAGE,Vector2(console.x,console.z),area),
				"control %d is in sight and its cabinet remains solid" % i)

func _paper() -> void:
	var f := Field.new()
	if not t.check(f.setup_hall(STAGE,0,{},true,true) and f.fringe_recipe==Field.MAP_FRINGE,
			"new Tidal recipe loads in memory"):
		return
	# Reach, counts and gates concern the whole hall, deliveries included.
	f.land_all()
	var count := 0
	var clear := true
	var apron := false
	for cell in f.remaining.size():
		if not f.remaining[cell]:
			continue
		var p := f.centers[cell]
		count += f.remaining[cell]
		if not f.floor_area.open_floor(p,Station.BOOTH_MARGIN) or absf(p.x)>12.42 and \
				(absf(p.y+5.6)<1.26 or absf(p.y-4.6)<1.26):
			clear = false
		if absf(p.x)>12.0:
			apron = true
	t.check(count==70000000 and f.first[-1]==count and f.live_count==count and clear and apron,
			"all 70 million IDs fit the widened open deck, none behind the booth backs")
	var key: Vector2 = GuestKey.SITES[STAGE]
	var cell := f.grid_at(key.x,key.y)
	if not t.check(cell>=0 and f.remaining[cell]>0,"the key has a real covering column"):
		return
	# Isolate one genuine address to distinguish a blocked pull from a miss.
	f.remaining.fill(0)
	f.remaining[cell] = 1
	f.live_count = 1
	var saved := f.snapshot()
	var restored := Field.new()
	if not t.check(saved.get("map")=="tidal" and restored.setup_hall(STAGE,0,saved,false,false)
			and restored.first==f.first and restored.remaining==f.remaining,"one staged last scrap survives reconstruction"):
		return
	var p := f.centers[cell]
	var aim := Vector3(p.x,f.rise,p.y)
	var eye := Vector3(-9.28,1.64,-0.94)
	t.check(restored.pull(eye,eye.direction_to(aim),1,0.60,6.0)==0 and restored.live_count==1,
			"the outer walk cannot reach across the open well")
	eye = Vector3(-3.76,1.64,-1.12)
	t.check(restored.pull(eye,eye.direction_to(aim),1,0.60,6.0)==1 and restored.live_count==0
			and restored.pull(eye,eye.direction_to(aim),1,0.60,6.0)==0,"inside walk takes the last ID exactly once")

func _area(path: PackedVector2Array) -> float:
	var total := 0.0
	for i in path.size():
		total += path[i-1].cross(path[i])
	return absf(total)*0.5

func _mesh(area: Plan.Surface, low: bool) -> void:
	var room := Layout.new()
	root.add_child(room)
	room.build(low,true)
	var mesh := (room.get_node("Promenade") as MeshInstance3D).mesh
	var arrays := mesh.surface_get_arrays(0)
	var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var measured := 0.0
	for i in range(0,triangles.size(),3):
		var a := corners[triangles[i]]
		var b := corners[triangles[i+1]]
		var c := corners[triangles[i+2]]
		measured += (b-a).cross(c-a).length()*0.5
	var designed := _area(area.outline)
	for well in area.islands:
		designed -= _area(well)
	t.check(absf(measured-designed)<0.01,"deck triangulation matches walkable contour minus all three holes")
	var jelly := room.get_node("MoonJellies/MoonBell") as Node3D
	var pod := room.get_node("SunkenGrand/Bathyscaphe") as Node3D
	var before := [jelly.transform,pod.transform]
	room.advance(8.0)
	t.check([jelly.transform,pod.transform]==before,"reduced motion holds both display poses")
	room.free()
