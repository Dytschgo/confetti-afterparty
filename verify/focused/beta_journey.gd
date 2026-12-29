extends SceneTree
## Take the Works save written by 36dc407 all the way through a new build,
## a change of kit during combat, a defeat, a rematch and the Lobby door.
const Fixture = preload("res://verify/focused/fixture.gd")
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = Facts.Journey
const Host = preload("res://game/factory/factory_host.tscn")
const Boss = preload("res://game/factory/boss/boss_scene.gd")
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const Sounds = preload("res://game/sounds.gd")
const FIRST := ["annihilator", "typhoon_drones", "phantom_express"]
const NEXT := ["solar_guillotine", "typhoon_drones", "phantom_express"]
# From the archived ranks, independently of the current price and award code.
const REFUND := 6 * 21 + 3 * 6
const TRAINED_SP := REFUND - 6 * (1 + 2 + 3) - 2
const RETRY_SP := TRAINED_SP + 8 - 4 - 2
const DT := 1.0 / 60.0
var t := Fixture.new("beta-journey")
var path := Fixture.arg("save-dir")
var old := {}
var paper := 0
var swept := 0
var saved_belt := {}


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):
		quit(2)
		return
	_run.call_deferred()


func _train() -> bool:
	var save: Dictionary = Facts.unpack().get("11-works-start", {})
	if not t.check(not save.is_empty(), "the original pre-fight save is present"):
		return false
	old = save.facts
	Facts.place(save, path)
	var j := Facts.open(path)
	if not t.check(j != null and j.can_enter_factory() and not j.valley_cleared and not j.boss_defeated
			and j.kit.belt.equipped_ids() == old.sockets, "the old keys reach the Works before the first blackout"):
		return false
	# The conversion covers only the shortfall, once. Find stays paid for.
	if not t.check(j.skill_rewards().legacy > 0 and j.skill_points() == 0 and j.reset_skills()
			and j.skill_points() == REFUND and j.kit.cash == old.cash - 10_000_000
			and j.kit.belt.training == {"find": 1}, "one reset refunds the converted purchases except Find"):
		return false
	for id in ["phantom_express", "typhoon_drones", "annihilator", "solar_guillotine", "prism_ricochet", "chrono_singularity"]:
		for level in range(1, 4):
			if not j.train_skill(id):
				return t.check(false, "train %s to level %d" % [id, level])
	return t.check(j.train_skill("overdrive") and j.fit_skill("annihilator", 0) and j.fit_skill("time_warp", 4)
			and j.skill_points() == TRAINED_SP, "six pairs unlock for 36 SP and Overdrive II costs two more")


## Go through the window's key remapping before the scene sees the press.
func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _works() -> Boss:
	# Pass the directory alone. The host must reconstruct the kit from disk.
	set_meta("factory_launch", {"mode": "valley", "save_dir": path, "campaign_return": true,
			"volume": 0.0, "low_graphics": true, "reduce_motion": true, "reduced": true})
	var host := Host.instantiate()
	root.add_child(host)
	current_scene = host
	var v := host._active as Valley
	var j: Journey = host._campaign_journey
	if not t.check(v != null and j != null and j.skill_points() == TRAINED_SP and v.belt.find_phase() == 3
			and j.kit.level("overdrive") == 2, "cold Works launch restores Afterglow, Overdrive II and the SP balance"):
		return null
	if not t.check(v.belt.equipped_ids() == FIRST and v.belt.boss_passives() == ["overdrive", "time_warp"],
			"the Works read all five saved slots, got %s" % [v.belt.equipped_ids() + v.belt.boss_passives()]):
		return null
	var targets := v.banks.crests(v.player_pos, v.player_pos, 12.0, 1)
	if not t.check(not targets.is_empty(), "paper is in reach at the entrance"):
		return null
	v.camera.look_at(v.to_global(targets.front()))
	_key(KEY_Q)
	var cast := v.banks.swept()
	if not t.check(cast > 0 and not v.belt.ready("annihilator"), "Q collects Works paper with Annihilator"):
		return null
	# The old Motor clears the entire first pile. Stand on fresh paper.
	targets = v.banks.crests(v.player_pos, v.player_pos, 24.0, 1)
	if not t.check(not targets.is_empty(), "a second pile remains for Afterglow"):
		return null
	v.player_pos = Vector3(targets[0].x, 0, targets[0].z)
	v._look()
	_key(KEY_F)
	swept = v.banks.swept()
	_key(KEY_F)
	if not t.check(swept > cast and v.banks.swept() == swept and j.kit.count == swept
			and v.collected_confetti == swept * 5 and v.belt.effects.sweep_wait > 0.0,
			"Afterglow adds paper once to both the bag and the gun (%d pieces)" % swept):
		return null
	# Start a second equipped cooldown without taking any more of the reserve.
	t.check(v.belt.activate_skill("phantom_express"), "the Works have two skills cooling down")
	v._sweep(DT, 0.0)
	var cues := v.hud._strip.cues
	t.check(cues.is_visible_in_tree() and cues.active.keys() == ["time_warp"]
			and "Time Warp" in cues.accessibility_name, "the Works name Time Warp on the first qualifying tick")
	targets = v.banks.crests(v.player_pos, v.player_pos, 32.0, 1)
	if not t.check(not targets.is_empty(), "fresh paper remains for the Works Shockwave"):
		return null
	v.player_pos = Vector3(targets[0].x, 0, targets[0].z)
	v._look()
	var taken := v._smart_sweep(j.kit.power())
	swept += taken
	t.check(taken > 0 and j.kit.count == swept and cues.active.get("shock", {}).get("still", false)
			and v.banks._wave_reach == 0.0, "reduced Works sweep takes %d with %s, ring reach %s"
			% [taken, cues.active.keys(), v.banks._wave_reach])
	# Shorten the four locks and reveal. The real blackout saves and hands
	# off the four blasts plus the live pickups, well below the reserve cap.
	v.trigger_test_detonate_all()
	paper = swept * 5 + 10_000_000
	for i in 600:
		if host._active is Boss:
			break
		await physics_frame
	var b := host._active as Boss
	if not t.check(b != null and b.get_state().reserve_ammo == paper and j.skill_points() == TRAINED_SP + 8,
			"blackout awards all eight Works SP and hands off the exact paper reserve"):
		return null
	b.set_process(false)
	b.ai_enabled = false
	b.skip_intro()
	return b


