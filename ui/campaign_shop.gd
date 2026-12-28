extends Control
## One shop for the eleven connected rooms, the Works and the fight. Upgrades
## cost cash: the host dispatches, checks the price, saves and calls refresh()
## on either outcome. The list on the right picks one item; the left side shows
## it moving, what the next level changes and one button to buy it.
## Skills cost skill points: the ring and the loadout ask the journey, which
## saves before it answers. Older campaigns keep their list of skills for cash.
signal purchase(id: String)
# Older campaigns only: the kit rebinds at once, the host saves.
signal skill_swapped(slot_index: int, id: String)
signal focused(id: String)
signal closed
# A sound by its name, for the hosts' play_ui.
signal cue(id: StringName)
# Skill points were spent and saved; the belt may hold a new skill.
signal skill_trained(id: String)
# After every saved change of the skills or their slots.
signal kit_changed

const Journey = preload("res://game/campaign/journey.gd")
const Kit = Journey.Kit
const Tour = Journey.Tour
const Belt = Kit.Belt
const Skills = Kit.Skills
const Stride = Kit.Stride
const Plates = preload("res://ui/ui_assets.gd")
const P = preload("res://ui/ui_theme.gd")
const Quiet = preload("res://ui/quiet_list.gd")
const CloseButton = preload("res://ui/close_button.gd")
const Art = preload("res://ui/ui_art.gd")
const Boost = preload("res://game/scale/boost_art.gd")
const Turntable = preload("res://ui/vacuum_preview_3d.gd")
const SkillStage = preload("res://ui/skill_preview_3d.gd")
const SkillTree = preload("res://ui/skill_tree.gd")
const Loadout = preload("res://ui/loadout_page.gd")
const SkillCards = preload("res://ui/skill_cards.gd")
const Glow = preload("res://ui/afterglow.gd")
const Ring = Glow.Ring
const RESET_PRICE: int = preload("res://game/campaign/skill_training.gd").RESET_PRICE
const ICON := {"wide":"width", "bag":"capacity", "speed":"speed", "tips":"value", "empty":"unload",
		"temper":"crown"}
const FRAME := Vector2(1200,676)
const SUPPLY_ROWS := ["motor","wide","speed","bag","tips","empty","walk","sprint"]
# Collection 06 (k.collection==true): storage is its own line and the machine
# lines read top to bottom as power, pull, rhythm, width and reach. Pull and
# reach exist only in this mode.
const COLLECTION_ROWS := ["motor","pull","speed","wide","reach","bag","walk","sprint","empty","tips","luck"]
# Rows whose upgrade is fitted to the machine, so the turntable shows it.
## The Lobby's answer to "how much more until the first vacuum?".
var first_tool_help := Callable()
const MACHINE_ROWS := ["service","vacuum","motor","pull","speed","wide","reach","bag"]
# Used only if the kit has no label yet, so a receipt never reads "pull".
const FALLBACK := {"pull":"Pull Power", "reach":"Reach"}
const MINUS := "−"
const ROMAN := Journey.DRIVE_NUMERALS
const FIND_SECONDS := preload("res://game/campaign/paper_scan.gd").DURATION
const SOCKETS := Kit.Belt.SOCKET_LABELS
const Controls = preload("res://game/controls.gd")
# Everything in the title bar stays inside this strip, above the line at BAR.
const BAR := 54.0
const STRIP := Rect2(22,7,1156,47)
const STAGE := Rect2(24,72,580,324)
const LIST := Rect2(628,72,548,584)
const TREE := Rect2(0,55,1200,621)
const ROW_STEP := 54.0
const ROW_GAP := 5.0
var _receipt: Label
var _requested := ""
var _cash_before := 0
var _service_before := false
var _journey: Journey
var _shot_context := {}
var _shell := Panel.new()
var _cash: Label
var build_in_steps := false
var _back: CloseButton
var _tabs: Array[Button] = []
# Upgrades, skill tree and loadout. Older campaigns have a list of skills instead.
var _tree_tab: Button
var _loadout_tab: Button
var _classic_tab: Button
var _points: Button
var _tree: SkillTree
var _tree_open: bool:
	get: return _tree!=null and _tree.visible
var _loadout: Loadout
var _dialog: SkillCards
var _fight_mode := false
var _next_attempt := false
var _covered: Array[Control] = []
var _rows := {}
var _facts := {}
var _abilities := false
var _show_service := false
# The row the left side describes, and the last one used on the other tab.
var _picked := ""
var _other_pick := ""
# True while the stage shows the level the next purchase buys.
var _next := false
# Opened from the "B, Find $45" hint.
var _suggest := false
# A mouse press on a row only selects it; the keyboard buys straight away.
var _pointer := false
# Both 3D stages are absent headless; the icon then stands in.
var _turntable: Turntable
var _stage: SkillStage
var _icon: Control
var _badge: Label
var _peek: Button
var _name: Label
var _pips: Control
var _stats: Array[RichTextLabel] = []
var _captions: Array[Label] = []
var _note: Label
var _buy: Button
var _equip: Array[Button] = []
var _bind_note: Label
var _preparing: Array[Skills.CastPreparation] = []
var _required := {}
var _closing := false
var _rehearsing := false
var _rehearsal_tint: Color
var last_purchase_save_usec := 0


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		_preparing = Skills.pending_casts(get_tree())
	set_process(not _preparing.is_empty())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	if not theme:
		theme = P.build()
	_shell.name = "SupplyShell"
	_shell.add_theme_stylebox_override("panel",Plates.glass("shop_shell",[0,0,0,0]))
	_shell.draw.connect(_draw_bar)
	add_child(_shell)
	_shell.set_anchors_preset(Control.PRESET_CENTER)
	_shell.size = FRAME
	_shell.position = (size-FRAME)*0.5
	_tree_tab = _tab("SkillTreeTab","Skill tree",174,96,open_tree)
	_tree_tab.tooltip_text = "Train skills and choose your slots"
	_loadout_tab = _tab("LoadoutTab","Loadout",280,88,open_loadout)
	_tabs = [_tab("SuppliesTab","Upgrades",68,96,_switch.bind(false)),_tree_tab,_loadout_tab]
	_tree_tab.hide()
	_loadout_tab.hide()
	_points = _button(_shell,"SkillPoints","GhostButton",Rect2(0,11,76,34))
	_points.focus_mode = FOCUS_NONE
	_points.add_theme_font_size_override("font_size",16)
	_points.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	_points.draw.connect(func(): Glow.diamond(_points,Vector2(21,17),6.5,_points.get_theme_color("font_color"),true,false))
	_points.pressed.connect(func(): _card().rewards())
	_cash = _label(_shell,"ShopCash","HudValue",STRIP,20,HORIZONTAL_ALIGNMENT_RIGHT)
	_build_stage()
	if not build_in_steps:
		finish_page()


## The pages are built in steps behind the loading card.
func equipment_rows() -> void:
	if _rows.is_empty():
		for id: String in ["service","vacuum"]+COLLECTION_ROWS:
			_row(id)


## An early visit finishes the page at once.
func finish_page() -> void:
	if _back:
		return
	_back = CloseButton.new()
	_back.on_metal()
	_pips = Control.new()
	equipment_rows()
	for id: String in ["temper","riptide"]:
		_row(id)
	_build_details()
	_place(_shell,_back,"ShopBack",Rect2(STRIP.end.x-36,11,34,34))
	_back.pressed.connect(request_close)
	_back.focus_entered.connect(func(): focused.emit("ShopBack"))


## The line under the title bar.
func _draw_bar() -> void:
	_shell.draw_line(Vector2(1,BAR),Vector2(FRAME.x-1,BAR),Color(P.LINE,0.45),1.0)


func _build_stage() -> void:
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel",Plates.glass("well",[0,0,0,0]))
	_place(_shell,frame,"Stage",STAGE)
	if DisplayServer.get_name() != "headless":
		var inside := Rect2(Vector2.ONE*2,STAGE.size-Vector2.ONE*4)
		var machine := Turntable.new()
		if machine.available():
			_place(frame,machine,"MachinePreview",inside)
			# Drag turns the machine.
			machine.mouse_filter = MOUSE_FILTER_STOP
			_turntable = machine
		else:
			machine.free()
	_badge = _label(frame,"Badge","HudValue",Rect2(12,12,120,28),15)
	_badge.add_theme_stylebox_override("normal",Quiet.chip_box(Color(P.GRAPHITE_DEEP,0.86),Color(P.STEEL,0.5)))
	_peek = _chip(frame,"NextStage",Rect2(STAGE.size.x-190,STAGE.size.y-46,178,34))
	_peek.pressed.connect(_toggle_next)


