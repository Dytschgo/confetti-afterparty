extends SceneTree
## Seeded checks of the real decision system. Include one reference duel
## for pacing. Use boss_pace separately for distributions and win rates.
const Fixture = preload("res://verify/focused/fixture.gd")
const Pace = preload("res://verify/focused/boss_pace.gd")
const Boss = preload("res://game/factory/boss/boss_scene.gd")
const Director = Boss.Director
const Rig = Boss.Rig
const Attacks = Boss.Attacks
const Trials = preload("res://verify/fixtures/proprietor_trials.gd")
var t := Fixture.new("boss-decisions")
var frame_rates: Array[int] = [30, 60, 120]


func _initialize() -> void:
	_run.call_deferred()


func _survey(d: Director, seconds: float, health: float, gap: float,
		velocity := Vector3.ZERO, boss := Vector3.ZERO, facing := Vector3.BACK) -> void:
	d.survey(seconds, 1.0 / 60.0, health, health <= Boss.PHASE_RATIO, boss, facing, boss + Vector3.BACK * gap, velocity)


func _run() -> void:
	_plans()
	_awareness()
	_habits()
	_responses()
	var wake := _pursuit()
	var b := Boss.new()
	var low := Fixture.arg("detail", "low") == "low"
	b.configure(0, low, low)
	b.set_audio_preferences(0.0, 0.0, 0.0, true)
	b.ai_enabled = false
	root.add_child(b)
	b.set_process(false)
	for hz in frame_rates:
		_commitments(b, hz)
		_movement(b, hz)
		_chrono(b, hz)
		if not wake.is_empty():
			_ring(b, hz, wake)
		Trials.reactions(t, b, hz)
		Trials.signature(t, b, hz)
		Trials.feints(t, b, hz)
		Trials.framing(t, b, hz)
	_pressure_changes(b)
	_ranged_approach(b)
	_live(b)
	_chimes(b)
	_riposte_lesson(b)
	b.free()
	if DisplayServer.get_name() == "headless":
		_reference_duel()
	var out := Fixture.arg("out")
	if out and DisplayServer.get_name() != "headless":
		await _pictures(low, out)
	t.finish(self)


func _reference_duel() -> void:
	var p: Dictionary = Pace.PROFILES.expert
	var driver: Dictionary = p.driver
	var duel := Pace.fight(self, p.kit, 0, driver.miss, driver.late, driver.greed, false, {}, p.shots, "expert")
	t.check(duel.won and not duel.half and not duel.second_try and is_equal_approx(duel.damage_dealt, Boss.BOSS_MAX_HP)
			and duel.phase_1_seconds > 0 and duel.phase_2_seconds > 0 and duel.signature_chains > 0,
			"the equipped reference player wins both phases and faces the Thirteenth Hour")
	t.check(duel.time_seconds >= 240.0 and duel.time_seconds <= 360.0
			and is_equal_approx(duel.effective_dps * duel.time_seconds, duel.damage_dealt)
			and is_equal_approx(duel.phase_1_seconds + duel.phase_2_seconds, duel.time_seconds),
			"four to six minutes including downtime (%.2f s, %.2f DPS)" % [duel.time_seconds, duel.effective_dps])
	t.check(duel.successful_attacks > duel.successful_punishes and duel.successful_punishes >= 2
			and duel.average_punish_interval > 0.0 and duel.staggers >= duel.ripostes and duel.ripostes > 0
			and duel.ultra_casts == duel.casts and duel.casts > 0 and duel.boss_hp_at_death == null,
			"victory records actual Ultras, ripostes and distinct openings in a full fight")


func _fresh(b: Boss, gap: float) -> void:
	b.ai_enabled = false
	b._start_attempt(false)
	b.skip_intro()
	b._player.position = Vector3.BACK * gap
	b.set_test_move(Vector2.ZERO)
	b.step(1.0 / 60.0)
	b._director.rng.seed = 6765


