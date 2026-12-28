extends "res://verify/focused/room_gallery.gd"
## Render a repeatable approach and a held left mouse stroke in a real venue.
## Use the room_gallery flags with --room=1 through 10, and optionally --calm.
const Finish = preload("res://game/campaign/paper_finish.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const Sounds = preload("res://game/sounds.gd")
const Card = preload("res://ui/room_card.gd")
var checks := Fixture.new("paper-play")

func _button(down: bool) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	button.pressed = down
	Input.parse_input_event(button)
	Input.flush_buffered_events()

func _aim() -> bool:
	var want: int = Finish.ROOMS[room]
	if want==Finish.PRISM:
		want = Finish.ARC
	var f = game.field
	var camera: Camera3D = game.eye
	var score := INF
	var pose := Transform3D.IDENTITY
	# Stay on walkable floor. Find a view of the patch from normal eye
	# height where the brush also reaches under the centre of the patch.
	for place in [Vector2(0,8),Vector2(1,6),Vector2(-3,6),Vector2(2,4),Vector2(-3,3),Vector2(3,0)]:
		if not f.can_walk(place):
			continue
		camera.position = Vector3(place.x,1.64+f.footing(place),place.y)
		for turn in 36:
			var yaw := TAU*turn/36.0
			for downward in [0.30,0.47,0.59,0.72,0.88,1.12]:
				camera.rotation = Vector3(-downward,yaw,0)
				var hit: Vector3 = f.aim(camera.position,-camera.basis.z,4.5)
				if not hit.is_finite() or f.finish_at(hit)!=want:
					continue
				var s := absf(camera.position.distance_to(hit)-2.9)+0.7*absf(downward-0.65)+0.65*(1.0-cos(yaw))
				for d in [Vector3.RIGHT,Vector3.BACK,Vector3.LEFT,Vector3.FORWARD]:
					if f.finish_at(hit+d*0.37)!=want:
						s += 0.73
				if s<score:
					score = s
					pose = camera.transform
		if score<0.65:
			break
	camera.transform = pose
	return is_finite(score)

func _run() -> void:
	journey = _prepare()
	if room<1 or room>10:
		quit(2)
		return
	# Match an early build to the hall. A max motor can clean a whole
	# small patch before it is possible to inspect a single fold.
	journey.kit.levels.motor = 2 if room<5 else 4
	journey.hotel.settings.reduce_motion = Fixture.flag("calm")
	set_meta("journey_session",journey)
	if room==1:
		await _static_play()
		return
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var start := Time.get_ticks_msec()
	while not game.ready_to_save and Time.get_ticks_msec()-start<45000:
		await process_frame
	if not checks.check(game.ready_to_save and game.material_pull!=null,"connected room loaded"):
		checks.finish(self)
		return
	await _wait(0.25)
	_unpause()
	_key(KEY_TAB)
	game.set_physics_process(false)
	if not checks.check(_aim(),"target in sight from a walkable tile"):
		checks.finish(self)
		return
	var dt := 1.0/60.0
	for i in 18:
		game._physics_process(dt)
		await process_frame
	var gpu := DisplayServer.get_name()!="headless"
	if gpu and measuring:
		await _compare_packets()
	if gpu:
		await _shot("sight")
	var pull = game.material_pull
	var at: Vector3 = game.aim_indicator.position
	var kind: int = game.field.finish_at(at)
	checks.check(kind!=Finish.PLAIN and game.paper_hint.visible,"aiming presents a contextual cue")
	var floor_before: int = game.field.live_count
	var bag_before: int = game.tour.bin
	var got_release := false
	var gauge_seen := false
	var cues: Array[StringName] = []
	game.sound.cue_dispatched.connect(func(id: StringName) -> void:
		if String(id).begins_with("paper_"):
			cues.append(id))
	var linked := false
	var snap := 0
	_button(true)
	for i in 39:
		game._physics_process(dt)
		linked = linked or not pull.paths.is_empty()
		if pull.straining and game.paper_hint.visible and game.paper_hint._amount>0.0 and game.paper_hint._amount<1.0:
			gauge_seen = is_equal_approx(game.paper_hint._amount,pull.pressure())
		if pull.released and not got_release:
			got_release = true
			snap = i+4
		await process_frame
		if gpu and (i==5 or i==18 or (got_release and i==snap)):
			await _shot("pull%d"%i)
	_button(false)
	game._physics_process(dt)
	var total: int = floor_before-game.field.live_count
	checks.check(total>0 and game.tour.bin-bag_before==total,"held mouse delivers all confirmed pieces exactly once")
	checks.check(not pull.straining and pull.pressure()==0.0,"button release resets strain")
	if Finish.stuck(kind):
		checks.check(gauge_seen,"pressure gauge tracks the held sheet before release")
		checks.check(got_release,"sustained suction releases the sheet")
		checks.check(snap-4<=ceili(60.0*float(pull.HOLD[kind]))+1,"release matches the pressure cue")
	if game._calm_effects():
		checks.check(game.view._finish_clock==0.0 and game.field.finishes.loft_time==0.0,"calm mode freezes surface drift and airborne targets")
	if kind in [Finish.ARC,Finish.DRAFT]:
		checks.check(linked,"the test stroke connects a real neighbouring pile")
	checks.check(game.sound.CONTACTS[kind][0] in cues,"material contact plays the matching World sound")
	checks.check(cues.size()<=2,"one stroke cannot flood the voice pool")
	if kind==Finish.GOLD:
		checks.check(pull.gold>0.0,"gold is active after contact")
	print("PAPER PLAY room=%d tag=%d at=%s pieces=%d release_ms=%d cues=%s calm=%s" % [room,kind,at,total,roundi((snap-4)*dt*1000) if got_release else 0,cues,journey.hotel.settings.reduce_motion])
	for i in 36:
		game._physics_process(dt)
		await process_frame
	checks.check(not game.paper_response.visible and game.view.flying==0,"transient contacts and flights retire")
	if gpu:
		await _shot("after")
	await _finish_play()

func _compare_packets() -> void:
	# On one warm GPU, alternate the *same* occupied columns with their
	# original dyes and finished top layers. No load or rebuild in the sample.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport,true)
	var gpu: Array[float] = []
	var record := func() -> void: gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
	process_frame.connect(record)
	var f = game.field.finishes
	var saved: PackedByteArray = f.tags.duplicate()
	var count: int = game.view.count
	for label in ["plain1","treated1","plain2","treated2"]:
		if label.begins_with("plain"):
			f.tags.fill(0)
		else:
			f.tags = saved.duplicate()
		game.view._dirty.fill(1)
		game.view._refresh_chunks()
		checks.check(game.view.count==count,"same visible population for "+label)
		await _wait(0.40)
		gpu.clear()
		await _shot(label,true)
		gpu.sort()
		print("PAPER GPU room=%d material=%s frames=%d p50=%.3f p95=%.3f" % [room,label,gpu.size(),gpu[gpu.size()/2],gpu[floori(gpu.size()*0.95)]])
	process_frame.disconnect(record)
	RenderingServer.viewport_set_measure_render_time(viewport,false)

func _aim_static() -> bool:
	var book = game.ledger
	var floor_paper = book.fields[1]
	# The middle of the dance runway stays open even with the fan stopped.
	for z in [5.5,3.5,1.5,0.0,-2.0,-4.0]:
		book.position = Vector3(0,0,z)
		for turn in 24:
			book.yaw = TAU*turn/24.0
			for pitch in [-0.61,-0.76,-0.94]:
				book.pitch = pitch
				game.update_pose()
				var at: Vector2 = game.floor_aim()
				if not at.is_finite() or at.distance_to(floor_paper.REMOTE)<0.6:
					continue
				var eye: Vector3 = game.camera.global_position
				var ids: PackedInt32Array = floor_paper.exposed(at,book.radius()+game._sweep_bonus(),book._pickup_limit(),true,false,book.loose_exclusion(),eye)
				book.static_group.clear()
				book._cling(floor_paper,ids,eye)
				if book.static_group.size()>=4:
					book.static_group.clear()
					return true
	return false

func _static_play() -> void:
	journey.kit.levels.motor = 0
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var start := Time.get_ticks_msec()
	while not game.started and Time.get_ticks_msec()-start<20000:
		await process_frame
	if not checks.check(game.started and game.ledger.room==1 and game.paper.show_static,"After Hours loaded with its own paper"):
		checks.finish(self)
		return
	game.set_mode("play")
	game.set_physics_process(false)
	if not checks.check(_aim_static(),"a charged cluster is in sight from the runway"):
		checks.finish(self)
		return
	var cues: Array[StringName] = []
	game.sound.cue_dispatched.connect(func(id: StringName) -> void: cues.append(id))
	var dt := 1.0/60
	game._physics_process(dt)
	var gpu := DisplayServer.get_name()!="headless"
	if gpu:
		await _shot("sight")
	var floor_paper = game.ledger.fields[1]
	var left: int = floor_paper.left
	var bag: int = game.ledger.bag
	_button(true)
	game._physics_process(dt)
	_button(false)
	var total: int = left-floor_paper.left
	var charged: int = game.ledger.static_group.size()
	checks.check(total>=charged and charged>=2 and game.ledger.bag-bag==total,"a single click lifts a real group")
	checks.check(&"paper_cling" in cues and game.paper_hint.visible,"static receipt and sound")
	var flying := 0
	for fly in game.paper.flies:
		if fly.has("cluster"):
			flying += 1
	checks.check(flying==(0 if game._calm_effects() else charged),"only the linked pieces take the extra path, suppressed in calm mode")
	print("PAPER PLAY room=1 pieces=%d cluster=%d" % [total,charged])
	for i in 54:
		game._physics_process(dt)
		await process_frame
		if gpu and i in [4,12]:
			await _shot("pull%d"%i)
	checks.check(game.paper.flies.is_empty() and not game.paper_hint.visible,"all hotel effects retire")
	await _finish_play()

func _finish_play() -> void:
	for type in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for player in game.find_children("*",type,true,false):
			player.stop()
	Card.rest(self)
	game.queue_free()
	await process_frame
	if has_meta("journey_session"):
		remove_meta("journey_session")
	journey = null
	await Sounds.drain(self)
	checks.finish(self)
