extends "res://verify/focused/room_gallery.gd"
## Pictures of the Tidal Observatory's own events with the real renderer.
##   python scripts/gpu_run.py --seconds 60 -- --resolution 1600x900
##     --script res://verify/focused/tidal_shots.gd -- --save-dir=<empty dir>
##     --out=<dir> [--low] [--calm] [--set=engulf|tide|east|spring|ebb|edges|turning|jobs|cross|choice|rocks|sign|site|timing] [--tide=1..4] [--dry] [--measure]
var group := "tide"
var calm := false
const Front = preload("res://game/scale/deliveries/tidal_recipe.gd")

func _run() -> void:
	room = 9
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--set="): group = a.trim_prefix("--set=")
		elif a == "--calm": calm = true
	journey = _prepare()
	journey.hotel.settings["reduce_motion"] = calm
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.5)
	_unpause()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(0.5)
	call("_"+group)

func _at(x: float, z: float, to: Vector3) -> void:
	game.eye.position = Vector3(x,1.64+game.field.footing(Vector2(x,z)),z)
	game.eye.basis = Basis.looking_at(to-game.eye.position)

## Take paper off the floor the way play does, until this share is left on it.
func _clean(share: float) -> void:
	while game.field.floor_left() > game.field.total*share:
		game.field.gather(Vector3(0,1.6,0),200000)
	game.tour.removed = game.tour.total()-game.field.live_count
	game.view._dirty.fill(1)
	if game.view._contact_texture:
		game.view._rebuild_contact()
	game.view._refresh_chunks()

## Sample one stationary visitor just before, inside and beyond the roller.
## Step the real director, including the paper that raises the player's footing.
func _engulf() -> void:
	game.set_physics_process(false)
	var wave := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tide="):
			wave = clampi(int(arg.trim_prefix("--tide="))-1,0,3)
	for i in wave:
		game.field.release_wave()
		game.field.land(2.0)
	_clean(Front.TRIGGERS[wave]-0.001)
	game.deliveries.start()
	var show_node = game.deliveries.show_node
	show_node.set_process(false)
	var place := Vector2(0.0,6.0)
	var reach := Front.reach(wave,place)
	_at(place.x,place.y,Vector3(9.0 if wave%2 else -9.0,1.8,4.0))
	# Isolate the actual immersion pass on transparent black so that the
	# shader, including its floor mask and the camera's height, is tested.
	var probe := SubViewport.new()
	probe.size = Vector2i(16,16)
	probe.own_world_3d = true
	probe.transparent_bg = true
	probe.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(probe)
	var camera := Camera3D.new()
	probe.add_child(camera)
	if show_node._wash:
		var wash := show_node._wash.duplicate() as MeshInstance3D
		probe.add_child(wash)
		wash.show()
	var passed: bool = (show_node._wash == null) == calm
	for stop: Array in [["approach",-5.0],["face",-1.3],["inside",0.95],["clear",4.5]]:
		while game.deliveries.active() and show_node.head < reach+stop[1]:
			game.deliveries.tick(1.0/60.0)
			game._follow_surface(place,1.0/60.0)
		camera.transform = game.eye.transform
		game._update_hud()
		await process_frame
		await _shot("engulf_"+stop[0])
		var alpha := probe.get_texture().get_image().get_pixel(8,8).a
		print("ENGULF ",stop[0]," t=",game.deliveries.clock," head=",show_node.head," eye=",game.eye.position," immersion alpha=",alpha)
		passed = passed and (alpha > 0.25 if stop[0] == "inside" and not calm else alpha < 0.01)
	probe.free()
	quit(0 if passed else 1)

func _tide() -> void:
	_clean(0.125)
	game.deliveries.start()
	await _pass("west",1.0)

func _east() -> void:
	game.field.release_wave()
	game.field.land(2.0)
	_clean(0.095)
	game.deliveries.start()
	await _pass("east",-1.0)

## Skip ahead to a second before this moment of the tide, then let it run.
func _until(clock: float) -> void:
	while game.deliveries.active() and game.deliveries.clock <= 0.0:
		await process_frame
	game.deliveries.clock = maxf(game.deliveries.clock,clock-1.0)
	while game.deliveries.active() and game.deliveries.clock < clock:
		await process_frame

