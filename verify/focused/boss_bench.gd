extends SceneTree
## Frame times of the Proprietor fight through the real host and a real save:
## both halves with everything going on, an Ultra, the killing blow with its
## save, and the ending. python scripts/gpu_run.py --exclusive -- --resolution
##   3440x1440 --script res://verify/focused/boss_bench.gd -- --save-dir=<new folder> [--low]
const Card = preload("res://ui/room_card.gd")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Hall = preload("res://game/scale/field.gd")
var times: Array[float] = []
var last := 0
var gpu: Array[float] = []
var code: Array[float] = []
var draw: Array[float] = []
var b: Node3D


func _initialize() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_run.call_deferred()


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_usec()
	times.append((now - last) / 1000.0)
	last = now
	var view := root.get_viewport_rid()
	gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
	draw.append(RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu())
	code.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	if is_instance_valid(b):
		if b.hud().menu_kind() == &"pause":
			b.menu_action(&"resume")
		if b._player_hp > 0.0:
			b._player_hp = 100.0
	return false


func _line(label: String) -> void:
	var s := times.duplicate()
	s.sort()
	print("BENCH %-12s n=%d p50=%.2f p95=%.2f p99=%.2f max=%.1f ms | typical gpu=%.2f draw=%.2f scripts=%.2f | draws=%d %s" % [label, s.size(), s[s.size() / 2], s[int(s.size() * 0.95)],
		s[int(s.size() * 0.99)], s[-1], _typical(gpu), _typical(draw), _typical(code),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), root.size])
	times.clear()


func _typical(of: Array[float]) -> float:
	of.sort()
	var mid := of[of.size() / 2]
	of.clear()
	return mid


func _stage(path: String) -> bool:
	var profile := Campaign.new()
	profile.open(path, true)
	var ledger := Ledger.new()
	ledger.setup(4819, profile.hotel_path)
	profile.check_hotel(ledger)
	var j := Journey.new()
	j.collection = true
	if not j.open(profile, ledger) or not j.begin():
		return false
	var field := Hall.new()
	field.setup(Journey.TOTALS[7], 5354, {}, true, true)
	field.remaining.fill(0)
	field.live_count = 0
	j.visited |= 1 << 7
	j._select(7)
	j.tour.removed = Journey.TOTALS[7] - 1
	if not (j.tour.collect(1) and j.checkpoint(field.snapshot()) and j.record_valley_cleared()):
		return false
	# The campaign no longer lends a full-strength Ultra to an empty belt.
	return j.train_skill("find") and j.train_skill("annihilator") and j.fit_skill("annihilator", 0)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _run() -> void:
	# The card changes scenes, so there has to be one.
	var empty := Node.new()
	root.add_child(empty)
	current_scene = empty
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--save-dir="): dir = a.trim_prefix("--save-dir=")
	if not dir.is_absolute_path() or DirAccess.dir_exists_absolute(dir) or not _stage(dir):
		quit(2)
		return
	set_meta("factory_launch", {"mode": "boss", "low": "--low" in OS.get_cmdline_user_args(), "reduced": false,
		"volume": 0.5, "confetti": 0, "save_dir": dir, "campaign_return": true})
	# Behind the real card, as the player comes in: it prepares the skills.
	Card.go(self, Card.FACTORY, Card.WORKS)
	while current_scene == null or not "_active" in current_scene or current_scene._active == null or Card.live != null:
		await process_frame
	var host := current_scene
	b = host._active
	if b._ultra_list.is_empty() or b._ultra_list[0] != "annihilator":
		push_error("The saved Annihilator loadout did not reach the fight")
		quit(1)
		return
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	b.skip_intro()
	await _wait(3.0)
	times.clear()
	b.set_test_move(Vector2(0.4, -0.6))
	for i in 12:
		b.press_action(&"light")
		await _wait(0.5)
	_line("first half")
	b.set_test_move(Vector2(0.6, 0.3))
	b._gun_form = true
	b._trigger_held = true
	await _wait(5.0)
	_line("gun")
	b._trigger_held = false
	b.apply_test_damage_boss(5000.0)
	await _wait(3.0)
	_line("wings open")
	b.set_test_move(Vector2(0.4, -0.6))
	await _wait(9.0)
	_line("second half")
	b._ultra_charge = 100.0
	# Released at once: a wind-up may be struck, and then nothing is measured.
	var ultra: String = b._ultra_list[b._ultra_index]
	if not b._release_ultra(ultra):
		push_error("Benchmark could not release the charged Ultra")
		quit(1)
		return
	await _wait(5.0)
	var worst := times.find(times.max())
	var at := 0.0
	for i in worst:
		at += times[i] / 1000.0
	print("BENCH pause %.0f ms, %.2f s after the press of %s | scripts=%.0f gpu=%.0f draw=%.0f" % [times[worst], at, ultra, code.slice(worst, worst + 3).max(),
		gpu.slice(worst, worst + 4).max(), draw.slice(worst, worst + 4).max()])
	_line("ultra")
	b.set_test_move(Vector2.ZERO)
	if b._state != b.FIGHT:
		push_error("Fight ended before the benchmark could measure the last blow")
		quit(1)
		return
	times.clear()
	b.apply_test_damage_boss(5000.0)
	await _wait(1.5)
	_line("last blow")
	await _wait(4.0)
	_line("ending")
	await _wait(3.0)
	_line("card")
	quit()
