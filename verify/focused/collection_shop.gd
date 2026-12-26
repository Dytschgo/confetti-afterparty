extends SceneTree
## The shop with the collection kit, in memory only. The fixture plays the host:
## it buys with the kit after each purchase signal and calls refresh().
## Legacy behaviour stays covered by verify/focused/campaign_shop.gd.
const Fixture = preload("res://verify/focused/fixture.gd")
const Fit = preload("res://verify/ui_fit.gd")
const Shop = preload("res://ui/campaign_shop.gd")
const Journey = Shop.Journey
const Kit = Journey.Kit
const P = Shop.P
var t := Fixture.new("collection-shop")
var shop := Shop.new()
var requested := ""
var exits := 0


func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()


func _button(id: String) -> Button:
	return shop.find_child(id,true,false) as Button


# A row's figures: detail, loads, tier, price or status.
func _text(id: String, node: String) -> String:
	return str(shop.fact(id.trim_prefix("Buy_"))[node.to_lower()])


func _said() -> String:
	return shop._receipt.text if shop._receipt.visible else ""


func _press(id: String) -> void:
	var b := _button(id)
	b.grab_focus()
	b.pressed.emit()


# Host side of one click: dispatch, buy if the kit agrees, refresh.
func _buy(id: String) -> bool:
	requested = ""
	_press(id)
	var ok := requested==id.trim_prefix("Buy_") and shop._journey.kit.buy(requested)
	shop.refresh()
	return ok


func _key(code: Key) -> void:
	for down: bool in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)


func _journey(collection: bool, cash: int) -> Journey:
	var j := Journey.new()
	j.collection = collection
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819,"")
	j.kit = Kit.new(collection)
	j.tour.kit = j.kit
	j.tour.upgrades = j.kit.levels
	j.drives_paced = false
	j.current = 0
	j.kit.cash = cash
	return j


# Independent of the shop: whole loads to finish the floor, held bag included.
static func _need(left: int, held: int, slots: int) -> int:
	return 0 if left+held==0 else ceili(float(left+held)/slots)


func _visible_rows() -> Array[Button]:
	var rows: Array[Button] = []
	for b: Button in shop.find_children("Buy_*","Button",true,false):
		if b.is_visible_in_tree():
			rows.append(b)
	rows.sort_custom(func(a: Button, b: Button): return a.position.y<b.position.y)
	return rows


func _ids() -> Array:
	return _visible_rows().map(func(b: Button): return b.name.trim_prefix("Buy_"))


func _layout(tag: String) -> void:
	var issues := Array(Fit.faults(shop,shop._shell,Shop.STRIP))
	var seen: Array[Button] = []
	for b: Button in shop.find_children("*","Button",true,false):
		if not b.is_visible_in_tree() or b.focus_mode==Control.FOCUS_NONE:
			continue
		seen.append(b)
		for path in [b.focus_next,b.focus_previous,b.focus_neighbor_top,b.focus_neighbor_bottom,b.focus_neighbor_left,b.focus_neighbor_right]:
			if path.is_empty() or not b.get_node(path).is_visible_in_tree():
				issues.append(b.name+" focus")
	for b in _visible_rows():
		if b.get_node("Name").get_theme_font_size("font_size")<16 or b.get_node("Price").get_theme_font_size("font_size")<16:
			issues.append(b.name+" text below 16 px")
	for l: Label in [shop._note,shop._receipt]+shop._captions:
		if l.is_visible_in_tree() and l.get_theme_font_size("font_size")<12:
			issues.append("%s below 12 px: %s"%[l.name,l.text])
	var tab := _button("SuppliesTab")
	for i in seen.size():
		var next := tab.get_node(tab.focus_next) as Button
		if next.get_node(next.focus_previous)!=tab:
			issues.append("broken reverse Tab "+tab.name)
		seen.erase(tab)
		tab = next
	if tab!=_button("SuppliesTab") or not seen.is_empty():
		issues.append("Tab skips a control")
	t.check(issues.is_empty(),tag+" fit and focus "+str(issues))


