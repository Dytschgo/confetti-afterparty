extends SceneTree

const Venue = preload("res://game/venue.gd")
const FAN_PATH := "res://assets/props/stage-fan.glb"
const GLB_MAGIC := 0x46546c67
const JSON_CHUNK := 0x4e4f534a
const BIN_CHUNK := 0x004e4942

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var fan := FileAccess.get_file_as_bytes(FAN_PATH)
	check(validate_glb(fan, ["FanHousing", "FanRotor"]).is_empty(), "authored fan GLB")
	if failures == 0:
		var malformed := fan.slice(0, fan.size() - 4)
		check(validate_glb(malformed, ["FanRotor"]) == "invalid GLB header or length", "reject truncated GLB")
		var missing := fan.duplicate()
		var json_end := 20 + missing.decode_u32(12)
		var json := missing.slice(20, json_end).get_string_from_utf8()
		var replacement := json.replace('"FanRotor"', '"Missing!"').to_utf8_buffer()
		for i in replacement.size():
			missing[20 + i] = replacement[i]
		check(validate_glb(missing, ["FanHousing", "FanRotor"]) == "missing mesh node FanRotor", "reject GLB without named rotor")
	var venue := Venue.new()
	root.add_child(venue)
	venue.build(1)
	var rotor := venue.fan_rotor as MeshInstance3D
	check(is_instance_valid(rotor), "the venue attaches the imported rotor as a mesh")
	if is_instance_valid(rotor):
		var housing := rotor.get_parent().get_node_or_null("FanHousing") as MeshInstance3D
		check(is_instance_valid(housing), "the static grille is a sibling of the rotor")
		check(rotor.transform.is_equal_approx(Transform3D.IDENTITY), "rotor pivot is centered with its Z axis facing the grille")
		check(rotor.global_position.is_equal_approx(Vector3(8.60, 1.35, -8.92)), "fan retains its stage anchor")
		check_mesh(rotor, 1, 1200)
		if is_instance_valid(housing):
			check_mesh(housing, 4, 16000)
			var bounds := housing.get_aabb()
			check(bounds.position.x >= -1.28 and bounds.end.x <= 1.28 and bounds.size.z <= 1.13,
				"fan stays inside the trolley footprint")
			var grille := housing.global_transform
			var center := rotor.global_position
			rotor.rotate_z(0.7)
			check(is_equal_approx(rotor.rotation.z, 0.7) and center.is_equal_approx(rotor.global_position)
				and grille.is_equal_approx(housing.global_transform), "rotor spins without moving the centered hub or grille")
	check(validate_glb(FileAccess.get_file_as_bytes("res://assets/props/cleanup-station.glb"),
		["StationCabinet", "UnloadLamp"]).is_empty(), "authored cleanup station GLB")
	check_station(venue, Vector3(-8.6, 0, 6.4))
	check_ceiling(venue)
	check_floor(venue,5.073)
	venue.free()
	var lobby := Venue.new()
	root.add_child(lobby)
	lobby.build(0)
	check_station(lobby, Vector3(-5.7, 0, 6.0))
	check_floor(lobby,4.68)
	lobby.free()
	check_prop("lobby-vac", "LobbyVac", 6, 8000)
	check_prop("disco-skate", "DiscoSkate", 7, 8000)
	check_prop("stage-remote", "StageRemote", 7, 5000)
	for asset: String in ["crew-pickup", "vacuum-grip", "hotel-reception", "booth-furniture",
		"potted-palm", "paper-cup", "party-debris", "room-gate", "lobby-pendant",
		"neon-fixture", "dance-stage", "stage-speaker", "mirror-ball"]:
		check_venue_prop(asset)
	quit(1 if failures else 0)

func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + description)