func _build_details() -> void:
	_name = _label(_shell,"ItemName","Heading",Rect2(26,406,372,42),28,HORIZONTAL_ALIGNMENT_LEFT)
	_place(_shell,_pips,"Levels",Rect2(404,424,200,10))
	_pips.draw.connect(_draw_levels)
	for i in 3:
		var value := RichTextLabel.new()
		value.bbcode_enabled = true
		value.scroll_active = false
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		value.add_theme_font_override("normal_font",P.font(650,true))
		_place(_shell,value,"Stat%d"%i,Rect2(26+i*194,456,190,34))
		_stats.append(value)
		_captions.append(_label(_shell,"Caption%d"%i,"Muted",Rect2(26+i*194,489,190,22),15,HORIZONTAL_ALIGNMENT_LEFT))
	_note = _label(_shell,"Note","Muted",Rect2(26,522,578,24),15,HORIZONTAL_ALIGNMENT_LEFT)
	_receipt = _label(_shell,"Receipt","HudBody",Rect2(26,562,578,26),16,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 3:
		var key := _chip(_shell,"Equip"+SOCKETS[i],Rect2(26+i*65,602,60,50))
		key.size = Vector2(60,50)
		key.pressed.connect(func(): _bind(i,_picked))
		_equip.append(key)
	_bind_note = _label(_shell,"BindNote","Muted",Rect2(26,572,196,22),14,HORIZONTAL_ALIGNMENT_LEFT)
	_name_keys()
	add_to_group(Controls.PROMPTS)
	_buy = _button(_shell,"BuyButton","Button",Rect2(264,600,340,54))
	# Nothing left to buy: plain words, not a dead button.
	_buy.add_theme_stylebox_override("disabled",StyleBoxEmpty.new())
	_buy.add_theme_color_override("font_disabled_color",P.TEAL_LIGHT)
	_buy.pressed.connect(func(): _ask(_picked,_buy))


## The three places carry the player's own keys, or the buttons of a controller.
func _name_keys() -> void:
	_bind_note.text = "Put on a button" if Controls.pad_active else "Put on a key"
	for i in _equip.size():
		_equip[i].text = Controls.label(Belt.SOCKET_KEYS[i], "rooms")
		var long: int = _equip[i].text.length()
		_equip[i].add_theme_font_size_override("font_size",20 if long<3 else 13 if long<6 else 11)
		_equip[i].size = Vector2(60,50)


func controls_changed() -> void:
	_name_keys()
	if _journey and is_visible_in_tree():
		refresh()


# A symbol for one item: painted art where it exists, line marks otherwise.
func _mark(parent: Control, id: String, bounds: Rect2) -> Control:
	var art: Texture2D = null
	if Skills.has_skill(id):
		art = Skills.icon_texture(id)
	elif id=="riptide":
		art = Boost.icon(7)
	elif id in ["motor","service","vacuum"]:
		art = Boost.motor_icon(0) if id=="motor" else Boost.icon(1)
	var mark: Control
	if art:
		var rect := TextureRect.new()
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.texture = art
		mark = rect
	elif ICON.has(id):
		mark = Art.ItemIcon.new(ICON[id],bounds.size.x)
	else:
		mark = Control.new()
		mark.draw.connect(_draw_symbol.bind(mark,id))
	_place(parent,mark,"Icon",bounds)
	return mark


# The Front Desk line marks share a 32-unit grid on the rows and in the HUD shelf.
func _draw_symbol(canvas: Control, id: String) -> void:
	var icon := Pen.new(canvas)
	var c := Vector2(16,16)
	var ink := P.IVORY
	# A HUD shelf well shows the skill actually bound to its key.
	var shown: String = canvas.get_meta("skill",id)
	if Skills.is_plugin(shown):
		var tex := Skills.icon_texture(shown)
		if tex:
			icon.draw_texture_rect(tex,Rect2(0,0,32,32),false)
			return
		var accent: Color = Skills.spec(shown).get("accent",P.TEAL_LIGHT)
		icon.draw_circle(c,14,Color(accent,0.6),false,1.5,true)
		icon.draw_circle(c,11,accent,false,1.5,true)
		if shown=="annihilator":
			for turn in [-PI*0.5,PI*0.5]:
				var tri := PackedVector2Array()
				for k in 4:
					tri.append(c+Vector2.from_angle(turn+k*TAU/3.0)*10.0)
				icon.draw_polyline(tri,accent,1.8,true)
			icon.draw_circle(c,2,accent)
		else:
			icon.draw_circle(c,4,accent)
		return
	match shown:
		"luck":
			# Four folded foil leaves and a sparkle on the top edge.
			var hub := Vector2(14,14)
			icon.draw_polyline(PackedVector2Array([hub,Vector2(15,23),Vector2(11,29)]),P.AMBER,2.4,true)
			for i in 4:
				var leaf := PackedVector2Array()
				for p: Vector2 in [Vector2(0,-1),Vector2(-5,-6),Vector2(-5,-10),Vector2(-2,-12),Vector2(0,-10),Vector2(2,-12),Vector2(5,-10),Vector2(5,-6)]:
					leaf.append(hub+p.rotated(PI*(0.25+0.5*i)))
				canvas.draw_colored_polygon(icon._points(leaf),P.AMBER)
				icon.draw_line(leaf[0],leaf[4],Color(ink,0.7),1.2,true)
			icon.draw_line(Vector2(27,1),Vector2(27,9),ink,1.8,true)
			icon.draw_line(Vector2(23,5),Vector2(31,5),ink,1.8,true)
		"find":
			draw_find(canvas)
		"shock":
			for r in [3,8,13]:
				icon.draw_circle(c,r,Color(ink,1.1-r*0.035),false,2,true)
		"overdrive":
			var spiral := PackedVector2Array()
			for i in 73:
				spiral.append(c+Vector2.from_angle(PI+i*TAU/48.0)*(i/6.0))
			icon.draw_polyline(spiral,ink,2,true)
		"magnet":
			icon.draw_arc(Vector2(19,7),4,-PI,PI/2,20,ink,2,true)
			icon.draw_arc(Vector2(24,21),4,-PI/2,PI,20,ink,2,true)
			icon.draw_line(Vector2(4,11),Vector2(19,11),ink,2,true)
			icon.draw_line(Vector2(4,17),Vector2(24,17),ink,2,true)
			icon.draw_line(Vector2(4,23),Vector2(13,23),ink,2,true)
		"walk":
			icon.draw_polyline(PackedVector2Array([Vector2(6,22),Vector2(10,16),Vector2(16,13),Vector2(19,8),Vector2(23,9),Vector2(22,14),Vector2(26,18),Vector2(26,22),Vector2(6,22)]),ink,2,true)
			icon.draw_line(Vector2(6,26),Vector2(26,26),ink,2,true)
		"sprint":
			for y in [10,16,22]:
				icon.draw_line(Vector2(4,y),Vector2(11,y),ink,2,true)
			for x in [14,20]:
				icon.draw_polyline(PackedVector2Array([Vector2(x,9),Vector2(x+7,16),Vector2(x,23)]),ink,2,true)
		"lock":
			icon.draw_arc(c,4,PI,TAU,16,P.STEEL,1.5,true)
			icon.draw_rect(Rect2(10,16,12,7),P.STEEL,false,1.5,true)
		"pull":
			# Three streams converging into a nozzle mouth.
			icon.draw_rect(Rect2(22,10,6,12),ink,false,2,true)
			for y in [8,16,24]:
				icon.draw_line(Vector2(4,y),Vector2(18,16+(y-16)*0.3),ink,2,true)
			icon.draw_polyline(PackedVector2Array([Vector2(14,12),Vector2(19,16),Vector2(14,20)]),ink,2,true)
		"reach":
			# Nozzle on the left, a far scrap on the right, the gap measured.
			icon.draw_rect(Rect2(3,12,7,8),ink,false,2,true)
			icon.draw_line(Vector2(12,16),Vector2(24,16),ink,2,true)
			icon.draw_polyline(PackedVector2Array([Vector2(20,12),Vector2(24,16),Vector2(20,20)]),ink,2,true)
			icon.draw_rect(Rect2(26,13,4,6),ink,true)
			icon.draw_line(Vector2(12,25),Vector2(30,25),Color(ink,0.6),1.5,true)


## The magnifier of Find in a square of any size.
static func draw_find(on: Control) -> void:
	var side := minf(on.size.x,on.size.y)
	Glow.find(on,on.size*0.5+Vector2(side,-side)*0.08,side*0.3,true)


func _place(parent: Control, control: Control, id: String, bounds: Rect2) -> void:
	control.name = id
	parent.add_child(control)
	control.position = bounds.position
	control.size = bounds.size
	if not control is Button:
		control.mouse_filter = MOUSE_FILTER_IGNORE


func _label(parent: Control, id: String, variant: String, bounds: Rect2, px: int, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.theme_type_variation = variant
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size",px)
	l.clip_text = true
	_place(parent,l,id,bounds)
	return l


func _button(parent: Control, id: String, variant: String, bounds: Rect2) -> Button:
	var b := Button.new()
	b.theme_type_variation = variant
	b.focus_mode = FOCUS_ALL
	_place(parent,b,id,bounds)
	b.focus_entered.connect(func(): focused.emit(id))
	return b


# Small dark buttons: the next-level switch and the three keys.
func _chip(parent: Control, id: String, bounds: Rect2) -> Button:
	var b := _button(parent,id,"GhostButton",bounds)
	b.add_theme_font_size_override("font_size",16)
	_chip_look(b,false)
	return b


func _chip_look(b: Button, on: bool) -> void:
	var fill := P.TEAL if on else Color(P.GRAPHITE_DEEP,0.9)
	b.add_theme_stylebox_override("normal",Quiet.chip_box(fill,P.TEAL_LIGHT if on else P.STEEL))
	b.add_theme_stylebox_override("hover",Quiet.chip_box(P.TEAL if on else Color("124c57"),P.TEAL_LIGHT))
	for style in ["pressed","hover_pressed"]:
		b.add_theme_stylebox_override(style,Quiet.chip_box(P.TEAL,P.IVORY))
	var ring := Quiet.chip_box(Color.TRANSPARENT,P.IVORY,2)
	ring.draw_center = false
	b.add_theme_stylebox_override("focus",ring)


func _tab(id: String, title: String, x: int, w: int, go: Callable) -> Button:
	var b := _button(_shell,id,"Button",Rect2(x,STRIP.position.y,w,STRIP.size.y))
	b.text = title
	b.add_theme_font_size_override("font_size",18)
	b.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	b.pressed.connect(go)
	return b


func _ask(id: String, from: Button) -> void:
	if _closing or not is_visible_in_tree() or not from.is_visible_in_tree():
		return
	Controls.focus(from)
	if id=="motor" and _included():
		id = "service"
	_requested = id
	_cash_before = _journey.kit.cash
	_service_before = _journey.kit.serviced
	purchase.emit(id)


## The hotel's free service fits Motor III. Nobody should pay for that tier first.
func _included() -> bool:
	var k := _journey.kit
	return k.service_ready(_journey.hotel_clean()) and k.level("motor")<3


static func _swappable(id: String) -> bool:
	return id in Belt.IDS or Skills.is_plugin(id)


func _row(id: String) -> void:
	var b := _button(_shell,"Buy_"+id,"QuietRow",Rect2(LIST.position,Vector2(LIST.size.x,ROW_STEP-ROW_GAP)))
	for style in ["normal","hover","pressed","hover_pressed","focus"]:
		b.add_theme_stylebox_override(style,StyleBoxEmpty.new())
	b.draw.connect(_draw_row.bind(b,id))
	_rows[id] = b
	_mark(b,id,Rect2(14,6,38,38))
	_label(b,"Name","CardTitle",Rect2(68,0,250,49),20,HORIZONTAL_ALIGNMENT_LEFT)
	var key := _label(b,"Key","HudKey",Rect2(330,12,26,26),15)
	key.add_theme_stylebox_override("normal",_key_box())
	_label(b,"Price","CardCost",Rect2(366,0,142,49),20,HORIZONTAL_ALIGNMENT_RIGHT)
	b.gui_input.connect(_row_input.bind(b,id))
	b.focus_entered.connect(_select.bind(id))
	b.pressed.connect(func():
		if _pointer:
			_pointer = false
			return
		_ask(id,b))


## The shoulder buttons turn the pages here as they do in Settings.
func _unhandled_key_input(event: InputEvent) -> void:
	if _rehearsing or not is_visible_in_tree() or _closing or not _journey or not event.is_pressed() or event.is_echo():
		return
	if event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
		get_viewport().set_input_as_handled()
		if _asking():
			return
		var heads := _heads()
		var next := heads[posmod(heads.find(_open_tab())+(1 if event.keycode==KEY_PAGEDOWN else -1),heads.size())]
		next.pressed.emit()


## The tree and the loadout read their keys before the room does. Escape goes
## back one page, and from the first page out of the shop.
func _input(event: InputEvent) -> void:
	if _rehearsing or not (_tree_open or _loadout_open()) or _closing or not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if not key or not key.pressed or key.echo:
		return
	if KEY_ESCAPE in [key.keycode,key.physical_keycode]:
		get_viewport().set_input_as_handled()
		if _asking():
			_dialog.back()
			cue.emit(&"ui_back")
		else:
			_leave_page()
	elif not _asking() and _shortcut(key):
		get_viewport().set_input_as_handled()


func _shortcut(key: InputEventKey) -> bool:
	var id := _held_id()
	var slot := Belt.SOCKET_KEYS.find(key.get_meta(Controls.ROOM_SHORTCUT, key.keycode))
	if slot>=0:
		if id in Ring.ACTIVES and _journey.kit.level(id)>0:
			equip(slot,id)
		return true
	match key.keycode:
		KEY_N:
			var focus := get_viewport().gui_get_focus_owner()
			if focus is Loadout.Slot:
				focus.pressed.emit()
			elif id!="find" and _journey.kit.level(id)>0:
				_card().choose_slot(id)
		KEY_L:
			if _tree_open and _before_the_fight():
				open_loadout()
			else:
				open_tree()
		KEY_F:
			open_tree()
			_tree.select("find",true)
		KEY_R:
			_card().confirm_reset(RESET_PRICE)
		KEY_V:
			if _tree_open:
				_tree.detail.set_mode(not _tree.detail.boss)
		_:
			return false
	return true


## The skill that a key would equip: the one in focus.
func _held_id() -> String:
	if _tree_open:
		return _tree.selected
	var focus := get_viewport().gui_get_focus_owner()
	return str(focus.get("id")) if focus and focus.get("id")!=null else ""


func _has_tree() -> bool:
	return _journey!=null and _journey.collection


func _loadout_open() -> bool:
	return _loadout!=null and _loadout.visible


func _asking() -> bool:
	return _dialog!=null and _dialog.visible


func _heads() -> Array[Button]:
	var heads: Array[Button] = []
	for tab: Button in _tabs:
		if tab.visible:
			heads.append(tab)
	return heads


func _open_tab() -> Button:
	return _tree_tab if _tree_open else (_loadout_tab if _loadout_open() else (_classic_tab if _abilities else _tabs[0]))


## Five places as they read now: the player's keys in the rooms, then I and II.
static func slot_keys() -> Array:
	return Belt.SOCKET_KEYS.map(func(code: int) -> String: return Controls.label(code,"rooms"))+["I","II"]


## The small cards over the skill pages.
func _card() -> SkillCards:
	if not _dialog:
		_dialog = SkillCards.new()
		_dialog.equip = equip
		_dialog.reset = _reset
		_shell.add_child(_dialog)
		_dialog.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_dialog.journey = _journey
	_dialog.keys = slot_keys()
	return _dialog


func open_tree(skill := "") -> void:
	if _closing or not _has_tree() or not is_visible_in_tree():
		return
	if not _tree:
		_tree = SkillTree.new()
		_place(_shell,_tree,"SkillTree",TREE)
		_tree.hide()
		_tree.picked.connect(focused.emit)
		_tree.train.connect(train)
		_tree.equip.connect(equip)
		_tree.choose_slot.connect(func(id: String): _card().choose_slot(id))
		_tree.edit_slot.connect(func(slot: int): _card().edit_slot(slot))
		_tree.reset.connect(func(): _card().confirm_reset(RESET_PRICE))
		_tree.rewards.connect(func(): _card().rewards())
		_tree.help.connect(func(): _card().help())
	if _tree_open:
		if skill:
			_tree.select(skill,true)
		return
	_cover(_tree)
	if skill:
		_tree.selected = skill
	prefetch_skills(_journey.kit,true)
	refresh()
	_tree.arrive()
	_tree.select(_tree.selected,true)


## The loadout belongs to the fight: it opens in the Confetti Works and between attempts only.
func _before_the_fight() -> bool:
	return _has_tree() and (_fight_mode or int(_shot_context.get("foil_room",-1))==Journey.WORKS)


func open_loadout(slot := 0) -> void:
	if _closing or not _before_the_fight() or not is_visible_in_tree():
		return
	if not _loadout:
		_loadout = Loadout.new()
		_place(_shell,_loadout,"Loadout",TREE)
		_loadout.hide()
		_loadout.picked.connect(focused.emit)
		_loadout.equip.connect(equip)
		_loadout.choose_slot.connect(func(id: String): _card().choose_slot(id))
		_loadout.edit_slot.connect(func(at: int): _card().edit_slot(at))
		_loadout.leave.connect(request_close)
	if not _loadout_open():
		_cover(_loadout)
		refresh()
	_loadout.focus_slot(slot)


func _cover(page: Control) -> void:
	_uncover()
	_requested = ""
	if _stage:
		_stage.clear()
	for child: Control in _shell.get_children():
		if child.visible and child not in _tabs+[_cash,_points,_back,page]:
			child.hide()
			_covered.append(child)
	page.show()


func _uncover() -> void:
	if _dialog:
		_dialog.dismiss(false)
	for page: Control in [_tree,_loadout]:
		if page:
			page.quiet()
			page.hide()
	for child in _covered:
		child.show()
	_covered.clear()


## Escape and the way back: from the tree to the first page, from there out.
func _leave_page() -> void:
	if _fight_mode and _tree_open:
		open_loadout()
	elif _fight_mode:
		request_close()
		return
	else:
		_switch(false)
		Controls.focus(_rows[_picked])
	cue.emit(&"ui_back")


## The same shop runs in the Works and between attempts. It opens on the
## loadout, and cash upgrades stay in the rooms.
func open_fight_kit(journey: Journey, retry := false) -> void:
	if not journey.collection:
		return
	_end_rehearsal()
	_uncover()
	_journey = journey
	_fight_mode = true
	_next_attempt = retry
	_abilities = false
	_picked = ""
	_other_pick = ""
	_shot_context = {}
	_suggest = false
	show()
	open_loadout()


func _fill_skills() -> void:
	var belt := _journey.kit.belt
	var keys := slot_keys()
	if _tree_open:
		_tree.reduced = _reduced()
		_tree.fill(_journey.skill_tree(),_journey.skill_points(),belt.equipped_ids()+belt.boss_passives(),keys)
		_tree.link(_heads(),_back)
	else:
		_loadout.reduced = _reduced()
		_loadout.fill(belt,"rooms" if not _fight_mode else ("retry" if _next_attempt else "works"),keys)
		_loadout.link(_heads(),_back)


## Spends skill points on one level. The journey saves before it says yes.
func train(id: String) -> void:
	if _closing or not _tree_open or not is_visible_in_tree():
		return
	var node := _tree.node(id)
	var before := _owned_passives()
	var places: Array = _journey.kit.belt.equipped_ids()+_journey.kit.belt.boss_passives()
	if not _journey.train_skill(id):
		cue.emit(&"shop_denied")
		# Everything was in order, so only the save can have failed.
		if node.get("available",false):
			_tree.say("Could not save. No points were spent.",P.CORAL)
		elif node.rank>=node.max_rank:
			_tree.say("%s is at its highest level."%node.name,P.STEEL_LIGHT)
		elif node.requirement:
			_tree.say(str(node.requirement)+".",P.CORAL)
		else:
			_tree.say("You need %d more SP."%(node.cost-_journey.skill_points()),P.CORAL)
		return
	if id in Ring.ACTIVES:
		_prepare_cast(id)
	cue.emit(&"shop_upgrade")
	refresh()
	var opened := _owned_passives().filter(func(p: String) -> bool: return p not in before)
	_tree.celebrate([id]+opened)
	var now: Array = _journey.kit.belt.equipped_ids()+_journey.kit.belt.boss_passives()
	for slot in now.size():
		if now[slot]!=places[slot]:
			_tree.pop(slot)
	if opened:
		_tree.say("Unlocked "+" + ".join(opened.map(Glow.skill_name)),P.GOLD)
	elif id=="find":
		_tree.say("Find unlocked. Now train an active skill.",P.TEAL_LIGHT)
	else:
		_tree.say("%s, level %d   %s%d SP"%[node.name,int(node.rank)+1,MINUS,node.cost],P.TEAL_LIGHT)
	var focus := get_viewport().gui_get_focus_owner()
	if focus==null or not focus.is_visible_in_tree() or (focus==_tree.train_button and _tree.train_button.disabled):
		Controls.focus(_tree.nodes[id])
	skill_trained.emit(id)
	kit_changed.emit()


func _owned_passives() -> Array:
	return Ring.PASSIVES.filter(func(id: String) -> bool: return _journey.kit.level(id)>0)


## Slots 0 to 2 are the keys, 3 and 4 the boss passives. "" clears one.
func equip(slot: int, id: String) -> bool:
	if _closing or not _journey or not is_visible_in_tree():
		return false
	var before: Array = _journey.kit.belt.equipped_ids()+_journey.kit.belt.boss_passives()
	if before[slot]==id:
		return true
	if not _journey.fit_skill(id,slot):
		cue.emit(&"shop_denied")
		_tell("Could not save. Your slots are unchanged.",P.CORAL)
		return false
	if id in Ring.ACTIVES:
		_prepare_cast(id)
	cue.emit(&"ui_click")
	refresh()
	var page: Control = _tree if _tree_open else _loadout
	var from := before.find(id)
	if id:
		page.pop(slot)
		if from>=0 and before[slot]:
			page.pop(from)
	if id.is_empty():
		_tell(Glow.skill_name(before[slot])+" unequipped",P.STEEL_LIGHT)
	elif from>=0 and before[slot]:
		_tell("%s and %s swapped"%[Glow.skill_name(id),Glow.skill_name(before[slot])],P.TEAL_LIGHT)
	else:
		_tell("%s is on %s"%[Glow.skill_name(id),slot_keys()[slot]],P.TEAL_LIGHT)
	kit_changed.emit()
	return true


func _reset() -> void:
	var points := _journey.skill_points()
	if not _journey.reset_skills():
		cue.emit(&"shop_denied")
		_tell("Could not save. Nothing was reset.",P.CORAL)
		return
	cue.emit(&"shop_upgrade")
	refresh()
	_tell("Returned %d SP"%(_journey.skill_points()-points),P.GOLD)
	kit_changed.emit()


func _tell(words: String, tint: Color) -> void:
	if _tree_open:
		_tree.say(words,tint)
	elif _loadout_open():
		_loadout.say(words,tint)


func _reduced() -> bool:
	return bool(_journey.hotel.settings.get("reduce_motion",false)) if _journey and _journey.hotel else false


static func _key_box() -> StyleBoxFlat:
	var box := Quiet.chip_box(P.TEAL,P.TEAL_LIGHT)
	box.set_content_margin_all(0)
	return box


func _draw_row(b: Button, id: String) -> void:
	var bounds := Rect2(Vector2.ZERO,b.size)
	b.draw_style_box(Quiet.row_box(id==_picked,b.is_hovered()),bounds)
	if b.has_focus(true):
		b.draw_style_box(Plates.glass("button_focus_overlay"),bounds.grow(-3.0))


func _row_input(event: InputEvent, b: Button, id: String) -> void:
	if event is InputEventMouseButton:
		_pointer = true
		return
	var key := event as InputEventKey
	if not key:
		return
	_pointer = false
	if not key.pressed or key.echo:
		return
	var j := [KEY_1,KEY_2,KEY_3].find(key.keycode)
	if j>=0 and _equip[j].visible:
		b.accept_event()
		_bind(j,id)
	elif key.keycode==KEY_N and _peek.visible:
		b.accept_event()
		_toggle_next()


func _bind(slot_index: int, id: String) -> void:
	if _closing or not _journey or not is_visible_in_tree() or _journey.kit.level(id)<=0:
		return
	if _journey.kit.equip_skill(slot_index,id):
		_prepare_cast(id)
		skill_swapped.emit(slot_index,id)
	_requested = ""
	refresh()


# Every level of the picked item: teal is owned, amber is the one on offer.
func _draw_levels() -> void:
	var level: int = _pips.get_meta("level",0)
	var top: int = _pips.get_meta("top",0)
	if top<2:
		return
	var gap := 3.0
	var w := minf(20.0,(_pips.size.x-gap*(top-1))/top)
	var x := _pips.size.x-top*(w+gap)+gap
	for i in top:
		var ink := P.TEAL_LIGHT if i<level else (P.AMBER if i==level else Color(P.IVORY,0.18))
		_pips.draw_colored_polygon(_pip(x+i*(w+gap),w),ink)
		if i==level and _pips.get_meta("half",false):
			_pips.draw_colored_polygon(_pip(x+i*(w+gap),w*0.5),P.TEAL_LIGHT)


static func _pip(x: float, w: float) -> PackedVector2Array:
	var lean := minf(3.0,w*0.3)
	return PackedVector2Array([Vector2(x+lean,1),Vector2(x+w,1),Vector2(x+w-lean,8),Vector2(x,8)])


func _width(l: Label) -> float:
	return ceilf(l.get_theme_font("font").get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,l.get_theme_font_size("font_size")).x)


func _fit(l: Label, px: int) -> void:
	var room := l.size.x-l.get_theme_stylebox("normal").get_minimum_size().x
	l.add_theme_font_size_override("font_size",px)
	while px>11 and _width(l)>room:
		px -= 1
		l.add_theme_font_size_override("font_size",px)


func warm_machine(journey: Journey) -> void:
	if _turntable:
		var kit := journey.kit
		_turntable.show_machine(kit.machine(),mini(4,kit.level("motor")),journey.tour.skills,journey.has_star_finish())
		_turntable.warm()


## Let callers await the draw without keeping the journey on a suspended
## call stack. An already open page needs no rehearsal or wait.
func rehearse(journey: Journey, covered := false) -> Variant:
	if visible:
		return null
	_rehearsing = true
	_rehearsal_tint = modulate
	set_block_signals(true)
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	if not covered:
		modulate.a = 0.0
	_show_shop(journey,{},false,false)
	# Connect first so the page is put away before either host resumes.
	RenderingServer.frame_post_draw.connect(_finish_rehearsal, CONNECT_ONE_SHOT)
	return RenderingServer.frame_post_draw


func _finish_rehearsal() -> void:
	# An earlier listener may have opened the real shop during this draw.
	if _rehearsing:
		close_shop()


## A real visit can start before this draw. The hosts still await the
## picture, but the preview must no longer close the player's page.
func _end_rehearsal() -> void:
	if not _rehearsing:
		return
	if RenderingServer.frame_post_draw.is_connected(_finish_rehearsal):
		RenderingServer.frame_post_draw.disconnect(_finish_rehearsal)
	_rehearsing = false
	modulate = _rehearsal_tint
	mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED
	focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
	set_block_signals(false)


func open_shop(journey: Journey, shot_context: Dictionary = {}, suggest_find := false, focus_bag := false) -> void:
	_end_rehearsal()
	_show_shop(journey,shot_context,suggest_find,focus_bag)


func _show_shop(journey: Journey, shot_context: Dictionary, suggest_find: bool, focus_bag: bool) -> void:
	_uncover()
	_fight_mode = false
	_shot_context = shot_context
	_journey = journey
	_requested = ""
	_next = false
	_show_service = _journey.kit.service_ready(_journey.hotel_clean())
	_abilities = not _has_tree() and suggest_find and journey.kit.affordable("find")
	_suggest = _abilities
	_other_pick = ""
	_picked = ""
	if _abilities:
		_picked = "find"
	elif _show_service:
		_picked = "service"
	elif focus_bag:
		_picked = "bag"
	elif not _journey.kit.level("vacuum"):
		_picked = "vacuum"
	elif not _drive_gate().is_empty():
		# Motor is waiting on floor progress: start on something buyable now.
		_picked = _first_ready()
	else:
		_picked = "motor"
	prefetch_skills(journey.kit)
	show()
	refresh()
	if _tree:
		_tree.selected = "find"
	if suggest_find and _has_tree():
		open_tree("find")
	elif _abilities:
		# Opening the hint is never a purchase. Keyboard confirmation
		# on the tab itself is safe even if Enter is still down.
		Controls.focus(_classic_tab)
	elif not _rehearsing:
		# A hidden rehearsal must leave the title's current focus alone.
		Controls.focus(_rows[_picked])


func request_close() -> void:
	if _required.is_empty():
		closed.emit()
	else:
		# A cold same-frame buy and Back still yields to rendering and input.
		# Resume only when the purchased or newly bound casts are published.
		_closing = true
		if _tree_open:
			_tree.say("Preparing skills…",P.STEEL_LIGHT)
		elif _loadout_open():
			_loadout.say("Preparing skills…",P.STEEL_LIGHT)
		else:
			_say("Preparing skills…",P.STEEL_LIGHT)


func close_shop() -> void:
	hide()
	_end_rehearsal()
	_uncover()
	_fight_mode = false
	if _stage:
		_stage.clear()
	_journey = null
	_closing = false
	_required.clear()
	if not is_inside_tree():
		return
	# Synchronous callers can supply a resident model without starting a
	# threaded request. Finish those local steps only, never wait on IO.
	for job in _preparing.duplicate():
		if job.model and not job.reading_model:
			job.finish(get_tree())
			_preparing.erase(job)
	set_process(not _preparing.is_empty())


func prefetch_skills(k: Kit, browsing := false) -> void:
	if not k.collection or DisplayServer.get_name() == "headless":
		return
	for id: String in Skills.CAST_MODELS:
		if Skills.is_plugin(id) and (browsing or k.level(id)):
			_prepare_cast(id,false)


func _prepare_cast(id: String, required := true) -> void:
	for job in _preparing:
		if job.id == id:
			if required:
				_required[id] = true
				_preparing.erase(job)
				_preparing.push_front(job)
			return
	var next := Skills.plan_cast(get_tree(), id)
	if next:
		next.prefetch()
		if required:
			_required[id] = true
			_preparing.push_front(next)
		else:
			_preparing.append(next)
		set_process(true)


func _process(_delta: float) -> void:
	if not _preparing.is_empty() and _preparing[0].advance(get_tree()):
		var done: Skills.CastPreparation = _preparing.pop_front()
		_required.erase(done.id)
		# The stage waited for this model; start it without another selection.
		if _journey and _picked==done.id and not _tree_open and not _loadout_open():
			_show_stage()
	if _preparing.is_empty():
		set_process(false)
	if _closing and _required.is_empty():
		_closing = false
		closed.emit()


## The first page, or the list of skills of an older campaign.
func _switch(abilities: bool) -> void:
	if _fight_mode or (abilities and _has_tree()):
		return
	_uncover()
	if abilities!=_abilities:
		var back_to := _other_pick
		_other_pick = _picked
		_picked = back_to
		_suggest = false
	_abilities = abilities
	_next = false
	_requested = ""
	refresh()
	if not abilities:
		_journey.seen_drive = maxi(_journey.seen_drive,_journey.unseen_drive())
	Controls.focus(_open_tab())


func _color(l: Label, text: String, color: Color) -> void:
	l.text = text
	l.add_theme_color_override("font_color",color)


func _say(text: String, color: Color) -> void:
	_color(_receipt,text,color)
	_receipt.accessibility_name = text
	_receipt.visible = not text.is_empty()
	# The first vacuum's line needs the whole width; a skill leaves room for its keys.
	_receipt.position.x = 236 if _equip[0].visible else 26
	_receipt.size.x = 604-_receipt.position.x
	_fit(_receipt,16)


func refresh() -> void:
	if not _journey:
		return
	var k := _journey.kit
	_header(k)
	if _tree_open or _loadout_open():
		_fill_skills()
		return
	for id: String in _order():
		if not _rows.has(id):
			_row(id)
	var ids: Array[String] = []
	for id: String in _order():
		if _shows(id):
			ids.append(id)
	for id: String in _rows:
		_rows[id].visible = id in ids
	if _picked not in ids:
		# The vacuum leaves the list once bought; its motor is the next step.
		_picked = "motor" if "motor" in ids else ids[0]
	# A strong motor over a small bag is full after a few pulls. Once the hotel has
	# fitted its motor, the refund points at the bag. Buying stays the player's choice.
	var refunded := _requested=="service" and k.serviced and not _service_before
	if refunded and _collection(k) and "bag" in ids and k.capacity()<50000 and k.affordable("bag") and _journey.bag_gate().is_empty():
		_picked = "bag"
		_rows["bag"].grab_focus.call_deferred()
	_facts.clear()
	var step := minf(ROW_STEP,(LIST.size.y+ROW_GAP)/ids.size())
	for i in ids.size():
		_facts[ids[i]] = _read(ids[i],k)
		_place_row(_rows[ids[i]],LIST.position.y+floorf(i*step),floorf(step-ROW_GAP))
		_fill(ids[i])
	_show_item()
	_answer(k)
	_links(ids)
	var focus := get_viewport().gui_get_focus_owner()
	if not _rehearsing and (focus==null or (is_ancestor_of(focus) and not focus.is_visible_in_tree())):
		Controls.focus(_rows[_picked])


func _header(k: Kit) -> void:
	_cash.text = P.money(k.cash)
	_cash.size.x = _width(_cash)+1
	_cash.position.x = _back.position.x-18-_cash.size.x
	_cash.accessibility_name = "Cash on hand "+_cash.text
	var tree := _has_tree()
	if not tree and not _classic_tab:
		_classic_tab = _tab("AbilitiesTab","Skills",174,70,_switch.bind(true))
		_tabs.append(_classic_tab)
	if _classic_tab:
		_classic_tab.visible = not tree
	_tabs[0].visible = not _fight_mode
	_tree_tab.visible = tree
	_loadout_tab.visible = _before_the_fight()
	var x := 28.0
	for tab: Button in _heads():
		Quiet.tab_look(tab,tab==_open_tab())
		tab.position.x = x
		tab.size = Vector2(tab.get_minimum_size().x,STRIP.size.y)
		x += tab.size.x+24.0
	_points.visible = tree
	var left := _cash.position.x
	if tree:
		# Points to spend are lit; none is a quiet outline.
		var points: int = _journey.skill_points()
		_points.text = "%d SP"%points
		var lit := points>0
		for style in ["normal","hover","pressed","hover_pressed"]:
			var box := Plates.glass(("button_primary" if style=="normal" else "button_primary_hover") if lit else ("button_secondary" if style=="normal" else "button_secondary_hover"),[34,3,14,4])
			_points.add_theme_stylebox_override(style,box)
		for state in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]:
			_points.add_theme_color_override(state,P.INK if lit else P.STEEL_LIGHT)
		_points.queue_redraw()
		_points.size = Vector2(maxf(68.0,_points.get_minimum_size().x),34)
		_points.position.x = left-18-_points.size.x
		_points.accessibility_name = "%d skill point%s to spend"%[points,"" if points==1 else "s"]
		_points.tooltip_text = "How to earn skill points"
		_tree_tab.accessibility_name = "Skill tree, "+_points.accessibility_name
	if _classic_tab and not tree:
		_classic_tab.accessibility_description = "Suggested: Find, %s once, marks every scrap left for %d s"%[P.money(k.price("find")),FIND_SECONDS] \
				if _suggest and not k.level("find") else ""


