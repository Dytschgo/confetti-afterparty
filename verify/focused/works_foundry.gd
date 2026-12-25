extends SceneTree
## Isolated source fixture for the optional Ember Foundry activities.
## It drives each site only through
## the public arcade API with synthetic key events handed to handle(), never
## desktop input, and touches no save, profile, wallet or hall.
const Fixture = preload("res://verify/focused/fixture.gd")
const Arcade = preload("res://game/scale/activities/foundry/arcade.gd")
const Trials = preload("res://game/scale/activities/foundry/trials.gd")
const DT := 1.0/60.0
## Quarter turns that open the designed route, by tile index.
const ROUTE := {0:0, 1:1, 2:2, 7:0, 12:0, 13:1, 14:1}
var t := Fixture.new("works-foundry")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _key(a: Arcade, code: Key, down: bool) -> bool:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	return a.handle(event)

func _tap(a: Arcade, code: Key) -> bool:
	var exit := _key(a,code,true)
	_key(a,code,false)
	return exit

func _open(site: int, replay := false, low := false, reduced := false) -> Arcade:
	var a := Arcade.new()
	a.position = Vector3(4000,-300,4000)
	root.add_child(a)
	a.setup(site,replay,low,reduced)
	return a

## Ticks and counts how many ticks reported the win.
func _tick(a: Arcade, frames: int) -> int:
	var wins := 0
	for i in frames:
		if a.advance(DT):
			wins += 1
	return wins

func _run() -> void:
	_contract()
	_glassworks()
	_sun_press()
	_crane_bay()
	_presets()
	t.finish(self)

func _contract() -> void:
	var before := root.get_child_count()
	for site in 3:
		var a := _open(site)
		t.check(root.get_child_count() == before+1,"site %d adds only its own node" % site)
		var camera := a.get_viewport().get_camera_3d()
		t.check(camera != null and a.is_ancestor_of(camera) and camera.current,"site %d owns the current camera" % site)
		var layers := a.find_children("*","CanvasLayer",true,false)
		t.check(layers.size() == 1 and (layers[0] as CanvasLayer).layer == 11 and layers[0].get_parent() == a,"site %d owns CanvasLayer 11" % site)
		t.check(_tick(a,30) == 0 and not a.game.won,"site %d starts unwon" % site)
		t.check(not _tap(a,KEY_E) and not _tap(a,KEY_ENTER),"site %d E and Enter do not exit before the win" % site)
		t.check(_tap(a,KEY_ESCAPE),"site %d Escape asks to leave" % site)
		t.check(not a.screen.status_text().is_empty() and not a.screen.action_text().is_empty(),"site %d shows status and controls" % site)
		a.free()
	t.check(root.get_child_count() == before,"closing leaves the tree as found")

func _goto(a: Arcade, cell: Vector2i) -> void:
	for i in 12:
		var c := a.game.cursor
		if c == cell:
			return
		if c.x < cell.x:
			_tap(a,KEY_D)
		elif c.x > cell.x:
			_tap(a,KEY_A)
		elif c.y < cell.y:
			_tap(a,KEY_S)
		else:
			_tap(a,KEY_W)

func _glassworks() -> void:
	var a := _open(Trials.Site.GLASS)
	var g := a.game
	t.check(not g.open and g.blocked == 0,"the opening board is not yet solved and marks the first tile")
	_tap(a,KEY_F)
	t.check(g.busy(),"F pours")
	var turns := g.turns.duplicate()
	_tap(a,KEY_SPACE)
	t.check(g.turns == turns,"channels cannot turn while glass is flowing")
	_tick(a,int((Trials.COOL_TIME+2.0)/DT))
	t.check(g.misses == 1 and not g.won and not g.busy() and g.cast == 0.0,"a blocked pour cools, drains and costs nothing")
	for index: int in ROUTE:
		_goto(a,Vector2i(index%Trials.COLS,index/Trials.COLS))
		for k in 4:
			if Trials.tile_mask(g.kind_at(index),g.turns[index]) == Trials.tile_mask(g.kind_at(index),int(ROUTE[index])):
				break
			_tap(a,KEY_SPACE)
	t.check(g.open and g.channel.size() == 7,"the designed route reaches the mould")
	_tap(a,KEY_F)
	var wins := _tick(a,int(6.0/DT))
	t.check(g.won and wins == 1 and g.cast == 1.0,"the cast fills the mould and reports one win")
	t.check(_tick(a,30) == 0,"the win is not reported twice")
	t.check(not _tap(a,KEY_SPACE) and _tap(a,KEY_E),"E returns after the win")
	a.free()

