extends VBoxContainer
## Settings, shared by the title, every pause menu, the Works and the boss.
## Three short pages under one row of tabs. Only user edits emit actions.
signal action(id: String, value: Variant)

const Kit = preload("res://ui/ui_theme.gd")
const Quiet = preload("res://ui/quiet_list.gd")
const Choice = preload("res://ui/choice.gd")
const Options = preload("res://game/options.gd")
const Controls = preload("res://game/controls.gd")
const DEFAULTS := Options.DEFAULTS
const WINDOW_NAMES := [["window", "Window"], ["borderless", "Borderless"], ["fullscreen", "Fullscreen"]]
const TEXT_NAMES := [[1.0, "Normal"], [1.15, "Large"], [1.3, "Largest"]]
const CAPTION_WIDE := 170.0
const HOW := "Choose an action, then press its new key or mouse button."
const READOUT_WIDE := 66.0

## The page last open. It stays open while the player moves between menus.
static var last_page := "Sound"
## A shortcut opens one page once and leaves the remembered one alone.
static var once := ""

var volume: HSlider
var page := ""
var _tabs: Dictionary[String, Button] = {}
var _pages: Dictionary[String, VBoxContainer] = {}
var _order: Dictionary[String, Array] = {}
var _fields: Dictionary[String, Control] = {}
var _readouts: Dictionary[String, Label] = {}
var _row: HBoxContainer
var _scroll: ScrollContainer
var _stack: MarginContainer
var _back: Button
var _keys: Dictionary[String, Button] = {}
var _pads: Dictionary[String, Label] = {}
var _asking := ""
var _word: Label


func _init(include_reduce_motion := true) -> void:
	name = "SettingsPanel"
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 16)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 5)
	add_child(_row)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	var view := MarginContainer.new()
	view.size_flags_vertical = SIZE_EXPAND_FILL
	view.add_child(_scroll)
	add_child(view)
	var edge := Edge.new()
	edge.list = _scroll
	view.add_child(edge)
	# Room for the focus ring, which draws outside its control.
	_stack = MarginContainer.new()
	_stack.size_flags_horizontal = SIZE_EXPAND_FILL
	for side in ["top", "bottom"]:
		_stack.add_theme_constant_override("margin_" + side, 6)
	_scroll.add_child(_stack)

	var sound := _page("Sound")
	volume = _slider(sound, "VolumeSlider", "Master volume", "volume", 0.0, 1.0)
	_slider(sound, "MusicSlider", "Music", "music_gain", 0.0, 1.0)
	_slider(sound, "EffectsSlider", "Effects", "effects_gain", 0.0, 1.0)
	_slider(sound, "VoiceSlider", "Voices", "voice_gain", 0.0, 1.0)
	_slider(sound, "NarratorSlider", "Narrator", "narrator_gain", 0.0, 2.0)
	_slider(sound, "CleanerSlider", "Cleaner", "cleaner_gain", 0.0, 2.0)
	_toggle(sound, "SubtitlesToggle", "Subtitles", "subtitles")

	var picture := _page("Picture")
	_choice(picture, "WindowChoice", "Display", "window", WINDOW_NAMES)
	_choice(picture, "TextChoice", "Text while playing", "text_size", TEXT_NAMES)
	_slider(picture, "ScaleSlider", "Picture scale", "render_scale", 0.5, 1.0)
	_slider(picture, "FovSlider", "Field of view", "fov", 65.0, 100.0, 1.0)
	_toggle(picture, "VSyncToggle", "VSync", "vsync")
	_choice(picture, "LimitChoice", "Frame limit", "max_fps", Options.FRAME_LIMITS.map(
			func(n: int) -> Array: return [n, "%d per second" % n if n else "None"]))
	_toggle(picture, "LowGraphicsToggle", "Low graphics", "low_graphics")
	if include_reduce_motion:
		_toggle(picture, "ReduceMotionToggle", "Reduce motion", "reduce_motion")

	var play := _page("Controls")
	_slider(play, "SensitivitySlider", "Mouse sensitivity", "sensitivity", 0.25, 2.0)
	_slider(play, "StickSlider", "Stick speed", "stick_speed", 0.25, 2.0)
	_toggle(play, "InvertToggle", "Invert up and down", "invert_y")
	_key_list(play)
	_word = _label(self, "", "MutedDark")
	_word.name = "KeyWord"
	_word.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_word.custom_minimum_size = Vector2(400, 46)
	_word.text = HOW
	add_to_group(Controls.PROMPTS)
	_show_keys()
	var kept := last_page
	open(once if _pages.has(once) else kept if _pages.has(kept) else "Sound")
	if _pages.has(once):
		last_page = kept
	once = ""