func check_floor(room: Venue, height: float) -> void:
	var slab := room.find_child("FloorSlab",true,false) as MeshInstance3D
	check(is_instance_valid(slab),"venue includes modelled floor")
	if not slab:
		return
	var finishes := {}
	for i in slab.mesh.get_surface_count():
		var m := slab.get_surface_override_material(i) as ShaderMaterial
		if not m:
			continue
		var fixture: Vector3 = m.get_shader_parameter("fixture")
		check(m.shader==Venue.SURFACE_LIGHT and m.get_shader_parameter("surface")==0 and fixture.is_equal_approx(Vector3(5,height,5.2)),"sheen aligns to the diffuser")
		var brass: bool = m.get_shader_parameter("metal") > 0.5
		var finish := "brass" if brass else ("stone" if m.get_shader_parameter("matte")>=0.5 else "tile")
		if finish!="stone":
			check(m.get_shader_parameter("grain") is Texture2D,finish+" retains imported grain")
		finishes[finish] = true
	check(finishes.size()==3 and slab.mesh.get_surface_count()==3,"all three finishes share the floor shader")

func check_ceiling(venue: Venue) -> void:
	var remaining := [Vector2(-5,-5.2),Vector2(5,-5.2),Vector2(-5,5.2),Vector2(5,5.2)]
	var motors := 0
	var triangles := 0
	for root_node in venue.get_children():
		var motor := root_node.scene_file_path == Venue.MIRROR_BALL_CEILING_MOUNT.resource_path
		if not motor and root_node.scene_file_path != Venue.NEON_CEILING_MOUNT.resource_path:
			continue
		var prop := root_node as Node3D
		var parts := prop.find_children("*","MeshInstance3D",true,false)
		if prop is MeshInstance3D:
			parts.append(prop)
		if parts.size()!=1:
			check(false,"a ceiling mount uses one static mesh")
			continue
		var mesh := parts[0] as MeshInstance3D
		triangles += check_mesh(mesh,2,1800 if motor else 650)
		var bounds: AABB = mesh.global_transform * mesh.get_aabb()
		check(mesh.mesh.get_surface_count()==2,"mount retains its two finishes")
		check(is_equal_approx(prop.position.y,Venue.CEILING_SOFFIT_Y) and bounds.end.y >= Venue.CEILING_SOFFIT_Y and bounds.end.y <= Venue.CEILING_SOFFIT_Y+.005,"mount seats in the soffit")
		if motor:
			motors += 1
			var center := venue.disco.position
			check(prop.position.is_equal_approx(Vector3(center.x,Venue.CEILING_SOFFIT_Y,center.z)),"canopy is coaxial with mirror ball")
			check(bounds.size.x>1.3 and bounds.size.z>1.3 and bounds.position.y>=Venue.CEILING_SOFFIT_Y-.11,"wide canopy stays above the swivel")
		else:
			var at := Vector2(prop.position.x,prop.position.z)
			remaining.erase(at)
			check(bounds.position.z < at.y-.33 and bounds.end.z > at.y+.33 and bounds.position.y >= Venue.CEILING_SOFFIT_Y-.145,"brackets straddle tube and clear the lens")
	check(motors==1 and remaining.is_empty() and triangles<=4400,"one ceiling motor and four pairs of tube mounts stay in budget")

func check_station(venue: Node3D, anchor: Vector3) -> void:
	var lamp := venue.station_light as MeshInstance3D
	check(is_instance_valid(lamp), "station at %s has an imported unload lamp" % anchor)
	if is_instance_valid(lamp):
		var cabinet := lamp.get_parent().get_node_or_null("StationCabinet") as MeshInstance3D
		check(is_instance_valid(cabinet) and cabinet.global_position.is_equal_approx(anchor), "cabinet uses the existing station anchor")
		if is_instance_valid(cabinet):
			check_mesh(cabinet, 5, 5000)
			var bounds := cabinet.get_aabb()
			check(bounds.size.x <= 3.301 and bounds.size.z <= 2.301, "cabinet stays on the station pad")
			# The service hatch sits proud of the rear shell, inside the existing pad.
			var faces := cabinet.mesh.get_faces()
			for x in [-0.517, 0.517]:
				for row in 5:
					var probe := Vector3(x, 1.002 - row * 0.078, 0.70)
					var hit := false
					for i in range(0, faces.size(), 3):
						if Geometry3D.segment_intersects_triangle(probe, probe - Vector3.BACK * 0.065,
								faces[i], faces[i + 1], faces[i + 2]) != null:
							hit = true
							break
					check(hit, "rear hatch vent reaches the rolled steel lip at %s" % probe)
		check_mesh(lamp, 1, 250)
		var finish := lamp.mesh.surface_get_material(0) as StandardMaterial3D
		check(is_instance_valid(finish) and finish.emission_enabled, "the unload gauge remains luminous")
		var center := lamp.global_position
		lamp.scale.x = 0.25
		check(center.is_equal_approx(lamp.global_position), "the unload gauge shrinks around its own pivot")

