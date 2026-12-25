extends "res://verify/focused/room_gallery.gd"
## Where the time of a frame goes. Options of room_gallery.gd, plus
##   --mode=work    walk and vacuum for 8 s, frames split by what they did
##   --mode=turn    turn on the spot, then stand at eight headings
##   --mode=parts   stand at the heaviest heading and hide one part at a time
##   --mode=lines   old and new distances for the paper's detail, back to back
##   --mode=paint   other versions of the paper's shader, back to back
##   --shots        also save the eight headings, to compare two versions
## Run with gpu_run.py --exclusive.
var mode := "work"
var shots := false
var rows: Array[PackedFloat64Array] = [] # frame, gpu, render cpu, process, physics, kind (0 picture only, 1 game step, 2 pull), script, draw
var recording := false
var pulse := 0
var ticks := 0
var drawn_from := 0
var drawn_to := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="): mode = a.trim_prefix("--mode=")
		elif a == "--shots": shots = true
	super()
	process_frame.connect(_sample)
	RenderingServer.frame_pre_draw.connect(func() -> void: drawn_from = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: drawn_to = Time.get_ticks_usec())


func _sample() -> void:
	if not recording or times.is_empty():
		return
	var view := root.get_viewport_rid()
	var now: int = game.field.pulse if room >= 2 and game.field else 0
	rows.append(PackedFloat64Array([times[-1], RenderingServer.viewport_get_measured_render_time_gpu(view),
		RenderingServer.viewport_get_measured_render_time_cpu(view)+RenderingServer.get_frame_setup_time_cpu(),
		Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,
		2.0 if now != pulse else float(Engine.get_physics_frames() != ticks),
		maxf(0.0, (drawn_from-last)/1000.0+times[-1]), (drawn_to-drawn_from)/1000.0]))
	if times[-1] > 30.0:
		print("SPEED room=%d   LONG %.0f ms kind=%d script=%.1f draw=%.1f pipelines=%s" % [room, times[-1], int(rows[-1][5]), rows[-1][6], rows[-1][7], _pipelines()])
	pulse = now
	ticks = Engine.get_physics_frames()
	if mode == "work" and room >= 2 and game.tour.bin > game.tour.capacity()/2:
		journey.kit.count = 0 # Never full. Nothing is saved in this short a run.


## Pipelines built so far: canvas, mesh, surface, draw, specialization.
func _pipelines() -> Array:
	var n := []
	for info in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n.append(RenderingServer.get_rendering_info(info))
	return n


func _at(column: int, part: float, only := -1.0) -> float:
	var s := PackedFloat64Array()
	for r in rows:
		if only < 0.0 or r[5] == only:
			s.append(r[column])
	s.sort()
	return s[mini(s.size()-1, int(s.size()*part))] if s.size() else 0.0


func _report(label: String) -> void:
	recording = false
	print("SPEED room=%d part=%s n=%d p50=%.2f p95=%.2f p99=%.2f max=%.1f gpu50=%.2f gpu95=%.2f rcpu50=%.2f rcpu95=%.2f draws=%d mtris=%.2f size=%s" % [room, label, rows.size(),
		_at(0,0.5), _at(0,0.95), _at(0,0.99), _at(0,1.0), _at(1,0.5), _at(1,0.95), _at(2,0.5), _at(2,0.95),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)/1e6, root.size])


func _record(seconds: float) -> void:
	rows.clear()
	recording = true
	await _wait(seconds)
	recording = false


func _press(down: bool) -> void:
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.position = root.size*0.5
	b.pressed = down
	Input.parse_input_event(b)
	var k := InputEventKey.new()
	k.keycode = KEY_W
	k.physical_keycode = KEY_W
	k.pressed = down
	Input.parse_input_event(k)
	Input.flush_buffered_events()


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://main.tscn" if room < 2 else "res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await _wait(3.0)
	_unpause()
	await _wait(0.4)
	call_deferred("_"+mode)


