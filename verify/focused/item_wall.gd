extends SceneTree
## No main scene, save, sound, clock or viewport capture.
const Fixture = preload("res://verify/focused/fixture.gd")
const Venue = preload("res://game/venue.gd")
const Wall = preload("res://game/campaign/item_wall.gd")
const Paper = preload("res://game/paper_field.gd")
var t := Fixture.new("item-wall")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var venue := Venue.new()
	root.add_child(venue)
	venue.build(0)
	_desk(venue)
	var camera := Camera3D.new()
	camera.near = 0.05
	camera.fov = 77
	root.add_child(camera)
	var paper := Paper.new()
	paper.setup(0,4819)
	var module := venue.find_child("LobbyWallModules",true,false) as MeshInstance3D
	if not t.check(module!=null,"real Lobby wall loaded"):
		t.finish(self)
		return
	var collision := module.mesh.create_trimesh_shape()
	var triangle_data := collision.get_faces()
	for low: bool in [false,true]:
		var wall := Wall.new()
		venue.add_child(wall)
		wall.setup(low)
		_collection(wall,camera)
		_fit(wall,venue,paper,module,triangle_data)
		wall.free()
	camera.free()
	venue.free()
	t.finish(self)

func _bounds(node: Node3D) -> AABB:
	var meshes := node.find_children("*","MeshInstance3D",true,false)
	if node is MeshInstance3D:
		meshes.append(node)
	var bounds := AABB()
	for child: MeshInstance3D in meshes:
		var box := child.global_transform*child.get_aabb()
		bounds = bounds.merge(box) if bounds.has_surface() else box
	return bounds

