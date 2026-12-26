extends Control
## Drawn at the project's 720p design resolution, with full-bleed blackout on ultrawide.
signal resume_requested
signal lobby_requested
## Main menu or Quit game.
signal leave_requested(id: String)
## One shared Settings control changed. The host stores and applies it.
signal setting_changed(id: String, value: Variant)

signal help_wanted(id: String)
signal help_closed

const GOLD := Color("ffbc3b")
const Lock = preload("res://game/factory/valley/lock.gd")
const Options = preload("res://game/options.gd")
const ShiftCounts = preload("res://ui/shift_counts.gd")
const CloseButton = preload("res://ui/close_button.gd")
const MainHud = preload("res://ui/hud.gd")
const ThemeKit = preload("res://ui/ui_theme.gd")
const Strip = preload("res://ui/ability_strip.gd")
const Card = preload("res://ui/room_card.gd")
const CampaignShop = preload("res://ui/campaign_shop.gd")
const TourShop = preload("res://game/scale/tour_shop.gd")
const Menus = preload("res://ui/campaign_menus.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Belt = preload("res://game/campaign/ability_belt.gd")
const IVORY := Color("fff3d6")
const COSTUME = preload("res://game/factory/valley/assets/valley_portrait.png")
# Sculpt the metal as a height field. The bevels, creases and cheeks all catch
# the same moving key light. The eye aperture follows the four-second blackout.
const PORTRAIT := """
shader_type canvas_item;
render_mode unshaded;
uniform float reveal;
uniform float stare;

float swell(vec2 point, vec2 center, vec2 size) {
	vec2 d = (point - center) / size;
	return exp(-dot(d,d));
}

float smile(float x) {
	return 0.31 - 0.23 * pow(x / 0.52, 2.7);
}

float relief(vec2 uv) {
	vec2 p = vec2(abs(uv.x),uv.y);
	float h = 0.47 * sqrt(max(0.0, 1.0 - dot(p,p)));
	float x = p.x - 0.39;
	float brow = -0.51 + 1.94*x*x;
	float lid = -0.29 + 2.08*x*x;
	float mouth = smile(p.x);
	h -= 0.024 * swell(p,vec2(0.39,brow+0.069),vec2(0.243,0.022));
	h += 0.102 * swell(p,vec2(0.39,brow),vec2(0.24,0.061));
	h -= 0.056 * swell(p,vec2(0.39,-0.32),vec2(0.25,0.18));
	h += 0.044 * swell(p,vec2(0.39,lid),vec2(0.19,0.059));
	h += 0.036 * swell(p,vec2(0.39,lid+0.114),vec2(0.207,0.033));
	h -= 0.025 * swell(p,vec2(0.575,0.13),vec2(0.037,0.086));
	h += 0.15 * swell(p,vec2(0.53,0.04),vec2(0.224,0.19));
	h += 0.087 * swell(p,vec2(0.0,0.56),vec2(0.27,0.147));
	h += 0.095 * swell(p,vec2(0.0,-0.19),vec2(0.093,0.26));
	h += 0.182 * swell(p,vec2(0.0,-0.03),vec2(0.14,0.118));
	h += 0.068 * swell(p,vec2(0.123,0.013),vec2(0.058,0.063));
	h += 0.050 * swell(p,vec2(0.085,mouth-0.049),vec2(0.215,0.051));
	h += 0.068 * swell(p,vec2(0.0,mouth+0.056),vec2(0.27,0.059));
	h -= 0.065 * swell(p,vec2(0.0,mouth),vec2(0.51,0.035)) * (1.0-smoothstep(0.5,0.585,p.x));
	h -= 0.047 * swell(p,vec2(0.52,0.09),vec2(0.039,0.074));
	return h;
}

float fracture(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b-a;
	return length(p-a-ab*clamp(dot(p-a,ab)/dot(ab,ab),0.0,1.0));
}

void fragment() {
	vec2 p = (UV-0.5)*2.04;
	float r = length(p);
	float feather = 1.0 - smoothstep(0.956, 1.015, r);
	vec2 step_x = vec2(0.006,0.0);
	vec3 n = normalize(vec3(relief(p-step_x)-relief(p+step_x),
			relief(p-step_x.yx)-relief(p+step_x.yx),0.012));
	// Grazing strip lights reflect in the raised cheeks, nose, and chased brow.
	float grain = fract(sin(dot(floor(UV*471.0),vec2(15.73,71.31)))*43758.54)-0.5;
	n = normalize(n+vec3(grain*0.036,grain*0.023,0.0));
	vec3 key = normalize(vec3(0.93,-0.43,0.19+0.24*reveal));
	float light = max(0.0,dot(n,key));
	vec3 mirror = reflect(vec3(0.0,0.0,-1.0),n);
	float strip = exp(-28.0*pow(abs(mirror.x-0.86),2.0)-3.0*pow(abs(mirror.y+0.32),2.0));
	float glint = max(0.0,dot(mirror,normalize(vec3(0.89,-0.41,0.24))));
	float rim = pow(max(0.0,dot(n,normalize(vec3(-0.92,-0.37,0.16)))),8.0);
	vec3 metal = vec3(0.064,0.025,0.011)+vec3(0.61,0.289,0.059)*light;
	metal += vec3(0.55,0.39,0.12)*strip*(0.53+0.4*light);
	metal += vec3(1.0,0.79,0.43)*pow(glint,48.0);
	metal += vec3(0.52,0.62,0.83)*rim;
	metal += vec3(0.19,0.078,0.019)*max(0.0,n.y)*max(0.0,n.z);
	metal *= 1.0+grain*0.076;
	float x = abs(p.x);
	float mouth = abs(p.y-smile(x));
	metal *= 1.0-0.95*(1.0-smoothstep(0.009,0.032,mouth))*(1.0-smoothstep(0.48,0.55,x));
	metal *= 1.0-0.92*swell(vec2(x,p.y),vec2(0.104,0.044),vec2(0.047,0.028));
	metal *= 1.0-0.63*smoothstep(0.82,0.99,r);
	metal += vec3(0.9,0.48,0.093)*smoothstep(0.88,0.99,r)*max(0.0,p.x-0.34*p.y);
	metal += vec3(0.43,0.53,0.64)*smoothstep(0.94,1.0,r)*max(0.0,-p.x-0.37*p.y);
	float cut = fracture(p,vec2(0.42,-0.86),vec2(0.49,-0.61));
	cut = min(cut,fracture(p,vec2(0.49,-0.61),vec2(0.395,-0.28)));
	cut = min(cut,fracture(p,vec2(0.395,-0.28),vec2(0.51,-0.06)));
	cut = min(cut,fracture(p,vec2(0.51,-0.06),vec2(0.454,0.16)));
	cut = min(cut,fracture(p,vec2(0.454,0.16),vec2(0.52,0.29)));
	cut = min(cut,fracture(p,vec2(0.52,0.29),vec2(0.376,0.48)));
	cut = min(cut,fracture(p,vec2(0.376,0.48),vec2(0.29,0.906)));
	cut = min(cut,fracture(p,vec2(0.51,-0.06),vec2(0.687,0.012)));
	cut = min(cut,fracture(p,vec2(0.687,0.012),vec2(0.856,0.37)));
	cut += 0.003*sin(147.0*p.y+sin(78.0*p.x));
	metal += vec3(0.53,0.27,0.074)*(1.0-smoothstep(0.011,0.021,cut));
	metal *= 0.035+0.965*smoothstep(0.006,0.013,cut);
	vec2 eye = vec2(x-0.39,p.y+0.257);
	float u = eye.x/0.235;
	float line = eye.y-0.036*u*u+0.014*u;
	float aperture = max(0.0,1.0-u*u);
	float lid = abs(line)-0.063*stare*aperture;
	metal *= 1.0-0.96*(1.0-smoothstep(0.0,0.021,lid))*(1.0-smoothstep(1.0,1.22,abs(u)));
	metal += vec3(1.0,0.34,0.018)*stare*0.83*exp(-dot(eye,eye)*22.0);
	float slit = (1.0-smoothstep(-0.002,0.008,lid))*smoothstep(0.0,0.14,aperture);
	vec3 amber = mix(vec3(1.0,0.48,0.018),vec3(1.0,1.0,0.83),smoothstep(0.0,0.018,-lid));
	amber *= 1.0-0.9*(1.0-smoothstep(0.014,0.031,length(eye)));
	amber += vec3(1.0)*swell(eye,vec2(-0.01,-0.01),vec2(0.009));
	metal = mix(metal,amber,slit*smoothstep(0.0,0.14,stare));
	COLOR = vec4(metal*reveal,feather);
}
"""

var _face := ColorRect.new()
var _metal := ShaderMaterial.new()
var panel := MainHud.new()
## The lock being worked, and where its dial stands on the screen.
var lock: Lock
var dial_at := Vector2.INF
var dial_radius := 0.0
var shots := 0
var blast_shots := 0 # Of these, what the coming blasts shake loose.
var full_shots := 200
## The two loads of game/factory/boss/boss_scene.gd that need no blade.
const FREE_SHOTS := 36
var arming := false
var at_plunger := false
var _shop_layer := CanvasLayer.new()
var _shop_panel: Control
var _campaign_shop: CampaignShop
## Supplies stay built between two visits. Building them took a tenth of a second.
var _supplies: Control
var _strip := Strip.new()
var prompt := ""
var destination := ""
## The crosshair, the count under it, the arrow and the stamina bar of the halls.
var arrow := preload("res://ui/route_arrow.gd").new()
var _socket := ColorRect.new()
var _reticle := Label.new()
var _fatigue := ProgressBar.new()
var blackout := -1.0:
	set(value):
		blackout = value
		_face.visible = value >= 0
		if value >= 0:
			_metal.set_shader_parameter("reveal", smoothstep(0.12, 1.72, value))
			var eyes := 0.42 * smoothstep(0.82, 1.38, value) + 0.58 * smoothstep(2.15, 3.25, value)
			_metal.set_shader_parameter("stare", eyes)
var calm := false
var paused := false
var cinematic := false
## The same pause and settings cards as the rest of the hotel.
var menus := Menus.new()
var settings: Dictionary = {}
## The hall the pause menu offers to go back to.
var hall := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = ThemeKit.build()
	add_child(panel)
	_shop_layer.layer = 13
	add_child(_shop_layer)
	_build_sight()
	var shader := Shader.new()
	shader.code = PORTRAIT
	_metal.shader = shader
	_face.material = _metal
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.hide()
	add_child(_face)
	resized.connect(_place_face)
	_place_face()
	menus.action.connect(_menu_action)
	var over := CanvasLayer.new()
	over.layer = 13
	add_child(over)
	over.add_child(menus)


## GrandTour's own measures: a 6 px pip on a 10 px socket.
func _build_sight() -> void:
	panel.bag_value.add_theme_font_size_override("font_size", 14)
	panel.cleaned_value.add_theme_font_size_override("font_size", 14)
	panel.add_child(arrow)
	arrow.plates = [panel.notice_panel, panel.gate_panel]
	for part: Array in [[_socket, panel, 5, Color("081821"), "AimSocket"], [ColorRect.new(), _socket, 3, Color.WHITE, "AimPip"]]:
		var dot: ColorRect = part[0]
		dot.name = part[4]
		dot.color = part[3]
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part[1].add_child(dot)
		dot.set_anchors_preset(Control.PRESET_CENTER)
		dot.offset_left = -part[2]
		dot.offset_top = -part[2]
		dot.offset_right = part[2]
		dot.offset_bottom = part[2]
	panel.add_child(_reticle)
	_reticle.name = "PickupCount"
	_reticle.set_anchors_preset(Control.PRESET_CENTER)
	_reticle.offset_left = 34
	_reticle.offset_right = 314
	_reticle.offset_top = -17
	_reticle.offset_bottom = 17
	_reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reticle.theme_type_variation = "CardTitle"
	_reticle.add_theme_constant_override("outline_size", 6)
	_reticle.add_theme_color_override("font_outline_color", ThemeKit.GRAPHITE_DEEP)
	_reticle.modulate.a = 0.0
	_fatigue.name = "Stamina"
	_fatigue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fatigue.show_percentage = false
	_fatigue.max_value = 1.0
	_fatigue.step = 0.001
	panel.add_child(_fatigue)
	_fatigue.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_fatigue.offset_left = 44
	_fatigue.offset_right = 214
	_fatigue.offset_top = -103
	_fatigue.offset_bottom = -97
	_fatigue.hide()


func picked(count: int) -> void:
	_reticle.text = "+" + ThemeKit.count(count)


func aim(sweep_time: float, stride) -> void:
	_reticle.modulate.a = clampf(sweep_time * 40.0, 0.0, 1.0)
	_fatigue.visible = stride != null and stride.visible
	if _fatigue.visible:
		_fatigue.value = stride.stamina


func _place_face() -> void:
	var s := minf(size.x / 1280, size.y / 720)
	_face.size = Vector2.ONE * 298 * s
	_face.position = size / 2 + Vector2(0, -118) * s - _face.size / 2


func menu(value: bool) -> void:
	paused = value
	panel.visible = not value and not cinematic
	if value:
		menus.open_works_pause("CONFETTI WORKS   ·   PAUSED", "Confetti Works", hall)
	else:
		menus.close_menu()
	queue_redraw()


func _menu_action(id: String, value: Variant) -> void:
	match id:
		"resume":
			resume_requested.emit()
		"lobby":
			lobby_requested.emit()
		"title", "quit", "hall":
			leave_requested.emit(id)
		"settings":
			menus.open_works_settings(settings)
		"back":
			menus.open_works_pause("CONFETTI WORKS   ·   PAUSED", "Confetti Works", hall)
		_:
			settings[id] = value
			setting_changed.emit(id, value)


func bind_belt(model: Belt) -> void:
	_strip.setup(panel, model)


func refresh_belt(mounted: bool) -> void:
	_strip.set_stowed(false, mounted)
	_strip._refresh()


func open_shop(game, journey: Journey, focus_id: String) -> void:
	close_shop()
	if journey:
		build_supplies(game)
		_shop_panel = _supplies
		_supplies.show()
		_campaign_shop.open_shop(journey)
	else:
		_shop_panel = _shaded()
		var center := CenterContainer.new()
		_shop_panel.add_child(center)
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var plate := PanelContainer.new()
		center.add_child(plate)
		var rows := VBoxContainer.new()
		plate.add_child(rows)
		TourShop.build(game, rows, focus_id)


## Two offers side by side. `help` holds what the player already has.
func open_help(cash: int, prices: Dictionary, help: Dictionary, trouble := "") -> void:
	close_shop()
	_shop_panel = _shaded()
	_shop_panel.name = "FightHelp"
	var center := CenterContainer.new()
	_shop_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.theme_type_variation = "Dialog"
	center.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 16)
	card.add_child(rows)
	var top := HBoxContainer.new()
	rows.add_child(top)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 4)
	top.add_child(words)
	_word(words, "BEFORE THE FIGHT", "Eyebrow")
	_word(words, "The Proprietor is waiting", "Heading")
	var purse := _word(top, ThemeKit.money(cash), "CardCost")
	purse.name = "Purse"
	purse.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	purse.custom_minimum_size.y = 32
	purse.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var cross := CloseButton.new()
	cross.on_metal()
	cross.focus_mode = Control.FOCUS_NONE
	cross.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cross.pressed.connect(help_closed.emit)
	top.add_child(cross)
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 18)
	rows.add_child(pair)
	var keys: Array[Button] = []
	for offer: Array in [["tonic", "Extra Sun Tonic", "One more drink\nin the fight."], ["second_try", "Second try", "Fall once, and get up\nto fight on."]]:
		var id: String = offer[0]
		var price: int = prices[id]
		var held: bool = help.get(id, false)
		var box := VBoxContainer.new()
		box.custom_minimum_size.x = 292
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 8)
		pair.add_child(box)
		var sign := Control.new()
		sign.custom_minimum_size = Vector2(292, 132)
		sign.draw.connect(_draw_offer.bind(sign, id, held))
		box.add_child(sign)
		_word(box, offer[1], "CardTitle").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_word(box, offer[2], "Body").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var key := Button.new()
		key.name = "Buy_" + id
		key.custom_minimum_size.y = 52
		key.text = "Yours for the fight" if held else ("Buy   " + ThemeKit.money(price) if cash >= price else ThemeKit.money(price - cash) + " short")
		key.disabled = held or cash < price
		key.focus_mode = Control.FOCUS_NONE if key.disabled else Control.FOCUS_ALL
		key.accessibility_name = "%s, %s, %s" % [offer[1], ThemeKit.money(price), key.text]
		key.pressed.connect(help_wanted.emit.bind(id))
		box.add_child(key)
		_enlarge(key)
		if not key.disabled:
			keys.append(key)
	var done := Button.new()
	done.name = "HelpBack"
	done.theme_type_variation = "GhostButton"
	done.text = "Back"
	done.custom_minimum_size.y = 48
	done.pressed.connect(help_closed.emit)
	if trouble.is_empty() and prices.keys().any(func(id): return not help.get(id, false) and cash < prices[id]):
		trouble = "Paper you unload in the valley pays for it."
	if not trouble.is_empty():
		var line := _word(rows, trouble, "Body")
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_theme_color_override("font_color", ThemeKit.AMBER)
	rows.add_child(done)
	_enlarge(done)
	keys.append(done)
	keys[0].grab_focus()