func _chimes(b: Boss) -> void:
	_fresh(b, 4.0)
	var notes: Array[StringName] = []
	var record := func(id: StringName, _at: Vector3) -> void:
		if id in [&"chime_high", &"chime_low"]:
			notes.append(id)
	b._attacks.cue.connect(record)
	b.force_attack(&"overhead", {"hold":0.44, "chime":true})
	for i in 18:
		b.step(1.0 / 60.0)
	t.check(notes == [&"chime_high"] and b._hud_view().windup > 0.0, "first bell and the visible windup share an onset")
	b._begin_stagger()
	for i in 12:
		b.step(1.0 / 60.0)
	t.check(notes.size() == 1 and not b._hud_view().has("windup"), "no false second bell or reticle after an interruption")
	_fresh(b, 4.0)
	notes.clear()
	b.force_attack(&"overhead", {"hold":0.44, "chime":true})
	for i in 76:
		b.step(1.0 / 60.0)
	t.check(notes == [&"chime_high", &"chime_low"] and b._attacks.stage == &"telegraph"
			and b._hud_view().windup > 0.90 and b._hud_view().planted, "two bells, one held direction, a full tell")
	b._attacks.cue.disconnect(record)


func _riposte_lesson(b: Boss) -> void:
	_fresh(b, 6.0)
	b.force_attack(&"thrust")
	b.step(1.0 / 60.0)
	t.check(not b._hud_view().teach_switch, "no weapon lesson over an attack warning")
	b._damage_boss(1.0, false, 100.0)
	t.check(Boss.Hud.prompt(b._hud_view()) == [["", "Move closer to the core"]], "the first break invites a closer look")
	b._player.position = Vector3.FORWARD * 2.6
	t.check(Boss.Hud.prompt(b._hud_view()) == [["", "Move in front of him"]], "a player behind him gets a direction")
	b._player.position = Vector3.BACK * 2.6
	t.check(Boss.Hud.prompt(b._hud_view()) == [["LMB", "Riposte"]], "only the critical action appears in reach")
	b._ads = true
	t.check(Boss.Hud.prompt(b._hud_view()) == [["E", "Riposte"]] and b.press_action(&"riposte"),
			"the prompt while aiming triggers the riposte without spending a shot")
	t.check(Boss.Hud.prompt(b._hud_view()).is_empty(), "the spent critical opening offers no second prompt")


func _pictures(low: bool, out: String) -> void:
	var b := Boss.new()
	b.configure(80 * Boss.TICKET_PIECES, low, low)
	b.bring_belt(Pace.make_belt("partial"))
	b.set_audio_preferences(0.0, 0.0, 0.0, true)
	root.add_child(b)
	b.set_process(false)
	for pose in ["point", "pair", "free", "chime", "kneel", "lesson"]:
		_fresh(b, 8.0 if pose in ["point", "free"] else 2.6 if pose in ["kneel", "lesson"] else 4.6)
		if pose in ["chime", "lesson"]:
			b.apply_test_damage_boss(0.5 * Boss.BOSS_MAX_HP)
			for i in 130:
				b.step(1.0 / 60.0)
			b.apply_test_damage_boss(0.26 * Boss.BOSS_MAX_HP)
			for i in 96:
				b.step(1.0 / 60.0)
		b._audio.stop_all()
		b._update_camera(0.0)
		match pose:
			"point":
				b._damage_boss(40.0, false, 40.0)
				b.force_attack(&"thrust")
			"free":
				b.press_action(&"lock")
				b._ads = true
				b.force_attack(&"thrust")
			"pair":
				b.force_attack(&"cleave", {"chained":true})
				b._combo_queue.append(b._director._beat(&"backhand"))
			"chime": b.force_attack(&"overhead", {"chime":true, "hold":0.44})
			"kneel": b._damage_boss(100.0, false, 100.0)
			"lesson":
				b._player_hp = 1.0
				b.force_attack(&"overhead", {"chime":true, "hold":0.44})
		for i in (360 if pose == "lesson" else 71 if pose == "chime" else 45):
			b.step(1.0 / 60.0)
		if pose == "free":
			var v := b._hud_view()
			t.check(not v.lock_visible and v.has("windup") and not v.teach_switch, "only the clock remains while free aiming")
		if pose == "lesson":
			t.check(b.hud()._menu_advice.is_visible_in_tree(), "the last strike has a visible lesson")
		if pose == "kneel":
			t.check(b._hud_view().riposte_ready and b._stagger > 2.5, "the critical opening is reachable from the front")
		await RenderingServer.frame_post_draw
		t.check(root.get_texture().get_image().save_png(out.path_join(pose + ".png")) == OK, "capture " + pose)
	b.free()


