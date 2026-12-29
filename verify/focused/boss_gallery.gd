extends SceneTree
## Every state of the Proprietor fight's screen, from the real fight. Needs the
## real renderer: python scripts/gpu_run.py -- --script res://verify/focused/boss_gallery.gd --
##   --out=<dir> [--lock]
## --lock shows only the lock, the lost Proprietor and the lessons of a defeat.
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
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


func _shot(label: String, wait := 0.0) -> void:
	if wait > 0.0:
		await create_timer(wait).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))


## The fight pauses when its window loses the focus. The gallery plays on.
func _process(_delta: float) -> bool:
	if is_instance_valid(b) and b._hud != null and b.hud().menu_kind() == &"pause":
		b.menu_action(&"resume")
	return false


func _lock_shots() -> void:
	const Controls = preload("res://game/controls.gd")
	await _shot("l1_intro", 1.8)
	b.skip_intro()
	await _shot("l2_locked", 1.2)
	b.press_action(&"lock")
	await _shot("l3_freed", 0.08)
	await _shot("l4_free", 1.0)
	b._yaw += 1.4
	await _shot("l5_away", 0.4)
	b._yaw += PI - 0.4
	await _shot("l6_away_other", 0.4)
	Controls.scope = "fight"
	Controls.pad_active = true
	await _shot("l7_away_pad", 0.1)
	b.press_action(&"lock")
	await _shot("l8_found_pad", 0.45)
	Controls.pad_active = false
	b.press_action(&"switch")
	await _shot("p1_gun", 1.2)
	b._reserve = 2 * BossScene.TICKET_PIECES
	b._magazine = 2
	await _shot("p2_last", 0.3)
	b._reserve = 0
	b._magazine = 0
	await _shot("p3_out", 0.3)
	b.press_action(&"switch")
	await create_timer(1.0).timeout
	b.press_action(&"heavy")
	await _shot("p4_blade", 0.3)
	b._player.position = b._rig.position + Vector3(0, 0, 2.8)
	b._player_hp = 1.0
	b.force_attack(&"spin")
	await _shot("l9_defeat", 6.0)
	b.hud().show_defeat({"boss_hp_ratio":0.4, "phase":2, "last_blow":{"source":&"overhead", "locked":false, "seen":false}, "hits":{&"overhead":1, &"spin":4}, "shots_won":30, "shots_next":50}, true)
	await _shot("l10_defeat_half", 0.5)
	quit()


func _run() -> void:
	b = BossScene.new()
	b.set_ultras(["annihilator", "prism_ricochet", "phantom_express"])
	b.configure(1000000000, false, false)
	b.set_effects_volume(0.0)
	b.ai_enabled = false
	root.add_child(b)
	current_scene = b
	if "--lock" in OS.get_cmdline_user_args():
		await _lock_shots()
		return
	await _shot("01_intro", 1.8)
	b.skip_intro()
	b._locked = true
	await _shot("02_calm", 1.5)
	b._player.position = b._rig.position + Vector3(0, 0, 2.8)
	b.press_action(&"light")
	await _shot("02_strike", 0.42)
	b.force_attack(&"claw")
	await _shot("03_claw", 0.6)
	b._player_hp = 100.0
	b.attacks().cancel_attack()
	b._player.position = Vector3(0, 0, 14)
	b.force_attack(&"cranes")
	await _shot("03_cranes", 0.6)
	b.attacks().cancel_attack()
	b.force_attack(&"overhead")
	b._hud.show_subtitle("Narrator", "He has swept every floor in this hotel, and he intends to sweep the last of it with you.")
	await _shot("04_overhead", 0.5)
	b.attacks().cancel_attack()
	b._hud.show_subtitle("", "")
	b.apply_test_damage_player(72.0)
	b._magazine = 2
	b._ultra_charge = 55.0
	await _shot("06_low", 0.9)
	b.press_action(&"reload")
	await _shot("07_reload", 0.5)
	b._ultra_charge = 100.0
	b.cycle_ultra()
	await _shot("08_switch", 0.3)
	for i in 3:
		b.cycle_ultra()
		await _shot("08_ready_%d" % i, 0.5)
	b.cast_ultra()
	await _shot("09_ultra", 1.2)
	await create_timer(8.0).timeout
	b._damage_boss(1.0, false, 10000.0)
	await _shot("10_stagger", 1.0)
	b._player.global_position = b._rig.global_position + Vector3(0, 0, 2.8)
	b._player.global_position.y = 0.0
	b._locked = true
	await _shot("11_riposte", 0.5)
	b.apply_test_damage_boss(5000.0)
	await _shot("12_phase_two", 0.8)
	await create_timer(3.0).timeout
	b.apply_test_damage_player(500.0)
	await _shot("13_swept", 1.0)
	await _shot("13_defeat", 3.0)
	b.menu_action(&"retry")
	b.skip_intro()
	b.apply_test_damage_boss(b.maximum_health)
	if b.get_state().state != "victory":
		push_error("Victory gallery did not defeat the Proprietor")
		quit(1)
		return
	await _shot("14_felled", 1.4)
	b._show_victory_menu()
	b.hud().show_victory({"time_seconds":312.0, "damage_dealt":2200.0, "damage_by":{"blade":1034.0, "gun":288.0, "riposte":330.0, "annihilator":310.0, "prism_ricochet":148.0, "phantom_express":90.0}})
	await _shot("15_victory", 2.2)
	b.hud().show_victory({"time_seconds":1754.0, "tries":28, "half":true, "second_try":true, "damage_dealt":2200.0, "damage_by":{"blade":1910.0, "gun":290.0}}, true)
	await _shot("16_victory_crown", 2.2)
	b.hud().maxed_practice = true
	var by := {"blade":4499.0, "gun":800.0, "riposte":701.0}
	for id in BossScene.Build.ULTRAS:
		by[id] = 500.0
	b.hud().show_victory({"time_seconds":312.0, "damage_dealt":9000.0, "effective_dps":28.85, "damage_by":by})
	await _shot("17_maxed_victory", 2.3)
	var report := b.hud()._report
	var used: Array[Rect2] = []
	for id in by:
		var box: Rect2 = report.painted_sources.get(id, Rect2())
		if not box.has_area() or used.any(func(other: Rect2) -> bool: return other.intersects(box)) or box.end.y >= report.buttons.position.y:
			push_error("Missing, overlapping or clipped practice damage source: " + id)
			quit(1)
			return
		used.append(box)
	quit()
