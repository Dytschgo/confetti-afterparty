extends SceneTree
## Bring Your Build. Headless for the gates, --out=... on Vulkan for the
## actual menu, belt, cast and retry pictures. No player profile is opened.
const Fixture = preload("res://verify/focused/fixture.gd")
const Boss = preload("res://game/factory/boss/boss_scene.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Shop = preload("res://ui/campaign_shop.gd")
const Fit = preload("res://verify/ui_fit.gd")
const Controls = preload("res://game/controls.gd")
const Build = Boss.Build
const Manager = Boss.UltraMgr
const Belt = Journey.Kit.Belt
const Skills = Journey.Kit.Skills
var t := Fixture.new("boss-build")
var out := Fixture.arg("out")
var frame_rates: Array[int] = [30, 60, 120]


class Practice extends Journey:
	var writable := true
	func checkpoint(_snap: Dictionary = {}, _background := false, _urgent := false) -> bool:
		return writable


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		out = ""
	elif out:
		DirAccess.make_dir_recursive_absolute(out)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	_run.call_deferred()


func _practice() -> Practice:
	var j := Practice.new()
	j.collection = true
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819, "")
	j.kit = Journey.Kit.new(true)
	j.tour.kit = j.kit
	j.tour.upgrades = j.kit.levels
	j.kit.cash = 150000000
	j.kit.grant_free_upgrade("vacuum")
	for room in Journey.Identity.ORDER:
		j.clocks[room].commit(Journey.TOTALS[room])
	j.rooms["2"] = {"gallery_mask": 7}
	return j


func _picture(label: String, wait := 0.08) -> void:
	if out:
		await create_timer(wait).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(label + ".png"))


func _key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.pressed = down
		key.physical_keycode = code
		key.keycode = code
		root.push_input(key, true)


func _fit(shop: Shop, label: String) -> void:
	for i in 2:
		await process_frame
	var errors := Fit.faults(shop, shop._shell, Shop.STRIP)
	t.check(errors.is_empty(), label + " text, focus and controls fit " + ", ".join(errors))


func _catalog() -> void:
	var j := _practice()
	for path in j.skill_tree():
		for node: Dictionary in path:
			var id: String = node.id
			if id=="find":
				t.check(node.tier==0 and node.combat=="" and node.cost==1,"Find is a one-point scanner")
				continue
			if id in Belt.Ring.PASSIVES:
				t.check(node.tier==0 and not node.available and node.cost==0 and node.parents.size()==2
						and "45 s" in node.next_combat, id+" has a free first level and previews its own timer")
				for level in range(1,4):
					var passive := Build.passive_profile(id,level)
					t.check(passive.cooldown==[45,35,25][level-1] and Belt.Ring.FIGHT[id] in Build.benefit(id,passive),
							"%s level %d passive preview"%[id,level])
				if id not in ["shock","magnet","overdrive"]:
					continue
			else:
				t.check(node.tier==0 and node.combat=="Not owned" and node.next_combat==Build.value(id,1,0),
						id+" previews its first Ultra")
			# Keep the original nine profiles covered for pre-ring campaigns.
			var top := Skills.max_stage(id)
			var distinct := {}
			for level in range(1, top + 1):
				var previous := ""
				for rank in 3:
					var profile := Build.profile(id, level, rank)
					var words := Build.value(id, level, rank)
					var valid: bool = profile.tier == level and profile.rank == rank and words != previous
					valid = valid and profile.mastered == (level == top and rank == 2)
					if id in Build.ULTRAS:
						valid = valid and profile.power == 60 + 8 * (level - 1)
					if rank == 0:
						distinct[words] = true
					t.check(valid, "%s tier %d rank %d" % [id, level, rank])
					previous = words
			t.check(distinct.size() == top, id + " has a distinct benefit at every equipment tier")
	t.check(Build.profile("motor", 4, 1).is_empty() and not j.fit_skill("motor") and not j.fit_skill("magnet", 2), "only owned belt skills can be bound")
	j.writable = false
	var before := j.kit.snapshot()
	t.check(not j.train_skill("find") and j.kit.snapshot()==before,"failed root save rolls back SP")
	j.writable = true
	t.check(j.train_skill("find"),"unlock the root")
	j.writable = false
	before = j.kit.snapshot()
	t.check(not j.train_skill("chrono_singularity") and j.kit.snapshot()==before,"failed training restores both SP and automatic bindings")
	j.writable = true
	t.check(j.train_skill("chrono_singularity") and j.fit_skill("chrono_singularity",2),"spend SP and move the active to X")
	j.writable = false
	before = j.kit.snapshot()
	t.check(not j.fit_skill("chrono_singularity", 0) and j.kit.snapshot() == before, "failed rebind leaves socket order intact")