## Every action with the key it has now, and the controller button beside it.
func _key_list(grid: GridContainer) -> void:
	for group: Array in Controls.GROUPS:
		var head := _label(grid, group[1], "Card")
		head.add_theme_color_override("font_color", Kit.TEAL_LIGHT)
		head.add_theme_font_size_override("font_size", 18)
		_label(grid, "", "Setting")
		var pad := _label(grid, "Controller", "MutedDark")
		pad.add_theme_font_size_override("font_size", 13)
		pad.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pad.size_flags_vertical = SIZE_SHRINK_END
		for id: String in Controls.ACTIONS:
			if Controls.ACTIONS[id][2] != group[0]:
				continue
			_label(grid, Controls.ACTIONS[id][0], "Setting")
			var key := Button.new()
			key.name = "Key" + id.to_pascal_case()
			key.add_theme_stylebox_override("normal", Quiet.chip_box(Kit.GRAPHITE_DEEP, Kit.STEEL))
			key.add_theme_stylebox_override("hover", Quiet.chip_box(Color("243d3f"), Kit.TEAL_LIGHT))
			for state in ["pressed", "hover_pressed"]:
				key.add_theme_stylebox_override(state, Quiet.chip_box(Kit.TEAL, Kit.IVORY))
			var ring := Quiet.chip_box(Color.TRANSPARENT, Kit.TEAL_LIGHT, 2)
			ring.draw_center = false
			key.add_theme_stylebox_override("focus", ring)
			for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
				key.add_theme_color_override(state, Kit.IVORY)
			key.custom_minimum_size = Vector2(0, 32)
			key.size_flags_horizontal = SIZE_EXPAND_FILL
			key.add_theme_font_size_override("font_size", 16)
			key.pressed.connect(_ask.bind(id))
			grid.add_child(key)
			_keys[id] = key
			_order["Controls"].append(key)
			var button := _label(grid, "", "MutedDark")
			button.add_theme_font_size_override("font_size", 14)
			button.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_pads[id] = button
	var reset := Quiet.row("ResetKeys", "Reset all keys")
	reset.pressed.connect(func() -> void:
		_word.text = "All keys are back to normal."
		action.emit("keys", {})
		_show_keys())
	(grid.get_parent() as Control).add_child(reset)
	_order["Controls"].append(reset)


func _show_keys() -> void:
	for id in _keys:
		var code := Controls.bound(id)
		_keys[id].text = "Press a key" if id == _asking else Controls.key_name(code)
		var where: String = Controls.ACTIONS[id][2]
		_pads[id].text = Controls.pad_name(Controls.ACTIONS[id][1], "rooms" if where == "all" else where)
		_keys[id].accessibility_name = "%s, %s" % [Controls.ACTIONS[id][0], _keys[id].text]
	if _pads.has("roll"):
		_pads.roll.text = Controls.pad_name(KEY_SHIFT, "fight")


func controls_changed() -> void:
	_show_keys()


func _ask(id: String) -> void:
	_asking = id
	_word.text = "Press the new key for “%s”. Esc keeps the old one." % Controls.ACTIONS[id][0]
	_show_keys()
	Controls.capture(_answer.bind(id))