func _plans() -> void:
	t.check(Director.pressure(0.651) == Director.Band.OPENING and Director.pressure(0.65) == Director.Band.DUEL
			and Director.pressure(0.301) == Director.Band.DUEL and Director.pressure(0.30) == Director.Band.LAST_CHIME,
			"two inclusive health thresholds independent of the wing reveal")
	for ratio in [0.9, 0.60, 0.40, 0.22]:
		var d := Director.new()
		d.rng.seed = 8340
		var pool := {}
		var links := 0
		var longest := 0
		var routes := {}
		var chimes := 0
		var clean := true
		var last_chime := -INF
		for i in 900:
			var gap: float = [2.7, 3.6, 4.5, 7.4, 8.2, 12.0][i % 6]
			_survey(d, i * 3.4, ratio, gap)
			var plan := d.plan()
			if plan.is_empty():
				continue
			# No move is preselected for the next beat. Simulate a fresh
			# survey before asking the same director that drives the scene.
			clean = clean and plan.size() == 1 and not (d.last_opener == d.previous_opener and plan[0].kind == d.last_opener)
			var beat: Dictionary = plan[0]
			var j := 0
			while not beat.is_empty() and j < 5:
				var kind: StringName = beat.kind
				var opts: Dictionary = beat.opts
				clean = clean and d.available(kind)
				if j == 0:
					if gap > 9.0:
						clean = clean and kind in [&"cranes", &"dash", &"leap", &"tidal", &"plummet", &"wing_cut", &"impale"]
					if gap < 4.0:
						clean = clean and kind not in [&"cranes", &"leap", &"dash", &"impale"]
				elif d.last_attack == &"flick":
					routes[kind] = true
				pool[kind] = true
				if opts.chime:
					chimes += 1
					clean = clean and d.time - last_chime >= Director.CHIME_REST and opts.hold >= 0.4
					last_chime = d.time
				var tell: float = Rig.MOVES[kind].tell if Rig.MOVES.has(kind) else Attacks.TELEGRAPH[kind]
				clean = clean and tell * opts.tempo >= Director.MIN_TELL[d.band] - 0.001
				d.started(kind, j > 0, opts.chime, false, opts)
				j += 1
				longest = maxi(longest, j)
				clean = clean and d.depth == j and d.second_beat == (j > 1)
				_survey(d, i * 3.4 + j * 0.66, ratio, 3.5 if i % 3 else 7.8)
				beat = d.follow_up() if opts.link else {}
				d.finished(kind)
				links += int(not beat.is_empty())
			var extra := 0.30 if j >= 3 or d.last_attack in Director.LONG_REST else 0.14 if j > 1 else 0.0
			clean = clean and d.rest() >= Director.REST[d.band].x + extra
		t.check(clean, "readable wind-ups, range, no third repeat, cooldowns and whole recovery at %.0f%%" % (ratio * 100))
		t.check(links > 80 and longest == (4 if ratio <= Boss.PHASE_RATIO else 3) and routes.size() >= 3
				and (chimes > 0) == (ratio <= 0.30), "%.0f%% • %d links, %d flick branches, depth %d, %d clock strikes"
				% [ratio * 100, links, routes.size(), longest, chimes])
		t.check(pool.size() >= 13 and pool.has(&"dash") == (ratio <= Boss.PHASE_RATIO)
				and pool.has(&"wing_cut") == (ratio <= Boss.PHASE_RATIO) and pool.has(&"plummet") == (ratio <= Boss.PHASE_RATIO)
				and pool.has(&"gust") == (ratio <= Boss.PHASE_RATIO) and pool.has(&"tidal") == (ratio <= Boss.PHASE_RATIO),
				"only use the wings once they exist")
	var d := Director.new()
	_survey(d, 100.0, 0.24, 5.0, Vector3.ZERO, Vector3(0, 0, 18.0))
	var cornered := true
	for i in 500:
		var plan := d.plan()
		cornered = cornered and plan.size() == 1 and not plan[0].opts.link and plan[0].kind not in [&"dash", &"leap", &"tidal", &"wing_cut", &"impale", &"plummet"]
	t.check(cornered and not d.can_follow(&"cleave"), "give a player at the wall a path back inside")
	_survey(d, 101.0, 0.6, 2.8)
	d.glove = false
	var broken := true
	for i in 300:
		broken = broken and d.opener() not in [&"claw", &"snatch"]
	t.check(broken, "do not plan an attack with a broken claw")
	_survey(d, 102.0, 0.6, 20.0)
	t.check(d.plan().is_empty() and d.footwork(Vector3.ZERO, 1.0).z > 5.0, "close a very long gap on foot")


