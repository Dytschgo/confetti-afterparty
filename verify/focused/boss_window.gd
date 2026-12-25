extends SceneTree
## How long the window for a roll is, blow by blow, and that a single blow has no
## hole in it: a roll between two good ones is a good one. Prints the windows.
const Fixture = preload("res://verify/focused/fixture.gd")
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const DT := 1.0 / 60.0
var t := Fixture.new("boss-window")


func _initialize() -> void:
	_run.call_deferred()


## True if a roll begun `off` frames after the blow comes loose leaves Nick whole.
func _clean(b: BossScene, kind: StringName, off: int, distance: float) -> bool:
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
	var rolled := false
	while b.attacks().attack != &"":
		if not rolled and b._rig.move_clock() > float(Rig.MOVES[kind].tell) + off * DT:
			rolled = true
			b.set_test_move(Vector2(0.4, 1) if kind == &"spin" else Vector2(0.5, -0.8))
			b.press_action(&"dodge")
			b.set_test_move(Vector2.ZERO)
		b.step(DT)
	return b._player_hp >= 100.0


func _run() -> void:
	var b := BossScene.new()
	b.configure(0, true, true)
	b.set_effects_volume(0.0)
	b.ai_enabled = false
	root.add_child(b)
	b.set_process(false)
	b.skip_intro()
	for kind: StringName in [&"cleave", &"backhand", &"overhead", &"thrust", &"spin", &"leap", &"claw", &"retreat", &"dash"]:
		for distance: float in [2.6, 3.4]:
			var good: Array[int] = []
			for off in range(-9, 25, 2):
				if _clean(b, kind, off, distance):
					good.append(off)
			# The longest run without a hole. The spin comes round more than once,
			# so at the end of its reach it may have a window for each turn.
			var run := 0
			var longest := 0
			for off in range(-9, 25, 2):
				run = run + 1 if off in good else 0
				longest = maxi(longest, run)
			var span := longest * 2 * DT
			var whole := longest == good.size() or kind == &"spin"
			print("WINDOW %-9s %.1f m: %.2f s from %+.2f" % [kind, distance, span, good[0] * DT if good else 0.0])
			t.check(whole and span >= 0.19, "%s at %.1f m has one whole window of %.2f s %s" % [kind, distance, span, "" if whole else good])
	b.free()
	t.finish(self)