func _press(b: Boss, name: String) -> bool:
	var button := b.hud()._menu_buttons.get_node_or_null(name + "Button") as Button
	if not t.check(button != null and button.is_visible_in_tree() and not button.disabled, name + " is available"):
		return false
	button.pressed.emit()
	return true


func _prepare_retry(b: Boss) -> bool:
	var view := b._hud_view()
	if not t.check(view.ultra_list == FIRST and view.ultra_build.tier == 3
			and view.passives == ["overdrive", "time_warp"] and b.press_action(&"burst"),
			"the first fight has the chosen level-three Ultras and passives, and fires one shot"):
		return false
	# Sprint until recovery can trigger Overdrive, then suspend the boost.
	b.set_test_move(Vector2.RIGHT, true)
	for tick in 420:
		b.step(DT)
		if b.get_state().stamina < 20:
			break
	b.set_test_move(Vector2.ZERO)
	for tick in 60:
		b.step(DT)
		if b._hud_view().passive_cooldowns.has("overdrive"):
			break
	view = b._hud_view()
	if not t.check(is_equal_approx(view.passive_cooldowns.get("overdrive", 0.0), 35.0)
			and view.reserve_ammo == paper - 500_000, "Overdrive II triggers in combat with one ticket spent"):
		return false
	if not await _refit(b) or not _press(b, "Resume"):
		return false
	for tick in 10:
		b.step(DT)
	var live := b._hud_view()
	if not t.check(not live.paused and live.ultra_list == FIRST and live.passives == ["overdrive", "time_warp"]
			and is_equal_approx(live.stamina - view.stamina, 12.0) and live.reserve_ammo == view.reserve_ammo,
			"Resume keeps the previous slots, double stamina recovery and spent shot"):
		return false
	_key(KEY_Q)
	if not t.check(b._hud_view().ultra_id == FIRST[1], "after Resume, Q cycles the live Ultras"):
		return false
	_key(KEY_C)
	if not t.check(b.get_state().charging, "physical C starts Rift Tear"):
		return false
	b.apply_test_damage_player(500.0)
	for tick in 240:
		b.step(DT)
		if b.hud().menu_kind() == &"defeat":
			break
	if not _press(b, "Retry"):
		return false
	b.skip_intro()
	live = b._hud_view()
	paper += 30 * 500_000
	return t.check(live.ultra_list == NEXT and live.ultra_id == NEXT[0] and live.ultra_build.tier == 4
			and live.passives == ["supernova", "time_warp"]
			and live.passive_cooldowns.is_empty() and live.reserve_ammo == paper,
			"Retry starts with Solar Guillotine, both replacements, fresh timers and 30 more shots: %s" % [live.ultra_list])