func _pursuit() -> Dictionary:
	var d := Director.new()
	d.rng.seed = 170
	for i in 100:
		_survey(d, i / 60.0, 0.9, 11.0, Vector3.BACK * 4.0)
	d.cooldowns[&"cranes"] = d.time + 8.0
	var ordinary := d.plan()
	d.started(&"thrust", false, false)
	d.finished(&"thrust")
	d.started(&"thrust", false, false)
	d.finished(&"thrust")
	var plan := d.plan()
	if not t.check(ordinary.size() == 1 and not ordinary[0].opts.has("wake")
			and plan.size() == 1 and plan[0].kind == &"leap" and plan[0].opts.get("wake", false)
			and plan[0].opts.hold >= 0.2, "only a sustained retreat after two misses gets the slower violet leap"):
		return {}
	d.started(&"leap", false, false, true)
	d.time += 8.0
	t.check(d.available(&"leap") and not d.available(&"wake"), "a second leap can be ready before its ring")
	return plan[0].opts


func _ring(b: Boss, hz: int, opts: Dictionary) -> void:
	for jump in [false, true]:
		_fresh(b, 10.0)
		b.force_attack(&"leap", opts)
		b.set_test_move(Vector2.RIGHT, true)
		var flashed := false
		var warned := 0.0
		var jumped := false
		for i in (4 * hz):
			b.step(1.0 / hz)
			flashed = flashed or b._rig.omen > 0.5
			if b._attacks._shockwaves.is_empty():
				continue
			b.set_test_move(Vector2.ZERO)
			var wave: Dictionary = b._attacks._shockwaves[0]
			if wave.wait > 0.0:
				warned += 1.0 / hz
			elif jump and not jumped and b._player.position.distance_to(wave.center) - wave.r < 3.0:
				jumped = b.press_action(&"jump")
			if wave.cleared or wave.hit:
				break
		var answered := b._player_hp == 100.0 and jumped and b._vaults == 1
		var caught: bool = b._player_hp == 100.0 - Attacks.SHOCKWAVE_DAMAGE and b._last_blow.get("source") == &"shockwave"
		t.check(flashed and warned >= 0.60 and (answered if jump else caught),
				"%d Hz • violet leap, %.2f s on the ground, %s" % [hz, warned, "clean jump" if jump else "one wave hit"])


