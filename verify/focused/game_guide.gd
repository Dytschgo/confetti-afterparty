extends SceneTree
## The how-to of every game: two or three pictures with a short line each, drawn at
## every moment of their loop, opened and closed by the keys the host sends on.
##   godot --headless --path . --script res://verify/focused/game_guide.gd
const Fixture := preload("res://verify/focused/fixture.gd")
const Guide := preload("res://ui/game_guide.gd")
const Arcade := preload("res://game/scale/activities/venue_arcade.gd")
const Controls := Guide.Controls
const Rooms := Guide.Record
var t := Fixture.new("game-guide")
var _answer := []


func _initialize() -> void:
	_run.call_deferred()


func _press(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	return e


func _open(room: int, site: int, first := true) -> Guide:
	var guide := Guide.new()
	root.add_child(guide)
	_answer.clear()
	guide.closed.connect(func(start: bool) -> void: _answer.append(start))
	guide.open(room, site, Arcade.NAMES[room][site], first, true)
	return guide


# Run the actual card's paint function and record the button it draws.
class Picture extends "res://ui/show.gd":
	var buttons := []
	var boxes: Array[Rect2] = []

	func _draw() -> void:
		buttons.clear()
		boxes.clear()
		super()

	func _draw_button(middle: Vector2, button: String, down: bool) -> Rect2:
		var box := super(middle, button, down)
		buttons.append([button, down])
		boxes.append(box)
		return box


func _buttons(room: int, site: int, card: int, at: float) -> Array:
	var picture := Picture.new(Guide.SHOWS[room].cards(site)[card][0], Guide.PICTURE)
	picture.hold(at)
	root.add_child(picture)
	await process_frame
	var seen := picture.buttons
	var bounds := Rect2(Vector2.ZERO, Guide.PICTURE)
	for i in picture.boxes.size():
		var box := picture.boxes[i]
		# The mouse is taller than it is wide. Even a one-letter cap is square.
		var mouse: bool = seen[i][0] in ["LMB", "RMB", "MMB"]
		t.check((box.size.y > box.size.x) == mouse, "%s draws the correct mouse or key shape" % seen[i][0])
		t.check(bounds.encloses(box) and (i == 0 or picture.boxes[i - 1].end.x < box.position.x),
				"%s fits its picture beside the other controls: %s" % [seen[i][0], box])
	picture.free()
	return seen


func _actions() -> void:
	Controls.install(self, "arcade")
	Controls.use({"attack": KEY_F11})
	var bell := await _buttons(Rooms.TIDAL, 2, 1, 0.58)
	t.check(bell == [["F11", true], ["Space", true]], "Grab the bell lights F11 and Space: %s" % [bell])
	t.check(["F11", false] in await _buttons(Rooms.TIDAL, 2, 1, 0.26), "the claw key lifts between presses")
	t.check(["F11", true] in await _buttons(Rooms.TIDAL, 0, 2, 0.5), "the camera shutter lights F11")
	t.check(["F11", true] in await _buttons(Rooms.TIDAL, 1, 1, 0.5), "Pearl Current lifts with F11")
	t.check(["F11", true] in await _buttons(Rooms.EXPRESS, 2, 0, 0.5), "Summit Run drives with F11")
	t.check(["F11", true] in await _buttons(Rooms.ORBIT, 1, 0, 0.62), "Eclipse snaps with F11")
	t.check(["F11", true] in await _buttons(Rooms.ORBIT, 2, 0, 0.16), "Twins rises with F11")
	Controls.use({"attack": KEY_F11, "jump": KEY_F10})
	t.check(await _buttons(Rooms.TIDAL, 2, 1, 0.58) == [["F11", true], ["F10", true]], "both claw controls can move")
	t.check(await _buttons(Rooms.ORBIT, 0, 0, 0.56) == [["F10", true]], "Ice Belt fires down the chosen lane with F10")
	Controls.pad_active = true
	t.check(await _buttons(Rooms.TIDAL, 2, 1, 0.58) == [["RT", true], ["A", true]], "the controller keeps RT and A")
	t.check(await _buttons(Rooms.ORBIT, 0, 0, 0.56) == [["A", true]], "Crystal Breaker shows A to fire despite keyboard remaps")
	Controls.use({})
	t.check(await _buttons(Rooms.ORBIT, 0, 1, 0.5) == [["A", true]], "the second Crystal Breaker card also shows A")
	Controls.pad_active = false
	Controls.use({"attack": KEY_SCROLLLOCK, "jump": KEY_PAGEDOWN})
	t.check((await _buttons(Rooms.TIDAL, 2, 1, 0.58)).size() == 2, "two long bindings fit beside each other")
	t.check((await _buttons(Rooms.EXPRESS, 2, 0, 0.5)).size() == 1, "a long drive key fits at the right edge")
	Controls.use(Controls.moved_to("attack", Controls.RMB))
	t.check(["RMB", true] in await _buttons(Rooms.TIDAL, 2, 1, 0.58), "a swapped mouse shows the right button")
	t.check(await _buttons(Rooms.ORBIT, 0, 0, 0.56) == [["RMB", true]], "Crystal Breaker follows the swapped mouse button")
	Controls.use({})
	t.check(await _buttons(Rooms.TIDAL, 2, 1, 0.58) == [["LMB", true], ["Space", true]], "default left mouse and Space")


func _run() -> void:
	await _actions()
	for room: int in Arcade.SCRIPTS:
		t.check(Guide.has(room), "room %d explains its games" % room)
		for site in 3:
			var name: String = Arcade.NAMES[room][site]
			var guide := _open(room, site)
			t.check(guide.pictures.size() in [2, 3], name + " has two or three pictures")
			for scene: Array in Guide.SHOWS[room].cards(site):
				t.check(String(scene[1]).split(" ").size() <= 5, "%s: '%s' is short" % [name, scene[1]])
				t.check(scene[2] >= 2.0 and scene[2] <= 6.0 and scene[3] > 0.0 and scene[3] < 1.0, name + " loops at a readable pace")
			for step in 11:
				for picture in guide.pictures:
					picture.hold(step / 10.0)
				await process_frame
			var card: Control = guide.pictures[0]
			await process_frame
			var room_for := root.get_visible_rect().size
			var box := guide.get_child(1).get_child(0) as Control
			t.check(box.size.x < maxf(room_for.x, 1280.0) and box.size.y < 700.0 and card.size == Guide.PICTURE, name + " fits the screen")
			guide.free()
	var guide := _open(4, 0)
	guide.handle(_press(KEY_W))
	t.check(_answer.is_empty(), "a driving key does not start the game by accident")
	guide.handle(_press(KEY_SPACE))
	guide.handle(_press(KEY_SPACE))
	t.check(_answer == [true], "Space starts, once")
	guide.free()
	guide = _open(4, 0)
	guide.handle(_press(KEY_ESCAPE))
	t.check(_answer == [false], "Escape does not")
	guide.free()
	guide = _open(4, 0)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	guide.handle(click)
	t.check(_answer == [true], "a click starts")
	guide.free()
	t.finish(self)