func check_prop(file: String, mesh_name: String, min_surfaces: int, max_triangles: int) -> void:
	var path := "res://assets/props/%s.glb" % file
	check(validate_glb(FileAccess.get_file_as_bytes(path), [mesh_name]).is_empty(), "authored %s GLB" % file)
	var scene := load(path) as PackedScene
	if not is_instance_valid(scene):
		check(false, "%s is importable" % file)
		return
	var prop := scene.instantiate()
	var mesh := prop if prop is MeshInstance3D else prop.find_child(mesh_name)
	if mesh is MeshInstance3D:
		check_mesh(mesh, min_surfaces, max_triangles)
	else:
		check(false, "%s has an imported mesh" % file)
	prop.free()

func check_venue_prop(asset: String) -> void:
	var path := "res://assets/props/%s.glb" % asset
	check(validate_glb(FileAccess.get_file_as_bytes(path), ["LightLens"] if asset == "neon-fixture" else []).is_empty(),
		"authored venue GLB %s" % asset)
	var scene := load(path) as PackedScene
	if not is_instance_valid(scene):
		check(false, "%s imports as a scene" % asset)
		return
	var prop := scene.instantiate()
	var models := prop.find_children("*", "MeshInstance3D", true, false)
	if prop is MeshInstance3D:
		models.append(prop)
	check(not models.is_empty(), "%s has visible mesh geometry" % asset)
	var triangles := 0
	for model: MeshInstance3D in models:
		triangles += check_mesh(model, 1, 24000)
	check(triangles > 0 and triangles <= 24000, "%s fits the venue budget with %d triangles" % [asset, triangles])
	prop.free()

func check_mesh(node: MeshInstance3D, min_surfaces: int, max_triangles: int) -> int:
	var mesh := node.mesh as ArrayMesh
	if not is_instance_valid(mesh):
		check(false, "%s has an imported mesh" % node.name)
		return 0
	var triangles := 0
	var surfaces := mesh.get_surface_count()
	for i in surfaces:
		check(mesh.surface_get_primitive_type(i) == Mesh.PRIMITIVE_TRIANGLES and mesh.surface_get_material(i) != null,
			"%s surface %d is shaded triangle geometry" % [node.name, i])
		triangles += mesh.surface_get_array_index_len(i) / 3
	check(surfaces >= min_surfaces and triangles > 0 and triangles <= max_triangles,
		"%s has %d shaded surfaces and %d triangles" % [node.name, surfaces, triangles])
	return triangles

func validate_glb(data: PackedByteArray, required_nodes: Array) -> String:
	if data.size() < 28 or data.decode_u32(0) != GLB_MAGIC or data.decode_u32(4) != 2 or data.decode_u32(8) != data.size():
		return "invalid GLB header or length"
	var json_size := data.decode_u32(12)
	var json_end := 20 + json_size
	if json_size % 4 != 0 or json_end + 8 > data.size() or data.decode_u32(16) != JSON_CHUNK:
		return "invalid GLB JSON chunk"
	var bin_size := data.decode_u32(json_end)
	if bin_size % 4 != 0 or json_end + 8 + bin_size != data.size() or data.decode_u32(json_end + 4) != BIN_CHUNK:
		return "invalid GLB binary chunk"
	var document: Variant = JSON.parse_string(data.slice(20, json_end).get_string_from_utf8())
	if not document is Dictionary or document.get("asset", {}).get("version") != "2.0":
		return "invalid glTF document"
	var buffers: Array = document.get("buffers", [])
	if buffers.size() != 1 or buffers[0].has("uri") or buffers[0].get("byteLength", 0) > bin_size:
		return "geometry must be embedded"
	for image in document.get("images", []):
		if image.has("uri") or not image.has("bufferView"):
			return "textures must be embedded"
	for node_name in required_nodes:
		var found := false
		for node in document.get("nodes", []):
			if node.get("name") == node_name and int(node.get("mesh", -1)) in range(document.get("meshes", []).size()):
				found = true
				break
		if not found:
			return "missing mesh node " + node_name
	return ""
