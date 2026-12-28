extends Control
## East Port Mail at Ocean Terminal, built like the machine it stands on: the
## mail ship behind the porthole, one bar to 500,000 and one button. It loads
## all the freight in the bag. Only the host commits the donation; it then
## calls loaded(), which shows the paper arrive and asks to go on playing.
signal action(id: String, value: Variant)

const Journey = preload("res://game/campaign/journey.gd")
const Controls = preload("res://game/controls.gd")
const Ship = Journey.Ship
const P = preload("res://ui/ui_theme.gd")
const Bar = preload("res://ui/confetti_bar.gd")
const Glyph = preload("res://ui/glyph.gd")
const Glow = preload("res://ui/afterglow.gd")
const CloseButton = preload("res://ui/close_button.gd")
const FRAME := Vector2(600, 640)
const STRIP := Rect2(0, 20, 600, 136)
const SIGN := Rect2(70, 100, 460, 48)
const PORT := Vector2(300, 298)
const GLASS := 104.0
const TRACK := Rect2(122, 478, 330, 24)
const FILL_SECONDS := 1.1
# The paints of the port-dispatch model.
const NAVY := Color("12293a")
const TEAL := Color("14637f")
const TEAL_UP := Color("1b7d9c")
const COPPER := Color("bd7a3e")
const COPPER_UP := Color("e0a561")
const ORANGE := Color("fb6d3d")
const CREAM := Color("fff2d6")
const CYAN := Color("7df3ff")
## The picture of the ship is round.
const ROUND := "shader_type canvas_item;\nvoid fragment(){float d=length(UV-0.5);COLOR=texture(TEXTURE,UV);COLOR.a=1.0-smoothstep(0.494,0.5,d);}"

var _journey: Journey
var _shell := Control.new()
var _figure := Label.new()
var _donate := Button.new()
var _back := CloseButton.new()
var _pending := false
var _limit := 0
var _count := 0
var _loaded := 0
# What the bar shows; it runs up to _loaded after a donation.
var _shown := 0.0
var _from := 0.0
var _clock := -1.0
var _ship: Ship
var _view: SubViewport


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = P.build()
	_shell.name = "PortShell"
	add_child(_shell)
	_shell.size = FRAME
	_shell.position = (size - FRAME) * 0.5
	_shell.set_anchors_preset(Control.PRESET_CENTER)
	_shell.draw.connect(_draw_machine)
	_stage()
	var front := Control.new()
	front.name = "Front"
	front.size = FRAME
	front.mouse_filter = MOUSE_FILTER_IGNORE
	front.draw.connect(_draw_front.bind(front))
	_shell.add_child(front)
	var sign := Label.new()
	sign.name = "Heading"
	sign.text = "East Port Mail"
	sign.add_theme_font_override("font", P.party())
	sign.add_theme_font_size_override("font_size", 35)
	sign.add_theme_color_override("font_color", CREAM)
	sign.add_theme_color_override("font_shadow_color", Color("06131c"))
	_label(sign, SIGN)
	_figure.name = "Figure"
	_figure.theme_type_variation = "HudValue"
	_figure.add_theme_font_size_override("font_size", 23)
	_figure.add_theme_color_override("font_color", CREAM)
	_label(_figure, Rect2(100, 440, 400, 32))
	_donate.name = "DonateCargo"
	_shell.add_child(_donate)
	_donate.position = Vector2(140, 520)
	_donate.size = Vector2(320, 52)
	_donate.add_theme_font_size_override("font_size", 20)
	for state: Array in [["normal", ORANGE], ["hover", Color("ff8a5c")], ["pressed", Color("df5628")], ["hover_pressed", Color("df5628")], ["disabled", Color("274b5b")]]:
		var box := _box(state[1], COPPER_UP if state[0] != "disabled" else COPPER, 2, 12)
		_donate.add_theme_stylebox_override(state[0], box)
	_donate.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, CREAM, 3, 12))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		_donate.add_theme_color_override(state, Color("2a0f05"))
	_donate.add_theme_color_override("font_disabled_color", Color("a9c6cf"))
	_donate.pressed.connect(_submit)
	_back.name = "PortBack"
	_shell.add_child(_back)
	_back.position = Vector2(FRAME.x - 62, 26)
	_back.pressed.connect(back)
	set_process(false)


func _label(label: Label, box: Rect2) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	_shell.add_child(label)
	label.position = box.position
	label.size = box.size


