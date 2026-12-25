extends RefCounted
## Natural mouse affordances for minigame stages whose arcade handle() only
## reads keys. A stage calls forward() from its own _input: a mapped mouse
## button is replayed to the arcade as the key it already understands (press
## and release, so holds work), and a wheel notch as one key tap. Keyboard
## paths are untouched, and nothing happens unless the stage sits under a
## live per-venue arcade (attract-mode copies of a stage stay inert).

const WHEELS := [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
	MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]


## The per-venue arcade above node: it owns screen, game, handle() and advance().
static func arcade_of(node: Node) -> Node:
	var at := node.get_parent()
	while at != null:
		if at.has_method("handle") and at.has_method("advance") and "screen" in at and "game" in at:
			return at
		at = at.get_parent()
	return null


## map: {MouseButton: Key}. Returns true when the event was replayed.
static func forward(node: Node, event: InputEvent, map: Dictionary) -> bool:
	if not event is InputEventMouseButton or not node.is_inside_tree():
		return false
	var press := event as InputEventMouseButton
	var button := int(press.button_index)
	if not map.has(button):
		return false
	var arcade := arcade_of(node)
	if arcade == null:
		return false
	node.get_viewport().set_input_as_handled()
	var wheel := button in WHEELS
	if wheel and not press.pressed:
		return true
	var key := int(map[button])
	arcade.handle(_key(key, press.pressed))
	if wheel:
		arcade.handle(_key(key, false))
	return true


static func _key(key: int, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key as Key
	event.physical_keycode = key as Key
	event.pressed = pressed
	return event
