extends SceneTree
## The four locks of the Works, and what the paper is worth: every lock opens by
## key, mouse and controller, mashing opens none, the big bar counts workshops,
## and leaving without paper is said out loud first.
##   --headless --audio-driver Dummy --script res://verify/focused/works_locks.gd -- --save-dir=<new>
const Tests = preload("res://verify/focused/fixture.gd")
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const Lock = preload("res://game/factory/valley/lock.gd")
const Controls = preload("res://game/controls.gd")
const Hand = preload("res://verify/focused/lock_hand.gd")
const Mill = preload("res://game/factory/valley/mill.gd")
const DT := 1.0 / 60.0
var t := Tests.new("works-locks")
var v: Valley


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Controls.install(self)
	for wide in [false, true]:
		for kind in 4:
			_opens(kind, wide)
			_mashing(kind, wide)
	_bands()
	_open()
	var ways := ["key", "mouse", "pad", "key"]
	for i in 4:
		_arm(v.world.factories[i], ways[i], i + 1)
	_leaving()
	_paper()
	v.queue_free()
	await process_frame
	t.finish(self)


func _open() -> void:
	v = Valley.new()
	v.configure(0, true, false)
	root.add_child(v)
	v.set_physics_process(false)


## Presses, holds and lets go until open, or gives up after a minute.
func _play(lock: Lock, move: Callable) -> float:
	var clock := 0.0
	var down := false
	while lock.hits < 3 and clock < 60.0:
		var want: bool = move.call(clock)
		if want and not down:
			lock.press()
		elif down and not want:
			lock.release()
		down = want
		if lock.hits < 3:
			lock.tick(DT, down)
		clock += DT
	return clock


func _opens(kind: int, wide: bool) -> void:
	var lock := Lock.new(kind, wide)
	var hand := Hand.new()
	var took := _play(lock, func(_c: float) -> bool: return hand.wants(lock, DT))
	t.check(lock.hits == 3 and took < 9.0, "lock %d opens%s: %.1f s" % [kind, " with assisted timing" if wide else "", took])


## Holding on, and hammering the key, open nothing quickly.
func _mashing(kind: int, wide: bool) -> void:
	var held := Lock.new(kind, wide)
	_play(held, func(_c: float) -> bool: return true)
	t.check(held.hits < 3, "holding on does not open lock %d: %d" % [kind, held.hits])


func _bands() -> void:
	for kind in 4:
		var narrow := Lock.band(kind, false)
		var wide := Lock.band(kind, true)
		var lock := Lock.new(kind, false)
		t.check(kind == Lock.PACK or wide.y - wide.x > narrow.y - narrow.x, "assisted timing is wider on lock %d" % kind)
		var marks := 0
		for i in 40:
			marks += int(Lock.gold_mark(kind, i / 40.0, false))
		t.check(marks > 2 and marks < 20, "the brass face shows its gold on lock %d: %d of 40" % [kind, marks])
		t.check(lock.prompt().begins_with("E  ") and not lock.word().is_empty(), "lock %d says what to do" % kind)
	var turns := func(wide: bool) -> int:
		var lock := Lock.new(Lock.PACK, wide)
		var n := 0
		for i in 600:
			n += int(lock.tick(DT, false) == "tick")
		return n
	t.check(turns.call(true) < turns.call(false), "the assisted arm waits longer")
	var miss := Lock.new(Lock.ROLL)
	miss.press()
	t.check(miss.missed and miss.word() == "MISS" and miss.hits == 0, "a wrong tap is named and costs nothing")


func _press(way: String, down: bool) -> void:
	var event: InputEvent
	if way == "mouse":
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
	elif way == "pad":
		event = InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_A
	else:
		event = InputEventKey.new()
		event.physical_keycode = KEY_E
		event.keycode = KEY_E
	event.pressed = down
	Input.parse_input_event(event) if way == "pad" else v._input(event)
	if way == "pad":
		Input.flush_buffered_events()


func _goal(at: Vector3, wanted: String) -> void:
	v.player_pos = at
	v._update_hud()
	t.check(v.hud.panel.objective_label.text == wanted, "goal: %s, arrow: %s" % [v.hud.panel.objective_label.text, v.hud.destination])


func _arm(site: Mill, way: String, count: int) -> void:
	if count == 1:
		_goal(Valley.ARRIVAL, "Arm the Ribbon Roller Press   0/4")
		_goal(v.world.factories[2].position + v.world.factories[2].trunk_at, "Take the dynamite   0/4")
	v.player_pos = site.position + site.trunk_at
	v._interact()
	v.player_pos = site.position + site.core_at + Vector3(0, 0, 1.8)
	v._interact()
	t.check(v._dial == site.index and v._lock.hits == 0, "planting opens the lock of %s" % site.name)
	v._update_hud()
	t.check(v.hud.panel.objective_label.text == "%d/4 armed   ·   Open the lock on the core" % (count - 1) and v.hud.prompt == v._lock.prompt(), "one goal, and how: " + v.hud.prompt)
	var hand := Hand.new()
	var down := false
	var clock := 0.0
	while v._dial >= 0 and clock < 20.0:
		var want := hand.wants(v._lock, DT)
		if want != down:
			_press(way, want)
			down = want
		v._physics_process(DT)
		clock += DT
	_press(way, false)
	t.check(site.armed and v.armed == count, "%s opened by %s in %.1f s" % [site.name, way, clock])
	t.check(not v._suction, "the vacuum is off when the lock is done")
	v._update_hud()
	v.player_pos = Valley.ARRIVAL
	v._update_hud()
	t.check(count == 4 or v.hud.panel.objective_label.text.ends_with("   %d/4" % count), "the goal counts them: " + v.hud.panel.objective_label.text)


func _leaving() -> void:
	v.player_pos = Valley.Layout.SQUARE + Vector3(0, 0, 2.2)
	v._update_hud()
	t.check(v.shots() == 20 and v.hud.prompt.ends_with("Slam Master Detonator"), "the blasts alone give 20 shots: " + v.hud.prompt)
	v._interact()
	t.check(v.phase == "explore" and v._warned, "the first press only asks")
	v._update_hud()
	t.check(v.hud.panel.objective_label.text.begins_with("Fight now, or fetch more paper") and v.hud.prompt == "E  Fight with 20 shots", "in one place: " + v.hud.prompt)
	v.player_pos = Valley.Layout.STAND
	v._update_hud()
	v.player_pos = Valley.Layout.SQUARE + Vector3(0, 0, 2.2)
	v._interact()
	t.check(v.phase == "explore", "walking off takes the answer back")


func _paper() -> void:
	v.collected_confetti = 60_000_000
	v._interact()
	t.check(v.phase == "chain", "a second slam goes anyway")
	for i in 420:
		v._physics_process(DT)
		if v.phase == "sunset":
			break
	t.check(v.collected_confetti == 70_000_000 and v.shots() == 140, "the fight gets what was collected: %d" % v.collected_confetti)
	v.queue_free()
	_open()
	v.collected_confetti = 95_000_000
	v.armed = 4
	v.player_pos = Valley.Layout.SQUARE + Vector3(0, 0, 2.2)
	v._interact()
	t.check(v.phase == "chain", "with a full load nobody asks")