func _pass(label: String, way: float) -> void:
	_at(4.0*way,6.0,Vector3(-12*way,1.0,-1))
	await _wait(0.9)
	await _shot(label+"_0notice")
	await _wait(2.1)
	await _shot(label+"_0warning")
	for stop: Array in [[0.10,Vector2(2.5,6.5),Vector3(-10,0.6,1)],[0.28,Vector2(2,6.5),Vector3(-7,0.4,0)],
			[0.40,Vector2(-1.5,6.2),Vector3(-3.2,0.2,2)],[0.55,Vector2(-3,8.2),Vector3(4,0.4,2)],[0.78,Vector2(-9.0,5),Vector3(4,0.5,1)],
			[0.97,Vector2(6.5,7.5),Vector3(-5,0,-2)]]:
		await _until(stop[0]*game.deliveries.show_node.seconds(0 if way > 0.0 else 1))
		_unpause()
		_at(stop[1].x*way,stop[1].y,Vector3(stop[2].x*way,stop[2].y,stop[2].z))
		await _wait(0.1)
		await _shot("%s_%02d" % [label,int(stop[0]*100)],measuring)
	await _wait(4.0)
	await _shot(label+"_after")
	quit()

## A free camera, so the outside of the hull can be judged too.
func _free(label: String, eye: Vector3, to: Vector3, fov := 70.0) -> void:
	var camera := Camera3D.new()
	game.room.add_child(camera)
	camera.fov = fov
	camera.near = 0.05
	camera.far = 400.0
	camera.position = eye
	camera.look_at(to)
	camera.make_current()
	await process_frame
	await process_frame
	await _shot(label)
	game.eye.make_current()
	camera.free()

func _site() -> void:
	for layer in game.find_children("*","CanvasLayer",true,false):
		(layer as CanvasLayer).hide()
	await _free("site_above",Vector3(-9.5,16,-15),Vector3(-9.5,0,-15.2))
	await _free("site_out",Vector3(-7.0,1.7,-9.4),Vector3(-10,0.5,-18))
	await _free("site_side",Vector3(-1.5,2.5,-14),Vector3(-9.8,0,-17))
	quit()

func _quiet(on: bool) -> void:
	for layer in game.find_children("*","CanvasLayer",true,false):
		(layer as CanvasLayer).visible = not on

func _local(x: float, y: float, z: float) -> Vector3:
	return game.tidal_crossing.to_global(Vector3(x,y,z))

func _cross() -> void:
	var sea = game.tidal_crossing
	await _wait(0.2)
	_at(_local(0,0,3.4).x,_local(0,0,3.4).z,_local(0,1.2,0))
	await _shot("cross_0shut")
	game.field.release_wave()
	game.field.land(2.0)
	_clean(0.13)
	_at(_local(0,0,3.6).x,_local(0,0,3.6).z,_local(0,1.4,0))
	await _wait(2.0)
	_unpause()
	await _shot("cross_1open")
	for stop: Array in [["2walk",0.0,-1.2,Vector3(0,0.8,-7)],["3mouth",0.0,-4.4,Vector3(0,0.3,-7)],["4dome",1.2,-6.6,Vector3(-6,4,-9)],["5back",0.0,-8.4,Vector3(0,1.0,0)]]:
		var p: Vector3 = _local(stop[1],0,stop[2])
		game.eye.position = Vector3(p.x,1.64+sea.deck(Vector2(p.x,p.z)),p.z)
		game.eye.basis = Basis.looking_at(sea.to_global(stop[3])-game.eye.position)
		await _wait(0.25)
		await _shot("cross_"+stop[0],true)
	for turn: Array in [["5east",Vector3(9,0.6,-6.5),0.8],["5west",Vector3(-9,0.6,-6.0),-0.8]]:
		var p: Vector3 = _local(turn[2],0,-8.0)
		game.eye.position = Vector3(p.x,1.04,p.z)
		game.eye.basis = Basis.looking_at(sea.to_global(turn[1])-game.eye.position)
		await _wait(0.2)
		await _shot("cross_"+turn[0])
	game.eye.basis = Basis.looking_at(_local(0,0.2,-6.9)-game.eye.position)
	await _wait(0.2)
	_key(KEY_E)
	await _wait(1.1)
	await _shot("cross_6lid")
	await _wait(1.6)
	await _shot("cross_7prize")
	_quiet(true)
	await _free("cross_8side",_local(6.5,2.0,-4.5),_local(0,0.0,-4.5))
	await _free("cross_9far",_local(-4.0,1.6,-13.0),_local(0,0.2,-5.0))
	await _free("cross_9top",_local(0,11,-3.6),_local(0.01,0,-3.7),60.0)
	await _free("cross_9gate",_local(1.6,1.9,2.0),_local(0,1.4,0),75.0)
	quit()

