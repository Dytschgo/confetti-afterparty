extends SceneTree
## Where each of the Proprietor's blows lands. Prints, for a Nick who stands
## still, whether every move hits him from every distance and side, and for a
## Nick who rolls, how long he has to press the button.
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const DT := 1.0 / 60.0
const FAR := [1.7, 2.5, 3.5, 4.5, 6.0, 8.0]
const SIDES := [0.0, 35.0, -35.0]
const ROLLS := {"left": Vector2(-1, 0), "right": Vector2(1, 0), "in": Vector2(0, -1), "back": Vector2(0, 1)}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	var b := BossScene.new()
	b.configure(0, true, true)
	b.set_effects_volume(0.0)
	b.ai_enabled = false
	root.add_child(b)
	b.set_process(false)
	b.skip_intro()
	for kind: StringName in Rig.MOVES:
		if only != "" and not String(kind) in only.split(","):
			continue
		var row := ""
		for side: float in SIDES:
			row += "  %+3d:" % side
			for far: float in FAR:
				row += "%4.1f%s" % [far, "X" if _throw(b, kind, far, side) else "."]
		print("REACH %-9s%s" % [kind, row])
		for at: float in [2.4, 4.0]:
			row = ""
			for way: String in ROLLS:
				var safe := PackedFloat32Array()
				var tell := float(Rig.MOVES[kind].tell)
				var from := tell - 0.35
				while from < float(Rig.MOVES[kind].hit):
					if not _throw(b, kind, at, 0.0, from, ROLLS[way]):
						safe.append(from - tell)
					from += 0.05
				row += "  %s %s" % [way, "none" if safe.is_empty() else "%.2f..%.2f (%d)" % [safe[0], safe[-1], safe.size()]]
			print("ROLL  %-9s at %.1f%s" % [kind, at, row])
	quit()


func _throw(b: BossScene, kind: StringName, far: float, side: float, roll_at := -1.0, way := Vector2.ZERO) -> bool:
	b.attacks().cancel_attack()
	b.attacks().clear_hazards()
	b._combo_queue.clear()
	b.set_test_move(Vector2.ZERO)
	for i in 200:
		if not b._mid_move() and b._hit_stun <= 0.0 and b._iframes <= 0.0:
			break
		b.step(DT)
	b._player_hp = 100.0
	b._grace = 0.0
	b._stamina = 100.0
	b._rig.position = Vector3.ZERO
	b._rig.rotation.y = 0.0
	b._boss_vel = Vector3.ZERO
	b._grace = 0.0
	b._iframes = 0.0
	b._player.position = Vector3(0, 0, far).rotated(Vector3.UP, deg_to_rad(side))
	b._facing = deg_to_rad(side)
	b._yaw = b._facing
	b.step(DT)
	b._player_hp = 100.0
	b._grace = 0.0
	b.attacks().begin_attack(kind, 1, b._player.global_position)
	var t := 0.0
	var rolled := roll_at < 0.0
	while b.attacks().is_busy() and t < 3.0:
		if not rolled and t >= roll_at:
			rolled = true
			b.set_test_move(way)
			b.press_action(&"dodge")
		b.step(DT)
		t += DT
		if b._player_hp < 100.0:
			return true
	return false