func _answer(code: int, id: String) -> void:
	_asking = ""
	_word.text = HOW
	if code != KEY_NONE and code != Controls.bound(id):
		var moved: Array[String] = []
		var keys := Controls.moved_to(id, code, moved)
		var old := {}
		for other in moved:
			old[other] = Controls.key_name(Controls.bound(other))
		action.emit("keys", keys)
		if not moved.is_empty():
			var other: String = moved[0]
			_word.text = "%s was “%s”. That is now %s." % [old[other], Controls.ACTIONS[other][0], Controls.key_name(Controls.bound(other))]
	if is_inside_tree():
		_show_keys()


func _exit_tree() -> void:
	if not _asking.is_empty():
		Controls.capture(Callable())


func _page(title: String) -> GridContainer:
	var tab := Button.new()
	tab.name = title + "Tab"
	tab.text = title
	tab.theme_type_variation = "QuietRow"
	tab.size_flags_horizontal = SIZE_EXPAND_FILL
	tab.custom_minimum_size.y = 40
	tab.add_theme_font_size_override("font_size", 18)
	tab.pressed.connect(open.bind(title))
	_row.add_child(tab)
	_tabs[title] = tab
	var column := VBoxContainer.new()
	column.name = title + "Page"
	column.add_theme_constant_override("separation", 14)
	_stack.add_child(column)
	_pages[title] = column
	_order[title] = []
	var grid := GridContainer.new()
	grid.name = title
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 16)
	column.add_child(grid)
	return grid


func open(title: String) -> void:
	page = title
	last_page = title
	for id in _pages:
		_pages[id].visible = id == title
		var on: bool = id == title
		for state in ["normal", "hover"]:
			var box := Quiet.row_box(false, on or state == "hover")
			box.content_margin_left = 8
			box.content_margin_right = 8
			if on:
				box.border_color = Kit.TEAL_LIGHT
				box.border_width_bottom = 3
			_tabs[id].add_theme_stylebox_override(state, box)
		var lit := Quiet.row_box(true)
		lit.border_width_left = 0
		lit.border_width_bottom = 3
		lit.content_margin_left = 8
		lit.content_margin_right = 8
		_tabs[id].add_theme_stylebox_override("focus", lit)
	_scroll.scroll_vertical = 0
	# Only the key list is long enough for a scroll bar. Keep its words clear of it.
	_stack.add_theme_constant_override("margin_right", 16 if title == "Controls" else 0)
	if _word:
		_word.visible = title == "Controls"
	_link()


## Rows fade out where the list goes on, so a half row never looks cut off.
class Edge extends Control:
	const DEEP := 34.0
	const BACK := Color("222528")
	var list: ScrollContainer

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _ready() -> void:
		var bar := list.get_v_scroll_bar()
		bar.value_changed.connect(func(_v: float) -> void: queue_redraw())
		bar.changed.connect(queue_redraw)
		get_viewport().gui_focus_changed.connect(_clear_of_edge)

	## The row in use never sits in the fade.
	func _clear_of_edge(at: Control) -> void:
		if not list.is_ancestor_of(at):
			return
		await get_tree().process_frame
		if not is_instance_valid(at) or not is_inside_tree() or not list.is_ancestor_of(at):
			return
		var top := at.global_position.y - list.global_position.y
		if top < DEEP:
			list.scroll_vertical -= ceili(DEEP - top)
		elif top + at.size.y > list.size.y - DEEP:
			list.scroll_vertical += ceili(top + at.size.y - list.size.y + DEEP)

	func _draw() -> void:
		var bar := list.get_v_scroll_bar()
		if not bar.visible:
			return
		var wide := size.x - 14.0
		var above := minf(DEEP, bar.value)
		var below := minf(DEEP, bar.max_value - bar.page - bar.value)
		if above > 0.5:
			_fade(wide, 0.0, above)
		if below > 0.5:
			_fade(wide, size.y, size.y - below)

	func _fade(wide: float, edge: float, inner: float) -> void:
		var none := Color(BACK, 0.0)
		draw_polygon(PackedVector2Array([Vector2(0, edge), Vector2(wide, edge), Vector2(wide, inner), Vector2(0, inner)]),
				PackedColorArray([BACK, BACK, none, none]))