func _sign() -> void:
	var door: Vector3 = game.doors.arrival(6)
	game.eye.position = Vector3(door.x,1.64+game.field.footing(Vector2(door.x,door.z)),door.z)
	game.eye.rotation = Vector3(0.105,game.doors.arrival_yaw(6),0)
	await _wait(0.2)
	await _shot("sign_0orbital")
	_quiet(true)
	await _free("sign_0pendant",Vector3(-7.6,2.6,6.4),Vector3(-11,4.2,3.6),65.0)
	_quiet(false)
	_at(0,8,Vector3(0,2.4,-10))
	await _wait(0.2)
	await _shot("sign_1centre")
	_quiet(true)
	await _free("sign_2left",Vector3(-2.6,4.2,3.4),Vector3(0,4.6,1.1),45.0)
	await _free("sign_3right",Vector3(1.9,5.4,2.2),Vector3(0,4.5,0.9),55.0)
	await _free("sign_4under",Vector3(0.6,2.6,2.7),Vector3(0,4.6,0.8),55.0)
	quit()

## Every frame of one whole tide while the view turns, and of a walk to the clam.
func _timing() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tide="):
			for wave in int(a.trim_prefix("--tide="))-1:
				game.field.release_wave()
				game.field.land(2.0)
	_clean(0.045 if game.field.released else 0.125)
	# Without the water, what is left is the paper that lands.
	var dry := "--dry" in OS.get_cmdline_user_args()
	for part: Array in [["before",5.0],["tide",40.0]]:
		if part[0] == "tide":
			game.deliveries.start()
			if "--no-jobs" in OS.get_cmdline_user_args():
				game.deliveries.show_node.errand.clear()
				game.deliveries.show_node.errand.total = 0
		var from := Time.get_ticks_msec()
		await process_frame
		times.clear()
		while Time.get_ticks_msec()-from < part[1]*1000.0:
			var s := (Time.get_ticks_msec()-from)/1000.0
			_unpause()
			if part[0] == "walk":
				var p := _local(0.0,0,lerpf(2.0,-5.2,s/6.0))
				game.eye.position = Vector3(p.x,1.64+game.tidal_crossing.deck(Vector2(p.x,p.z)),p.z)
				game.eye.basis = Basis.looking_at(_local(sin(s)*3.0,1.0,-9.0)-game.eye.position)
			else:
				_at(sin(s*0.3)*2.5,6.4,Vector3(sin(s*0.35)*12.0,1.0,-cos(s*0.35)*8.0))
			if dry and game.deliveries.active():
				game.deliveries.show_node._water.hide()
				game.deliveries.show_node._paper.hide()
			await process_frame
		var sorted := times.duplicate()
		sorted.sort()
		print("TIMING %s frames=%d p50=%.2f p95=%.2f p99=%.2f max=%.1f" % [part[0],sorted.size(),sorted[sorted.size()/2],sorted[int(sorted.size()*0.95)],sorted[int(sorted.size()*0.99)],sorted[-1]])
	quit()

## The third and the fourth tide, and what the floor looks like after each.
func _spring() -> void:
	for wave in 2:
		game.field.release_wave()
		game.field.land(2.0)
	_clean(0.055)
	game.deliveries.start()
	await _follow("spring",game.deliveries.show_node.seconds(2),[[0.05,Vector2(0,8.6),Vector3(-6,0.8,0)],[0.30,Vector2(-4,8.0),Vector3(-8,0.4,1)],[0.55,Vector2(0,8.6),Vector3(-1,0.4,1)],[0.74,Vector2(3.4,7.2),Vector3(0,0.7,0)]])

func _ebb() -> void:
	for wave in 3:
		game.field.release_wave()
		game.field.land(2.0)
	_clean(0.045)
	game.deliveries.start()
	await _follow("ebb",game.deliveries.show_node.seconds(3),[[0.06,Vector2(2.5,-6.5),Vector3(0.6,0.4,-7)],[0.16,Vector2(9.5,5),Vector3(6,0.4,-4)],[0.33,Vector2(7,8),Vector3(7,0.4,0.5)],[0.50,Vector2(3,8.6),Vector3(-1,0.5,3)],[0.70,Vector2(-8.5,7),Vector3(-6,0.4,-2)],[0.90,Vector2(-2,-8.6),Vector3(-3,0.4,-5)]])