func _sun_press() -> void:
	var a := _open(Trials.Site.PRESS)
	var g := a.game
	# Two deliberate misses switch on the slower, wider assist.
	for miss in 2:
		for i in 400:
			if not g.in_window() and g.strike <= 0.0 and absf(g.nearest().y) > 0.6:
				break
			a.advance(DT)
		_tap(a,KEY_SPACE)
		_tick(a,int(Trials.STRIKE_TIME/DT)+2)
	t.check(g.misses == 2 and g.score == 0 and g.assist,"two misses keep progress and slow the turntable")
	var wins := 0
	for i in 4000:
		if g.won:
			break
		if g.in_window() and g.strike <= 0.0:
			_tap(a,KEY_SPACE)
		if a.advance(DT):
			wins += 1
	wins += _tick(a,30)
	t.check(g.won and g.score == Trials.SEAMS and wins == 1,"four timed strikes forge the frame, the input win reports once")
	t.check(_tap(a,KEY_ENTER),"Enter returns after the win")
	a.free()

func _hold(a: Arcade, code: Key, frames: int) -> void:
	_key(a,code,true)
	_tick(a,frames)
	_key(a,code,false)

## Brings the hook within reach of x with short nudges and lets it settle.
func _travel(a: Arcade, x: float, tolerance: float) -> bool:
	var g := a.game
	for i in 80:
		var dx := x-g.hook().x
		if absf(dx) <= tolerance and g.tip_speed() < 0.15 and absf(g.trolley_v) < 0.05:
			return true
		var code := KEY_D if dx > 0.0 else KEY_A
		if absf(dx) > 0.9:
			_hold(a,code,6)
		elif absf(dx) > tolerance:
			_hold(a,code,2)
		_tick(a,40)
	return false

func _lower(a: Arcade, until: Callable) -> void:
	_key(a,KEY_S,true)
	for i in 400:
		if until.call():
			break
		a.advance(DT)
	_key(a,KEY_S,false)

func _crane_bay() -> void:
	var a := _open(Trials.Site.CRANE)
	var g := a.game
	_tap(a,KEY_SPACE)
	t.check(not g.carrying,"the magnet will not lift from a distance")
	t.check(_travel(a,g.disc.x,0.2),"the trolley reaches the rack")
	_lower(a,func() -> bool: return g.magnet_gap() <= 0.05)
	_tap(a,KEY_SPACE)
	t.check(g.carrying and g.lifted,"the magnet lifts the disc from the rack")
	_hold(a,KEY_W,int(2.5/DT))
	t.check(_travel(a,Trials.SEAT.x,0.15),"the load is carried over the ring")
	_tap(a,KEY_SPACE)
	t.check(g.carrying and g.drop_height() > Trials.RELEASE_HEIGHT,"a high release is refused, the disc stays held")
	_lower(a,func() -> bool: return g.drop_height() <= 0.2)
	_tick(a,90)
	t.check(g.tip_speed() <= Trials.SETTLED and g.aligned(),"the load settles over the ring")
	t.check(not _tap(a,KEY_SPACE),"the winning release does not itself ask to leave")
	var wins := _tick(a,60)
	t.check(g.won and g.seated and wins == 1,"seating the disc lights the Sunfire and reports once")
	t.check(_tap(a,KEY_E),"E returns after the win")
	a.free()
	# Setting the disc down off the ring is harmless and it can be lifted again.
	a = _open(Trials.Site.CRANE)
	g = a.game
	_travel(a,g.disc.x,0.2)
	_lower(a,func() -> bool: return g.magnet_gap() <= 0.05)
	_tap(a,KEY_SPACE)
	_hold(a,KEY_W,int(2.0/DT))
	_travel(a,0.0,0.2)
	_lower(a,func() -> bool: return g.drop_height() <= 0.2)
	_tick(a,60)
	_tap(a,KEY_SPACE)
	t.check(not g.carrying and not g.won and is_equal_approx(g.disc.y,Trials.FLOOR),"a disc set down on the quay rests on the floor")
	_lower(a,func() -> bool: return g.magnet_gap() <= 0.05)
	_tap(a,KEY_SPACE)
	t.check(g.carrying,"it can be lifted again")
	a.free()

func _presets() -> void:
	for site in 3:
		for preset in [[false,true,false],[true,false,true],[true,true,true]]:
			var a := _open(site,bool(preset[0]),bool(preset[1]),bool(preset[2]))
			_tick(a,20)
			t.check(not a.game.won and a.get_viewport().get_camera_3d().get_parent().get_parent() == a,"site %d builds with replay %s, low %s, reduced %s" % [site,preset[0],preset[1],preset[2]])
			if bool(preset[0]):
				t.check(a.screen.accessibility_name.contains("no new reward"),"site %d replay copy is honest" % site)
			a.free()
