extends "res://ui/collectible_reveal.gd"
## Three pearls lie in the clam and the visitor takes one. Icons, figures and
## worth come from the Supplies shop, so both always say the same. Leaving the
## card takes nothing: the clam keeps the same three until one is chosen.
signal chosen(id: String)
const Quiet = preload("res://ui/quiet_list.gd")
const Controls = preload("res://game/controls.gd")
const WIDE := Vector2(1100,540)
const LEFT := 458.0
const ROW := Vector2(600,92)
const FIRST := 158.0
const STEP := 102.0
var ids: Array[String] = []
var picked := 0
var _rows: Array[Button] = []

func offer(model: Node3D, offers: Array[String], shop, journey) -> void:
	ids = offers
	layer = 80
	var shade := ColorRect.new()
	shade.color = Color("091216ce")
	shade.theme = Metal.build()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(panel)
	panel.theme_type_variation = &"Dialog"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.size = WIDE
	panel.position = (shade.size-WIDE)*0.5
	panel.pivot_offset = WIDE*0.5
	panel.add_child(halo)
	halo.size = WIDE
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.draw.connect(_draw_dial)
	_stage(model)
	panel.add_child(sparks)
	sparks.size = WIDE
	sparks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sparks.draw.connect(_draw_burst)
	_label("PEARLS  OF  THE  LOW  TIDE","Eyebrow",int(LEFT),44,600,26)
	var heading := _label("Take one of three" if ids.size() == 3 else ("Take one of two" if ids.size() == 2 else "The clam's gift"),"Display",int(LEFT)-2,72,602,62)
	heading.add_theme_font_size_override("font_size",40)
	# A shop that was never opened does not know its journey yet.
	var known = shop._journey
	shop._journey = journey
	for i in ids.size():
		_row(i,shop,shop._read(ids[i],journey.kit))
	shop._journey = known
	panel.add_child(button)
	button.position = Vector2(LEFT,FIRST+STEP*3+8)
	button.size = Vector2(380,53)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(take)
	var later := _label(Controls.say("Esc  Decide later"),"Muted",int(LEFT)+400,int(FIRST+STEP*3)+8,200,53)
	later.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	opened = true
	set_process(not reduced_motion)
	face_front()
	select(0)

func _row(i: int, shop, item: Dictionary) -> void:
	var b := Button.new()
	panel.add_child(b)
	b.position = Vector2(LEFT,FIRST+STEP*i)
	b.size = ROW
	b.focus_mode = Control.FOCUS_NONE
	b.accessibility_name = item.spoken
	b.pressed.connect(select.bind(i))
	_rows.append(b)
	var well := Panel.new()
	well.name = "Well"
	b.add_child(well)
	well.position = Vector2(18,14)
	well.size = Vector2(64,64)
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.add_theme_stylebox_override("panel",Quiet.chip_box(Metal.INK,Color.TRANSPARENT,0))
	shop._mark(b,ids[i],Rect2(26,22,48,48))
	_text(b,"Name",item.title,Rect2(100,10,300,34),23,HORIZONTAL_ALIGNMENT_LEFT)
	_text(b,"Tier",item.get("tier",""),Rect2(400,10,182,34),16,HORIZONTAL_ALIGNMENT_RIGHT)
	var parts := PackedStringArray()
	for stat: Dictionary in item.stats.slice(0,2):
		var change: String = stat.next if str(stat.now).is_empty() or stat.now == stat.next else "%s › %s" % [stat.now,stat.next]
		parts.append("%s  %s%s" % [stat.caption,change,stat.unit])
	_text(b,"Gain","   ·   ".join(parts) if not parts.is_empty() else item.detail,Rect2(100,46,482,32),18,HORIZONTAL_ALIGNMENT_LEFT)

func _text(b: Button, id: String, words: String, bounds: Rect2, px: int, side: HorizontalAlignment) -> void:
	var line := Label.new()
	line.name = id
	b.add_child(line)
	line.position = bounds.position
	line.size = bounds.size
	line.horizontal_alignment = side
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_override("font",Metal.font(680 if id == "Name" else 560,true))
	line.text = words
	while px > 12 and line.get_theme_font("font").get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > bounds.size.x:
		px -= 1
	line.add_theme_font_size_override("font_size",px)
	line.clip_text = true

func select(i: int) -> void:
	picked = clampi(i,0,ids.size()-1)
	for k in _rows.size():
		var on := k == picked
		for state: String in ["normal","hover","pressed"]:
			_rows[k].add_theme_stylebox_override(state,Quiet.row_box(on,state == "hover"))
		for child in _rows[k].get_children():
			if child is Label:
				child.add_theme_color_override("font_color",Metal.INK if on else (Metal.STEEL_LIGHT if child.name == &"Tier" else Metal.IVORY))
				child.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	button.text = "Take "+(_rows[picked].get_node("Name") as Label).text

func take() -> void:
	if opened:
		chosen.emit(ids[picked])
		dismiss()

# The longer panel needs the divider and the dial of its own.
func _draw_dial() -> void:
	for i in 32:
		halo.draw_circle(CENTER,183.0-i*4.0,Color(Metal.TEAL,0.026))
	for i in 48:
		var ray := Vector2.RIGHT.rotated(i*TAU/48)
		var major := i%6 == 0
		halo.draw_line(CENTER+ray*(164 if major else 169),CENTER+ray*174,Color(Metal.TEAL_LIGHT,0.85 if major else 0.34),2.0 if major else 1.0,true)
	halo.draw_line(Vector2(LEFT,144),Vector2(LEFT+ROW.x,144),Color(Metal.STEEL,0.3))
	halo.draw_line(Vector2(LEFT,144),Vector2(LEFT+64,144),Metal.AMBER,2.0)

func _input(event: InputEvent) -> void:
	if not opened:
		return
	if event is InputEventMouse:
		# The rows and the button take their own clicks. The dial can be turned.
		var spot: Vector2 = panel.get_global_transform().affine_inverse()*event.position
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed and spot.distance_to(CENTER) < 190.0
		elif event is InputEventMouseMotion and dragging:
			rotate_model(event.relative.x*0.012,event.relative.y*0.012)
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_1, KEY_2, KEY_3:
				if event.keycode-KEY_1 < ids.size():
					select(event.keycode-KEY_1)
			KEY_UP, KEY_W: select(posmod(picked-1,ids.size()))
			KEY_DOWN, KEY_S: select(posmod(picked+1,ids.size()))
			KEY_LEFT: rotate_model(-0.17,0)
			KEY_RIGHT: rotate_model(0.17,0)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E:
				if not event.echo:
					take()
			KEY_ESCAPE:
				if not event.echo:
					dismiss()
	elif event.is_action_pressed("ui_accept"):
		take()
	elif event.is_action_pressed("ui_cancel"):
		dismiss()
