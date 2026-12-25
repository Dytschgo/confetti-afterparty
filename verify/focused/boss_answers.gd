extends SceneTree
## Which answer to each blow leaves Nick whole, and how long its window is.
## The defeat card's advice (boss_advice.gd) comes from this table.
##   <godot> --headless --audio-driver Dummy --path . --script res://verify/focused/boss_answers.gd -- [--moves=a,b]
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const DT := 1.0 / 60.0
const WAYS := {"roll in": Vector2(0, -1), "roll back": Vector2(0, 1), "roll left": Vector2(-1, 0), "roll right": Vector2(1, 0), "walk back": Vector2(0, 1)}


func _initialize() -> void:
	_run.call_deferred()


static func clean(b: BossScene, kind: StringName, off: int, distance: float, way: String) -> bool:
	for i in 40:
		b.step(DT)
	b.attacks().cancel_attack()
	b.attacks().clear_hazards()
	b._player_hp = 100.0
	b._stamina = 100.0
	for left: String in ["_hit_stun", "_dodge", "_dodge_total", "_dash_wait", "_iframes", "_grace"]:
		b.set(left, 0.0)
	b._rig.position = Vector3.ZERO
	b._rig.rotation.y = 0.0
	b._player.position = Vector3(0, 0, distance)
	b.step(DT)
	b.force_attack(kind)
	var done := false
	b.set_test_move(Vector2.ZERO)
	while b.attacks().attack != &"":
		if not done and b._rig.move_clock() > float(Rig.MOVES[kind].tell) + off * DT:
			done = true
			b.set_test_move(WAYS[way])
			if way != "walk back":
				b.press_action(&"dodge")
				b.set_test_move(Vector2.ZERO)
		b.step(DT)
	b.set_test_move(Vector2.ZERO)
	return b._player_hp >= 100.0


## The longest run of good moments, in seconds.
static func window(b: BossScene, kind: StringName, distance: float, way: String) -> float:
	var run := 0
	var best := 0
	for off in range(-12, 27, 3):
		run = run + 1 if clean(b, kind, off, distance, way) else 0
		best = maxi(best, run)
	return best * 3 * DT


static func arena(tree: SceneTree) -> BossScene:
	var b := BossScene.new()
	b.configure(0, true, true)
	b.set_effects_volume(0.0)
	b.ai_enabled = false
	tree.root.add_child(b)
	b.set_process(false)
	b.skip_intro()
	return b


func _run() -> void:
	var moves := Rig.MOVES.keys()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--moves="):
			moves = Array(a.trim_prefix("--moves=").split(","))
	var b := arena(self)
	for kind: String in moves:
		for distance: float in [2.6, 4.2]:
			var line := "ANSWER %-9s %.1f m" % [kind, distance]
			for way: String in WAYS:
				line += "  %s %.2f" % [way, window(b, StringName(kind), distance, way)]
			print(line)
	b.free()
	quit()