# One line above the buy button: what was just paid, or what is missing.
func _answer(k: Kit) -> void:
	var change := k.cash-_cash_before
	var bought := _requested
	_requested = ""
	var fitted := bought=="service" and k.serviced and not _service_before
	if not bought.is_empty() and (change<0 or fitted):
		if Skills.is_plugin(bought):
			_prepare_cast(bought)
		var amount := ("+" if change>0 else "")+P.money(change).replace("-",MINUS)
		_say(_item_name(bought,k)+"  "+amount,P.AMBER if change<0 else P.TEAL_LIGHT)
		return
	_say_status()


func _say_status() -> void:
	var item := fact(_picked)
	var status: String = item.status
	if status=="Ready":
		status = ""
	elif item.gated:
		status = "Opens at "+status
	elif status.begins_with("Short "):
		status = status.trim_prefix("Short ")+(" short" if _picked=="vacuum" and first_tool_help.is_valid() else " short after selling your bag")
	if _picked=="vacuum" and first_tool_help.is_valid() and item.status.get_slice(" ",0) in ["Need","Short"]:
		status += ", "+first_tool_help.call(item.cost-_journey.kit.cash-_journey.kit.pending())
	_say(status,_tone(item.status))


# Order on screen. The free service and the first vacuum lead the upgrades.
func _order() -> Array:
	if not _abilities:
		var ids := ["service","vacuum"]+(COLLECTION_ROWS if _collection(_journey.kit) else SUPPLY_ROWS)
		# These room upgrades aren't belt skills and have no training ranks.
		return ids+["temper","riptide"] if _has_tree() else ids
	return ["find","shock","overdrive","magnet","temper","riptide"]