func _close_kit(b: Boss) -> bool:
	b.hud()._workshop.request_close()
	for i in 240:
		if not b.hud().fitting():
			break
		await process_frame
	return t.check(not b.hud().fitting(), "the workshop closes")


func _swap_fight_keys(b: Boss) -> bool:
	if not _press(b, "Controls"):
		return false
	var settings := b.hud()._settings
	var heavy := settings.get_button("KeyHeavy")
	var cycle := settings.get_button("KeyNextUltra")
	if not t.check(heavy != null and heavy.is_visible_in_tree() and heavy.text == "Q"
			and cycle != null and cycle.is_visible_in_tree() and cycle.text == "C",
			"Controls starts with Rift Tear on Q and Next Ultra on C"):
		return false
	heavy.pressed.emit()
	_key(KEY_C)
	await process_frame
	var swapped := t.check(heavy.text == "C" and cycle.text == "Q", "Rift Tear moves to C and Next Ultra moves to Q")
	_key(KEY_ESCAPE)
	return swapped


func _number_slot(b: Boss) -> bool:
	if not _press(b, "Controls"):
		return false
	var skill := b.hud()._settings.get_button("KeySkill1")
	if not t.check(skill != null and skill.is_visible_in_tree() and skill.text == "Q", "Skill 1 still uses the room binding"):
		return false
	skill.pressed.emit()
	_key(KEY_2)
	await process_frame
	_key(KEY_ESCAPE)
	if not _press(b, "Kit"):
		return false
	var shop := b.hud()._workshop
	var slot = shop._loadout.slots[0]
	shop._loadout.medals.prism_ricochet.grab_focus()
	_key(KEY_Q)
	t.check(slot.key == "2" and slot.id == "solar_guillotine", "the displaced Q leaves the displayed 2 slot alone")
	_key(KEY_2)
	t.check(slot.id == "prism_ricochet", "physical 2 equips Prism Ricochet in slot 1, got " + slot.id)
	shop.open_tree("chrono_singularity")
	shop._tree.select("chrono_singularity", true)
	_key(KEY_2)
	t.check(shop._tree.slots[0].key == "2" and shop._tree.slots[0].id == "chrono_singularity",
			"physical 2 equips Chrono Singularity from the skill tree")
	shop._tree.select("solar_guillotine", true)
	_key(KEY_2)
	return await _close_kit(b)


func _refit(b: Boss) -> bool:
	_key(KEY_ESCAPE)
	if not _press(b, "Kit"):
		return false
	var shop := b.hud()._workshop
	if not t.check(shop != null and shop._loadout_open(), "the paused fight opens the loadout"):
		return false
	shop._loadout.medals.prism_ricochet.grab_focus()
	_key(KEY_Q)
	if not t.check(shop._loadout.slots[0].key == "Q" and shop._loadout.slots[0].id == "prism_ricochet",
			"default Q equips Prism Ricochet in the first slot"):
		return false
	if not await _close_kit(b) or not await _swap_fight_keys(b) or not _press(b, "Kit"):
		return false
	var slots := shop._loadout.slots
	var keys := [slots[0].key, slots[1].key, slots[2].key]
	if not t.check(slots[0].is_visible_in_tree() and keys == ["Q", "C", "X"] and "Q picks the next one" in shop._loadout._hint.text,
			"active slots show Q, C, X while the fight hint names Q: %s, %s" % [keys, shop._loadout._hint.text]):
		return false
	shop._loadout.medals.solar_guillotine.grab_focus()
	_key(KEY_Q)
	var equipped := shop._journey.kit.belt.equipped_ids()
	if not t.check(equipped == NEXT and slots[0].id == "solar_guillotine" and "on Q" in shop._loadout._hint.text,
			"physical Q equips Solar Guillotine first, got %s" % [equipped]):
		return false
	shop.open_tree("solar_guillotine")
	for id in ["solar_guillotine", "supernova"]:
		shop._tree.select(id, true)
		var train := shop._tree.train_button
		if not t.check(train.is_visible_in_tree() and not train.disabled, "can train " + id + " between attempts"):
			return false
		train.pressed.emit()
	shop._tree.select("solar_guillotine", true)
	_key(KEY_C)
	if not t.check(shop._tree.slots[1].key == "C" and shop._tree.slots[1].id == "solar_guillotine",
			"C swaps Solar Guillotine into the second slot in the skill tree"):
		return false
	_key(KEY_Q)
	if not t.check(shop.equip(3, "supernova"), "place Supernova in the first boss slot"):
		return false
	if not await _close_kit(b) or not await _number_slot(b):
		return false
	var disk := Facts.open(path)
	if not t.check(disk != null and disk.hotel.settings.get("keys") == {"heavy": KEY_C, "next_ultra": KEY_Q, "skill1": KEY_2},
			"both room and fight bindings survive closing the workshop: %s" % [disk.hotel.settings.get("keys") if disk else {}]):
		return false
	if not t.check(disk.valley_cleared and not disk.boss_defeated and disk.fight_paper == paper
			and disk.skill_points() == RETRY_SP and disk.kit.level("solar_guillotine") == 4 and disk.kit.level("supernova") == 2
			and disk.kit.belt.equipped_ids() == NEXT and disk.kit.belt.boss_passives() == ["supernova", "time_warp"],
			"the next attempt is on disk before Resume, with six SP spent and no paper spent"):
		return false
	saved_belt = disk.kit.belt.snapshot()
	return t.check(not disk.kit.belt.ready("annihilator") and disk.kit.belt.effects.sweep_wait > 0.0,
			"changing Q in the arena preserves both cleaning cooldowns")


