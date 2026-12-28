extends SceneTree
## No control may overlap, stick out of its frame or lose text, on any menu.
## The last part plants known faults, so this check cannot go blind.
const Fixture = preload("res://verify/focused/fixture.gd")
const Fit = preload("res://verify/ui_fit.gd")
const Shop = preload("res://ui/campaign_shop.gd")
const Menus = preload("res://ui/campaign_menus.gd")
const Port = preload("res://ui/port_counter.gd")
const Hud = preload("res://ui/hud.gd")
const ShiftCounts = preload("res://ui/shift_counts.gd")
const Strip = preload("res://ui/ability_strip.gd")
const Card = preload("res://ui/room_card.gd")
const Options = preload("res://game/options.gd")
const Controls = preload("res://game/controls.gd")
const BossHud = preload("res://game/factory/boss/boss_hud.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Kit = Journey.Kit
const Theming = preload("res://ui/ui_theme.gd")
var t := Fixture.new("ui_fit")
var screen := Control.new()


func _initialize() -> void:
	_run.call_deferred()


func _journey(cash: int) -> Journey:
	var j := Journey.new()
	j.collection = true
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819, "")
	j.kit = Kit.new(true)
	j.tour.kit = j.kit
	j.tour.upgrades = j.kit.levels
	j.drives_paced = false
	j.kit.cash = cash
	return j


func _settle() -> void:
	for i in 3:
		await process_frame


func _clean(label: String, page: Control, frame: Control = null, strip := Rect2()) -> void:
	await _settle()
	var faults := Fit.faults(page, frame, strip)
	t.check(faults.is_empty(), "%s: %s" % [label, "\n   ".join(faults)])


## The fight's screen is drawn, not built from controls, so it reports its own
## plates. None may touch another or leave the screen, in any state, at any shape.
func _fight(boss: BossHud) -> void:
	var long := "He has swept every floor in this hotel, and he intends to sweep the very last of it with you."
	var full := {"state":"fight", "attempts":1, "ultra_charge":1.0, "ultra_ready":true, "ultra_id":"annihilator",
		"ultra_list":["annihilator", "phantom_express", "typhoon_drones"], "reserve_ammo":999999999, "magazine":18, "phase":1}
	var states := {
		"lesson": {"state":"intro"},
		"calm": {},
		"worn": {"player_hp":10.0, "flasks":0, "magazine":2, "spare":18, "shots_left":200, "reserve_ammo":999999, "ultra_charge":0.4, "ultra_ready":false},
		"dry": {"player_hp":10.0, "magazine":0, "reserve_ammo":0, "reserve_empty":true},
		"reloading": {"reloading":true, "reload_progress":0.5},
		"far": {"staggered":true, "stagger_left":0.5, "riposte_gap":22.0},
		"riposte": {"staggered":true, "riposte_ready":true, "riposte_pos":Vector2(640, 300)},
		"exposed": {"open":true, "phase":2},
		"passives ready": {"passives":["supernova", "time_warp"], "passive_cooldowns":{}},
		"passives resting": {"passives":["shock", "disco_ball"], "passive_cooldowns":{"shock":44.6, "disco_ball":9.2}, "ultra_active":true,
			"ultra_ready":false, "ultra_title":"Hyper-Lattice Cage"},
	}
	for id: String in BossHud.UltraManager.ids():
		var spec := BossHud.UltraManager.spec(id)
		states["named " + id] = {"ultra_id":id, "ultra_name":spec.short}
		states["cast " + id] = {"ultra_id":id, "ultra_active":true, "ultra_ready":false, "ultra_title":spec.title}
	for shape: Vector2 in [Vector2(1280, 720), Vector2(1280, 960), Vector2(1720, 720)]:
		var faults := PackedStringArray()
		boss._canvas.set_anchors_preset(Control.PRESET_TOP_LEFT)
		boss._canvas.size = shape
		for label: String in states:
			var view := full.duplicate()
			view.merge(states[label], true)
			boss.show_subtitle("Narrator", long)
			boss._gun_out = 1.0 # The plate of the gun form is one of those that must fit.
			boss.update_view({}, 0.0)
			boss.update_view(view, 0.0)
			await process_frame
			await process_frame
			faults.append_array(_plates(label, boss, shape))
		t.check(faults.is_empty(), "boss fight at %s: %s" % [shape, "\n   ".join(faults)])
	# Prove the check sees something, and that it can fail.
	t.check(boss.painted.size() >= 7, "the fight reports its plates: %s" % [boss.painted.keys()])
	boss.painted["planted"] = Rect2(boss.painted["ammo"].position, Vector2(20, 20))
	boss.cut_text.append("planted")
	t.check(_plates("planted", boss, Vector2(1720, 720)).size() == 2, "a planted overlap and a planted cut are both found")


