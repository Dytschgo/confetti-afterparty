extends RefCounted
## Keys, mouse and controller for every room, the Works and the fight.
##
## The game's code keeps asking for its usual keys (KEY_E, left mouse and so on:
## the "canonical" codes). This hub sits in front of it. It turns the key the
## player chose into the canonical one before any node sees the event, answers the
## polled questions the same way, and lets a controller press canonical keys too.
## `label` and `say` go the other way: they put the player's real key or button
## into a prompt written with the canonical letters.
##
## Codes: a key is its physical Key value, a mouse button is its negative index.
const LMB := -1
const RMB := -2
const MMB := -3
## id: [what it does, canonical code, where it counts]
const ACTIONS := {
	"forward": ["Move forward", KEY_W, "all"], "back": ["Move back", KEY_S, "all"],
	"left": ["Move left", KEY_A, "all"], "right": ["Move right", KEY_D, "all"],
	"sprint": ["Sprint", KEY_SHIFT, "all"], "jump": ["Jump, brake", KEY_SPACE, "all"],
	"attack": ["Vacuum, attack", LMB, "all"], "second": ["Wide sweep, aim", RMB, "all"],
	"use": ["Use, unload", KEY_E, "rooms"], "shop": ["Supplies", KEY_B, "rooms"],
	"find": ["Find Paper", KEY_F, "rooms"],
	"skill1": ["Skill 1", KEY_Q, "rooms"], "skill2": ["Skill 2", KEY_C, "rooms"], "skill3": ["Skill 3", KEY_X, "rooms"],
	"collector": ["Ride, step off", KEY_V, "rooms"], "shortcut": ["Shortcut", KEY_G, "rooms"],
	"games": ["Guide to a game", KEY_J, "rooms"], "finds": ["Look at finds", KEY_I, "rooms"],
	"retry": ["Retry a game", KEY_R, "rooms"], "skip": ["Skip speech", KEY_TAB, "rooms"],
	"lock": ["Lock on", KEY_TAB, "fight"], "roll": ["Roll", KEY_CTRL, "fight"],
	"heavy": ["Rift Tear", KEY_Q, "fight"], "riposte": ["Riposte", KEY_E, "fight"],
	"tonic": ["Sun Tonic", KEY_F, "fight"], "weapon": ["Gun or blade", KEY_V, "fight"],
	"reload": ["Reload", KEY_R, "fight"], "ultra": ["Cast Ultra", KEY_X, "fight"],
	"next_ultra": ["Next ULTRA", KEY_C, "fight"],
}
const GROUPS := [["all", "Everywhere"], ["rooms", "Rooms and games"], ["fight", "Boss fight"]]
## A menu keeps these, whatever the player bound them to in play.
const MENU_KEYS := [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE,
	KEY_TAB, KEY_PAGEUP, KEY_PAGEDOWN, KEY_1, KEY_2, KEY_3, KEY_N, KEY_V]
const ROOM_SHORTCUT := &"room_shortcut"
const SYNTHETIC_POINTER := &"synthetic_pointer"
const NEVER := [KEY_NONE, KEY_ESCAPE, KEY_META, KEY_PRINT, KEY_MENU, KEY_UNKNOWN]
const MICE := {-1: "LMB", -2: "RMB", -3: "MMB", -8: "Mouse 4", -9: "Mouse 5"}
const SHORT := {KEY_CTRL: "Ctrl", KEY_ESCAPE: "Esc", KEY_PAGEUP: "PgUp", KEY_PAGEDOWN: "PgDn", KEY_BACKSPACE: "Back",
	KEY_CAPSLOCK: "Caps", KEY_INSERT: "Ins", KEY_DELETE: "Del"}

