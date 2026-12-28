extends SceneTree
## The skill tree and the loadout of Supplies on a real journey: training, a
## failed save, the five slots by mouse, keyboard and card, the reset, Escape,
## the way through the fight kit, and the fit of every state.
## Headless by default. For pictures:
##   python scripts/gpu_run.py -- --script res://verify/focused/skill_tree_shop.gd -- --out=C:/tmp/tree
const Fixture = preload("res://verify/focused/fixture.gd")
const Fit = preload("res://verify/ui_fit.gd")
const Shop = preload("res://ui/campaign_shop.gd")
const Theming = preload("res://ui/ui_theme.gd")
const Journey = Shop.Journey
const Kit = Journey.Kit
const Ring = Shop.Ring
const Controls = Shop.Controls
const TRAIN := "phantom_express"
const DRONES := "typhoon_drones"
const STAR := "annihilator"


## The real rules without a disk. A save can be made to fail.
class Practice extends Journey:
	var writable := true

	func checkpoint(_snap: Dictionary = {}, _background := false, _urgent := false) -> bool:
		return writable


class Listener extends Node:
	var heard: Array[int] = []

	func _input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed:
			heard.append(event.keycode)


var t := Fixture.new("skill-tree-shop")
var screen := Control.new()
var room := Listener.new()
var shop := Shop.new()
var cues: Array[StringName] = []
var trained: Array[String] = []
var changes := 0
var exits := 0
var out := Fixture.arg("out")


