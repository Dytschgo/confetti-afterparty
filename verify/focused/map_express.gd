extends SceneTree
## Focused source fixture for the mapped Midnight Express. All columns and
## snapshots live in memory. No profile, campaign, graphics or audio startup.
const Fixture = preload("res://verify/focused/fixture.gd")
const Layout = preload("res://game/scale/maps/express/layout.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const Field = preload("res://game/scale/field.gd")
const GuestKey = preload("res://game/scale/lost_key.gd")
const Station = preload("res://game/scale/service_station.gd")
const Collector = preload("res://game/scale/ride_collector.gd")
const STAGE := Plan.EXPRESS
const DOCK := Vector2(0,8)
const AISLE := Vector2(0,-0.5)
var t := Fixture.new("map-express")
var area: Plan.Surface

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	area = Plan.surface(STAGE,true)
	if not t.check(area.hall == STAGE and area.targets.size() == 3 and area.shaped(),
			"catalog binds the complete Midnight Express"):
		t.finish(self)
		return
	_paths()
	_vehicle()
	_paper()
	_geometry(false)
	_geometry(true)
	t.finish(self)

func _free(p: Vector2) -> bool:
	return Plan.contains_player(STAGE,p,area) and Station.accessible(p,true) and p.distance_to(Plan.service(STAGE))>=0.46

func _ride_space(p: Vector2) -> bool:
	return _free(p) and not Station.reserved(p)

func _path(points: Array[Vector2], vehicle: Collector = null) -> bool:
	for i in range(1,points.size()):
		var a := points[i-1]
		var b := points[i]
		if not area.same_area(a,b):
			return false
		var heading := -Vector2.UP.angle_to(b-a)
		var n := maxi(1,ceili(a.distance_to(b)/0.10))
		for j in n+1:
			var pos := a.lerp(b,float(j)/n)
			if not _free(pos) or (vehicle != null and not vehicle._fits(pos,heading,_ride_space)):
				return false
	return true

func _paths() -> void:
	var s := area.landmarks
	t.check(Station.in_reach(DOCK) and _path([Vector2(-8.76,9.30),DOCK,Vector2(8.76,9.30)])
			and _path([DOCK,Vector2(0,4),GuestKey.SITES[STAGE],AISLE,Vector2(-8.76,-9.30)]),
			"the station and key connect to all three physical door landings")
	t.check(_path([AISLE,s.site_0,Vector2(-15.7,-3.8),s["signal"],Vector2(-21.1,-3.8),s.switchback,
			Vector2(-21.1,3.25),s.mail,Vector2(-15.7,2.39),s.site_0]),
			"the junction table has a complete walking loop")
	t.check(_path([AISLE,s.site_1,Vector2(15.6,-3.8),s.porter,Vector2(21.6,-3.8),s.van,
			Vector2(21.6,3.7),Vector2(18.5,3.7),Vector2(15.6,2.3),s.site_1]),
			"the baggage van has two independent approaches")
	t.check(_path([s.van,s.causeway,s.overlook,s.site_2,Vector2(29.45,10.05),s.arrival,
			Vector2(29.35,14.15),Vector2(25,14.15),Vector2(24,11.15),s.overlook]),
			"Summit Run passes under the arch, around the brake and back")
	t.check(not area.same_area(Vector2(9,7),s.overlook) and not _free(Vector2(15,6)),
			"no shortcut through open sky between the main hall and summit")
	for i in 3:
		var stand: Vector2 = s["site_%d" % i]
		var eye := Vector3(stand.x,1.64,stand.y)
		var hit := area.targets[i]
		var direction := eye.direction_to(hit)
		t.check(area.console_at(eye,direction) == i and area.console_at(eye,-direction) == -1
				and not _free(Vector2(hit.x,hit.z)) and area.clear_sight(eye,hit),
				"site %d faces its own solid control without a rear prompt" % i)

func _vehicle() -> void:
	var v := Collector.new()
	if not t.check(v.setup(Plan.park(STAGE),0.0,_ride_space) and v.mount(Vector2(-2.3,8.4)) and v.step_off_point().is_finite(),
			"board and step off the Rail Collector from the service landing"):
		return
	t.check(_path([Plan.park(STAGE),Vector2(-3.55,-0.5),area.landmarks.site_0],v),
			"all nine Collector probes clear the left throat and junction")
	t.check(_path([AISLE,area.landmarks.site_1],v),
			"all nine Collector probes clear the baggage approach")
	t.check(_path([AISLE,Vector2(13.3,-0.5),Vector2(16.9,3.1),Vector2(19,3.93),
			Vector2(22.1,6.3),Vector2(26.2,9.57)],v),
			"the angled viaduct admits the full Collector footprint")

func _paper() -> void:
	var field := Field.new()
	if not t.check(field.setup_hall(STAGE,0,{},true,true) and field.fringe_recipe==Field.MAP_FRINGE,
			"the fresh stage uses the extended paper lattice"):
		return
	# Reach, counts and gates concern the whole hall, deliveries included.
	field.land_all()
	var west := 0
	var east := 0
	var summit := 0
	var count := 0
	var open := true
	for i in field.remaining.size():
		var amount := field.remaining[i]
		if amount == 0:
			continue
		var p := field.centers[i]
		count += amount
		if p.x < -14:
			west += amount
		if p.x > 14 and p.y < 3:
			east += amount
		if p.x > 20 and p.y > 6:
			summit += amount
		if not area.open_floor(p,Station.BOOTH_MARGIN):
			open = false
	t.check(open and count==100000000 and field.live_count==count and field.first[-1]==count
			and mini(west,mini(east,summit)) > 0,"all 100M IDs lie on cleanable surfaces in the hall and wings")
	var key: Vector2 = GuestKey.SITES[STAGE]
	var key_cell := field.grid_at(key.x,key.y)
	t.check(key_cell>=0 and field.remaining[key_cell]>0,"the Express guest key has a covering stack")
	for i in 3:
		var p: Vector2 = area.landmarks["site_%d" % i]
		var eye := Vector3(p.x,1.64+field.footing(p),p.y)
		t.check(area.console_at(eye,eye.direction_to(area.targets[i]))==i,
				"full-height contact at console %d" % i)
	var k := field.grid_at(24.6,8.5)
	if not t.check(k>=0 and field.remaining[k]>0,"the summit bend has a real paper column"):
		return
	field.remaining.fill(0)
	field.remaining[k] = 1
	field.live_count = 1
	var state := field.snapshot()
	var resume := Field.new()
	if not t.check(state.get("map")=="express" and resume.setup_hall(STAGE,0,state,false,false)
			and resume.first == field.first and resume.remaining==field.remaining,
			"the last distant ID survives an in-memory round trip"):
		return
	var p := resume.centers[k]
	var eye := Vector3(p.x,1.64,p.y)
	t.check(resume.pull(eye,Vector3.DOWN,1,0.60,4.0)==1 and resume.live_count==0
			and resume.pull(eye,Vector3.DOWN,1,0.60,4.0)==0,"the final distant scrap is recoverable exactly once")

func _geometry(low: bool) -> void:
	var node := Layout.new()
	root.add_child(node)
	node.build(low,low)
	var floor_mesh := node.get_node("MidnightTerrazzo") as MeshInstance3D
	var data := floor_mesh.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var designed := 0.0
	var measured := 0.0
	var winding := true
	for i in area.outline.size():
		designed += area.outline[i-1].cross(area.outline[i])
	for i in range(0,ids.size(),3):
		var a := v[ids[i]]
		var b := v[ids[i+1]]
		var c := v[ids[i+2]]
		var cross := (b-a).cross(c-a)
		winding = winding and cross.y < 0
		measured += cross.length()
	t.check(winding and absf(measured-absf(designed))<0.02,"triangles face upward and cover the complete surveyed floor")
	var engine := node.get_node("ParcelSpecial") as Node3D
	var before := engine.transform
	node.advance(2.45)
	var pose := engine.transform
	node.advance(9.0)
	node.advance(2.45)
	t.check((before==pose)==low and engine.transform.is_equal_approx(pose),
			"the miniature follows absolute time and respects reduced motion")
	for key: String in ["ClocktowerJunction","VelvetLimited","SummitRun","MountainStation","MidnightClock"]:
		var feature := node.get_node(key) as MeshInstance3D
		t.check(feature != null and feature.mesh.get_surface_count()>0,key+" is present in both presets")
	if not low:
		var deck := floor_mesh.get_active_material(0) as ShaderMaterial
		t.check(deck != null and is_equal_approx(float(deck.get_shader_parameter("carriage_x")),-fposmod(2.45*3.7,10.3)),
				"floor reflections stay aligned with the full-size moving carriages")
	node.free()
