extends SceneTree
## A bot cleans the whole Aurora hall through the real controls and prints the
## active minutes. It walks to the nearest paper, holds the vacuum and unloads
## when the bag is full. No skills, no collector. Run faster than real time:
##   --headless --audio-driver Dummy --fixed-fps 30 --path . --script res://verify/focused/aurora_pace.gd -- \
##     --save-dir=<new dir> [--motor=11 --bag=13 --pull=4] [--full=1] [--cap=900]
const Foundry = preload("res://verify/focused/foundry_pace.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Staged = preload("res://verify/fixtures/staged_skills.gd")
const Station = preload("res://game/scale/service_station.gd")
const DEFAULTS := {"save-dir":"","motor":"11","bag":"13","pull":"4","cap":"900","room":"7"}
var opts := DEFAULTS.duplicate()
var game
var journey
var ticks := 0
var goal := Vector2.INF
var hold := 0
var yaw := 0.0
var stuck := 0
var last := Vector2.ZERO
var walked := 0.0
var marks := {}
var skip := {}
var best_removed := 0
var moved_at := 0
var tried_at := 0
var round_until := 0
var said := ""
var tried := Vector2.INF

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var pair := a.trim_prefix("--").split("=",true,1)
			opts[pair[0]] = pair[1]
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _press(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func _mouse(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	Input.parse_input_event(e)

static func stage(options: Dictionary) -> Journey:
	var gear := {"vacuum":1}
	for id in ["motor","bag","pull"]:
		if not options[id].is_valid_int() or int(options[id]) < 0:
			printerr("Invalid --%s=%s" % [id,options[id]])
			return null
		gear[id] = int(options[id])
	var j := Foundry.fresh_journey(options["save-dir"])
	if not j or not Staged.equipment(j,gear):
		return null
	# Full adds the remaining equipment only. Neither run uses skills.
	if options.has("full"):
		j.kit.cash = 9000000000
		var extra := {}
		for id in Journey.Kit.Trial.EQUIPMENT:
			if not gear.has(id):
				extra[id] = j.kit.max_level(id)
		if not Staged.equipment(j,extra):
			return null
	return j

func _run() -> void:
	journey = stage(opts)
	if not journey:
		printerr("Could not prepare Aurora loadout. A new absolute --save-dir is required.")
		quit(1)
		return
	print("PACE Aurora motor=%d bag=%d pull=%d full=%s SP=%d" % [journey.kit.level("motor"),
			journey.kit.level("bag"),journey.kit.level("pull"),opts.has("full"),journey.skill_rewards().spent])
	journey._select(int(opts.room))
	set_meta("journey_session",journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	if not game.playing:
		game._resume()
	print("PACE start interval=%.3f capacity=%d waves=%d floor=%.1fM" % [game.tour.sweep_interval(),game.tour.capacity(),game.field.waves,game.field.floor_left()/1e6])
	_mouse(true)
	_press(KEY_W,true)
	_press(KEY_SHIFT,true)
	physics_frame.connect(_tick)

func _target(p: Vector2) -> Vector2:
	# People clear what is in front of them: prefer deep paper, near, ahead.
	var f = game.field
	var best := INF
	var at := Vector2.INF
	var ahead := Vector2.UP.rotated(-yaw)
	var light = game.deliveries.show_node if game.deliveries else null
	var follow: bool = light != null and light._wave == 0 and light._glow > 0.0
	for c in range(ticks%7,f.cell_count,7):
		# Crumbs wait until there is nothing better: nobody walks for them.
		if f.remaining[c] == 0 or (f.remaining[c] < 40 and f.floor_left() > 3000000) or skip.get(Vector2i((f.centers[c]*2.0).floor()),-1) > ticks:
			continue
		var d: Vector2 = f.centers[c]-p
		var score := d.length()*(1.35-0.35*ahead.dot(d.normalized()))-minf(1.5,f.remaining[c]*f.rise*1.5)
		# Stay with the light, on the side where its paper has landed.
		if follow:
			var off: float = f.recipe.run(f.centers[c])-light._at
			score += 6.0*maxf(0.0,off-0.5)+3.0*maxf(0.0,-off-4.5)
		if score < best:
			best = score
			at = f.centers[c]
	return at

# The goal line points somewhere: go there, as a player does.
func _led() -> bool:
	return game.deliveries != null and game.deliveries.show_node.has_method("waypoint") and game.deliveries.show_node.waypoint().is_finite()

func _tick() -> void:
	ticks += 1
	var f = game.field
	var seconds: float = ticks/float(Engine.physics_ticks_per_second)
	if game.aurora_show and not marks.has(game.aurora_show.tier):
		marks[game.aurora_show.tier] = seconds
		print("PACE tier %d at %.0f s, floor %.1fM, held %.1fM" % [game.aurora_show.tier,seconds,f.floor_left()/1e6,f.held_count/1e6])
	if game.tour.removed > best_removed+2000:
		moved_at = ticks
		tried_at = ticks
	best_removed = game.tour.removed
	if not game.playing and not game.overlay.visible and not game.shopping:
		game._resume()
	if f.live_count == 0 or seconds > float(opts.cap) or not game.playing or ticks-moved_at > 2400:
		print("PACE done left=%d playing=%s page=%s notice=%s active=%.2f min clock=%.2f walked=%.0f m" % [f.live_count,game.playing,game.pages.mode if game.pages else "",game.notice,seconds/60.0,journey.pace().seconds/60.0,walked])
		_mouse(false)
		physics_frame.disconnect(_tick)
		quit()
		return
	if game.deliveries and hold == 5 and game.link.goal() != said:
		said = game.link.goal()
		print("PACE %.0f s says %s" % [seconds,said])
	if ticks%1800 == 0:
		print("PACE %.0f s removed=%.1fM floor=%.2fM bin=%.1fM at %s" % [seconds,game.tour.removed/1e6,f.floor_left()/1e6,game.tour.bin/1e6,last])
	var eye: Camera3D = game.eye
	var p := Vector2(eye.position.x,eye.position.z)
	walked += p.distance_to(last) if ticks > 1 else 0.0
	stuck = stuck+1 if p.distance_to(last) < 0.004 else 0
	last = p
	var full: bool = game.tour.bin >= game.tour.capacity()
	if full and game._near_station():
		if not game._unloading():
			game._unload()
		return
	hold -= 1
	if full:
		goal = f.paths.next_step(p,true)
	elif _led():
		if hold <= 0:
			goal = game.deliveries.show_node.waypoint()
			hold = 20
	elif hold <= 0 or not goal.is_finite() or f.remaining[f.grid_at(goal.x,goal.y)] == 0:
		# A spot that gives nothing for two seconds is left for later.
		if ticks-tried_at > 120 and goal.is_finite():
			for dx in 3:
				for dz in 3:
					skip[Vector2i((goal*2.0).floor())+Vector2i(dx-1,dz-1)] = ticks+1200
			tried_at = ticks
		goal = _target(p)
		hold = 20
		if not goal.is_finite():
			return
	var way := goal
	if not full and (p.distance_to(goal) > 3.0 or stuck > 10 or ticks < round_until):
		if stuck > 10:
			round_until = ticks+60
		way = f.paths.next_landmark(p,goal)
	var turn := way-p
	var want := atan2(-turn.x,-turn.y)
	if stuck > 20:
		want += 1.6
		if stuck > 45: stuck = 0
	# A hand turns at most about 220 degrees a second.
	yaw += clampf(wrapf(want-yaw,-PI,PI),-0.064,0.064)
	var gap := maxf(0.5,p.distance_to(goal))
	eye.rotation = Vector3(-clampf(atan2(1.5,minf(gap,2.6)),0.3,1.2),yaw,0)
	# Stand still once the brush reaches the target.
	_press(KEY_W,full or gap > 1.1 or stuck > 20)
