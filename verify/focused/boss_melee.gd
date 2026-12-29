extends SceneTree
## The Souls handling of the Proprietor fight: swings that commit, chains,
## charge, queued inputs, stamina debt, rolls and hops, knockdowns, hit-stop,
## the kneeling riposte, his blade, and a simple player who can win with the
## blade alone.
const Fixture = preload("res://verify/focused/fixture.gd")
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const Melee = preload("res://game/factory/boss/boss_melee.gd")
const Attacks = preload("res://game/factory/boss/boss_projectiles.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const DT := 1.0 / 60.0
var t := Fixture.new("boss-melee")


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()


func _make() -> BossScene:
	var b := BossScene.new()
	b.configure(0, true, true)
	b.set_effects_volume(0.0)
	b.ai_enabled = false
	root.add_child(b)
	b.set_process(false)
	b.skip_intro()
	return b


func _advance(b: BossScene, seconds: float) -> void:
	for i in roundi(seconds / DT):
		b.step(DT)


func _until(b: BossScene, seconds: float, done: Callable) -> bool:
	for i in roundi(seconds / DT):
		if done.call():
			return true
		b.step(DT)
	return done.call()


func _ready_at(b: BossScene, distance: float) -> void:
	_until(b, 3.0, func() -> bool: return not b._mid_move())
	_advance(b, 0.3)
	b.attacks().cancel_attack()
	b.attacks().clear_hazards()
	b._player_hp = 100.0
	b._stamina = 100.0
	b._poise = 100.0
	b._player.position = b._rig.position + Vector3(0, 0, distance)
	b._facing = 0.0
	b.step(DT)


## What both testers asked for: the punish out of a roll, a gun that lives off
## the sword, an Ultra that has to be committed to, boots that stay put.
func _commitments(b: BossScene) -> void:
	_ready_at(b, 1.9)
	b._locked = true
	b._facing = PI * 0.75
	b._roll_follow = 0.1
	var hp := b._boss_hp
	b.press_action(&"light")
	t.check(b._melee.move == Melee.RISING, "the cut out of a roll")
	_advance(b, 0.6)
	t.check(b._boss_hp < hp, "a locked roll cut finds him even from behind Nick's back")
	_ready_at(b, 2.4)
	b._spare = 0
	b.press_action(&"light")
	_advance(b, 0.6)
	t.check(b._spare == BossScene.EARN_LIGHT, "the sword wins tickets back")
	# A change struck out of his hands is off; one that has caught stays.
	for late: bool in [false, true]:
		_ready_at(b, 6.0)
		_advance(b, 1.0)
		var was: bool = b._gun_form
		b.press_action(&"switch")
		_advance(b, 0.24 if late else 0.06)
		b.apply_test_damage_player(5.0)
		t.check((b._gun_form != was) == late and b._hud_view().form_gun == b._gun_form, "a change cut off %s leaves him holding what the panel shows" % ("late" if late else "early"))
	_ready_at(b, 6.0)
	_advance(b, 1.0)
	if b._gun_form:
		b.press_action(&"switch")
		_advance(b, 0.6)
	b._spare = 18
	_ready_at(b, 3.0)
	b._ultra_charge = 100.0
	t.check(b.cast_ultra() and not b._ultras.active and b._stamina < 100.0, "an Ultra has to be cast")
	t.check(not b.press_action(&"dodge") and not b.press_action(&"light"), "nothing leaves the cast")
	b._grace = 0.0
	b._iframes = 0.0
	b._hurt(10.0, &"cleave", true)
	t.check(b._casting <= 0.0 and b._ultra_charge >= 100.0, "a blow breaks the cast and leaves the charge")
	_advance(b, 1.6)
	b.cast_ultra()
	_advance(b, 0.8)
	t.check(b._ultras.active and b._ultra_charge < 100.0, "the blade in the floor lets it go")
	b._ultras.cancel()
	# Turn him on the spot: a planted boot must not twist with him.
	_ready_at(b, 4.0)
	b._combo_queue.clear()
	var worst := 0.0
	for i in 150:
		b._player.position = b._rig.position + Vector3(0, 0, 4.0).rotated(Vector3.UP, i * 0.02)
		var was: Array = b._rig._legs.map(func(l: Dictionary) -> float: return (l.boot as Node3D).global_rotation.y if l.k >= 1.0 and not l.air else INF)
		b.step(DT)
		for n in 2:
			if is_finite(was[n]) and b._rig._legs[n].k >= 1.0:
				worst = maxf(worst, absf(angle_difference(was[n], (b._rig._legs[n].boot as Node3D).global_rotation.y)))
	t.check(worst < 0.01, "a planted boot stays as it was put down (%.3f)" % worst)


func _swings(b: BossScene) -> void:
	_ready_at(b, 2.6)
	var hp := b._boss_hp
	t.check(b.press_action(&"light") and b._melee.move == Melee.SLASH, "a press starts the slash")
	t.check(b._magazine == 18, "the blade costs no tickets")
	_advance(b, 0.25)
	t.check(b._boss_hp == hp, "the wind-up does not hit")
	t.check(not b.press_action(&"dodge") and b._queued == &"dodge", "a roll cannot leave the wind-up, it waits")
	b._queued = &""
	t.check(_until(b, 0.3, func() -> bool: return b._boss_hp < hp), "the cut lands")
	t.check(is_equal_approx(b._boss_hp, hp - 39.0) and b._hit_stop > 0.0, "one swing, one hit, and the world holds its breath")
	_advance(b, 0.1)
	t.check(is_equal_approx(b._boss_hp, hp - 39.0), "a swing never hits twice")
	b.press_action(&"light")
	t.check(_until(b, 0.4, func() -> bool: return b._melee.move == Melee.BACKSLASH), "a press during the recovery chains into the second swing")
	_until(b, 1.0, func() -> bool: return b._melee.can_chain())
	b.press_action(&"light")
	t.check(b._melee.move == Melee.OVERHEAD, "the third swing is the overhead")
	_until(b, 1.0, func() -> bool: return b._melee.can_roll())
	b.set_test_move(Vector2(-1, 0))
	t.check(b.press_action(&"dodge") and not b._melee.busy() and b._dodge > 0.0, "a roll leaves the recovery")
	b.set_test_move(Vector2.ZERO)
	_advance(b, 0.3)
	b.press_action(&"light")
	t.check(_until(b, 0.7, func() -> bool: return b._melee.move == Melee.RISING), "a press during the roll comes out as the rising cut")

	_ready_at(b, 2.6)
	hp = b._boss_hp
	b._strike_held = true
	b.press_action(&"light")
	_advance(b, 0.45)
	t.check(b._melee.move == Melee.HEAVY, "holding the press raises the strong attack")
	_advance(b, 1.6)
	b._strike_held = false
	_advance(b, 0.4)
	t.check(is_equal_approx(hp - b._boss_hp, 80.0 * Melee.CHARGE_DAMAGE), "a full charge hits hardest (%.0f)" % (hp - b._boss_hp))

	# Two taps are two light swings, however close together they come.
	var wrong := PackedStringArray()
	for wait in range(6, 31):
		_ready_at(b, 2.6)
		b._boss_hp = BossScene.BOSS_MAX_HP
		_click(b, true)
		var kinds: Array[StringName] = []
		for i in 75:
			if i == 3 or i == wait + 14:
				_click(b, false)
			elif i == wait:
				_click(b, true)
			b.step(DT)
			if b._melee.busy() and (kinds.is_empty() or kinds[-1] != b._melee.move):
				kinds.append(b._melee.move)
		if kinds != [Melee.SLASH, Melee.BACKSLASH]:
			wrong.append("%d ms %s" % [roundi(wait * DT * 1000.0), kinds])
	t.check(wrong.is_empty(), "two taps never make a heavy (%s)" % ", ".join(wrong))

	# A stale dodge must never spend stamina long after the button was released.
	_ready_at(b, 14.0)
	b.press_action(&"light")
	_advance(b, 0.08)
	b.press_action(&"dodge")
	t.check(not _until(b, 0.8, func() -> bool: return b._dodge_total > 0.0), "a press at swing start expires before recovery")
	_ready_at(b, 14.0)
	b._player_hp = 50.0
	b.press_action(&"flask")
	_advance(b, 0.25)
	b.press_action(&"dodge")
	t.check(not _until(b, 1.2, func() -> bool: return b._dodge_total > 0.0), "a press early in a tonic expires without a delayed roll")
	_ready_at(b, 14.0)
	b._ultra_charge = 100.0
	b.press_action(&"light")
	_advance(b, 0.1)
	b.press_action(&"ultra")
	t.check(_until(b, 1.2, func() -> bool: return b._casting > 0.0), "an Ultra pressed during a swing follows it")
	_until(b, 1.2, func() -> bool: return b._casting <= 0.0)
	b._ultras.cancel()
	b._boss_hp = BossScene.BOSS_MAX_HP

	_ready_at(b, 14.0)
	b.set_test_move(Vector2(0, -1), true)
	_advance(b, 0.4)
	b.press_action(&"light")
	t.check(b._melee.move == Melee.THRUST, "a press while sprinting is the running thrust")
	b.set_test_move(Vector2.ZERO)
	_ready_at(b, 3.0)
	hp = b._boss_hp
	b.press_action(&"jump")
	_advance(b, 0.1)
	b.press_action(&"light")
	t.check(b._melee.move == Melee.PLUNGE, "a press in the air is the plunge")
	_advance(b, 1.2)
	t.check(is_equal_approx(hp - b._boss_hp, 72.0), "the plunge lands with his boots")
	_ready_at(b, 12.0)
	hp = b._boss_hp
	b.press_action(&"light")
	_advance(b, 0.6)
	t.check(b._boss_hp == hp, "out of reach is out of reach")


func _click(b: BossScene, down: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = down
	b._unhandled_input(press)


## One weapon, two shapes: the player says which.
func _switch() -> void:
	var b := _make()
	_ready_at(b, 2.6)
	t.check(not b._gun_form and b.get_state()["gun"] == false, "the fight starts with the blade drawn")
	var blade := b._cleaner._blade
	var point := blade.get_node_or_null("Fan/Leaf08") as MeshInstance3D
	t.check(point != null and point.mesh != null and point.is_visible_in_tree(), "Curtain Call draws the paper blade asset")
	if point != null and point.mesh != null:
		var tip := Vector3(0, 0, point.mesh.get_aabb().position.z)
		t.check(is_equal_approx(tip.z, -1.75) and point.to_global(tip).distance_to(b._cleaner.blade_tip()) < 0.001,
				"the paper point reaches the end of the attack segment")
	t.check(b.press_action(&"switch") and b._gun_form, "V folds the blade into the gun")
	t.check(not b.press_action(&"light") and b._queued == &"light", "a press while it folds waits")
	t.check(_until(b, 0.5, func() -> bool: return b._bursts == 1), "and then it shoots, without aiming first")
	t.check(not blade.visible, "the folded blade is hidden inside the bell")
	_ready_at(b, 6.0)
	var shots := b._bursts
	var hp := b._boss_hp
	_click(b, true)
	_advance(b, 0.7)
	_click(b, false)
	t.check(b._bursts >= shots + 3 and b._swings == 0 and b._boss_hp < hp, "holding the button keeps the gun firing")
	_ready_at(b, 2.6)
	b.press_action(&"switch")
	_advance(b, 0.4)
	b.press_action(&"light")
	t.check(not b._gun_form and b._melee.move == Melee.SLASH, "V again brings the blade back")
	shots = b._bursts
	_until(b, 1.0, func() -> bool: return b._melee.cutting())
	b.press_action(&"switch")
	t.check(not b._gun_form, "a cut in flight is not taken back")
	t.check(_until(b, 0.6, func() -> bool: return b._gun_form) and b._bursts == shots + 1 and not b._melee.busy(), "after it the bell snaps open into a blast")
	b.press_action(&"switch")
	t.check(not b._gun_form and b._melee.move == Melee.RISING, "changing as the shot leaves comes out cutting")
	_ready_at(b, 2.6)
	b.press_action(&"light")
	_until(b, 1.0, func() -> bool: return b._melee.cutting())
	b.press_action(&"switch")
	_until(b, 0.6, func() -> bool: return b._gun_form)
	var near := b._riposte_distance()
	_advance(b, 0.4)
	t.check(b._riposte_distance() > near + 1.0, "left alone, the blast throws him clear (%.1f m)" % (b._riposte_distance() - near))
	b.press_action(&"switch")
	_advance(b, 0.4)
	_ready_at(b, 2.6)
	b.press_action(&"strong")
	_until(b, 1.0, func() -> bool: return b._melee.charge > 0.1)
	var still := 0
	var last: Vector3 = b.cleaner().blade_tip()
	while b._melee.charge < 0.95 and b._melee.busy():
		_advance(b, 0.1)
		var now: Vector3 = b.cleaner().blade_tip()
		if now.distance_to(last) < 0.02:
			still += 1
		last = now
	t.check(still == 0, "a held strong attack keeps winding up, never frozen")
	_click(b, false)
	_ready_at(b, 2.6)
	b.set_test_move(Vector2(1, 0))
	b.press_action(&"dodge")
	b.set_test_move(Vector2.ZERO)
	_advance(b, 0.3)
	b.press_action(&"switch")
	t.check(not b._gun_form and _until(b, 0.6, func() -> bool: return b._gun_form), "asked for during a roll, it changes after it")
	_ready_at(b, 3.4)
	b.press_action(&"switch")
	_advance(b, 0.4)
	b.press_action(&"light")
	_until(b, 0.75, func() -> bool: return b._free_in(&"dodge") < 0.10)
	b.set_test_move(Vector2(1, 0))
	b.press_action(&"dodge")
	b.set_test_move(Vector2.ZERO)
	var from := b._player.position
	t.check(_until(b, 1.0, func() -> bool: return b._dodge > 0.0) and not b._backstep, "a roll asked for early keeps its direction after the key is up")
	var high := 0.0
	var low := 9.0
	for i in 40:
		b.step(DT)
		var tip: Vector3 = b.cleaner().blade_tip()
		high = maxf(high, tip.y)
		low = minf(low, tip.y)
	t.check((b._player.position - from).x > 1.0, "and goes to the right")
	t.check(high < 1.6 and low > 0.0, "the blade trails low through the roll, above the floor (%.1f to %.1f m)" % [low, high])
	_until(b, 1.0, func() -> bool: return not b._mid_move())
	b.press_action(&"switch")
	_advance(b, 0.4)
	_ready_at(b, 2.6)
	b._damage_boss(1.0, false, 500.0)
	_advance(b, 0.7)
	t.check(b._can_riposte() and b.press_action(&"light") and b._riposting, "with the gun out, the button still takes the riposte")
	b.retry()
	_until(b, 6.0, func() -> bool: return b._state == BossScene.FIGHT)
	t.check(b._gun_form, "the next attempt starts with the shape he used last")
	b._gun_form = false
	b.retry()
	t.check(b._gun_form, "he walks in with the gun")
	t.check(_until(b, 6.0, func() -> bool: return b._state == BossScene.FIGHT) and not b._gun_form and b._unfolded, "and unfolds it as the fight begins")
	b.free()


## Holding one direction round him is no defence. Counts his blows and hits.
func _stroll(way: Vector2) -> float:
	var blows := [0]
	var hits := 0
	for i in 3:
		var b := _make()
		b.ai_enabled = true
		b._rng.seed = 40 + i
		b._director.rng.seed = 40 + i
		b.attacks().attack_released.connect(func(_k: StringName) -> void: blows[0] += 1)
		for frame in roundi(25.0 / DT):
			b.set_test_move(way if b._riposte_distance() < 4.5 else Vector2(way.x * 0.3, -1))
			b.step(DT)
			hits += int(b._player_hp < 99.0)
			b._player_hp = 100.0
		b.free()
	return hits / float(maxi(1, blows[0]))


func _riposte() -> void:
	var b := _make()
	_ready_at(b, 2.6)
	b._damage_boss(1.0, false, 500.0)
	_advance(b, 0.7)
	b._player.position = b._rig.position + b._rig.global_basis.z * -2.6
	t.check(not b._can_riposte(), "his back is closed: the works open at the front")
	b._player.position = b._rig.position + (b._rig.global_basis.z + b._rig.global_basis.x * 0.6).normalized() * 2.6
	b._boss_hp = BossScene.PHASE_TWO_HP + 20.0
	t.check(b.press_action(&"riposte") and b._riposting, "a riposte from the front quarter lands")
	_advance(b, 0.7)
	t.check(b._state == BossScene.FIGHT and b._boss_hp < BossScene.PHASE_TWO_HP, "it is not cut short by the phase change")
	_until(b, 1.5, func() -> bool: return b._state == BossScene.TRANSITION)
	t.check(b._state == BossScene.TRANSITION and b._phase == 2 and b._boss_hp <= BossScene.PHASE_TWO_HP - 100.0, "and pays out in full before he changes (%.0f)" % b._boss_hp)
	b.free()
	for above: float in [1.0, 47.0, 83.0, 209.0]:
		b = _make()
		_ready_at(b, 2.6)
		b._damage_boss(1.0, false, 500.0)
		_advance(b, 0.7)
		b._boss_hp = BossScene.PHASE_TWO_HP + above
		b.press_action(&"riposte")
		_until(b, 2.0, func() -> bool: return b._state == BossScene.TRANSITION)
		t.check(is_equal_approx(b._boss_hp, BossScene.PHASE_TWO_HP + above - 210.0), "a riposte from %.0f above the change pays 210 (%.0f left)" % [above, b._boss_hp])
		b.free()


## Whoever stands under the overhead is hit by it, cutting at him or not.
func _under() -> void:
	var b := _make()
	_advance(b, 0.5)
	var missed := PackedStringArray()
	for far: float in [1.6, 2.0, 2.5, 3.0]:
		for cut in range(-1, 27, 3):
			_ready_at(b, far)
			b._boss_hp = BossScene.BOSS_MAX_HP
			b._rig.rotation.y = 0.0
			b.attacks().begin_attack(&"overhead", 1, b._player.global_position)
			for i in 85:
				if cut >= 0 and i == cut * 3:
					b.press_action(&"light")
				b.step(DT)
			if b._player_hp >= 100.0:
				missed.append("%.1f m, cut at %.2f" % [far, cut * 3 * DT])
	t.check(missed.is_empty(), "the overhead finds whoever stands under it (%s)" % ", ".join(missed))
	b.free()


func _stamina(b: BossScene) -> void:
	_ready_at(b, 12.0)
	b._stamina = 5.0
	t.check(b.press_action(&"light") and b._stamina < 0.0, "the last sliver of stamina still buys a swing, on credit")
	_until(b, 2.0, func() -> bool: return b._melee.can_roll())
	b._stamina = -2.0
	b.set_test_move(Vector2(1, 0))
	t.check(not b.press_action(&"dodge"), "no roll out of debt")
	b._queued = &""
	b.set_test_move(Vector2.ZERO)
	_advance(b, 0.3)
	var low := b._stamina
	_advance(b, 1.2)
	t.check(b._stamina > low + 20.0, "stamina returns once he stops")
	_ready_at(b, 9.0)
	var from := b._player.position
	b.press_action(&"dodge")
	t.check(b._backstep and is_equal_approx(b._stamina, 88.0), "no direction held is a cheap hop back")
	_advance(b, 0.5)
	var hop := b._player.position.distance_to(from)
	t.check(hop > 1.4 and hop < 3.0, "the hop covers a short distance (%.1f m)" % hop)
	_ready_at(b, 9.0)
	from = b._player.position
	b.set_test_move(Vector2(1, 0))
	b.press_action(&"dodge")
	b.set_test_move(Vector2.ZERO)
	_advance(b, 0.6)
	var roll := b._player.position.distance_to(from)
	t.check(roll > 2.9 and roll < 4.0, "the roll is a step past the blade, not a flight (%.1f m)" % roll)


func _hurt(b: BossScene) -> void:
	_ready_at(b, 2.6)
	b.press_action(&"light")
	_advance(b, 0.1)
	b._iframes = 0.0
	b._hurt(10.0, &"claw", true)
	t.check(not b._melee.busy() and b._hit_stun > 0.0, "being hit breaks the swing")
	_ready_at(b, 8.0)
	b._hurt(10.0, &"overhead", true)
	t.check(b._hit_stun > 1.0 and b._iframes > b._hit_stun, "the overhead floors Nick, and nothing can hit him while he is down")
	var hp := b._player_hp
	_advance(b, 0.6)
	b._hurt(10.0, &"claw", true)
	t.check(b._player_hp == hp, "no hits on the ground")
	_ready_at(b, 8.0)
	b._player_hp = 40.0
	b.press_action(&"flask")
	_advance(b, 0.4)
	b._hurt(5.0, &"claw", true)
	_advance(b, 1.0)
	t.check(b._player_hp <= 35.0, "a hit knocks the tonic away before it heals")
	_ready_at(b, 3.0)
	b._damage_boss(1.0, false, 500.0)
	hp = b._boss_hp
	t.check(b._stagger > 3.0 and b.press_action(&"light") and b._riposting, "attacking a kneeling Proprietor is the riposte")
	_advance(b, 1.3)
	t.check(hp - b._boss_hp >= 209.0, "the riposte is the biggest hit in the fight")
	_until(b, 4.0, func() -> bool: return b._stagger <= 0.0)


## His blade hurts where it is drawn: a man who stands there, not one who rolls.
func _blade(b: BossScene) -> void:
	for kind: StringName in [&"cleave", &"backhand", &"overhead", &"thrust", &"claw"]:
		var spec: Dictionary = Rig.MOVES[kind]
		_ready_at(b, 3.0)
		b._rig.rotation.y = 0.0
		b.force_attack(kind)
		_advance(b, float(spec.hit) + 0.1)
		t.check(is_equal_approx(b._player_hp, 100.0 - float(spec.damage)), "%s hits who stands before him (%.0f)" % [kind, b._player_hp])
		_ready_at(b, 3.0)
		b._rig.rotation.y = 0.0
		b.force_attack(kind)
		_advance(b, float(spec.tell) + 0.06)
		b.set_test_move(Vector2(0, -1))
		b.press_action(&"dodge")
		b.set_test_move(Vector2.ZERO)
		_advance(b, float(spec.end) - float(spec.tell))
		t.check(b._player_hp == 100.0, "a roll into %s goes through it" % kind)
	_ready_at(b, 7.0)
	b._rig.rotation.y = 0.0
	b.force_attack(&"thrust")
	b._iframes = 5.0
	_advance(b, 1.4)
	t.check(b._riposte_distance() < 4.6, "the thrust carries him to Nick (%.1f m)" % b._riposte_distance())


## No tickets, Ultras or assists. Read the moving limb, save stamina for a
## return and punish a full recovery with the strong swing. The same policy
## and starting health are used for careful and careless players.
func _duel(seed_value: int, mistakes: float) -> Dictionary:
	var b := _make()
	b.ai_enabled = true
	b._rng.seed = seed_value
	b._director.rng.seed = seed_value
	b._attacks._rng.seed = seed_value + 1000
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var clock := 0.0
	var answered := false
	var late := 0.0
	var hurt := {}
	var hp := 100.0
	while clock < 600.0 and b._state in [BossScene.FIGHT, BossScene.TRANSITION]:
		b.step(DT)
		clock += DT
		var a := b.attacks()
		if b._player_hp < hp:
			var source := str(b._last_blow.get("source", a.attack))
			hurt[source] = int(hurt.get(source, 0)) + 1
		hp = b._player_hp
		var gap := b._riposte_distance()
		b.set_test_move(Vector2.ZERO)
		var wave_ahead := false
		for w: Dictionary in a._shockwaves + a._waves:
			var d: float = b._player.position.distance_to(w.center) - float(w.r)
			if not w.hit and not w.cleared and d > -0.4 and d < 6.4:
				wave_ahead = true
			if not w.hit and not w.cleared and w.get("wait",0.0) < 0.17 and d > -0.2 and d < 4.3 and b._hop <= 0.0:
				b.press_action(&"jump")
		for c: Dictionary in a._cranes:
			if int(c.mode) == Attacks.FLYING and b._dodge_total <= 0.0 and (c.pos as Vector3).distance_to(b._player.position) < 2.6 and rng.randf() > mistakes:
				b.set_test_move(Vector2(1, 0))
				b.press_action(&"dodge")
		if a.attack == &"" or a.stage == &"recover":
			answered = false
			late = rng.randf_range(-0.02, 0.12)
		# A raised knee is already beside Nick. Roll off the chamber,
		# not the instant of impact. Spins begin at the hips and arrive later.
		elif a.is_move() and not answered and a.rig.move_clock() > float(Rig.MOVES[a.attack].tell) + late + _roll_lead(a.attack):
			answered = true
			if rng.randf() > mistakes and gap < 8.0:
				var back := a.attack in [&"spin", &"reap", &"kick", &"snatch"]
				b.set_test_move(Vector2.DOWN if back else Vector2(0.5, -0.8))
				b.press_action(&"dodge")
				b.set_test_move(Vector2.ZERO)
		var safe: bool = a.stage in [&"", &"recover"] and not a._chained
		if b._stagger > 0.0 and gap < 3.6:
			b.press_action(&"light")
		elif b._hop > 0.46 and gap < 3.7 and not b._melee.busy() and safe:
			b.press_action(&"light")
		elif wave_ahead:
			# Wait for the violet ring, then plunge over it.
			continue
		elif b._mid_move():
			if b._melee.can_chain() and b._stamina > 40.0 and gap < 3.4 and safe and b._melee.move != Melee.BACKSLASH:
				b.press_action(&"light")
		elif b._player_hp < 51.0 and b._flasks > 0 and safe:
			b.press_action(&"flask")
		elif gap > 2.7:
			b.set_test_move(Vector2(0, -1))
		elif a.open() and safe and b._stamina > 38.0:
			var heavy := b._stamina > 54.0 and a.attack in BossScene.Director.LONG_REST
			b.press_action(&"strong" if heavy else &"light")
	var report := b._victory_summary if b._state == BossScene.VICTORY else b._summary(false)
	var by: Dictionary = report.damage_by
	t.check(is_equal_approx(by.get("blade",0.0) + by.get("riposte",0.0), report.damage_dealt),
			"blade and riposte damage account for the full duel %d" % seed_value)
	var out := {"won": b._state == BossScene.VICTORY, "lost": b._state == BossScene.DEFEAT, "dodges": b._dodges,
		"time": snappedf(clock, 1.0), "hp": b._player_hp, "boss": b._boss_hp,
		"flasks": b._flasks, "taken": b._damage_taken, "swings": b._swings, "staggers": b._staggers, "ripostes": b._ripostes, "hurt": hurt}
	b.free()
	return out


func _roll_lead(kind: StringName) -> float:
	match kind:
		&"kick": return -0.14
		&"needle", &"flick": return -0.07
		&"cleave", &"backhand", &"dash": return 0.07
		&"spin", &"claw": return 0.05
	return 0.0


## Walk backwards, hold the trigger, reload, drink. It must not win.
func _turret(seed_value: int, rift: bool, gun := false) -> Dictionary:
	var b := _make()
	b.ai_enabled = true
	b._rng.seed = seed_value
	b._director.rng.seed = seed_value
	b._attacks._rng.seed = seed_value + 1000
	if gun:
		b.press_action(&"switch")
	for button in ([MOUSE_BUTTON_RIGHT] if rift else [MOUSE_BUTTON_LEFT] if gun else [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_LEFT]):
		var press := InputEventMouseButton.new()
		press.button_index = button
		press.pressed = true
		b._unhandled_input(press)
	b.set_test_move(Vector2(0.7, 0.7))
	var clock := 0.0
	var far := 0.0
	var first := -1.0
	while clock < 420.0 and b._state in [BossScene.FIGHT, BossScene.TRANSITION]:
		b.step(DT)
		clock += DT
		if first < 0.0 and b._damage_taken > 0.0:
			first = clock
		far += DT if b._riposte_distance() > 9.0 else 0.0
		if b._magazine < (4 if rift else 1):
			b.press_action(&"reload")
		elif rift and b._stamina > 30.0:
			b.press_action(&"heavy")
		if b._player_hp < 50.0:
			b.press_action(&"flask")
	var out := {"lost": b._state == BossScene.DEFEAT, "time": snappedf(clock, 1.0), "boss": b._boss_hp,
		"shots": b._bursts + b._finales * 4, "far": snappedf(far, 1.0), "first": snappedf(first, 0.1)}
	b.free()
	return out


## The sculpted sword is as long as the edge that hurts, and every limb meets
## its joints however he stands.
func _limbs(b: BossScene) -> void:
	var rig := b._rig
	var art := rig._weapon.find_child("MinuteHand", true, false) as MeshInstance3D
	var box := art.get_aabb()
	t.check(absf(box.end.z - Rig.BLADE_TO) < 0.002 and absf(box.end.x - 0.36) < 0.02, "the point of the sword is where it cuts (%.3f m)" % box.end.z)
	var gap := 0.0
	for pose: StringName in [&"idle", &"stagger", &"arch", &"gather", &"plant"]:
		rig.set_pose(pose)
		for i in 60:
			rig.step(DT)
		for leg: Dictionary in rig._legs:
			var ends := [(leg.thigh as Node3D).to_global(Vector3(0, 0.5, 0)), (leg.shin as Node3D).to_global(Vector3(0, -0.5, 0))]
			for at: Vector3 in ends:
				gap = maxf(gap, at.distance_to((leg.knee as Node3D).global_position))
			gap = maxf(gap, (leg.shin as Node3D).to_global(Vector3(0, 0.5, 0)).distance_to((leg.boot as Node3D).global_position))
	t.check(gap < 0.001, "thigh, knee, shin and boot meet in every stance (%.4f m)" % gap)
	rig.set_pose(&"idle")
	# Two aims this close have no turning axis: the blend has to stay a direction.
	var near := Rig._swing(Vector3(0, -0.740255, -0.672329).normalized(), Vector3(1e-22, -0.740255, -0.672329).normalized(), 0.3)
	t.check(near.is_normalized(), "a pose that has all but arrived still blends")


func _mechanics() -> void:
	var b := _make()
	_limbs(b)
	_swings(b)
	_commitments(b)
	_stamina(b)
	_hurt(b)
	_blade(b)
	b.free()
	_under()
	_switch()
	_riposte()
	for way: Vector2 in [Vector2(-1, -1), Vector2(1, -1)]:
		var share := _stroll(way)
		t.check(share > 0.42, "walking round him with one hand is no defence (%.0f%% of his blows land)" % (share * 100.0))


func _check_pair(good: Dictionary, bad: Dictionary) -> void:
	print("DUEL careful %s" % good)
	print("DUEL careless %s" % bad)
	t.check(not good.won or (good.time > 240.0 and good.time < 540.0), "the blade alone wins a sustained fight without a timeout (%.0f s)" % good.time)


## The same player, careful and careless, over several fights.
func _duels() -> void:
	var careful := 0
	var careless := 0
	for i in 5:
		var good := _duel(100 + i, 0.08)
		var bad := _duel(200 + i, 0.75)
		careful += int(good.won)
		careless += int(bad.won)
		_check_pair(good, bad)
	t.check(careful >= 3, "a player who rolls well usually wins (%d of 5)" % careful)
	t.check(careless <= 1, "a player who does not roll is swept away (%d of 5 won)" % careless)


func _check_turret(turret: Dictionary) -> void:
	print("DUEL turret %s" % turret)
	t.check(turret.first > 0.0 and turret.first < 30.0, "he catches a retreating gunner within half a minute (%.1f s)" % turret.first)
	t.check(turret.lost and turret.shots > 20, "backing off with the trigger held ends in defeat, without timing out (%.0f s)" % turret.time)


func _gunners() -> void:
	for i in 6:
		_check_turret(_turret(300 + i, i % 2 == 1 and i < 4, i >= 4))


## A direct run still exercises the entire battery, in its original order.
func _run() -> void:
	var section := ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--section" or arg.begins_with("--section="):
			var value := arg.trim_prefix("--section=")
			if not section.is_empty() or value not in ["mechanics", "duels", "gunners"]:
				printerr("Invalid or duplicate boss melee section: ", arg)
				quit(2)
				return
			section = value
			t.case_name += "-" + section
	if section in ["", "mechanics"]:
		_mechanics()
	if section in ["", "duels"]:
		_duels()
	if section in ["", "gunners"]:
		_gunners()
	t.finish(self)