func _follow(label: String, length: float, stops: Array) -> void:
	for stop: Array in stops:
		await _until(stop[0]*length)
		_unpause()
		_at(stop[1].x,stop[1].y,stop[2])
		await _wait(0.1)
		await _shot("%s_%02d" % [label,int(stop[0]*100)])
		_quiet(true)
		await _free("%s_%02dtop" % [label,int(stop[0]*100)],Vector3(0,7.6,10.4),Vector3(0,0,-1.5),88.0)
		_quiet(false)
	await _until(length-0.5)
	while game.deliveries.active():
		await process_frame
	await _wait(3.0)
	_quiet(true)
	await _free(label+"_after",Vector3(0,7.6,10.4),Vector3(0,0,-1.5),88.0)
	quit()

## The job of each tide, close by and from a visitor's distance.
func _jobs() -> void:
	var only := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tide="): only = int(a.trim_prefix("--tide="))
	while game.field.released < only-1:
		game.field.release_wave()
		game.field.land(2.0)
	_clean(0.05)
	game.deliveries.start()
	var job = game.deliveries.show_node.errand
	var stops: Array = {2:[[-1.0,Vector2(4,5),Vector3(12,0.6,3)],[9.0,Vector2(4,6.2),Vector3(9,0.5,6)],[22.0,Vector2(-5,6.4),Vector3(2,0.4,6)]],
		3:[[-2.0,Vector2(0,8.3),Vector3(0,0.6,0)],[3.0,Vector2(-5.5,6.5),Vector3(-8.6,0.1,4.8)],[17.0,Vector2(0.2,7.6),Vector3(0,0.2,3)]],
		4:[[-2.0,Vector2(3.0,-4.6),Vector3(3.4,0.0,-1)],[12.0,Vector2(3.6,1.5),Vector3(0.5,0,2.8)],[26.0,Vector2(6.2,5.2),Vector3(0,0.2,1)]]}[only]
	for stop: Array in stops:
		if stop[0] < 0.0:
			while game.deliveries.clock < stop[0]:
				_unpause()
				await process_frame
		else:
			await _until(stop[0]*game.deliveries.show_node.seconds(only-1)/game.deliveries.show_node.CALM_SECONDS[only-1])
		_unpause()
		_at(stop[1].x,stop[1].y,stop[2])
		await _wait(0.15)
		await _shot("jobs%d_%02d" % [only,int(stop[0]+5)])
	# From three sides, very near.
	_quiet(true)
	var at: Vector3 = job.items[-1].node.position if only < 4 else Vector3(job._path[-6].x,0,job._path[-6].y)
	for i in 3:
		var side := Vector3(sin(i*2.1+0.4),0.75,cos(i*2.1+0.4))*1.1
		await _free("jobs%d_near%d" % [only,i],at+side,at+Vector3.UP*0.1,55.0)
	_quiet(false)
	# Hold the vacuum on the next one, then on one more.
	if only < 4:
		_mouse(true)
		for turn in 2:
			var next = job.items[turn]
			while next.state == 0 and game.deliveries.active():
				at = next.node.position
				_at(at.x+0.4,at.z+2.2,at)
				await process_frame
		await _wait(0.12)
		await _shot("jobs%d_taken" % only)
		_mouse(false)
		_at(0,8.6,Vector3(0,0.6,2))
		await _wait(0.4)
		await _shot("jobs%d_then" % only)
	while job.open:
		_unpause()
		game.deliveries.clock += 0.2
		await process_frame
	await _wait(0.4)
	await _shot("jobs%d_paid" % only)
	quit()

