extends SceneTree
## Test the assembled halls headlessly. A final surviving stack is staged;
## sight and pickup then use the real standing camera ray and basic LMB.
const Fixture = preload("res://verify/focused/fixture.gd")
const Doors = preload("res://game/campaign/tour_doors.gd")
const Door = Doors.Door
const Tour = Doors.Tour
const Room = preload("res://game/scale/rooms.gd")
const Field = preload("res://game/scale/field.gd")
const Station = preload("res://game/scale/service_station.gd")
const Garden = preload("res://game/scale/garden_pass.gd")
const Port = preload("res://game/scale/port_dispatch.gd")
const Polar = preload("res://game/scale/polar_expedition.gd")
const Gallery = preload("res://game/scale/incident_gallery.gd")
const Hunt = preload("res://game/campaign/portrait_hunt.gd")
var t := Fixture.new("tour-doors")
var pulls := 0
var highest := 0.0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()


func _furnish(room: Room, stage: int, f: Field, low: bool) -> void:
	var station := Station.new()
	room.add_child(station)
	station.build(true)
	if stage in [4,7,8]:
		var beacon := preload("res://game/scale/service_beacon.gd").new()
		room.add_child(beacon)
		beacon.setup(stage,"Board",low)
	match stage:
		0:
			var organ := preload("res://game/scale/organ_surprise.gd").new()
			room.get_node("NorthGallery").add_child(organ)
			organ.setup(low)
			var gallery := Gallery.new()
			room.add_child(gallery)
			var hunt := Hunt.new()
			room.add_child(hunt)
			t.check(hunt.setup(f, gallery), "three gallery plinths")
		1:
			var garden := Garden.new()
			room.add_child(garden)
			garden.setup(true, low)
		2:
			var port := Port.new()
			room.add_child(port)
			port.setup(low)
		3:
			var arena := preload("res://game/scale/arena_show.gd").new()
			room.add_child(arena)
			arena.setup(room, true, low)
		4:
			var clock := preload("res://game/scale/orbital_clock.gd").new()
			room.add_child(clock)
			clock.setup(f, low)
		5:
			var polar := Polar.new()
			room.add_child(polar)
			polar.setup(low)
			var aurora := preload("res://game/scale/aurora_show.gd").new()
			room.add_child(aurora)
			aurora.setup(f.total,low)
			aurora.curtain.position.y = 2.5
		6:
			var plates := preload("res://game/scale/forge.gd").new()
			plates.setup(f)
			var forge := preload("res://game/scale/forge_show.gd").new()
			room.add_child(forge)
			forge.setup(f, plates.SITES, plates.mask, low, plates)


# Backing overlaps the outer facade on purpose. The standing lane and
# everything from the backing face to the player's eyes must be clear.
func _clear(room: Room, d: Door) -> bool:
	var width := d.footprint().size.x
	var lane := d.transform * AABB(Vector3(-width / 2, 0.025, 0.01), Vector3(width, 3.42, 2.92))
	for mesh: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		if not mesh.visible or not mesh.mesh or not lane.intersects(mesh.global_transform * mesh.get_aabb()):
			continue
		var xform := mesh.global_transform
		var local := xform.affine_inverse() * lane
		for s in mesh.mesh.get_surface_count():
			if mesh.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var a := mesh.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			for i in range(0, v.size() if idx.is_empty() else idx.size(), 3):
				var p := v[i if idx.is_empty() else idx[i]]
				var q := v[i+1 if idx.is_empty() else idx[i+1]]
				var r := v[i+2 if idx.is_empty() else idx[i+2]]
				if local.intersects(AABB(p, Vector3.ZERO).expand(q).expand(r)):
					print("Interference: ", mesh.get_path(), " ", xform*p, " ", xform*q, " ", xform*r)
					return false
	return true


# Installed door variants include the separate lobby return. Each clip
# must extend into a physical pilaster above the sconce and at the dado.
func _pier(d: Door, back: bool) -> bool:
	var frame := d.get_node("Casing") as MeshInstance3D
	var mesh := frame.mesh
	if mesh.get_surface_count() != 1 or mesh.surface_get_array_index_len(0) > (12500 if back else 10000) * 3:
		return false
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var contacts := 0
	var top := 0.0
	for v in vertices:
		top = maxf(top, v.y)
		if absf(v.x) > 1.82 or v.z > 0.269 or v.z < -0.421:
			return false
		if not back and absf(v.x) < 0.95 and v.y > 3.44:
			return false # open beneath clock, beacon and furnace wheel
		if absf(v.x) > 1.79:
			if v.y > 1.05 and v.y < 3.69:
				return false # do not bridge across a sconce
			if v.z < -0.31:
				contacts |= 1 << (int(v.x > 0) + 2 * int(v.y > 3.69))
	return contacts == 15 and absf(top - (4.393 if back else 3.923)) < 0.002