## The Proprietor stands still. Approach with lock-on, break his stance,
## riposte, and spend the charge earned by real blade contacts.
func _win(b: Boss) -> bool:
	b.skip_intro()
	var cooldown := 0.0
	# The 9,000 HP rehearsal uses the same player actions all the way
	# through the reveal, ending as soon as the real victory menu opens.
	for tick in 60 * 360:
		b.step(DT)
		if b.hud().menu_kind() == &"victory":
			break
		var view := b._hud_view()
		if view.state != "fight":
			continue
		cooldown = maxf(cooldown, view.passive_cooldowns.get("supernova", 0.0))
		var approach := b._riposte_distance() > 2.7
		b.set_test_move(Vector2.UP if approach else Vector2.ZERO)
		if view.riposte_ready:
			b.press_action(&"riposte")
		elif not b._mid_move() and view.stamina > 40.0:
			if view.ultra_ready:
				b.press_action(&"ultra")
			elif not approach:
				b.press_action(&"strong")
	return t.check(b.hud().menu_kind() == &"victory" and is_equal_approx(cooldown, 35.0)
			and b._victory_summary.damage_by.get("solar_guillotine", 0.0) > 0,
			"the winning fight triggers Supernova II and credits Solar Guillotine damage")


func _kept(j: Journey, where: String) -> bool:
	if not t.check(j != null and j.boss_defeated and j.kit.items.has(Journey.CROWN)
			and j.skill_points() == RETRY_SP + 2 and j.proprietor.get("losses") == 1 and j.proprietor.get("win", {}).get("tries") == 2,
			where + " keeps one Crown, one loss and the first win's two SP"):
		return false
	var now := Facts.of(j)
	if not t.check(j.kit.belt.snapshot() == saved_belt and j.valley_swept == swept and j.kit.count == swept
			and j.fight_paper == paper and now.cash == old.cash - 10_000_000,
			where + " preserves the five slots, cooldowns, paper and money"):
		return false
	return t.check(now.games == old.games and now.visited == old.visited and now.lifetime == old.lifetime
			and now.left == old.left and now.medals == old.medals and now.portraits == old.portraits
			and now.items.size() == old.items.size() + 1 and old.items.all(func(id): return id in now.items),
			where + " preserves the original rooms, pickups, prizes and collections")


func _finale(b: Boss) -> bool:
	if not await _prepare_retry(b) or not _win(b) or not _kept(Facts.open(path), "Victory before leaving"):
		return false
	if not _press(b, "FightAgain") or not _win(b) or not _press(b, "Continue"):
		return false
	for tick in 600:
		await process_frame
		if current_scene and current_scene.scene_file_path == "res://main.tscn" and current_scene.is_node_ready():
			break
	var disk := Facts.open(path)
	return t.check(current_scene and current_scene.scene_file_path == "res://main.tscn" and current_scene.mode == "play"
			and current_scene.journey != null and current_scene.journey.current == 0
			and disk != null and disk.current == 0 and disk.last_place() == Journey.FIGHT,
			"the rematch returns to the Lobby with the Proprietor still reachable") and _kept(disk, "Reopening after the rematch")


func _run() -> void:
	if _train():
		var b := await _works()
		t.check(b != null and await _finale(b), "the migrated campaign completes the journey")
	if current_scene:
		current_scene.free()
	await Sounds.drain(self)
	t.finish(self)