func _shows(id: String) -> bool:
	match id:
		"service":
			return _show_service
		"vacuum":
			return not _journey.kit.level("vacuum")
		"temper":
			return _journey.tour.temper!=Tour.Temper.NONE
		"riptide":
			return _journey.tour.riptide or _riptide_ready()
	return true


func _place_row(b: Button, y: float, h: float) -> void:
	b.position = Vector2(LIST.position.x,y)
	b.size = Vector2(LIST.size.x,h)
	var side := minf(38,h-6)
	var icon := b.get_node("Icon") as Control
	icon.custom_minimum_size = Vector2.ZERO
	icon.position = Vector2(33-side*0.5,floorf((h-side)*0.5))
	icon.size = Vector2(side,side)
	for part in ["Name","Price"]:
		(b.get_node(part) as Control).size.y = h
	(b.get_node("Key") as Control).position.y = floorf((h-26)*0.5)


func _fill(id: String) -> void:
	var b: Button = _rows[id]
	var item: Dictionary = _facts[id]
	b.get_node("Name").text = item.title
	_fit(b.get_node("Name"),20)
	b.get_node("Price").text = item.price
	_fit(b.get_node("Price"),20)
	var key := b.get_node("Key") as Label
	key.text = item.key
	key.visible = not key.text.is_empty()
	# Other keys and buttons have longer names than Q, C and X.
	key.size.x = 26.0 if key.text.length()<3 else 72.0
	key.position.x = 356.0-key.size.x
	_fit(key,15)
	b.get_node("Name").size.x = minf(250.0,key.position.x-74.0) if key.visible else 250.0
	_fit(b.get_node("Name"),20)
	b.accessibility_name = item.spoken
	b.accessibility_description = ("Bound to %s. "%item.key if item.key else "Not bound. ")+"Press 1, 2 or 3 to bind to %s, %s or %s." % [Controls.label(KEY_Q,"rooms"),Controls.label(KEY_C,"rooms"),Controls.label(KEY_X,"rooms")] \
			if _swappable(id) and item.level>0 else ""
	_ink(id)


