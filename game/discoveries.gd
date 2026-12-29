extends Node
## Only presents earned items. Ownership, saving and rewards stay in the two games.
signal closed
const Reveal = preload("res://ui/collectible_reveal.gd")
const Drop = preload("res://game/collectible_drop.gd")
const KeyLore = preload("res://game/campaign/key_lore.gd")
const KEY_BENEFIT := "Free Store Upgrade · +1 bag slot"
const SKATE = preload("res://assets/props/disco-skate.glb")
const REMOTE = preload("res://assets/props/stage-remote.glb")
var drop := Drop.new()
var current: Reveal
var reduced_motion := false
var pending: Array[StringName] = []

func _ready() -> void:
	add_child(drop)

func warm() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var trial := Reveal.new()
	add_child(trial)
	trial.warm(SKATE.instantiate())

func hotel(item: StringName, level: float, spent: bool, replay := false) -> void:
	if item == &"skate":
		_open(SKATE.instantiate(), "Disco Skate", "+10% speed, +15 bag", "", level, true, replay)
	elif spent:
		_open(REMOTE.instantiate(), "Stage Remote", "Stage fan activated", "", level, true, replay)
	else:
		_open(REMOTE.instantiate(), "Stage Remote", "Stage fan unlocked", "Clear the striped runway, then press E beside the fan.", level, true, replay)

func guest_key(key: Node3D, stage: int, tip: int, level: float, dialogue: bool, replay := false,
		on_floor := false, new_slot := false, upgrade_text := "", campaign := false, upgrade_detail := "") -> void:
	if campaign or not upgrade_text.is_empty():
		var title := KeyLore.title(stage)
		var hint := KeyLore.hint(stage)
		var banner := "Key returned"
		if not replay:
			if upgrade_text.is_empty():
				banner = "All Store Upgrades Maxed"+(" · +1 bag slot" if new_slot else "")
			else:
				banner = "Free upgrade · " + upgrade_text
				if upgrade_detail:
					hint = upgrade_detail+"\n"+hint
		_open(key,title,banner,hint,level,dialogue,replay)
		_fit_key_card()
		if not replay and not upgrade_text.is_empty():
			current.button.text = "Equip upgrade"
			current.button.accessibility_name = "Equip free "+upgrade_text+", "+upgrade_detail
		return
	# Standalone tours retain their original cash economy and gallery clue.
	var detail := "The guest got a spare. Your tip is in your wallet and the key is back at the station."
	if stage == 0:
		var clue := "Look for his portrait on the Ballroom floor." if on_floor else "His portrait belongs in the east gallery."
		detail = "“By the confetti,” he said. That narrowed it down. " + clue
	if new_slot and not replay:
		detail += " The extra bag slot stays with you."
	var reward := "Tip already paid" if replay else "+$%d tip" % tip
	_open(key, "Room %d" % (101 + stage), reward, detail, level, dialogue, replay)

func service_part(model: Node3D, title: String, benefit: String, detail: String, level: float, dialogue: bool, replay: bool) -> void:
	_open(model, title, benefit, detail, level, dialogue, replay)
	if benefit == KEY_BENEFIT:
		_fit_key_card()
		return
	# These mechanisms all have a front face, including the unusually deep cam.
	current.face_front()

# The key stories need more space than the short service-part descriptions.
# Fit the actual theme font, including platforms using a fallback face.
func _fit_key_card() -> void:
	current.button.text = "OK"
	current.button.position.y = 414
	for child in current.panel.get_children():
		var line := child as Label
		if line == null:
			continue
		var size: int
		var height: int
		match line.theme_type_variation:
			&"Display":
				size = 30
				height = 86
			&"Heading":
				size = 22
				line.position.y = 188
				height = 58
			&"BodyDark":
				line.position.y = 246
				height = 150
				line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
				size = 18
			_:
				continue
		# A wrapped Label may have grown beyond its requested rectangle
		# before the font changes. Fit against the authored space, then reset
		# its height so centering never pushes a line under the button.
		line.clip_text = true
		line.add_theme_constant_override("line_spacing", 1)
		for px in range(size, 13, -1):
			line.add_theme_font_size_override("font_size", px)
			line.size.y = height
			var count := line.get_line_count()
			if count * line.get_line_height() + count - 1 <= height:
				break

func _open(model: Node3D, title: String, benefit: String, detail: String, level: float, dialogue: bool, replay: bool) -> void:
	current = Reveal.new()
	current.reduced_motion = reduced_motion
	add_child(current)
	current.dismissed.connect(_done, CONNECT_ONE_SHOT)
	current.present(model, title, benefit, detail)
	if not replay:
		drop.play_drop(level, dialogue)

func _done() -> void:
	current = null
	closed.emit()