# Controller sources: a button is its index, the triggers follow the buttons.
const LT := 100
const RT := 101
const PAD := {
	"rooms": {JOY_BUTTON_A: KEY_E, JOY_BUTTON_B: KEY_SPACE, JOY_BUTTON_X: KEY_F, JOY_BUTTON_Y: KEY_V,
		JOY_BUTTON_LEFT_SHOULDER: KEY_Q, JOY_BUTTON_RIGHT_SHOULDER: KEY_C, JOY_BUTTON_RIGHT_STICK: KEY_X,
		LT: RMB, RT: LMB, JOY_BUTTON_LEFT_STICK: KEY_SHIFT, JOY_BUTTON_DPAD_UP: KEY_B, JOY_BUTTON_DPAD_DOWN: KEY_J,
		JOY_BUTTON_DPAD_LEFT: KEY_I, JOY_BUTTON_DPAD_RIGHT: KEY_G, JOY_BUTTON_BACK: KEY_TAB, JOY_BUTTON_START: KEY_ESCAPE},
	"arcade": {JOY_BUTTON_A: KEY_SPACE, JOY_BUTTON_B: KEY_Z, JOY_BUTTON_X: KEY_R, JOY_BUTTON_Y: KEY_F,
		JOY_BUTTON_LEFT_SHOULDER: KEY_Q, JOY_BUTTON_RIGHT_SHOULDER: KEY_E, JOY_BUTTON_RIGHT_STICK: MMB,
		LT: RMB, RT: LMB, JOY_BUTTON_LEFT_STICK: KEY_H, JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
		JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT, JOY_BUTTON_BACK: KEY_TAB, JOY_BUTTON_START: KEY_ESCAPE},
	# The Souls layout: B taps to roll and holds to sprint, X drinks, the right stick locks on.
	"fight": {JOY_BUTTON_A: KEY_SPACE, JOY_BUTTON_B: KEY_SHIFT, JOY_BUTTON_X: KEY_F, JOY_BUTTON_Y: KEY_V,
		JOY_BUTTON_LEFT_SHOULDER: KEY_E, JOY_BUTTON_RIGHT_SHOULDER: KEY_Q, JOY_BUTTON_RIGHT_STICK: KEY_TAB,
		LT: RMB, RT: LMB, JOY_BUTTON_LEFT_STICK: KEY_R, JOY_BUTTON_DPAD_UP: KEY_X, JOY_BUTTON_DPAD_RIGHT: KEY_C,
		JOY_BUTTON_DPAD_DOWN: KEY_R, JOY_BUTTON_START: KEY_ESCAPE},
	"menu": {JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_START: KEY_ESCAPE, JOY_BUTTON_X: KEY_N, JOY_BUTTON_Y: KEY_V,
		JOY_BUTTON_LEFT_SHOULDER: KEY_PAGEUP, JOY_BUTTON_RIGHT_SHOULDER: KEY_PAGEDOWN,
		JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN, JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT},
}
const PAD_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", LT: "LT", RT: "RT",
	JOY_BUTTON_DPAD_UP: "Pad up", JOY_BUTTON_DPAD_DOWN: "Pad down", JOY_BUTTON_DPAD_LEFT: "Pad left", JOY_BUTTON_DPAD_RIGHT: "Pad right"}