func _awareness() -> void:
	var d := Director.new()
	d.rng.seed = 1222
	for i in 70:
		_survey(d, i / 60.0, 0.42, 4.2, Vector3.RIGHT * 7)
	var leads := 0
	var bounded := true
	var spins := 0
	for i in 1000:
		var guess := d.prediction(&"thrust")
		if guess.length() > 0.0:
			leads += 1
			bounded = bounded and guess.length() <= Director.MAX_LEAD + 0.001 and guess.x > 0.0
		spins += int(d.opener() == &"spin")
	t.check(leads >= 200 and leads <= 300 and bounded, "%d small leads per 1,000 predictable paths" % leads)
	_survey(d, 2.0, 0.42, 4.2, Vector3.LEFT * 7)
	var fresh := true
	for i in 100:
		fresh = fresh and d.prediction(&"leap") == Vector3.ZERO
	t.check(fresh, "a reversal invalidates the old heading")
	var still := 0
	for i in 240:
		_survey(d, 2.0 + i / 60.0, 0.42, 4.2)
	for i in 1000:
		still += int(d.opener() == &"spin")
	t.check(spins > still * 2, "an orbit invites a sweep, but standing still does not")
	var before := 0
	var after := 0
	for i in 1000:
		before += int(d.opener() == &"cleave")
	d.started(&"cleave", false, false)
	d.finished(&"cleave")
	d.started(&"cleave", false, false)
	d.finished(&"cleave")
	d.started(&"backhand", false, false)
	d.started(&"thrust", false, false)
	for i in 1000:
		after += int(d.opener() == &"cleave")
	t.check(after < before * 0.5, "two misses change the approach beyond the ordinary recent-move penalty")
	d.started(&"cleave", false, false)
	d.landed(&"cleave")
	t.check(not d.misses.has(&"cleave") and not d.can_follow(&"backhand"), "a hit ends the string and clears that miss history")
	d.started(&"leap", false, false)
	t.check(not d.available(&"leap") and not d.can_follow(&"leap"), "a move on cooldown cannot appear as a follow-up")


func _habits() -> void:
	for sign_x: float in [-1.0, 1.0]:
		var d := Director.new()
		d.rng.seed = 5331
		var sweep := &"spin" if sign_x < 0.0 else &"reap"
		var other := &"reap" if sign_x < 0.0 else &"spin"
		for i in 2:
			_survey(d, float(i), 0.60, 3.4)
			d.observe(&"", false, false, false, INF, Vector3.RIGHT * sign_x, true)
			_survey(d, i + 0.17, 0.60, 3.4)
			t.check(d.memory.repeated_side(d.time) == 0.0, "a roll is unread during recognition, side %d" % sign_x)
			_survey(d, i + 0.22, 0.60, 3.4)
		var expected := 0
		var contrary := 0
		var held := 0
		for trial in 500:
			var opener := d.opener()
			expected += int(opener == sweep)
			contrary += int(opener == other)
			held += int(d._hold_for(&"overhead", true) > 0.0)
		t.check(expected > 2 * contrary and contrary > 0 and held > 220 and held < 390,
				"repeated early rolls bias %s over %s (%d vs %d), with %d delayed returns" % [sweep, other, expected, contrary, held])
		d.interrupt()
		t.check(d.memory.repeated_side(d.time) != 0.0, "a poise break interrupts the answer but preserves the observed habit")
		_survey(d, 10.0, 0.5, 3.4)
		t.check(d.memory.repeated_side(d.time) == 0.0, "an old side habit ceases to bias the next exchange")


func _responses() -> void:
	for action: StringName in [&"drink", &"reload", &"charge", &"flurry", &"volley", &"rolls"]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 217
		var count := 0
		var correct := true
		for sample in 350:
			var d := Director.new()
			d.rng.seed = rng.randi()
			var gap := 3.6 if action == &"flurry" else 7.0
			# Exactly one eligible event per sample, including the second
			# rapid retreat. A third and fourth roll would each be new bait.
			for i in (2 if action == &"rolls" else 4):
				_survey(d, i * 0.26, 0.28, gap)
				d.observe(action if action in [&"drink", &"reload", &"charge"] else &"",
						action == &"flurry", action == &"volley", action == &"rolls", 0.0)
				if is_finite(d.answer_at):
					break
			if not is_finite(d.answer_at):
				continue
			count += 1
			var due := d.answer_at
			correct = correct and d.plan().is_empty()
			if count % 2:
				_survey(d, due, 0.28, gap, Vector3.ZERO, Vector3.ZERO, Vector3.FORWARD)
				correct = correct and d.answer() == &"" and d.notice_after == 0.0
				continue
			_survey(d, due, 0.28, gap)
			var plan := d.plan()
			if action == &"volley":
				correct = correct and plan.is_empty() and d.sidestep_until > due and absf(d.footwork(Vector3.ZERO, 1.0).x) > 2.0
			else:
				var expected := [&"retreat", &"traverse"] if action == &"flurry" else [&"stutter"] if action == &"rolls" else [&"thrust", &"impale", &"intercept"]
				correct = correct and plan.size() == 1 and plan[0].kind in expected and not plan[0].opts.link
			correct = correct and d.last_reactive and d.prediction(&"thrust") == Vector3.ZERO
		t.check(correct and count > 194 and count < 318, "one baitable response to %s (%d/350)" % [action, count])


