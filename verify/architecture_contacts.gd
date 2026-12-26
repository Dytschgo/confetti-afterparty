extends SceneTree
## Headless checks on the transformed vertices actually imported from Blender.
const Venue = preload("res://game/venue.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	verify.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", message)
		failures += 1

func vertices(node: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for child: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for surface in child.mesh.get_surface_count():
			points.append_array(child.global_transform * (child.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	return points

func verify_guest(venue: Venue, lobby: bool) -> void:
	var frames := venue.get_children().filter(func(n): return n.scene_file_path.ends_with("/room101-frame.glb"))
	check(frames.size()==int(lobby),"one lobby award and no club duplicate")
	if not lobby or frames.size()!=1:
		return
	var frame: Node3D = frames[0]
	var oil := frame.get_node_or_null("GuestPortrait") as MeshInstance3D
	var award := frame.get_node_or_null("Award") as Label3D
	check(oil!=null and award!=null and oil.mesh is QuadMesh,"complete portrait assembly")
	if oil==null or award==null or not oil.mesh is QuadMesh:
		return
	var finish := oil.get_active_material(0) as StandardMaterial3D
	check(finish!=null and finish.albedo_texture == Venue.GUEST_PORTRAIT and
		finish.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
		"same oil painting with mipmapped sampling")
	check(Venue.GUEST_PORTRAIT.get_width() == Venue.GUEST_PORTRAIT.get_height() and
		Venue.GUEST_PORTRAIT.get_image().has_mipmaps(),"square print has distance levels")
	check(oil.mesh.size == Vector2(2.06,2.06) and oil.position.is_equal_approx(Vector3(0,0,0.042)),
		"one centimetre of canvas under every edge of the lip")
	var font := award.font if award.font else ThemeDB.fallback_font
	var lettering := font.get_string_size(award.text,HORIZONTAL_ALIGNMENT_LEFT,-1,award.font_size)*award.pixel_size
	check(award.text=="QUIETEST GUEST" and lettering.x<=0.62 and lettering.y<=0.084
		and award.position.is_equal_approx(Vector3(0,-1.39,0.036)), "award clear of both screws "+str(lettering))
	var kit := frame.find_children("*","MeshInstance3D",true,false)
	kit.erase(oil)
	check(kit.size()==1 and kit[0].mesh.get_surface_count()==5 and kit[0].mesh.get_faces().size()<=9000,
		"single frame under 3000 triangles with 5 finishes")
	check(frame.find_children("*","Light3D",true,false).is_empty(),"no additional lighting pass")
	var bounds := AABB(frame.global_position,Vector3.ZERO)
	for point in vertices(frame):
		bounds = bounds.expand(point)
	check(bounds.position.distance_to(Vector3(2.69,1.4,-9.84)) < 0.0005 and
		bounds.end.distance_to(Vector3(5.13,4.409,-9.514)) < 0.0005,
		"between the pilasters above the rail "+str(bounds))
	var walls := venue.find_child("LobbyWallModules",true,false) as MeshInstance3D
	if walls and kit.size()==1:
		var wall_faces := walls.global_transform * walls.mesh.get_faces()
		var frame_faces: PackedVector3Array = kit[0].global_transform * kit[0].mesh.get_faces()
		# Sample the painting in all four corners and at the monocle and fob.
		for uv: Vector2 in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(1,-1),Vector2(-0.16,0.68),Vector2(0.48,0)]:
			var pt := oil.to_global(Vector3(uv.x,uv.y,0.001))
			var clear := true
			for i in range(0,frame_faces.size(),3):
				if Geometry3D.segment_intersects_triangle(pt,pt+Vector3.BACK,frame_faces[i],frame_faces[i+1],frame_faces[i+2])!=null:
					clear = false
					break
			check(clear,"uncovered print "+str(uv))
			var surface_z := -INF
			for i in range(0,wall_faces.size(),3):
				var hit = Geometry3D.segment_intersects_triangle(pt+Vector3.BACK,pt+Vector3.FORWARD,
					wall_faces[i],wall_faces[i+1],wall_faces[i+2])
				if hit!=null:
					surface_z = maxf(surface_z,hit.z)
			check(absf(surface_z-frame.global_position.z) < 0.001,"wall contact at %s, z=%s"%[uv,surface_z])

func first_contact(faces: PackedVector3Array, eye: Vector3, end: Vector3) -> float:
	var nearest := INF
	for i in range(0, faces.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(eye, end, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			nearest = minf(nearest, eye.distance_to(hit))
	return nearest

func verify_harbour(venue: Venue, wall_faces: PackedVector3Array) -> void:
	var city := venue.find_child("CityLights", true, false) as MeshInstance3D
	check(city != null, "Bellhop Line present")
	if not city:
		return
	var faces := city.global_transform * city.mesh.get_faces()
	check(city.mesh.get_surface_count() == 1 and faces.size() <= 3300 * 3, "one small city surface")
	var finish := city.get_active_material(0) as StandardMaterial3D
	check(finish != null and finish.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
		and finish.vertex_color_use_as_albedo and not finish.vertex_color_is_srgb
		and finish.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
		and finish.cull_mode == BaseMaterial3D.CULL_BACK, "opaque linear city palette")
	var arrays := city.mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	check(colors.size() == arrays[Mesh.ARRAY_VERTEX].size(), "one colour per vertex")
	var clock := Vector3(-14.25, 2.84, 2.1)
	var beacon := Vector3(-16.722, 3.94, -9.65)
	var lamp := Vector3(-11.21, 1.89, 1.5)
	# Physical sightlines from standing eye height. Framing and display colour require captures.
	for sample in [
		[Vector3(0, 1.64, 6.7), beacon], [Vector3(0, 1.64, 5.8), beacon],
		[Vector3(0, 1.64, 2), clock], [Vector3(-7.2, 1.64, 2), clock],
		[Vector3(-5, 1.64, 2.45), clock], [Vector3(-5, 1.64, 2.45), lamp],
		[Vector3(-5, 1.64, 1.75), clock], [Vector3(-5, 1.64, 1.75), lamp],
	]:
		var eye: Vector3 = sample[0]
		var target: Vector3 = sample[1]
		var ray := target + eye.direction_to(target) * 0.02
		var depth := first_contact(faces, eye, ray)
		check(is_inf(first_contact(wall_faces, eye, ray)) and absf(depth - eye.distance_to(target)) < 0.008,
			"clear glass to %s from %s" % [target, eye])

func verify_booth(venue: Venue) -> void:
	var bay := venue.find_child("DanceWallModules", true, false) as MeshInstance3D
	check(bay != null, "club wall modules")
	if not bay:
		return
	var faces := bay.global_transform * bay.mesh.get_faces()
	# The original wall used 19,876 triangles and 11 finishes. Include the
	# sealed recess in the same opaque mesh, outside the walkable floor.
	check(faces.size() <= (19876 + 1800) * 3 and bay.mesh.get_surface_count() <= 13, "club wall budget")
	var centre := Vector3(-10.57,0,-10.84)
	for eye: Vector3 in [Vector3(0,1.64,2.1),Vector3(-4.9,1.64,-1.6),Vector3(-10.55,1.64,-7.5)]:
		# Three dial digits, both ear cups and the spindle. Just hitting
		# the old ribbed wall closer to the camera must fail these checks.
		for detail: Vector3 in [
			Vector3(-1.005,2.87,-0.316), Vector3(-0.73,2.85,-0.316), Vector3(-0.235,2.86,-0.316),
			Vector3(0.027,2.59,-0.159), Vector3(0.907,2.59,-0.159), Vector3(-0.617,1.819,-0.604)
		]:
			var target := centre + detail
			var depth := first_contact(faces, eye, target + eye.direction_to(target)*0.02)
			check(absf(depth-eye.distance_to(target))<0.008, "booth sightline %s from %s" % [detail,eye])
		for x in [-1.28,0.0,1.28]:
			for y in [1.45,2.3,3.5]:
				var surface := centre + Vector3(x,y,0)
				var back := surface + eye.direction_to(surface)*3.5
				var hit := first_contact(faces, eye, back)
				check(is_finite(hit) and (eye + eye.direction_to(surface)*hit).z >= -12.45,
					"no open seams behind the club booth at %s" % surface)

func verify_debris(venue: Venue, prop: Node3D) -> void:
	var touches := [false, false, false]
	var contacts := venue.get_children().filter(func(n):
		return n is MeshInstance3D and n.mesh == venue.contact_quad and n.position.distance_to(prop.position) < 0.5)
	check(contacts.size() == 2, "hat and crushed cup each have a floor shadow")
	var lowest := INF
	var loose := 0
	for point in vertices(prop):
		var local := prop.to_local(point)
		lowest = minf(lowest, local.y)
		if local.y > 0.008:
			continue
		# Every vertex in the bottom 8 mm must belong to the brim, cup or ribbon.
		# Loose, permanently visible flecks look like missed pickups after 100%.
		var p := Vector2(local.x, local.z)
		var part := -1
		if p.distance_to(Vector2(-0.164, -0.015)) < 0.08:
			part = 0
		elif p.distance_to(Vector2(0.325, -0.135)) < 0.105:
			part = 1
		elif Rect2(0.015, 0.055, 0.28, 0.10).has_point(p):
			part = 2
		else:
			loose += 1
			continue
		if local.y <= 0.0005:
			touches[part] = true
			if part < 2:
				var grounded := contacts.any(func(n):
					var uv: Vector3 = n.to_local(point)
					return Vector2(uv.x, uv.z).length() < 0.45)
				check(grounded, "contact shadow under the actual low vertex")
	check(loose == 0, "no decorative floor scraps left behind: %d stray vertices" % loose)
	check(absf(lowest) < 0.0005 and absf(prop.position.y + 0.005) < 0.0005 and not touches.has(false),
		"brim, crushed cup and ribbon meet the floor %s" % [touches])

func verify() -> void:
	var arrangements: Array[Vector3] = []
	for index in [0,1,0]:
		var venue := Venue.new()
		root.add_child(venue)
		venue.build(index)
		verify_guest(venue,index==0)
		if index==1:
			verify_booth(venue)
		var cups := 0
		var tipped := 0
		var offsets: Array[Vector3] = []
		var shadows := venue.get_children().filter(func(node): return node is MeshInstance3D and node.mesh == venue.cup_contact)
		var tables: Array[Vector3] = []
		var palms: Array[AABB] = []
		for node in venue.get_children():
			if node.scene_file_path.ends_with("booth-furniture.glb"):
				tables.append(node.position + Vector3(-1.27, 0.91, 0))
			if node.scene_file_path.ends_with("potted-palm.glb"):
				var bounds := AABB(node.position, Vector3.ZERO)
				for point in vertices(node):
					bounds = bounds.expand(point)
				palms.append(bounds)
				check(bounds.end.x < 8.55 and bounds.position.z > -9.55, "palm clear of millwork")
			if node.scene_file_path.ends_with("party-debris.glb"):
				verify_debris(venue, node)
			if node.scene_file_path.ends_with("-floor.glb"):
				var top := -INF
				for point in vertices(node):
					top = maxf(top, point.y)
				check(absf(top + 0.005) < 0.0005, "inlays clear of paper %.6f" % top)
		for node in venue.get_children():
			if node.scene_file_path.ends_with("paper-cup.glb"):
				cups += 1
				var low := INF
				var radius := 0.0
				var center := Vector3.ZERO
				for table in tables:
					if node.position.distance_to(table) < 0.39:
						center = table
				for point in vertices(node):
					low = minf(low, point.y)
					radius = maxf(radius, Vector2(point.x - center.x, point.z - center.z).length())
				check(absf(low - center.y) < 0.0006, "cup contact %.6f" % low)
				check(radius < 0.316, "cup clears marker ring %.6f" % radius)
				var axis: Vector3 = node.basis.y
				var fallen := axis.y < 0.5
				tipped += int(fallen)
				var patch: Vector3 = node.position + axis * (0.077 if fallen else 0.0)
				patch.y = 0.911
				var near := shadows.filter(func(n): return n.position.distance_to(patch) < 0.002)
				check(near.size()==1,"one contact directly beneath each cup")
				if fallen and near.size()==1:
					check(absf(near[0].basis.x.normalized().dot(axis))>0.98,"contact axis follows the sleeve")
				if Vector2(node.position.x-center.x,node.position.z-center.z).length() < 0.18:
					offsets.append(node.position - center)
		check(tipped==tables.size()-1 and shadows.size()==cups,"one quiet table and no stray shadows")
		check(offsets.size()==tables.size(),"first cup offsets")
		if arrangements.size()<5:
			for relative in offsets:
				for previous in arrangements:
					check(relative.distance_to(previous)>0.10, "distinct tabletop poses")
				arrangements.append(relative)
		else:
			check(offsets==arrangements.slice(0,2),"repeatable settings on Lobby return")
		# One party in The After Hours left early: a single cup, and its balloons sank.
		var sunken := venue.get_children().filter(func(n): return String(n.name).begins_with("SunkenBalloon") or n is MeshInstance3D and n.mesh is SphereMesh and is_equal_approx(n.mesh.height,0.39)).size()
		check(tables.size() == 2 + index and cups == tables.size()*2-int(index==1) and sunken == 3*int(index==1), "all booth settings")
		if index == 0:
			check(palms.size() == 3, "all palms")
			for table in tables:
				var bench := AABB(table + Vector3(0.70, -0.91, -1.35), Vector3(1.15,1.26,2.70))
				for palm in palms:
					check(not palm.intersects(bench), "foliage separated from booth")
			var walls := venue.find_child("LobbyWallModules", true, false) as MeshInstance3D
			check(walls != null, "lobby walls")
			if walls:
				var faces := walls.global_transform * walls.mesh.get_faces()
				verify_harbour(venue, faces)
				for z in [-6.0, -2.0, 2.0, 6.0]:
					for h in [1.64, 2.92]:
						check(is_inf(first_contact(faces, Vector3(-8, h, z), Vector3(-9.5, h, z))),
							"open window at %.2f, %.2f" % [z, h])
		venue.free()
	print("Architecture checks ", checks, ", failures ", failures)
	quit(1 if failures else 0)