func _mouse(on: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = on
	Input.parse_input_event(press)

func _choice() -> void:
	var sea = game.tidal_crossing
	game.field.release_wave()
	game.field.land(2.0)
	_clean(0.10)
	await _wait(1.8)
	var p := _local(0,0,-5.4)
	game.eye.position = Vector3(p.x,1.04,p.z)
	game.eye.basis = Basis.looking_at(_local(0,0.35,-7.1)-game.eye.position)
	await _wait(0.3)
	await _shot("choice_0shut")
	_key(KEY_E)
	await _wait(1.25)
	await _shot("choice_1open")
	await _wait(1.6)
	await _shot("choice_2card")
	_key(KEY_DOWN)
	await _wait(0.2)
	await _shot("choice_3second")
	_key(KEY_ENTER)
	await _wait(0.6)
	await _shot("choice_4taken")
	quit()

## What a visitor sees all round from the dome and the walk, without the HUD.
func _rocks() -> void:
	game.field.release_wave()
	game.field.land(2.0)
	_quiet(true)
	for i in 8:
		var a := TAU*i/8.0
		await _free("rocks_%d" % i,_local(sin(a)*1.2,1.05,-6.9-cos(a)*1.2),_local(sin(a)*9.0,0.0,-6.9-cos(a)*9.0),78.0)
	await _free("rocks_w1",_local(0.3,1.2,-2.4),_local(8,-0.6,-4.5),78.0)
	await _free("rocks_w2",_local(-0.3,1.2,-2.4),_local(-8,-0.6,-4.5),78.0)
	quit()

## The waterline along walls, tank, wells and doors while the crest passes.
func _edges() -> void:
	_clean(0.10)
	game.deliveries.start()
	while game.deliveries.clock <= 0.0:
		await process_frame
	_quiet(true)
	for row: Array in [["sill",-12.2,Vector3(-10.2,1.3,3.2),Vector3(-12.9,0.2,1.2)],
			["curio",-11.6,Vector3(-9.6,1.5,8.2),Vector3(-12.0,0.2,7.0)],
			["gate",-9.0,Vector3(-7.4,1.4,-7.2),Vector3(-9.2,0.3,-9.2)],
			["southwest",-9.4,Vector3(-7.6,1.4,7.4),Vector3(-10.4,0.2,9.2)],
			["well_west",-6.6,Vector3(-4.6,1.5,4.4),Vector3(-6.4,0.2,1.8)],
			["door_south",-3.3,Vector3(-3.3,1.4,8.0),Vector3(-3.4,0.3,10.8)],
			["tank_left",-1.9,Vector3(-3.9,1.2,1.2),Vector3(-1.5,0.2,-0.9)],
			["door_north",0.0,Vector3(0.4,1.4,-7.4),Vector3(0.0,0.3,-10.1)],
			["tank_front",0.0,Vector3(1.4,1.2,3.4),Vector3(0.0,0.2,0.4)],
			["tank_back",0.6,Vector3(0.6,1.4,-5.6),Vector3(0.0,0.2,-3.0)],
			["tank_right",1.9,Vector3(3.9,1.2,1.0),Vector3(1.5,0.2,-1.0)],
			["door_home",3.4,Vector3(3.3,1.4,8.0),Vector3(3.4,0.3,10.8)],
			["well_east",5.6,Vector3(3.6,1.5,4.6),Vector3(5.6,0.2,2.2)],
			["northeast",9.0,Vector3(7.2,1.4,-6.6),Vector3(9.6,0.2,-8.2)],
			["sill_east",12.2,Vector3(10.4,1.3,-2.2),Vector3(12.9,0.2,-3.6)]]:
		game.deliveries.clock = maxf(game.deliveries.clock,(row[1]+13.75)/Front.RUN[0]*game.deliveries.show_node.seconds(0))
		await _wait(0.05)
		await _free("edges_"+row[0],_over(row[2]),row[3],72.0)
	quit()

## The same spot, lifted above whatever paper lies there.
func _over(eye: Vector3) -> Vector3:
	return eye+Vector3.UP*game.field.footing(Vector2(eye.x,eye.z))

## The last tide where it runs along the tank, the wells and the doors.
func _turning() -> void:
	for wave in 3:
		game.field.release_wave()
		game.field.land(2.0)
	_clean(0.045)
	game.deliveries.start()
	while game.deliveries.clock <= 0.0:
		await process_frame
	_quiet(true)
	for row: Array in [["rise",0.05,Vector3(-0.6,1.5,-5.4),Vector3(0.7,0.2,-8.6)],
			["tank_right",0.24,Vector3(4.2,1.2,-3.6),Vector3(1.6,0.2,-1.6)],
			["well_east",0.30,Vector3(3.6,1.5,4.6),Vector3(5.6,0.2,2.2)],
			["tank_front",0.48,Vector3(2.6,1.3,3.0),Vector3(0.2,0.2,0.6)],
			["doors_south",0.50,Vector3(2.4,1.5,7.0),Vector3(-0.6,0.3,10.4)],
			["tank_left",0.71,Vector3(-3.9,1.2,1.2),Vector3(-1.5,0.2,-0.9)],
			["gate",0.84,Vector3(-7.4,1.4,-7.2),Vector3(-9.2,0.3,-9.2)],
			["sink",0.93,Vector3(1.0,1.5,-5.0),Vector3(-0.8,0.2,-8.4)]]:
		game.deliveries.clock = maxf(game.deliveries.clock,row[1]*game.deliveries.show_node.seconds(3))
		await _wait(0.05)
		await _free("turning_"+row[0],_over(row[2]),row[3],72.0)
	quit()
