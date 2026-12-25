extends SceneTree
## In-memory Foundry checks for the mapped hall. No profile or save staging.
const Fixture = preload("res://verify/focused/fixture.gd")
const Layout = preload("res://game/scale/maps/foundry/layout.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const Station = preload("res://game/scale/service_station.gd")
const Field = preload("res://game/scale/field.gd")
const Forge = preload("res://game/scale/forge.gd")
const STAGE := Plan.FOUNDRY
const DOCK := Vector2(0,8)
var t := Fixture.new("map-foundry")
var area: Plan.Surface

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	area = Plan.surface(STAGE,true)
	if not t.check(area.hall==STAGE and area.islands.size()==3 and area.targets.size()==3,
			"mapped Foundry has three independent machine footprints and consoles"):
		t.finish(self)
		return
	_connections()
	_shutters()
	_paper()
	_geometry(false,false)
	_geometry(false,true)
	_geometry(true,false)
	t.finish(self)

func _can_stand(p: Vector2) -> bool:
	return Plan.contains_player(STAGE,p,area) and Station.accessible(p,true)

func _walk(path: Array[Vector2]) -> bool:
	for i in range(1,path.size()):
		var a := path[i-1]
		var b := path[i]
		if not area.same_area(a,b) or not area.same_area(b,a):
			return false
		var steps := maxi(1,ceili(a.distance_to(b)/.08))
		for j in steps+1:
			if not _can_stand(a.lerp(b,float(j)/steps)):
				return false
	return true

func _connections() -> void:
	var s := area.landmarks
	var back := Vector2(Plan.BACK_DOOR.x-1.33,9.30)
	var lobby := Vector2(Plan.HOTEL_DOOR.x+1.33,9.30)
	var forward := Vector2(Plan.forward_door(STAGE).x-1.33,-9.30)
	t.check(Station.in_reach(DOCK) and _walk([back,DOCK,lobby])
			and _walk([back,Vector2(Plan.BACK_DOOR.x,8.84),DOCK,Vector2(Plan.HOTEL_DOOR.x,8.84),lobby])
			and _walk([DOCK,Plan.GUEST_KEYS[STAGE],Forge.SITES[0],Forge.SITES[1],
			Forge.SITES[2],s.flywheel,forward]),"arrivals, key, station, three seals and both directions of travel")
	t.check(_walk([DOCK,s.canal_bridge,s.site_0,s.glass_ribbon,Vector2(-18.44,15.61),
			s.kiln_return,Vector2(-23.38,15.22),s.gondola_steps,Vector2(-23.98,9.62),
			Vector2(-22.98,7.43),Vector2(-16.03,7.41),s.site_0]),"continuous west kiln and canal circuit")
	t.check(_walk([forward,Vector2(-3,-8.8),s.press_court,s.site_1,Vector2(-13.30,-12.09),
			s.tap_room,Vector2(-14.91,-16.65),Vector2(-12.77,-19),s.casting_gallery,
			Vector2(-6.73,-18.52),s.die_return,Vector2(-5.68,-13.90),
			Vector2(-6.36,-12.36),s.press_court]),"full circuit behind the press and back to its die")
	t.check(_walk([s.flywheel,Vector2(4.7,-9.2),Vector2(7.6,-12.42),s.viaduct,s.crater,
			Vector2(12.33,-9.25),Vector2(8.4,-8.34),Forge.SITES[2]]),"north overlook and return")
	t.check(_walk([DOCK,Vector2(11.9,8.1),s.site_2,s.tram_landing,Vector2(23.79,10.88),
			s.lava_falls,Vector2(24.66,3.05),Vector2(22.7,1.93),s.trolley_return,
			Vector2(15.25,2.11),Vector2(13.51,2.18),Forge.SITES[0]]),"both approaches around the crane bed")
	for i in 3:
		var p: Vector2 = s["site_%d" % i]
		var eye := Vector3(p.x,1.64,p.y)
		var target := area.targets[i]
		var foot := Vector2(target.x,target.z)
		var forward_ray := eye.direction_to(target)
		t.check(is_equal_approx(p.distance_to(foot),1.55) and not _can_stand(foot)
				and area.clear_sight(eye,target) and area.console_at(eye,forward_ray)==i
				and area.console_at(eye,-forward_ray)==-1,"visible, forward-facing physical control %d" % i)

func _shutters() -> void:
	# A path from one half-plane into the other must cross the shutter's
	# Z coordinate. Check the exact polygon intersections, including wings.
	for plane: float in Plan.SHUTTERS:
		var cuts := PackedFloat32Array()
		for i in area.outline.size():
			var a := area.outline[i-1]
			var b := area.outline[i]
			if (a.y<plane)!=(b.y<plane):
				cuts.append(remap(plane,a.y,b.y,a.x,b.x))
		cuts.sort()
		t.check(cuts==PackedFloat32Array([-12.0,12.0])
				and _walk([Vector2(0,plane+.5),Vector2(0,plane-.5)]),
				"only the original 24 m opening crosses z=%s" % plane)
	for at in Forge.SITES:
		var valid := true
		for j in 24:
			var q := at+Vector2.from_angle(TAU*j/24)*Forge.RADIUS
			valid = valid and _can_stand(q) and Plan.same_section(STAGE,at,q)
		t.check(valid,"full, independently accessible pressure seal at "+str(at))

func _paper() -> void:
	var f := Field.new()
	if not t.check(f.setup_hall(STAGE,0,{},true,true) and f.fringe_recipe==Field.MAP_FRINGE,
			"new paper recipe covers the harbour"):
		return
	# Reach, counts and gates concern the whole hall, deliveries included.
	f.land_all()
	var seals := Forge.new()
	seals.setup(f)
	t.check(seals.available_mask==7 and seals.mask==0,"all three seals start covered")
	var key: Vector2 = Plan.GUEST_KEYS[STAGE]
	var cell := f.grid_at(key.x,key.y)
	t.check(cell>=0 and f.remaining[cell]>0,"the shared guest key stays covered")
	var wings := [0,0,0]
	var total := 0
	var valid := true
	for i in f.cell_count:
		var amount := f.remaining[i]
		if amount==0:
			continue
		var point := f.centers[i]
		total += amount
		if not area.open_floor(point,Station.BOOTH_MARGIN) or f.paths.stance(point)<0:
			valid = false
			break
		if point.x < -13 and point.y > 6:
			wings[0] += amount
		elif point.y < -11 and point.x < -5:
			wings[1] += amount
		elif point.x > 13 and point.y > 0:
			wings[2] += amount
	t.check(valid and total==40000000 and total==f.live_count and not wings.has(0),
			"40M live pieces on reachable paving, including each machine court")
	for i in 3:
		var p: Vector2 = area.landmarks["site_%d" % i]
		var eye := Vector3(p.x,1.64+f.footing(p),p.y)
		t.check(area.console_at(eye,eye.direction_to(area.targets[i]))==i,
				"walk-up %d still faces its plaque on a full pile" % i)
	# Exercise the shared reveal algorithm on its expanded row stride.
	for i in 3:
		for j in f.cell_count:
			if f.centers[j].distance_squared_to(Forge.SITES[i])<=Forge.RADIUS*Forge.RADIUS:
				f.live_count -= f.remaining[j]
				f.remaining[j] = 0
		t.check(seals.refresh(f) and seals.mask==(1<<(i+1))-1,
				"clearing one plate lights only its own seal %d" % i)
	var resumed := Field.new()
	var state := f.snapshot()
	if t.check(state.get("map")=="foundry" and resumed.setup_hall(STAGE,0,state,false,false),
			"expanded Foundry snapshot is self-identifying"):
		var restored := Forge.new()
		restored.setup(resumed)
		t.check(restored.mask==7 and resumed.remaining==f.remaining and resumed.first==f.first,
				"seal progression and every ID survive the in-memory round trip")

func _twice_area(path: PackedVector2Array) -> float:
	var result := 0.0
	for i in path.size():
		result += path[i-1].cross(path[i])
	return absf(result)

func _geometry(low: bool, reduced: bool) -> void:
	var node := Layout.new()
	root.add_child(node)
	node.build(low,reduced)
	for key: String in ["LeadedGlassArcade","TwinFirebrickKilns","GlassTable","PunchClock","GantryDesk",
			"PortersLoggia","Caldera","CableHarbour","LagoonPalazzi"]:
		var part := node.get_node_or_null(key) as MeshInstance3D
		t.check(part!=null and part.mesh!=null and part.mesh.get_surface_count()==1,
				"single-surface detail batch "+key)
	for key: String in ["SunPress","StampAndPiston","RivetedGantry","Electromagnet"]:
		var part := node.find_child(key,true,false) as MeshInstance3D
		t.check(part!=null and part.mesh!=null and part.mesh.get_surface_count()>=1,
				"Blender hero mesh "+key)
	for i in 3:
		var plaque := node.get_node_or_null(Layout.LABELS[i].replace(" ","")+"Plate") as Label3D
		t.check(plaque!=null and plaque.text==Layout.LABELS[i]
				and plaque.position.is_equal_approx(area.targets[i]),"plaque and target %d coincide" % i)
	var deck := node.get_node("ObsidianTerrazzo") as MeshInstance3D
	var arrays := deck.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var expected := _twice_area(area.outline)
	for hole in area.islands:
		expected -= _twice_area(hole)
	# Two short non-walkable aprons under the original sill and lodge.
	expected += 2.0*1.26*(6.72+19.32)
	var measured := 0.0
	var upward := true
	for i in range(0,indices.size(),3):
		var a := points[indices[i]]
		var b := points[indices[i+1]]
		var c := points[indices[i+2]]
		var normal := (b-a).cross(c-a)
		upward = upward and normal.y<0 and a.y==0 and b.y==0 and c.y==0
		measured -= normal.y
	t.check(upward and absf(expected-measured)<.02,"deck follows the survey, including all three holes")
	for key: String in ["StampAndPiston","PressureNeedle","Electromagnet","CableCar1","Gondola1"]:
		var part := node.find_child(key,true,false) as MeshInstance3D
		node.advance(0)
		var initial := part.transform
		node.advance(4.43)
		var struck := part.transform
		node.advance(10.6)
		node.advance(4.43)
		t.check(struck.is_equal_approx(part.transform) and initial.is_equal_approx(struck)==(low or reduced),
				key+" uses absolute time and respects both still settings")
	node.free()
