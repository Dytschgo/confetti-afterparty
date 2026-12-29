extends RefCounted
## Shared by the 60 Hz release cases and the 30/60/120 Hz combat matrix.
const Boss = preload("res://game/factory/boss/boss_scene.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const Pace = preload("res://verify/focused/boss_pace.gd")
const Rig = Boss.Rig
const Attacks = Boss.Attacks
const DT := 1.0 / 60.0


static func _new(tree: SceneTree, health := 9000.0, belt: RefCounted = null) -> Boss:
	var b := Boss.new()
	b.maximum_health = health
	b.configure(0, true, true)
	if belt:
		b.bring_belt(belt)
	b.set_audio_preferences(0.0, 0.0, 0.0, true)
	b.ai_enabled = false
	tree.root.add_child(b)
	b.set_process(false)
	return b


static func _advance(b: Boss, frames: int, dt := DT) -> void:
	for frame in frames:
		b.step(dt)


static func _place(b: Boss, gap: float, half := false) -> void:
	b.ai_enabled = false
	b._start_attempt(false, half)
	if half:
		_advance(b, 129)
	else:
		b.skip_intro()
	b._player.position = Vector3.BACK * gap
	b._rig.position = Vector3.ZERO
	b._rig.rotation.y = 0.0
	b.set_test_move(Vector2.ZERO)
	b.step(DT)
	b._ai_cooldown = 0.0
	b._director.rng.seed = 325
	b._attacks._rng.seed = 1325


static func endurance(t: Fixture, tree: SceneTree) -> void:
	var b := _new(tree)
	var reports: Array[Dictionary] = []
	b.attempt_finished.connect(func(stats: Dictionary) -> void: reports.append(stats))
	t.check(Boss.BOSS_MAX_HP == 9000.0 and b._boss_hp == 9000.0 and b.phase_two_health == 4500.0,
			"9,000 HP at the bell, wings at exactly half")
	b.maximum_health = 2800.0
	_advance(b, 20)
	t.check(b.maximum_health == 9000.0 and b.attempt_stats().time_seconds == 0.0, "the intro is unscored and a live health budget cannot move")
	b.skip_intro()
	_advance(b, 30)
	b.press_action(&"pause")
	_advance(b, 30)
	b.press_action(&"pause")
	b._hit_stop = 0.18
	_advance(b, 30)
	t.check(is_equal_approx(b.attempt_stats().time_seconds, 1.0), "time includes hit-stop, excludes pause")
	b.apply_test_damage_boss(4499.0)
	t.check(b._state == Boss.FIGHT and b.get_state().phase == 1 and b._boss_hp == 4501.0, "4,501 remains in phase one")
	b.apply_test_damage_boss(1.0)
	t.check(b._state == Boss.TRANSITION and b.get_state().phase == 2 and b._boss_hp == 4500.0, "4,500 begins phase two")
	_advance(b, 180)
	t.check(b._boss_hp == 4500.0 and b._state == Boss.FIGHT, "the reveal and downtime restore no health")
	b.apply_test_damage_player(100.0)
	_advance(b, 15)
	var stats := b.attempt_stats()
	t.check(reports.size() == 1 and reports[0].outcome == "defeat" and reports[0].boss_hp_at_death == 4500.0
			and stats.successful_attacks == 0, "one death report with actual remaining HP, no credits for test damage")
	t.check(is_equal_approx(stats.time_seconds, 4.0) and is_equal_approx(stats.phase_1_seconds, 1.0)
			and is_equal_approx(stats.phase_2_seconds, 3.0) and stats.transition_seconds >= 1.99
			and is_equal_approx(stats.effective_dps, 1125.0), "DPS includes the reveal once and both phase clocks sum to the attempt")
	_place(b, 3.0)
	b._damage_boss(4499.0, false, 0.0)
	var paid := b._damage_boss(800.0, true, 0.0, false, "blade")
	t.check(b._state == Boss.TRANSITION and paid == 800.0 and b._boss_hp == 3701.0, "all 800 HP carry across the boundary")
	_advance(b, 140)
	b._damage_boss(4000.0, false, 0.0, false, "gun")
	t.check(reports.size() == 2 and reports[1].outcome == "victory" and reports[1].successful_attacks == 2
			and reports[1].boss_hp_at_death == null and reports[1].damage_dealt == 9000.0
			and b._victory_summary.successful_attacks == 2, "count the killing blow before reporting victory and omit overkill")
	_place(b, 2.6)
	b._damage_boss(4499.0, false, 105.0)
	t.check(b.press_action(&"riposte"), "an exposed core can be taken at 4,501")
	_advance(b, 44)
	t.check(b._riposting and b.get_state().phase == 2 and b._boss_hp == 4417.0,
			"the first 84 HP cross while the hand still holds the blade")
	_advance(b, 76)
	stats = b.attempt_stats()
	t.check(b._state == Boss.TRANSITION and b._boss_hp == 4291.0 and stats.staggers == 1
			and stats.ripostes == 1 and stats.successful_attacks == 1 and stats.successful_punishes == 1,
			"one stagger, one 210-point riposte, one successful attack, one converted opportunity")
	_place(b, 4.0)
	b.apply_test_damage_boss(4499.0)
	t.check(b.cast_ultra("annihilator"), "launch the five-hit Ultra before the threshold")
	_advance(b, 360)
	stats = b.attempt_stats()
	t.check(is_equal_approx(b._boss_hp, 4501.0 - 400.0 * 0.68) and stats.ultra_casts == 1
			and stats.successful_attacks == 1 and b._phase == 2, "even the later Ultra hits count in the reveal, one successful cast")
	_place(b, 2.6)
	t.check(reports.size() == 4 and reports[3].outcome == "restart" and b._boss_hp == 9000.0
			and b.attempt_stats().successful_attacks == 0 and b.attempt_stats().ultra_casts == 0, "retries retain history and reset counters")
	b._damage_boss(9001.0, true, 0.0, true, "blade")
	t.check(b._state == Boss.VICTORY and b._boss_hp == 0.0 and reports.size() == 5, "a lethal crossing cannot force a reveal or restore life")
	b.free()
	t.check(reports.size() == 5, "removing the result scene never reports the same attempt twice")

	b = _new(tree, 9000.0, Pace.make_belt("master"))
	_place(b, 2.6)
	b._damage_boss(4499.0, false, 105.0)
	t.check(b.press_action(&"riposte"), "Supernova is available just above half health")
	_advance(b, 120)
	stats = b.attempt_stats()
	t.check(b._state == Boss.TRANSITION and b._boss_hp == 4251.0 and stats.ripostes == 1
			and stats.successful_attacks == 1 and b._loadout.cooldowns.has("supernova"),
			"both parts of the riposte and the 40-point passive cross together, once")
	b.free()

	b = _new(tree, 6300.0)
	b.skip_intro()
	b.apply_test_damage_boss(3151.0)
	t.check(b._state == Boss.TRANSITION and b._boss_hp == 3149.0, "a configured 6,300 HP encounter carries across 3,150")
	_place(b, 2.6, true)
	t.check(b._boss_hp == 3150.0 and b.attempt_stats().phase_1_seconds == 0.0, "the optional practice start uses the same derived threshold")
	b._damage_boss(1.0, false, 101.0)
	b._damage_boss(50.0, false, 0.0, false, "blade")
	b._damage_boss(50.0, false, 0.0, false, "blade")
	stats = b.attempt_stats()
	t.check(stats.successful_attacks == 2 and stats.successful_punishes == 1 and stats.average_punish_interval == null
			and b._boss_hp == 3029.0, "two strikes share one stagger opening and the unchanged 1.2 damage multiplier")
	_advance(b, 300)
	b.force_attack(&"overhead")
	b._player.position = Vector3.BACK * 9.0
	for i in 120:
		b.step(DT)
		if b._attacks.open():
			break
	b.step(DT)
	b._damage_boss(12.0, false, 0.0, false, "gun")
	stats = b.attempt_stats()
	t.check(stats.successful_attacks == 3 and stats.successful_punishes == 2
			and is_equal_approx(float(stats.average_punish_interval), stats.time_seconds - 130.0 * DT),
			"the interval measures the first hit in successive openings, including downtime")
	b.free()


## Keep all the existing damage values independently of the authored moves.
## A new tell or animation must still hit with the actual edge, only once.
static func edges(t: Fixture, b: Boss, hz: int) -> void:
	var original := {&"cleave":24, &"backhand":22, &"overhead":34, &"thrust":30,
		&"spin":26, &"leap":34, &"claw":19, &"retreat":22, &"dash":32}
	t.check(Rig.MOVES.size() >= 22 and Attacks.CRANE_DAMAGE == 12 and Attacks.SHOCKWAVE_DAMAGE == 18
			and Attacks.TIDAL_DAMAGE == 24 and Attacks.GUST_DAMAGE == 12, "22 different weapon actions and the original hazard damage")
	for kind: StringName in Rig.MOVES:
		var dt := 1.0 / hz
		var spec: Dictionary = Rig.MOVES[kind]
		_place(b, 2.6 if kind in [&"kick", &"snatch", &"claw", &"needle"] else 3.0)
		b.force_attack(kind)
		var hits := 0
		var early := false
		var turn := 0.0
		for frame in ceili(hz * (float(spec.hit) + 0.1)):
			var hp := b._player_hp
			var yaw := b._rig.rotation.y
			var locked := b._attacks.facing_locked()
			b.step(dt)
			if locked:
				turn = maxf(turn, absf(angle_difference(yaw, b._rig.rotation.y)))
			if hp > b._player_hp:
				hits += 1
				early = early or b._rig.move_clock() < float(spec.tell)
		var intended := float(original.get(kind, spec.damage))
		t.check(hits == 1 and not early and is_equal_approx(b._player_hp, 100.0 - intended)
				and (kind in [&"spin", &"reap"] or turn < 0.002),
				"%d Hz %s lands its %.0f with one committed hit, never during the draw" % [hz, kind, intended])

	for side: float in [-1.0, 1.0]:
		for action: StringName in [&"light", &"strong"]:
			_place(b, 2.6)
			b.force_attack(&"traverse", {"side":side})
			b.press_action(action)
			_advance(b, int(hz * 0.78), 1.0 / hz)
			var caught := action == &"light"
			t.check(b._attacks.parried == caught and b._boss_hp == b.maximum_health - (0 if caught else 80)
					and b.attempt_stats().successful_attacks == (0 if caught else 1),
					"%d Hz guard to side %d catches only crossing light steel (%s)" % [hz, side, action])


static func reactions(t: Fixture, b: Boss, hz: int) -> void:
	var replies := 0
	var interrupted := 0
	var escaped := 0
	var late := 0
	var fair := true
	for n in 24:
		_place(b, 5.9)
		b._director.rng.seed = n
		b._ai_cooldown = 0.15
		b._player_hp = 40.0
		b.ai_enabled = true
		var start := b._time
		fair = b.press_action(&"flask") and fair
		for frame in roundi(hz * 1.32):
			b.step(1.0 / hz)
			if b._director.last_reactive:
				fair = fair and b._time - start >= Boss.Director.REACTION_DELAY.x
		var answered := b._director._last_answer == &"drink"
		replies += int(answered)
		interrupted += int(answered and not b._drink_healed and b._damage_taken > 0.0)
		escaped += int(b._drink_healed and b._damage_taken == 0.0)
		late += int(answered and b._drink_healed)
	t.check(fair and replies > 3 and replies < 21 and interrupted > 0 and late > 0 and escaped > 0,
			"%d Hz 24 real tonics, %d delayed replies, %d interrupted, %d late, %d clean heals" % [hz, replies, interrupted, late, escaped])

	# Before the blade is raised, the attack is indistinguishable from
	# a normal tap. Give him time to see it, then hold it all the way.
	var stopped := 0
	var connected := 0
	var read_before_draw := false
	for seed_value in 16:
		_place(b, 2.9)
		b._director.rng.seed = seed_value
		b._ai_cooldown = 0.46
		b.ai_enabled = true
		b._strike_held = true
		var pressed := b.press_action(&"light")
		for i in ceili(hz * 1.55):
			b.step(1.0 / hz)
			if b._director._last_answer == &"charge" and float(i + 1) / hz < 0.28 + Boss.Director.REACTION_DELAY.x - 0.0001:
				read_before_draw = true
		b._strike_held = false
		stopped += int(pressed and b._director._last_answer == &"charge" and b._damage_taken > 0.0
				and is_zero_approx(b._damage_dealt) and not b._melee.busy())
		connected += int(b._damage_dealt >= 80.0)
	t.check(not read_before_draw and stopped > 0 and connected > 0,
			"%d Hz 16 held attacks, %d interrupted after the draw, %d connected" % [hz, stopped, connected])

	# The checked lunge advertises its second step. With identical footwork
	# an early roll ends inside the point, but a roll off the release is clean.
	for early: bool in [true, false]:
		_place(b, 4.5)
		b.force_attack(&"stutter", {"hold":0.34})
		var rolled := false
		for i in hz * 3:
			if not rolled and b._rig.move_clock() >= (0.50 if early else 1.08):
				b.set_test_move(Vector2.DOWN)
				rolled = b.press_action(&"dodge")
				b.set_test_move(Vector2.ZERO)
			b.step(1.0 / hz)
		t.check(rolled and b._player_hp == (70.0 if early else 100.0),
				"%d Hz broken step, %s backward roll" % [hz, "catch early" if early else "evade on release"])


## The same seed and position. Only the player's live actions differ.
## A real opener is selected by the director, including both subsequent
## decisions. No forced move, damage call or invulnerability in this test.
static func signature(t: Fixture, b: Boss, hz: int) -> void:
	var routes := {}
	var dt := 1.0 / hz
	for policy in 4:
		_place(b, 5.0, true)
		b.ai_enabled = true
		b._observe(DT)
		b._director._wing_time = b._time - 5.0
		b._director.rng.seed = 0
		b._next_attack()
		var a := b._attacks
		var chain: Array[StringName] = []
		var dodged := 0
		var punish := 0.0
		var turning := 0.0
		var hits := 0
		var skipped := false
		for frame in hz * 10:
			var was := b._player_hp
			var yaw := b._rig.rotation.y
			var blind_drop := a.signature_beat == 3 and a._blind
			b.step(dt)
			if blind_drop and a.is_busy():
				turning = maxf(turning, absf(angle_difference(yaw, b._rig.rotation.y)))
			if b._player_hp < was:
				hits += 1
			if a.signature_beat > chain.size():
				skipped = skipped or a.signature_beat != chain.size() + 1 or b._hud_view().signature_beat != a.signature_beat
				chain.append(a.attack)
			if a.signature_beat == 3 and a.open() and not a._chained:
				punish += dt
			if not a.is_busy() and b._combo_queue.is_empty():
				break
			if policy == 0:
				continue
			if a.signature_beat > dodged and a.is_move() and a.rig.move_clock() >= float(Rig.MOVES[a.attack].tell) + 0.01:
				var dir := Vector2.DOWN if a.attack != &"plummet" else Vector2.LEFT
				if (policy == 2 and a.signature_beat == 1) or (policy == 3 and a.signature_beat == 2):
					dir = Vector2(0.5, -0.8)
				dodged = a.signature_beat
				b.set_test_move(dir)
				b.press_action(&"dodge")
				b.set_test_move(Vector2.ZERO)
			for wave: Dictionary in a._shockwaves:
				var d := b._player.position.distance_to(wave.center) - float(wave.r)
				if not wave.hit and not wave.cleared and wave.wait < 0.17 and d > -0.2 and d < 4.3 and b._hop <= 0.0:
					b.press_action(&"jump")
			if punish > 0.0 and b._hop > 0.46 and not b._melee.busy():
				b.press_action(&"light")
		if chain.size() == 3:
			routes[chain[1]] = true
		var clean := b._player_hp == 100.0 and b._dodges == 3 and b._vaults == 1
		var punished := hits == 3 and b._player_hp <= 20.0
		t.check(not skipped and chain.size() == 3 and chain.front() == &"wing_cut" and chain.back() == &"plummet"
				and (punished if policy == 0 else clean) and turning < 0.002 and punish > 1.3
				and not b._director.available(&"signature"),
				"%d Hz Thirteenth Hour route %d, %s, %.0f HP, %.2f s recovery" % [hz, policy, chain, b._player_hp, punish])
	t.check(routes.size() >= 2, "%d Hz the escape changes the middle stroke" % hz)
	_place(b, 4.5, true)
	b.ai_enabled = true
	b._observe(DT)
	b._director._wing_time = b._time - 5.0
	b._director.rng.seed = 0
	b._next_attack()
	var started := b._attacks.signature_beat == 1
	_advance(b, int(hz * 0.45), dt)
	b._damage_boss(1.0, false, Boss.POISE_MAX)
	_advance(b, hz * 2, dt)
	t.check(started and b._stagger > 0.0 and not b._attacks.is_busy() and b._director.signature == 0
			and b._combo_queue.is_empty() and b._player_hp == 100.0, "%d Hz poise break stops the whole signature" % hz)


static func feints(t: Fixture, b: Boss, hz: int) -> void:
	var dt := 1.0 / hz
	var draws := []
	var turns := []
	for kind: StringName in [&"overhead", &"false_hour"]:
		_place(b, 4.0)
		b.force_attack(kind)
		_advance(b, roundi(hz * 0.54), dt)
		draws.append(b._rig._now.aim)
		_advance(b, roundi(hz * 0.32), dt)
		turns.append(b._rig._now.aim)
	t.check((draws[0] as Vector3).distance_to(draws[1]) < 0.01 and (turns[0] as Vector3).distance_to(turns[1]) > 0.42,
			"%d Hz a shared overhead draw separates before the sweep is live" % hz)

	_place(b, 4.0)
	b.force_attack(&"overhead")
	var d := b._director
	d.started(&"overhead", false, false, false, {"cancel":0.32})
	d.memory.see(b._time, &"swing")
	b.ai_enabled = true
	var first_step := false
	for frame in hz * 2:
		b.step(dt)
		if not b._attacks.is_busy() and b._time < d.sidestep_until:
			first_step = true
		if first_step and b._attacks.is_busy():
			break
	t.check(first_step and b._player_hp == 100.0 and b._rig.position.length() > 1.1
			and b._attacks.attack in [&"thrust", &"flick"] and not d.available(&"evade"),
			"%d Hz he abandons an unplanted draw, physically slips and returns with a new tell" % hz)


static func framing(t: Fixture, b: Boss, hz: int) -> void:
	for kind: StringName in [&"wing_cut", &"plummet", &"false_hour"]:
		var clearance := 1.0
		var dial := 1.0
		for gap: float in [2.6, 5.0, 9.5]:
			_place(b, gap, true)
			b._update_camera(0.0)
			_advance(b, hz, 1.0 / hz)
			b.force_attack(kind, {"hold":0.24 if kind == &"plummet" else 0.0})
			var camera := b.camera()
			var height := camera.get_viewport().get_visible_rect().size.y
			for frame in hz * 2:
				b.step(1.0 / hz)
				if b._attacks.stage != &"telegraph":
					break
				if b._rig.move_clock() < 0.10:
					continue
				for point: Vector3 in [b._rig.head_position() + Vector3.UP * 0.75, b._rig.blade_segment()[1]]:
					clearance = minf(clearance, camera.unproject_position(point).y / height)
				dial = minf(dial, camera.unproject_position(b._rig.core_position()).y / height)
		t.check(clearance > 0.02 and dial > 0.13,
				"%d Hz %s keeps the mask, tip and dial in shot at three distances (%.1f%% margin)" % [hz, kind, clearance * 100.0])
