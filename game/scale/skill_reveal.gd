extends PanelContainer
## A receipt for a committed promotion. No input, save, reward or scene ownership.
const Tour = preload("res://game/scale/tour.gd")
const BoostArt = preload("res://game/scale/boost_art.gd")
const Kit = preload("res://ui/ui_theme.gd")
const DURATION := 3.20
const SETTLE := 0.26
var emblem := TextureRect.new()
var title := Label.new()
var perk := Label.new()
var benefit := Label.new()
var kept := Label.new()
var age := 0.0
var objective: Control

func attach(anchor: Control) -> void:
	name = "SkillReveal"
	theme_type_variation = "AlertPlate"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective = anchor
	objective.item_rect_changed.connect(_place)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",12)
	add_child(row)
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem.custom_minimum_size = Vector2(52,52)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.pivot_offset = Vector2(26,26)
	row.add_child(emblem)
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_theme_constant_override("separation",1)
	row.add_child(copy)
	for item: Label in [title,perk,benefit,kept]:
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		copy.add_child(item)
	title.theme_type_variation = "Eyebrow"
	title.add_theme_font_size_override("font_size",12)
	perk.theme_type_variation = "CardTitle"
	benefit.theme_type_variation = "HudBody"
	kept.theme_type_variation = "Muted"
	kept.add_theme_font_size_override("font_size",14)
	dismiss()

func award(branch: int, tier: int, effect: String, stamped: bool) -> void:
	emblem.texture = BoostArt.skill_icon(branch)
	title.text = "PERMANENT   /   %s %d/2" % [Tour.BRANCHES[branch].to_upper(),tier]
	perk.text = Tour.PERKS[branch][tier-1]
	benefit.text = effect
	kept.text = "Kept fittings, medals + Claim 101" if stamped else "Fittings and medals kept"
	age = 0.0
	show()
	reset_size()
	set_process(true)
	_process(0.0)

func dismiss() -> void:
	hide()
	set_process(false)

func _place() -> void:
	if visible:
		position = Vector2(objective.global_position.x - get_parent_control().global_position.x - 12.0 * pow(1.0-clampf(age/SETTLE,0,1),3.0),
			objective.global_position.y + objective.size.y - get_parent_control().global_position.y + 8.0).round()

func _process(delta: float) -> void:
	age += delta
	if age >= DURATION:
		dismiss()
		return
	_place()
	var u := clampf(age / SETTLE,0,1)
	# Brass catches the light as the branch emblem stamps into its socket.
	emblem.scale = Vector2.ONE * (1.0 - 0.28*pow(1.0-u,3.0) + 0.09*sin(PI*u))
	emblem.modulate = Kit.AMBER.lerp(Color.WHITE,u)
	modulate.a = smoothstep(0.0,0.11,age) * (1.0-smoothstep(DURATION-0.32,DURATION,age))