func _walk(room: Room, d: Door, landing: Vector2) -> bool:
	var to := d.approach()
	# Start on the station side of the collector; cross at z=8.7, then use
	# the unobstructed aisle west of the service beacon to reach the exit.
	var route: Array[Vector2] = [Vector2(0,8), Vector2(0,8.7)]
	if to.y < 0:
		# The Express parks the collector on this side of the station.
		if room._venue == Field.Plan.EXPRESS:
			route.append_array([Vector2(0,6.15),Vector2(-6,6.15)] as Array[Vector2])
		else:
			route.append(Vector2(-6,8.7))
		route.append(Vector2(-6,to.y))
	else:
		if room._venue == Field.Plan.EXPRESS and to.x < 0:
			# The collector is parked beside the station here: pass in front.
			route.append_array([Vector2(0,6.15),Vector2(-5.4,6.15),Vector2(-5.4,8.7)] as Array[Vector2])
		route.append(Vector2(to.x,8.7))
	route.append(to)
	route.append(landing)
	for i in range(1,route.size()):
		var n := ceili(route[i-1].distance_to(route[i])*20)
		for j in n+1:
			var p := route[i-1].lerp(route[i], j/float(maxi(n,1)))
			if not room.contains_player(p) or not Station.accessible(p, true) or Field.Access.blocked(room._venue, true, p):
				return false
	return true


func _last(f: Field, d: Door, eye: Camera3D) -> bool:
	var at := d.approach()
	var c := Field.cell_at(at.x, signf(at.y)*9.65)
	if f.first[c] == f.first[c+1]:
		return false
	var point := Vector3(f.centers[c].x, f.rise, f.centers[c].y)
	eye.position = Vector3(at.x, 1.64, at.y)
	eye.look_at(point)
	f.remaining[c] = 1
	f.live_count = 1
	var got := f.pull(eye.position, -eye.basis.z, 1, 0.6, 4.5)
	pulls += got
	return got == 1 and f.live_count == 0 and f.taken == PackedInt32Array([c,f.first[c],1])