func _legacy_unchanged() -> void:
	var j := _journey(false,500)
	j.kit.levels.vacuum = 1
	shop.open_shop(j)
	await process_frame
	t.check(_ids()==Shop.SUPPLY_ROWS,"legacy kit keeps its eight rows and order: "+str(_ids()))
	t.check(not _button("Buy_pull").visible and not _button("Buy_reach").visible and _text("Buy_bag","Loads").is_empty(),
			"legacy kit never shows pull, reach or loads")
	_layout("legacy")
	t.check(_text("Buy_bag","Detail").ends_with(" pieces") and _text("Buy_bag","Price")==P.money(j.kit.price("bag")),"legacy bag line: "+_text("Buy_bag","Detail"))
	shop.close_shop()


func _by_hand() -> void:
	var j := _journey(true,30)
	var k := j.kit
	var left := int(Journey.TOTALS[0])
	j.hotel.fields[0].left = left
	shop.open_shop(j)
	await process_frame
	t.check(_button("Buy_vacuum").has_focus(),"no vac yet: the vac has focus")
	t.check(_ids()==["vacuum"]+Shop.COLLECTION_ROWS,"one list holds the vac and every upgrade: "+str(_ids()))
	_layout("before vacuum")
	_button("Buy_vacuum").grab_focus()
	t.check(not k.requires_vacuum("bag") and _text("Buy_bag","Status")=="Ready" and _text("Buy_bag","Price")=="$30",
			"Roomy Bag I is buyable by hand for $30")
	t.check(_text("Buy_bag","Detail").begins_with("Base %s › %s"%[P.count(k.base_slots()),P.count(100)]),"base storage 18 › 100: "+_text("Buy_bag","Detail"))
	t.check(_text("Buy_motor","Status")=="Needs vacuum" and _text("Buy_pull","Status")=="Needs vacuum","machine lines still need the vac")
	var now := k.capacity()
	var holds := _text("Buy_bag","Loads")
	var next := int(holds.get_slice(" › ",1).get_slice("  ·  ",0).replace(",",""))
	t.check(holds.begins_with("Holds %s › "%P.count(now)) and holds.contains("%s › %s loads left here"%[P.count(_need(left,0,now)),P.count(_need(left,0,next))]),
			"loads at current and next size for %d pieces: %s"%[left,holds])
	t.check(_button("Buy_bag").accessibility_name.contains(holds),"loads are spoken with the bag row")
	_layout("by hand")
	t.check(_buy("Buy_bag"),"host fits Roomy Bag I")
	t.check(shop.visible and _button("Buy_bag").has_focus() and _said()=="Roomy Bag 1  −$30","shop stays open on the bag, named receipt: "+_said())
	t.check(k.capacity()==next,"preview %d matches the fitted bag %d"%[next,k.capacity()])
	t.check(_text("Buy_bag","Price")==P.money(k.price("bag")) and _text("Buy_bag","Tier").ends_with("1 › 2 of 14"),"next tier and price at once: "+_text("Buy_bag","Tier"))
	# Refusal: no receipt, no focus move, no charge.
	var cash := k.cash
	t.check(not _buy("Buy_bag"),"host refuses Roomy Bag II at $0")
	t.check(_said()==_text("Buy_bag","Status") and k.cash==cash and _button("Buy_bag").has_focus() and _text("Buy_bag","Status")==("Need "+P.money(k.price("bag"))),
			"refusal says what is missing: "+_text("Buy_bag","Status"))
	# Held paper counts in both load figures and in the pending header.
	j.hotel.fields[0].left = left-40
	t.check(k.deposit(40),"40 pieces in hand")
	shop.refresh()
	now = k.capacity()
	holds = _text("Buy_bag","Loads")
	next = int(holds.get_slice(" › ",1).get_slice("  ·  ",0).replace(",",""))
	t.check(holds.contains("%s › %s loads left here"%[P.count(_need(left-40,40,now)),P.count(_need(left-40,40,next))]),"held bag counted: "+holds)
	t.check(_text("Buy_bag","Status").begins_with("Short ") or _text("Buy_bag","Status")=="Unload first","pending sale is assumed: "+_text("Buy_bag","Status"))
	t.check(shop._pending.text=="+%s in the bag"%P.money(k.pending()),"pending header")
	_layout("by hand, held")
	# Clear room, empty bag.
	k.donate(40)
	j.hotel.fields[0].left = 0
	shop.refresh()
	var upcoming := _text("Buy_bag","Loads")
	t.check(upcoming.ends_with("  ·  After Hours 14 › 3 loads") and not upcoming.contains("clear"),
		"cleared lobby names only the upcoming club in the estimate")
	j.visited=3
	shop.refresh()
	t.check(_text("Buy_bag","Loads").ends_with("room clear"),"no full-room estimate on returns")
	shop.close_shop()


