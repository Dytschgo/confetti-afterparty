extends CanvasLayer
## Shared modal host for every playable venue. Opening a page is a user
## action. A counter, pickup or fan event can never initiate travel.
signal action(id: String, value: Variant)
signal menu_cue(id: StringName)
const Journey = preload("res://game/campaign/journey.gd")
const Kit = preload("res://game/campaign/supplies.gd")
const ShiftHUD = preload("res://ui/hud.gd")
const Strip = preload("res://ui/ability_strip.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const ThemeKit = preload("res://ui/ui_theme.gd")
const Card = preload("res://ui/room_card.gd")
## The hotel, tour and factory all preload this host. Keep the layouts in
## memory from boot, before the card builds fields and scenery on a worker.
const Maps = preload("res://game/scale/maps/catalog.gd")
const HALL_LAYOUTS := [
	preload(Maps.LAYOUTS[1]), preload(Maps.LAYOUTS[2]),
	preload(Maps.LAYOUTS[3]), preload(Maps.LAYOUTS[4]),
	preload(Maps.LAYOUTS[5]), preload(Maps.LAYOUTS[6]),
	preload(Maps.LAYOUTS[7]), preload(Maps.LAYOUTS[8]),
]
const SCREENS := ["pause","settings","shop","door","places","freight"]
var game: Journey
var bar: Strip
var hud: ShiftHUD
var menus
var shop
## Set before the shop exists; handed on when it is built.
var first_tool_help := Callable()
var opening_shop := false
var bag_suggested := false
var _bag_shown := false
var _last_cash := -1
var port
var mode := ""
var target := -1
var shade := ColorRect.new()
var controls := Control.new()
var receipt := preload("res://ui/cast_receipt.gd").new()
var subtitles := preload("res://ui/shift_subtitles.gd").new()
var arrow := preload("res://ui/route_arrow.gd").new()
var hand_aim := HandAim.new()
var fatigue := ProgressBar.new()
var error := Label.new()
var error_mark := preload("res://ui/glyph.gd").new("save",24.0,ThemeKit.CORAL)

func setup(j: Journey, h: ShiftHUD, callback: Callable) -> void:
	name = "CampaignInterface"
	layer = 6
	game = j
	hud = h
	action.connect(callback)
	controls.theme = ThemeKit.build()
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.025,0.045,0.05,0.63)
	controls.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.hide()
	controls.add_child(receipt)
	controls.add_child(arrow)
	controls.add_child(hand_aim)
	controls.add_child(subtitles)
	prepare_label(error,26,16)
	error.modulate = Color("ffcc72")
	error.name = "SaveError"
	var plate := ThemeKit.A.glass("tool_plate",[54,11,16,11])
	plate.radius = 25.0
	plate.line_top = Color(ThemeKit.CORAL,0.7)
	plate.line_bottom = Color(ThemeKit.CORAL,0.4)
	error.set_meta("plate",plate)
	error_mark.position = Vector2(14,13)
	error_mark.hide()
	error.add_child(error_mark)
	arrow.plates = [hud.toasts,hud.gate_panel,hud.prompt_panel,hud.unload_panel,error,subtitles.plate,hud.objective_panel,hud.boost_hud]
	build_strip()
	arrow.plates.append(bar.cues)
	if DisplayServer.get_name() != "headless":
		# Let the title or first playable frame reach the screen first.
		RenderingServer.frame_post_draw.connect(_warm_shop, CONNECT_ONE_SHOT)

func _warm_shop() -> void:
	var tree := get_tree()
	await tree.process_frame
	_read_script(tree, "res://ui/campaign_shop.gd", _queue_shop)


# Keep the page script in a one-shot connection to this overlay. If the
# window or room closes between steps, freeing the overlay releases it.
func _queue_shop(script: Script) -> void:
	if not is_inside_tree() or Card.leaving(self,script):
		return
	_turn().connect(_build_shop.bind(script), CONNECT_ONE_SHOT)


func _build_shop(script: Script) -> void:
	if not is_inside_tree() or Card.leaving(self,script):
		return
	_ensure_shop(script)
	_warm_contents()


func _warm_contents() -> void:
	await _turn()
	if _gone():
		return
	shop.equipment_rows()
	await _turn()
	if _gone():
		return
	# The first set of skill icons can take longer than the whole page.
	var since := Time.get_ticks_usec()
	for id: String in Skills.plugin_ids():
		Skills.icon_texture(id)
		if Time.get_ticks_usec()-since > Card.SLICE_USEC:
			await _turn()
			since = Time.get_ticks_usec()
	if _gone():
		return
	shop.finish_page()
	await _turn()
	if not _gone() and not shop.visible:
		shop.warm_machine(game)
		await _turn()
		if not _gone() and mode.is_empty():
			await shop.rehearse(game,Card.covered())
			if _gone():
				return
			# Let that draw finish before the hall reads meshes back.
			await _turn()
	if _gone():
		return
	_prefetch_affordable()
	# The first Esc took a tenth of a second for the same reason.
	_read_script(get_tree(), "res://ui/campaign_menus.gd", _queue_menus)


