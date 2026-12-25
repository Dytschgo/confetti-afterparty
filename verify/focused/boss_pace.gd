extends SceneTree
## How long the Proprietor fight lasts and how often it is won, played by a
## stand-in for a good player: he misses some rolls, needs a moment to see an
## opening, lets about half of them pass (`greed`), and uses the Ultras. Simulated time, no window:
##   <godot> --headless --audio-driver Dummy --path . --script res://verify/focused/boss_pace.gd --
##     --kit=bare|full [--first=0] [--fights=4] [--miss=0.08] [--late=0.35] [--greed=0.5] [--half] [--learn] [--shots=0]
## --shots is the paper he brings; 0 is the full supply of an old save. He fires it from afar.
## --learn plays one newcomer per fight, attempt after attempt until he wins (at
## most eight). After a defeat he halves his mistakes against the two blows its
## card names, and only those. He never takes the start at the second half.
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const Attacks = preload("res://game/factory/boss/boss_projectiles.gd")
const Melee = preload("res://game/factory/boss/boss_melee.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const Book = preload("res://game/factory/boss/boss_book.gd")
const DT := 1.0 / 60.0
const LIMIT := 600.0


func _arg(id: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + id + "="):
			return a.trim_prefix("--" + id + "=")
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var kit := _arg("kit", "bare")
	var first := int(_arg("first", "0"))
	if "--learn" in OS.get_cmdline_user_args():
		for i in int(_arg("fights", "1")):
			_learn(kit, first + i)
		quit()
		return
	for i in int(_arg("fights", "4")):
		print("PACE ", JSON.stringify(fight(self, kit, first + i, float(_arg("miss", "0.08")), float(_arg("late", "0.35")), float(_arg("greed", "0.5")), "--half" in OS.get_cmdline_user_args(), {}, int(_arg("shots", "0")))))
	quit()


func _learn(kit: String, seed_value: int) -> void:
	var known := {}
	var total := 0
	var paper := int(_arg("shots", "0")) * BossScene.TICKET_PIECES
	for attempt in 8:
		var got := fight(self, kit, seed_value * 100 + attempt, float(_arg("miss", "0.2")), float(_arg("late", "0.45")), float(_arg("greed", "0.5")), false, known, paper / BossScene.TICKET_PIECES)
		var had := paper / BossScene.TICKET_PIECES
		paper = Book.after_loss(paper)
		total += int(got.time)
		var most: StringName = got.last
		for id: StringName in got.hits:
			if int(got.hits[id]) > int(got.hits.get(most, 0)):
				most = id
		for id: StringName in ([got.last] if most == got.last else [got.last, most]):
			known[id] = float(known.get(id, 1.0)) * 0.5
		print("LEARN ", JSON.stringify({"player": seed_value, "shots": had, "fired": got.fired, "attempt": attempt + 1, "won": got.won, "time": got.time, "boss": got.boss, "last": got.last, "most": most, "total": total}))
		if got.won:
			return


static func fight(tree: SceneTree, kit: String, seed_value: int, miss: float, late: float, greed: float, half := false, known := {}, shots := 0) -> Dictionary:
	var b := BossScene.new()
	b.configure(shots * BossScene.TICKET_PIECES, true, true)
	b.set_effects_volume(0.0)
	if kit == "full":
		b.help = {"tonic": true, "second_try": true}
		b.set_ultras(["solar_guillotine", "chrono_singularity", "phantom_express"])
	else:
		b.set_ultras(["annihilator"])
	tree.root.add_child(b)
	b.set_process(false)
	if half:
		b.losses = 3
		b.menu_action(&"half")
	b.skip_intro()
	b._rng.seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 7000
	var clock := 0.0
	var answered := false
	var delay := 0.0
	var seen := 0.0
	var takes := true
	var casts: Array[float] = []
	var was_cast := false
	var half_at := 0.0
	var hurt := {}
	var hp := 100.0
	while clock < LIMIT and b._state in [BossScene.FIGHT, BossScene.TRANSITION]:
		b.step(DT)
		clock += DT
		if b._phase == 2 and half_at == 0.0:
			half_at = clock
		if b._player_hp < hp:
			hurt[str(b.attacks().attack)] = int(hurt.get(str(b.attacks().attack), 0)) + 1
		hp = b._player_hp
		if b._ultras.active and not was_cast:
			casts.append(clock)
		was_cast = b._ultras.active
		var a := b.attacks()
		var gap := b._riposte_distance()
		b.set_test_move(Vector2.ZERO)
		for w: Dictionary in a._shockwaves + a._waves:
			var d: float = b._player.position.distance_to(w.center) - float(w.r)
			if not w.hit and not w.cleared and d > 0.0 and d < 3.0 and b._hop <= 0.0:
				b.press_action(&"jump")
		for c: Dictionary in a._cranes:
			if int(c.mode) == Attacks.FLYING and b._dodge_total <= 0.0 and (c.pos as Vector3).distance_to(b._player.position) < 2.6 and rng.randf() > miss * float(known.get(&"crane", 1.0)):
				b.set_test_move(Vector2(1, 0))
				b.press_action(&"dodge")
		if a.attack == &"" or a.stage == &"recover":
			if answered:
				takes = rng.randf() < greed
			answered = false
			# He aims for the middle of the quarter second a roll has.
			delay = clampf(rng.randfn(0.08, 0.07), -0.15, 0.3)
		elif a.is_move() and not answered and a.rig.move_clock() > float(Rig.MOVES[a.attack].tell) + delay:
			answered = true
			if rng.randf() > miss * float(known.get(a.attack, 1.0)) and gap < 8.0:
				b.set_test_move(Vector2(0.4, 1) if a.attack == &"spin" else Vector2(0.5, -0.8))
				b.press_action(&"dodge")
				b.set_test_move(Vector2.ZERO)
		# An opening is only used once it has been seen.
		seen = seen + DT if a.stage in [&"", &"recover"] else 0.0
		var safe := seen > late and takes
		b._ads = seen > late and gap > 4.6 and b._stagger <= 0.0 and b._stamina > 50.0 and (b._loadable() > 0 or b._reloading)
		if b._ads:
			b.press_action(&"burst")
		elif b._stagger > 0.0 and gap < 3.6:
			b.press_action(&"light")
		elif b._mid_move():
			if b._melee.can_chain() and b._stamina > 40.0 and gap < 3.4 and safe and b._melee.move != Melee.BACKSLASH:
				b.press_action(&"light")
		elif b._player_hp < 50.0 and b._flasks > 0 and (gap > 4.0 or a.stage == &"recover"):
			b.press_action(&"flask")
		elif b._ultra_charge >= 100.0 and a.stage in [&"", &"recover"] and b._stamina > 40.0:
			b.press_action(&"ultra")
		elif not takes and gap < 4.6:
			# Not this time: out of reach, breathing.
			b.set_test_move(Vector2(0.5, 0.9))
		elif gap > (2.7 if takes else 6.0):
			b.set_test_move(Vector2(0, -1))
		elif safe and b._stamina > 40.0:
			b.press_action(&"light")
	var rests: Array = []
	for i in range(1, casts.size()):
		rests.append(roundi(casts[i] - casts[i - 1]))
	var out := {"kit": kit, "won": b._state == BossScene.VICTORY, "time": roundi(clock), "half_at": roundi(half_at), "boss": roundi(b._boss_hp),
		"tonics_left": b._flasks, "taken": roundi(b._damage_taken), "second_try": b._second_try_used, "ripostes": b._ripostes,
		"casts": casts.size(), "rests": rests, "swings": b._swings, "fired": b._bursts, "hurt": hurt, "last": b._last_blow.get("source", &""), "hits": b._hits}
	b.free()
	return out
