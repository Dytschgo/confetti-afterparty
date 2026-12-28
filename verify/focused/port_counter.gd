extends SceneTree
const Counter = preload("res://ui/port_counter.gd")
const Journey = Counter.Journey
const Ship = Counter.Ship
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("port-counter")
var panel := Counter.new()
var events := []
var j := Journey.new()


func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()


func _key(code: Key) -> void:
	for down: bool in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)


func _layout(tag: String) -> void:
	var issues := []
	var bounds := Rect2(0,0,1280,720)
	for b: Button in panel.find_children("*","Button",true,false):
		if not bounds.encloses(b.get_global_rect()):
			issues.append(b.name)
		if b.focus_mode==Control.FOCUS_ALL and not b.get_node(b.focus_next).is_visible_in_tree():
			issues.append(b.name+" focus")
	if panel._donate.get_global_rect().intersects(panel._back.get_global_rect()):
		issues.append("overlap")
	for l: Label in panel.find_children("*","Label",true,false):
		var wide := l.get_theme_font("font").get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,l.get_theme_font_size("font_size")).x
		if not bounds.encloses(l.get_global_rect()) or wide>l.size.x:
			issues.append(l.text)
	t.check(issues.is_empty(),tag+" fits and links the focus "+str(issues))


## Lets the bar run up and the page ask to go on.
func _run_up() -> void:
	for i in 40:
		panel._process(0.05)


func _run() -> void:
	var host := Control.new()
	root.add_child(host)
	host.size = Vector2(1280,720)
	host.add_child(panel)
	panel.action.connect(func(id, value): events.append([id,value]))
	j.current = 4
	var ship := Ship.new()
	var k := j.kit
	k.levels.vacuum = 1
	k.levels.motor = 6
	panel.open_counter(j)
	await process_frame
	t.check(panel._back.has_focus() and panel._donate.disabled and panel._donate.text=="Bag empty","an empty bag always has a way out")
	_layout("empty")
	_key(KEY_ENTER)
	t.check(events==[["resume",null]],"leave without giving")
	panel.close_counter()
	events.clear()
	t.check(k.deposit_hotel(18,1),"hotel scraps")
	panel.open_counter(j)
	panel._donate.pressed.emit()
	t.check(panel._donate.disabled and events.is_empty(),"hotel scraps are not freight")
	t.check(k.deposit(320000),"add earned freight")
	panel.open_counter(j)
	_layout("a load")
	var wallet := k.snapshot()
	t.check(panel._donate.has_focus() and panel._donate.text=="Donate 320,000" and panel._figure.text=="0 / 500,000","one button names the load")
	t.check(panel.find_children("*","Button",true,false).size()==2,"one choice and the way out")
	_key(KEY_ENTER)
	panel._donate.pressed.emit()
	t.check(events==[["donate",320000]] and k.snapshot()==wallet and not j.donated,"a single request, and the page changes nothing itself")
	t.check(j.contribute(ship,320000)==320000 and k.cash==0 and k.hotel_count==18 and not j.ship_award,"the host keeps hotel stock and pays nothing")
	events.clear()
	panel.loaded(320000)
	t.check(panel._shown==0.0 and panel._donate.disabled,"the bar starts where it was")
	_run_up()
	t.check(events==[["resume",null]] and panel._figure.text=="320,000 / 500,000","it runs up to the new load, then play goes on")
	panel.close_counter()
	events.clear()
	t.check(k.deposit(600000),"a larger bag")
	panel.open_counter(j)
	t.check(panel._limit==180000 and panel._donate.text=="Donate 180,000","never more than the ship still needs")
	t.check(k.deposit(1),"the bag changed meanwhile")
	panel._donate.pressed.emit()
	t.check(not events,"a stale figure is not sent")
	panel.open_counter(j)
	panel._donate.pressed.emit()
	t.check(events==[["donate",180000]] and j.contribute(ship,180000)==180000 and j.ship_award and not j.contribute(ship,1),"one award at capacity")
	panel.loaded(180000)
	events.clear()
	panel.back()
	t.check(events==[["resume",null]],"Escape skips the picture")
	events.clear()
	panel.open_counter(j)
	_layout("complete")
	t.check(panel._donate.disabled and panel._donate.text=="Ship sailed" and panel._back.has_focus() and panel._figure.text=="500,000 / 500,000","a full ship takes no more")
	panel.close_counter()
	t.check(not panel.visible,"closed")
	ship.free()
	host.free()
	t.finish(self)
