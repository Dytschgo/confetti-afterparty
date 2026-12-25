extends "res://verify/focused/room_gallery.gd"
## Pictures of what the player sees in the Aurora hall, at the moments that
## matter, with frame times. --part=arrive|one|two|finale|work|far|ab, --low, --calm, --hotel
##   python scripts/gpu_run.py --seconds 60 -- --resolution 3440x1440 \
##     --script res://verify/focused/aurora_scenes.gd -- --save-dir=<empty> --out=<dir> --part=arrive
var part := "arrive"

func _look_at(at: Vector3, yaw: float, pitch := -0.12) -> void:
	game.eye.position = Vector3(at.x,at.y+game.field.footing(Vector2(at.x,at.z)),at.z)
	game.eye.rotation = Vector3(pitch,yaw,0)

## Sweep the floor down to what is left at a step, without walking.
func _leave(pieces: int) -> void:
	var field = game.field
	var n: int = field.floor_left()-pieces
	# From the far side, so that what is left lies round the player.
	var at := 0
	while n > 0:
		var got: int = field.gather(Vector3(0,1.6,8) if at%2 else Vector3(20,1.6,-20),mini(n,4000000))
		n -= got
		at += 1
		game.tour.removed += got
		game.view.apply_pull(false,false,true)
	game.tour.bin = 0
	if game.journey:
		game.journey.kit.count = 0
	game.aurora_show.collect(game.tour.removed,Vector3(0,0,0))

