extends SceneTree
## Stage only the motor budget and the dig position. Dispatch keys inside Godot.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
var t := Fixture.new("room-clue")
var g: Game

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	g._input(event)

func _ticks(count: int) -> void:
	for i in count:
		g._physics_process(1.0/60.0)

func _state() -> Array:
	return [g.field.snapshot(),g.tour.stage,g.tour.rank,g.tour.cash,g.tour.motor,g.tour.bin,
		g.tour.removed,g.charge,g.eye.position,g.eye.rotation]

func _run() -> void:
	var path := t.work_dir("room-clue")
	if path.is_empty() or t.failures:
		t.finish(self)
		return
	set_meta("tour_settings",{"low_graphics":false,"volume":0.0})
	g = Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	if t.check(g.playing and g.tour.stage == 0 and g.tour.motor == 0 and g.field.furnished,"fresh Ballroom"):
		_test()
	g.automated = true
	g.sound.stop_all()
	g.queue_free()
	await process_frame
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)

func _legacy_card(reward: String) -> void:
	var tip := false
	var clue := false
	for line in g.finds.current.panel.get_children():
		if line is Label:
			tip = tip or line.text==reward
			clue = clue or line.text.ends_with("His portrait belongs in the east gallery.")
			t.check(not line.text.contains("The extra bag slot stays with you."),"no campaign slot in standalone")
	t.check(tip and clue,"standalone keeps "+reward+" and gallery clue")

func _test() -> void:
	var key := g.lost_key
	var state := _state()
	_press(KEY_I)
	t.check(not key.clue.visible and g.playing and state == _state(),"I gated before motor")
	g.tour.cash = g.tour.cost()
	_press(KEY_B)
	g._buy_motor()
	if not t.check(g.playing and g.tour.motor == 1,"first motor installed at station"):
		return
	state = _state()
	_press(KEY_I)
	t.check(key.clue.is_visible_in_tree() and not key.model.visible and not key.hint.visible,"glint only")
	var glint := key.clue
	var children := key.get_child_count()
	_ticks(180)
	_press(KEY_I)
	t.check(key.clue == glint and children == key.get_child_count() and key.clue_time == 0.0,"I refreshes one glint")
	_ticks(120)
	_press(KEY_ESCAPE)
	var age := key.clue_time
	_ticks(600)
	_press(KEY_I)
	t.check(not g.playing and age > 1.9 and age == key.clue_time and glint.visible,"pause freezes glint and ignores I")
	_press(KEY_ESCAPE)
	_ticks(414)
	t.check(g.playing and glint.is_visible_in_tree(),"visible at 8.9 active seconds")
	_ticks(12)
	t.check(not glint.visible and not key.visible,"expired by 9.1 active seconds")
	t.check(state == _state() and not g.finds.current,"requests preserve field, progression and player")
	_press(KEY_I)
	t.check(glint.is_visible_in_tree(),"request again after expiry")
	var site := key.site
	g.eye.position = Vector3(site.x+0.05,3.2,site.y+0.05)
	g.eye.rotation = Vector3(-PI/2,0,0)
	for i in 100:
		if not g.field.remaining[key.cell] or not g._sweep(false):
			break
	var cash := g.tour.cash
	_ticks(1)
	if not t.check(g.field.lost_key and not glint.visible and g.finds.current and g.tour.cash == cash+key.value,"claim replaces glint and pays once"):
		return
	_legacy_card("+$25 tip")
	g.finds.current.dismiss()
	state = _state()
	_press(KEY_I)
	if not t.check(g.finds.current != null and not g.playing and not glint.visible,"I replays inspection after claim"):
		return
	_legacy_card("Tip already paid")
	g.finds.current.dismiss()
	t.check(g.playing and state == _state(),"replay grants nothing")
	g.tour.stage = 1
	g.tour.bin = 0
	g.tour.removed = 0
	g.tour.saved_field = {}
	g._load_stage()
	state = _state()
	_press(KEY_I)
	t.check(g.playing and g.tour.motor == 1 and g.lost_key != key and not g.lost_key.clue.visible
		and not g.finds.current and state == _state(),"Winter Garden has no Room 101 clue")