func _new_boss(j: Practice) -> Boss:
	var b := Boss.new()
	b.configure(100000000, out.is_empty(), out.is_empty())
	b.bring_belt(j.kit.belt, j)
	b.set_audio_preferences(0.0, 0.0, 0.0, true)
	b.ai_enabled = false
	root.add_child(b)
	b.set_process(false)
	b.skip_intro()
	b.step(1.0/60.0)
	return b


func _retry(b: Boss, fps := 60) -> void:
	b.retry()
	b.skip_intro()
	b.set_test_move(Vector2.ZERO)
	b.step(1.0 / fps)


func _cast(b: Boss, id: String, fps: int) -> bool:
	b._charge_ultra(100.0)
	if not t.check(b._hud_view().ultra_id == id and b.cast_ultra(), "charged cast " + id):
		return false
	for i in fps:
		b.step(1.0/fps)
		if b._ultras.active:
			break
	return t.check(b._ultras.active_id == id and b._ultra_charge == 0.0, "only the committed cast spends the meter")


func _bench() -> void:
	var j := _practice()
	var belt := j.kit.belt
	var b := _new_boss(j)
	b.from_works = true
	b.hud().campaign = j
	b.losses = Boss.HALF_AFTER
	b._charge_ultra(100.0)
	var view := b._hud_view()
	t.check(b._ultras._pool.is_empty() and view.ultra_list.is_empty() and view.ultra_id == "" and not view.ultra_ready and view.ultra_charge == 0.0, "no owned Ultra means no pool, selection or charge")
	t.check(not b.cast_ultra() and not b.cast_ultra("annihilator") and b.cycle_ultra() == "", "empty belt cannot cycle or cast")
	t.check(b.press_action(&"dodge"), "fundamentals work on an empty belt")
	_retry(b)
	await _picture("empty-hud")
	b.press_action(&"pause")
	await process_frame
	t.check(b._paused and b.hud()._menu_buttons.has_node("KitButton"), "pause offers preparation for next try")
	await _picture("pause")
	var problems := Fit.faults(b.hud()._menu_root)
	t.check(problems.is_empty(), "long pause menu fits " + ", ".join(problems))
	b.hud().press(&"kit")
	var shop: Shop = b.hud()._workshop
	if not t.check(shop != null and shop._loadout_open(), "empty workbench opens"):
		b.free()
		return
	await _fit(shop, "empty workbench")
	await _picture("bench-empty")
	shop.open_tree("find")
	if not t.check(shop._tree_open and shop._tree.nodes.size()==13,"fight menu reaches all 13 nodes"):
		b.free()
		return
	var cash := j.kit.cash
	var points := j.skill_points()
	t.check(shop._tree.state("find")=="ready" and shop._tree.state("chrono_singularity")=="locked",
			"the fight menu also requires Find first")
	shop._tree.select("find",true)
	_key(KEY_ENTER)
	t.check(j.kit.level("find")==1 and j.skill_points()==points-1 and b._ultras._pool.is_empty(),
			"Enter spends one SP on the scanner and grants no Ultra")
	shop._tree.select("chrono_singularity",true)
	if not shop._tree.detail.boss:
		_key(KEY_V)
	t.check(shop._tree.detail.boss,"V opens the boss preview")
	for lane in j.skill_tree():
		for node: Dictionary in lane:
			var id: String = node.id
			shop._tree.select(id,true)
			t.check(shop._tree.detail.id==id and shop._tree.node(id).next_combat==node.next_combat,
					"fight preview follows selection for "+id)
			await _fit(shop,id+" training")
	shop._tree.select("chrono_singularity",true)
	shop._tree.train_button.pressed.emit()
	t.check(j.kit.level("chrono_singularity")==1 and j.skill_points()==points-2 and belt.equipped_id(0)=="chrono_singularity"
			and b._ultras.prepared("chrono_singularity"),"first active prepares the next attempt and fills Q")
	await _picture("tree-owned",0.35)
	for id in ["chrono_singularity","phantom_express"]:
		shop._tree.select(id,true)
		for i in range(j.kit.level(id),3):
			shop._tree.train_button.pressed.emit()
	t.check(j.skill_points()==points-13 and j.kit.cash==cash and belt.boss_passives()==["time_warp",""]
			and j.kit.level("chrono_singularity")==3,"two level-three neighbours unlock a free boss passive")
	await _picture("tree-trained",0.65)
	shop.open_loadout()
	var equipped := Build.new(belt)
	var chrono: Dictionary = equipped.skills.chrono_singularity
	var cast: String = shop._loadout._cards[0].get_node("Fight").text
	var passive: String = shop._loadout._cards[3].get_node("Fight").text
	t.check(shop._loadout_open() and shop._loadout.slots[0].id=="chrono_singularity"
			and "%d%% power" % chrono.power in cast and Build.benefit("chrono_singularity",chrono) in cast,
			"the equipped Ultra shows its real power and slow duration")
	t.check(shop._loadout.slots[3].id=="time_warp" and Build.Ring.FIGHT.time_warp in passive
			and "Every %d s" % equipped.skills.time_warp.cooldown in passive,
			"the equipped passive shows its real effect and cooldown")
	t.check(shop.equip(3,"") and belt.boss_passives()==["",""] and shop.equip(4,"time_warp"),
			"clear a boss slot and bind another without affecting ownership")
	t.check(shop.equip(1,"") and belt.equipped_ids()==["chrono_singularity","",""],
			"unequip the second Ultra before the retry")
	await _fit(shop,"trained workbench")
	await _picture("bench-partial")
	shop._loadout.done.pressed.emit()
	for i in 240:
		if not b.hud().fitting():
			break
		await process_frame
	t.check(not b.hud().fitting() and b._paused and b._ultra_list.is_empty(), "leaving preparation keeps the old paused attempt")
	b.hud().press(&"resume")
	t.check(not b.cast_ultra("chrono_singularity"), "preparing a new skill cannot smuggle it into a live attempt")
	_retry(b)
	t.check(b._ultra_list == Build.new(belt).ultras and b._hud_view().ultra_build.tier == 3 and b._hud_view().ultra_build.rank == 1
			and b._hud_view().passives == ["time_warp"], "full retry adopts equipment and training")
	t.check(not b.cast_ultra("chrono_singularity") and not b.cast_ultra("annihilator"), "a named cast cannot skip the meter or whitelist")
	await _picture("partial-hud")
	if _cast(b, "chrono_singularity", 60):
		t.check(not b.cycle_ultra() and not b.cast_ultra(), "the active cast owns its slot until it ends")
		b._update_ultra(1.3)
		b._hud.update_view(b._hud_view(), 0.0)
		await _picture("partial-cast")
	_rekit(j)
	b._enter_defeat()
	for i in 65:
		b.step(0.1)
	await process_frame
	t.check(b.hud().menu_kind() == &"defeat" and b.hud()._menu_buttons.has_node("KitButton"), "defeat keeps retry and kit in reach")
	await _picture("defeat")
	var faults := Fit.faults(b.hud()._menu_root)
	t.check(faults.is_empty(), "defeat including second half fits " + ", ".join(faults))
	b.hud().press(&"kit")
	await _fit(shop, "three mastered skills")
	await _picture("bench-mastered")
	var old_scope := Controls.scope
	var old_pad := Controls.pad_active
	Controls.pad_active = true
	for context in ["rooms", "fight"]:
		Controls.scope = context
		shop.controls_changed()
		var hint: String = shop._loadout._hint.text
		t.check(shop._loadout.slots[0].key=="LB" and "Pad up" in hint and "Pad right" in hint
				and Controls.pad_name(KEY_V,"menu")=="Y",context+" shows room, combat and skill menu controls")
		await _fit(shop, context + " controller")
	await _picture("bench-controller")
	Controls.pad_active = old_pad
	Controls.scope = old_scope
	shop.controls_changed()
	shop._loadout.done.pressed.emit()
	b.hud().press(&"half")
	t.check(b._half and b._ultra_list == ["chrono_singularity", "solar_guillotine", "phantom_express"] and b._hud_view().ultra_build.mastered, "second-half retry uses the new kit")
	_retry(b)
	if _cast(b, "chrono_singularity", 60):
		b._update_ultra(1.3)
		b.hud().update_view(b._hud_view(), 0.0)
		await _picture("master-cast")
	b.queue_free()
	await process_frame