func _queue_menus(script: Script) -> void:
	if not _gone():
		_turn().connect(_build_menus.bind(script), CONNECT_ONE_SHOT)


func _build_menus(script: Script) -> void:
	if _gone():
		return
	_ensure_menus(script)
	_turn().connect(_warm_menus, CONNECT_ONE_SHOT)


func _warm_menus() -> void:
	if not _gone() and mode.is_empty():
		menus.rehearse(game)


# Reserve the same frame on the loading card, but wait on the tree signal
# directly. A nested coroutine can outlive its caller on a mid-frame quit.
func _turn() -> Signal:
	var tree := get_tree()
	if Card.live:
		Card.turn(tree)
	return tree.process_frame


func _gone() -> bool:
	return not is_inside_tree() or Card.leaving(self)


## Reads a page's script beside the picture. In one go it took 0.15 s.
## Static, so that a room that is left meanwhile leaves nothing to come back to.
static func _read_script(tree: SceneTree, path: String, ready: Callable) -> void:
	var script: Script
	if ResourceLoader.has_cached(path):
		script = load(path)
	else:
		while Skills.reading():
			await tree.process_frame
		if Skills.read_aside(tree, path, "Script"):
			while Skills.reading():
				await tree.process_frame
			script = ResourceLoader.load_threaded_get(path)
	if ready.is_valid():
		ready.call(script)


func _ensure_menus(script: Script = null) -> void:
	if menus:
		return
	if not script:
		script = load("res://ui/campaign_menus.gd")
	menus = script.new()
	controls.add_child(menus)
	menus.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menus.action.connect(func(id,value): action.emit(id,value))
	menus.menu_cue.connect(menu_cue.emit)

func _ensure_shop(script: Script = null) -> void:
	if shop != null:
		shop.finish_page()
		return
	var warming := script != null
	if not script:
		script = load("res://ui/campaign_shop.gd")
	shop = script.new()
	shop.build_in_steps = warming
	shop.first_tool_help = first_tool_help
	shop.theme = controls.theme
	controls.add_child(shop)
	shop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shop.purchase.connect(func(id: String): action.emit("buy",id))
	shop.cue.connect(menu_cue.emit)
	shop.skill_swapped.connect(func(slot: int, id: String): action.emit("equip_skill",{"slot":slot,"id":id}))
	shop.kit_changed.connect(func(): action.emit("kit_changed",null))
	shop.closed.connect(func(): action.emit("back",null))
	shop.focused.connect(_shop_focus)

func _prefetch_affordable() -> void:
	if shop and game.kit.collection and game.kit.cash != _last_cash:
		_last_cash = game.kit.cash
		shop.prefetch_skills(game.kit)

func suggest_bag() -> void:
	if not _bag_shown:
		bag_suggested = true

func bag_goal() -> String:
	var k := game.kit
	var price := k.price("bag")
	var goal := "Roomy Bag %s" % ThemeKit.money(price)
	var shortfall := price - k.cash
	if shortfall <= 0:
		return "B  ·  Buy "+goal
	if k.pending() > 0 and k.pending() < shortfall:
		return goal+" · Sell this bag, then +"+ThemeKit.money(shortfall-k.pending())
	return goal+" · Sell +"+ThemeKit.money(shortfall)+" more"

func build_strip() -> void:
	bar = Strip.new()
	bar.setup(hud,game.kit.belt)
	hud.says_relics = false
	hud.relic_hint.hide()
	fatigue.name = "Stamina"
	fatigue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fatigue.show_percentage = false
	fatigue.max_value = 1.0
	fatigue.step = 0.001
	fatigue.size = Vector2(170,6)
	controls.add_child(fatigue)
	fatigue.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	fatigue.position = Vector2(44,controls.size.y-103)
	fatigue.hide()

## A cold resume can replace the entire belt after the overlay was built.
func watch_passives(callback: Callable) -> void:
	if bar.belt != game.kit.belt:
		if bar.belt.passive_fired.is_connected(callback):
			bar.belt.passive_fired.disconnect(callback)
		bar.clear_passives()
		bar.belt = game.kit.belt
		bar._refresh()
	if not bar.belt.passive_fired.is_connected(callback):
		bar.belt.passive_fired.connect(callback)