func _plates(label: String, boss: BossHud, shape: Vector2) -> PackedStringArray:
	var out := PackedStringArray()
	var ids: Array = boss.painted.keys()
	for i in ids.size():
		var a: Rect2 = boss.painted[ids[i]]
		if not Rect2(Vector2.ZERO, shape).grow(-12).encloses(a):
			out.append("%s: %s leaves the screen: %s" % [label, ids[i], a])
		for k in range(i + 1, ids.size()):
			if a.grow(1.0).intersects(boss.painted[ids[k]]):
				out.append("%s: %s touches %s" % [label, ids[i], ids[k]])
	for words in boss.cut_text:
		out.append("%s: text runs out of its plate: %s" % [label, words])
	return out


## The longest words the rooms put on the playing screen.
const GOALS := ["Load the Mail Ship: it sails at 500k   ·   499.9k", "Take the Conductor’s Cam: Piston every 0.5 s",
	"Clocktower Junction: 3 games for Suction +50%   ·   0/3",
	"Velvet Limited: 3 games, +50% suction   2/3", "Follow the curtain: sweep what it drops",
	"Face the boarding sign: Conductor’s Cam", "Play Clocktower Junction: Piston every 0.5 s", "Clear the diamonds: aimed skills +1 m   ·   2/3",
	"Fruit tonic   ·   +60% speed & pull   ·   12/12 pulls", "Uncover a juice: wider suction"]
const PROMPTS := ["E  Press Leaf tonic   ·   +0.8 m reach & wider sweep   ·   12 pulls", "V  Call Collector    B  Supplies",
	"E  Replay The Sunken Grand    G  Station", "V  Step off   ·   Opens after Clocktower Junction and Suitcase 101",
	"Clean 100,000 scraps and hang 2 portraits", "J  Show the way", "V  Call Collector   ·   B  Supplies  ·  Free Motor III",
	"V  Call Collector   ·   B  Supplies  ·  $1,228 refund", "Opens with three seals   ·   0/3 clear", "E  Unload $284,253,852    B  Supplies"]
const NOTICE := "Clocktower Junction complete   ·   2 of 3 won   ·   Venue Surge +25% for 30 s"

func _playing() -> void:
	var tall := 0.0
	for shape: Vector2 in [Vector2(1280, 720), Vector2(1280, 960), Vector2(1720, 720)]:
		for pad in [false, true]:
			for big in [1.0, 1.15, 1.3]:
				Controls.pad_active = pad
				Options.text = big
				var hud := Hud.new()
				screen.add_child(hud)
				hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
				hud.size = shape
				var belt := Kit.Belt.new()
				belt.collection = true
				belt.configure({"shock":1, "overdrive":1, "magnet":1}, 0)
				var strip := Strip.new()
				strip.setup(hud, belt)
				hud.relic_panel.show()
				var faults := PackedStringArray()
				for i in PROMPTS.size():
					hud.update({"room_index":10, "room":"Midnight Express", "mode":"play", "objective":GOALS[i % GOALS.size()],
						"cleaned":99999999, "total":100000000, "cash":284253852, "pending":284253852, "bag":49999999, "capacity":50000000,
						"tool":"Void Vacuum   ·   Motor 11/11", "relic":true, "prompt":PROMPTS[i], "notice":NOTICE if i % 2 else ""})
					ShiftCounts.apply(hud, 99999999, 100000000, 49999999, 50000000)
					hud.relic_hint.hide()
					hud.lane_panel.hide()
					await _settle()
					var where := "'%s'" % PROMPTS[i]
					for fault in Fit.faults(hud, null, Rect2(), Rect2(Vector2.ZERO, shape)):
						faults.append(where + ": " + fault)
					faults.append_array(_plates_apart(hud, where))
				tall = maxf(tall, hud.objective_label.size.y)
				t.check(faults.is_empty(), "playing at %s, %s, text %.0f%%: %s" % [shape, "controller" if pad else "keys", big * 100, "\n   ".join(faults)])
				if shape.x == 1280 and big == 1.3 and pad:
					hud.notice_panel.show()
					hud.notice_panel.global_position = hud.objective_panel.global_position
					t.check("ObjectivePanel lies on NoticePanel" in "\n".join(_plates_apart(hud, "planted")), "a message pushed over the goal is caught")
				hud.free()
	Controls.pad_active = false
	Options.text = 1.0
	t.check(tall > 20.0, "larger text was really laid out")


