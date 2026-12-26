extends CanvasLayer
## Read-only turntable for a detached copy of the collected item. The host owns
## game pause, cursor mode and rewards. Only the inspection copy is animated.
signal dismissed

const Metal := preload("res://ui/ui_theme.gd")
const Keys := preload("res://game/controls.gd")
const SIZE := Vector2(900, 504)
const CENTER := Vector2(226, 244)
const IMPACT := 0.24
const PALETTE := [Metal.TEAL_LIGHT, Metal.IVORY, Metal.AMBER, Metal.CORAL]

var pivot := Node3D.new()
var panel := Panel.new()
var button := Button.new()
var cap: PanelContainer
var key: Label
var turn_hint: Label
var body: Label
var _detail := ""
var halo := Control.new()
var sparks := Control.new()
var clock := 0.0
var yaw := 0.0
var pitch := 0.0
var dragging := false
var clicked := false
var opened := false
var adjusted := false
var reduced_motion := false

func present(model: Node3D, title: String, benefit: String, detail: String) -> void:
	layer = 80
	var shade := ColorRect.new()
	shade.color = Color("091216ce")
	shade.theme = Metal.build()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(panel)
	panel.theme_type_variation = &"Dialog"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.size = SIZE
	panel.position = (shade.size - SIZE) * 0.5
	panel.pivot_offset = SIZE * 0.5
	panel.add_child(halo)
	halo.size = SIZE
	halo.draw.connect(_draw_dial)
	_stage(model)
	panel.add_child(sparks)
	sparks.size = SIZE
	sparks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sparks.draw.connect(_draw_burst)
	turn_hint = _label("", "Muted", 36, 436, 380, 26)
	turn_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label("LOST  &  FOUND", "Eyebrow", 458, 72, 388, 26)
	var heading := _label(title, "Display", 456, 100, 396, 86)
	heading.add_theme_font_size_override("font_size", 36 if title.length() > 16 else 43)
	var gain := _label(benefit, "Heading", 458, 205, 386, 64)
	gain.add_theme_font_size_override("font_size", 25)
	gain.add_theme_color_override("font_color", Metal.AMBER)
	_detail = detail
	body = _label("", "BodyDark", 458, 275, 386, 105)
	button.text = "Continue"
	panel.add_child(button)
	button.position = Vector2(458, 398)
	button.size = Vector2(380, 53)
	# The key that closes the card, on the button itself.
	cap = PanelContainer.new()
	key = Label.new()
	cap.theme_type_variation = &"KeyCap"
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key.theme_type_variation = &"HudKey"
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.add_child(key)
	button.add_child(cap)
	add_to_group(Keys.PROMPTS)
	controls_changed()
	button.pressed.connect(dismiss)
	button.grab_focus()
	opened = true
	set_process(not reduced_motion)
	_animate()

## Draws the exhibit once while a loading card covers the screen, so the first
## real find does not stop the picture.
func warm(model: Node3D) -> void:
	add_child(panel)
	panel.position = Vector2(-4000, 0)
	for part: Control in [halo, sparks, button]:
		panel.add_child(part)
	_stage(model)
	pivot.rotation = Vector3(pitch, yaw, 0)
	for view: SubViewport in panel.find_children("*", "SubViewport", false, false):
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await get_tree().create_timer(0.1).timeout
	queue_free()


## The player took up the controller or moved a key.
func controls_changed() -> void:
	key.text = Keys.label(KEY_E)
	cap.size = Vector2(maxf(30, 18 + key.text.length() * 12), 28)
	cap.position = Vector2(button.size.x - cap.size.x - 34, (button.size.y - cap.size.y) * 0.5)
	turn_hint.text = "D-pad to rotate" if Keys.pad_active else "Drag to rotate   ·   Arrow keys"
	body.text = Keys.say(_detail)

func _label(text: String, style: String, x: int, y: int, w: int, h: int) -> Label:
	var line := Label.new()
	panel.add_child(line)
	line.theme_type_variation = style
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.position = Vector2(x, y)
	line.size = Vector2(w, h)
	line.text = text
	return line

func _stage(model: Node3D) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(832, 832)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	panel.add_child(view)
	var face := TextureRect.new()
	panel.add_child(face)
	face.texture = view.get_texture()
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.size = Vector2(398, 398)
	face.position = CENTER - face.size * 0.5
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.55
	camera.position.z = 4.0
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f5f0ed")
	env.ambient_light_energy = 0.55
	camera.environment = env
	view.add_child(camera)
	_light(view, Vector3(-3, 4, 4), Color("ffefda"), 1.25)
	_light(view, Vector3(4, 1, 3), Color("c4eaff"), 0.64)
	_light(view, Vector3(1, 2, -4), Color("89fff2"), 1.8)
	view.add_child(pivot)
	var holder := Node3D.new()
	pivot.add_child(holder)
	model.transform = Transform3D.IDENTITY
	model.visible = true
	holder.add_child(model)
	var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.append(model)
	var bounds := AABB()
	for node in meshes:
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var box := mesh.global_transform * mesh.get_aabb()
		bounds = bounds.merge(box) if bounds.has_surface() else box
	model.position = -bounds.get_center()
	holder.scale = Vector3.ONE * (1.78 / maxf(bounds.size.length(), 0.001))
	# The remote lies controls-up, the skate points down -Z, the key hangs upright.
	if bounds.size.y < bounds.size.z * 0.72:
		holder.rotation.x = 1.14
		yaw = -0.32
	elif bounds.size.z > bounds.size.y * 0.45:
		yaw = 2.12
		pitch = 0.22
	else:
		yaw = -0.32
		holder.rotation.z = -0.42