func _label(parent: Control, caption: String, style: String) -> Label:
	var label := Label.new()
	label.text = caption
	label.theme_type_variation = style
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _field(grid: GridContainer, control: Control, id: String, caption: String, key: String) -> void:
	_label(grid, caption, "Setting").custom_minimum_size.x = CAPTION_WIDE
	control.name = id
	control.accessibility_name = caption
	control.focus_mode = FOCUS_ALL
	grid.add_child(control)
	_fields[key] = control
	_order[str(grid.name)].append(control)
	var readout := _label(grid, "", "CardCost")
	readout.custom_minimum_size.x = READOUT_WIDE
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_readouts[key] = readout


func _slider(grid: GridContainer, id: String, caption: String, key: String, lo: float, hi: float, step := 0.05) -> HSlider:
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(165, 32)
	# The engine draws no focus on a slider. Keyboard and controller need it.
	var ring := Kit.focus_box(Kit.TEAL_LIGHT, 8)
	ring.set_expand_margin_all(2)
	slider.draw.connect(func() -> void:
		if slider.has_focus():
			slider.draw_style_box(ring, Rect2(Vector2.ZERO, slider.size)))
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	_field(grid, slider, id, caption, key)
	if key in ["narrator_gain", "cleaner_gain"]:
		var mark := _label(slider, "100%", "MutedDark")
		mark.name = "UnityMark"
		mark.add_theme_font_size_override("font_size", 12)
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
		mark.offset_top = -1
		mark.offset_bottom = 17
		mark.add_theme_color_override("font_color", Kit.STEEL_LIGHT)
	slider.value_changed.connect(_changed.bind(key))
	if SAMPLES.has(key):
		slider.value_changed.connect(_let_hear.bind(key))
	return slider


## What a sound slider lets the player hear: file, bus, seconds in, how long.
const SAMPLES := {
	"volume": ["foley/cash_commit.wav", &"UI", 0.0, 2.0],
	"music_gain": ["room_music/dance.ogg", &"Music", 16.0, 3.0],
	"effects_gain": ["foley/vac_loaded.wav", &"World", 0.0, 1.4],
	"voice_gain": ["night_shift/bark_foil.mp3", &"Voice", 0.0, 6.0],
	"narrator_gain": ["narrator/hand_pickup.mp3", &"Voice", 0.0, 6.0],
	"cleaner_gain": ["night_shift/bark_foil.mp3", &"Voice", 0.0, 6.0],
}
const SAMPLE_LEVEL := 0.5
var _sample: AudioStreamPlayer
var _sample_end: Tween
var _sample_wait: Tween

## A short sample at the new level, once the slider rests.
func _let_hear(value: float, key: String) -> void:
	if _sample_wait:
		_sample_wait.kill()
	if DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy" or not is_inside_tree():
		return
	_sample_wait = create_tween()
	_sample_wait.tween_interval(0.18)
	_sample_wait.tween_callback(_play_sample.bind(value, key))

## On the title screen the room's own music already answers the slider.
func _music_plays() -> bool:
	for player: AudioStreamPlayer in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		if player != _sample and player.bus == &"Music" and player.playing and not player.stream_paused \
				and player.can_process() and player.volume_db > -40.0:
			return true
	return false

