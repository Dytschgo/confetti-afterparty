extends "res://ui/skill_dialog.gd"
## The cards of the skill pages. They read the journey and call back; the shop
## saves. `equip` takes a slot and an id, and "" clears that slot.
const Ring = Glow.Ring
const Show = preload("res://ui/show.gd")
const Demo = preload("res://ui/show_skills.gd")

var journey: RefCounted
var keys: Array = []
var equip := Callable()
var reset := Callable()


func _loadout() -> Array:
	var belt = journey.kit.belt
	return belt.equipped_ids() + belt.boss_passives()


## Where does this skill go?
func choose_slot(id: String) -> void:
	var active := id in Ring.ACTIVES
	var slots := _loadout()
	var home := slots.find(id)
	start("Equip " + Glow.skill_name(id))
	words("Choose a key for the rooms. The same three are your Ultras." if active else "Choose a boss slot. In the rooms this passive always works.")
	var first := ""
	for slot in ([0, 1, 2] if active else [3, 4]):
		var there: String = slots[slot]
		var go := func() -> void:
			dismiss()
			equip.call(slot, id)
		var status := "Current" if slot == home else ("Equip" if there.is_empty() else ("Swap" if home >= 0 else "Replace"))
		row("Place%d" % (slot + 1), there, keys[slot], Glow.skill_name(there) if there else "Empty", status,
				P.TEAL_LIGHT if slot == home else P.AMBER, Callable() if slot == home else go)
		if first.is_empty() and slot != home and (there.is_empty() or slot == 2 or slot == 4):
			first = "Place%d" % (slot + 1)
	if home >= 0:
		actions([["Unequip", "Unequip", func() -> void:
			dismiss()
			equip.call(home, ""), false]])
	finish(first)


## What goes into this place?
func edit_slot(slot: int) -> void:
	var active := slot < 3
	var slots := _loadout()
	start("Key %s" % keys[slot] if active else "Boss slot %s" % keys[slot])
	var ids := (Ring.ACTIVES if active else Ring.PASSIVES).filter(func(id: String) -> bool: return journey.kit.level(id) > 0)
	words(("Active skill in the rooms, Ultra in the boss fight." if active else "Passive for the boss fight.") if ids
			else ("Train an active skill first." if active else "Bring two neighbouring skills to level %d to unlock a passive." % Ring.PAIR_LEVEL))
	for id: String in ids:
		var at := slots.find(id)
		var go := func() -> void:
			dismiss()
			equip.call(slot, id)
		row("Pick_" + id, id, "", Glow.skill_name(id), "Current" if at == slot else ("Equip" if at < 0 else "Swap with " + keys[at] if slots[slot] else "Move from " + keys[at]),
				P.TEAL_LIGHT if at == slot else P.AMBER, Callable() if at == slot else go)
	var foot := []
	if slots[slot]:
		foot.append(["ClearSlot", "Clear slot", func() -> void:
			dismiss()
			equip.call(slot, ""), false])
	foot.append(["Done", "Done", dismiss, false])
	actions(foot)
	finish()


func confirm_reset(price: int) -> void:
	var cash: int = journey.kit.cash
	var ranks: Dictionary = journey.kit.belt.training
	var back_points: int = Ring.spent(ranks) - int(ranks.get("find", 0))
	start("Reset skills?")
	figure("Returned", "%d SP" % back_points, P.TEAL_LIGHT if back_points else P.STEEL)
	figure("Cost", P.money(price), P.AMBER)
	var ready := back_points > 0 and cash >= price
	if back_points <= 0:
		words("Nothing to reset yet.", "Body", P.STEEL)
	elif not ready:
		words("You need %s more." % P.money(price - cash), "Body", P.CORAL)
	var confirmed := func() -> void:
		dismiss()
		reset.call()
	actions([["KeepSkills", "Keep skills", dismiss, false], ["ConfirmReset", "Reset", confirmed if ready else Callable(), true]])
	finish("KeepSkills")


## What pays skill points, and how much of it is yours already.
func rewards() -> void:
	var sums: Dictionary = journey.skill_rewards()
	const Training = preload("res://game/campaign/skill_training.gd")
	start("Skill points")
	for line: Array in [["broom", "Clean a stage", Training.CLEAR, sums.stages], ["game", "Win a stage game", Training.WIN, sums.games],
			["trophy", "Finish a collection", Training.SET_BONUS, sums.sets]]:
		_source(line[0], line[1], "+%d" % line[2], "%d SP" % line[3])
	_source("gift", "Welcome gift", "", "%d SP" % (sums.start + sums.legacy))
	figure("Spent", "−%d SP" % sums.spent, P.STEEL)
	figure("To spend", "%d SP" % (sums.earned - sums.spent), P.AMBER)
	actions([["Done", "Done", dismiss, true]])
	finish()


func _source(sign: String, title: String, each: String, total: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	line.custom_minimum_size.y = 34
	_rows.add_child(line)
	line.add_child(Show.Glyph.new(sign, 22.0))
	for part: Array in [[title, "Body", 17, P.IVORY], [each, "HudValue", 17, P.AMBER], [total, "HudValue", 17, P.TEAL_LIGHT]]:
		var label := Label.new()
		label.theme_type_variation = part[1]
		label.add_theme_font_size_override("font_size", part[2])
		label.add_theme_color_override("font_color", part[3])
		label.size_flags_vertical = SIZE_SHRINK_CENTER
		label.text = part[0]
		if part[0] == title:
			label.size_flags_horizontal = SIZE_EXPAND_FILL
		else:
			label.custom_minimum_size.x = 64
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(label)
	rule()


## Three moving pictures: train, pair up, equip.
func help() -> void:
	start("How to play", 900.0)
	var pad: bool = Controls.pad_active
	var confirm: String = Controls.pad_name(KEY_ENTER, "menu") if pad else "mouse1"
	var acts := [
		["Train", func(on: Control, t: float) -> void: Demo.train(on, t, confirm)],
		["Two at level %d open a passive" % Ring.PAIR_LEVEL, Demo.pair],
		["Equip", func(on: Control, t: float) -> void:
			if pad:
				Demo.place(on, t, keys, Controls.pad_name(KEY_N, "menu"), confirm)
			else:
				Demo.drag(on, t, keys)],
	]
	var line := HBoxContainer.new()
	line.name = "Pictures"
	line.add_theme_constant_override("separation", 18)
	_rows.add_child(line)
	for act: Array in acts:
		var frame := PanelContainer.new()
		frame.size_flags_horizontal = SIZE_EXPAND_FILL
		frame.add_theme_stylebox_override("panel", P.A.glass("stat_plate", [10, 16, 10, 14]))
		line.add_child(frame)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 12)
		frame.add_child(column)
		var picture := Show.new(act[1], Vector2(240, 176), 4.2)
		picture.still = bool(journey.hotel.settings.get("reduce_motion", false)) if journey.hotel else false
		column.add_child(picture)
		var title := Label.new()
		title.theme_type_variation = "HudBody"
		title.add_theme_font_size_override("font_size", 17)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.text = act[0]
		column.add_child(title)
	actions([["SeeRewards", "How to earn SP", rewards, false], ["Done", "Done", dismiss, true]])
	finish("Done")
