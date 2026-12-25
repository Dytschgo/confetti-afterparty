extends Node
## External benchmark autoload on an isolated copy of the Windows export.
const Game = preload("res://game/scale/grand_tour.gd")
var out: String
var images: bool
var game: Game

func _ready() -> void:
	if AudioServer.get_driver_name() != "Dummy" or not OS.has_feature("template") or not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS):
		get_tree().quit(2)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH,true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	run.call_deferred()

func record(id: String) -> void:
	if images:
		get_viewport().get_texture().get_image().save_jpg(out+"/"+id+".jpg",0.96)

func run() -> void:
	out = OS.get_cmdline_user_args()[0]
	images = out.get_file().contains("shots")
	get_tree().set_meta("tour_settings", {"low_graphics":out.get_file().contains("low")})
	game = Game.new()
	# Preserve a named legacy comparison on demand. Default measures the live layout.
	game.tower_layout = not OS.get_cmdline_user_args().has("--legacy-relief")
	game.automated = true
	game.origin_path = out+"/isolated"
	get_tree().root.add_child(game)
	game.set_physics_process(false)
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp,true)
	var rows := []
	for stage in 9:
		game.tour = game.Tour.new()
		game.tour.stage = stage
		if stage >= 5:
			game.tour.rank = 5
			game.tour.skills = [2,1,2]
			game.tour.motor = 4
			game.tour.medals = 255
			game.tour.elite = [3,3,2]
		else:
			game.tour.rank = stage
			game.tour.skills = [mini(stage,2),mini(maxi(stage-2,0),2),0]
		game._load_stage()
		if not game.ready_to_save:
			get_tree().quit(3)
			return
		# Stage a claimed key so walking the trace cannot open a modal.
		game.field.lost_key = true
		game.lost_key.display()
		var start := game.field.live_count
		var occupied := 0
		var tall := 0
		var peak := 0.0
		for n in game.field.remaining:
			occupied += int(n>0)
			tall += int(n*game.field.rise > 1.64)
			peak = maxf(peak,n*game.field.rise)
		var eye := game.eye
		eye.position.y = 1.64 + game.field.footing(Vector2(eye.position.x,eye.position.z))
		eye.rotation = Vector3(-0.12,0,0)
		for frame in 36:
			await RenderingServer.frame_post_draw
		record(str(stage)+"-entry")
		if images:
			var door_pos := Vector2(game.gate.position.x,-5.6)
			eye.position = Vector3(door_pos.x,1.64+game.field.footing(door_pos),door_pos.y)
			eye.look_at(Vector3(game.gate.position.x,2.12,-10))
			for frame in 5:
				await RenderingServer.frame_post_draw
			record(str(stage)+"-door")
		var frames := []
		var gpu := []
		var pulses := []
		var flying := 0
		var last := Time.get_ticks_usec()
		for i in 300:
			var active := i<258
			var sec := minf(4.3,i/60.0)
			var pos := Vector2(sin(sec*1.2)*4.6,5.4-sec*1.8)
			eye.position = Vector3(pos.x,1.64+game.field.footing(pos),pos.y)
			eye.rotation = Vector3(-1.04,0.12*cos(sec),0)
			game.tap_button = MOUSE_BUTTON_RIGHT if active and stage>=5 else MOUSE_BUTTON_LEFT if active else 0
			game.automated = false
			game._physics_process(1.0/60)
			game.automated = true
			if i%6==0 and active:
				pulses.append((Time.get_ticks_usec()-last)*0.001)
			flying = maxi(flying,game.view.flying)
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			frames.append((now-last)*0.001)
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			if images and (i in [0,30,110,257,299] or (stage in [0,8] and i in [3,6,10,14,17,21,24,27,260,267,273,280])):
				record("%d-%03d"%[stage,i])
			last = now
		if game.view.flying or game.field.live_count + game.tour.removed != start or game.tour.removed<=0 or not game.playing:
			printerr("Invalid sweep ",stage," ",game.tour.removed," ",game.view.flying)
			get_tree().quit(4)
			return
		frames.sort()
		gpu.sort()
		pulses.sort()
		var row := {"stage":stage,"total":start,"occupied":occupied,"above_eye":tall,"peak":peak,"taken":game.tour.removed,"flights":flying,"p95":frames[284],"p99":frames[296],"max":frames.back(),"gpu95":gpu[284],"pulse95":pulses[40],"calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)}
		rows.append(row)
		print(row)
		FileAccess.open(out+"/results.json",FileAccess.WRITE).store_string(JSON.stringify(rows))
	get_tree().quit()
