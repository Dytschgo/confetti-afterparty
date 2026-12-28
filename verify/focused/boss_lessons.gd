extends SceneTree
## What the fight tells a first-time player is true: the lock and its label
## always agree, a lost Proprietor is found again at once, and every defeat
## names the blow and an answer that really leaves Nick whole.
const Fixture = preload("res://verify/focused/fixture.gd")
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const Hud = preload("res://game/factory/boss/boss_hud.gd")
const Advice = preload("res://game/factory/boss/boss_advice.gd")
const Answers = preload("res://verify/focused/boss_answers.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const Controls = preload("res://game/controls.gd")
const DT := 1.0 / 60.0
var t := Fixture.new("boss-lessons")


func _initialize() -> void:
	_run.call_deferred()


func _go(b: BossScene, seconds: float) -> void:
	for i in ceili(seconds / DT):
		b.step(DT)


func _said(b: BossScene) -> String:
	return str(Hud.prompt(b._hud_view()))


func _lock() -> void:
	var b := BossScene.new()
	b.configure(0, true, true)
	b.set_effects_volume(0.0)
	b.ai_enabled = false
	root.add_child(b)
	b.set_process(false)
	_go(b, 0.5)
	t.check(b._locked and "Free camera" in _said(b) and not "Lock on" in _said(b), "the opening lesson: he is locked, Tab frees the camera")
	b.press_action(&"lock")
	b.step(DT)
	t.check(not b._locked and "Lock on" in _said(b) and not "Free camera" in _said(b), "freed during the lesson, the label changes with it")
	b.press_action(&"lock")
	_go(b, 3.0)
	t.check(b._state == BossScene.FIGHT and b._locked and b._boss_in_view(), "the fight begins locked")
	t.check(not b._hud_view().has("boss_away"), "no arrow while he is held")
	Controls.scope = "fight"
	Controls.pad_active = true
	t.check(Controls.token("Tab") == "R3", "on a controller the same label names the right stick: " + Controls.token("Tab"))
	Controls.pad_active = false
	# Freed by mistake, then a strafe and a turn: he is out of the picture.
	for turned: float in [1.6, PI, -1.6]:
		b.press_action(&"lock")
		b._player.position = Vector3(0, 0, 8)
		b.step(DT)
		b._yaw = turned
		b.step(DT)
		var view := b._hud_view()
		t.check(not b._boss_in_view() and view.has("boss_away"), "turned %.1f away, an arrow shows" % turned)
		if absf(turned) < 3.0:
			t.check(float(view.boss_away) == signf(turned), "and points to his side")
		b.press_action(&"lock")
		var took := 0.0
		while not b._boss_in_view() and took < 2.0:
			b.step(DT)
			took += DT
		t.check(took < 0.35, "one press finds him in %.2f s" % took)
		_go(b, 0.5)
	# The wheel that changes the weapon, pressed by accident.
	b.press_action(&"switch")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_MIDDLE
	click.pressed = true
	b._unhandled_input(click)
	t.check(b._locked, "a wheel pressed while it turns does not lose him")
	_go(b, 1.0)
	b._unhandled_input(click)
	t.check(not b._locked, "a wheel pressed on purpose frees the camera")
	b.queue_free()


func _advice() -> void:
	var b := Answers.arena(self)
	for kind: StringName in Rig.MOVES:
		if t.check(Advice.BLOWS.has(kind), "%s has its lesson" % kind):
			var way: String = Advice.BLOWS[kind][3]
			for distance: float in [2.6, 4.2]:
				var span := Answers.window(b, kind, distance, way)
				t.check(span >= 0.3, "%s at %.1f m: '%s' works for %.2f s" % [kind, distance, way, span])
	for kind: StringName in [&"crane", &"shockwave", &"tidal"]:
		t.check(Advice.BLOWS.has(kind), "%s has its lesson" % kind)
	b.free()


## Real blows on a man who does nothing, or the wrong thing.
func _defeats() -> void:
	for kind: StringName in Rig.MOVES:
		var b := Answers.arena(self)
		_go(b, 1.0)
		b._player_hp = 1.0
		b._player.position = b._rig.position + Vector3(0, 0, 2.6)
		b.force_attack(kind)
		for i in 240:
			b.step(DT)
			if b._state == BossScene.DEFEAT:
				break
		_go(b, 3.5)
		var hud := b.hud()
		t.check(b._last_blow.get("source") == kind and Advice.BLOWS[kind][0] in hud._menu_blow.text and hud._menu_blow.is_visible_in_tree()
			and Advice.BLOWS[kind][2] in hud._menu_advice.text, "beaten by %s, the card says so and how to answer" % kind)
		b.queue_free()
	var base := {"source": &"overhead", "locked": true, "seen": true, "iframes": 0.3, "since_roll": INF}
	for case: Array in [[{"drinking": true}, "drinking"], [{"locked": false, "seen": false}, "Out of view"], [{"since_roll": 0.5}, "too soon"],
			[{"breathless": true}, "breath"], [{"swinging": true}, "mid-swing"], [{"firing": true}, "still firing"], [{"tonics": 2}, "2 Sun Tonics"], [{"tonics": 1}, "1 Sun Tonic."]]:
		var blow := base.duplicate()
		blow.merge(case[0], true)
		t.check(case[1] in Advice.slip(blow), "%s: %s" % [case[0], Advice.slip(blow)])
	t.check(Advice.slip(base).is_empty(), "nothing invented when there was no mistake")
	t.check("the spin: 4" in Advice.words(base, {&"spin": 4, &"overhead": 1}), "the blow that landed most is named")
	t.check(Advice.words({}, {}).is_empty() and Advice.title({}).is_empty(), "no lesson without a blow")
	for chime in [true, false]:
		var b := Answers.arena(self)
		_go(b, 1.0)
		b._player_hp = 1.0
		b._player.position = b._rig.position + Vector3.BACK * 2.6
		var kind := &"overhead" if chime else &"backhand"
		b.force_attack(kind, {"chime": chime, "hold": 0.44 if chime else 0.0})
		b._director.started(kind, true, chime)
		_go(b, 6.0)
		var card := b.hud()._menu_advice
		if chime:
			t.check(card.is_visible_in_tree() and "Last Chime" in b.hud()._menu_blow.text
					and "both bells" in card.text and "diamond" in card.text, "a fatal Last Chime teaches the clock and bells")
		else:
			t.check(card.is_visible_in_tree() and "Two gold ticks" in card.text
					and Advice.BLOWS[kind][2] in card.text, "a fatal second strike teaches the paired marks")
		b.queue_free()


## Few shots from the Works: every lost try brings some, and an empty gun says so.
func _paper() -> void:
	const PIECES := BossScene.TICKET_PIECES
	const Book = preload("res://game/factory/boss/boss_book.gd")
	t.check(Book.SHOT == PIECES, "one shot is the same number of pieces everywhere")
	t.check(Book.after_loss(0) == 0 and Book.after_loss(1000000000) == 1000000000, "a full supply stays as it is")
	var b := BossScene.new()
	b.configure(20 * PIECES, true, true)
	b.set_effects_volume(0.0)
	b.ai_enabled = false
	root.add_child(b)
	b.set_process(false)
	b.skip_intro()
	_go(b, 0.2)
	var had := [20, 50, 80, 110, 140, 170, 200]
	for i in had.size():
		t.check(b._reserve == had[i] * PIECES, "try %d has %d shots" % [i + 1, had[i]])
		if i == had.size() - 1:
			break
		b.apply_test_damage_player(500.0)
		_go(b, 3.5)
		var line := "The next try has 30 more shots: %d." % had[i + 1]
		t.check((line in b.hud()._menu_body.text) and b._summary(false).confetti_start == had[i] * PIECES, line + " / " + b.hud()._menu_body.text)
		b.menu_action(&"retry")
		b.skip_intro()
		_go(b, 0.2)
	b.apply_test_damage_player(500.0)
	_go(b, 3.5)
	t.check(not "more shots" in b.hud()._menu_body.text, "nothing promised once he has them all")
	b.menu_action(&"retry")
	b.skip_intro()
	_go(b, 0.2)
	b._reserve = 3 * PIECES
	b._magazine = 3
	b.press_action(&"heavy")
	b.step(DT)
	t.check("Not enough paper" in _said(b), "too little for the Rift Tear is said: " + _said(b))
	_go(b, 2.2)
	b._reserve = 0
	b._magazine = 0
	b._gun_form = true
	b.step(DT)
	t.check("Out of paper" in _said(b) and "Take the blade" in _said(b), "an empty gun points to the blade")
	b.press_action(&"switch")
	_go(b, 1.0)
	t.check(not b._gun_form and not "Out of paper" in _said(b), "with the blade in hand it is quiet")
	b._player.position = b._rig.position + Vector3(0, 0, 2.6)
	var hp := b._boss_hp
	b.press_action(&"light")
	_go(b, 1.0)
	t.check(b._boss_hp < hp, "and the blade needs no paper")
	b.queue_free()


func _run() -> void:
	_lock()
	_paper()
	_defeats()
	_advice()
	t.finish(self)