func _next_room() -> void:
	var j := _journey(true,750000)
	var k := j.kit
	k.items = {"skate":true}
	j.current = 1
	j.visited = 3
	j.hotel.fields[1].left = 0
	for level: int in [3,4,5]:
		k.levels.bag = level
		shop.open_shop(j)
		await process_frame
		var text := _text("Buy_bag","Loads")
		var loads: String = ["20 › 7","7 › 4","4 › 3"][level-3]
		t.check(text.ends_with("  ·  Ballroom "+loads+" loads") and not text.contains("clear"),
			"ballroom preparation "+text)
		_layout("cleared club "+str(level))
		shop.close_shop()
	j.current = 2
	j.visited = 7
	k.levels.bag = 7
	k.items.key101 = true
	j.tour.removed = 900062
	shop.open_shop(j)
	await process_frame
	var label := _text("Buy_bag","Loads")
	t.check(label.ends_with("1 here  ·  Winter 4 › 3 loads") and _button("Buy_bag").accessibility_name.contains("800,016 › 1,000,016"),"exact Winter estimate "+label)
	_layout("one trip left")
	k.deposit(12)
	shop.refresh()
	t.check(not _text("Buy_bag","Loads").contains("Winter"),"no future estimate with held pieces")
	k.unload()
	j.visited |= 8
	shop.refresh()
	t.check(_text("Buy_bag","Loads").ends_with("1 load left here"),"no estimate after a visit")
	j.tour.removed = 0
	shop.refresh()
	t.check(_text("Buy_bag","Loads").ends_with("2 › 1 load left here"),"one load after purchase")
	k.levels.bag = 14
	shop.refresh()
	_button("Buy_bag").grab_focus()
	t.check(_text("Buy_bag","Price")=="Max" and _text("Buy_bag","Status").is_empty() and shop._buy.disabled,"a full bag line sells nothing")
	k.levels.bag = 8
	shop.refresh()
	t.check(_text("Buy_bag","Status")=="Ready" and not shop._buy.disabled,"priced row restores its status")
	shop.close_shop()


func _storage_stays() -> void:
	var j := _journey(true,108)
	var k := j.kit
	k.levels.bag = 2
	shop.open_shop(j)
	await process_frame
	var cap := k.capacity()
	t.check(shop._stats[1].get_meta("plain")==P.count(cap) and shop._captions[1].text=="Bag","the vac shows the live bag: "+shop._stats[1].get_meta("plain"))
	t.check(_buy("Buy_vacuum") and k.capacity()==cap,"Lobby Vac leaves storage at "+P.count(cap))
	k.cash = 160
	shop.refresh()
	t.check(_text("Buy_motor","Detail").ends_with("bag unchanged"),"motor row says storage stays: "+_text("Buy_motor","Detail"))
	t.check(_buy("Buy_motor") and k.capacity()==cap and _button("Buy_motor").has_focus(),"Motor I leaves storage at "+P.count(cap))
	t.check(k.claim_service(true) and k.capacity()==cap,"service leaves storage at "+P.count(cap))
	shop.refresh()
	var status := _text("Buy_motor","Status")
	t.check(j.drive_gate().is_empty() and (status in ["Ready","Unload first"] or status.begins_with("Need ") or status.begins_with("Short ")),
			"unpaced drives: Motor status is about money only: "+status)
	shop.close_shop()