func _fit(wall: Wall, venue: Venue, paper: Paper, module: MeshInstance3D, faces: PackedVector3Array) -> void:
	var body := wall.get_node("LostAndFound") as MeshInstance3D
	var box := _bounds(body)
	var foot := wall.footprint()
	var timber := body.get_active_material(0) as StandardMaterial3D
	var brass := body.get_active_material(1) as StandardMaterial3D
	t.check(body.mesh.get_surface_count()==4 and timber.albedo_texture!=null and
		timber.albedo_texture.get_size()==Vector2(128,128) and brass.metallic>0.5,
		"baked walnut grain and brass survive loading")
	t.check(box.position.is_equal_approx(Vector3(0.39,1.38,9.52)) and
		box.end.is_equal_approx(Vector3(3.91,3.212,9.84)) and
		foot.is_equal_approx(Rect2(box.position.x,box.position.z,box.size.x,box.size.z)),
		"measured cabinet, exact south wall footprint")
	t.check(box.position.z>9.40+0.05 and foot.position.distance_to(Vector2(0,6.7))>2.5,
		"clear of player clamp, camera near plane and spawn")
	var clear := true
	for rect in venue.furniture:
		if rect.grow(0.28).intersects(foot) or rect.grow(0.28).has_point(Vector2(2.15,7.55)):
			clear = false
	for p in paper.points:
		if foot.grow(0.28).has_point(p):
			clear = false
	for prop: MeshInstance3D in venue.find_children("*","MeshInstance3D",true,false):
		if prop!=module and not wall.is_ancestor_of(prop) and box.intersects(_bounds(prop)):
			print("Collision: ",prop.get_path())
			clear = false
	t.check(clear,"actual furniture, gate, art, plant, floor paper and viewing position clear")
	# Intersect the imported triangles, including mouldings, along the
	# direction of the screws. A plain room-size assertion misses the trim.
	var seated := true
	for x: float in [0.49,2.15,3.81]:
		for y: float in [1.58,2.29,3.02]:
			var from := module.to_local(Vector3(x,y,9.3))
			var depth := INF
			for j in range(0,faces.size(),3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(from,Vector3.BACK,faces[j],faces[j+1],faces[j+2])
				if hit != null:
					depth = minf(depth,module.to_global(hit).z)
			# The GLB quantises the 9.84 m plane to 9.8397 m. Allow a half mm of bedding.
			seated = seated and depth<=box.end.z+0.00001 and box.end.z-depth<0.0005
	t.check(seated,"nine seat samples against imported plaster")
	var inside := true
	for i in Wall.IDS.size():
		var model := wall.get_node(Wall.IDS[i]) as Node3D
		var bounds := wall.global_transform.affine_inverse()*_bounds(model)
		var x := (i-2)*0.64 if i<5 else (i-9)*0.35
		var chamber := AABB(Vector3(x-0.30,2.329,0.048),Vector3(0.60,0.462,0.272)) if i<5 else \
			AABB(Vector3(x-0.155,1.616,0.044),Vector3(0.31,0.55,0.25))
		if not chamber.encloses(bounds):
			inside = false
			print(model.name," ",bounds," outside ",chamber)
		if i<2 and not is_equal_approx(bounds.position.y,2.33):
			inside = false
	t.check(inside,"all fourteen original models inside their bays and both freestanding props seated")

func _collection(wall: Wall,camera: Camera3D) -> void:
	var flags := {"skate":true,"key109":false,"invalid":true}
	wall.refresh(flags)
	t.check(wall.inspect("skate").earned and not wall.inspect("key109").earned and wall._count==1
		and wall.inspect("invalid").is_empty() and wall.inspection_model("key109")==null,
		"earned-only, ignores unknown ids and false flags")
	t.check(wall.prompt("key107")=="E  Read key tag 107"
		and wall.inspect("key107").detail.contains("Ember Foundry") and wall.prompt("invalid").is_empty(),
		"empty cubbies read as tags, never travel or entry prompts")
	var exhibit := wall.get_node("skate")
	var pointer := wall._pointer
	var preset := wall._low
	wall.set_low(false)
	wall.tick(0.04,"skate")
	t.check(pointer.visible and pointer.scale.x>0.041 and pointer.scale.x<0.41,"Normal pointer in flight")
	wall.set_low(true)
	t.check(wall._focus=="skate" and is_equal_approx(pointer.scale.x,0.41)
		and wall._caption.text=="10% faster on foot, +15 bag","Low settles an existing highlight without another frame")
	wall.tick(0.0,"key109")
	t.check(is_equal_approx(pointer.scale.x,0.15) and wall._caption.text.begins_with("Missing"),
		"Low snaps to the empty key slot")
	wall.set_low(false)
	t.check(wall._focus=="key109" and is_equal_approx(pointer.scale.x,0.15),
		"Normal retains the completed highlight")
	wall.tick(0.04,"skate")
	t.check(pointer.scale.x>0.041 and pointer.scale.x<0.41 and wall._pointer==pointer
		and wall.get_node("skate")==exhibit and wall.inspect("skate").earned
		and not wall.inspect("key109").earned and wall._count==1,
		"new focus animates again without replacing the items or changing ownership")
	wall.tick(0.0,"")
	wall.set_low(preset)
	for id: String in Wall.IDS:
		flags[id] = true
	var before := flags.duplicate()
	wall.refresh(flags)
	t.check(wall.prompt("key107")=="E  Inspect Room 107 key" and wall.inspect("key107").earned
		and wall.prompt("skate")=="E  Disco Skate","inspect the actual key after earning it")
	wall.refresh(flags)
	t.check(wall.inspect("skate").benefit=="10% faster on foot, +15 bag" and wall.inspect("remote").benefit=="Stage fan unlocked"
		and wall.inspect("lens").benefit=="Aimed skills +1 m" and wall.inspect("impeller").benefit=="Sweep +0.8 m"
		and wall.inspect("cam").benefit=="Piston every 0.5 s on Void Vacuum","permanent benefit labels")
	camera.position = Vector3(2.15,1.64,7.55)
	for id: String in Wall.IDS:
		var model := wall.get_node(id) as Node3D
		var tag := wall._tags[id]
		var item := wall.inspect(id)
		var copy := wall.inspection_model(id)
		var good := model.is_visible_in_tree() and copy!=null and copy.get_parent()==null and copy.transform==Transform3D.IDENTITY
		var label_size := tag.font.get_string_size(tag.text,HORIZONTAL_ALIGNMENT_CENTER,-1,tag.font_size)*tag.pixel_size
		good = good and label_size.x <= (0.461 if Wall.IDS.find(id)<5 else 0.161) and label_size.y<0.1
		if id.begins_with("key"):
			good = good and tag.text==id.trim_prefix("key") and item.benefit.contains("+1 bag slot") and item.benefit.contains("Free Store Upgrade")
		if copy:
			copy.free()
		for point: Vector3 in [_bounds(model).get_center(),tag.global_position]:
			camera.look_at(point)
			var pose := camera.global_transform
			var target := wall.inspect_target(camera)
			wall.tick(0.05,target)
			good = good and target==id and camera.global_transform==pose and wall._pointer.visible \
				and wall._caption.text==item.benefit and camera.rotation.x<0.84
		t.check(good and item.earned and not item.detail.is_empty() and not item.benefit.is_empty(),id+" model, tag, silent replay copy and benefit")
	t.check(flags==before and wall._count==14,"idempotent and no mutation of the campaign")
	wall.tick(0.1,"")
	t.check(not wall._pointer.visible and wall._caption.text.begins_with("14"),"full count restored on leaving focus")
	camera.look_at(wall.to_global(Wall.CROWN_AT))
	t.check(wall.inspect_target(camera).is_empty() and wall.inspection_model(Wall.CROWN) == null
			and wall.prompt(Wall.CROWN).is_empty(), "no phantom Crown or spoiler before defeating the Proprietor")
	flags[Wall.CROWN] = true
	wall.refresh(flags)
	wall.refresh(flags)
	t.check(wall._count == 15 and wall._caption.text.begins_with("15  /  15")
			and wall.inspect_target(camera) == Wall.CROWN, "the earned trophy counts once and can be aimed at from the cabinet")
	var trophy := wall.get_node(Wall.CROWN) as Node3D
	var area := wall.global_transform.affine_inverse() * _bounds(trophy)
	t.check(area.position.y > 3.212 and area.end.y < 4.5 and area.position.z > 0.0 and area.end.z < 0.32
			and trophy.find_child("SunCrown",true,false), "the real sun mask clears both the cabinet and wall trim")
	camera.position.z = 7.32
	camera.look_at(wall.to_global(Wall.CROWN_AT))
	t.check(camera.rotation.x < 0.84 and wall.inspect_target(camera) == Wall.CROWN, "aim at the high sun from a full cabinet view")
	camera.position.z = 6.4
	camera.look_at(wall.to_global(Wall.CROWN_AT))
	t.check(wall.inspect_target(camera).is_empty(), "no Crown prompt across the room")
	camera.position.z = 7.55
	camera.look_at(wall.to_global(Wall.CROWN_AT))
	wall.tick(0.1, Wall.CROWN)
	var crown := wall.inspection_model(Wall.CROWN)
	t.check(crown and not crown.get_parent() and crown.transform == Transform3D.IDENTITY
			and wall._pointer.visible and wall._caption.text == wall.inspect(Wall.CROWN).benefit
			and wall.prompt(Wall.CROWN).contains("Crown"), "silent inspection uses a detached trophy and the correct sign")
	if crown:
		crown.free()
	flags.erase(Wall.CROWN)
	wall.refresh(flags)
	t.check(not wall._pointer.visible and not trophy.visible and wall._count == 14 and wall.inspect_target(camera).is_empty()
			and wall.inspection_model(Wall.CROWN) == null and flags == before, "changing profile hides the trophy and its focus")
	var target := wall.to_global(Vector3(0,1.86,0.16))
	var misses := true
	for pos: Vector3 in [Vector3(2.15,1.64,5.6),Vector3(2.15,1.64,10),Vector3(0.1,1.64,9.26)]:
		camera.position = pos
		camera.look_at(target)
		misses = misses and wall.inspect_target(camera).is_empty()
	camera.position = Vector3(2.15,1.64,7.55)
	camera.look_at(Vector3.ZERO)
	t.check(misses and wall.inspect_target(camera).is_empty(),"no far, behind, grazing, or averted selection")
	wall.refresh({})
	camera.look_at(target)
	wall.tick(0.1,wall.inspect_target(camera))
	t.check(wall._caption.text.begins_with("Missing") and wall._count==0,"empty bay previews the bonus")
	wall.hide()
	t.check(wall.inspect_target(camera).is_empty(),"hidden room cannot intercept input")
	wall.show()
	wall.refresh(flags)

func _desk(venue: Venue) -> void:
	var finish := preload("res://game/desk_finish.gdshader")
	var brass := 0
	var wood := 0
	var other := 0
	for mesh: MeshInstance3D in venue.find_children("*","MeshInstance3D",true,false):
		if not mesh.mesh:
			continue
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_surface_override_material(i) as ShaderMaterial
			if not material or material.shader!=finish:
				continue
			var source := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if mesh.name!="HotelReception" or not source:
				other += 1
				continue
			match source.resource_name:
				"Satin hotel brass": brass += 1
				"Warm walnut","Polished walnut molding": wood += 1
				_: other += 1
			t.check(is_equal_approx(material.get_shader_parameter("metal"),source.metallic)
					and is_equal_approx(material.get_shader_parameter("matte"),source.roughness)
					and material.get_shader_parameter("tint")==source.albedo_color,"retain original desk finish factors")
	t.check(brass==1 and wood==2 and not other,"finish confined to the three surface overrides on reception")
