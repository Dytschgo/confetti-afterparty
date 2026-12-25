extends SceneTree
## Confirm the playable floor and overhead envelope on the imported meshes.
const Rooms = preload("res://game/scale/rooms.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	rehearse.call_deferred()

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", message)

func check_terrace(room: Node3D, title: String) -> void:
	# Test the first hit through the assembled room, including the story props.
	# This covers geometry, independently of weather, the HUD and paper.
	var west := Vector3(-17.483, 3.626, 1.3)
	var rays := [
		[Vector3(-8.76, 1.64, 9.3), west], [Vector3(-8.76, 2.10, 9.3), west],
		[Vector3(-9.44, 1.64, 8.15), west], [Vector3(-10.94, 1.64, 0), west],
		[Vector3(0, 1.64, 8.3), Vector3(8.7, 3.2, -18.033)],
		[Vector3(10.94, 1.64, 0), Vector3(18.183, 3.424, 5.1)],
		[Vector3(0, 1.64, -8.3), Vector3(4.9, 3.152, 17.933)],
	]
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		if mesh.is_visible_in_tree() and mesh.layers:
			faces.append_array(mesh.global_transform * mesh.mesh.get_faces())
	for pair in rays:
		var eye: Vector3 = pair[0]
		var lamp: Vector3 = pair[1]
		var end := lamp + eye.direction_to(lamp) * 0.025
		var depth := INF
		for i in range(0, faces.size(), 3):
			var hit = Geometry3D.segment_intersects_triangle(eye, end, faces[i], faces[i + 1], faces[i + 2])
			if hit != null:
				depth = minf(depth, eye.distance_to(hit))
		expect(absf(depth - eye.distance_to(lamp)) < 0.012, "%s gable lamp from %s, hit %.3f vs %.3f" %
			[title, eye, depth, eye.distance_to(lamp)])

func first_hit_error(faces: PackedVector3Array, eye: Vector3, target: Vector3) -> float:
	var end := target + eye.direction_to(target)*0.025
	var nearest := INF
	for i in range(0, faces.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(eye,end,faces[i],faces[i+1],faces[i+2])
		if hit != null:
			nearest = minf(nearest, eye.distance_to(hit))
	return nearest - eye.distance_to(target)

func check_pier(room: Rooms, hall: MeshInstance3D, low: bool, title: String) -> void:
	const Doors = preload("res://game/campaign/tour_doors.gd")
	const Station = preload("res://game/scale/service_station.gd")
	const Mail = preload("res://game/scale/port_dispatch.gd")
	const Journey = preload("res://game/campaign/journey.gd")
	# The normal room builder does not include the runtime station, doors or ship.
	# Add them after the existing static hall checks and include their obstructions.
	var doors := Doors.new()
	var station := Station.new()
	var mail := Mail.new()
	var ship := Journey.Ship.new()
	for object in [doors, station, mail, ship]:
		room.add_child(object)
	doors.setup(2, low)
	station.build(true)
	mail.setup(low)
	ship.setup(low)

	var triangles := hall.mesh.get_faces()
	var ivory := PackedVector3Array()
	for index in hall.mesh.get_surface_count():
		if hall.mesh.surface_get_material(index).resource_name == "Ivory":
			var data := hall.mesh.surface_get_arrays(index)
			var points: PackedVector3Array = hall.global_transform * data[Mesh.ARRAY_VERTEX]
			for index_id in data[Mesh.ARRAY_INDEX]:
				ivory.append(points[index_id])
	expect(hall.mesh.get_surface_count() <= 12 and triangles.size() <= (67780 + 1400) * 3,
		title + " reuses finishes within the parcel pier budget")
	# Between the southern rail and the distant city. Exclude preexisting
	# water ripples, all of which sit below -1.1 m.
	var pier := AABB()
	for i in range(0, triangles.size(), 3):
		var a := hall.global_transform * triangles[i]
		if a.z > 13 and a.z < 25 and a.y > -1.1 and a.x > 2 and a.x < 22:
			if not pier.has_surface():
				pier = AABB(a, Vector3.ONE * 0.001)
			pier = pier.expand(a).expand(hall.global_transform * triangles[i+1]).expand(hall.global_transform * triangles[i+2])
	expect(pier.position.z > 13.8 and pier.end.z < 22 and pier.size.x > 12 and pier.end.y > 3.6,
		title + " parcel pier beyond southern rail " + str(pier))

	# Aim at the two ones and both uprights of the zero. A first hit on a
	# station plant, window post or trim before the ivory face fails the check.
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		if mesh.is_visible_in_tree() and mesh.layers and mesh.mesh:
			faces.append_array(mesh.global_transform * mesh.mesh.get_faces())
	for eye: Vector3 in [Vector3(0,1.64,8.3), Vector3(9.44,1.64,8.15),
			Vector3(0,1.64,5.5), Vector3(2,1.64,7.7)]:
		var p := Vector2(eye.x,eye.z)
		expect(room.contains_player(p) and station.can_walk(p) and Station.in_reach(p) == (eye.z > 8.2),
			title + " on-foot sightline and station reach " + str(p))
		var hits := PackedFloat32Array()
		for dx: float in [-0.91, -0.28, 0.28, 0.91]:
			var target := Vector3(11.7+dx,1.865,18.276)
			if eye.z > 8:
				expect(absf(first_hit_error(ivory,eye,target)) < 0.012, "%s Ivory stroke %.2f" % [title,dx])
			hits.append(first_hit_error(faces,eye,target))
		print(title, " pier strokes ", eye, " residual metres ", hits)
		# The lower approach views may graze a pilaster. Print them for diagnosis,
		# but only the two authored observer positions require all four strokes.
		if eye.z > 8:
			for i in hits.size():
				expect(absf(hits[i]) < 0.012, "%s stroke %d from %s" % [title,i,eye])

	# Reach the east chute from the aisle, donate the last outstanding parcel
	# through the connected transaction, then sell only the unaccepted scrap.
	var near := Vector2(10.94,1.83)
	var path := [Vector2(0,8.3),Vector2(9.44,8.15),Vector2(9.44,1.83),near]
	for i in range(1,path.size()):
		var clear := true
		for step in 101:
			var p: Vector2 = path[i-1].lerp(path[i],step/100.0)
			clear = clear and room.contains_player(p) and station.can_walk(p)
		expect(clear, "%s approach segment %d" % [title,i])
	expect(room.contains_player(near) and station.can_walk(near) and mail.endpoint(Vector3(near.x,1.64,near.y)) == 1,
		title + " east freight counter")
	var j := Journey.new()
	j.current = 4
	j.donated = Journey.Ship.GOAL - 1
	expect(ship.restore(j.donated) and j.kit.deposit(2) and j.contribute(ship,2) == 1 and j.ship_award and
		j.kit.count == 1 and j.kit.cash == 0 and j.contribute(ship,1) == 0 and j.kit.unload() == 1 and
		j.kit.unload() == 0 and j.kit.cash == 1, title + " one freight and one sale")
	var boat := ship.get_node("PacketBoat") as MeshInstance3D
	var limit := -INF
	for step in 61:
		var bounds := boat.global_transform * boat.get_aabb()
		limit = maxf(limit,bounds.end.z)
		ship.tick(Journey.Ship.POP/60.0)
	expect(limit < 0.0 and limit < pier.position.z and boat.global_position.distance_to(Journey.Ship.END) < 0.5,
		title + " cutter remains north of pier and arrives")

func rehearse() -> void:
	for index in Rooms.HALLS.size():
		for low in [false, true]:
			var room := Rooms.new()
			root.add_child(room)
			room.build(index, low)
			var title: String = Rooms.HALLS[index] + (" low" if low else " normal")
			var hall := room.get_child(0)
			var meshes := hall.find_children("*","MeshInstance3D",true,false)
			expect(meshes.size() == (3 if index == 7 else 2 if index >= 6 else 1), title + " mesh batches")
			if index == 1:
				expect(meshes[0].mesh.get_surface_count() <= 13 and meshes[0].mesh.get_faces().size() <= 94000 * 3,
					title + " exterior reuses the original finishes")
				check_terrace(room, title)
			if index == 7:
				var garden := hall.find_child("ReefGarden",true,false) as MeshInstance3D
				expect(garden != null and garden.material_override is ShaderMaterial, title + " reef lighting")
				expect(room.runners.multimesh.instance_count == (30 if low else 60), title + " silver runners")
				expect(room.runners.multimesh.mesh.get_surface_count() == 1 and (room.moving as MeshInstance3D).layers == 0, title + " one replacement school")
			if index >= 6:
				expect(room.moving != null, title + " animated landmark")
				expect(room.is_processing() == (not low or index >= 7), title + " preset motion policy")
				if room.moving:
					var initial := room.moving.transform
					if room.is_processing():
						room._process(0.35)
					expect((room.moving.transform != initial) == (not low or index >= 7), title + " motion")
					if index == 7:
						# Local +Z points back toward the tunnel centre.
						var radial_clearance: float = 21.0 - room.moving.get_aabb().end.z
						expect(radial_clearance > Vector2(12,10).length(), title + " complete swimming circle")
					else:
						expect(room.moving.position.z + room.moving.get_aabb().end.z < -10, title + " safe landmark sweep")
			var lightsheets := 0
			var floor_tiles := 0
			var sky := 0
			var paving := 0
			var triangles := 0
			var intrusions := 0
			var min_floor := INF
			var max_floor := -INF
			for child in room.find_children("*","MeshInstance3D",true,false):
				var mesh := child as MeshInstance3D
				for i in mesh.mesh.get_surface_count():
					var mat := mesh.mesh.surface_get_material(i)
					if mesh.get_surface_override_material(i) is ShaderMaterial:
						var finish := mesh.get_surface_override_material(i) as ShaderMaterial
						if finish.shader == Rooms.LANDMARK:
							lightsheets += 1
							expect(finish.get_shader_parameter("animated") != low, title + " light motion")
						if finish.shader == Rooms.SKY:
							sky += 1
						if finish.shader == Rooms.DECK:
							paving += 1
							expect(finish.get_shader_parameter("venue") == index, title + " deck wash")
							if Rooms.HALLS[index] == "orbit":
								expect(finish.get_shader_parameter("base_roughness") >= 0.43, title + " satin highlight")
								expect(finish.get_shader_parameter("base_metallic") <= 0.18, title + " ionized tile tint")
					var arrays := mesh.mesh.surface_get_arrays(i)
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					# The procedural reef has unindexed triangles. Godot
					# leaves the index slot null on these surfaces.
					var ids := PackedInt32Array()
					if arrays[Mesh.ARRAY_INDEX] != null:
						ids = arrays[Mesh.ARRAY_INDEX]
					var count := ids.size() if ids.size() else verts.size()
					if count == 0 or count%3 != 0:
						expect(false,title + " incomplete triangles on " + mesh.name)
						continue
					triangles += count/3
					for pos in range(0,count,3):
						var a := mesh.global_transform * verts[ids[pos] if ids.size() else pos]
						var b := mesh.global_transform * verts[ids[pos+1] if ids.size() else pos+1]
						var c := mesh.global_transform * verts[ids[pos+2] if ids.size() else pos+2]
						var lo := a.min(b).min(c)
						var hi := a.max(b).max(c)
						# Conservative triangle bounds also catch a beam spanning the whole floor.
						if lo.y < 4.5 and hi.y > .003 and hi.x > -12 and lo.x < 12 and hi.z > -10 and lo.z < 10:
							intrusions += 1
							if intrusions == 1:
								print(title," struck ",mesh.name," ",mat.resource_name if mat else ""," ",lo," ",hi)
						if mat and mat.resource_name.begins_with("Satin paving") and lo.y > -.01:
							floor_tiles += 1
							min_floor = minf(min_floor, lo.y)
							max_floor = maxf(max_floor, hi.y)
			print(title, " triangles ", triangles, " floor ", min_floor," / ",max_floor," top triangles ",floor_tiles, " intrusions ",intrusions)
			expect(intrusions == 0, title + " clear 24 x 20 x 4.5 play volume")
			expect(floor_tiles == 26*22*2, title + " deck tiles")
			expect(min_floor > -.001 and max_floor < .001, title + " ground alignment")
			expect(paving == (0 if low else 2), title + " paving quality")
			expect(lightsheets == (1 if index >= 6 else 0), title + " landmark lights")
			expect(sky == 1, title + " horizon shader bound")
			# The reef carries the most sculpture. Its hall still draws in under
			# 4 ms a frame on the reference machine.
			expect(triangles < (280000 if index == 7 else 200000), title + " render geometry budget")
			var lights := room.find_children("*", "Light3D", true, false)
			expect(lights.size() == (5 if low else 7), title + " light budget")
			for light in lights:
				expect(not light.shadow_enabled, title + " no dynamic shadow maps")
				if Rooms.HALLS[index] == "orbit":
					expect(light.light_specular <= 0.5 and light.light_energy > 0.0, title + " work light contrast")
			if index == 2:
				check_pier(room, meshes[0], low, title)
			room.free()
			await process_frame
	print("TOUR HALLS ", "PASS" if failures == 0 else "FAIL", " checks ", checks, " failures ", failures)
	quit(1 if failures else 0)