func _rekit(j: Practice) -> void:
	var cash := j.kit.cash
	var slot := 0
	for id in ["chrono_singularity","solar_guillotine","phantom_express"]:
		for i in range(j.kit.level(id),6):
			t.check(j.train_skill(id),"tier %d for %s"%[i+1,id])
		t.check(j.fit_skill(id,slot),"place "+id)
		slot += 1
	t.check(j.skill_points()>=0 and j.kit.cash==cash,"three mastered Ultras are affordable from ordinary floor clears")


func _shoot_plate(b: Boss, heavy := false) -> float:
	var point: Vector3 = b.attacks().armor.caps[0].global_position
	var hp := b._boss_hp
	b.attacks()._impact(point + Vector3.BACK * 3.0, point, 3, 8, 0.85, int(heavy))
	return hp - b._boss_hp


func _passives(b: Boss, belt: Belt) -> void:
	t.check(belt.configure({"shock":10, "magnet":10, "overdrive":10}), "fit the original cleaning tools")
	belt.training = {"shock":2, "magnet":2, "overdrive":2}
	_retry(b)
	b._player.position = Vector3(0, 0, 4)
	b.step(1.0 / 60)
	b._charge_ultra(100)
	t.check(b._ultra_charge == 0.0 and b._hud_view().ultra_list.is_empty(), "passives never create a cast")
	b._stamina = 10.0
	b._update_player(0.1)
	t.check(is_equal_approx(b._stamina, 10.0 + 0.1 * 36.0 * 1.18), "Overdrive increases actual stamina recovery")
	b._spare = 0
	for i in 8:
		b._earn_tickets(1)
	t.check(b._spare == 12 and b._ticket_fraction == 40, "Magnet carries fractional blade earnings between hits")
	b._earn_tickets(12)
	t.check(b._spare == Boss.SPARE_TICKETS, "bonus tickets respect the reserve cap")
	_shoot_plate(b, true)
	t.check(is_equal_approx(b._poise, 89.0) and b.attacks().armor.health[0] == 2, "Shock adds seven stagger to a heavy shot through the real knee collider")
	_retry(b)
	t.check(b._ticket_fraction == 0 and b._poise == Boss.POISE_MAX, "fraction and stagger reset on retry")


