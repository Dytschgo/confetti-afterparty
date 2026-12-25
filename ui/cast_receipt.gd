extends Control
## One reusable, non-interactive receipt. The caller supplies committed
## pickups and the change in whole dollars pending, not the sale balance.
const P = preload("res://ui/ui_theme.gd")
const LIFETIME := 1.2
var reduced := false
var age := LIFETIME
var number: Label
var caption: Label
var pending_delta := 0
var _halo: Label
var _group := Control.new()
var _beat := -1.0
var _camera: Camera3D
var _point := Vector3.ZERO

func _ready() -> void:
	name = "CastReceipt"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_group.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_group)
	_group.set_anchors_preset(PRESET_CENTER)
	_halo = _label(_group,"Edge","HudNumber",36,Color.TRANSPARENT)
	_halo.add_theme_color_override("font_outline_color",Color("4ffde337"))
	_halo.add_theme_constant_override("outline_size",10)
	number = _label(_group,"Pieces","HudNumber",36,Color("fff4df"))
	number.add_theme_color_override("font_outline_color",Color("122827f0"))
	number.add_theme_constant_override("outline_size",4)
	number.add_theme_color_override("font_shadow_color",Color("4ee8d38c"))
	number.add_theme_constant_override("shadow_outline_size",6)
	caption = _label(_group,"Caption","HudLabel",12,Color("77ffee"))
	caption.add_theme_color_override("font_outline_color",Color("081b20"))
	caption.add_theme_constant_override("outline_size",4)
	clear()
	visibility_changed.connect(_visibility)

func _label(parent: Control, id: String, variant: String, px: int, ink: Color) -> Label:
	var label := Label.new()
	label.name = id
	label.theme_type_variation = variant
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",ink)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func show_cast(count: int, pending_gain: int, skill_name := "Shockwave") -> void:
	if count <= 0 or get_tree().paused or not get_parent().is_visible_in_tree():
		return
	number.text = P.count(count)
	_halo.text = number.text
	caption.text = ("PIECE" if count==1 else "PIECES")+" · "+skill_name.to_upper()
	for label in [_halo,number,caption]:
		label.reset_size()
		label.position = (-label.size*0.5+Vector2(0,36 if label==caption else 0)).round()
	# The amber cue belongs to the one pending total. Cash is unchanged
	# until a sale, even if the burst also cleans the room.
	pending_delta = maxi(0,pending_gain)
	_beat = -1.0
	_camera = null
	queue_redraw()
	age = 0.0
	show()
	set_process(true)
	_process(0.0)

# Follow the world-space contact during the opening flash. Only the
# most recent receipt may celebrate, and it never credits a second pickup.
func mark_impact(camera: Camera3D, point: Vector3, seconds: float) -> void:
	if not visible:
		return
	_camera = camera
	_point = point
	_beat = seconds
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(_camera) or age >= 0.26 or _camera.is_position_behind(_point):
		return
	var at := get_global_transform_with_canvas().affine_inverse() * _camera.unproject_position(_point)
	var alpha := 1.0 - smoothstep(0.08, 0.26, age)
	var radius := 14.0 if reduced else 10.0 + 9.0 * smoothstep(0.0, 0.22, age)
	for i in 4:
		var axis := i * TAU / 4.0
		draw_arc(at, radius, axis-0.47, axis+0.47, 12, Color(0.03,0.08,0.14,alpha), 5.0, true)
		draw_arc(at, radius, axis-0.47, axis+0.47, 12, Color(1.0,0.92,0.53,alpha), 2.5, true)

func _process(delta: float) -> void:
	age += delta
	if _camera:
		queue_redraw()
		if age >= 0.26:
			_camera = null
	var end := maxf(LIFETIME, _beat + 0.64)
	if age >= end:
		clear()
		return
	_group.position = (size*0.5-Vector2(0,88 if reduced else 86+10*smoothstep(0.0,0.65,age))).round()
	var beat := 0.0
	if _beat > 0.0:
		beat = smoothstep(_beat-0.045, _beat, age) * (1.0-smoothstep(_beat, _beat+0.30, age))
	_group.scale = Vector2.ONE * (1.0 if reduced else 1.0 + 0.12 * beat)
	_group.modulate = Color.WHITE.lerp(Color(1.55,1.26,0.80), beat)
	modulate.a = 1.0-smoothstep(end-0.44,end,age)
	if _beat > 0.0 and age < _beat:
		modulate.a *= 1.0-0.40*smoothstep(0.28,0.70,age)*(1.0-beat)

func _visibility() -> void:
	if visible and not is_visible_in_tree():
		clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		clear()

func clear() -> void:
	_camera = null
	_beat = -1.0
	pending_delta = 0
	age = LIFETIME
	hide()
	set_process(false)