const SONY_NAMES := {JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle",
	JOY_BUTTON_BACK: "Create", JOY_BUTTON_START: "Options", JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1", LT: "L2", RT: "R2"}
const DEAD_ZONE := 0.18
const LOOK_SPEED := Vector2(1350, 900) # Screen pixels a second at full tilt.
const NAV := {Vector2i.UP: KEY_UP, Vector2i.DOWN: KEY_DOWN, Vector2i.LEFT: KEY_LEFT, Vector2i.RIGHT: KEY_RIGHT}
const REPEAT_AFTER := 0.42
const REPEAT_EVERY := 0.11
## Everything that shows a key joins this group and has `controls_changed()`.
const PROMPTS := &"key_prompts"
## Signs in a room that carry a key letter.
const SIGNS := &"key_signs"

## Which keys count now: "rooms", "arcade" or "fight". The hosts set it.
static var scope := "rooms":
	set(value):
		if scope != value:
			scope = value
			_mark()
static var pad_active := false
## The mouse was used last. A focus frame is for the keyboard and the controller.
static var by_mouse := false
## Tab, the arrow keys or the controller chose the last button. Only then does a
## page open with a frame: the key that opened it says nothing about the menu.
static var by_steps := false
const STEPS := [KEY_TAB, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
static var stick_speed := 1.0
static var mouse_scale := 1.0

static var _tree: SceneTree
static var _binds := {}            # action: physical code, only where it differs
static var _to_canon := {"rooms": {}, "fight": {}}
static var _to_phys := {"rooms": {}, "fight": {}}
static var _plain := true          # every prompt can stay as it is written
static var _held_as := {}          # physical code: canonical code it was pressed as
static var _pad_down := {}         # controller source: canonical code it holds
static var _pad_codes := {}        # canonical code: held by the controller
static var _sticks := [Vector2.ZERO, Vector2.ZERO]
static var _stick_way := Vector2i.ZERO
static var _repeat := {}           # source: seconds to its next repeat
static var _mode := "rooms"
static var _capture := Callable()
static var _sony := false
static var _words: RegEx


## Each host calls this once. A second call changes nothing.
static func install(tree: SceneTree, room_scope := "rooms") -> void:
	scope = room_scope
	_tree = tree
	if tree.root.window_input.is_connected(_event):
		return
	tree.root.window_input.connect(_event)
	tree.process_frame.connect(_tick)
	# The hub presses the menu keys for the controller, with one repeat rate.
	for action: StringName in InputMap.get_actions():
		if str(action).begins_with("ui_"):
			for event in InputMap.action_get_events(action):
				if event is InputEventJoypadButton or event is InputEventJoypadMotion:
					InputMap.action_erase_event(action, event)
	_rebuild()


# --- Bindings -----------------------------------------------------------------

## A saved set of keys with everything unknown, unusable or doubled taken out.
static func clean(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for id: Variant in value:
			var code: Variant = value[id]
			if id is String and ACTIONS.has(id) and (code is float or code is int) and usable(int(code)):
				if int(code) != ACTIONS[id][1]:
					out[id] = int(code)
	for a: String in ACTIONS:
		for b: String in ACTIONS:
			if a != b and overlap(a, b) and out.get(a, ACTIONS[a][1]) == out.get(b, ACTIONS[b][1]):
				return {}
	return out


static func usable(code: int) -> bool:
	return MICE.has(code) if code < 0 else code not in NEVER


static func overlap(a: String, b: String) -> bool:
	return ACTIONS[a][2] == ACTIONS[b][2] or "all" in [ACTIONS[a][2], ACTIONS[b][2]]


static func bound(id: String) -> int:
	return _binds.get(id, ACTIONS[id][1])


static func use(binds: Dictionary) -> void:
	_binds = clean(binds)
	_rebuild()


## The keys after moving one action. Whoever had the new key takes the old one,
## so nothing is ever doubled or lost. `moved` collects who had to change.
static func moved_to(id: String, code: int, moved: Array[String] = []) -> Dictionary:
	var all := {}
	for a: String in ACTIONS:
		all[a] = bound(a)
	_place(all, id, code, moved, 0)
	return clean(all)


static func _place(all: Dictionary, id: String, code: int, moved: Array[String], depth: int) -> void:
	var old: int = all[id]
	if old == code or depth > 8:
		return
	all[id] = code
	for other: String in ACTIONS:
		if other != id and overlap(id, other) and all[other] == code:
			moved.append(other)
			_place(all, other, old, moved, depth + 1)


## The next key or mouse button goes to `done(code)`; Escape gives KEY_NONE.
static func capture(done: Callable) -> void:
	_capture = done


static func capturing() -> bool:
	return _capture.is_valid()


static func _rebuild() -> void:
	for where: String in _to_canon:
		var phys := {}
		for id: String in ACTIONS:
			if ACTIONS[id][2] in ["all", where]:
				phys[ACTIONS[id][1]] = bound(id)
		var canon := {}
		for c: int in phys:
			canon[phys[c]] = c
		# A key that lost its action takes the place of the one that replaced it.
		# The games in the halls use keys of their own and would lose one otherwise.
		for c: int in phys.keys():
			if not canon.has(c):
				var end := c
				while phys.has(end):
					end = phys[end]
				canon[c] = end
				phys[end] = c
		_to_canon[where] = canon
		_to_phys[where] = phys
	_plain = _binds.is_empty()
	if _plain:
		for code in range(KEY_A, KEY_Z + 1):
			if key_name(code) != char(code):
				_plain = false
				break
	_mark()


static func _mark() -> void:
	if _tree:
		_tree.call_group(PROMPTS, "controls_changed")
		for sign: Label3D in _tree.get_nodes_in_group(SIGNS):
			_paint(sign)


static func _map() -> String:
	return "fight" if scope == "fight" else "rooms"


# --- Questions the rooms ask --------------------------------------------------

## True while the player holds what stands for this canonical key or button.
static func down(code: int) -> bool:
	var phys: int = _to_phys[_map()].get(code, code)
	return _pad_codes.has(code) or (Input.is_mouse_button_pressed(-phys as MouseButton) if phys < 0 else Input.is_physical_key_pressed(phys as Key))


static func mouse(button: int) -> bool:
	return down(-button)


## Walking: x to the right, y backwards, never longer than one.
static func wish() -> Vector2:
	return (Vector2(float(down(KEY_D)) - float(down(KEY_A)), float(down(KEY_S)) - float(down(KEY_W))) + stick()).limit_length()


## The left stick alone, for a host that keeps its own list of held keys.
static func stick() -> Vector2:
	return Vector2.ZERO if _mode == "menu" or _mode == "arcade" else _sticks[0]


# --- Events -------------------------------------------------------------------

static func _menu_open() -> bool:
	var focus := _tree.root.gui_get_focus_owner()
	return focus != null and focus.is_visible_in_tree()


static func code_of(event: InputEvent) -> int:
	if event is InputEventMouseButton:
		return -event.button_index
	return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode


## Focus for a page that opens or returns. The frame stays away from the mouse.
## A list has one lit row instead of a frame, so it may show at once.
static func focus(control: Control) -> void:
	var row := control.theme_type_variation == &"QuietRow"
	control.grab_focus(by_mouse or not (row or by_steps))


static func _event(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		by_mouse = by_mouse or (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event.screen_relative.length() > 3.0)
		by_steps = by_steps and not by_mouse
	elif event is InputEventMouseButton:
		by_mouse = true
		by_steps = false
	elif event is InputEventKey or event is InputEventJoypadButton \
			or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		by_mouse = false
		by_steps = by_steps or not event is InputEventKey or event.keycode in STEPS
	if event is InputEventJoypadButton:
		_use_pad(true, event.device)
		_source(event.button_index, event.pressed)
		return
	if event is InputEventJoypadMotion:
		_axis(event)
		return
	if event is InputEventMouseMotion:
		if pad_active and event.screen_relative.length() > 3.0:
			_use_pad(false)
		return
	if not (event is InputEventKey or event is InputEventMouseButton):
		return
	_use_pad(false)
	var code := code_of(event)
	if capturing():
		_captured(event, code)
		return
	if not event.pressed:
		# A release belongs to whatever its press was, also after a menu opened.
		if _held_as.has(code):
			_turn_into(event, code, _held_as[code])
			_held_as.erase(code)
		return
	var menu := _menu_open()
	if menu and (code < 0 or code in MENU_KEYS):
		# Menus keep their numbers. Give the workshop the room binding too,
		# before a displaced key (e.g. Q) can also arrive as that number.
		if code in [KEY_1, KEY_2, KEY_3]:
			event.set_meta(ROOM_SHORTCUT, _to_canon.rooms.get(code, code))
		_held_as.erase(code)
		return
	# The skill slots in a menu always show room keys, even between fights.
	var canon: int = _to_canon["rooms" if menu else _map()].get(code, code)
	_held_as[code] = canon
	_turn_into(event, code, canon)


static func _turn_into(event: InputEvent, code: int, canon: int) -> void:
	if event is InputEventKey and canon > 0:
		# Physical places, so prompts and keys agree on every keyboard layout.
		if event.physical_keycode != KEY_NONE or canon != code:
			event.physical_keycode = canon as Key
			event.keycode = canon as Key
		if canon != code:
			event.unicode = 0
	elif event is InputEventMouseButton and canon < 0:
		event.button_index = -canon as MouseButton
	else:
		var echo: bool = event is InputEventKey and event.echo
		var pressed: bool = event.pressed
		_silence(event)
		if not (echo and canon < 0):
			_tree.root.push_input(make(canon, pressed, echo))


static func _silence(event: InputEvent) -> void:
	if event is InputEventKey:
		event.keycode = KEY_NONE
		event.physical_keycode = KEY_NONE
		event.key_label = KEY_NONE
		event.unicode = 0
	else:
		# A button that nothing listens to. The engine logs an error for "none".
		event.button_index = MOUSE_BUTTON_XBUTTON2


## Keys and sticks supply no absolute aim. Mark their placeholder position
## so games can distinguish it from a real tap at the centre.
static func _centre_pointer(event: InputEventMouse) -> void:
	event.position = _tree.root.size * 0.5
	event.global_position = event.position
	event.set_meta(SYNTHETIC_POINTER, true)


static func make(code: int, pressed: bool, echo := false) -> InputEvent:
	if code < 0:
		var click := InputEventMouseButton.new()
		click.button_index = -code as MouseButton
		click.pressed = pressed
		click.button_mask = (1 << (-code - 1)) if pressed else 0
		_centre_pointer(click)
		return click
	var key := InputEventKey.new()
	key.keycode = code as Key
	key.physical_keycode = code as Key
	key.pressed = pressed
	key.echo = echo
	return key


static func _captured(event: InputEvent, code: int) -> void:
	var fresh: bool = event.pressed and not (event is InputEventKey and event.echo)
	_silence(event)
	if not fresh:
		return
	if code == KEY_ESCAPE:
		code = KEY_NONE
	elif not usable(code):
		return
	var done := _capture
	_capture = Callable()
	# After this event: the answer rebuilds the map the event is passing through.
	done.call_deferred(code)


# --- Controller ---------------------------------------------------------------

static func _use_pad(on: bool, device := 0) -> void:
	if pad_active == on:
		return
	pad_active = on
	if on:
		var pad := Input.get_joy_name(device).to_lower()
		_sony = pad.contains("sony") or pad.contains("ps4") or pad.contains("ps5") or pad.contains("dualsense") or pad.contains("dualshock")
	else:
		_let_go()
	_mark()


static func _axis(event: InputEventJoypadMotion) -> void:
	match event.axis:
		JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT:
			var source := LT if event.axis == JOY_AXIS_TRIGGER_LEFT else RT
			var on := event.axis_value > (0.3 if _pad_down.has(source) else 0.5)
			if on:
				_use_pad(true, event.device)
			if on != _pad_down.has(source):
				_source(source, on)
		JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y:
			if absf(event.axis_value) > 0.4:
				_use_pad(true, event.device)
			var which := 0 if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] else 1
			var raw: Vector2 = _raw[which]
			raw[0 if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_X] else 1] = event.axis_value
			_raw[which] = raw
			var length := raw.length()
			_sticks[which] = Vector2.ZERO if length < DEAD_ZONE or not pad_active \
				else raw / length * minf(1.0, (length - DEAD_ZONE) / (0.95 - DEAD_ZONE))
static var crossed := false
static var _raw := [Vector2.ZERO, Vector2.ZERO]


static func _source(source: int, pressed: bool) -> void:
	if capturing():
		if pressed and source in [JOY_BUTTON_B, JOY_BUTTON_START]:
			var done := _capture
			_capture = Callable()
			done.call_deferred(KEY_NONE)
		return
	if not pressed:
		# Sprint stays on after a click, until the stick comes back.
		if not (_pad_down.get(source) == KEY_SHIFT and source == JOY_BUTTON_LEFT_STICK):
			_lift(source)
		return
	_sync_mode()
	if _pad_down.has(source):
		_lift(source)
		return
	var code: int = _cross(PAD[_mode].get(source, KEY_NONE), _mode)
	if code == KEY_NONE:
		return
	_pad_down[source] = code
	_pad_codes[code] = true
	if _mode == "menu" and code in NAV.values():
		_repeat[source] = REPEAT_AFTER
	_tree.root.push_input(make(code, true))


static func _lift(source: int) -> void:
	if not _pad_down.has(source):
		return
	var code: int = _pad_down[source]
	_pad_down.erase(source)
	_repeat.erase(source)
	if code not in _pad_down.values():
		_pad_codes.erase(code)
	_tree.root.push_input(make(code, false))


static func _let_go() -> void:
	for source: int in _pad_down.keys():
		_lift(source)
	_sticks = [Vector2.ZERO, Vector2.ZERO]
	_raw = [Vector2.ZERO, Vector2.ZERO]


## The right trigger is the main button, the left mouse button, everywhere but
## at a pinball table: there each trigger works the flipper on its own side.
static func cross_triggers(on: bool) -> void:
	crossed = on
	_mark()


static func _cross(code: int, where: String) -> int:
	return LMB + RMB - code if crossed and where == "arcade" and code in [LMB, RMB] else code


## A menu that opens or closes lets every button go. None of them carries over.
static func _sync_mode() -> void:
	var now := "menu" if _menu_open() else scope
	if now != _mode:
		_mode = now
		for source: int in _pad_down.keys():
			_lift(source)


static func _tick() -> void:
	_sync_mode()
	if not pad_active or capturing():
		return
	var delta := _tree.root.get_process_delta_time()
	var turn: Vector2 = _sticks[1]
	if _mode != "menu" and turn != Vector2.ZERO:
		var motion := InputEventMouseMotion.new()
		# A soft middle for aiming, full speed at the rim.
		motion.relative = turn * turn.length() * LOOK_SPEED * stick_speed * delta / maxf(0.05, mouse_scale)
		motion.screen_relative = motion.relative
		_centre_pointer(motion)
		_tree.root.push_input(motion)
	var lean: Vector2 = _sticks[0]
	if lean.length() < 0.2 and _pad_down.get(JOY_BUTTON_LEFT_STICK) == KEY_SHIFT:
		_lift(JOY_BUTTON_LEFT_STICK)
	if _mode == "menu":
		var way := Vector2i.ZERO
		if lean.length() > 0.55:
			way = Vector2i(signi(roundi(lean.x * 9)), 0) if absf(lean.x) > absf(lean.y) else Vector2i(0, signi(roundi(lean.y * 9)))
		_lean_to([way], NAV)
	elif _mode == "arcade":
		var ways := []
		for way: Vector2i in STEER:
			if lean.dot(Vector2(way)) > 0.38:
				ways.append(way)
		_lean_to(ways, STEER)
	for source: int in _repeat.keys():
		_repeat[source] -= delta
		if _repeat[source] <= 0.0 and _pad_down.has(source):
			_repeat[source] = REPEAT_EVERY
			_tree.root.push_input(make(_pad_down[source], true, true))
const STEER := {Vector2i.UP: KEY_W, Vector2i.DOWN: KEY_S, Vector2i.LEFT: KEY_A, Vector2i.RIGHT: KEY_D}


## The stick as four keys: menus take one way at a time, the games take two.
static func _lean_to(ways: Array, keys: Dictionary) -> void:
	for way: Vector2i in keys:
		var source := 200 + way.x + way.y * 3
		var on := way in ways
		if on and not _pad_down.has(source):
			_pad_down[source] = keys[way]
			_pad_codes[keys[way]] = true
			if _mode == "menu":
				_repeat[source] = REPEAT_AFTER
			_tree.root.push_input(make(keys[way], true))
		elif not on and _pad_down.has(source):
			_lift(source)


# --- Words --------------------------------------------------------------------

static func key_name(phys: int) -> String:
	if phys < 0:
		return MICE.get(phys, "Mouse")
	if SHORT.has(phys):
		return SHORT[phys]
	var shown := phys
	if DisplayServer.get_name() != "headless":
		shown = DisplayServer.keyboard_get_label_from_physical(phys as Key)
	return OS.get_keycode_string(shown if shown else phys)


static func pad_name(code: int, where := "") -> String:
	where = scope if where.is_empty() else where
	code = _cross(code, where)
	for source: int in PAD[where]:
		if PAD[where][source] == code:
			return SONY_NAMES.get(source, PAD_NAMES[source]) if _sony else PAD_NAMES[source]
	if code in STEER.values():
		return "L stick"
	return ""


## What the player presses for a canonical key: their key, or their button.
## The Works and pause menus show room sockets and fight actions together.
## Looking up either binding must not switch the active input map.
static func label(code: int, where := "") -> String:
	if pad_active:
		var button := pad_name(code, where)
		if not button.is_empty():
			return button
	return key_name(_to_phys[_map() if where.is_empty() else where].get(code, code))


## A sign in a room with a key on it: `words` has one %s for the player's own
## key. On a controller the board below names the button, so the sign drops
## a name that is too long to paint.
static func sign_key(sign: Label3D, keys: String, words := "%s") -> void:
	sign.set_meta("keys", keys)
	sign.set_meta("words", words)
	sign.add_to_group(SIGNS)
	_paint(sign)


static func _paint(sign: Label3D) -> void:
	var shown: PackedStringArray = []
	for key: String in String(sign.get_meta("keys")).split(" / "):
		var own := token(key)
		if not pad_active or (own != key and own.length() <= 3):
			shown.append(own)
	sign.text = (String(sign.get_meta("words")) % " / ".join(shown)).strip_edges()


## One key word of a prompt ("LMB", "WASD", "Q E") as the player's own.
static func token(word: String) -> String:
	# A room binding can displace a numeric arcade shortcut (e.g. Find on 3).
	# Only explicit key tokens are numbers here, never the scores in say().
	if not pad_active and word.length() == 1 and word.is_valid_int():
		return label(word.unicode_at(0))
	match word:
		"WASD", "W/S", "A/D", "W / S", "A / D", "W S", "A D":
			if pad_active:
				return "L stick"
			var names := PackedStringArray()
			for c in ("WASD" if word == "WASD" else word[0] + word[-1]):
				names.append(label(c.unicode_at(0)))
			if word == "WASD" and names == PackedStringArray(["Up", "Left", "Down", "Right"]):
				return "Arrows"
			return ("" if word == "WASD" and Array(names).all(func(n: String) -> bool: return n.length() == 1) else "/").join(names)
		"LMB", "Click", "left click", "Left click", "left mouse", "Left mouse", "click":
			return label(LMB) if pad_active or label(LMB) != "LMB" else word
		"RMB", "R-Click", "Right click", "right click", "Right mouse", "right mouse":
			return label(RMB) if pad_active or label(RMB) != "RMB" else word
		"MMB", "M-Click":
			return label(MMB) if pad_active or label(MMB) != "MMB" else word
		"Mouse":
			return "R stick" if pad_active else word
		"A S D F", "1-4", "1", "2", "3", "4":
			return "D-pad" if pad_active else (word if word != "A S D F" else " ".join([label(KEY_A), label(KEY_S), label(KEY_D), label(KEY_F)]))
		"Space":
			return label(KEY_SPACE)
		"Shift":
			return label(KEY_SHIFT)
		"Tab":
			return label(KEY_TAB)
		"Ctrl":
			return pad_name(KEY_SHIFT) if pad_active and scope == "fight" else label(KEY_CTRL)
		"Esc":
			return label(KEY_ESCAPE)
		"Q E", "Z X":
			return "%s %s" % [token(word[0]), token(word[2])]
	if word.length() == 1 and word >= "A" and word <= "Z":
		return label(word.unicode_at(0))
	return word


## A prompt written with the canonical keys, with the player's own put in.
static func say(text: String) -> String:
	if (_plain and not pad_active) or text.is_empty():
		return text
	if _words == null:
		_words = RegEx.create_from_string(
			"\\b(WASD|LMB|RMB|MMB|A S D F|[Ll]eft click|[Rr]ight click|[Ll]eft mouse|[Rr]ight mouse)\\b"
			+ "|(?<=Space or )click\\b"
			+ "|\\b(W ?/ ?S|A ?/ ?D)(?=\\s|$)"
			# After a word that asks for a key.
			+ "|(?<=[Pp]ress |[Hh]old |[Rr]elease | or |[Tt]ap |[Ww]ith |[Uu]se |[Gg]old |[Gg]ild |[Gg]ilded |, then |harges |needs )(Space|Shift|Tab|Ctrl|Esc|[A-Z])\\b(?! [a-z]+ing\\b)"
			# At the start of a prompt or of one of its parts.
			+ "|(?:(?<=^)|(?<=\\s\\s)|(?<=, )|(?<=\\()|(?<=· )|(?<=/ ))(Space|Shift|Tab|Ctrl|Esc|[A-Z])(?=\\s{2,}\\S| / | (?:to|TO|for|at|on|reaches|clears|or|jumps|SHOCKWAVES|leaves|while|finds|shows)\\b|\\)|$)"
			# The skill keys stand for the skill itself: "Q ready", "Q +1 m".
			+ "|(?:(?<=^)|(?<=· )|(?<=\\s\\s))[QCX](?= (?:charged?|ready|HELD|\\+|×|\\d|%d))"
			# "$900 in B › Skills" and "Sunfire at B".
			+ "|\\b[A-Z](?= ›)|(?<= at )[A-Z]$")
	if pad_active:
		# The mouse beside a key is one button on a controller.
		text = text.replace("Space or click", "Space").replace(", click or S ", " or S ").replace("the mouse or WASD", "the R stick")
		text = text.replace("scroll to zoom, then click", "%s or %s to zoom, then %s" % [label(KEY_Q), label(KEY_E), label(LMB)])
	var out := ""
	var from := 0
	for hit in _words.search_all(text):
		out += text.substr(from, hit.get_start() - from) + token(hit.get_string().replace(" / ", "/") if hit.get_string().length() > 2 else hit.get_string())
		from = hit.get_end()
	return out + text.substr(from)
