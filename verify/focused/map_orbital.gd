extends SceneTree
## Survey both branches, including the actual extended paper grid. This
## fixture constructs a field in memory without opening a campaign profile.
const Fixture = preload("res://verify/focused/fixture.gd")
const Pavilion = preload("res://game/scale/maps/orbital/layout.gd")
const Scope = preload("res://game/scale/activities/orbital_scope.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const Field = preload("res://game/scale/field.gd")
const Station = preload("res://game/scale/service_station.gd")
const GuestKey = preload("res://game/scale/lost_key.gd")
const Clock = preload("res://game/scale/orbital_clock.gd")
const STAGE := 4
var t := Fixture.new("map-orbital")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var field := Field.new()
	if not t.check(field.setup_hall(STAGE,0,{},true,true) and field.fringe_recipe == Field.MAP_FRINGE,
			"create the mapped Pavilion with a live extended field"):
		t.finish(self)
		return
	# Reach, counts and gates concern the whole hall, deliveries included.
	field.land_all()
	var floor_area := field.floor_area
	_routes(floor_area)
	_paper(field)
	for low in [false,true]:
		await _geometry(floor_area,low)
	t.finish(self)

func _walk(area: Plan.Surface, stops: Array[Vector2]) -> bool:
	for i in range(1,stops.size()):
		var a := stops[i-1]
		var b := stops[i]
		if not area.same_area(a,b) or not area.same_area(b,a):
			return false
		var n := maxi(1,ceili(a.distance_to(b)/0.08))
		for j in n+1:
			var p := a.lerp(b,float(j)/n)
			if not Plan.contains_player(STAGE,p,area) or not Station.accessible(p,true) \
					or p.distance_to(Plan.SERVICE) < 0.46:
				return false
	return true

func _routes(area: Plan.Surface) -> void:
	var points := area.landmarks
	var dock := Vector2(0,8)
	var fork := Vector2(0,4.45)
	var west := Vector2(-9.2,-1)
	var east := Vector2(9.2,1.45)
	t.check(_walk(area,[Vector2(-8.76,9.3),Vector2(-7.43,8.74),dock,
		Vector2(7.43,8.74),Vector2(8.76,9.3)]) and Station.in_reach(dock),
		"both return doors lead to the station and Orrery boarding point")
	t.check(_walk(area,[dock,Clock.SITE,fork,Vector2(0,-7),Vector2(-1.33,-9.3)]),
		"clock and north landing share the central aisle")
	t.check(_walk(area,[fork,GuestKey.SITES[STAGE],Vector2(-9.2,2.45),west,
		points.ice_crossing,points.site_0]),"skiff loop, guest key and Ice Belt crossing work in both directions")
	t.check(_walk(area,[fork,Vector2(9.2,4.70),east,Vector2(10.3,-0.24),Vector2(13.6,-0.39),
		Vector2(15.55,-1.17),points.garden_bridge,Vector2(18.9,-5),Vector2(20.44,-6.21),
		Vector2(22.7,-7.2),points.site_2]),"curved bridge to Twins has a connected return")
	t.check(_walk(area,[west,Vector2(-9.2,-4.8),Vector2(0,-5.1),points.site_1,
		Vector2(9.2,-3.2),east]),"north route behind both islands reaches the eclipse")
	t.check(not area.same_area(west,Vector2(0,-1)) and not area.same_area(east,Vector2(0,1.45)),
		"neither a step nor a pull can cut through an instrument well")
	for i in 3:
		var site: Vector2 = points["site_%d"%i]
		var eye := Vector3(site.x,1.64,site.y)
		var target := area.targets[i]
		var foot := Vector2(target.x,target.z)
		var look := eye.direction_to(target)
		t.check(eye.distance_to(target) < 2.0 and area.clear_sight(eye,target.move_toward(eye,0.45)) \
			and area.console_at(eye,look) == i and area.console_at(eye,-look) == -1 \
			and not Plan.contains_player(STAGE,foot,area) and not area.open_floor(foot),
			"station %d has a visible plate and a solid pedestal"%i)

func _paper(field: Field) -> void:
	var count := 0
	var valid := true
	var stars := 0
	for i in field.cell_count:
		if not field.remaining[i]:
			continue
		var p := field.centers[i]
		count += field.remaining[i]
		if p.distance_to(Clock.SITE) <= Clock.RADIUS:
			stars += 1
		if not field.floor_area.open_floor(p,Station.BOOTH_MARGIN):
			valid = false
	t.check(count == 60000000 and count == field.first[-1] and valid,
			"the full contract occupies open floor with the paper margin")
	var key: Vector2 = GuestKey.SITES[STAGE]
	t.check(stars >= Clock.STARS and field.remaining[field.grid_at(key.x,key.y)] > 0,
			"the marked disc and guest key retain their own active columns")
	# Use genuine occupied addresses well beyond the historical 24 m grid.
	for anchor: Vector2 in [Pavilion.WEST,Pavilion.EAST]:
		var cell := field.grid_at(anchor.x,anchor.y)
		if cell < 0 or field.first[cell+1] <= field.first[cell]:
			var best := -1
			var best_d := 0.85
			for dx in range(-8,9):
				for dz in range(-8,9):
					var c := field.grid_at(anchor.x+dx*0.1,anchor.y+dz*0.1)
					if c >= 0 and field.first[c+1] > field.first[c]:
						var d := Vector2(dx*0.1,dz*0.1).length()
						if d < best_d:
							best_d = d
							best = c
			cell = best
		if not t.check(cell >= 0 and field.first[cell+1] > field.first[cell],
				"the outermost instrument has reachable paper at "+str(anchor)):
			continue
		field.remaining.fill(0)
		field.remaining[cell] = 1
		field.live_count = 1
		var point := field.centers[cell]
		var eye := Vector3(point.x-signf(point.x)*0.81,1.64,point.y)
		var ray := eye.direction_to(Vector3(point.x,field.rise,point.y))
		t.check(field.pressure_depth(eye,point,0.5)[cell] == 1 and field.pull(eye,ray,1) == 1 \
			and field.live_count == 0 and field.pull(eye,ray,1) == 0,
			"the outer last scrap is visible to Q and collectible exactly once at "+str(anchor))

func _area(path: PackedVector2Array) -> float:
	var total := 0.0
	for i in path.size():
		total += path[i-1].cross(path[i])
	return absf(total)*0.5

func _geometry(area: Plan.Surface, low: bool) -> void:
	var scene := Pavilion.new()
	root.add_child(scene)
	scene.build(low,true)
	await process_frame # Label3D lays out its text after entering the tree.
	var plaques := scene.find_children("*","Label3D",true,false)
	for i in Scope.TITLES.size():
		var title: String = Scope.TITLES[i]
		t.check(plaques.any(func(plate: Label3D):
			var size := plate.get_aabb().size
			return plate.position.is_equal_approx(area.targets[i]) and plate.text.replace("\n"," ") == title.to_upper() \
				and size.x > 0 and size.x <= 1.03 and size.y <= 0.36),
			title+" fits the frame at its own playable lectern")
	var deck := scene.get_node("CelestialPaving") as MeshInstance3D
	var vertices := deck.mesh.get_faces()
	var surface := 0.0
	var faces_up := true
	for i in range(0,vertices.size(),3):
		var normal := (vertices[i+2]-vertices[i]).cross(vertices[i+1]-vertices[i])
		faces_up = faces_up and normal.y > 0.0
		surface += normal.y*0.5
	# Outside collision, two sill aprons support the casings and desk.
	var expected := _area(area.outline) + (6.6+19.3)*1.1
	for well in area.islands:
		expected -= _area(well)
	t.check(faces_up and absf(surface-expected) < 0.02,
			"finished deck matches the surveyed rim, two holes and both sill aprons")
	var orbit := scene.get_node("Observatories/BinaryArmillary") as Node3D
	var motion := orbit.transform
	scene.advance(8.0)
	t.check(orbit.transform == motion,"reduced motion holds both graphics presets still")
	scene.free()
