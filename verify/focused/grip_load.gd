extends SceneTree
## Compare against the previous side-lean transform, with no equip lift in progress.
const Fixture = preload("res://verify/focused/fixture.gd")
const Tool = preload("res://game/tool_animation.gd")
const Hotel = preload("res://game/main.gd")
const Tour = preload("res://game/scale/grand_tour.gd")
const DT := 1.0 / 60.0
const CUFF := Vector3(.218,.603,.248) # Nondeforming wrist ring in crew_hands.py.
var t := Fixture.new("grip-load")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var folder := Fixture.arg("save-dir")
	if not t.check(DisplayServer.get_name()=="headless" and AudioServer.get_driver_name()=="Dummy"
			and folder.is_absolute_path() and not DirAccess.dir_exists_absolute(folder)
			and OS.get_cmdline_user_args().size()==1,"fresh absolute --save-dir only, headless Dummy"):
		t.finish(self)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	var hotel := Hotel.new()
	root.add_child(hotel)
	hotel.ledger.levels.vacuum = 1
	hotel.mode = "play"
	hotel.draw_ui()
	for low in [false,true]:
		hotel.ledger.settings.low_graphics = low
		hotel.ledger.pitch = 0.0 # Start dry, then aim at live scraps.
		hotel.tool_animation.reset(hotel.ledger.yaw)
		exercise(hotel.tool_animation,hotel,null,low)
	check_casts(hotel.tool_animation,hotel.camera)
	await dispose(hotel)
	for low in [false,true]:
		set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
		var g := Tour.new()
		g.automated = true
		g.origin_path = folder.path_join("express-%s" % low)
		root.add_child(g)
		g.tour.stage = 8
		g.tour.rank = 5
		g.tour.medals = 255
		g.tour.skills = [2,1,2]
		g.tour.motor = 4
		g._load_stage()
		g._resume()
		g.automated = false
		g.eye.position = Vector3(5.95,1.64+g.field.footing(Vector2(5.95,8)),8)
		g.eye.rotation = Vector3(-1.38,0,0)
		for i in 42:
			g._physics_process(DT)
		g.charge = g._charge_cost()
		var q := InputEventKey.new()
		q.keycode = KEY_Q
		q.pressed = true
		g._input(q)
		t.check(g.tour.machine()==8 and g.low==low and g.pulse_time>0 and g.tour.removed>0,"Express Q without mouse")
		exercise(g.tool,null,g,low)
		await dispose(g)
	t.check(not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),"button up after rapid re-press")
	await process_frame
	await Tour.Sounds.drain(self)
	t.finish(self)

func dispose(scene: Node) -> void:
	# A whole 135-step sweep ran inside one engine frame. Let the Dummy
	# mixer drain the stopping voices before destroying the scene.
	scene.set_process(false)
	scene.set_physics_process(false)
	scene.sound.stop_all()
	var score := (scene as Hotel).room_music if scene is Hotel else (scene as Tour).music
	score.set_active(false)
	score.set_process(false)
	for player in scene.find_children("*","AudioStreamPlayer",true,false):
		player.stop()
	await process_frame
	await process_frame
	await create_timer(.2).timeout
	scene.free()

func project(p: Vector3, camera: Camera3D) -> Vector2:
	return Vector2(p.x,-p.y)*(360.0/tan(deg_to_rad(camera.fov)*.5)/-p.z)

# Isolate an upgrade response on an already seated grip. The live paid
# held-cast input and its charge/ledger checks remain in loaded_burst.
func check_casts(tool: Tool, camera: Camera3D) -> void:
	var previous_peak := 0.0
	var surfaces := grip_surfaces(tool.sleeve)
	for tier in 5:
		tool.reset(0.0)
		tool.set_suction_active(true)
		for i in 80:
			tool.animate_sweep(DT,0.0,0.0)
		var aperture := tool.intake.global_position
		var before := project(camera.to_local(tool.sleeve.to_global(CUFF)),camera)
		var peak := 0.0
		var clear := true
		for i in 15:
			var weight := Tool.cast_load((i+1)*DT,tier)
			tool.animate_sweep(DT,0.0,0.0,false,weight)
			var pixel := project(camera.to_local(tool.sleeve.to_global(CUFF)),camera)
			peak = maxf(peak,pixel.distance_to(before))
			clear = clear and aperture.distance_to(tool.intake.global_position) < .00001
			if i in [2,3,5]:
				var tr := camera.global_transform.affine_inverse()*tool.sleeve.global_transform
				clear = clear and check_silhouette(tr,surfaces,camera,tool.brace)
		t.check(clear and peak>previous_peak+.5 and peak<=6.0 and tool.vacuum.transform==tool.vacuum_rest,
			"tier %d held strike %.3f px at 720p, clear and settled" % [tier,peak])
		previous_peak = peak
	tool.reset(0.0)