func _enlarge(key: Button) -> void:
	if Options.text > 1.0:
		key.add_theme_font_size_override("font_size", roundi(key.get_theme_font_size("font_size") * Options.text))


func _word(parent: Control, text: String, style: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = style
	label.text = text
	parent.add_child(label)
	Options.sized(label)
	return label


## The bottle and the sun medal of the stand, drawn flat on a dark tile.
func _draw_offer(on: Control, id: String, held: bool) -> void:
	var tile := StyleBoxFlat.new()
	tile.bg_color = Color("171c1f")
	tile.border_color = ThemeKit.TEAL_LIGHT if held else Color(ThemeKit.STEEL, 0.36)
	tile.set_border_width_all(1)
	tile.set_corner_radius_all(5)
	on.draw_style_box(tile, Rect2(Vector2.ZERO, on.size))
	var c := (on.size * 0.5).round()
	var gold := ThemeKit.AMBER
	for i in 24:
		var ray := Vector2.from_angle(TAU * i / 24.0)
		on.draw_line(c + ray * 50, c + ray * (56 if i % 2 else 60), Color(gold, 0.35), 2.0, true)
	if id == "tonic":
		var glass := PackedVector2Array()
		for side: float in [-1.0, 1.0]:
			var edge := [Vector2(9, -34), Vector2(9, -20), Vector2(20, -10), Vector2(29, 6), Vector2(29, 22), Vector2(20, 36)]
			if side > 0:
				edge.reverse()
			for p: Vector2 in edge:
				glass.append(c + Vector2(p.x * side, p.y))
		on.draw_colored_polygon(glass, Color("d8791e"))
		on.draw_colored_polygon(PackedVector2Array([c + Vector2(-26, 4), c + Vector2(26, 4), c + Vector2(26, 21), c + Vector2(18, 33), c + Vector2(-18, 33), c + Vector2(-26, 21)]), gold)
		glass.append(glass[0])
		on.draw_polyline(glass, IVORY, 2.5, true)
		on.draw_rect(Rect2(c + Vector2(-7, -44), Vector2(14, 10)), Color("9a5a35"))
		on.draw_circle(c + Vector2(0, 18), 7, IVORY, true, -1, true)
	else:
		for side: float in [-1.0, 1.0]:
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(4 * side, 14), c + Vector2(20 * side, 8), c + Vector2(27 * side, 45), c + Vector2(17 * side, 38), c + Vector2(10 * side, 46)]), ThemeKit.TEAL)
		on.draw_circle(c + Vector2(0, -7), 31, gold, true, -1, true)
		on.draw_circle(c + Vector2(0, -7), 25, Color("d8791e"), false, 2.5, true)
		# An arrow that comes round again.
		on.draw_arc(c + Vector2(0, -7), 13, -PI * 0.35, PI * 1.25, 28, IVORY, 4.0, true)
		var out := Vector2.from_angle(-PI * 0.35)
		var end := c + Vector2(0, -7) + out * 13
		on.draw_colored_polygon(PackedVector2Array([end + out * 7, end - out * 7, end + out.orthogonal() * 10]), IVORY)