func _report(title: String) -> void:
	var s := times.duplicate()
	s.sort()
	print("SCENE %s p50 %.2f p95 %.2f max %.1f goal %s" % [title,s[s.size()/2],s[int(s.size()*0.95)],s[-1],game.link.goal()])
	await _shot(title)
	times.clear()

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.trim_prefix("--part=")
	room = 7
	journey = _prepare()
	journey.previous = 10
	if "--calm" in OS.get_cmdline_user_args():
		journey.hotel.settings["reduce_motion"] = true
	set_meta("journey_session",journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.5)
	_unpause()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(0.3)
	print("SCENE eye %s yaw %.2f floor %.1fM" % [game.eye.position,game.eye.rotation.y,game.field.floor_left()/1e6])
	match part:
		"arrive":
			await _shot("arrive_door",true)
			await _wait(4.0)
			await _shot("arrive_later",true)
			_look_at(Vector3(0,1.64,8),0.0)
			await _wait(0.2)
			await _shot("arrive_middle",true)
			_look_at(Vector3(0,1.64,3),PI)
			await _wait(0.2)
			await _shot("arrive_back",true)
			_look_at(Vector3(12,1.64,-2),1.2)
			await _wait(0.4)
			await _shot("arrive_west",true)
			_look_at(Vector3(2,1.64,-22),-1.9)
			await _wait(0.4)
			await _shot("arrive_north",true)
		"far":
			# The same moment with every scrap, and with the far packets as shipped.
			var spots := [["door",Vector3(-8.76,1.64,9.3),0.0],["east",Vector3(2,1.64,0),-1.15],["west",Vector3(6,1.64,-3),1.3],["north",Vector3(-4,1.64,-20),2.6]]
			var shipped := [game.view._lod_mesh[3].surface_get_arrays(0),game.view._lod_mesh[4].surface_get_arrays(0)]
			var whole: Array = game.view._lod_mesh[2].surface_get_arrays(0)
			game.field.gather(Vector3(2,1.6,0),2500000)
			game.view.apply_pull(false,false,true)
			game.set_physics_process(false)
			for spot: Array in spots:
				_look_at(spot[1],spot[2])
				await _wait(1.2)
				for kind in ["whole","shipped"]:
					for i in 2:
						var mesh: ArrayMesh = game.view._lod_mesh[3+i]
						mesh.clear_surfaces()
						mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,whole if kind=="whole" else shipped[i])
						mesh.surface_set_material(0,game.view.ground_material)
					await _wait(0.2)
					await _shot("far_%s_%s" % [spot[0],kind])
		"ab":
			# Where the paper's time goes: detail lines drawn in, compared in
			# one run, turn about.
			var vp := root.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(vp,true)
			var v = game.view
			var meshes := []
			for mesh: ArrayMesh in v._lod_mesh:
				meshes.append(mesh.surface_get_arrays(0))
			# The mesh each detail level draws.
			var kinds := {"as before":[0,1,2,2,2],"two triangles":[0,1,2,3,3],"shipped":[0,1,2,3,4],"no paper":[0,1,2,3,4]}
			var sums := {}
			var mask: int = game.eye.cull_mask
			for spot: Array in [[Vector3(1.16,1.64,6.66),0.0],[Vector3(-8.76,1.64,9.3),0.0],[Vector3(-8.76,1.64,9.3),-0.6]]:
				_look_at(spot[0],spot[1])
				await _wait(0.6)
				for again in 3:
					for kind: String in kinds:
						for level in [3,4]:
							v._lod_mesh[level].clear_surfaces()
							v._lod_mesh[level].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,meshes[kinds[kind][level]])
							v._lod_mesh[level].surface_set_material(0,v.ground_material)
						game.eye.cull_mask = mask & ~(1<<16) if kind == "no paper" else mask
						await _wait(0.25)
						var gpu := []
						for i in 60:
							_unpause()
							await process_frame
							gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
						gpu.sort()
						if not sums.has(kind): sums[kind] = []
						sums[kind].append(gpu[30])
				for kind: String in kinds:
					print("SCENE %s gpu %s" % [kind,sums[kind].map(func(x): return snappedf(x,0.01))])
				sums.clear()
			game.eye.cull_mask = mask
		"work":
			# Turning and vacuuming forward, four times each, kept unpaused.
			var vp := root.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(vp,true)
			for pass_no in 4:
				for walk_on in [false,true]:
					_look_at([Vector3(1.16,1.64,6.66),Vector3(-8.76,1.64,9.3)][pass_no%2],0.0)
					_unpause()
					await _wait(0.3)
					for code in [KEY_W,-1]:
						var e: InputEvent = InputEventKey.new() if code == KEY_W else InputEventMouseButton.new()
						if code == KEY_W:
							e.keycode = KEY_W
							e.physical_keycode = KEY_W
						else:
							e.button_index = MOUSE_BUTTON_LEFT
						if e is InputEventMouseButton: e.position = root.size*0.5
						e.pressed = walk_on
						Input.parse_input_event(e)
					Input.flush_buffered_events()
					times.clear()
					var gpu := []
					var cpu := []
					var until := Time.get_ticks_msec()+3000
					while Time.get_ticks_msec() < until:
						if not walk_on:
							game.eye.rotation.y += 0.02
						_unpause()
						await process_frame
						gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
						cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
					var s := times.duplicate()
					for a in [s,gpu,cpu]: a.sort()
					var hi := int(s.size()*0.95)
					print("SCENE %s p50 %.2f p95 %.2f max %.1f gpu %.2f/%.2f cpu %.2f/%.2f prims %.1fM swept %d" % ["work" if walk_on else "turn",s[s.size()/2],s[hi],s[-1],gpu[s.size()/2],gpu[hi],cpu[s.size()/2],cpu[hi],
						RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)/1e6,game.tour.removed])
		"one","two":
			var wave := 0 if part=="one" else 1
			if wave:
				game.field.release_wave()
				game.field.land(2.0)
			_leave(int(game.field.total*game.field.recipe.trigger(wave))-1000)
			var show = game.deliveries.show_node
			_look_at(Vector3(4,1.64,5),0.75 if wave==0 else -0.9,0.02)
			times.clear()
			var shot := 0
			if wave == 0:
				for i in 9:
					for k in 27:
						_unpause()
						await _wait(0.1)
						if i > 1 and show._wave == 0:
							# Walk along behind the hem, looking the way it goes.
							var at: Vector2 = show.Recipe.ACROSS*(show._at-4.0)+show.Recipe.ACROSS.orthogonal()*2.0
							_look_at(Vector3(at.x,1.64,at.y),-1.5,-0.02)
					await _report("wave0_%02d" % i)
			else:
				for i in 3:
					var spot: Vector2 = show.Recipe.COLUMNS[i]
					var from: Vector2 = [Vector2(6,4),Vector2(-9,8.0),Vector2(-7.5,-3)][i]
					var way := spot-from
					for part_no in 4:
						for k in [24,9,16,20][part_no]:
							if part_no == 0:
								_look_at(Vector3(from.x,1.64,from.y),atan2(-way.x,-way.y),0.08)
							elif part_no == 1 and k == 0:
								_look_at(Vector3(spot.x,1.64,spot.y),atan2(way.x,way.y),-0.05)
							_unpause()
							await _wait(0.1)
						await _report("wave1_%d%d" % [i,part_no])
		"finale":
			game.field.land_all()
			# --hotel: the worst place, close to the hotel and facing its wall.
			if "--hotel" in OS.get_cmdline_user_args():
				_look_at(Vector3(-13,1.64,-9),0.75,-0.1)
			else:
				var where := {"near":Vector3(-3.5,1.64,-4),"mid":Vector3(-5,1.64,6),"far":Vector3(27,1.64,-8),"behind":Vector3(4,1.64,-26)}
				var from: Vector3 = where.mid
				for name in where:
					if "--"+name in OS.get_cmdline_user_args(): from = where[name]
				_look_at(from,atan2(from.x,from.z+12.0),-0.05)
			_leave(200000)
			var down := InputEventMouseButton.new()
			down.button_index = MOUSE_BUTTON_LEFT
			down.pressed = true
			Input.parse_input_event(down)
			times.clear()
			for i in 12:
				for k in 26:
					_unpause()
					await _wait(0.1)
				await _report("finale_%02d" % i)
			_look_at(Vector3(14,1.64,1.5),0.75,-0.30)
			for k in 6:
				_unpause()
				await _wait(0.1)
			await _shot("way")
			down.pressed = false
			Input.parse_input_event(down)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit()