func _commitments(b: Boss, hz: int) -> void:
	var dt := 1.0 / hz
	for kind: StringName in [&"thrust", &"leap", &"dash", &"overhead"]:
		_fresh(b, 7.0 if kind != &"overhead" else 3.6)
		b.force_attack(kind, {"hold":0.30, "lead":Vector3.RIGHT * 0.60})
		var a := b._attacks
		var elapsed := 0.0
		while not a.facing_locked() and elapsed < 1.3:
			b.step(dt)
			elapsed += dt
		var planted := b._rig.rotation.y
		var reach := b._rig.reach
		var pull := b._rig.tuck
		var mark := a._dv.size()
		b._player.position = Vector3(-6, 0, 1.0)
		var stable := a.stage == &"telegraph" and mark > 0
		while a.is_busy() and elapsed < 4.0:
			b.step(dt)
			elapsed += dt
			if a.stage in [&"telegraph", &"active"]:
				stable = stable and absf(angle_difference(planted, b._rig.rotation.y)) < 0.001
				stable = stable and is_equal_approx(b._rig.reach, reach) and is_equal_approx(b._rig.tuck, pull)
		t.check(stable and b._player_hp == 100.0 and not a.is_busy() and a._dv.is_empty(),
				"%d Hz • plant %s, retain heading and reach, clear its mark, miss a sidestep" % [hz, kind])
	_fresh(b, 3.1)
	b._boss_hp = 0.58 * Boss.BOSS_MAX_HP
	b._ai_cooldown = 0.0
	b._observe(dt)
	b._director.started(&"cleave", false, false)
	b._combo_queue.append(b._director._beat(&"backhand"))
	b._attacks.begin_attack(&"cleave", 1, b._player.position, {"chained":true})
	b.ai_enabled = true
	var time := 0.0
	var recovering := 0.0
	var free := true
	while b._attacks.is_busy() and time < 3.0:
		b.step(dt)
		time += dt
		if b._attacks.open():
			recovering += dt
		free = free and b._director.answer_at == INF
	t.check(b._player_hp < 100.0 and b._combo_queue.is_empty() and recovering >= 0.80 and b._ai_cooldown >= Director.REST[Director.Band.DUEL].x + 0.23 and free,
			"%d Hz • a real first hit restores the full animation and a break before the next decision" % hz)
	b.ai_enabled = false