func _shaded() -> Control:
	var page := Control.new()
	page.theme = theme
	_shop_layer.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.05, 0.08, 0.63)
	page.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return page


func build_supplies(game, in_steps := false) -> void:
	if _supplies:
		_campaign_shop.finish_page()
		return
	_supplies = _shaded()
	_supplies.hide()
	_campaign_shop = CampaignShop.new()
	_campaign_shop.build_in_steps = in_steps
	_supplies.add_child(_campaign_shop)
	_campaign_shop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_campaign_shop.closed.connect(game._resume)
	_campaign_shop.purchase.connect(game._buy_upgrade)
	_campaign_shop.skill_swapped.connect(game._skill_swapped)
	_campaign_shop.focused.connect(func(_id: String) -> void: game.sound.play_ui(&"ui_focus"))


## Once behind the loading card, so that the first visit draws at once too.
func rehearse_supplies(game, journey: Journey) -> void:
	build_supplies(game, true)
	await Card.beat("supplies", true)
	_campaign_shop.equipment_rows()
	await Card.beat("supplies", true)
	_campaign_shop.finish_page()
	await Card.beat("supplies", true)
	_supplies.show()
	_supplies.modulate.a = 0.0
	await _campaign_shop.rehearse(journey, true)
	_supplies.modulate.a = 1.0
	if not _shop_panel:
		_supplies.hide()