# The hotel's service pays back the first motors. That money points at the bag.
func _refund_points_at_bag() -> void:
	var j := _journey(true,1000)
	var k := j.kit
	k.levels.vacuum = 1
	k.levels.motor = 2
	k.levels.bag = 2
	for field in j.hotel.fields:
		field.left = 0
	j.current = 2
	shop.open_shop(j)
	await process_frame
	_press("Buy_service")
	t.check(requested == "service" and k.claim_service(true),"the service is asked for and fitted")
	shop.refresh()
	await process_frame
	t.check(k.capacity() < 50000 and _button("Buy_bag").has_focus(),"with %d slots the refund points at the bag" % k.capacity())
	shop.close_shop()


func _pull_and_rhythm() -> void:
	var stock := _journey(true,1000)
	stock.kit.levels.vacuum = 1
	shop.open_shop(stock)
	await process_frame
	t.check(_text("Buy_pull","Detail").begins_with("6 › 6.6 avg per pulse"), "first pull upgrade shows its fractional benefit")
	shop.close_shop()
	var j := _journey(true,10000)
	var k := j.kit
	k.levels.vacuum = 1
	k.levels.motor = 1
	shop.open_shop(j)
	await process_frame
	var power := k.power()
	var cadence := k.cadence()
	var line := _text("Buy_pull","Detail")
	t.check(line.contains(" per pulse") and line.contains("intake"),"pull row names power and intake: "+line)
	var shown := float(line.get_slice(" › ",1).get_slice(" ",0).replace(",",""))
	t.check(_buy("Buy_pull") and is_equal_approx(k.mean_power_hundredths()/100.0,shown) and k.power()>power and is_equal_approx(k.cadence(),cadence),"Pull Power raises pulse power only: %d › %d"%[power,k.power()])
	t.check(_button("Buy_pull").has_focus() and _said().begins_with(shop._label_of("pull")+" 1  −$"),"pull receipt")
	t.check(shop._label_of("pull")!="pull" and shop._label_of("reach")!="reach","pull and reach have readable names")
	line = _text("Buy_speed","Detail")
	t.check(line.contains("ms per pulse") and not line.contains("pieces"),"Fast Motor row is rhythm only: "+line)
	power = k.power()
	t.check(_buy("Buy_speed") and k.power()==power and k.cadence()<cadence,"Fast Motor raises frequency only")
	t.check(_text("Buy_reach","Detail").ends_with(" m direct reach"),"reach line: "+_text("Buy_reach","Detail"))
	var walk := _text("Buy_walk","Detail")
	var after := walk.get_slice(" › ",1).get_slice(" ",0)
	t.check(_buy("Buy_walk") and "%.2f"%k.walk_mps()==after,"Quick Step preview %s is the fitted speed %.2f"%[after,k.walk_mps()])
	# The keyboard reaches every row in the order shown, then the way out.
	_button("Buy_motor").grab_focus()
	_key(KEY_DOWN)
	t.check(_button("Buy_pull").has_focus(),"down from Motor reaches Pull Power")
	_button("Buy_motor").grab_focus()
	var cash := k.cash
	for id: String in Shop.COLLECTION_ROWS.slice(1):
		_key(KEY_TAB)
		t.check(_button("Buy_"+id).has_focus() and shop._name.text==shop.fact(id).title,"Tab shows "+id)
	_key(KEY_TAB)
	t.check(shop._buy.has_focus() and shop._name.text==shop.fact("tips").title,"the buy button follows and keeps the last row")
	_key(KEY_TAB)
	t.check(_button("ShopBack").has_focus() and k.cash==cash,"then the close button; looking is free")
	_layout("funded")
	shop.close_shop()