## The real mail ship on its own small sea.
func _stage() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_view = SubViewport.new()
	_view.size = Vector2i(440, 440)
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_ship = Ship.new()
	_view.add_child(_ship)
	_ship.setup(true)
	(_ship.get_node("Mooring") as Node3D).hide()
	var sea := MeshInstance3D.new()
	var water := PlaneMesh.new()
	water.size = Vector2(120, 120)
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color("1f8fae")
	ink.roughness = 0.35
	water.material = ink
	sea.mesh = water
	sea.position = Vector3(Ship.BERTH.x, Ship.BERTH.y, Ship.BERTH.z)
	_view.add_child(sea)
	var camera := Camera3D.new()
	camera.fov = 38
	var world := Environment.new()
	world.background_mode = Environment.BG_COLOR
	world.background_color = Color("ffc98a")
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color = Color("fff0dc")
	world.ambient_light_energy = 0.75
	world.fog_enabled = true
	world.fog_light_color = Color("ffc98a")
	world.fog_density = 0.02
	camera.environment = world
	_view.add_child(camera)
	var way: Basis = _ship._course(0.0).basis
	camera.look_at_from_position(Ship.BERTH + way * Vector3(3.2, 2.7, 9.6), Ship.BERTH + Vector3(0, 1.45, 0))
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffe6bf")
	sun.light_energy = 1.1
	_view.add_child(sun)
	sun.look_at_from_position(way * Vector3(3, 5, 6), Vector3.ZERO)
	var face := TextureRect.new()
	face.name = "Porthole"
	face.texture = _view.get_texture()
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.mouse_filter = MOUSE_FILTER_IGNORE
	var mask := ShaderMaterial.new()
	mask.shader = Shader.new()
	mask.shader.code = ROUND
	face.material = mask
	_shell.add_child(face)
	face.position = PORT - Vector2(GLASS, GLASS)
	face.size = Vector2(GLASS, GLASS) * 2.0


func _available() -> int:
	return clampi(_journey.kit.freight(), 0, Ship.GOAL - _journey.donated)


func open_counter(journey: Journey) -> void:
	_journey = journey
	_pending = false
	_clock = -1.0
	_limit = _available()
	_count = journey.kit.count
	_loaded = journey.donated
	_shown = _loaded
	if _ship:
		_ship.restore(_loaded)
		_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	var full := _loaded == Ship.GOAL
	_donate.disabled = not _limit
	_donate.focus_mode = FOCUS_NONE if _donate.disabled else FOCUS_ALL
	_donate.text = "Donate " + P.count(_limit) if _limit else ("Ship sailed" if full else "Bag empty")
	_donate.accessibility_name = "Donate %s, for no money" % ("1 piece" if _limit == 1 else P.count(_limit) + " pieces") if _limit else _donate.text
	_write()
	show()
	set_process(true)
	var stops: Array[Control] = [_back]
	if not _donate.disabled:
		stops.push_front(_donate)
	for i in stops.size():
		var c := stops[i]
		var next := c.get_path_to(stops[(i + 1) % stops.size()])
		for side in ["focus_previous", "focus_next", "focus_neighbor_left", "focus_neighbor_right", "focus_neighbor_top", "focus_neighbor_bottom"]:
			c.set(side, next)
	Controls.focus(stops[0])


func _write() -> void:
	_figure.text = "%s / %s" % [P.count(int(_shown)), P.count(Ship.GOAL)]
	_figure.accessibility_name = _figure.text + " pieces loaded"
	_shell.queue_redraw()
	_shell.get_node("Front").queue_redraw()


func _process(delta: float) -> void:
	if not visible or not _journey:
		return
	if _ship:
		_ship.tick(minf(delta, 0.05))
	if _clock < 0.0:
		return
	_clock += delta
	_shown = lerpf(_from, _loaded, smoothstep(0.0, 0.8, _clock / FILL_SECONDS))
	_write()
	if _clock >= FILL_SECONDS + 0.5:
		_clock = -1.0
		action.emit("resume", null)


## The donation is saved: the parcels land and the bar runs up, then play goes on.
func loaded(accepted: int) -> void:
	_from = _shown
	_loaded = _journey.donated
	if _ship:
		_ship.donate(accepted)
		_ship._departure = -1.0
	_donate.disabled = true
	_donate.text = "Thank you!"
	_clock = 0.0


func _submit() -> void:
	if _pending or not is_visible_in_tree() or not _journey or _limit < 1:
		return
	# The bag or the ship changed since the page opened: never load a stale figure.
	if _journey.current != 4 or _count != _journey.kit.count or _loaded != _journey.donated or _limit != _available():
		return
	_pending = true
	action.emit("donate", _limit)


func back() -> void:
	if is_visible_in_tree() and (not _pending or _clock >= 0.0):
		_clock = -1.0
		action.emit("resume", null)


func close_counter() -> void:
	hide()
	set_process(false)
	if _view:
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_journey = null


# --- The machine --------------------------------------------------------------