# The amber price is one the wallet covers; steel ones wait.
func _ink(id: String) -> void:
	var b: Button = _rows[id]
	var item: Dictionary = fact(id)
	var on := id==_picked
	var name_ink := Color.WHITE if on else P.IVORY
	var price_ink := P.TEAL_LIGHT if item.cost<0 else (P.AMBER if item.status=="Ready" else P.STEEL)
	# Out of reach until another machine is bought.
	if (item.gated or item.locked) and not on:
		name_ink = P.STEEL
	for pair: Array in [["Name",name_ink],["Price",price_ink]]:
		(b.get_node(pair[0]) as Label).add_theme_color_override("font_color",pair[1])
	b.queue_redraw()


## What the shop knows about one item right now, priced on the live kit.
func fact(id: String) -> Dictionary:
	if not _facts.has(id):
		_facts[id] = _read(id,_journey.kit)
	return _facts[id]


func _select(id: String) -> void:
	if not _journey or id==_picked:
		return
	var before := _picked
	_picked = id
	_next = false
	if _facts.has(before):
		_ink(before)
	_ink(id)
	_show_item()
	_say_status()
	_links(_visible_ids())


func _visible_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _order():
		if _rows.has(id) and _rows[id].visible:
			ids.append(id)
	return ids


func _toggle_next() -> void:
	_next = not _next
	_show_stage()


func _show_item() -> void:
	var id := _picked
	var item := fact(id)
	_name.text = item.title
	_fit(_name,28)
	var show_tunes := id=="motor" and _collection(_journey.kit)
	var extra := Kit.Trial.TUNE_COST.size() if show_tunes else 0
	_pips.set_meta("level",_journey.kit.motor_steps if show_tunes and not item.level else int(item.level)+extra)
	_pips.set_meta("top",int(item.top)+extra)
	_pips.set_meta("half",item.half)
	_pips.queue_redraw()
	for i in 3:
		var shown: bool = i<item.stats.size()
		_stats[i].visible = shown
		_captions[i].visible = shown
		if shown:
			_show_stat(i,item.stats[i])
	_note.text = item.note
	_note.visible = not _note.text.is_empty()
	_fit(_note,15)
	var held := _swappable(id) and int(item.level)>0
	for i in 3:
		_equip[i].visible = held
		var on := held and _journey.kit.belt.slot_for(id)==i
		_chip_look(_equip[i],on)
		_equip[i].accessibility_name = "Put %s on %s%s"%[item.title,SOCKETS[i],", in use" if on else ""]
	_bind_note.visible = held
	var cost: int = item.cost
	var ready: bool = item.status=="Ready"
	if cost<0:
		_buy.text = item.price
	elif show_tunes and item.gated:
		_buy.text = "Opens at "+item.status
	elif id=="service":
		_buy.text = "Claim "+item.price.trim_prefix("+") if item.title=="Motor refund" else "Fit for free"
	else:
		_buy.text = ("Upgrade   " if item.level or (show_tunes and _journey.kit.motor_steps) else "Buy   ")+item.price
	_buy.disabled = cost<0
	_buy.alignment = HORIZONTAL_ALIGNMENT_RIGHT if cost<0 else HORIZONTAL_ALIGNMENT_CENTER
	_buy.focus_mode = FOCUS_NONE if _buy.disabled else FOCUS_ALL
	_buy.theme_type_variation = "Button" if ready else "GhostButton"
	_buy.accessibility_name = item.spoken
	_show_stage()