func prepare_label(label: Label, above: int, px: int) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",Color("fff4d9"))
	label.add_theme_color_override("font_outline_color",Color("0c1619"))
	label.add_theme_constant_override("outline_size",7)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_child(label)
	_seat_label(label,above)
	label.hide()

func _seat_label(label: Label, above: int) -> void:
	label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	label.offset_left = -555
	label.offset_right = 555
	label.offset_top = -above-30
	label.offset_bottom = -above

func show_cast(taken: int, gained: int, skill_id := "shock") -> void:
	receipt.reduced = game.hotel.settings.low_graphics or game.hotel.settings.get("reduce_motion", false)
	receipt.show_cast(taken,gained,Skills.display_name(skill_id))

func update_strip(playing: bool, marking := false, side_job := false, prize_in_view := false) -> void:
	hud.relic_hint.hide()
	for slot in hud.relic_slots.values():
		slot.panel.hide()
		slot.icon.hide()
	if playing and mode.is_empty():
		_prefetch_affordable()
		if bag_suggested and game.kit.level("bag"):
			bag_suggested = false
		if not hud.relic_panel.visible:
			var belt := game.kit.belt
			# Imported cash levels no longer represent equipped skills on the ring.
			hud.relic_panel.visible = (not belt.ring and game.kit.levels.shock+game.kit.levels.magnet+game.kit.levels.overdrive>0) \
					or belt.equipped_ids().any(func(id: String): return belt.skill_level(id)>0)
		fatigue.visible = game.kit.stride.visible
		if fatigue.visible:
			fatigue.value = game.kit.stride.stamina
		hud.tool_label.get_parent().hide()
		hud.lane_panel.hide()
		var left: float = game.kit.transfer_left
		hud.boost_hud.own = {"id":&"easy_empty", "label":"Easy Empty", "short":"Empty", "color":ThemeKit.AMBER, "icon":"res://assets/art/boosts/boost_power.png",
			"remaining":left, "ratio":left/8.0, "said":"Ready" if game.kit.transfer_armed else "Paused" if bar.intake_paused() else ""} \
			if left>0.0 and not side_job else {}
		hud.gate_panel.visible = (marking or side_job) and not prize_in_view
		if marking and not side_job:
			hud.gate_label.text = "%s left   ·   marked" % ThemeKit.count(game.TOTALS[game.current]-game.removed())
	else:
		fatigue.hide()
		bar.clear_passives()
		receipt.clear()
		arrow.hide()
		hand_aim.hide()
		if mode != "door":
			subtitles.clear()

# The floor ring still shows whether the hand can take a piece. This small
# sight stays legible on pale tile and shows when the next pickup is due.
class HandAim extends Control:
	var _progress := 1.0

	func _ready() -> void:
		name = "HandAim"
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(PRESET_CENTER)
		hide()

	func update_aim(active: bool, progress: float, reduced: bool) -> void:
		visible = active
		if not active:
			return
		var value := clampf(progress, 0.0, 1.0)
		if reduced and value < 1.0:
			value = 0.0
		if value != _progress:
			_progress = value
			queue_redraw()

	func _draw() -> void:
		var ink := Color("132328df")
		draw_circle(Vector2.ZERO, 3.2, ink, true, -1.0, true)
		draw_circle(Vector2.ZERO, 1.7, Color("fff7df"), true, -1.0, true)
		if _progress < 1.0:
			draw_arc(Vector2.ZERO, 8.0, 0.0, TAU, 36, ink, 3.5, true)
			if _progress > 0.0:
				draw_arc(Vector2.ZERO, 8.0, -PI/2, TAU*_progress-PI/2, 36, Color("75ffdb"), 1.8, true)

# The room defines where its counter is and whether E is in reach. Keep
# the approach cue and the amount on the same live kit in both scenes.
static func approaching_station(position_3d: Vector3, facing: Vector3, counter: Vector2) -> bool:
	var offset := counter-Vector2(position_3d.x,position_3d.z)
	var forward := Vector2(facing.x,facing.z).normalized()
	return offset.length_squared()<=16.0 and forward.dot(offset.normalized())>=0.72

static func sale_prompt(shift: Journey, close: bool, can_shop := true) -> String:
	if not close:
		return "Move closer to sell"
	return "E  Unload "+ThemeKit.money(shift.kit.pending())+("    B  Supplies" if can_shop else "")