## Use the live movement controller. A held direction alone cannot create
## a lead. It takes sustained, visible travel and a change of course beats it.
func _movement(b: Boss, hz: int) -> void:
	_fresh(b, 8.0)
	b.apply_test_damage_boss(0.39 * Boss.BOSS_MAX_HP)
	b._ai_cooldown = 6.0
	b.ai_enabled = true
	var dt := 1.0 / hz
	b.set_test_move(Vector2.RIGHT)
	var short := true
	for i in ceili(0.72 * hz):
		b.step(dt)
		if i * dt < 0.38:
			short = short and b._director.prediction(&"thrust").is_zero_approx()
	var guesses := 0
	var valid := b._vel.length() > 2.0
	for i in 256:
		var guess := b._director.prediction(&"thrust")
		if not guess.is_zero_approx():
			guesses += 1
			valid = valid and guess.dot(b._vel) > 0.0 and guess.length() <= Director.MAX_LEAD + 0.001
	t.check(short and valid and guesses >= 35 and guesses <= 95,
			"%d Hz • a sustained strafe invites an occasional lead in the direction of travel" % hz)
	var old := b._vel
	b.set_test_move(Vector2.LEFT)
	for i in ceili(0.32 * hz):
		b.step(dt)
	var clear := b._vel.dot(old) < 0.0
	for i in 100:
		clear = clear and b._director.prediction(&"leap").is_zero_approx()
	t.check(clear, "%d Hz • a real reversal removes that lead" % hz)
	_fresh(b, 3.6)
	b.apply_test_damage_boss(0.39 * Boss.BOSS_MAX_HP)
	b._director.started(&"cleave", false, false)
	b._combo_queue.append(b._director._beat(&"backhand"))
	b._attacks.begin_attack(&"cleave", 1, b._player.position, {"chained":true})
	b.ai_enabled = true
	for i in (3 * hz):
		b.step(dt)
		if b._attacks.facing_locked():
			break
	b._player.position = b._rig.position - b._rig.global_basis.z * 4.0
	for i in (2 * hz):
		b.step(dt)
		if not b._attacks.is_busy():
			break
	t.check(b._player_hp == 100.0 and b._combo_queue.is_empty() and b._ai_cooldown >= Director.REST[Director.Band.DUEL].x + 0.35
			and not b._director.second_beat, "%d Hz • getting behind a missed opener cancels its return cut" % hz)
	b.ai_enabled = false
	_fresh(b, Boss.Arena.WALK_RADIUS)
	b._rig.position = Vector3.BACK * 13.0
	b.force_attack(&"leap")
	var farthest := 0.0
	for i in (4 * hz):
		b.step(dt)
		farthest = maxf(farthest, b._rig.position.length())
		if not b._attacks.is_busy():
			break
	t.check(is_equal_approx(farthest, Boss.Arena.BOSS_RADIUS)
			and b._player.position.distance_to(b._rig.position) > 4.0,
			"%d Hz • a committed leap uses the walking boundary and leaves the rim clear" % hz)


func _chrono(b: Boss, hz: int) -> void:
	_fresh(b, 9.0)
	var dt := 1.0 / hz
	if not b.cast_ultra("chrono_singularity"):
		t.check(false, "launch Chrono Singularity")
		return
	var a := b._attacks
	# The vortex consumes existing hazards on its first impact. Measure a
	# new wave after that event, while the slow is still active.
	a._spawn_shockwave(Vector3.ZERO, 2.0)
	for i in (hz * 3):
		b.step(dt)
		if b._ultra_slow and a._shockwaves.is_empty():
			break
	t.check(b._ultra_slow and a._shockwaves.is_empty(), "%d Hz • Chrono swallows an earlier wave" % hz)
	b.force_attack(&"overhead")
	a._spawn_shockwave(Vector3.ZERO, 8.0)
	a._add_confetti(Vector3(0, 1, 6), Vector3.RIGHT * 6.0, 1.0, 0)
	for i in roundi(0.1 * hz):
		b.step(dt)
	var radius := float(a._shockwaves[0].r) if not a._shockwaves.is_empty() else 0.0
	var shot := a._c_pos[0].x if not a._c_pos.is_empty() else 0.0
	var synced := b._ultra_slow and is_equal_approx(b._rig.move_time, Boss.CHRONO_RATE * 0.1)
	synced = synced and is_equal_approx(radius, 1.0 + 0.8 * Boss.CHRONO_RATE) and is_equal_approx(shot, 0.6)
	t.check(synced, "%d Hz • Chrono slows the blade (%.3f s) and ring (%.3f m) and leaves Nick's shot (%.3f m) alone"
			% [hz, b._rig.move_time, radius, shot])
	for i in (hz * 3):
		b.step(dt)
		if not b._ultra_slow:
			break
	var at := b._rig.move_time
	b.step(dt)
	t.check(not b._ultra_slow and is_equal_approx(b._rig.move_time - at, dt), "%d Hz • the slow ends cleanly" % hz)