## No plate of the playing screen may lie on another one.
func _plates_apart(hud: Hud, where: String) -> PackedStringArray:
	var out := PackedStringArray()
	var plates: Array[Control] = []
	for id in ["RoomPanel", "ObjectivePanel", "ProgressPanel", "NoticePanel", "CashPanel", "BagPanel", "RelicPanel", "PromptPanel"]:
		var plate := hud.find_child(id, true, false) as Control
		if plate and plate.is_visible_in_tree():
			plates.append(plate)
	for i in plates.size():
		for k in range(i + 1, plates.size()):
			if plates[i].get_global_rect().intersects(plates[k].get_global_rect()):
				out.append("%s: %s lies on %s" % [where, plates[i].name, plates[k].name])
	return out


## The name and the line of every room card fit the narrowest screen.
func _cards() -> void:
	var faults := PackedStringArray()
	for room: int in Card.TEXT:
		var words: Array = Card.TEXT[room]
		if Theming.font(700, false, 3).get_string_size(words[0].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 62).x > 1280 - 160 \
				or Theming.font(500).get_string_size(words[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x > 1280 - 160:
			faults.append(words[0])
	t.check(faults.is_empty() and Card.TEXT.size() == 13, "every room card fits: %s" % ", ".join(faults))


func _shop() -> void:
	t.check(Rect2(0, 0, Shop.FRAME.x, Shop.BAR).encloses(Shop.STRIP), "the header %s lies in the title bar" % Shop.STRIP)
	for state in ["hand", "service", "middle", "rich", "max", "billions"]:
		var j := _journey(40)
		var k := j.kit
		match state:
			"service":
				j.hotel.fields[0].left = 0
				j.visited = 3
			"middle":
				k.cash = 5000
				k.levels.merge({"vacuum":1, "motor":4, "bag":6, "shock":2, "find":1}, true)
				k.deposit(k.capacity() / 2)
			"rich", "max", "billions":
				k.cash = 284253852 if state != "billions" else 9_999_999_999
				k.levels.merge({"vacuum":1, "motor":10, "bag":13}, true)
				j.tour.riptide = true
				j.tour.temper = Journey.Tour.Temper.values()[-1]
				if state == "max":
					for id: String in Shop.COLLECTION_ROWS + ["shock", "overdrive", "magnet"]:
						k.levels[id] = k.max_level(id)
				for id: String in Kit.Skills.plugin_ids():
					k.belt.set_skill_level(id, k.max_level(id) if state == "max" else 3)
				k.deposit(k.capacity())
		var shop := Shop.new()
		screen.add_child(shop)
		shop.open_shop(j)
		for id: String in shop._visible_ids():
			shop._rows[id].grab_focus()
			await _clean("shop %s, %s" % [state, id], shop, shop._shell, Shop.STRIP)
			if shop._peek.visible:
				shop._toggle_next()
				await _clean("shop %s, %s next" % [state, id], shop, shop._shell, Shop.STRIP)
		shop.free()
	for big in [1.0, 1.3]:
		for pad in [false, true]:
			await _skills(big, pad)
	Options.text = 1.0
	Controls.pad_active = false


## The tree and the loadout with nothing, something and everything learned.
func _skills(big: float, pad: bool) -> void:
	Options.text = big
	Controls.pad_active = pad
	for points in [2, 40, 166]:
		var j := _journey(284253852)
		j.kit.levels.vacuum = 1
		j.kit.belt.legacy_credit = points - 2
		if points > 2:
			for id: String in ["find"] + Shop.Ring.ACTIVES + Shop.Ring.PASSIVES:
				while j.kit.belt.train(id):
					if points < 166:
						break
		var shop := Shop.new()
		screen.add_child(shop)
		shop.open_shop(j)
		var label := "%d points, text %.0f%%, %s" % [points, big * 100, "controller" if pad else "keys"]
		for id: String in ["find"] + Shop.Ring.ACTIVES + Shop.Ring.PASSIVES:
			shop.open_tree(id)
			await _clean("tree %s, %s" % [id, label], shop, shop._shell, Shop.STRIP)
		shop.open_fight_kit(j)
		await _clean("loadout, " + label, shop, shop._shell, Shop.STRIP)
		shop.free()


func _menus() -> void:
	var menus := Menus.new()
	screen.add_child(menus)
	var j := _journey(284253852)
	menus.open_pause(j)
	await _clean("pause, new game", menus)
	j.visited = (1 << 11) - 1
	j.last_away = 7
	j.boss_defeated = true
	menus.open_pause(j)
	await _clean("pause, everything open", menus)
	menus.get_button("OtherRoomsButton").pressed.emit()
	await _clean("all rooms", menus)
	j.completed = true
	j.last_finale = j.FIGHT
	for room in range(2, 11):
		j.rooms[str(room)] = {"map":{}, "live":0}
	j.boss_defeated = false
	j.valley_cleared = true
	j.proprietor = {"losses":128}
	menus.open_places(j)
	await _clean("all rooms from the door, with the fight", menus)
	j.rooms.clear()
	j.completed = false
	j.last_finale = 0
	for works in [false, true]:
		menus.open_works_settings(j.hotel.settings) if works else menus.open_settings(j)
		var panel = menus.find_child("SettingsPanel", true, false)
		for page: String in panel._pages:
			panel.open(page)
			await _clean("%s settings, %s" % ["Works" if works else "hotel", page], menus)
		panel.open("Sound")
	menus.open_works_pause("Confetti Works", j)
	await _clean("Works pause", menus)
	for room in [0, 2, 4]:
		j.current = room
		menus.open_door(j, room + 1)
		menus.finish_report()
		await _clean("door %d" % room, menus)
		menus.open_pause(j)
		await _clean("pause in room %d" % room, menus)
	j.current = 10
	j.completed = true
	j.tour.removed = Journey.TOTALS[10]
	menus.open_pause(j)
	await _clean("last stop", menus)
	menus.free()


func _others() -> void:
	var port := Port.new()
	screen.add_child(port)
	var j := _journey(5000)
	j.kit.levels.vacuum = 1
	j.kit.deposit(j.kit.capacity())
	j.current = 4
	port.open_counter(j)
	await _clean("freight counter", port, port.get_node("PortShell"), Port.STRIP)
	port.free()
	var boss := BossHud.new()
	root.add_child(boss)
	await _settle()
	boss.campaign = j
	boss.show_pause()
	await _clean("boss pause", boss._menu_root)
	boss.show_defeat({"boss_hp_ratio":0.4})
	await _clean("boss defeat", boss._menu_root)
	boss.show_victory({"time_seconds":312.0, "flasks_used":3, "confetti_spent":125000000})
	await _clean("boss victory", boss._menu_root)
	# With every offer and the longest words.
	boss.show_pause(true)
	await _clean("boss pause with the second half", boss._menu_root)
	for source: StringName in BossHud.Advice.BLOWS:
		boss.show_defeat({"boss_hp_ratio":1.0, "last_blow":{"source":source, "locked":false, "seen":false}, "hits":{source:1, &"spin":14, &"crane":15}, "shots_won":30, "shots_next":200}, true)
		await _clean("boss defeat by " + source, boss._menu_root)
	boss.show_defeat({"boss_hp_ratio":1.0}, true)
	await _clean("boss defeat with the second half", boss._menu_root)
	boss.show_victory({"time_seconds":3599.0, "flasks_used":11, "confetti_spent":999000000, "tries":128, "half":true, "second_try":true}, true)
	await _clean("boss victory with everything", boss._menu_root)
	boss.hide_menu()
	await _fight(boss)
	boss.free()


## The key list is longer than its page. The row in use stays whole.
func _keys() -> void:
	var panel: Control = preload("res://ui/settings_panel.gd").new()
	screen.add_child(panel)
	panel.size = Vector2(476, 520)
	for size in [["Normal", 1.0], ["Large", 1.15], ["Largest", 1.3]]:
		panel.update_settings({"text_size": size[1]})
		t.check(panel._fields.text_size.text == size[0], "the settings say %s: %s" % [size[0], panel._fields.text_size.text])
	panel.open("Controls")
	await process_frame
	var hidden := []
	for way in [true, false]:
		var rows: Array = panel._keys.values()
		if not way:
			rows.reverse()
		for key: Button in rows:
			key.grab_focus()
			for i in 3:
				await process_frame
			var top: float = key.global_position.y - panel._scroll.global_position.y
			var left: float = panel._scroll.size.y - top - key.size.y
			var bar: ScrollBar = panel._scroll.get_v_scroll_bar()
			if (top < 34.0 and bar.value > 0.5) or (left < 34.0 and bar.value < bar.max_value - bar.page - 0.5):
				hidden.append(key.name)
	t.check(hidden.is_empty(), "the chosen key is never in the fade of the list: %s" % [hidden])
	panel.free()


# The two faults the user found on 22 December, planted again.
func _planted() -> void:
	var shop := Shop.new()
	screen.add_child(shop)
	# The classic journey still sells its skills on the second page.
	var j := _journey(90000)
	j.collection = false
	j.kit = Kit.new()
	j.tour.kit = j.kit
	j.tour.upgrades = j.kit.levels
	j.kit.cash = 90000
	j.kit.levels.merge({"vacuum":1, "shock":2}, true)
	shop.open_shop(j)
	shop._switch(true)
	shop._rows.shock.grab_focus()
	await _clean("before planting", shop, shop._shell, Shop.STRIP)
	var hub := preload("res://game/controls.gd")
	hub.install(self)
	hub.pad_active = true
	hub._mark()
	t.check(shop._equip[0].text == "LB" and shop._equip[2].text == "R3", "the three places name the controller's buttons: %s" % shop._equip[2].text)
	await _clean("with a controller", shop, shop._shell, Shop.STRIP)
	hub.pad_active = false
	hub._mark()
	t.check(shop._equip[0].text == "Q", "and the keys again")
	shop._back.position.y += 20
	t.check("ShopBack crosses the header strip" in "\n".join(Fit.faults(shop, shop._shell, Shop.STRIP)), "a close button below its strip is caught")
	shop._back.position.y -= 20
	for key: Button in shop._equip:
		key.size.x = 72
	t.check("EquipQ overlaps EquipC" in "\n".join(Fit.faults(shop, shop._shell, Shop.STRIP)), "overlapping key buttons are caught")
	for key: Button in shop._equip:
		key.size.x = 50
	shop._rows.shock.get_node("Name").size.x = 40
	t.check("Name cuts off" in "\n".join(Fit.faults(shop, shop._shell, Shop.STRIP)), "cut-off text is caught")
	shop.free()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	screen.theme = Theming.build()
	root.add_child(screen)
	screen.size = Vector2(1280, 720)
	await _playing()
	_cards()
	await _shop()
	await _menus()
	await _others()
	await _keys()
	await _planted()
	screen.free()
	t.finish(self)
