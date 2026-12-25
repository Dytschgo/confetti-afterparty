extends SceneTree
## In-memory checks for mapped Neon Arena. No career or profile is opened.
const Fixture = preload("res://verify/focused/fixture.gd")
const Layout = preload("res://game/scale/maps/neon/layout.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const Station = preload("res://game/scale/service_station.gd")
const Field = preload("res://game/scale/field.gd")
const STAGE := 3
const DOCK := Vector2(0,8)
const FLOOR := Vector2(0,-0.5)
var t := Fixture.new("map-neon")
var area: Plan.Surface

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	area = Plan.surface(STAGE,true)
	if not t.check(area.hall==STAGE and area.islands.size()==4 and area.targets.size()==3,
			"Neon has the stage, box seats, kart pit and pinball cabinet"):
		t.finish(self)
		return
	_routes()
	_paper()
	_geometry(false,false)
	_geometry(false,true)
	_geometry(true,false)
	t.finish(self)

func _free(point: Vector2) -> bool:
	return Plan.contains_player(STAGE,point,area) and Station.accessible(point,true)

func _walk(points: Array[Vector2]) -> bool:
	for i in range(1,points.size()):
		var a := points[i-1]
		var b := points[i]
		if not area.same_area(a,b):
			return false
		var n := maxi(1,ceili(a.distance_to(b)/0.10))
		for j in range(n+1):
			if not _free(a.lerp(b,float(j)/n)):
				return false
	return true

func _routes() -> void:
	var s := area.landmarks
	var west := Vector2(-8.76,9.30)
	var east := Vector2(8.76,9.30)
	var north := Vector2(-1.33,-9.30)
	t.check(Station.in_reach(DOCK) and _walk([west,DOCK,east]) and _walk([DOCK,FLOOR,s.orchestra,north]),
			"both south door arrivals and the station connect directly to the onward door")
	t.check(_walk([east,s.east_return,Plan.GUEST_KEYS[STAGE],FLOOR,s.west_return,west]),
			"the guest key and booth approaches are on the open cross aisle")
	t.check(_walk([FLOOR,s.site_0,Vector2(-8.85,-5.73),s.stage_left,Vector2(-8.5,-13.76),
			Vector2(-5.23,-15.9),s.green_room,Vector2(5.23,-15.9),Vector2(8.5,-13.76),
			s.stage_right,Vector2(8.85,-5.73),s.orchestra]),"both curtains open onto the backstage return")
	t.check(_walk([s.west_return,s.site_1,Vector2(-13.21,-2.9),s.pit_lane,Vector2(-20.21,-2.90),
			Vector2(-21.91,-1.95),s.timing_tower,Vector2(-21.91,0.95),Vector2(-20.2,1.92),
			s.home_straight,Vector2(-13.21,1.92),s.site_1]),"two pit walks join behind the timing tower")
	t.check(_walk([s.east_return,s.site_2,Vector2(13.20,-2.59),Vector2(14.53,-3.08),Vector2(16.5,-4.74),
			s.bumper_lane,Vector2(24.1,-4.83),Vector2(26.15,-2.92),s.star_gallery,
			Vector2(25.85,2.12),Vector2(23.75,3.83),s.plunger_lane,Vector2(17.20,3.89),
			Vector2(14.1,1.86),s.site_2]),"the star gallery can be reached along either pinball rail")
	t.check(_walk([s.stage_right,s.sky_walk,Vector2(15.83,-7.68),Vector2(17.35,-5.34),s.bumper_lane]),
			"the high gallery joins the pinball wing to the backstage loop")
	t.check(not area.same_area(s.pit_lane,s.home_straight) and not area.same_area(s.bumper_lane,s.plunger_lane)
			and not area.same_area(s.green_room,s.orchestra) and not area.same_area(s.sky_walk,s.site_2),
			"walking and suction cannot cut through the four solid islands")
	for i in 3:
		var at: Vector2 = s["site_%d"%i]
		var eye := Vector3(at.x,1.64,at.y)
		var hit := area.targets[i]
		var dir := eye.direction_to(hit)
		var point := Vector2(hit.x,hit.z)
		t.check(is_equal_approx(at.distance_to(point),1.55) and _free(at) and not _free(point)
				and area.clear_sight(eye,hit) and area.console_at(eye,dir)==i and area.console_at(eye,-dir)==-1,
				"site %d has a solid, visible control and a facing-only prompt"%i)

func _paper() -> void:
	var field := Field.new()
	if not t.check(field.setup_hall(STAGE,0,{},true,true) and field.fringe_recipe==Field.MAP_FRINGE,
			"new Neon field uses the surveyed deck"):
		return
	# Reach, counts and gates concern the whole hall, deliveries included.
	field.land_all()
	var amount := 0
	var backstage := 0
	var west := 0
	var east := 0
	var rim := -1
	var clear := true
	for i in field.remaining.size():
		var n := field.remaining[i]
		if not n:
			continue
		var p := field.centers[i]
		amount += n
		if p.y < -14.3:
			backstage += n
		if p.x < -15:
			west += n
		if p.x > 15:
			east += n
			if p.x>26.0 and area.bank_distance(p)<1.1 and _free(p):
				rim = i
		if not area.open_floor(p,Station.BOOTH_MARGIN) or field.paths.stance(p)<0:
			clear = false
	t.check(clear and amount==30000000 and field.first[-1]==amount and field.live_count==amount
			and mini(west,mini(east,backstage))>0,"all 30M IDs have reachable stances, including both wings and the rear aisle")
	var key: Vector2 = Plan.GUEST_KEYS[STAGE]
	var cell := field.grid_at(key.x,key.y)
	t.check(cell>=0 and field.remaining[cell]>0,"the guest key starts under a real column")
	for i in 3:
		var p: Vector2 = area.landmarks["site_%d"%i]
		var eye := Vector3(p.x,1.64+field.footing(p),p.y)
		t.check(area.console_at(eye,eye.direction_to(area.targets[i]))==i,"loaded-floor approach %d"%i)
	if not t.check(rim>=0,"the outer pinball gallery holds recoverable fringe paper"):
		return
	field.remaining.fill(0)
	field.remaining[rim] = 1
	field.live_count = 1
	var saved := field.snapshot()
	var restored := Field.new()
	if not t.check(saved.get("map")=="neon" and restored.setup_hall(STAGE,0,saved,false,false)
			and restored.first==field.first and restored.remaining==field.remaining,
			"an isolated last address on the rim survives a checkpoint round trip"):
		return
	var p := restored.centers[rim]
	var eye := Vector3(p.x,1.64,p.y)
	t.check(restored.pull(eye,Vector3.DOWN,1,0.6,4.0)==1 and restored.live_count==0
			and restored.pull(eye,Vector3.DOWN,1,0.6,4.0)==0,"the last distant scrap is recovered exactly once")

func _twice_area(path: PackedVector2Array) -> float:
	var total := 0.0
	for i in path.size():
		total += path[i-1].cross(path[i])
	return absf(total)

func _geometry(low: bool,reduced: bool) -> void:
	var room := Layout.new()
	root.add_child(room)
	room.build(low,reduced)
	var deck := room.get_node("MidnightTerrazzo") as MeshInstance3D
	var arrays := deck.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var measured := 0.0
	var designed := _twice_area(area.outline)
	for hole in area.islands:
		designed -= _twice_area(hole)
	var upward := true
	for i in range(0,indices.size(),3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i+1]]
		var c := vertices[indices[i+2]]
		var normal := (b-a).cross(c-a)
		upward = upward and normal.y<0.0 and a.y==0.0 and b.y==0.0 and c.y==0.0
		measured += normal.length()
	t.check(upward and absf(measured-designed)<0.02,"indexed floor covers the exact plan less all island footprints")
	var ink := deck.get_active_material(0) as ShaderMaterial
	t.check(ink==null if low else ink!=null and ink.shader==Layout.DECK
			and ink.get_shader_parameter("quiet_light")==reduced,"deck contact and motion match the graphics preset")
	var hall := room.get_node("NeonHall") as MeshInstance3D
	var names := PackedStringArray()
	for i in hall.mesh.get_surface_count():
		var glass := hall.mesh.surface_get_material(i) as StandardMaterial3D
		if glass:
			names.append(glass.resource_name)
	t.check(names==PackedStringArray(["Lens","Accent"]),"both original encore channels are present")
	var plates := room.find_children("*","Label3D",true,false)
	for i in 3:
		var title: String = ["Stage Drums","Rooftop Circuit","Star Pinball"][i]
		var stand: Vector2 = area.landmarks["site_%d"%i]
		var marked := false
		for node in plates:
			var plate := node as Label3D
			if plate.text != title:
				continue
			var at := Vector2(plate.position.x,plate.position.z)
			var face := Vector2(plate.basis.z.x,plate.basis.z.z)
			var hit := area.targets[i]
			marked = at.distance_to(Vector2(hit.x,hit.z))<0.25 and face.dot(at.direction_to(stand))>0.99
		t.check(marked,title+" is signed on its own cabinet facing the player")
	if low or reduced:
		room.advance(28.1)
		t.check(not room.has_node("SilverBall") and not room.has_node("PaceKart")
				and room.find_children("*","MeshInstance3D",true,false).size()<=8,
				"stationary exhibits are folded into the eight static mesh assemblies")
	else:
		var kart := room.get_node("PaceKart") as Node3D
		var ball := room.get_node("SilverBall") as Node3D
		var bat := room.get_node("StarboardFlipper") as Node3D
		var cap := room.get_node("Mushroom1") as Node3D
		var first := [kart.transform,ball.transform,bat.transform,cap.transform]
		room.advance(0.174)
		t.check(kart.transform!=first[0] and ball.transform!=first[1] and bat.transform!=first[2],
				"the pace kart, tilted ball and working paddle move together")
		room.advance(1.15)
		t.check(cap.transform!=first[3],"the far bumper depresses on contact")
		room.advance(0)
		t.check(first==[kart.transform,ball.transform,bat.transform,cap.transform],"absolute time restores the same poses")
	room.free()