func _pressure_changes(b: Boss) -> void:
	_fresh(b, 5.0)
	for band in [Director.Band.DUEL, Director.Band.LAST_CHIME]:
		if band == Director.Band.LAST_CHIME:
			b.apply_test_damage_boss(0.21 * Boss.BOSS_MAX_HP)
			for i in 150:
				b.step(1.0 / 60.0)
			t.check(b._phase == 2 and not b._hud_view().teach_switch, "the wing reveal cannot replay the weapon lesson")
		b._ai_cooldown = 4.0
		b.force_attack(&"thrust", {"hold":0.17, "tempo":1.14})
		b.ai_enabled = true
		for i in 18:
			b.step(1.0 / 60.0)
		var clock := b._rig.move_time
		b.apply_test_damage_boss(Boss.BOSS_MAX_HP * (0.36 if band == Director.Band.DUEL else 0.15))
		b.step(1.0 / 60.0)
		t.check(b._director.band == band and b._attacks.attack == &"thrust" and b._attacks.stage == &"telegraph"
				and is_equal_approx(b._rig.move_time - clock, 1.0 / (60.0 * 1.14))
				and is_equal_approx(b._attacks._hold, 0.17),
				"band %d changes the next decision without changing a current wind-up" % band)
		b.ai_enabled = false


## Unlike the melee-oriented pace profiles, this driver stays at range
## until the first decision, then changes course during the wind-up.
func _ranged_approach(b: Boss) -> void:
	var attempts := 0
	var led := 0
	var locked := true
	for trial in 36:
		_fresh(b, 9.0)
		b.apply_test_damage_boss(0.375 * Boss.BOSS_MAX_HP)
		b._director.rng.seed = 2800 + trial
		b._ai_cooldown = 0.75
		b.ai_enabled = true
		b.set_test_move(Vector2.RIGHT)
		for i in 60:
			b.step(1.0 / 60.0)
			if b._attacks.is_busy():
				break
		var offset := b._attacks.aim_offset
		if b._attacks.attack not in [&"thrust", &"leap", &"stutter", &"impale"]:
			locked = locked and offset.is_zero_approx()
			continue
		attempts += 1
		if offset.is_zero_approx():
			continue
		led += 1
		locked = locked and offset.dot(b._vel) > 0.0 and offset.length() <= Director.MAX_LEAD + 0.001
		b.set_test_move(Vector2.LEFT)
		for i in 22:
			b.step(1.0 / 60.0)
		locked = locked and b._vel.dot(offset) < 0.0 and b._attacks.aim_offset == offset
	b.ai_enabled = false
	t.check(attempts >= 15 and led > 0 and led < attempts / 2 and locked,
			"ranged approach • %d/%d directed attacks led the strafe, no correction on reversal" % [led, attempts])


func _live(b: Boss) -> void:
	_fresh(b, 6.0)
	b._boss_hp = 0.60 * Boss.BOSS_MAX_HP
	b._ai_cooldown = 0.0
	b.force_attack(&"overhead")
	var ignored := true
	var interval := 0.0
	while b.attacks().is_busy() and interval < 3.0:
		b._reloading = false
		b._observe(0.0)
		b._reloading = true
		b._observe(0.0)
		b._reloading = false
		ignored = ignored and b._director.answer_at == INF and b._attacks.attack == &"overhead"
		b.step(1.0 / 60.0)
		interval += 1.0 / 60.0
	t.check(ignored and interval >= 2.44, "visible reloads cannot interrupt a committed attack or its recovery")
	b._ai_cooldown = 0.0
	for i in 100:
		b._drink = 0.0
		b._observe(0.0)
		b._drink = 0.50
		b._observe(0.0)
		if is_finite(b._director.answer_at):
			break
	var pending := b._director.answer_at
	b._begin_stagger()
	t.check(is_finite(pending) and b._director.answer_at == INF, "a stagger discards a pending response")
	_fresh(b, 3.0)
	b._director.started(&"cleave", false, false)
	var landed := b._hurt_from_attack(24.0, &"cleave")
	var hp := b._player_hp
	for i in 43:
		b.step(1.0 / 60.0)
	t.check(landed and not b._hurt_from_attack(14.0, &"shockwave") and b._player_hp == hp,
			"the same mistake cannot cost another hit as the stagger ends")
	for i in 18:
		b.step(1.0 / 60.0)
	t.check(b._hurt_from_attack(14.0, &"shockwave"), "the safety window expires")
	b._director.started(&"leap", false, false)
	b._director.notice_after = 1000.0
	_fresh(b, 6.0)
	t.check(b._director.cooldowns.is_empty() and b._director.misses.is_empty() and b._director.notice_after == 0.0
			and b._director.band == Director.Band.OPENING, "no cross-attempt memory or punishments")
