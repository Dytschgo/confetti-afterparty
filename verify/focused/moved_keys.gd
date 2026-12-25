extends "res://verify/focused/whole_game.gd"
## The same way through the game, played with keys the player has moved. Every
## press here is the player's own key or mouse button, and every menu is worked
## with real clicks: a click must stay a click, whatever the button does in play.
##   --layout=arrows|mouse|shuffle  --from= --to=  --collection-06
const Controls = preload("res://game/controls.gd")
const LAYOUTS := {
	# The left hand on the arrows, menu keys used in play.
	"arrows": {"forward":KEY_UP,"back":KEY_DOWN,"left":KEY_LEFT,"right":KEY_RIGHT,"use":KEY_ENTER,"shop":KEY_1,"find":KEY_TAB,"skill1":KEY_2,"sprint":KEY_CTRL},
	# Vacuum on a key, other things on the mouse buttons.
	"mouse": {"attack":KEY_F,"use":-1,"shop":-2,"jump":-3,"skill1":-8,"collector":-9},
	# Everything somewhere else, and doubled uses that push other keys away.
	"shuffle": {"forward":KEY_E,"use":KEY_W,"back":KEY_B,"shop":KEY_SPACE,"left":KEY_Q,"right":KEY_X,"attack":KEY_SHIFT,"second":KEY_V,"skip":KEY_G,"heavy":KEY_F},
}
var binds := {}

func _run() -> void:
	t.case_name = "moved-keys"
	await super()

func _stage(from: int) -> bool:
	if not super(from):
		return false
	var layout: Dictionary = LAYOUTS[Fixture.arg("layout","shuffle")]
	Controls.use({})
	for id: String in layout:
		var next := Controls.moved_to(id,layout[id])
		if not t.check(not next.is_empty(),"%s can move to %s" % [id,Controls.key_name(layout[id])]):
			return false
		Controls.use(next)
	for id: String in layout:
		if not layout.values().count(layout[id]) == 1:
			t.check(false,"the layout of this test names a key twice")
	binds = Controls.moved_to("forward",Controls.bound("forward"))
	var j := Facts.open(path)
	j.hotel.settings["keys"] = binds.duplicate()
	Controls.use({})
	return t.check(j.checkpoint() and Facts.open(path).hotel.settings["keys"] == binds,"the keys are in the save")

## The keys are in the save, so every layout starts from a staged save.
func _title(_saved: bool) -> bool:
	if not DirAccess.dir_exists_absolute(path) and not _stage(0):
		return false
	return await super(true)

func _send(code: int, down: bool) -> void:
	if code > 0:
		super._key(code as Key,down)
		return
	var e := InputEventMouseButton.new()
	e.button_index = -code as MouseButton
	e.pressed = down
	e.button_mask = (1 << (-code-1)) if down else 0
	e.position = root.size*0.5
	e.global_position = e.position
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _key(code: Key, down: bool) -> void:
	_send(Controls._to_phys["fight" if Controls.scope == "fight" else "rooms"].get(code,code),down)

func _mouse(down: bool) -> void:
	_send(Controls._to_phys["fight" if Controls.scope == "fight" else "rooms"].get(Controls.LMB,Controls.LMB),down)

func _press(panel: Node, id: String) -> bool:
	var button: Button = panel.find_child(id,true,false) if panel else null
	if not t.check(button != null and button.is_visible_in_tree() and not button.disabled,"button "+id+" can be pressed"):
		return false
	var holder := button.get_parent()
	while holder:
		if holder is ScrollContainer:
			holder.ensure_control_visible(button)
		holder = holder.get_parent()
	await _frames(3)
	var told := [false]
	button.pressed.connect(func() -> void: told[0] = true,CONNECT_ONE_SHOT)
	var at := button.get_global_transform_with_canvas()*(button.size*0.5)
	at = root.get_final_transform()*at
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await _frames(3)
	return t.check(told[0],"a left click presses %s (a menu is open: %s)" % [id,told[0] or Controls._menu_open()])

## A find card is a menu, so a click beside its button does not close it.
func _dismiss_find() -> void:
	for i in 60:
		if current_scene.finds.current:
			await _tap(KEY_ESCAPE)
		if current_scene.finds.current == null and current_scene.finds.pending.is_empty():
			break
		await process_frame
	await super()

func _hotel_sell(where: String) -> bool:
	await _dismiss_find()
	return await super(where)

func _restart(where: String) -> bool:
	if not await super(where):
		return false
	return t.check(current_scene.journey.hotel.settings.get("keys") == binds and Controls.bound("forward") == binds.get("forward",KEY_W),where+": the keys are still moved after a restart")

func _finale() -> bool:
	if current_scene.scene_file_path == VENUE and not await _hall_door(Journey.Identity.FINAL,true):
		return false
	var works = current_scene._active
	await _until(func() -> bool: return works.is_node_ready() and works.phase == "explore",20)
	var at: Vector3 = works.camera.global_position
	_key(KEY_W,true)
	await _until(func() -> bool: return works.camera.global_position.distance_to(at) > 0.3,2)
	_key(KEY_W,false)
	t.check(works.camera.global_position.distance_to(at) > 0.3,"Works: the moved key walks")
	await _tap(KEY_ESCAPE)
	t.check(works._paused and await _press(works.hud.menus,"SettingsButton"),"Works: Escape pauses and a click opens the settings")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	t.check(not works._paused,"Works: Escape goes on")
	return await super()
