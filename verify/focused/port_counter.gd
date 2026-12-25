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
	var buttons: Array[Button] = []
	for b: Button in panel.find_children("*","Button",true,false):
		if not b.is_visible_in_tree():
			continue
		for other in buttons:
			if b.get_global_rect().intersects(other.get_global_rect()):
				issues.append(b.name+" overlaps "+other.name)
		buttons.append(b)
		if not bounds.encloses(b.get_global_rect()):
			issues.append(b.name)
		if not b.disabled:
			for path in [b.focus_next,b.focus_previous]:
				if path.is_empty() or not b.get_node(path).is_visible_in_tree():
					issues.append(b.name+" focus")
	for l: Label in panel.find_children("*","Label",true,false):
		if l.is_visible_in_tree() and (not bounds.encloses(l.get_global_rect()) or not l.get_parent().get_global_rect().encloses(l.get_global_rect())):
			issues.append(l.text)
	t.check(issues.is_empty(),tag+" 720p bounds and focus "+str(issues))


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
	t.check(panel._back.has_focus() and panel._sell.disabled and panel._donate.disabled,"empty bag always has exit")
	_key(KEY_ENTER)
	t.check(events==[["resume",null]],"leave without making a choice")
	panel.close_counter()
	events.clear()
	t.check(k.deposit_hotel(18,1),"mixed hotel credit")
	panel.open_counter(j)
	t.check(panel._sell.has_focus() and panel._donate.disabled and panel._sale.get_node("Price").text=="$18","hotel cargo sale only")
	panel._donate.pressed.emit()
	t.check(events.is_empty() and not panel._review.visible,"hotel cannot be donated")
	t.check(k.deposit(600000),"add earned freight")
	panel.open_counter(j)
	_layout("mixed sale")
	var wallet := k.snapshot()
	t.check(panel._sale.get_node("Price").text=="$600,018" and panel._limit==Ship.GOAL,"real pending and remaining ship limit")
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	t.check(panel._cancel.has_focus() and not events and int(panel._amount.value)==500000,"keyboard opens review with safe default")
	_layout("review")
	_key(KEY_ENTER)
	t.check(panel._sell.has_focus() and not events and k.snapshot()==wallet,"cancel returns to ordinary sale")
	panel._donate.pressed.emit()
	panel.back()
	t.check(not events and panel._sell.has_focus(),"Escape during review is safe")
	panel._donate.pressed.emit()
	panel._amount.grab_focus()
	_key(KEY_LEFT)
	t.check(int(panel._amount.value)==499999,"keyboard can choose an exact amount")
	panel._amount.value = 320000
	_key(KEY_UP)
	_key(KEY_ENTER)
	panel._confirm.pressed.emit()
	t.check(events==[["donate",320000]] and k.snapshot()==wallet and not j.donated,"single integer request, no UI mutation")
	t.check(j.contribute(ship,320000)==320000 and k.cash==0 and k.hotel_count==18 and k.pending()==280018 and not j.ship_award,"host keeps hotel stock, pays zero for donated freight")
	panel.close_counter()
	events.clear()
	panel.open_counter(j)
	t.check(panel._limit==180000 and panel._shell.get_node("Manifest").text=="320,000 / 500,000","saved progress and bounded second load")
	panel._donate.pressed.emit()
	t.check(k.deposit(1),"simulate changed stock")
	panel._confirm.pressed.emit()
	t.check(not events,"stale confirmation cannot dispatch")
	panel.open_counter(j)
	panel._donate.pressed.emit()
	panel._amount.value = 179999
	panel._confirm.pressed.emit()
	t.check(events==[["donate",179999]] and j.contribute(ship,179999)==179999,"leave one piece")
	events.clear()
	panel.open_counter(j)
	t.check(panel._sale.get_node("Freight").text=="Up to 1 piece" and "1 piece for" in panel._donate.accessibility_name,
		"last donation uses singular label and spoken prompt")
	panel._donate.pressed.emit()
	t.check("1 piece for" in panel._confirm.accessibility_name and "1 piece" in panel._amount.accessibility_name
		and not "1 pieces" in panel._amount.accessibility_name, "one piece confirmation is singular")
	t.check(panel._cancel.has_focus() and not panel._amount.visible and panel._review.get_node("Amount").text=="1 piece","one piece review")
	_key(KEY_LEFT)
	_key(KEY_ENTER)
	t.check(events==[["donate",1]] and j.contribute(ship,1)==1 and j.ship_award and not j.contribute(ship,1),"one award at capacity")
	events.clear()
	panel.open_counter(j)
	_layout("complete")
	t.check(panel._donate.disabled and panel._sell.has_focus() and panel._shell.get_node("Award").text.contains(Ship.ACHIEVEMENT),"ship complete keeps normal sales")
	wallet = k.snapshot()
	_key(KEY_ENTER)
	panel._sell.pressed.emit()
	t.check(events==[["sell",null]] and k.snapshot()==wallet and k.unload()==100019,"unpaid remainder is still for sale once")
	panel.close_counter()
	t.check(not panel.visible,"closed")
	ship.free()
	host.free()
	t.finish(self)
