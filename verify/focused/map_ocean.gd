extends SceneTree
## Ocean-specific source fixture. The general collection fixture covers
## field conservation and restore. Here the floor, sights and meshes agree.
const Fixture = preload("res://verify/focused/fixture.gd")
const Layout = preload("res://game/scale/maps/ocean/layout.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const Station = preload("res://game/scale/service_station.gd")
const Ship = preload("res://game/campaign/mail_ship.gd")
const Field = preload("res://game/scale/field.gd")
const CONTACT = preload("res://game/scale/deck.gdshader")
const STAGE := Plan.OCEAN
const DECKS := ["DeparturesTerrazzo","FreightApron","CedarCauseway","LimestoneLanding"]
const MOVING := ["CircularBaggageBelt","ClockSweep","TravellingSpreader","FresnelLens","MooredMailSkiff"]
var t := Fixture.new("map-ocean")
var area: Plan.Surface


func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	var field := Field.new()
	if not t.check(field.setup_hall(STAGE,0,{},true,true) and field.fringe_recipe==Field.MAP_FRINGE,
			"new visit starts on the mapped Ocean Terminal"):
		t.finish(self)
		return
	area = field.floor_area
	if not t.check(area.hall==STAGE and area.targets.size()==3,"three physical stations"):
		t.finish(self)
		return
	_routes()
	_controls(field)
	_geometry(false,false)
	_geometry(false,true)
	_geometry(true,false)
	t.finish(self)


func _walk(stops: Array[Vector2]) -> bool:
	for i in range(1,stops.size()):
		var a := stops[i-1]
		var b := stops[i]
		if not area.same_area(a,b) or not area.same_area(b,a):
			return false
		var count := maxi(1,ceili(a.distance_to(b)/0.08))
		for step in count+1:
			var p := a.lerp(b,float(step)/count)
			if not Plan.contains_player(STAGE,p,area) or not Station.accessible(p,true):
				return false
	return true


func _routes() -> void:
	var m := area.landmarks
	var start := Vector2(0,8)
	var west := Vector2(-10.82,-1.83)
	var east := Vector2(10.82,1.83)
	t.check(Station.in_reach(start) and _walk([Vector2(-8.76,9.30),Vector2(-7.43,8.84),
		start,Vector2(7.43,8.84),Vector2(8.76,9.30)]) and _walk([start,Plan.GUEST_KEYS[STAGE],
		Vector2(0,-8.83),Vector2(-1.33,-9.30)]),"all three arrivals, station and key share the aisle")
	t.check(_walk([start,m.site_0,Vector2(-8.95,2.10),m["Clock promenade"],west])
		and _walk([west,Vector2(-8.95,-3.03),Vector2(-8.95,-6.96),m["West arch"],
			m["Container passage"],m["Loading bay"],m["Crane rail"]]),
		"west mail, sorter and walk-through container join the outer crane rail")
	t.check(_walk([m["Crane rail"],Vector2(-1.53,-18.01),Vector2(-1.53,-14.6),
		m.site_1,Vector2(-3.35,-9.2),Vector2(0,-8.83)]),"return beside the container leads to the north door")
	t.check(_walk([start,m["Porters' scales"],east,Vector2(10.86,-1.75),m["Packet boat lookout"],
		Vector2(8.50,-1.75),m["East arch"],m["Quay crossing"],m.site_1]),
		"east mail and packet boat lookout have a second route to the crane")
	t.check(_walk([m["Quay crossing"],m["Pier head"],m["Pier bend"],m["Landing"],
		Vector2(4.95,-31.9),m["Keeper's walk"],Vector2(5.40,-36.54),m["Lantern terrace"],
		Vector2(12.78,-36.40),m.site_2,Vector2(11.77,-29.71),m["Landing"]]),
		"pier reaches the skiff on either side of the tower")
	t.check(not area.same_area(m["Loading bay"],m["Keeper's walk"])
		and not area.same_area(m["West arch"],Vector2(-7.15,-2.0))
		and not area.same_area(Vector2(5.0,-33.85),Vector2(13.0,-33.85)),
		"open water, clock and lighthouse all block shortcuts")
	for i in 2:
		var p := west if i==0 else east
		var chute: Vector2 = Plan.MAIL_CHUTES[i]
		var eye := Vector3(p.x,1.64,p.y)
		var mouth := Vector3(chute.x-signf(chute.x)*0.52,1.24,chute.y)
		t.check(p.distance_to(chute)<2.50 and area.clear_sight(eye,mouth),"clear mail approach %d"%i)


func _controls(field: Field) -> void:
	for i in 3:
		var stand: Vector2 = area.landmarks["site_%d"%i]
		var hit := area.targets[i]
		var foot := Vector2(hit.x,hit.z)
		t.check(is_equal_approx(stand.distance_to(foot),1.55) and not area.open_floor(foot)
			and not Plan.contains_player(STAGE,foot,area),"console %d has a solid body and a clear stance"%i)
		for height: float in [0.0,field.footing(stand)]:
			var eye := Vector3(stand.x,1.64+height,stand.y)
			var ray := eye.direction_to(hit)
			t.check(area.clear_sight(eye,hit) and area.console_at(eye,ray)==i
				and area.console_at(eye,-ray)==-1,"one visible forward control %d on loaded and bare tile"%i)
	var rooms := [0,0,0]
	for c in field.cell_count:
		if not field.remaining[c]:
			continue
		var p := field.centers[c]
		if p.y< -27.8:
			rooms[2] += field.remaining[c]
		elif p.y< -18.65 and p.x>4.0:
			rooms[1] += field.remaining[c]
		elif p.y< -10.28:
			rooms[0] += field.remaining[c]
	t.check(rooms.min()>0,"yard, pier and island each carry real paper IDs")


func _area(path: PackedVector2Array) -> float:
	var twice := 0.0
	for i in path.size():
		twice += path[i-1].cross(path[i])
	return absf(twice)*0.5


func _passage(mesh: Mesh, path: Array[Vector2]) -> bool:
	var faces := mesh.get_faces()
	for j in range(1,path.size()):
		var a := path[j-1]
		var b := path[j]
		var side := a.direction_to(b).orthogonal()
		for d: float in [-0.86,0.0,0.86]:
			for h: float in [0.16,1.64,3.12]:
				var start := Vector3(a.x+side.x*d,h,a.y+side.y*d)
				var end := Vector3(b.x+side.x*d,h,b.y+side.y*d)
				for i in range(0,faces.size(),3):
					if Geometry3D.segment_intersects_triangle(start,end,faces[i],faces[i+1],faces[i+2])!=null:
						return false
	return true


func _geometry(low: bool, reduced: bool) -> void:
	var scene := Layout.new()
	root.add_child(scene)
	scene.build(low,reduced)
	var expected := _area(area.outline)
	for foundation in area.islands:
		expected -= _area(foundation)
	var measured := 0.0
	var flat := true
	var materials := true
	for title: String in DECKS:
		var deck := scene.get_node(title) as MeshInstance3D
		var finish := deck.get_active_material(0)
		if low:
			materials = materials and finish is StandardMaterial3D
		else:
			var stone := finish as ShaderMaterial
			materials = materials and stone!=null and stone.shader==CONTACT \
				and stone.get_shader_parameter(&"quiet_light")==reduced
		var faces := deck.mesh.get_faces()
		for i in range(0,faces.size(),3):
			var cross := (faces[i+2]-faces[i]).cross(faces[i+1]-faces[i])
			flat = flat and cross.y>0 and faces[i].y==0 and faces[i+1].y==0 and faces[i+2].y==0
			measured += cross.y*0.5
	t.check(flat and absf(measured-expected)<0.02,"four flush decks cover only the surveyed floor")
	t.check(materials,"the host can bind contact to all four decks, with matte paving on Low")
	var hall := (scene.get_node("HarbourArches") as MeshInstance3D).mesh
	var cargo := (scene.get_node("OpenContainerAndFreight") as MeshInstance3D).mesh
	var rails := (scene.get_node("QuayWallsAndMoorings") as MeshInstance3D).mesh
	var m := area.landmarks
	t.check(_passage(hall,[m["West arch"],m["Container passage"]])
		and _passage(cargo,[m["West arch"],m["Loading bay"]]),
		"the visible west arch and container are open all the way through")
	t.check(_passage(hall,[Vector2(7.75,-8.14),m["Quay crossing"]])
		and _passage(hall,[Vector2(10.86,-1.75),m["Packet boat lookout"]])
		and _passage(rails,[Vector2(10.86,-1.75),m["Packet boat lookout"]]),
		"the east arch and packet-boat lookout have no low glass or rail")
	t.check(_passage(rails,[m["Quay crossing"],m["Pier head"],m["Pier bend"],m["Landing"]]),
		"no mooring rope closes either end of the causeway")
	# The complete liner is beyond a separating plane east of the final
	# packet-boat position, leaving space for its 3.64 m projecting bow.
	var liner := scene.get_node("OceanLiner") as MeshInstance3D
	var normal := Vector3.RIGHT.rotated(Vector3.UP,PI/2.0-0.815)
	var clearance := INF
	for part: MeshInstance3D in [liner,liner.get_node("Gangway"),scene.get_node("Pontoon")]:
		var pose := liner.transform if part != liner and part.get_parent() == liner else part.transform
		for p in part.mesh.get_faces():
			clearance = minf(clearance,(pose*p-Ship.END).dot(normal))
	t.check(clearance>3.90 and (Ship.BERTH-Ship.END).dot(normal)<0,"liner clears the outbound channel")
	var before: Array[Transform3D] = []
	for title: String in MOVING:
		before.append((scene.get_node(title) as Node3D).transform)
	scene.advance(3.50)
	var poses: Array[Transform3D] = []
	for i in MOVING.size():
		var pose := (scene.get_node(MOVING[i]) as Node3D).transform
		poses.append(pose)
		t.check(pose.is_equal_approx(before[i])==(low or reduced),MOVING[i]+" respects both quiet modes")
	var optic := scene.get_node("FresnelLens") as MeshInstance3D
	var turned := (optic.transform*optic.mesh.get_aabb()).get_center()
	t.check(Vector2(turned.x,turned.z).distance_to(Layout.BEACON)<0.5,"the lens turns inside its lantern")
	scene.advance(17.50)
	scene.advance(3.50)
	for i in MOVING.size():
		t.check((scene.get_node(MOVING[i]) as Node3D).transform.is_equal_approx(poses[i]),
			MOVING[i]+" uses the supplied absolute time")
	scene.free()
