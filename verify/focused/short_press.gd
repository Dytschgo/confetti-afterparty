extends "res://verify/focused/hand_only.gd"
## Preserve button edges that polling misses. The inherited guard requires a fresh
## absolute save directory, headless display and Dummy audio. No automatic physics.
func _initialize() -> void:
	super._initialize()
	t = Fixture.new("short-press")

## No frame passes here, so a menu is not laid out yet and all its buttons lie
## in the corner. Click beside them: at (0,0) this used to press Quit.
func _mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = Vector2(-900,-900)
	event.global_position = event.position
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _click() -> void:
	_mouse(true)
	_mouse(false)

func _aim(g) -> bool:
	if g.journey.current==2:
		g.eye.position = Vector3(4,1.64+g.field.footing(Vector2(4,-2)),-2)
		g.eye.rotation = Vector3(-1.1,0,0)
		return true
	var l = g.ledger
	var field = l.fields[l.room]
	for i in field.points.size():
		var p: Vector2 = field.points[i]
		if not field.alive[i] or absf(p.x)>=6 or absf(p.y)>=6 or g.venue.furniture_at(p+Vector2.DOWN*1.6,g.PLAYER_RADIUS):
			continue
		l.position = Vector3(p.x,0,p.y+1.6)
		l.pitch = -atan2(1.64,1.6)
		l.yaw = 0
		g.update_pose()
		if g.floor_aim().distance_to(p)<0.12:
			return true
	return false

func _trial(g, label: String, pieces: int) -> void:
	var j = g.journey
	var before: int = j.kit.count
	var prior: int = j.removed()
	if not t.check(_aim(g),label+" exposed target"):
		return
	_frame(g)
	for key in [KEY_ESCAPE,KEY_B]:
		_click()
		_tap(key)
		var page := "pause" if key==KEY_ESCAPE else "shop"
		t.check(g.pages.mode==page,label+" entered "+page)
		_click()
		_tap(key)
		_frame(g)
		t.check(g.pages.mode=="" and j.kit.count==before and j.removed()==prior,label+" "+page+" cancels queued press and ignores menu click")
	_click()
	t.check(not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and j.kit.count==before,label+" press and release before physics")
	_frame(g)
	t.check(_one_pull(j,j.kit.count-before,pieces) and j.removed()==prior+j.kit.count-before,label+" short press collects once")
	# Retarget live stock before the next tick. Two early clicks must not
	# bypass cooldown or replay when the next scheduled pull becomes due.
	var after: int = j.kit.count
	var removed: int = j.removed()
	t.check(_aim(g),label+" second target")
	_click()
	_click()
	_frame(g)
	t.check(j.kit.count==after,label+" no early second pull")
	for i in ceili(j.kit.cadence()/DT)+3:
		_frame(g)
	t.check(j.kit.count==after and j.removed()==removed,label+" no buffered repeat")
	_click()
	_frame(g)
	t.check(_one_pull(j,j.kit.count-after,pieces) and j.removed()==removed+j.kit.count-after,label+" new click productive after cooldown")
	for i in ceili(j.kit.cadence()/DT)+3:
		_frame(g)

	if j.current<2:
		t.check(_aim(g),label+" control target")
		after = j.kit.count
		_mouse(true)
		_frame(g)
		_mouse(false)
		t.check(_one_pull(j,j.kit.count-after,1),label+" control with LMB held for a tick")
		for i in ceili(j.kit.cadence()/DT)+3:
			_frame(g)

func _route() -> bool:
	var h = current_scene
	if not _choose(h.ui,"StartButton"):
		return false
	_trial(h,"Lobby",1)
	if not _cross(h):
		return false
	h.journey.earn("remote")
	h.journey.earn("skate")
	if not t.check(h.ledger.fan_on(),"stage settled lane"):
		return false
	_trial(h,"After Hours",1)
	if not _cross(h) or not await _arrive(HALL):
		return false
	var g = current_scene
	_trial(g,"Sunrise Ballroom",1)
	_tap(KEY_B)
	if not _choose(g.pages.shop,"Buy_vacuum"):
		return false
	_tap(KEY_B)
	_trial(g,"Sunrise Lobby Vac",6)
	return true

## A hand takes one to three pieces that lie together, a machine its full pull.
func _one_pull(j, took: int, pieces: int) -> bool:
	return took >= 1 and took <= j.kit.HANDFUL if j.current < 2 else took == pieces