# The hotel draws its first HUD before this overlay has been set up.
func supplies_prompt(shift: Journey, suggest_find := false) -> String:
	# The only word about the hotel service outside Supplies.
	if shift.kit.service_ready(shift.hotel_clean()) and not shift.kit.count:
		return "B  Supplies  ·  "+(ThemeKit.money(shift.kit.service_refund())+" refund" if shift.kit.level("motor") >= 3 else "Free Motor III")
	var tier := 0 if suggest_find or shift.kit.count else shift.unseen_drive()
	if tier:
		return "B  Supplies  ·  Motor "+Journey.DRIVE_NUMERALS[tier]+" ready"
	return "B  Supplies"

func show_page(page: String, where := -1, shot_context: Dictionary = {}, suggest_find := false) -> void:
	if page == mode and (page != "door" or target == where):
		return
	close()
	if page.is_empty():
		return
	# The menus on the left edge bring their own, lighter shade.
	shade.visible = page not in ["pause", "settings"]
	mode = page
	subtitles.set_report(mode == "door")
	update_strip(false)
	target = where
	if page == "freight":
		if port == null:
			port = load("res://ui/port_counter.gd").new()
			controls.add_child(port)
			port.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			port.action.connect(func(id,value): action.emit(id,value))
		port.open_counter(game)
	elif page == "shop":
		_ensure_shop()
		opening_shop = true
		var focus_bag := bag_suggested and game.kit.level("bag")==0 and game.kit.affordable("bag") and not game.kit.service_ready(game.hotel_clean())
		if focus_bag:
			bag_suggested = false
			_bag_shown = true
			suggest_find = false
		shop.open_shop(game,shot_context,suggest_find,focus_bag)
		# Only an intentional visit while the drive is ready acknowledges it.
		# In particular, claiming the free service can newly open Motor IV.
		if not suggest_find:
			game.seen_drive = maxi(game.seen_drive,game.unseen_drive())
		opening_shop = false
	else:
		_ensure_menus()
		match page:
			"pause": menus.open_pause(game)
			"settings": menus.open_settings(game)
			"door": menus.open_door(game,target)
			"places": menus.open_places(game)
	_place_error()
	error.move_to_front()

func _shop_focus(_id: String) -> void:
	if mode == "shop" and not opening_shop:
		action.emit("focus", null)

func back() -> void:
	if mode == "freight":
		port.back()
	elif mode == "shop":
		shop.request_close()
	elif menus and mode:
		menus.back()

func failure(text: String) -> void:
	error.text = game.save_message(text) if game and text else text
	error.visible = not text.is_empty()
	_place_error()

## In play the warning is one of the messages on the left and goes after a
## while. In a menu it stands below the page.
func _place_error() -> void:
	var playing := mode.is_empty()
	var home: Node = hud.toasts if playing else controls
	if error.get_parent()!=home:
		error.reparent(home,false)
		error.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if playing else TextServer.AUTOWRAP_OFF
		error.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if playing else HORIZONTAL_ALIGNMENT_CENTER
		error.add_theme_font_size_override("font_size",13 if playing else 16)
		error.custom_minimum_size = Vector2(248,50) if playing else Vector2.ZERO
		error_mark.visible = playing
		if playing:
			error.add_theme_stylebox_override("normal",error.get_meta("plate"))
		else:
			error.remove_theme_stylebox_override("normal")
			_seat_label(error,26)
	# The room report has its captions where the warning stands.
	subtitles.modulate.a = 0.0 if mode=="door" and error.visible else 1.0
	if playing and error.visible:
		var words := error.text
		get_tree().create_timer(ERROR_SECONDS).timeout.connect(func() -> void:
			if mode.is_empty() and error.text==words:
				error.hide())

# A retry can still succeed. If storage stays unavailable, only the
# same action, while its own warning is visible, can leave without a save.
const ERROR_SECONDS := 8.0
const EXIT_WARNING := {
	"quit":"Save failed. Quit again to discard unsaved changes.",
	"title":"Save failed. Main menu again discards unsaved changes."
}

func warn_exit(id: String) -> void:
	error.text = Journey.RETIRED if game.records.superseded else EXIT_WARNING[id]
	error.show()
	_place_error()

func warned_exit(id: String) -> bool:
	return mode=="pause" and error.is_visible_in_tree() and error.text==EXIT_WARNING[id]

func warned_retired() -> bool:
	return game and game.records.superseded and error.is_visible_in_tree() and error.text == Journey.RETIRED

func close() -> void:
	subtitles.set_report(false)
	if port:
		port.close_counter()
	if shop:
		shop.close_shop()
	if menus:
		menus.close_menu()
	mode = ""
	target = -1
	shade.hide()
	error.hide()
	subtitles.modulate.a = 1.0
