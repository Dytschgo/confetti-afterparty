extends SceneTree
## The Proprietor's ending, his menus with their offers and the bought second
## try, from the real fight. Needs the real renderer: python scripts/gpu_run.py
##   -- --script res://verify/focused/boss_end_gallery.gd -- --out=<dir> [--low] [--reduced] [--edge]
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const DT := 1.0 / 60.0
var out := ""
var b: BossScene


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_run.call_deferred()


func _go(seconds: float) -> void:
	# Real frames, so that particles and paper move with the fight.
	for i in ceili(seconds * 60.0):
		b.step(DT)
		await process_frame


func _shot(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	Engine.max_fps = 60
	b = BossScene.new()
	b.help = {"tonic": true, "second_try": true}
	b.losses = 2
	b.crown_waits = true
	b.configure(1000000000, "--low" in args, "--reduced" in args)
	b.set_effects_volume(0.0)
	b.ai_enabled = false
	root.add_child(b)
	current_scene = b
	b.set_process(false)
	b.skip_intro()
	await _go(1.2)
	b._player.position = Vector3(0, 0, 4)
	await _go(0.5)
	await _shot("01_help_held")
	b.apply_test_damage_player(500.0)
	await _go(0.7)
	await _shot("02_second_try")
	await _go(3.0)
	b.apply_test_damage_player(500.0)
	await _go(3.4)
	await _shot("03_defeat_offer")
	b.menu_action(&"half")
	await _go(0.9)
	await _shot("04_half_start")
	await _go(2.2)
	b.press_action(&"pause")
	await _go(0.4)
	await _shot("05_pause_offer")
	b.menu_action(&"resume")
	if "--edge" in args:
		b._player.position = Vector3(16, 0, -14)
	# Exercise the report through the normal tally and finishing-shot path.
	b._damage_boss(580.0, false, 0.0, false, "blade")
	b._damage_boss(230.0, true, 0.0, true, "riposte")
	b._on_boss_hit(9999.0, true, Vector3.ZERO, 0.0)
	for step: Array in [["06_blow", 0.15], ["07_fall", 0.85], ["08_title", 0.9], ["09_mask_falls", 0.75], ["10_mask_down", 0.55], ["11_morning", 2.6]]:
		await _go(step[1])
		await _shot(step[0])
	# Leave time for the last damage row to finish counting up.
	await _go(3.8)
	await _shot("12_result")
	b.hud().hide_menu()
	b.set_process(false)
	# The mask from three sides, close enough to see whether it floats.
	var cam := b.camera()
	var mask: Node3D = b._ending.mask()
	for i in 3:
		var side := Basis(Vector3.UP, mask.rotation.y + [0.0, 1.35, PI][i]) * Vector3(0, 0, 3.0)
		cam.global_position = mask.global_position + side + Vector3.UP * 0.25
		cam.look_at(mask.global_position + Vector3.DOWN * 0.3)
		await _shot("13_mask_side_%d" % i)
	quit()