func refresh_shop() -> void:
	if _campaign_shop and _shop_panel == _supplies:
		_campaign_shop.refresh()


func close_shop() -> void:
	if _shop_panel and _shop_panel == _supplies:
		_campaign_shop.close_shop()
		_supplies.hide()
		_shop_panel = null
	elif _shop_panel:
		_shop_layer.remove_child(_shop_panel)
		_shop_panel.queue_free()
		_shop_panel = null


## The workshop after the one he stands in.
var next_mill := ""
## The detonator has asked once, with fewer shots than the fight can use.
var last_call := false

func refresh(state: Dictionary, held: bool) -> void:
	# The goal and the arrow always name the same place.
	var armed: int = state.armed
	var objective := "Arm the %s   %d/4" % [destination, armed]
	if destination == "station":
		objective = "Unload at the station"
	elif destination == "Exit workshop":
		objective = "%d/4 armed   ·   Leave for the %s" % [armed, next_mill]
	elif destination == "Smiling Sun Trunk":
		objective = "Take the dynamite   %d/4" % armed
	if arming:
		objective = "%d/4 armed   ·   Open the lock on the core" % armed
	elif held:
		objective = "Carry the dynamite to the core   %d/4" % armed
	elif armed == 4 and destination != "station":
		objective = "Fight now, or fetch more paper first: the locks stay open" if last_call else "Blow it all up" if at_plunger else "Go to the detonator on the square"
	if state.timed_unload:
		objective = ""
	state.merge({"room": "Confetti Works", "room_index": 11, "objective": objective, "prompt": prompt})
	panel.update(state)
	panel.gate_panel.hide()
	panel.pending_panel.visible = int(state.pending) > 0
	ShiftCounts.apply(panel, int(state.cleaned), int(state.total), int(state.bag), int(state.capacity))
	# At the detonator the load counts, not the floor: it is the last chance.
	if at_plunger and armed == 4:
		panel.progress_caption.text = "FOR THE FIGHT"
		panel.cleaned_value.text = "%d shots" % shots if shots >= full_shots else "%d / %d shots" % [shots, full_shots]
		panel.progress_pct.text = "%d%%" % (100 * mini(shots, full_shots) / full_shots)
		panel.progress_meter.set_value(float(mini(shots, full_shots)) / full_shots)
	panel.bag_value.accessibility_name = "%s / %s" % [ThemeKit.count(state.bag), ThemeKit.count(state.capacity)]
	# What the paper is worth in the fight, while more can still be fetched.
	panel.tool_label.text = load_line(shots, full_shots, blast_shots, at_plunger and armed == 4)
	(panel.tool_label.get_parent() as CanvasItem).visible = not (at_plunger and armed == 4) or shots > FREE_SHOTS
	_socket.visible = lock == null