func _initialize() -> void:
	if out:
		DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _journey(points: int, cash := 90_000_000) -> Practice:
	var j := Practice.new()
	j.collection = true
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819, "")
	j.kit = Kit.new(true)
	j.tour.kit = j.kit
	j.tour.upgrades = j.kit.levels
	j.drives_paced = false
	j.kit.cash = cash
	j.kit.levels.vacuum = 1
	j.kit.belt.legacy_credit = points - 2
	return j


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _mouse(pos: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = pos
	event.global_position = pos
	event.pressed = down
	root.push_input(event, true)


func _move(from: Vector2, to: Vector2) -> void:
	for i in 5:
		var event := InputEventMouseMotion.new()
		event.position = from.lerp(to, i / 4.0)
		event.global_position = event.position
		event.relative = (to - from) / 4.0
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(event, true)


func _at(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _click(c: Control) -> void:
	_mouse(_at(c), true)
	_mouse(_at(c), false)


func _drag(from: Vector2, to: Vector2, finish := true) -> void:
	_mouse(from, true)
	_move(from, to)
	if finish:
		_mouse(to, false)


func _focus() -> String:
	var owner := root.gui_get_focus_owner()
	return str(owner.name) if owner else ""


func _belt() -> Array:
	return shop._journey.kit.belt.equipped_ids() + shop._journey.kit.belt.boss_passives()


func _shot(label: String) -> void:
	if out:
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(label + ".png"))


func _clean(label: String) -> void:
	for i in 3:
		await process_frame
	var page: Control = shop._dialog if shop._asking() else shop
	var faults := Fit.faults(page, null if shop._asking() else shop._shell, Shop.STRIP)
	for l: Label in page.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.autowrap_mode != TextServer.AUTOWRAP_OFF and not l.text.is_empty() \
				and l.get_visible_line_count() < l.get_line_count():
			faults.append("%s loses a line: %s" % [l.name, l.text])
	if shop._tree_open:
		var pane: Control = shop._tree.detail
		if pane.get_combined_minimum_size().y > shop._tree.size.y - 72.0 + 0.5:
			faults.append("the details are too tall: %s" % pane.get_combined_minimum_size().y)
	t.check(faults.is_empty(), "%s fits: %s" % [label, "\n   ".join(faults)])
	await _shot(label.replace(" ", "-").replace(",", ""))


func _run() -> void:
	root.size = Vector2i(1280, 720)
	screen.theme = Theming.build()
	var back := ColorRect.new()
	back.color = Color("3b5a63")
	screen.add_child(back)
	back.size = Vector2(1280, 720)
	root.add_child(room)
	room.add_child(screen)
	screen.size = Vector2(1280, 720)
	screen.add_child(shop)
	shop.cue.connect(func(id: StringName) -> void: cues.append(id))
	shop.skill_trained.connect(func(id: String) -> void: trained.append(id))
	shop.kit_changed.connect(func() -> void: changes += 1)
	shop.closed.connect(func() -> void: exits += 1)
	await _older()
	await _first_steps()
	await _slots()
	await _reset()
	await _paths()
	await _fight_kit()
	await _every_state()
	await _controller()
	room.free()
	t.finish(self)


func _older() -> void:
	var old := _journey(2)
	old.collection = false
	shop.open_shop(old)
	shop.open_tree()
	shop.open_loadout()
	t.check(not shop._tree_tab.visible and not shop._loadout_tab.visible and not shop._points.visible and not shop._tree_open and shop._tree == null,
			"an older campaign has no tree, loadout or points")
	_key(KEY_PAGEDOWN)
	t.check(shop._abilities and shop._rows.shock.is_visible_in_tree() and shop._rows.find.is_visible_in_tree(), "it keeps its list of skills for cash")
	shop.close_shop()


func _first_steps() -> void:
	var j := _journey(9)
	shop.open_shop(j)
	t.check(shop._points.text == "9 SP" and shop._heads().map(func(b: Button) -> String: return b.text) == ["Upgrades", "Skill tree"],
			"two pages and the points: the loadout waits for the Works")
	t.check("luck" in shop._visible_ids() and Ring.ACTIVES.all(func(id: String) -> bool: return not shop._rows.has(id))
			and ["shock", "magnet", "overdrive", "find"].all(func(id: String) -> bool: return not shop._rows[id].visible), "Luck is equipment, and no skill is sold for cash")
	await _clean("upgrades")
	_key(KEY_PAGEDOWN)
	var tree := shop._tree
	t.check(shop._tree_open and _focus() == "Node_find" and not shop._buy.is_visible_in_tree() and shop._points.visible, "a shoulder button turns to the tree, on Find")
	t.check(tree.nodes.size() == 13 and tree.state("find") == "ready" and tree.state(TRAIN) == "locked", "Find comes first")
	await _clean("new tree")
	_key(KEY_UP)
	_key(KEY_ENTER)
	t.check(_focus() == "Node_find" and j.skill_points() == 9, "a locked skill leads back to Find: " + _focus())
	j.writable = false
	_key(KEY_ENTER)
	t.check(j.skill_points() == 9 and "No points were spent" in tree._hint.text and cues.back() == &"shop_denied" and changes == 0, "a failed save says so")
	await _clean("failed save")
	j.writable = true
	_key(KEY_ENTER)
	t.check(j.kit.level("find") == 1 and j.skill_points() == 8 and trained == ["find"] and changes == 1 and shop._points.text == "8 SP", "Enter unlocks Find")
	_key(KEY_UP)
	t.check(_focus() == "Node_" + TRAIN and tree.selected == TRAIN and tree.state(TRAIN) == "ready", "up from Find is twelve o'clock: " + _focus())
	_click(tree.nodes[DRONES])
	t.check(tree.selected == DRONES and j.skill_points() == 8, "a click chooses and spends nothing")
	await _clean("a skill to learn")
	_click(tree.train_button)
	t.check(j.kit.level(DRONES) == 1 and _belt()[0] == DRONES and tree.slots[0].id == DRONES, "the button trains, and the first skill takes the first slot")
	t.check(tree.detail._level.text == "Level 1 / 6" and "2 SP" in tree.train_button.text, "the page follows")
	for i in 2:
		tree.train_button.pressed.emit()
	t.check(j.skill_points() == 2 and j.kit.level(DRONES) == 3, "each level costs its number")
	tree.train_button.pressed.emit()
	t.check(j.skill_points() == 2 and tree.train_button.disabled and tree.train_button.text == "Need 2 more SP", "short of points: " + tree.train_button.text)
	tree.select("overdrive", true)
	t.check(tree.train_button.disabled and "level 3" in tree.train_button.text and tree.detail.links.size() == 2, "a passive names its two skills")
	await _clean("a locked passive")
	_key(KEY_ENTER)
	t.check(tree.selected == TRAIN and _focus() == "Node_" + TRAIN, "Enter goes to the one that is missing")
	j.kit.belt.legacy_credit = 60
	shop.refresh()
	for i in 2:
		tree.train_button.pressed.emit()
	t.check(tree.detail.gains(TRAIN) == ["overdrive"] and tree.detail._head.text == "UNLOCKS AT LEVEL 3", "before the third level the page says what it opens")
	await _clean("before a passive")
	tree.train_button.pressed.emit()
	t.check(j.kit.level("overdrive") == 1 and "Unlocked Overdrive" in tree._hint.text and _belt()[3] == "overdrive", "the pair opens the passive: " + tree._hint.text)
	await _clean("a passive opened")
	var shown := tree.detail._about.text
	_key(KEY_V)
	t.check(tree.detail.boss and tree.detail._about.text != shown, "V shows the same skill in the boss fight")
	await _clean("the boss side")
	_key(KEY_V)


func _slots() -> void:
	var tree := shop._tree
	var j := shop._journey
	shop.train("solar_guillotine")
	shop.train(STAR)
	t.check(_belt().slice(0, 3) == [DRONES, TRAIN, "solar_guillotine"], "new skills fill the empty slots: %s" % [_belt()])
	var before := changes
	_drag(_at(tree.nodes[STAR]), _at(tree.slots[0]))
	t.check(_belt()[0] == STAR and changes == before + 1 and tree.selected != "find", "drag in to equip")
	_drag(_at(tree.slots[0]), _at(tree.slots[1]))
	t.check(_belt().slice(0, 2) == [TRAIN, STAR] and "swapped" in tree._hint.text, "drag between slots to swap")
	_drag(_at(tree.slots[1]), _at(tree.nodes.find))
	t.check(_belt()[1] == "" and tree.slots[1].id == "" and "unequipped" in tree._hint.text, "drag out to unequip")
	await _clean("an empty slot")
	_drag(_at(tree.slots[0]), _at(tree._hint))
	t.check(_belt()[0] == TRAIN, "letting go on the belt itself changes nothing")
	_drag(_at(tree.nodes[STAR]), _at(tree.slots[3]))
	t.check(_belt()[3] == "overdrive", "an active skill does not fit a boss slot")
	_drag(_at(tree.nodes.magnet), _at(tree.slots[4]))
	t.check(_belt()[4] == "", "a locked skill cannot be picked up")
	# Escape puts a held skill back and goes no further.
	_drag(_at(tree.slots[0]), _at(tree.nodes.find), false)
	t.check(tree.drag.holding() and tree.drag._hint == "Release to unequip", "a held skill says what letting go does")
	await _shot("held skill")
	_key(KEY_ESCAPE)
	t.check(not tree.drag.holding() and shop._tree_open and _belt()[0] == TRAIN, "Escape puts it back and stays on the page")
	_mouse(_at(tree.nodes.find), false)
	t.check(_belt()[0] == TRAIN and not shop._asking(), "and the release after it does nothing")
	_drag(_at(tree.slots[0]), _at(tree.nodes.find), false)
	tree.drag.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_mouse(_at(tree.nodes.find), false)
	t.check(_belt()[0] == TRAIN, "a lost window puts it back too")
	# The keyboard, with the player's own keys.
	tree.select(STAR, true)
	_key(KEY_C)
	t.check(_belt()[1] == STAR, "C equips the chosen skill")
	_key(KEY_N)
	t.check(shop._asking() and _focus() in ["Place1", "Place3"], "the equip key opens the slots: " + _focus())
	await _clean("choose a slot")
	_key(KEY_ESCAPE)
	t.check(not shop._asking() and shop._tree_open and _focus() == "Node_" + STAR, "Escape closes the card and gives the focus back")
	j.writable = false
	_key(KEY_X)
	t.check(_belt()[1] == STAR and _belt()[2] == "solar_guillotine" and "unchanged" in tree._hint.text, "a failed save keeps the slots")
	j.writable = true
	_key(KEY_X)
	t.check(_belt()[2] == STAR and _belt()[1] == "solar_guillotine", "X swaps")
	_click(tree.slots[2])
	t.check(shop._asking() and not shop._dialog.find_child("ClearSlot", true, false).disabled, "a click on a slot opens its card")
	await _clean("edit a slot")
	shop._dialog.find_child("ClearSlot", true, false).pressed.emit()
	t.check(_belt()[2] == "" and not shop._asking(), "Clear slot empties it")
	_click(tree.slots[4])
	await _clean("a boss slot")
	shop._dialog.dismiss()
	shop.equip(4, "overdrive")
	t.check(_belt().slice(3) == ["", "overdrive"], "a passive moves to an empty boss slot")
	# The same five places on the loadout.
	_key(KEY_L)
	t.check(not shop._loadout_open() and shop._tree_open, "there is no loadout away from the Works")
	shop.close_shop()
	shop.open_shop(j, {"foil_room": j.WORKS})
	t.check(shop._loadout_tab.visible, "the Works have one")
	shop.open_tree()
	_key(KEY_L)
	t.check(shop._loadout_open() and not shop._tree_open and _focus() == "Slot1", "L turns to the loadout: " + _focus())
	await _clean("loadout")
	var page := shop._loadout
	_drag(_at(page.medals[STAR]), _at(page.slots[2]))
	t.check(_belt()[2] == STAR, "the loadout takes a dragged skill")
	_drag(_at(page.slots[2]), _at(page.slots[0]))
	t.check(_belt()[0] == STAR and _belt()[2] == TRAIN, "swaps")
	_drag(_at(page.slots[4]), _at(page._title))
	t.check(_belt()[4] == "", "and lets go")
	page.medals[DRONES].grab_focus()
	_key(KEY_Q)
	t.check(_belt()[0] == DRONES, "a key equips the medallion in focus")
	_key(KEY_ESCAPE)
	t.check(not shop._loadout_open() and shop._rows[shop._picked].has_focus() and exits == 0, "Escape goes back to the upgrades")
	shop.close_shop()
	shop.open_shop(j)


func _reset() -> void:
	var j := shop._journey
	shop.open_tree()
	var tree := shop._tree
	var points := j.skill_points()
	var spent: int = Ring.spent(j.kit.belt.training) - 1
	var cash := j.kit.cash
	_key(KEY_R)
	t.check(shop._asking() and _focus() == "KeepSkills" and j.kit.cash == cash, "a reset asks first, on the safe answer")
	await _clean("reset")
	_key(KEY_ENTER)
	t.check(not shop._asking() and j.skill_points() == points, "Keep skills keeps them")
	j.kit.cash = 40
	shop._card().confirm_reset(Shop.RESET_PRICE)
	t.check(shop._dialog.find_child("ConfirmReset", true, false).disabled, "without the money there is nothing to confirm")
	await _clean("reset too dear")
	shop._dialog.dismiss()
	j.kit.cash = cash
	_click(tree.reset_button)
	shop._dialog.find_child("ConfirmReset", true, false).pressed.emit()
	t.check(j.skill_points() == points + spent and j.kit.cash == cash - Shop.RESET_PRICE and j.kit.level("find") == 1 and _belt() == ["", "", "", "", ""]
			and "Returned %d SP" % spent in tree._hint.text, "the reset returns the points and keeps Find")
	shop._card().confirm_reset(Shop.RESET_PRICE)
	await _clean("nothing to reset")
	shop._card().rewards()
	await _clean("rewards")
	shop._card().help()
	await _clean("how to play")
	Controls.pad_active = true
	shop.controls_changed()
	shop._card().help()
	await _clean("how to play on a controller")
	shop._dialog.dismiss()
	await _clean("controller")
	Controls.pad_active = false
	shop.controls_changed()


## Every control can be reached, and arrows follow the ring.
func _paths() -> void:
	var tree := shop._tree
	tree.select("find", true)
	for page in ["tree", "loadout"]:
		if page == "loadout":
			var j := shop._journey
			shop.close_shop()
			shop.open_shop(j, {"foil_room": j.WORKS})
			shop.open_loadout()
		await process_frame
		var seen := {}
		var at := root.gui_get_focus_owner()
		var broken := []
		for i in 40:
			seen[at.name] = true
			var next := at.get_node(at.focus_next) as Control
			if not next.is_visible_in_tree() or next.get_node(next.focus_previous) != at:
				broken.append("%s to %s" % [at.name, next.name])
			at = next
		var all := shop._shell.find_children("*", "BaseButton", true, false).filter(func(b: BaseButton) -> bool: return b.is_visible_in_tree() and b.focus_mode == Control.FOCUS_ALL)
		t.check(broken.is_empty() and all.all(func(b: BaseButton) -> bool: return seen.has(b.name)), "Tab visits everything on the %s: %d of %d %s" % [page, seen.size(), all.size(), broken])
	shop.open_tree()
	var reached := {"find": true}
	var open := ["find"]
	while open:
		var from: Button = tree.nodes[open.pop_back()]
		for way in ["left", "right", "top", "bottom"]:
			var to := from.get_node(from.get("focus_neighbor_" + way))
			if to in tree.nodes.values() and not reached.has(to.id):
				reached[to.id] = true
				open.append(to.id)
	t.check(reached.size() == 13, "the arrows reach all thirteen: %s" % [reached.keys()])
	_key(KEY_F)
	t.check(_focus() == "Node_find", "F goes to Find")
	var heard := room.heard.size()
	_key(KEY_ESCAPE)
	t.check(not shop._tree_open and exits == 0 and room.heard.size() == heard, "Escape leaves the tree, not the shop")
	_key(KEY_ESCAPE)
	t.check(room.heard.back() == KEY_ESCAPE, "the next one belongs to the room")
	shop.close_shop()
	t.check(shop._covered.is_empty() and not shop._tree_open and not shop._loadout_open(), "closing the shop closes its pages")


func _fight_kit() -> void:
	var j := _journey(60, 40)
	shop.open_fight_kit(j)
	t.check(shop._loadout_open() and shop._heads().map(func(b: Button) -> String: return b.text) == ["Skill tree", "Loadout"] and "Works" in shop._loadout.done.text,
			"the Works open the loadout, without cash upgrades")
	await _clean("an empty kit")
	_key(KEY_PAGEUP)
	t.check(shop._tree_open, "the tree is one page away")
	for id in ["find", TRAIN]:
		shop.train(id)
	_key(KEY_ESCAPE)
	t.check(shop._loadout_open() and shop._loadout.slots[0].id == TRAIN and exits == 0, "and Escape comes back to the kit")
	_key(KEY_ESCAPE)
	t.check(exits == 1, "Escape on the kit asks the host to close")
	shop.close_shop()
	Controls.scope = "fight"
	shop.open_fight_kit(j, true)
	shop.open_tree(TRAIN)
	_key(KEY_X)
	t.check(_belt() == ["", "", TRAIN, "", ""], "the room keys also equip between attempts")
	shop.open_loadout()
	t.check("fight menu" in shop._loadout.done.text and shop._loadout._title.text == "Next attempt", "the page says when it counts")
	await _clean("between attempts")
	shop._loadout.done.pressed.emit()
	t.check(exits == 2, "the button closes it")
	shop.close_shop()
	Controls.scope = "rooms"


func _pad_button(btn: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = btn
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
		await process_frame


## Exercise the controller mappings through the input hub, including the room's Back event.
func _controller() -> void:
	Controls.install(self)
	var j := _journey(2)
	shop.open_shop(j)
	await process_frame
	await _pad_button(JOY_BUTTON_RIGHT_SHOULDER)
	t.check(shop._tree_open and _focus() == "Node_find" and Controls.pad_active, "RB opens the tree at Find")
	if not shop._tree_open:
		shop.close_shop()
		return
	var tree := shop._tree
	await _pad_button(JOY_BUTTON_A)
	t.check(j.kit.level("find") == 1 and j.skill_points() == 1, "A trains Find once for one SP")
	await _pad_button(JOY_BUTTON_DPAD_UP)
	t.check(tree.selected == TRAIN, "D-pad moves from Find to Juggernaut Express")
	await _pad_button(JOY_BUTTON_A)
	t.check(j.kit.level(TRAIN) == 1 and _belt()[0] == TRAIN and j.skill_points() == 0, "A trains and auto-equips")
	var was_boss := tree.detail.boss
	var description := tree.detail._about.text
	await _pad_button(JOY_BUTTON_Y)
	t.check(tree.detail.boss != was_boss and tree.detail._about.text != description, "Y switches between cleaning and boss effects")
	await _pad_button(JOY_BUTTON_Y)
	t.check(tree.detail.boss == was_boss and tree.detail._about.text == description, "Y restores the previous view")
	await _pad_button(JOY_BUTTON_X)
	t.check(shop._asking() and _focus() == "Place2", "X opens the first free slot")
	await _pad_button(JOY_BUTTON_B)
	t.check(not shop._asking() and shop._tree_open and _focus() == "Node_" + TRAIN and _belt()[0] == TRAIN, "B closes the picker without changing the loadout")
	await _pad_button(JOY_BUTTON_X)
	await _pad_button(JOY_BUTTON_A)
	t.check(not shop._asking() and _belt().slice(0, 2) == ["", TRAIN] and j.skill_points() == 0, "X and A move the skill to the second slot for free")
	await _pad_button(JOY_BUTTON_X)
	await _pad_button(JOY_BUTTON_DPAD_UP)
	await _pad_button(JOY_BUTTON_A)
	t.check(not shop._asking() and TRAIN not in _belt() and j.kit.level(TRAIN) == 1, "Unequip clears the slot and keeps the trained skill")
	await _pad_button(JOY_BUTTON_RIGHT_SHOULDER)
	t.check(not shop._loadout_open() and not shop._tree_open and shop.visible, "RB goes round to Upgrades, never to a loadout")
	var heard := room.heard.size()
	await _pad_button(JOY_BUTTON_B)
	t.check(room.heard.size() == heard + 1 and room.heard.back() == KEY_ESCAPE, "B sends the close request to the room")
	shop.close_shop()
	var before := exits
	Controls.scope = "fight"
	shop.open_fight_kit(j, true)
	await process_frame
	await _pad_button(JOY_BUTTON_LEFT_SHOULDER)
	t.check(shop._tree_open, "LB opens the tree from the fight kit")
	await _pad_button(JOY_BUTTON_RIGHT_SHOULDER)
	t.check(shop._loadout_open() and _focus() == "Slot1", "RB switches to the loadout")
	await _pad_button(JOY_BUTTON_LEFT_SHOULDER)
	await _pad_button(JOY_BUTTON_B)
	t.check(shop._loadout_open() and exits == before, "B returns to the fight loadout")
	await _pad_button(JOY_BUTTON_B)
	t.check(exits == before + 1, "B asks the host to close the fight kit just once")
	shop.close_shop()
	Controls.scope = "rooms"


func _every_state() -> void:
	var j := _journey(166, 9_999_999_999)
	j.kit.levels.merge({"motor": 10, "bag": 13}, true)
	j.kit.deposit(j.kit.capacity())
	j.hotel.settings.reduce_motion = true
	shop.open_shop(j)
	shop.open_tree()
	var tree := shop._tree
	t.check(tree.modulate.a == 1.0, "reduced motion opens the page at once")
	shop.train("find")
	t.check(tree.nodes.find._spark == 0.0, "and shows no burst")
	for top in [1, 2, 3, 6]:
		for id: String in Ring.ACTIVES:
			while j.kit.level(id) < top:
				if not j.train_skill(id):
					break
		if top == 6:
			for id: String in Ring.PASSIVES:
				while j.train_skill(id):
					pass
		shop.refresh()
		for id: String in tree.nodes:
			tree.select(id, true)
			for boss in ([false, true] if id != "find" else [false]):
				tree.detail.set_mode(boss)
				await _clean("level %d %s%s" % [top, id, " boss" if boss else ""])
	t.check(tree.state(TRAIN) == "maxed" and tree.state("magnet") == "maxed" and tree.node("find").name == "Afterglow", "everything can be mastered: %d SP left" % j.skill_points())
	t.check(tree.train_button.disabled and tree.train_button.text == "Maximum level", "a mastered skill offers nothing")
	shop.open_fight_kit(j)
	await _clean("a full loadout")
	shop._card().edit_slot(0)
	await _clean("six skills for one slot")
	shop._dialog.dismiss()
	shop.close_shop()