func _light(view: SubViewport, from: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	view.add_child(light)
	light.look_at_from_position(from, Vector3.ZERO)

func _process(delta: float) -> void:
	if opened:
		clock += delta
		_animate()

func _animate() -> void:
	if reduced_motion:
		# Keep the exhibit at full size and permit deliberate rotation.
		# The dial, entrance spin, bounce and spark burst stay still.
		sparks.hide()
		pivot.rotation = Vector3(pitch, yaw, 0)
		return
	var rise := clampf(clock / IMPACT, 0.0, 1.0)
	var fall := 1.0 - rise
	var after := maxf(0.0, clock - IMPACT)
	panel.modulate.a = minf(1.0, rise * 2.7)
	panel.scale = Vector2.ONE * (1.0 - 0.09 * fall * fall)
	var bounce := sin(after * 21.0) * exp(-8.5 * after)
	pivot.scale = Vector3.ONE * (1.0 - 0.84 * fall * fall + 0.12 * bounce)
	pivot.position.y = 1.2 * fall * fall + 0.23 * bounce + 0.025 * sin(after * 2.0)
	var sway := 0.0 if adjusted else sin(after * 1.05) * 0.21
	pivot.rotation = Vector3(pitch, yaw - 3.9 * fall * fall + sway, -0.35 * fall)
	halo.queue_redraw()
	if sparks.visible:
		sparks.queue_redraw()
		sparks.visible = after < 1.15

func _draw_dial() -> void:
	for i in 32:
		halo.draw_circle(CENTER, 183.0 - i * 4.0, Color(Metal.TEAL, 0.026))
	for i in 48:
		var ray := Vector2.RIGHT.rotated(i * TAU / 48)
		var major := i % 6 == 0
		halo.draw_line(CENTER + ray * (164 if major else 169), CENTER + ray * 174,
			Color(Metal.TEAL_LIGHT, 0.85 if major else 0.34), 2.0 if major else 1.0, true)
	for i in 4:
		var angle := i * PI / 2 + clock * 0.14
		halo.draw_arc(CENTER, 180, angle, angle + 1.36, 48, Color(Metal.TEAL_LIGHT, 0.54), 1.4, true)
	halo.draw_line(Vector2(458, 193), Vector2(836, 193), Color(Metal.STEEL, 0.3))
	halo.draw_line(Vector2(458, 193), Vector2(522, 193), Metal.AMBER, 2.0)

func _draw_burst() -> void:
	var t := clock - IMPACT
	if t < 0.0:
		return
	var fading := clampf(1.0 - t * 2.7, 0.0, 1.0)
	sparks.draw_arc(CENTER, 182 - 100 * fading * fading, 0, TAU, 96, Color(Metal.IVORY, fading), 1 + 5 * fading, true)
	for i in 54:
		var life := 0.61 + 0.5 * fmod(i * 0.61803, 1.0)
		var phase := minf(1.0, t / life)
		var dir := Vector2.RIGHT.rotated(i * 2.39996)
		var reach := 137 + 48 * fmod(i * 0.732, 1.0)
		var pos := CENTER + dir * (26 + reach * (1 - pow(1.0 - phase, 3))) + Vector2.DOWN * (64 * phase * phase)
		var tint := Color(PALETTE[i % 4], minf(1.0, 2.2 * (1.0 - phase)))
		# The line of advice under the dial stays free. The clam's card has none.
		if turn_hint:
			tint.a *= 1.0 - smoothstep(turn_hint.position.y - 34.0, turn_hint.position.y - 10.0, pos.y)
		var half := dir.rotated(phase * 8) * (2.5 + absf(cos(phase * 9 + i)) * 5)
		sparks.draw_line(pos - half, pos + half, tint, 3, true)

func face_front() -> void:
	yaw = -0.28
	pitch = 0.13
	_animate()

func rotate_model(yaw_delta: float, pitch_delta: float) -> void:
	adjusted = true
	yaw = wrapf(yaw + yaw_delta, -PI, PI)
	pitch = clampf(pitch + pitch_delta, -PI / 2, PI / 2)
	_animate()

func _input(event: InputEvent) -> void:
	if not opened:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var on_button := button.get_global_rect().has_point(event.position)
		if event.pressed:
			clicked = on_button
			dragging = not clicked
			button.set_pressed_no_signal(clicked)
		else:
			dragging = false
			button.set_pressed_no_signal(false)
			if clicked and on_button:
				dismiss()
			clicked = false
	elif event is InputEventMouseMotion and dragging:
		rotate_model(event.relative.x * 0.012, event.relative.y * 0.012)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_LEFT: rotate_model(-0.17, 0)
			KEY_RIGHT: rotate_model(0.17, 0)
			KEY_UP: rotate_model(0, -0.15)
			KEY_DOWN: rotate_model(0, 0.15)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE, KEY_E:
				if not event.echo:
					dismiss()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		dismiss()

func dismiss() -> void:
	if opened:
		opened = false
		hide()
		dismissed.emit()
		queue_free()
