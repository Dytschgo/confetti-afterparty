extends SceneTree
## Confetti Works through its real host, with campaign skills. Needs the real
## renderer: python scripts/gpu_run.py -- --script res://verify/focused/works_gallery.gd --
##   --save-dir=<empty dir> --out=<dir>
const Staged = preload("res://verify/fixtures/staged_skills.gd")
var out := ""
var save := ""
var host: Node


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--save-dir="): save = a.trim_prefix("--save-dir=")
	if out.is_empty() or save.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_run.call_deferred()


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()


func _shot(label: String, wait := 0.4) -> void:
	await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("works_%s.png" % label))


## A legitimate profile: Aurora cleared, so the Works are unlocked.
func _finished_aurora() -> Object:
	var Journey = load("res://game/campaign/journey.gd")
	var profile = load("res://game/campaign.gd").new()
	profile.open(save, true)
	var ledger = load("res://game/ledger.gd").new()
	ledger.setup(4819, profile.hotel_path)
	profile.check_hotel(ledger)
	var j = Journey.new()
	j.collection = true
	j.open(profile, ledger)
	j.begin()
	var field = load("res://game/scale/field.gd").new()
	field.setup(Journey.TOTALS[7], 5354, {}, true, true)
	field.remaining.fill(0)
	field.live_count = 0
	j.visited |= 1 << 7
	j._select(7)
	j.tour.removed = Journey.TOTALS[7] - 1
	j.tour.collect(1)
	j.checkpoint(field.snapshot())
	return j


func _run() -> void:
	var journey := _finished_aurora()
	var skills := {"annihilator":3, "prism_ricochet":3, "phantom_express":3}
	journey.kit.cash = 90000000
	if not Staged.equipment(journey,{"vacuum":1,"motor":8,"bag":11}) or not Staged.prepare(journey,skills):
		push_error("Could not stage the three Works casts")
		quit(1)
		return
	set_meta("factory_launch", {"mode": "valley", "save_dir": save, "confetti": 0,
		"journey": journey, "campaign_return": true})
	host = load("res://game/factory/factory_host.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	await create_timer(3.0).timeout
	var valley = host._active
	await _shot("start")
	for i in 3:
		valley._yaw = (i-1)*0.88
		valley._pitch = -0.28
		valley._look()
		var id: String = valley.belt.equipped_id(i)
		var before: int = valley.banks.swept()
		_key([KEY_Q, KEY_C, KEY_X][i])
		await _shot("cast%d" % i, 0.5)
		if valley.belt.ready(id) or valley.banks.swept() <= before:
			push_error("No Works cast for "+id)
			quit(1)
			return
		print("WORKS ",id," collected ",valley.banks.swept()-before)
		await create_timer(2.6).timeout
	if not valley._paused:
		_key(KEY_ESCAPE)
	await _shot("pause", 0.6)
	valley.hud.menus.get_button("SettingsButton").pressed.emit()
	await _shot("settings", 0.4)
	await host._start_boss(1000000000)
	await create_timer(4.5).timeout
	await _shot("boss")
	host._active.press_action(&"pause")
	await _shot("boss_pause")
	host._active.menu_action(&"settings")
	await _shot("boss_settings")
	host.process_mode = Node.PROCESS_MODE_DISABLED
	host.queue_free()
	await process_frame
	await create_timer(0.4).timeout
	quit()