func _easy_empty() -> void:
	var j := _journey(true,37000000)
	var k := j.kit
	k.levels.vacuum = 1
	shop.open_shop(j)
	await process_frame
	var times: Array[String] = ["2.80","2.20","1.80","1.40","1.10","0.80"]
	for tier in 7:
		var expected := "Instant unload  ·  then +50% pull for 12 s"
		if tier<6:
			var suffix := " s › instant" if tier==5 else " › "+times[tier+1]+" s"
			expected = "Unload "+times[tier]+suffix+"  ·  then +50% pull for "+str(2*tier)+" › "+str(2*tier+2)+" s"
		for room in [0,1,2,4,10]:
			j.current = room
			shop.refresh()
			var line := _text("Buy_empty","Detail")
			t.check(line==expected,"Easy Empty %d in room %d: %s"%[tier,room,line])
		_layout("Easy Empty "+str(tier))
		if tier<6:
			t.check(_buy("Buy_empty") and k.level("empty")==tier+1,"paid Easy Empty tier "+str(tier+1))
	shop.close_shop()


func _bonuses_and_limits() -> void:
	var j := _journey(true,0)
	var k := j.kit
	k.levels.vacuum = 1
	k.items = {"skate":true,"key101":true,"key102":true}
	shop.open_shop(j)
	await process_frame
	var line := _text("Buy_bag","Detail")
	t.check(line.contains("+15 Skate") and line.contains("+2 keys") and k.wall_slots()==17,"Skate and keys listed separately: "+line)
	# Late draft: nine-digit prices and capacities still fit at 12 px or more.
	for id: String in Shop.COLLECTION_ROWS:
		k.levels[id] = maxi(0,k.max_level(id)-1)
	shop.refresh()
	_layout("late draft")
	k.levels.bag = k.max_level("bag")
	shop.refresh()
	t.check(_text("Buy_bag","Price")=="Max" and _text("Buy_bag","Status")=="" and not _text("Buy_bag","Loads").get_slice("  ·  ",0).contains("›")
			and _text("Buy_bag","Tier").ends_with("14 of 14"),"maxed bag offers nothing: "+_text("Buy_bag","Loads"))
	_layout("max bag")
	_press("AbilitiesTab")
	_layout("collection abilities")
	t.check(_text("Buy_overdrive","Detail").contains(" s on  ·  ") and _text("Buy_magnet","Detail").contains(" m radius"),
			"C and X show strength, time on and rest: "+_text("Buy_overdrive","Detail"))
	for id: String in ["shock","overdrive","magnet"]:
		k.levels[id] = 1
	k.levels.find = 1
	shop.refresh()
	t.check(["shock","overdrive","magnet","find"].map(func(id): return _text("Buy_"+id,"Key"))==["Q","C","X","F"],"Q C X sockets and F unchanged")
	_press("ShopBack")
	t.check(exits==1,"Back asks the host to close")
	shop.close_shop()


func _run() -> void:
	var host := Control.new()
	root.add_child(host)
	host.size = Vector2(1280,720)
	host.add_child(shop)
	shop.purchase.connect(func(id: String): requested = id)
	shop.closed.connect(func(): exits += 1)
	await _legacy_unchanged()
	await _by_hand()
	await _next_room()
	await _storage_stays()
	await _refund_points_at_bag()
	await _pull_and_rhythm()
	await _easy_empty()
	await _bonuses_and_limits()
	t.check(not shop.visible,"closed")
	host.free()
	t.finish(self)