func _turn() -> void:
	# The first look round, then the same again.
	for lap in 2:
		rows.clear()
		recording = true
		for i in 60:
			_look(47, 0)
			await _wait(0.03)
		_report("turn%d" % (lap+1))
	for i in 8:
		_look(355, 0)
		await _wait(0.25)
		await _record(0.35)
		_report("head%d" % i)
		if shots:
			await _shot("head%d" % i)
	quit()


func _work() -> void:
	_look(0, 90)
	await _wait(0.3)
	rows.clear()
	recording = true
	_press(true)
	for i in 160:
		_look(9, 0)
		await _wait(0.05)
	_report("work")
	for kind in 3:
		print("SPEED room=%d   %s n=%d p50=%.2f p95=%.2f gpu50=%.2f gpu95=%.2f script=%.2f/%.2f draw=%.2f/%.2f" % [room, ["picture","step","pull"][kind],
			rows.filter(func(r): return r[5] == kind).size(), _at(0,0.5,kind), _at(0,0.95,kind), _at(1,0.5,kind), _at(1,0.95,kind),
			_at(6,0.5,kind), _at(6,0.95,kind), _at(7,0.5,kind), _at(7,0.95,kind)])
	if shots:
		await _shot("work")
	_press(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit()


## Hides one part at a time at the heaviest heading.
func _parts() -> void:
	var worst := 0
	var most := 0.0
	for i in 8:
		_look(355, 0)
		await _wait(0.15)
		await _record(0.2)
		if _at(1,0.5) > most:
			most = _at(1,0.5)
			worst = i
	for i in worst+1:
		_look(355, 0)
	await _wait(0.3)
	paused = true
	await _record(0.5)
	_report("all")
	var eye := root.get_camera_3d()
	var layers := eye.cull_mask
	eye.cull_mask = layers & ~(1 << 16)
	await _record(0.5)
	_report("no_paper")
	eye.cull_mask = 1 << 16
	await _record(0.5)
	_report("only_paper")
	eye.cull_mask = layers
	if room >= 2:
		var view = game.view
		for level in range(1, view._lod_mesh.size()):
			for g in view._group_batch.size():
				if view._group_count[g]:
					RenderingServer.multimesh_allocate_data(view._group_batch[g],0,RenderingServer.MULTIMESH_TRANSFORM_3D,false,true)
					view._group_capacity[g] = 0
					RenderingServer.multimesh_set_mesh(view._group_batch[g],view._lod_mesh[level].get_rid())
					view._upload_group(g)
			await _wait(0.1)
			await _record(0.4)
			_report("paper_all_level%d" % level)
	var lights: Array[Node] = root.find_children("*", "Light3D", true, false).filter(func(l): return l.visible)
	var shaded := lights.filter(func(l): return l.shadow_enabled)
	for l in shaded: l.shadow_enabled = false
	await _record(0.5)
	_report("no_shadows(%d of %d lights)" % [shaded.size(), lights.size()])
	for l in lights: l.visible = false
	await _record(0.5)
	_report("no_lights")
	for l in lights: l.visible = true
	for l in shaded: l.shadow_enabled = true
	var see: Array[Node] = root.find_children("*", "GeometryInstance3D", true, false).filter(func(g): return g.is_visible_in_tree() and g is GPUParticles3D)
	for g in see: g.visible = false
	await _record(0.5)
	_report("no_particles(%d)" % see.size())
	for g in see: g.visible = true
	var env := root.world_3d.environment
	for key in ["glow_enabled","ssao_enabled","ssil_enabled","ssr_enabled","sdfgi_enabled","fog_enabled","volumetric_fog_enabled"]:
		if env and env.get(key):
			env.set(key,false)
			await _record(0.5)
			_report("no_"+key)
			env.set(key,true)
	var was := root.msaa_3d
	root.msaa_3d = Viewport.MSAA_2X
	await _record(0.5)
	_report("msaa2")
	root.msaa_3d = Viewport.MSAA_DISABLED
	await _record(0.5)
	_report("msaa0")
	root.msaa_3d = was
	var canvas: Array[Node] = root.find_children("*", "CanvasLayer", true, false).filter(func(c): return c.visible)
	for c in canvas: c.visible = false
	await _record(0.5)
	_report("no_hud")
	for c in canvas: c.visible = true
	var insides: Array[Node] = root.find_children("*", "SubViewport", true, false)
	print("SPEED subviewports ", insides.map(func(v): return [str(v.get_path()).right(60), v.size, v.render_target_update_mode]))
	paused = false
	quit()


## The same eight headings with the lines before and after, three times over.
func _lines() -> void:
	paused = true
	var view = game.view
	var new_lines := [view._near_edge, view._mid_edge, view._far_edge, view._haze_edge]
	var trying := false
	var old_lines := [8.0, 11.0, INF, INF] if room != 7 else [6.24, 8.58, 10.0, 16.0]
	# --lines=near,mid,far,haze tries other lines against the shipped ones.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lines="):
			old_lines = new_lines
			new_lines = Array(a.get_slice("=",1).split_floats(","))
			trying = true
	var pivot := root.get_camera_3d()
	var turn := pivot.rotation.y
	var sum := {}
	var fine: ArrayMesh = view._packet_mesh(16)
	fine.surface_set_material(0, view.ground_material)
	var shipped: ArrayMesh = view._lod_mesh[0]
	for i in 8:
		pivot.rotation.y = turn+TAU*i/8.0
		for lap in 3:
			for kind in ["old","new"]:
				var to: Array = old_lines if kind == "old" else new_lines
				view._lod_mesh[0] = fine if kind == "old" and not trying else shipped
				view._near_edge = to[0]
				view._mid_edge = to[1]
				view._far_edge = to[2]
				view._haze_edge = to[3]
				view._group_lod.fill(9) # Every group picks its level anew.
				view._detail_eye = Vector2.INF
				view._update_detail(pivot.global_position)
				await _wait(0.12)
				await _record(0.22)
				sum.get_or_add([i,kind], []).append([_at(0,0.5), _at(1,0.5), _at(1,0.95),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)/1e6])
				if shots and lap == 0:
					await _shot("lines%d_%s" % [i,kind])
	for i in 8:
		var words := ""
		for kind in ["old","new"]:
			var mid := []
			for column in 4:
				var s: Array = sum[[i,kind]].map(func(r): return r[column])
				s.sort()
				mid.append(s[1])
			words += "  %s frame=%.2f gpu=%.2f gpu95=%.2f mtris=%.2f" % [kind, mid[0], mid[1], mid[2], mid[3]]
		print("SPEED room=%d lines head%d %s%s size=%s" % [room, i, "low" if low else "high", words, root.size])
	quit()