# Read the imported morph once. Transform the actual sleeve at peak poses,
# including the elbow and the back cap that must stay outside the frame.
func grip_surfaces(mesh: MeshInstance3D) -> Array:
	var surfaces := []
	var contacts := 0
	var moved := 0
	var fixed := true
	for s in mesh.mesh.get_surface_count():
		var rest: PackedVector3Array = mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var offsets: PackedVector3Array = mesh.mesh.surface_get_blend_shape_arrays(s)[0][Mesh.ARRAY_VERTEX]
		for j in rest.size():
			if mesh.mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
				offsets[j] -= rest[j]
			if rest[j].z <= .299:
				contacts += 1
				fixed = fixed and offsets[j].length() < .0001
			elif offsets[j].length() > .01:
				moved += 1
		surfaces.append([rest,offsets])
	t.check(fixed and contacts>40 and moved>40,"imported brace flexes forearm only, palm and fingers fixed")
	return surfaces

func check_silhouette(eye_from_mesh: Transform3D, surfaces: Array, camera: Camera3D, weight: float) -> bool:
	var ends := 0
	for pair: Array in surfaces:
		var rest: PackedVector3Array = pair[0]
		var offsets: PackedVector3Array = pair[1]
		for j in rest.size():
			var p := eye_from_mesh * (rest[j] + offsets[j] * weight)
			if p.z >= -camera.near or project(p,camera).y <= 8.0:
				return false
			if rest[j].z > .89:
				ends += 1
				var pixel := project(p,camera)
				if absf(pixel.x) < 640 and pixel.y < 360:
					return false
	return ends > 0