# One figure: today's value, then the next one in teal when it changes.
func _show_stat(i: int, stat: Dictionary) -> void:
	var now: String = stat.now
	var next: String = stat.next
	var unit: String = stat.unit
	var changes := now!=next and not now.is_empty()
	var plain := now+" › "+next+unit if changes else next+unit
	var text := "%s › [color=#%s]%s[/color]"%[now,P.TEAL_LIGHT.to_html(false),next+unit] if changes else plain
	var font := _stats[i].get_theme_font("normal_font")
	var px := 23
	while px>13 and font.get_string_size(plain,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>_stats[i].size.x-14:
		px -= 1
	_stats[i].add_theme_font_size_override("normal_font_size",px)
	_stats[i].add_theme_color_override("default_color",P.IVORY)
	_stats[i].text = text
	_stats[i].set_meta("plain",plain)
	_captions[i].text = stat.caption
	_fit(_captions[i],15)


# The picked item in motion, at today's level or the one on offer.
func _show_stage() -> void:
	var k := _journey.kit
	var id := _picked
	var item := fact(id)
	var level: int = item.level
	var steps := Skills.has_skill(id) or id=="motor"
	var can_peek: bool = steps and level>0 and item.cost>=0
	if id=="motor" and (k.half(id) or _included()):
		can_peek = false # The installed head already is the next model.
	if not can_peek:
		_next = false
	var shown := level+1 if _next else maxi(1,level)
	var reduced := _reduced()
	var live := false
	if not _stage and Skills.has_skill(id) and DisplayServer.get_name() != "headless":
		_stage = SkillStage.new()
		var frame := _shell.get_node("Stage") as Control
		_place(frame,_stage,"SkillPreview",Rect2(Vector2.ONE*2,STAGE.size-Vector2.ONE*4))
		frame.move_child(_stage,0)
	if _stage:
		if Skills.has_skill(id):
			_stage.reduced_motion = reduced
			live = _stage.display(id,shown,_stage_reach(k,id,shown))
		else:
			_stage.clear()
	if _turntable:
		_turntable.visible = id in MACHINE_ROWS
		if _turntable.visible:
			live = true
			var v := _preview(k,"motor") if _next else (k if k.level("vacuum") else _preview(k,"vacuum"))
			_turntable.reduced_motion = reduced
			_turntable.low = bool(_journey.hotel.settings.get("low_graphics", false))
			_turntable.show_machine(v.machine(),mini(4,v.level("motor")),_journey.tour.skills,_journey.has_star_finish())
	if _icon:
		_icon.free()
		_icon = null
	if not live:
		_icon = _mark(_shell.get_node("Stage"),id,Rect2(STAGE.size*0.5-Vector2(70,70),Vector2(140,140)))
	var word := "Motor" if id=="motor" else "Stage"
	var number := func(n: int) -> String: return ROMAN[clampi(n,0,ROMAN.size()-1)] if id=="motor" else str(n)
	_badge.visible = steps and (level>0 or id!="motor")
	_badge.text = "%s %s"%[word,number.call(shown)]
	if id=="motor" and (k.half(id) or (_next and k.half_next(id))):
		_badge.text = "Motor %s ½"%number.call(level+1)
	_badge.add_theme_color_override("font_color",P.AMBER if _next else P.IVORY)
	_badge.size.x = _width(_badge)+26
	_badge.move_to_front()
	_peek.visible = can_peek
	if can_peek:
		_peek.text = "‹  Back to %s"%number.call(level) if _next else "Show %s %s  ›"%[word.to_lower(),number.call(level+1)]
		_peek.accessibility_name = "Show %s %s"%[word,number.call(level if _next else level+1)]
		_peek.move_to_front()


# The circle a built-in ability sweeps; plug-ins size their own effect.
func _stage_reach(k: Kit, id: String, level: int) -> float:
	match id:
		"shock":
			var v := _preview(k,"shock") if level>k.level("shock") else k
			return v.shock_reach(float(_shot_context.get("cast_radius_bonus",0.0)))
		"overdrive":
			return k.sweep_radius()
		"magnet":
			return k.sweep_radius()+k.belt.magnet_radius(level)
	return 0.0


func _footprint(k: Kit, id: String, stage: int) -> String:
	return Skills.footprint(id,stage,1.0 if k.items.has("lens") else 0.0,_shot_context.get("cast_radius_bonus",0.0))


## A gift fits a whole tier, so its card asks for the whole step.
func _read(id: String, k: Kit, whole := false) -> Dictionary:
	var level := k.level(id) if id not in ["service","temper","riptide"] else 0
	var item := {"title":_label_of(id), "level":level, "top":0, "cost":-1, "price":"", "status":"", "key":"",
			"detail":"", "loads":"", "note":"", "stats":[], "gated":false, "half":false, "locked":false, "spoken":""}
	var requires := false
	var v := k
	match id:
		"service":
			item.title = "Hotel service"
			item.cost = -1 if k.serviced else 0
			item.price = "Fitted" if k.serviced else "Free"
			item.status = "" if k.serviced else "Ready"
			var refund := k.service_refund()
			item.note = "Lobby Vac and Motor I–III"+(", refunds "+P.money(refund) if refund and not k.serviced else "")
			# With a better motor there is nothing to fit: this is money back.
			if refund and k.level("motor") >= 3 and not k.serviced:
				item.title = "Motor refund"
				item.price = "+"+P.money(refund)
				item.note = "Hotel service pays back your vacuum and Motor I–III"
			item.detail = item.note
			item.spoken = "%s, %s, %s"%[item.title,item.note,item.price]
			return item
		"temper":
			item.title = "Sunfire"
			item.cost = -1 if _journey.tour.tempered() else Tour.TEMPER_PRICE
			item.detail = "Gold Shockwave rings, Cosmetic finish"
			item.note = "Turns your Shockwave rings gold"
		"riptide":
			item.title = "Riptide"
			item.cost = -1 if _journey.tour.riptide else Tour.RIPTIDE_PRICE
			item.detail = "Tidal RMB, %.1f m with two pumps" % _journey.tour.riptide_reach()
			item.stats = [_stat("","%.1f"%_journey.tour.riptide_reach()," m","Reach")]
			item.note = "Right mouse button in Tidal Observatory"
		"vacuum":
			v = _preview(k,"vacuum")
			item.title = v.title()
			item.cost = k.price("vacuum")
			item.detail = "%s per pulse"%_pulse(v)
			item.stats = _figures(id,k,v)
			if _show_service and not k.serviced:
				item.note = "Free with the Hotel service"
		_:
			requires = k.requires_vacuum(id)
			item.cost = k.price(id)
			item.top = _max(k,id)
			if Skills.is_plugin(id):
				item.title = Skills.display_name(id)
				item.detail = _skill_detail(id,k)
				item.stats = _skill_figures(id,k)
			else:
				# Before the Lobby Vac, compare with that machine, not bare hands.
				var base := _preview(k,"vacuum") if requires else k
				v = _preview(k,id,whole)
				if id=="motor" and v!=k and _included() and not whole:
					# Fit the same free service the button actually claims.
					v.claim_service(true)
				if id=="find":
					item.title = "Find"
				item.detail = _detail(id,base,v)
				item.stats = _figures(id,base,v)
				if id=="bag" and _collection(k):
					item.loads = _bag_loads(k,v)
				if id=="motor" and v.title()!=base.title():
					item.note = "Becomes the "+v.title()
				elif id=="motor" and _collection(k) and not level:
					item.note = "Lobby Vac tuning, step %d of %d" % [v.motor_steps,Kit.Trial.TUNE_COST.size()] if not v.level("motor") else "Next drive: Motor I"
				elif id=="luck":
					item.note = "Gold foil pays immediately. Only new pickups count."
	if id=="find":
		item.key = Controls.label(KEY_F) if level else ""
		item.note = "Press %s to mark every scrap that is left"%Controls.label(KEY_F)
	elif _swappable(id) and level:
		var slot := k.belt.slot_for(id)
		item.key = Controls.label(Belt.SOCKET_KEYS[slot], "rooms") if slot>=0 else ""
	if id=="bag":
		item.note = item.loads.get_slice(", ",1) if item.loads.contains(", ") else ""
		if item.loads.count(", ")>1:
			item.note = item.loads.substr(item.loads.find(", ")+2)
	elif id=="shock":
		item.note = _shot_note(k,v)
		if item.note and level and _collection(k):
			item.note += LEAST%Skills.MIN_COOLDOWN
	if Skills.is_plugin(id):
		# What it does before the first stage, its pace once the player knows it.
		item.note = _wait_note(id,k) if level else str(Skills.spec(id).get("short_desc",""))
	var free := id=="motor" and _included()
	if free:
		item.cost = 0
		item.note = "Motor III comes with the Hotel service"
		requires = false
	if item.note.is_empty() and Skills.has_skill(id):
		item.note = _wait_note(id,k)
	item.status = _status(item.cost,requires)
	item.locked = requires
	item.price = "Free" if free else P.money(item.cost) if item.cost>=0 else ("Max" if item.top>1 else "Owned")
	var tier := ""
	if item.top>1:
		tier = "Tier %s › %s of %d"%[_tier_name(k,id),_tier_name(v,id) if v!=k else str(level+1),item.top] if item.cost>=0 else "Tier %d of %d"%[level,item.top]
	if id=="motor" and not level and _collection(k) and not free:
		tier = item.note
	item.tier = tier
	item.half = _collection(k) and k.half(id)
	if _collection(k) and item.cost>=0 and not whole and (item.half or k.half_next(id)):
		item.note = "Half of tier %d. The other half costs %s"%[level+1,P.money(Kit.Trial.half_price(id,level,true))] \
				if not item.half else "Completes tier %d"%(level+1)
		if id=="motor":
			item.note = v.title()+", "+("Part 2/2, full power" if item.half else "Part 1/2, "+P.money(Kit.Trial.half_price(id,level,true))+" to finish")
	if id=="wide" and _collection(k) and not requires:
		item.note = "Sweeps widen from %d%% to %d%% clean in each room."%[Kit.Trial.WIDE_START,Kit.Trial.WIDE_FULL]
	item.spoken = "%s %s, %s, %s %s"%[item.title,tier,item.detail+(", "+item.loads if item.loads else ""),item.price,_spoken(item.status)]
	if Skills.is_plugin(id):
		item.spoken = item.spoken.replace(" › "," to ").replace(" s cd"," seconds cooldown").replace(" s cooldown"," seconds cooldown")
		item.spoken += ", "+_footprint(k,id,mini(level+1,k.max_level(id)))
	if id in ["motor","bag"] and item.cost>=0 and not requires and not free:
		var gate := _drive_gate() if id=="motor" else _journey.bag_gate()
		if not gate.is_empty():
			item.gated = true
			item.status = str(gate.get("label","Not yet"))
			var key := _key_name(str(gate.get("key","")))
			if id=="motor" and _collection(k):
				item.note = "Clean %s more in %s to fit this upgrade."%[P.count(gate.target-gate.cleaned),_journey.place_title(gate.room)]
			if key:
				item.note = "Or bring the "+key
			var money := _funds(item.cost)
			item.spoken = "%s %s, %s, next tier %s, %s, opens at %s, %s of %s cleaned%s"%[item.title,tier,item.detail,item.price,
					"affordable now" if money=="Funds ready" else _spoken(money).to_lower(),
					item.status,P.count(int(gate.get("cleaned",0))),P.count(int(gate.get("target",0))),", or with the "+key if key else ""]
	return item


# Only what changes the next shot right now: a saved ride, or a full bag.
func _shot_note(k: Kit, v: Kit) -> String:
	var free := v.capacity()-k.count
	var cap := v.shock_power(_shot_context)
	if k.belt.has_garden_charge():
		return Controls.say(k.belt.key_label("shock","One")+" charge saved for Shockwave")
	if not k.level("vacuum"):
		return "Works with the Lobby Vac"
	if free<=0:
		return "Unload first: your bag is full"
	if free<cap:
		return "Your bag has room for %s of it"%P.count(free)
	var base := v.shock_power()
	if base>0 and cap>base:
		return "Room boost +%d%% included"%roundi(100.0*(float(cap)/base-1.0))
	return ""


# Millions shorten on the card; the spoken line keeps every digit.
static func _big(n: int) -> String:
	return P.short_count(n) if n>=1000000 else P.count(n)


static func _stat(now: String, next: String, unit: String, caption: String) -> Dictionary:
	return {"now":now, "next":next, "unit":unit, "caption":caption}


func _skill_figures(id: String, k: Kit) -> Array:
	var level := k.level(id)
	var next := mini(level+1,k.max_level(id))
	var unit := {"chain":"Jump","corridor":"Lane","swarm":"Pulse"}.get(Skills.mechanic(id),"Radius") as String
	var bonus := _reach_bonus(id,k)
	var pair := func(read: Callable, suffix: String, caption: String) -> Dictionary:
		return _stat(read.call(level) if level else "",read.call(next),suffix,caption)
	return [
		pair.call(func(n: int) -> String: return str(Skills.stage_multiplier(id,n)),"×","Power"),
		pair.call(func(n: int) -> String: return _secs(Skills.stage_radius(id,n)+bonus)," m",unit),
		pair.call(func(n: int) -> String: return _secs(Skills.stage_cooldown(id,n))," s","Ready every"),
	]


# The same live figures the spoken detail reads, as value and caption.
func _figures(id: String, k: Kit, v: Kit) -> Array:
	var a := k.level(id)
	var b := v.level(id)
	var pull := _stat(_pulse(k),_pulse(v),"","Pieces per pulse")
	var speed := _journey.milestone.speed_percent()
	var draft := _collection(k)
	match id:
		"vacuum":
			return [_stat("",_pulse(v),"","Pieces per pulse"),_stat("",_big(k.capacity() if draft else v.capacity()),"","Bag")]
		"motor":
			return [pull] if draft else [pull,_stat(_big(k.capacity()),_big(v.capacity()),"","Bag")]
		"pull":
			return [pull]
		"speed":
			return [_stat(str(roundi(k.cadence()*1000)),str(roundi(v.cadence()*1000))," ms","Time per pulse")]
		"wide":
			if draft:
				return [_stat("%.2f"%k.sweep_radius(),"%.2f"%v.sweep_radius()," m","Base radius"),
						_stat("%.2f"%k.floor_radius(100,100),"%.2f"%v.floor_radius(100,100)," m","At %d%% clean"%Kit.Trial.WIDE_FULL)]
			return [_stat("%.2f"%k.sweep_radius(),"%.2f"%v.sweep_radius()," m","Radius")]
		"reach":
			return [_stat("+%.2f"%k.direct_bonus(),"+%.2f"%v.direct_bonus()," m","Direct reach")]
		"bag":
			return [_stat(_big(k.capacity()),_big(v.capacity()),"","Pieces it holds")]
		"walk":
			var now := k.walk_mps() if draft else Stride.walk_speed(a,speed)
			var next := v.walk_mps() if draft else Stride.walk_speed(b,speed)
			return [_stat("%.2f"%now,"%.2f"%next," m/s","Walking")]
		"sprint":
			if draft:
				var fmt := "+%.2f" if v.sprint_mps()<v.walk_mps() else "%.2f"
				return [_stat(fmt%k.sprint_mps() if a else "",fmt%v.sprint_mps()," m/s","Sprint"),
						_stat(_secs(k.sprint_seconds()) if a else "",_secs(v.sprint_seconds())," s","Stamina")]
			var walk := k.level("walk")
			return [_stat("%.2f"%Stride.sprint_speed(walk,a,speed) if a else "","%.2f"%Stride.sprint_speed(walk,b,speed)," m/s","Sprint"),
					_stat("%.0f"%Stride.sprint_duration(a) if a else "","%.0f"%Stride.sprint_duration(b)," s","Stamina")]
		"empty":
			var time := func(s: float) -> String: return "%.2f s"%s if s>0.0 else "Instant"
			var instant := not draft and _journey.current>=2
			var bonus := [k.transfer_seconds(),v.transfer_seconds()] if draft else [2.0*a,2.0*b]
			return [_stat("Instant" if instant else time.call(k.unload_seconds()),"Instant" if instant else time.call(v.unload_seconds()),"","Unload"),
					_stat(_secs(bonus[0]),_secs(bonus[1])," s","+50% pull after")]
		"tips":
			return [_stat("$%.2f"%(k.cents_per_piece()*0.01),"$%.2f"%(v.cents_per_piece()*0.01),"","Per piece")]
		"luck":
			var room := int(_shot_context.get("foil_room",_journey.current))
			return [_stat(str(a),str(b),"","Gold foil per 100 scraps"),_stat("",P.money(Tour.Foil.VALUE[room]),"","Cash per find")]
		"shock":
			var seals := float(_shot_context.get("seals",0.0))
			return [_stat(_big(k.shock_power(_shot_context)) if a else "",_big(v.shock_power(_shot_context)),"","Pieces"),
					_stat("%.2f"%k.shock_reach(seals) if a else "","%.2f"%v.shock_reach(seals)," m","Radius"),
					_stat(_secs(_period(k,id,a)) if a else "",_secs(_period(v,id,b))," s","Rest, "+("%d › "%k.belt.charge_cost() if a and k.belt.charge_cost()!=v.belt.charge_cost() else "")+"%d pulls"%v.belt.charge_cost()) if draft else
					_stat(str(k.belt.charge_cost()) if a else "",str(v.belt.charge_cost()),"","Pulls to charge")]
		"find":
			return [_stat("",str(int(FIND_SECONDS))," s","Marks scraps for"),_stat("","Free","","Each use")]
		"overdrive", "magnet":
			var power := func(n: int) -> String:
				if id=="overdrive":
					return "+%d%%"%(k.belt.pull_percent(n)-100 if draft else (n+1)*25)
				return "+%.2f"%(k.belt.magnet_radius(n) if draft else 0.35+0.25*n)
			var on := func(n: int) -> String: return _secs(k.belt.active_duration(n)) if draft else "%d"%Belt.duration(n)
			var rest := func(n: int) -> String: return _secs(_period(k,id,n)) if draft else "%d"%Belt.cooldown(n)
			return [_stat(power.call(a) if a else "",power.call(b),"" if id=="overdrive" else " m","Pull" if id=="overdrive" else "Radius"),
					_stat(on.call(a) if a else "",on.call(b)," s","Active"),
					_stat(rest.call(a) if a else "",rest.call(b)," s","Ready every" if draft else "Rest")]
	return []


## Seconds from one use to the next, counted the same way for every skill.
func _period(k: Kit, id: String, stage: int) -> float:
	if Skills.is_plugin(id):
		return Skills.stage_cooldown(id,stage)
	if id=="shock":
		return maxf(Belt.RECOVERY,Belt.Trial.SHOCK_REST_SECONDS[stage])
	return k.belt.active_duration(stage)+k.belt.rest_duration(stage)


const LEAST := ", never under %d s"

func _wait_note(id: String, k: Kit) -> String:
	if not Skills.is_plugin(id) and not _collection(k):
		return ""
	var level := k.level(id)
	var now := _secs(_period(k,id,maxi(1,level)))
	var least := LEAST%Skills.MIN_COOLDOWN
	if level and level<_max(k,id):
		return "Next stage: every %s s"%_secs(_period(k,id,level+1))+least
	return "Ready every %s s"%now+least


func _reach_bonus(id: String, k: Kit) -> float:
	var mechanic := Skills.mechanic(id)
	if mechanic in ["chain","corridor"]:
		return 0.0
	var lens := 1.0 if k.items.has("lens") else 0.0
	return lens if mechanic=="swarm" else lens+float(_shot_context.get("cast_radius_bonus",0.0))


func _riptide_ready() -> bool:
	const Games = preload("res://game/campaign/activity_record.gd")
	if _journey.current!=Games.TIDAL:
		return false
	var saved: Dictionary = _journey.rooms.get(str(Games.TIDAL),{})
	return _journey.tour.pumps_ready(Games.count_done(Games.bits(Games.TIDAL,saved)))


func _drive_gate() -> Dictionary:
	return _journey.drive_gate() if _journey else {}


# What the Motor price needs from the wallet, ignoring any drive gate.
func _funds(cost: int) -> String:
	if cost<0:
		return ""
	var money := _status(cost,false)
	return "Funds ready" if money=="Ready" else money


func _item_name(id: String, k: Kit) -> String:
	if Skills.is_plugin(id):
		return "%s, Stage %d" % [Skills.display_name(id), k.level(id)]
	match id:
		"service":
			return "Hotel service"
		"find":
			return "Find"
		"temper":
			return "Sunfire"
		"riptide":
			return "Riptide"
		"motor":
			if not k.level("motor") and k.motor_steps:
				return "Motor, Tune %d/%d"%[k.motor_steps,Kit.Trial.TUNE_PULL.size()]
			if k.half("motor"):
				return "Motor "+ROMAN[k.level("motor")+1]+", Part 1/2"
			return "Motor "+ROMAN[clampi(k.level("motor"),0,ROMAN.size()-1)]
	if _collection(k) and _max(k,id)>1:
		# Ten- and fourteen-step lines: the receipt names the tier just fitted.
		return "%s %s"%[_label_of(id),_tier_name(k,id)]
	return _label_of(id)


## Completed tiers, with ½ while the next one is half paid.
static func _tier_name(k: Kit, id: String) -> String:
	return str(k.level(id))+("½" if _collection(k) and k.half(id) else "")


func _label_of(id: String) -> String:
	return Kit.LABELS.get(id,FALLBACK.get(id,id))


# The legacy kit has no such property; get() then answers null, not true.
static func _collection(k: Kit) -> bool:
	return k.get("collection")==true


func _max(k: Kit, id: String) -> int:
	return k.max_level(id) if _collection(k) or Skills.is_plugin(id) else Kit.COSTS[id].size()


static func _key_name(key: String) -> String:
	return "Room %s key"%key.trim_prefix("key") if key.begins_with("key") else key


# The first upgrade the wallet covers, other than the motor.
func _first_ready() -> String:
	for id: String in (COLLECTION_ROWS if _collection(_journey.kit) else SUPPLY_ROWS):
		if id!="motor" and fact(id).status=="Ready":
			return id
	return "motor"


func _preview(k: Kit, id: String, whole := false) -> Kit:
	if k.price(id)<0:
		return k
	if Skills.is_plugin(id):
		return _skill_preview(k,id)
	if _collection(k):
		return _restored(k,id,whole)
	# The preview also has to work when the player cannot afford the next
	# tier. Restore the perks and legacy floors without buying on the live kit.
	var copy := Kit.new()
	copy.items = k.items
	copy.bonuses(_journey.milestone)
	if not copy.restore(k.snapshot()):
		return k
	copy.belt.training = k.belt.training.duplicate()
	if copy.requires_vacuum(id):
		copy.levels.vacuum = 1
	copy.levels[id] += 1
	copy.belt.configure(copy.levels,copy.legacy_capacitor)
	return copy


# Collection preview: the next tier goes into a copy of the save and the
# kit's own restore rebuilds it, so retained legacy storage, reach, movement
# and ability floors apply exactly as they will after the purchase. A bag
# step still covered by retained storage is skipped, the way its price is.
# A preview restore cannot reject anything the live kit accepted except the
# tier itself; if it does, show no change rather than a guessed one.
# Plug-in stages live on the belt, not in levels: restore a copy of the
# save, then raise the stage there. Never touches the live kit.
func _skill_preview(k: Kit, id: String) -> Kit:
	var copy := Kit.new(_collection(k))
	copy.items = k.items
	copy.bonuses(_journey.milestone)
	if not copy.restore(k.snapshot().duplicate(true)):
		return k
	copy.belt.training = k.belt.training.duplicate()
	if not copy.belt.set_skill_level(id,copy.level(id)+1):
		return k
	return copy


func _restored(k: Kit, id: String, whole := false) -> Kit:
	if Skills.is_plugin(id):
		return _skill_preview(k,id)
	var data: Dictionary = k.snapshot().duplicate(true)
	if k.requires_vacuum(id):
		data.levels.vacuum = 1
	var top := k.max_level(id)
	var tune := k.next_tune() if id=="motor" and not whole else -1
	if tune>=0:
		data.motor_steps = tune+1
	var parts: Dictionary = data.get("halves",{})
	var first_half := k.half_next(id) and not whole
	if first_half:
		parts[id] = true
	else:
		parts.erase(id)
	data.halves = parts
	while data.levels[id]<top:
		if not first_half and tune<0:
			data.levels[id] += 1
		var copy := Kit.new(true)
		copy.items = k.items
		copy.bonuses(_journey.milestone)
		if not copy.restore(data):
			return k
		# Training lives in the journey, outside the cash upgrade snapshot.
		copy.belt.training = k.belt.training.duplicate()
		if id!="bag" or copy.base_slots()>k.base_slots():
			return copy
	return k


func _floor_left() -> int:
	return maxi(0,int(Journey.TOTALS[_journey.current])-_journey.removed())


func _status(price: int, locked: bool) -> String:
	if price<0:
		return ""
	if locked:
		return "Needs vacuum"
	var missing := price-_journey.kit.cash
	if missing<=0:
		return "Ready"
	# Always the live bag: no preview spending, no projected Tip Jar.
	var due := _journey.kit.pending()
	if missing<=due:
		return "Unload first"
	if due:
		# Still short after selling everything in the bag right now.
		return "Short "+P.money(missing-due)
	return "Need "+P.money(missing)


# Spoken form of a status: a shortfall names the sale it already assumes.
func _spoken(status: String) -> String:
	if status.begins_with("Short ") and _journey:
		return "%s after the %s pending sale"%[status,P.money(_journey.kit.pending())]
	return status


func _tone(status: String) -> Color:
	if status in ["Ready","Always ready"]:
		return P.TEAL_LIGHT
	if status=="Needs vacuum" or status.begins_with("Need ") or status.begins_with("Short "):
		return P.CORAL
	return P.AMBER if status=="Unload first" else P.STEEL_LIGHT


# Every row uses the same tight " › " and ", " so long numbers keep room at 720p.
func _change(old: String, new: String, gap := " › ") -> String:
	return old if old==new else old+gap+new


func _detail(id: String, k: Kit, v: Kit) -> String:
	if _collection(k) and id not in ["find","shock"]:
		return _draft_detail(id,k,v)
	var a := k.level(id)
	var b := v.level(id)
	var speed := _journey.milestone.speed_percent()
	match id:
		"motor":
			return _change(P.count(k.power()),P.count(v.power())," › ")+" per pulse, Bag "+_change(P.count(k.capacity()),P.count(v.capacity())," › ")
		"wide":
			return _change("%.2f"%k.sweep_radius(),"%.2f"%v.sweep_radius())+" m radius"
		"speed":
			var text := _change("%d"%roundi(k.cadence()*1000),"%d"%roundi(v.cadence()*1000))+" ms per pulse"
			if v.power() > k.power() and k.level("vacuum"):
				text += ", +%d pieces"%(v.power()-k.power())
			return text
		"bag":
			return _change(P.count(k.capacity()),P.count(v.capacity()))+" pieces"
		"tips":
			return _change("$%.2f"%(k.cents_per_piece()*0.01),"$%.2f"%(v.cents_per_piece()*0.01))+" per piece"
		"empty":
			# Every paid sale arms +50% pull; it starts on the next productive pull, including RMB but excluding Q.
			# Legacy campaigns timed only the hotel. Collection uses one timer everywhere.
			var boost := "+50% pull for "+_change(str(2*a),str(2*b))+" s"
			if _journey.current<2:
				return "Unload "+_change("%.2f"%k.unload_seconds(),"%.2f"%v.unload_seconds())+" s, then "+boost
			return "Instant sale here, then "+boost
		"walk":
			return _change("%.2f"%Stride.walk_speed(a,speed),"%.2f"%Stride.walk_speed(b,speed))+" m/s walking"
		"sprint":
			var walk := k.level("walk")
			if not a:
				return "Sprint %.2f m/s, %.0f s stamina"%[Stride.sprint_speed(walk,b,speed),Stride.sprint_duration(b)]
			var boost := _change("%.2f"%Stride.sprint_speed(walk,a,speed),"%.2f"%Stride.sprint_speed(walk,b,speed))
			return boost+" m/s, "+_change("%.0f"%Stride.sprint_duration(a),"%.0f"%Stride.sprint_duration(b))+" s stamina"
		"find":
			return "Marks every scrap left for %d s, free each use"%FIND_SECONDS
		"shock":
			var seals := float(_shot_context.get("seals",0.0))
			var pieces := _change(P.count(k.shock_power(_shot_context)) if a else "Off",P.count(v.shock_power(_shot_context))," › ")
			var reach := "%.2f"%v.shock_reach(seals)
			var pulls := str(v.belt.charge_cost())
			if a:
				reach = _change("%.2f"%k.shock_reach(seals),reach," › ")
				pulls = _change(str(k.belt.charge_cost()),pulls," › ")
			return pieces+" pieces, "+reach+" m, "+pulls+" pulls"
		"overdrive", "magnet":
			# Strength, time on and rest, each current › next, like the Q row.
			var now := "+%d%%"%((a+1)*25) if id=="overdrive" else "+%.2f"%(0.35+0.25*a)
			var next := "+%d%%"%((b+1)*25) if id=="overdrive" else "+%.2f"%(0.35+0.25*b)
			var on := "%d"%Belt.duration(b)
			var rest := "%d"%Belt.cooldown(b)
			if a:
				on = _change("%d"%Belt.duration(a),on," › ")
				rest = _change("%d"%Belt.cooldown(a),rest," › ")
			var power := _change(now if a else "Off",next," › ")+(" pull" if id=="overdrive" else " m radius")
			return power+", "+on+" s on, "+rest+" s rest"
	return ""


# The card describes the equipped stage. Show both ends of each upgrade
# on its row so the cooldown on the card also appears in the comparison.
func _skill_detail(id: String, k: Kit) -> String:
	var level := k.level(id)
	var unit := "m radius"
	var bonus := 1.0 if k.items.has("lens") else 0.0
	match Skills.mechanic(id):
		"chain":
			bonus = 0.0
			unit = "m jumps"
		"corridor":
			bonus = 0.0
			unit = "m lane"
		"swarm":
			unit = "m pulses"
		_:
			bonus += float(_shot_context.get("cast_radius_bonus",0.0))
	if k.price(id)<0 and level:
		return "%s %s, %d× power, %s s cd"%[_secs(Skills.stage_radius(id,level)+bonus),unit,
				Skills.stage_multiplier(id,level),_secs(Skills.stage_cooldown(id,level))]
	var next := mini(level+1,k.max_level(id))
	var reach := _secs(Skills.stage_radius(id,next)+bonus)
	var power := str(Skills.stage_multiplier(id,next))
	var cooldown := _secs(Skills.stage_cooldown(id,next))
	if level:
		reach = _change(_secs(Skills.stage_radius(id,level)+bonus),reach)
		power = _change(str(Skills.stage_multiplier(id,level)),power)
		cooldown = _change(_secs(Skills.stage_cooldown(id,level)),cooldown)
	return "%s %s, %s× power, %s s cooldown" % [reach,unit,power,cooldown]


static func _secs(seconds: float) -> String:
	return ("%.1f"%seconds).trim_suffix(".0")


static func _pulse(k: Kit) -> String:
	var units := k.mean_power_hundredths()
	var number := P.count(units/100)
	if units%100 and units<100000:
		number += (".%02d"%(units%100)).trim_suffix("0")
	return number


func _pulse_change(k: Kit, v: Kit) -> String:
	var average := (k.mean_power_hundredths()%100 and k.mean_power_hundredths()<100000) or (v.mean_power_hundredths()%100 and v.mean_power_hundredths()<100000)
	return _change(_pulse(k),_pulse(v))+(" avg per pulse" if average else " per pulse")


# Collection 06 rows. Every figure is read from the live kit (k) and the
# restored next tier (v), so permanent perks and retained legacy effects are
# already inside both numbers; nothing here re-derives a draft table.
func _draft_detail(id: String, k: Kit, v: Kit) -> String:
	var a := k.level(id)
	var b := v.level(id)
	match id:
		"luck":
			var room := int(_shot_context.get("foil_room",_journey.current))
			return _change(str(a),str(b))+" gold foil per 100 scraps, "+P.money(Tour.Foil.VALUE[room])+" each, Pays immediately"
		"motor":
			# Motor owns base pull and the machine. Storage is the bag line's.
			var text := _pulse_change(k,v)
			return text+", bag unchanged" if v!=k else text
		"pull":
			var now := "base" if k.pull_percent()<=100 else "+%d%%"%(k.pull_percent()-100)
			return _pulse_change(k,v)+", intake "+_change(now,"+%d%%"%(v.pull_percent()-100))
		"speed":
			# Rhythm only: pulse power belongs to Motor and Pull.
			var text := _change("%d"%roundi(k.cadence()*1000),"%d"%roundi(v.cadence()*1000))+" ms per pulse"
			if v!=k and v.cadence()>0.0:
				text += ", +%d%% pulses"%roundi(100.0*(k.cadence()/v.cadence()-1.0))
			return text
		"wide":
			return _change("%.2f"%k.sweep_radius(),"%.2f"%v.sweep_radius())+" m radius, Widens from %d%% to %d%% clean"%[Kit.Trial.WIDE_START,Kit.Trial.WIDE_FULL]
		"reach":
			return _change("+%.2f"%k.direct_bonus(),"+%.2f"%v.direct_bonus())+" m direct reach"
		"bag":
			return _bag_detail(k,v,false)
		"walk":
			return _change("%.2f"%k.walk_mps(),"%.2f"%v.walk_mps())+" m/s walking"
		"sprint":
			if not b:
				return ""
			# A total speed is never below walking; a bonus always is.
			var bonus := v.sprint_mps()<v.walk_mps()
			var fmt := "+%.2f" if bonus else "%.2f"
			var speed := _change(fmt%k.sprint_mps() if a else "Off",fmt%v.sprint_mps())
			var time := _change(_secs(k.sprint_seconds()),_secs(v.sprint_seconds())) if a else _secs(v.sprint_seconds())
			return ("Sprint " if not bonus else "")+speed+" m/s, "+time+" s stamina"
		"empty":
			var boost := "+50% pull for "+_change(_secs(k.transfer_seconds()),_secs(v.transfer_seconds()))+" s"
			var now := k.unload_seconds()
			var next := v.unload_seconds()
			if now == 0.0:
				return "Instant unload, then "+boost
			var timing := _change("%.2f"%now,"%.2f"%next)+" s" if next>0.0 else "%.2f s › instant"%now
			return "Unload "+timing+", then "+boost
		"tips":
			return _change("$%.2f"%(k.cents_per_piece()*0.01),"$%.2f"%(v.cents_per_piece()*0.01))+" per piece"
		"overdrive", "magnet":
			# Strength, time on and rest, each its own current › next.
			var power := func(t: int) -> String:
				if not t:
					return "Off"
				return "+%d%%"%(k.belt.pull_percent(t)-100) if id=="overdrive" else "+%.2f"%k.belt.magnet_radius(t)
			# Unowned: the tier bought, as the Q row does. Owned: current › next.
			var on := _secs(k.belt.active_duration(b))
			var rest := _secs(k.belt.rest_duration(b))
			if a:
				on = _change(_secs(k.belt.active_duration(a)),on)
				rest = _change(_secs(k.belt.rest_duration(a)),rest)
			return _change(power.call(a),power.call(b))+(" pull" if id=="overdrive" else " m radius")+", "+on+" s on, "+rest+" s rest"
	return ""


# Exact below 100,000; above it the ladder's round steps read as 250k or
# 2.5M. Used only when the exact line would drop under 12 px.
static func _short_count(n: int) -> String:
	if n<100000:
		return P.count(n)
	if n<1000000:
		return ("%.1f"%(n/1000.0)).trim_suffix(".0")+"k"
	return ("%.1f"%(n/1000000.0)).trim_suffix(".0")+"M"


static func _num(n: int, short: bool) -> String:
	return _short_count(n) if short else P.count(n)


# Second bag line: base storage, then each permanent addition on its own.
func _bag_detail(k: Kit, v: Kit, short: bool) -> String:
	var parts := PackedStringArray(["Base "+_change(_num(k.base_slots(),short),_num(v.base_slots(),short))])
	if k.bag_percent()>100:
		parts.append("+%d%% perk"%(k.bag_percent()-100))
	var skate := 15 if k.items.get("skate",false)==true else 0
	if skate:
		parts.append("+15 Skate")
	var keys := k.wall_slots()-skate
	if keys>0:
		parts.append("+%d key%s"%[keys,"" if keys==1 else "s"])
	return ", ".join(parts)


# Third bag line: what the bag holds now › after, and the loads this room
# still needs at each size, counting what is already held.
func _bag_loads(k: Kit, v: Kit, short := false) -> String:
	var left := _floor_left()
	var now := Kit.Bags.loads_left(left,k.count,k.capacity())
	var next := Kit.Bags.loads_left(left,k.count,v.capacity()) if v!=k else now
	var holds := "Holds "+_change(_num(k.capacity(),short),_num(v.capacity(),short))
	# When the purchase cannot save another trip here, show what the
	# next full, unvisited room costs in loads with the same bonuses.
	var room := _journey.next_room()
	if v!=k and k.count==0 and now==next and now in [0,1] and room>=0 and room<=Journey.LAST and not (_journey.visited & (1<<room)):
		var total := int(Journey.TOTALS[room])
		var old_loads := Kit.Bags.loads_left(total,0,k.capacity())
		var new_loads := Kit.Bags.loads_left(total,0,v.capacity())
		if old_loads>new_loads:
			var where := "After Hours" if room==1 else ("Express" if room==Journey.LAST else str(Journey.DRIVE_STOPS[room-2]))
			var here := "1 here, " if now else ""
			return "%s, %s%s %s › %s %s"%[holds,here,where,P.count(old_loads),P.count(new_loads),"load" if new_loads==1 else "loads"]
	if now==0:
		return holds+", room clear"
	if now<0:
		return holds
	var word := "load" if next==1 else "loads"
	return holds+", "+_change(_num(now,short),_num(next,short))+" "+word+" left here"


# Tab walks tabs, list, stage switch, keys, buy, close. Arrows move in the
# list; left goes to the picked item's buttons and right comes back.
func _links(ids: Array[String]) -> void:
	var rows: Array[Button] = []
	for id in ids:
		rows.append(_rows[id])
	var active := _open_tab()
	var tools: Array[Button] = []
	for b: Button in [_peek]+_equip+[_buy]:
		if b.visible and not b.disabled:
			tools.append(b)
	var heads := _heads()
	var order: Array[Button] = heads.duplicate()
	order.append_array(rows)
	order.append_array(tools)
	order.append(_back)
	for i in order.size():
		var b := order[i]
		b.focus_previous = b.get_path_to(order[i-1])
		b.focus_next = b.get_path_to(order[(i+1)%order.size()])
		b.focus_neighbor_top = b.focus_previous
		b.focus_neighbor_bottom = b.focus_next
		b.focus_neighbor_left = b.get_path_to(tools[-1] if tools else active)
		b.focus_neighbor_right = b.get_path_to(_back)
	var picked: Button = _rows[_picked]
	for i in tools.size():
		var b := tools[i]
		b.focus_neighbor_left = b.get_path_to(tools[maxi(0,i-1)])
		b.focus_neighbor_right = b.get_path_to(tools[i+1] if i+1<tools.size() and b!=_peek else picked)
		b.focus_neighbor_top = b.get_path_to(active if b==_peek or not _peek.visible else _peek)
		b.focus_neighbor_bottom = b.get_path_to(tools[-1] if b==_peek else active)
	rows[0].focus_neighbor_top = rows[0].get_path_to(active)
	rows[-1].focus_neighbor_bottom = rows[-1].get_path_to(rows[0])
	for i in heads.size():
		var tab := heads[i]
		tab.focus_neighbor_top = tab.get_path_to(rows[-1])
		tab.focus_neighbor_bottom = tab.get_path_to(rows[0])
		tab.focus_neighbor_left = tab.get_path_to(heads[maxi(0,i-1)])
		tab.focus_neighbor_right = tab.get_path_to(heads[i+1] if i+1<heads.size() else _back)
	_back.focus_neighbor_left = _back.get_path_to(heads[-1])
	_back.focus_neighbor_bottom = _back.get_path_to(rows[0])


# Draws the 32-unit marks in the pixels of their place. Scaling the drawing
# itself also scaled the soft edge of its lines, so big marks looked smeared.
class Pen:
	var on: Control
	var k := 1.0

	func _init(canvas: Control) -> void:
		on = canvas
		k = canvas.size.x/32.0

	func _points(points: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in points:
			out.append(p*k)
		return out

	func draw_circle(at: Vector2, r: float, ink: Color, filled := true, wide := -1.0, smooth := false) -> void:
		on.draw_circle(at*k,r*k,ink,filled,wide*k if wide > 0.0 else wide,smooth)

	func draw_arc(at: Vector2, r: float, from: float, to: float, count: int, ink: Color, wide: float, smooth := false) -> void:
		on.draw_arc(at*k,r*k,from,to,maxi(count,int(count*k)),ink,wide*k,smooth)

	func draw_line(from: Vector2, to: Vector2, ink: Color, wide: float, smooth := false) -> void:
		on.draw_line(from*k,to*k,ink,wide*k,smooth)

	func draw_polyline(points: PackedVector2Array, ink: Color, wide: float, smooth := false) -> void:
		on.draw_polyline(_points(points),ink,wide*k,smooth)

	func draw_rect(box: Rect2, ink: Color, filled := true, wide := -1.0, smooth := false) -> void:
		var place := Rect2(box.position*k,box.size*k)
		if filled:
			on.draw_rect(place,ink)
		else:
			on.draw_rect(place,ink,false,wide*k,smooth)

	func draw_texture_rect(picture: Texture2D, box: Rect2, tile: bool) -> void:
		on.draw_texture_rect(picture,Rect2(box.position*k,box.size*k),tile)