## What the paper's shader costs: the same heading with parts of it left out.
func _paint() -> void:
	paused = true
	var paint: ShaderMaterial = game.view.ground_material
	var shipped := paint.shader
	var code := shipped.code
	var body := code.find("void fragment() {")
	var kinds := {"shipped": shipped}
	for kind in ["near glint", "flat", "flat sampled", "small"]:
		var other := Shader.new()
		match kind:
			"near glint": other.code = code.replace("if (!quiet_light) {", "if (!quiet_light && dot(VERTEX,VERTEX) < 81.0) {")
			"flat": other.code = code.substr(0,body)+"void fragment() { ALBEDO = tint; }"
			"flat sampled": other.code = code.substr(0,body)+"void fragment() { ALBEDO = tint*texture(paper_atlas, paper_uv).rgb; }"
			_: other = shipped
		kinds[kind] = other
	var sum := {}
	for lap in 4:
		for kind in kinds:
			paint.shader = kinds[kind]
			root.scaling_3d_scale = 0.5 if kind == "small" else 1.0
			await _wait(0.4)
			await _record(0.3)
			if lap:
				sum.get_or_add(kind, []).append(_at(1,0.5))
	for kind in kinds:
		sum[kind].sort()
		print("SPEED room=%d paint %s gpu=%.2f of %s" % [room, kind, sum[kind][1], sum[kind]])
	quit()