func exercise(tool: Tool, hotel: Hotel, tour: Tour, low: bool) -> void:
	var model := tool.nozzle_head.get_parent() as Node3D
	var camera := hotel.camera if hotel else tour.eye
	var canister := model.get_node("Canister") as MeshInstance3D
	var cuff_rest := tool.vacuum.to_local(tool.sleeve.to_global(CUFF))
	var travel: Array[float] = []
	var visible_rig := true
	var drift := 0.0
	var grip := tool.sleeve.get_parent() as Node3D
	var seated := grip.transform
	var contact := canister.global_transform.affine_inverse() * tool.sleeve.global_transform
	var surfaces := grip_surfaces(tool.sleeve)
	var hand_clear := true
	var body := model.transform
	var angle: Array[float] = []
	var aligned := true
	var still := true
	var clear := true
	var sampled := {}
	var pulls := 0
	var leaning := false
	var release := 42 if hotel else 22 # Q: .6 seconds, suction while remaining > .22.
	var context := "%s low=%s" % ["hotel" if hotel else "Q",low]
	for i in 135:
		var active := i<release or (hotel!=null and i>=47 and i<63)
		if hotel:
			if i in [0,42,47,63]:
				var mouse := InputEventMouseButton.new()
				mouse.button_index = MOUSE_BUTTON_LEFT
				mouse.pressed = active
				Input.parse_input_event(mouse)
				Input.flush_buffered_events()
			# Stage two standing poses over real paper. Never bypass pickup cadence.
			if i in [14,28]:
				var field = hotel.ledger.fields[0]
				var target: Vector2 = field.points[field.alive.find(1)]
				hotel.ledger.position = Vector3(target.x,0,target.y)
				hotel.ledger.pitch = -1.38
			if i>=34 and i<=42:
				hotel.ledger.yaw += .05
			var old := hotel.ledger.bag
			hotel._physics_process(DT)
			if i>=12 and i<release and hotel.ledger.bag>old:
				pulls += 1
			hotel._process(DT)
			if i==release:
				leaning = absf(tool.sweep_load.y)>.1
		else:
			tour._physics_process(DT)
		var weight := tool.hose.get_blend_shape_value(0)*0.5+tool.hose.get_blend_shape_value(1)
		var head := tool.nozzle_rest+tool.nozzle_draw*weight
		var lean := Basis.from_euler(Vector3(0,-.042*tool.sweep_load.y,-.093*tool.sweep_load.y))
		var base := Transform3D(lean,tool.nozzle-lean*tool.nozzle)*tool.vacuum_rest
		var socket := body*(head+tool.nozzle_head.basis*tool.intake.position)
		var actual := tool.vacuum.transform
		# Check the exact authored contact independently of the visual scale.
		var reference := (tour.mount.transform if tour else hotel.tool_mount.transform)*base
		var cuff := camera.to_local(tool.sleeve.to_global(CUFF))
		var pixel := project(cuff,camera)
		var shift := pixel-project(reference*cuff_rest,camera)
		travel.append(shift.y)
		visible_rig = visible_rig and tool.sleeve.is_visible_in_tree() and canister.is_visible_in_tree() \
			and cuff.z < -camera.near and absf(pixel.x)<640 and absf(pixel.y)<360 \
			and shift.length() <= (.03 if low else 6.0)
		var aperture := camera.to_local(tool.intake.global_position)
		drift = maxf(drift,project(aperture,camera).distance_to(project(reference*socket,camera)))
		aligned = aligned and tool.suction_active==active and model.transform==body and grip.transform==seated \
			and aperture.distance_to(reference*socket)<0.00001 \
			and tool.nozzle_head.position.is_equal_approx(head) and is_equal_approx(weight,tool.suction_pose) \
			and (actual*socket).distance_to(base*socket)<0.00001
		if hotel:
			var projected := Hotel.PaperView.flight_socket(tool.intake.global_transform,camera.global_position,hotel.tool_mount.scale.x)
			var virtual_mouth := camera.to_local(projected.origin)
			aligned = aligned and virtual_mouth.distance_to(base*socket)<0.00002 \
					and project(virtual_mouth,camera).distance_to(project(aperture,camera))<0.03
		var local_grip := canister.global_transform.affine_inverse() * tool.sleeve.global_transform
		aligned = aligned and local_grip.origin.distance_to(contact.origin) < .0001 			and local_grip.basis.is_equal_approx(contact.basis)
		if i in [2,5,10,release-1,release+2,release+5,49,65,134]:
			var eye_from_mesh := camera.global_transform.affine_inverse()*tool.sleeve.global_transform
			hand_clear = hand_clear and check_silhouette(eye_from_mesh,surfaces,camera,tool.sleeve.get_blend_shape_value(0))
		angle.append((base.basis.inverse()*actual.basis).get_euler().x)
		if low or (i>=12 and i<release) or i>=(75 if hotel else release+12):
			still = still and actual.is_equal_approx(base)
		# Check visible upgraded hardware at peak deflection. tour_motion covers the base rig.
		if tour and i in [2,3,release+2,release+3]:
			for holder in [tour.upgrades._shoe,tour.upgrades._badge,tour.upgrades._shoulder,tour.upgrades._rack]:
				for part: MeshInstance3D in holder.find_children("*","MeshInstance3D",true,false):
					if not part.is_visible_in_tree():
						continue
					sampled[holder] = true
					var tr := tour.eye.global_transform.affine_inverse()*part.global_transform
					for s in part.mesh.get_surface_count():
						for v: Vector3 in part.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
							var p := tr*v
							clear = clear and p.z < -camera.near and project(p,camera).y>8.0
	t.check(aligned and tool.suction_pose==0 and tool.vacuum.transform==tool.vacuum_rest,context+" grip, hose, socket and rest")
	t.check(hand_clear,context+" loaded sleeve below aim, near plane clear, rear cap outside picture")
	t.check(visible_rig and drift<.03,context+" cuff in frame, actual intake drift %.4f px" % drift)
	t.check(low or (travel[2]>=1 and travel[release+2]<=-1),
		context+" signed cuff px at 720p %.3f / %.3f" % [travel[2],travel[release+2]])
	t.check(still and angle.max()<=.01501 and angle.min()>=-.01501,context+" no drift, repeated kicks or excessive rotation")
	if not low:
		t.check(angle[2]>.01 and angle[release+2]<-.01,context+" load and unload oppose")
	if hotel:
		t.check(pulls>=2 and leaning!=low and (low or travel[49]>1),context+" held pickups, turning release and quick repress")
	if tour:
		t.check(clear and sampled.size()==4,context+" Express hardware clears near plane and 8 px aim margin at 720p")