func _trial(b: Boss, belt: Belt, id: String, tier: int, rank: int, fps: int, opening: bool) -> void:
	var label := "%s T%d R%d at %d Hz%s" % [id, tier, rank, fps, " in recovery" if opening else ""]
	var ranks := {"find":1}
	ranks[id] = tier
	t.check(belt.set_build(ranks,[id,"",""],["",""]),"equip "+label)
	_retry(b, fps)
	b._player.position = Vector3(0, 0, 4)
	b.step(1.0 / fps)
	if not t.check(b._ultra_list == [id] and b.attacks().rift_stagger == 0.0, label + " replaces Shock"):
		return
	var plain := _shoot_plate(b) if id == "prism_ricochet" else 0.0
	if not _cast(b, id, fps):
		return
	var vfx := b._ultras.active_vfx
	var scale := 0.76 if tier <= 2 else 0.89 if tier <= 4 else 1.0
	t.check(vfx != null and is_equal_approx(vfx.scale.x, scale) and vfx.get("_impact")._burst.detail == tier, label + " cast size and detail match the tier")
	if id == "prism_ricochet":
		var boosted := _shoot_plate(b)
		t.check(plain > 0 and is_equal_approx(boosted, plain * (1.4 + rank * 0.3)), label + " boosts a real exposed plate hit")
	if opening:
		b.attacks().attack = &"overhead"
		b.attacks().stage = &"recover"
	var before := b._boss_hp
	var poise := b._poise
	b._stamina = 0.0
	var slow_frames := 0
	var clears := 0
	for tick in 4 * fps:
		if not b._ultras.active:
			break
		# Supply a fresh floor wave after each clear. This loop only advances
		# the cast so that stamina regen and enemy movement cannot mask a failure.
		if id == "phantom_express" and b.attacks()._waves.is_empty():
			b.attacks()._waves.append({})
		b._update_ultra(1.0 / fps)
		if b._ultra_slow:
			slow_frames += 1
		if id == "phantom_express" and b.attacks()._waves.is_empty():
			clears += 1
	b.attacks().clear_hazards()
	# Sum the unscaled hits independently of the runtime manager. The
	# signature modifies those hits before campaign power and arena share.
	var expected := float([400, 440, 420, 445, 460, 485][Build.ULTRAS.find(id)])
	match id:
		"annihilator":
			var stagger := (10 + 5 * rank) * (2 if opening else 1)
			t.check(is_equal_approx(poise - b._poise, stagger), label + " stagger bonus")
		"solar_guillotine":
			if opening:
				expected += 260 * (0.10 + 0.15 * rank)
		"chrono_singularity":
			t.check(absf(float(slow_frames) / fps - [0.85, 1.10, 1.40][rank]) <= 1.001 / fps, label + " slow duration")
		"typhoon_drones":
			t.check(is_equal_approx(b._stamina, 18 + 12 * rank), label + " stamina from all six hits")
		"prism_ricochet":
			t.check(is_equal_approx(_shoot_plate(b), plain), label + " no lingering bonus")
			before -= plain
		"phantom_express":
			expected += 975.0 * (0.04 + 0.03 * rank)
			t.check(clears == 1 + rank, label + " hazard clears")
	expected *= 0.68 * (0.60 + 0.08 * (tier - 1))
	t.check(not b._ultras.active and is_equal_approx(before - b._boss_hp, expected), label + " total damage %.2f expected %.2f" % [before - b._boss_hp, expected])
	t.check(is_equal_approx(b._summary(false).damage_by.get(id,0.0), expected), label + " credits the cast to its own Ultra")