## The plate under the bag holds about 34 letters.
static func load_line(have: int, full: int, blasts: int, leaving: bool) -> String:
	if leaving:
		# The gun has two loads. The rest is there, but the sword has to free it.
		var ready := mini(have, FREE_SHOTS)
		return "%d ready   ·   %d by blade hits" % [ready, have - ready]
	if have >= full:
		return "%d shots for the fight" % have
	if blasts:
		return "%d / %d shots   ·   %d by blasts" % [have, full, blasts]
	return "%d / %d shots for the fight" % [have, full]


func _text(s: String, p: Vector2, px: int, color := IVORY) -> void:
	var font := ThemeDB.fallback_font
	var start := p - Vector2(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2, -px * 0.33)
	draw_string_outline(font, start, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color.BLACK)
	draw_string(font, start, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## The lock's face, drawn over the brass dial in the room, at its size. Gold is
## also thicker and has end stops, a flag marks the target, and the middle says
## in a word how it stands.
func _timing(mid: Vector2, s: float) -> void:
	var center := dial_at / s if dial_at.is_finite() else mid
	var radius := clampf(dial_radius / s * 0.84, 62.0, 150.0)
	if not Rect2(Vector2(radius, radius), mid * 2 - Vector2(radius, radius) * 2).has_point(center):
		center = mid
	var k := radius / 80.0 # What stands on the face grows with it.
	var crown := -PI / 2.0
	var brass := Color("9c6742")
	var gold := lock.gold()
	var start := crown + TAU * gold.x
	var end := crown + TAU * gold.y
	var lit := GOLD.lightened(0.3) if lock.in_gold() else GOLD
	draw_circle(center, radius + 14, Color("101722"), true, -1, true)
	draw_arc(center, radius + 12, 0, TAU, 96, brass, 3, true)
	var open := 0.0 if lock.kind != Lock.FLOW else (0.5 - Lock.SWEEP) * TAU
	draw_arc(center, radius, PI / 2 + open, PI / 2 + TAU - open, 96, Color("654831"), 6, true)
	match lock.kind:
		Lock.HOUR:
			for hour in range(1, 13):
				var way := Vector2.from_angle(crown + TAU * hour / 12.0)
				draw_line(center + way * (radius - 9), center + way * (radius + 3), brass, 3, true)
				var next := hour == lock.wanted()
				_text(str(hour), center + way * (radius - 25 * k), roundi((21 if next else 14) * k), GOLD if next else Color(IVORY, 0.62))
		Lock.PACK:
			for stop in 3:
				var way := Vector2.from_angle(crown + TAU * (stop - 1) * 0.25)
				var next := stop == lock.wanted()
				var at := center + way * (radius - 27 * k)
				# The arm lights up what it points at, like a hand on it.
				var here := absf(lock.needle - (stop - 1) * 0.25) < 0.1
				draw_circle(at, 16 * k, IVORY if here else Color("2a323b"), true, -1, true)
				draw_arc(at, 16 * k, 0, TAU, 40, GOLD if next else brass, 4 if next else 1.5, true)
				_text(Lock.numeral(stop), at, roundi(16 * k), Color("101722") if here else (GOLD if next else IVORY))
	draw_arc(center, radius, start, end, 48, Color(lit, 0.18), 20, true)
	draw_arc(center, radius, start, end, 48, lit, 9, true)
	for angle: float in [start, end]:
		var way := Vector2.from_angle(angle)
		draw_line(center + way * (radius - 11), center + way * (radius + 9), lit, 3, true)
	var flag := Vector2.from_angle((start + end) / 2)
	var side := flag.orthogonal() * 7
	draw_colored_polygon(PackedVector2Array([center + flag * (radius + 6), center + flag * (radius + 19) + side, center + flag * (radius + 19) - side]), lit)
	var needle := Vector2.from_angle(crown + TAU * lock.needle)
	var root := 27.0 * k
	var tip := radius + 6 if lock.kind != Lock.PACK else radius - 45 * k
	draw_line(center + needle * root, center + needle * tip, Color.BLACK, 9, true)
	draw_line(center + needle * root, center + needle * tip, IVORY, 5, true)
	if lock.kind == Lock.PACK:
		var across := needle.orthogonal() * 9 * k
		draw_colored_polygon(PackedVector2Array([center + needle * (radius - 42 * k), center + needle * root + across, center + needle * root - across]), IVORY)
	_text(lock.word(), center - Vector2(0, 4 * k), roundi(17 * k), Color("ff8d6b") if lock.missed else IVORY)
	for i in 3:
		var pip := center + Vector2((i - 1) * 13, 14) * k
		draw_circle(pip, 4.5 * k, GOLD if i < lock.hits else brass, i < lock.hits, -1.0 if i < lock.hits else 1.5, true)
		if i == lock.hits and lock.filling() > 0.0:
			draw_arc(pip, 4.5 * k, crown, crown + TAU * lock.filling(), 20, GOLD, 3, true)


func _draw() -> void:
	var s := minf(size.x/1280,size.y/720)
	if s <= 0:
		return
	var mid := size/(2*s)
	if blackout >= 0:
		draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK)
		draw_set_transform(size/2,0,Vector2.ONE*s)
		_awakening()
		return
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*s)
	# The pause menu brings its own shade.
	if not paused and not cinematic and not _shop_panel:
		if lock:
			_timing(mid, s)


func _awakening() -> void:
	var fade := smoothstep(0.12, 1.72, blackout)
	var colors := [Color("932443"), Color("167780"), Color("733491"), Color("bc7816")]
	for i in 4:
		var p: Vector2 = [Vector2(-417, -245), Vector2(-461, 42), Vector2(388, -183), Vector2(510, 3)][i]
		var drift := blackout * (2 if calm else 12)
		p += Vector2(sin(drift / 28 + i) * 12, drift)
		var side := Vector2.RIGHT.rotated(i + drift * 0.02) * 10
		draw_line(p, p + side, colors[i], 10)
	# Blender orthographic framing uses the same 1280 x 720 coordinates as _place_face.
	draw_texture_rect(COSTUME, Rect2(-640, -360, 1280, 720), false, Color(fade, fade, fade))