func _play_sample(value: float, key: String) -> void:
	var what: Array = SAMPLES[key]
	if key == "music_gain" and _music_plays():
		return
	if _sample == null:
		_sample = AudioStreamPlayer.new()
		_sample.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_sample)
	if _sample_end:
		_sample_end.kill()
	_sample.stop()
	_sample.stream = load("res://assets/audio/" + what[0])
	_sample.bus = what[1]
	# The buses carry the group sliders. The other three live in the sources.
	var level: float = volume.value * SAMPLE_LEVEL * (value if key in ["narrator_gain", "cleaner_gain"] else 1.0)
	_sample.volume_db = linear_to_db(maxf(0.0001, level))
	_sample.play(what[2])
	_sample_end = create_tween()
	_sample_end.tween_interval(what[3])
	_sample_end.tween_property(_sample, "volume_db", -60.0, 0.35)
	_sample_end.tween_callback(_sample.stop)


func _toggle(grid: GridContainer, id: String, caption: String, key: String) -> void:
	var toggle := CheckButton.new()
	toggle.size_flags_horizontal = SIZE_EXPAND | SIZE_SHRINK_BEGIN
	_field(grid, toggle, id, caption, key)
	toggle.toggled.connect(_changed.bind(key))


func _choice(grid: GridContainer, id: String, caption: String, key: String, values: Array) -> void:
	var choice := Choice.new(values)
	_field(grid, choice, id, caption, key)
	choice.chosen.connect(_changed.bind(key))


func _display(key: String, value: Variant) -> String:
	if value is bool:
		return "On" if value else "Off"
	match key:
		"window", "max_fps", "text_size":
			return "" # The choice shows its own words.
		"fov":
			return "%d°" % roundi(value)
		"sensitivity", "stick_speed":
			return "%.2f×" % value
	return "%d%%" % roundi(float(value) * 100)


func _changed(value: Variant, key: String) -> void:
	if is_inside_tree():
		_readouts[key].text = _display(key, value)
		action.emit(key, value)


func update_settings(settings: Dictionary) -> void:
	for key: String in _fields:
		var control: Control = _fields[key]
		var value: Variant = Options.read(settings, key)
		if control is HSlider:
			(control as HSlider).set_value_no_signal(float(value))
		elif control is Choice:
			(control as Choice).select(value)
		else:
			(control as CheckButton).set_pressed_no_signal(bool(value))
		_readouts[key].text = _display(key, value)


func link_back(back: Button) -> void:
	_back = back
	_link()


## Where a menu starts: the first control of the open page.
func first() -> Control:
	return _order[page][0]


## Up and Down go through the tab, the open page and Back. Left and Right move
## between tabs, and nowhere else: a slider uses them itself.
func _link() -> void:
	var names := _tabs.keys()
	for i in names.size():
		var tab := _tabs[names[i]]
		tab.focus_neighbor_left = tab.get_path_to(_tabs[names[i - 1]])
		tab.focus_neighbor_right = tab.get_path_to(_tabs[names[(i + 1) % names.size()]])
	var order: Array = [_tabs[page]]
	order.append_array(_order[page])
	if _back:
		order.append(_back)
	for i in order.size():
		var control: Control = order[i]
		control.focus_neighbor_top = control.get_path_to(order[i - 1])
		control.focus_neighbor_bottom = control.get_path_to(order[(i + 1) % order.size()])
		control.focus_previous = control.focus_neighbor_top
		control.focus_next = control.focus_neighbor_bottom
	for id in _tabs:
		if id != page:
			_tabs[id].focus_neighbor_top = _tabs[id].get_path_to(_back) if _back else NodePath()
			_tabs[id].focus_neighbor_bottom = _tabs[id].get_path_to(_order[page][0])


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed():
		return
	var way: int = {KEY_PAGEUP: -1, KEY_PAGEDOWN: 1}.get(event.keycode, 0)
	if way:
		var names := _tabs.keys()
		open(names[posmod(names.find(page) + way, names.size())])
		first().grab_focus()
		get_viewport().set_input_as_handled()