func _room(stage: int, low: bool, f: Field, count: int) -> void:
	var room := Room.new()
	root.add_child(room)
	room.build(stage, low)
	_furnish(room, stage, f, low)
	var doors := Doors.new()
	root.add_child(doors)
	doors.setup(stage, low)
	var eye := Camera3D.new()
	root.add_child(eye)
	var initial := f.remaining.duplicate()
	for d: Door in [doors.forward, doors.back, doors.lobby]:
		var arrival := doors.arrival(doors.target(d))
		var point := Vector2(arrival.x,arrival.z)
		var height := f.footing(point)
		var c := f.column_at(point.x, point.y)
		highest = maxf(highest, height)
		t.check(c >= 0 and height+1.64 > f.remaining[c]*f.rise+0.65 and height+1.64 < 3.44,
				"landing has head space "+Room.HALLS[stage]+" "+d.destination+" "+str(height))
		var approach := d.approach()
		eye.position = Vector3(approach.x, 1.64+f.footing(approach), approach.y)
		var plaque := d.to_global(Vector3(0,1.8,0.155))
		eye.look_at(plaque)
		t.check(doors.facing(eye)==d and not f.aim(eye.position,-eye.basis.z,eye.position.distance_to(plaque)).is_finite(),
				Room.HALLS[stage]+" full field clear view of "+d.destination)
	f.remaining.fill(0)
	f.live_count = 0
	var id := stage + 2
	var label: String = Room.HALLS[stage] + (" Low" if low else " Normal")
	t.check(doors.target(doors.forward) == id+1 and doors.target(doors.back) == id-1 and doors.target(doors.lobby) == 0 and doors.target(null) == -1, label+" links")
	t.check(not doors.refresh(count-1,count,true) and doors.back.unlocked and doors.lobby.unlocked, label+" last piece locks only forward")
	for d: Door in [doors.forward, doors.back, doors.lobby]:
		var context := label+" "+d.destination
		var at := d.approach()
		var target := doors.target(d)
		var spawn := doors.arrival(target)
		var landing := Vector2(spawn.x,spawn.z)
		t.check(_pier(d,d != doors.forward), context+" fluted reveal, four mullion joins and open landmark")
		t.check(_walk(room,d,landing) and not d.near(spawn) and not Station.in_reach(at), context+" walking corridor")
		t.check(_clear(room,d) and not d.footprint().grow(0.2).intersects(Rect2(-12,-10,24,20)), context+" unblocked face and paper")
		if stage == 1:
			for stop: Vector2 in Garden.STOPS:
				t.check(absf(at.x-stop.x) > Garden.REACH+1.25 or absf(at.y-stop.y)>5, context+" Garden stop")
		if stage == 5:
			t.check(absf(at.x-Polar.ENTRY.x)>Polar.RANGE+1.25 or at.y<0,context+" Arctic arch")
		eye.position = spawn + Vector3.UP*1.64
		eye.rotation = Vector3(0,doors.arrival_yaw(target),0)
		t.check(doors.facing(eye)==null and eye.basis.z.dot(d.basis.z)<-0.99, context+" inward arrival")
		eye.position = Vector3(at.x,1.64,at.y)
		t.check(doors.facing(eye)==null,context+" back turned")
		eye.look_at(d.to_global(Vector3(1.4,1.8,0.155)))
		t.check(doors.facing(eye)==null,context+" no E when looking at the post")
		eye.look_at(d.to_global(Vector3(0,1.8,0.155)))
		t.check(doors.facing(eye)==d and doors.reading(eye),context+" aimed at plaque")
		eye.position = d.to_global(Vector3(-1.20,1.64,0.60))
		eye.look_at(d.to_global(Vector3(0.715,1.026,0.256)))
		t.check(doors.facing(eye)==d,context+" opposite shoulder sees the near handle")
		eye.look_at(d.to_global(Vector3(1.90,1.80,0.155)))
		t.check(doors.facing(eye)==null,context+" uncovered wall never steals E")
		eye.position = d.to_global(Vector3(0,1.64,1.70))
		for side: float in [-1,1]:
			eye.look_at(d.to_global(Vector3(side*1.26,1.52,0.220)))
			t.check(doors.facing(eye)==d,context+" lit rail responds on either side")
		var title := d.to_global(Vector3(-0.80,1.895,0.155))
		eye.position = d.to_global(Vector3(-1.7,1.64,3.30))
		eye.look_at(title)
		var pose := eye.global_transform
		t.check(doors.reading(eye) and doors.facing(eye)==null and eye.global_transform==pose,
				context+" oblique title clears the tool without activating E")
		eye.look_at(d.to_global(Vector3(0,0.14,0.155)))
		t.check(not doors.reading(eye),context+" floor aim stays clear")
		eye.position = d.to_global(Vector3(0,1.64,4.50))
		eye.look_at(title)
		t.check(not doors.reading(eye),context+" distant sign does not stow")
		eye.position = Vector3(at.x,1.64,at.y)
		t.check(_last(f,d,eye) and doors.facing(eye)==null,context+" direct last LMB and no E stealing floor aim")
	t.check(doors.refresh(count,count,false)==(stage!=0) and doors.refresh(count,count,true),label+" clean and placed")
	if stage==0:
		eye.position = Vector3(0,1.64,8)
		eye.rotation = Vector3(-1.3,0,0)
		t.check(doors.guidance(eye).is_equal_approx(Vector2.UP),"forward heading while aiming low")
		eye.rotation.y = PI
		t.check(doors.guidance(eye).is_equal_approx(Vector2.DOWN),"exit behind player points down")
		eye.position = Vector3(0,1.64,-9)
		eye.rotation = Vector3.ZERO
		t.check(doors.guidance(eye)==Vector2.ZERO,"hide compass on E target")
		doors.refresh(count,count,false,2)
		t.check(doors.forward.get_node("SlidingLeaf/Portraits").text=="2/3 PORTRAITS" and not doors.forward.unlocked,
				"portrait count propagates to locked plaque")
	f.remaining = initial
	f.live_count = count
	room.free()
	eye.free()
	doors.free()


func _run() -> void:
	for stage in Tour.LAST+1:
		var tour := Tour.new()
		tour.stage = stage
		var f := Field.new()
		if not t.check(f.setup(tour.total(),tour.seed_value(),{},true,true), "field setup"):
			continue
		f.protect_floor(stage)
		for low: bool in [false,true]:
			_room(stage,low,f,tour.total())
		await process_frame
	print("Direct last pulls: ",pulls," highest landing ",highest)
	t.finish(self)
