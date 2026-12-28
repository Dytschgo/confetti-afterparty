extends SceneTree
## Exercise the real title, settings and HUD. Some game icon loaders skip all
## pictures in headless mode, so also decode the shipped resources directly.
const Fixture = preload("res://verify/focused/fixture.gd")
const Interface = preload("res://ui/interface.gd")
const Glow = preload("res://ui/afterglow.gd")
const Facts = preload("res://ui/skill_facts.gd")
const A = Interface.A
const P = Interface.P

var t := Fixture.new("ui-art")
var pictures := {}


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _click(control: Control) -> void:
	var at := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		root.push_input(event, true)


func _picture(file: String, shown: Texture2D) -> void:
	pictures[file] = true
	var texture := load(A.DIR + file) as Texture2D
	if t.check(texture != null and texture == shown, "uses the imported " + file):
		var image := texture.get_image()
		t.check(image != null and image.get_used_rect().has_area(), "visible pixels in " + file)


func _font(file: String, shown: Font) -> void:
	var face := load("res://ui/fonts/" + file) as FontFile
	t.check(face != null and shown == face and face.has_char("A".unicode_at(0)), "usable typeface " + file)


func _run() -> void:
	var ui := Interface.new()
	root.add_child(ui)
	var actions := {}
	ui.action.connect(func(id: String, value: Variant): actions[id] = value)
	var state := {"mode":"title", "volume":0.5, "subtitles":true, "reduce_motion":true}
	ui.render(state)
	await process_frame
	await process_frame
	var start := ui.get_button("StartButton")
	t.check(ui.get_node("Root/Backdrop").is_visible_in_tree() and ResourceLoader.has_cached(A.DIR + "title_party.jpg"),
			"the title draws the party backdrop")
	_picture("title_party.jpg", A.tex("title_party"))
	var normal := start.get_theme_stylebox("normal") as A.Glass
	var focus := start.get_theme_stylebox("focus") as A.Glass
	t.check(start.has_focus() and normal != null and focus != null and normal.bar.a == 0 and focus.bar.a > 0,
			"the selected glass row has a visible focus bar")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	t.check(actions.has("settings"), "keyboard opens Settings past the unavailable Continue row")
	state.mode = "settings"
	ui.render(state)
	await process_frame
	await process_frame
	var slider := ui.find_child("VolumeSlider", true, false) as HSlider
	var toggle := ui.get_button("SubtitlesToggle") as CheckButton
	t.check(slider.has_focus() and slider.get_theme_stylebox("slider") is A.Glass
			and slider.get_theme_stylebox("grabber_area") is A.Glass, "volume has a glass track and fill")
	_key(KEY_RIGHT)
	t.check(is_equal_approx(actions.get("volume", -1.0), 0.55), "the focused slider changes volume")
	t.check(toggle.button_pressed, "subtitles start enabled")
	_click(toggle)
	t.check(actions.get("subtitles") == false and not toggle.button_pressed, "clicking the switch turns subtitles off")
	for part: Array in [[slider, "grabber", "slider_thumb.png"], [toggle, "checked", "toggle_on.png"],
			[toggle, "unchecked", "toggle_off.png"]]:
		var icon := part[0].get_theme_icon(part[1]) as A.HalfTexture
		if t.check(icon != null and icon.get_size() == icon.source.get_size() * 0.5, "control icon " + part[1]):
			_picture(part[2], icon.source)

	ui.render({"mode":"play", "bag":5, "capacity":10, "total":100, "cleaned":20, "gate_target":75})
	await process_frame
	var hud := ui.hud
	t.check(hud.bag_meter.is_visible_in_tree() and hud.bag_meter.target == 0.5
			and hud.progress_meter.marker == 0.75 and hud.progress_meter.stretch is A.Glass,
			"the HUD shows the bag fill and the gate on the glass progress meter")
	_picture("bag_fill.png", hud.bag_meter.reveal)
	_picture("progress_tick.png", hud.progress_meter.tick)
	for kind: String in ["relic", "remote", "fan", "crown", "vacuum", "width", "speed", "capacity", "value", "unload"]:
		var item := Interface.Art.ItemIcon.new(kind)
		if t.check(item.has_art(), "sprite for " + kind):
			_picture(item._texture.resource_path.get_file(), item._texture)
		item.free()
	for id: String in Glow.Ring.ACTIVES + Glow.Ring.PASSIVES:
		_picture("skill_" + id + ".png", Glow.art(id))
	for name: String in Facts.WAKE.values() + ["confetti_left", "confetti_right", "confetti_floor"]:
		_picture(name + ".png", A.tex(name))
	_font("Shrikhand-Regular.ttf", P.party())
	_font("Cinzel.ttf", (P.fight() as FontVariation).base_font)
	_font("CinzelDecorative-Bold.ttf", P.fight_ornate())

	# Every exported picture (and its import sidecar) should have a live use.
	var unused := PackedStringArray()
	for file in DirAccess.get_files_at(A.DIR):
		var source := file.trim_suffix(".import")
		if source.get_extension() in ["png", "jpg"] and not pictures.has(source):
			unused.append(file)
	t.check(unused.is_empty(), "all UI pictures and imports accounted for" if unused.is_empty() else "unused UI art: " + ", ".join(unused))
	ui.free()
	t.finish(self)
