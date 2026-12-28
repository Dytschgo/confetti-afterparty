extends Control
## How a game is played, as two or three small moving pictures. It stands over the
## frozen game before the first start, and again whenever the player presses H.
## The scenes themselves are in ui/shows, one file for each room.
signal closed(start: bool)
const P := preload("res://ui/ui_theme.gd")
const Show := preload("res://ui/show.gd")
const Controls := preload("res://game/controls.gd")
const Record := preload("res://game/campaign/activity_record.gd")
const SHOWS := {
	Record.OCEAN: preload("res://ui/shows/ocean.gd"),
	Record.NEON: preload("res://ui/shows/neon.gd"),
	Record.ORBIT: preload("res://ui/shows/orbit.gd"),
	Record.EMBER: preload("res://ui/shows/ember.gd"),
	Record.TIDAL: preload("res://ui/shows/tidal.gd"),
	Record.EXPRESS: preload("res://ui/shows/express.gd"),
}
const PICTURE := Vector2(290, 196)
const START := [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E, KEY_H]

var pictures: Array[Control] = []
var card := PanelContainer.new()
var captions := VBoxContainer.new()
var caption_inset := 0.0
var _done := false


static func has(room: int) -> bool:
	return SHOWS.has(room)


## `first` is the guide before the first game: Escape leaves the game there, and
## only closes the guide later on.
func open(room: int, site: int, title: String, first: bool, still := false) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = P.build()
	mouse_filter = MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color("020d13a0")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var middle := CenterContainer.new()
	add_child(middle)
	middle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	card.add_theme_stylebox_override("panel", P.A.glass("dialog_frame", [36, 26, 36, 28]))
	middle.add_child(card)
	# A sentence already in progress finishes above the pictures, in front
	# of the dimmer. It must not move the card or its Start button.
	# The orbital games keep their second score plate at the upper left.
	caption_inset = 400.0 if room == Record.ORBIT else 0.0
	add_child(captions)
	captions.mouse_filter = MOUSE_FILTER_IGNORE
	captions.alignment = BoxContainer.ALIGNMENT_END
	captions.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	captions.grow_vertical = GROW_DIRECTION_BEGIN
	card.item_rect_changed.connect(_place_captions)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	card.add_child(column)
	var name_line := _word(title, 30, P.IVORY, 700)
	column.add_child(name_line)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	column.add_child(row)
	var said := PackedStringArray()
	for scene: Array in SHOWS[room].cards(site):
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 12)
		row.add_child(cell)
		var picture := Show.new(scene[0], PICTURE, scene[2], scene[3])
		picture.still = still
		pictures.append(picture)
		cell.add_child(_frame(picture))
		cell.add_child(_word(scene[1], 18, P.IVORY, 600))
		said.append(scene[1])
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(foot)
	var start := Button.new()
	start.theme_type_variation = &"PrimaryButton"
	start.text = "Start" if first else "Continue"
	start.custom_minimum_size = Vector2(230, 48)
	start.focus_mode = FOCUS_NONE
	start.pressed.connect(_leave.bind(true))
	foot.add_child(start)
	accessibility_name = "%s. %s." % [title, ". ".join(said)]
	if not still:
		card.modulate.a = 0.0
		create_tween().tween_property(card, "modulate:a", 1.0, 0.18)


func _place_captions() -> void:
	captions.offset_bottom = card.position.y - 12


## The host sends every event here while the guide is open.
func handle(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_leave(true)
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode else event.keycode
		if key == KEY_ESCAPE:
			_leave(false)
		elif key in START:
			_leave(true)


func _leave(start: bool) -> void:
	if not _done:
		_done = true
		closed.emit(start)


## Round corners for a picture, with a thin line over them.
func _frame(picture: Control) -> Control:
	var mask := Panel.new()
	mask.custom_minimum_size = PICTURE
	mask.clip_children = CLIP_CHILDREN_ONLY
	var look := StyleBoxFlat.new()
	look.bg_color = P.GRAPHITE_DEEP
	look.set_corner_radius_all(12)
	mask.add_theme_stylebox_override("panel", look)
	mask.add_child(picture)
	picture.size = PICTURE
	var whole := Control.new()
	whole.custom_minimum_size = PICTURE
	whole.add_child(mask)
	mask.size = PICTURE
	var rim := Panel.new()
	look = StyleBoxFlat.new()
	look.draw_center = false
	look.border_color = Color(P.TEAL_LIGHT, 0.35)
	look.set_border_width_all(1)
	look.set_corner_radius_all(12)
	rim.add_theme_stylebox_override("panel", look)
	rim.mouse_filter = MOUSE_FILTER_IGNORE
	whole.add_child(rim)
	rim.size = PICTURE
	return whole


func _word(text: String, px: int, ink: Color, weight: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", P.font(weight))
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", ink)
	return label