static func _box(fill: Color, edge: Color, wide: int, r: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(wide)
	box.set_corner_radius_all(r)
	box.draw_center = fill.a > 0.0
	box.anti_aliasing_size = 0.6
	return box


func _slab(on: Control, box: Rect2, fill: Color, r := 8.0, edge := Color.TRANSPARENT, wide := 0) -> void:
	on.draw_style_box(_box(fill, edge, wide, int(r)), box)


func _draw_machine() -> void:
	var on := _shell
	Glow.glow(on, FRAME * 0.5, 470.0, Color("02090d", 0.75))
	# The foot.
	_slab(on, Rect2(24, 596, 552, 40), NAVY, 8)
	_slab(on, Rect2(24, 588, 552, 16), COPPER, 6)
	on.draw_line(Vector2(30, 590), Vector2(570, 590), COPPER_UP, 2.0, true)
	for x in [48.0, 552.0]:
		on.draw_circle(Vector2(x, 618), 5.0, COPPER, true, -1.0, true)
	# Two pneumatic posts; the paper in them stands as high as the load.
	var share := _shown / Ship.GOAL
	for x: float in [60.0, 540.0]:
		_slab(on, Rect2(x - 17, 150, 34, 440), ORANGE, 8)
		on.draw_rect(Rect2(x - 12, 154, 5, 432), Color(1, 1, 1, 0.18))
		_slab(on, Rect2(x - 21, 186, 42, 312), NAVY, 10)
		var tube := Rect2(x - 11, 198, 22, 288)
		_slab(on, tube, Color("08222f"), 8)
		var high := tube.size.y * share
		if high > 2.0:
			_slab(on, Rect2(tube.position.x, tube.end.y - high, 22, high), CYAN, 8)
			Glow.glow(on, Vector2(x, tube.end.y - high * 0.5), maxf(40.0, high * 0.6), Color(CYAN, 0.22))
		on.draw_rect(Rect2(x - 8, 204, 3, 276), Color(1, 1, 1, 0.28))
		for y in [186.0, 270.0, 394.0, 486.0]:
			_slab(on, Rect2(x - 24, y, 48, 12), COPPER, 4)
			on.draw_line(Vector2(x - 21, y + 2.5), Vector2(x + 21, y + 2.5), COPPER_UP, 1.4, true)
	# The body and its crown.
	_slab(on, Rect2(88, 130, 424, 462), TEAL, 14)
	_slab(on, Rect2(96, 134, 408, 60), Color(TEAL_UP, 0.5), 12)
	_slab(on, Rect2(96, 34, 408, 90), TEAL, 14)
	for bar: Array in [[50.0, 118.0, COPPER], [66.0, 146.0, CREAM], [82.0, 118.0, COPPER]]:
		for side: float in [-1.0, 1.0]:
			var a := Vector2(300 + side * 52, bar[0])
			var b := Vector2(300 + side * bar[1], bar[0])
			on.draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(side * 8, 8), a + Vector2(0, 8)]), bar[2])
	# The sun badge.
	var sun := Vector2(300, 56)
	on.draw_circle(sun, 46.0, NAVY, true, -1.0, true)
	on.draw_circle(sun, 41.0, ORANGE, true, -1.0, true)
	for i in 8:
		var way := Vector2.from_angle(i * TAU / 8.0 - PI * 0.5)
		var across := way.orthogonal()
		on.draw_colored_polygon(PackedVector2Array([sun + way * 37, sun + way * 22 + across * 5.5, sun + way * 22 - across * 5.5]), CREAM)
	on.draw_circle(sun, 21.0, COPPER_UP, true, -1.0, true)
	on.draw_circle(sun, 16.0, NAVY, true, -1.0, true)
	# The sign.
	_slab(on, Rect2(48, 92, 504, 64), COPPER, 10)
	on.draw_line(Vector2(56, 94.5), Vector2(544, 94.5), COPPER_UP, 2.0, true)
	_slab(on, Rect2(56, 100, 488, 48), NAVY, 7)
	for x in [68.0, 532.0]:
		on.draw_circle(Vector2(x, 124), 4.5, COPPER_UP, true, -1.0, true)
	# Louvres beside the bar.
	for i in 3:
		for x: float in [102.0, 478.0]:
			_slab(on, Rect2(x, 536 + i * 14, 22, 7), NAVY, 3)
	# The mouth, behind the picture.
	on.draw_circle(PORT, GLASS + 32, ORANGE, true, -1.0, true)
	on.draw_circle(PORT, GLASS + 2, NAVY, true, -1.0, true)


func _draw_front(on: Control) -> void:
	# The copper ring lies over the edge of the picture.
	on.draw_arc(PORT, GLASS + 11, 0, TAU, 96, COPPER, 23.0, true)
	on.draw_arc(PORT, GLASS + 21, PI * 1.05, PI * 1.95, 64, COPPER_UP, 2.4, true)
	on.draw_arc(PORT, GLASS, 0, TAU, 96, NAVY, 5.0, true)
	on.draw_arc(PORT, GLASS - 5, 0, TAU, 96, Color(CYAN, 0.8), 2.0, true)
	on.draw_arc(PORT, GLASS - 16, PI * 1.08, PI * 1.42, 32, Color(1, 1, 1, 0.45), 5.0, true)
	for i in 12:
		var at := PORT + Vector2.from_angle(i * TAU / 12.0) * (GLASS + 11)
		on.draw_circle(at, 4.6, Color("7d4a20"), true, -1.0, true)
		on.draw_circle(at - Vector2(0.8, 1.0), 3.4, CREAM, true, -1.0, true)
	_slab(on, TRACK.grow(5.0), NAVY, 10, COPPER, 2)
	Bar.paint(on, TRACK, _shown / Ship.GOAL)
	# The trophy waits at the end of the bar.
	var won := _journey != null and _journey.ship_award
	Glyph.paint(on, "trophy", Rect2(TRACK.end.x + 15, TRACK.position.y - 3, 30, 30), P.GOLD if won else Color("0b3a4c"))