func _opening_trials(b: Boss, belt: Belt, id: String, fps: int) -> void:
	for rank in 3:
		_trial(b, belt, id, [1, 3, 6][rank], rank, fps, true)


func _combat() -> void:
	var j := _practice()
	# Independently exercise the classic sustained bonuses before replacing
	# the build with actual ring purchases for the Ultra trials below.
	j.kit.belt = Belt.new()
	j.kit.belt.collection = true
	var b := _new_boss(j)
	var belt := j.kit.belt
	_passives(b, belt)
	var original := Manager.ULTRAS.duplicate(true)
	for fps in frame_rates:
		for id in Build.ULTRAS:
			_opening_trials(b, belt, id, fps)
			if id in ["annihilator", "solar_guillotine"]:
				_trial(b, belt, id, 6, 2, fps, false)
	t.check(Manager.ULTRAS == original, "upgrades never alter the shared move definitions")
	t.check(Boss.BossAudio.stream_for(&"master_latch").get_length() > 0.0, "mastery has an audible catch")
	b.free()


func _maxed_arena() -> void:
	var b := Boss.new()
	b.configure(Boss.DEFAULT_AMMO, true, true)
	b.equip_maxed_practice()
	b.ai_enabled = false
	b.set_audio_preferences(0.0, 0.0, 0.0, true)
	root.add_child(b)
	b.set_process(false)
	b.skip_intro()
	b.step(1.0 / 60.0)
	var initial := b._hud_view()
	t.check(b._campaign_belt == null and b._journey == null and not b.hud().kit_enabled,
		"maxed practice has neither a player profile nor a campaign workshop")
	t.check(initial.ultra_list.size() == 6 and initial.passives.size() == 6 and initial.ultra_ready,
		"all combat skills are equipped and the first cast is ready")
	for id in Build.ULTRAS:
		var view := b._hud_view()
		t.check(view.ultra_id == id and view.ultra_build.mastered and view.ultra_build.power == 100,
			"cycle to mastered " + id)
		b.cycle_ultra()
	for id in Build.Ring.PASSIVES:
		t.check(b._loadout.ready(id) and b._loadout.skills[id].mastered and b._loadout.trigger(id)
			and b._loadout.cooldowns[id] == 25.0, "maxed arena fires " + id)
	t.check(b.press_action(&"ultra"), "cast from the initial full meter")
	for i in 90:
		b.step(1.0 / 60.0)
		if b._ultras.active:
			break
	t.check(b._ultras.active and b._ultra_charge == 0.0, "practice still spends its meter")
	b._spend(Boss.TICKET_PIECES)
	b._flasks -= 1
	b._second_try = false
	_retry(b)
	var state := b.get_state()
	t.check(state.boss_hp == Boss.BOSS_MAX_HP and state.phase == 1 and state.flasks == 6
		and state.second_try and state.reserve_ammo == Boss.DEFAULT_AMMO and state.magazine == Boss.MAGAZINE_SIZE,
		"practice retry restores the whole fight, both aids and full ammo")
	t.check(b._hud_view().ultra_ready and b._loadout.cooldowns.is_empty()
		and b._loadout.skills.size() == 12, "retry resets every skill and its cooldown")
	b.press_action(&"pause")
	t.check(b.hud()._list.has_node("QuitButton") and not b.hud()._list.has_node("TitleButton")
		and not b.hud()._list.has_node("LobbyButton"), "practice has a direct exit, no campaign travel")
	b.free()
	var normal := Boss.new()
	normal.bring_belt(_practice().kit.belt)
	normal.equip_maxed_practice()
	t.check(normal._loadout.skills.is_empty() and normal.help.is_empty() and normal._ultra_charge == 0.0,
		"practice cannot override an empty campaign belt")
	normal.free()


func _run() -> void:
	root.theme = preload("res://ui/ui_theme.gd").build()
	_catalog()
	if not out:
		_combat()
		_maxed_arena()
	await _bench()
	t.finish(self)
