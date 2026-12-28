extends SceneTree
## In-memory shop fixtures only. The host owns every purchase and balance.
const Fixture = preload("res://verify/focused/fixture.gd")
const Fit = preload("res://verify/ui_fit.gd")
const Shop = preload("res://ui/campaign_shop.gd")
const Journey = Shop.Journey
const Kit = Journey.Kit
const Tour = Journey.Tour
const P = Shop.P
var t := Fixture.new("campaign-shop")

# Exercise the gate independently of which drives are paced. The motor-doors
# fixture follows the real campaign.
class PacedJourney extends "res://game/campaign/journey.gd":
	var test_gate := {}
	func drive_gate() -> Dictionary:
		return test_gate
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


func _press(id: String) -> void:
	var b := _button(id)
	b.grab_focus()
	b.pressed.emit()


func _key(code: Key) -> void:
	for down: bool in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)


func _status(id: String) -> String:
	return shop.fact(id).status


func _said() -> String:
	return shop._receipt.text if shop._receipt.visible else ""


func _price(id: String) -> String:
	return _button("Buy_"+id).get_node("Price").text


func _buy(k: Kit, id: String) -> bool:
	requested = ""
	_press("Buy_"+id)
	var ok := requested==id and k.buy(id)
	shop.refresh()
	return ok


# Every visible control fits, takes part in one Tab cycle and points onward.
func _layout(tag: String) -> void:
	var issues := Array(Fit.faults(shop,shop._shell,Shop.STRIP))
	var visible: Array[Button] = []
	for b: Button in shop.find_children("*","Button",true,false):
		if not b.is_visible_in_tree() or b.focus_mode==Control.FOCUS_NONE:
			continue
		visible.append(b)
		for path in [b.focus_next,b.focus_previous,b.focus_neighbor_top,b.focus_neighbor_bottom,b.focus_neighbor_left,b.focus_neighbor_right]:
			if path.is_empty() or not b.get_node(path).is_visible_in_tree():
				issues.append(b.name+" focus")
	var tab := _button("SuppliesTab")
	for i in visible.size():
		var next := tab.get_node(tab.focus_next) as Button
		if next.get_node(next.focus_previous)!=tab:
			issues.append("broken reverse Tab "+tab.name)
		visible.erase(tab)
		tab = next
	if tab!=_button("SuppliesTab") or not visible.is_empty():
		issues.append("Tab skips a control")
	t.check(issues.is_empty(),tag+" fit and focus "+str(issues))


func _fresh(cash := 0, kind = Journey) -> Journey:
	var j: Journey = kind.new()
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819,"")
	j.tour.kit = j.kit
	j.tour.upgrades = j.kit.levels
	j.kit.cash = cash
	return j


func _open(j: Journey, context := {}, suggest := false) -> void:
	shop.open_shop(j,context,suggest)
	await process_frame


# Nothing owned to everything owned, by keyboard, one price at a time.
func _whole_ladder() -> void:
	var j := _fresh(108)
	var k := j.kit
	var initial := k.snapshot()
	await _open(j)
	t.check(_button("Buy_vacuum").has_focus() and _price("vacuum")=="$108","the first machine is selected")
	t.check(not _button("Buy_service").visible and _status("motor")=="Needs vacuum" and _status("wide")=="Needs vacuum","early dependencies")
	t.check(shop._name.text=="Lobby Vac" and shop._buy.text=="Buy   $108" and _said().is_empty(),"the left side offers the machine")
	var before := {}
	for id: String in ["wide","speed","bag","motor"]:
		before[id] = shop.fact(id).detail
	_layout("stock")
	_button("Buy_motor").grab_focus()
	t.check(shop._name.text=="Motor" and _said()=="Needs vacuum" and shop._receipt.get_theme_color("font_color")==P.CORAL
			and shop._buy.theme_type_variation=="GhostButton","an item out of reach says why in coral")
	_button("Buy_vacuum").grab_focus()
	_key(KEY_UP)
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	t.check(_button("AbilitiesTab").has_focus() and _button("Buy_find").visible and not _button("Buy_wide").visible,"direction keys open Skills")
	t.check(not _button("Buy_annihilator"),"the classic journey has no plug-in skills")
	_key(KEY_TAB)
	t.check(_button("Buy_find").has_focus() and shop._name.text=="Find","Tab enters the list and shows what it lands on")
	_button("Buy_find").grab_focus()
	requested = ""
	_key(KEY_ENTER)
	t.check(requested=="find" and _button("Buy_find").has_focus(),"Enter on a row asks for it")
	_press("SuppliesTab")
	_press("Buy_vacuum")
	t.check(requested=="vacuum" and k.snapshot()==initial,"a request does not commit")
	t.check(k.buy(requested),"host buys vacuum")
	shop.refresh()
	t.check(not _button("Buy_vacuum").visible and _button("Buy_motor").has_focus() and not k.cash,"the owned machine leaves the list and its motor is next")
	t.check(_said()=="Lobby Vac  −$108" and shop._receipt.get_theme_font("font").has_char(0x2212),"the receipt names the item: "+_said())
	for id: String in before:
		t.check(shop.fact(id).detail==before[id],"before the vac, "+id+" already compared with the vac it needs: "+before[id])
	t.check(not _buy(k,"motor") and _said()=="Need "+P.money(k.price("motor")) and not k.level("motor") and _button("Buy_motor").has_focus(),
			"a refusal says what is missing and keeps its place: "+_said())
	k.cash = 1000000
	t.check(_buy(k,"motor") and _buy(k,"motor") and _said()=="Motor II  −$340" and _price("motor")==P.money(k.price("motor"))
			and shop.fact("motor").tier=="Tier 2 › 3 of 11","repeat buys show the last charge and the next price")
	t.check(shop.fact("motor").detail.begins_with(P.count(k.power())+" › "),"owned Motor compares with the live machine")
	shop.close_shop()
	for field in j.hotel.fields:
		field.left = 0
	await _open(j)
	t.check(_button("Buy_service").has_focus() and shop._note.text.contains("$608") and shop._buy.text=="Fit for free","free assembly and refund: "+shop._note.text)
	_layout("service")
	_press("BuyButton")
	var paid := k.cash
	t.check(requested=="service" and k.claim_service(j.hotel_clean()) and k.cash==paid+608,"the button below the preview buys the selected row")
	shop.refresh()
	t.check(_said()=="Hotel service  +$608" and _price("service")=="Fitted" and not k.claim_service(true),"one service: "+_said())
	_button("Buy_motor").grab_focus()
	t.check(k.level("motor")==3 and shop._note.text=="Becomes the Twin Turbine","Motor III › IV names the new machine")
	t.check(k.deposit(5) and _buy(k,"walk") and _said()=="Quick Step  −$45","receipt: "+_said())
	_layout("pending beside receipt")
	k.donate(5)
	_press("AbilitiesTab")
	_button("Buy_overdrive").grab_focus()
	t.check(shop.fact("overdrive").detail=="Off › +50% pull, 4 s on, 18 s rest" and shop._stats[0].get_meta("plain")=="+50%"
			and shop._stats[1].get_meta("plain")=="4 s" and shop._stats[2].get_meta("plain")=="18 s","an unowned skill states its first level")
	var lens := 1.0 if k.items.has("lens") else 0.0
	t.check(shop.fact("shock").detail=="Off › 7,800 pieces, %.2f m, 30 pulls"%(3.95+lens),"Shockwave pieces, reach and charge "+shop.fact("shock").detail)
	k.deposit(k.capacity()-7)
	_button("Buy_shock").grab_focus()
	shop.refresh()
	t.check(shop._note.text=="Your bag has room for 7 of it","a nearly full bag limits the shot: "+shop._note.text)
	k.donate(k.count)
	t.check(_price("find")=="$45" and shop.fact("find").note.contains("mark every scrap"),"Find costs $45 once and says how it is used")
	for id: String in Kit.ABILITIES+Kit.SUPPLIES.slice(1):
		if id=="motor":
			_press("SuppliesTab")
		var ok := true
		while ok and k.price(id)>=0:
			ok = _price(id)==P.money(k.price(id)) and _buy(k,id) and _button("Buy_"+id).has_focus() and shop.visible
		t.check(ok and k.level(id)==Kit.COSTS[id].size() and _price(id)==("Owned" if id=="find" else "Max"),"all prices and levels "+id)
		t.check(shop._buy.disabled and shop._buy.focus_mode==Control.FOCUS_NONE and "›" not in shop.fact(id).detail,"nothing more to buy or compare: "+id)
	_layout("max")
	_press("SuppliesTab")
	for id: String in Shop.SUPPLY_ROWS:
		if _button("Buy_service").visible and id==Shop.SUPPLY_ROWS[0]:
			_key(KEY_TAB)
			_key(KEY_TAB)
		_key(KEY_TAB)
		t.check(_button("Buy_"+id).has_focus(),"Tab follows visible order through "+id)
	j.current = 9
	j.tour.stage = 7
	j.rooms["9"] = {"service":[0,1,1,false]}
	j.tour.temper = Tour.Temper.STAMPED
	_press("AbilitiesTab")
	t.check(_button("Buy_temper").visible and not _button("Buy_riptide").visible,"stamped and one pump")
	j.rooms["9"].service[1] = 0
	shop.refresh()
	t.check(_button("Buy_riptide").visible and _price("riptide")=="$24,000","live second pump")
	_layout("optional")
	_press("Buy_temper")
	t.check(requested=="temper" and j.tour.fit_temper(),"host buys Sunfire")
	shop.refresh()
	_press("Buy_riptide")
	t.check(requested=="riptide" and j.tour.fit_riptide(PackedInt32Array([0,0,1])),"host fits Riptide")
	shop.refresh()
	t.check(_button("Buy_riptide").has_focus() and _price("riptide")=="Owned","fitting survives refresh")
	_press("ShopBack")
	t.check(exits==1 and shop.visible,"the close button asks the host to close")
	shop.close_shop()


func _service_and_empty() -> void:
	var j := _fresh()
	var k := j.kit
	for field in j.hotel.fields:
		field.left = 0
	for cash: int in [0,108]:
		k.cash = cash
		await _open(j)
		t.check(_button("Buy_service").has_focus() and _price("service")=="Free","service offered first with $%d"%cash)
		_button("Buy_vacuum").grab_focus()
		t.check(_price("vacuum")=="$108" and shop._note.text=="Free with the Hotel service","the vac never hides that the service fits it free")
		_layout("free service $%d"%cash)
		shop.close_shop()
	j.hotel.fields[0].left = 1
	k.cash = 0
	await _open(j)
	t.check(not _button("Buy_service").visible and _status("vacuum")=="Need $108","no free claim before the service is earned")
	shop.close_shop()
	k.levels.vacuum = 1
	for room: int in [0,1,2,10]:
		j.current = room
		for level: int in [0,1,3]:
			k.levels.empty = level
			await _open(j)
			var boost := "+50%% pull for %d › %d s"%[2*level,2*level+2]
			var want := "Instant sale here, then "+boost
			if room<2:
				want = "Unload %s s, then %s"%["%.2f › %.2f"%[2.8/(1.0+level*0.65),2.8/(1.0+(level+1)*0.65)],boost]
			t.check(shop.fact("empty").detail==want,"room %d Easy Empty %d: %s"%[room,level,shop.fact("empty").detail])
			shop.close_shop()


func _point(at: Vector2, click := false) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move,true)
	for down: bool in ([true,false] if click else []):
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event,true)


func _rehearsal_input(host: Control) -> void:
	var behind := Button.new()
	behind.toggle_mode = true
	host.add_child(behind)
	host.move_child(behind,0)
	behind.size = host.size
	for collection: bool in [false,true]:
		var j := _fresh()
		j.collection = collection
		j.kit = Kit.new(collection)
		j.tour.kit = j.kit
		j.tour.upgrades = j.kit.levels
		var tag := "Collection" if collection else "classic"
		behind.button_pressed = false
		behind.grab_focus()
		shop.rehearse(j)
		_key(KEY_PAGEDOWN)
		t.check(behind.has_focus() and not shop._abilities and not shop._tree_open,tag+" preview ignores Page Down")
		behind.grab_focus()
		_key(KEY_TAB)
		t.check(behind.has_focus(),tag+" preview rows stay out of the Tab order")
		_point(_button("Buy_bag").get_global_rect().get_center(),true)
		t.check(behind.button_pressed,tag+" clicks pass through preview rows")
		RenderingServer.frame_post_draw.emit()
		t.check(behind.has_focus() and not shop.visible,tag+" drawing the preview leaves the active button focused")
	behind.free()


# A click on a row only looks. Paying takes the button below the preview.
func _pointer_sales() -> void:
	var j := _fresh(167)
	var k := j.kit
	k.levels.vacuum = 1
	k.levels.wide = 1
	await _open(j)
	var bag := _button("Buy_bag")
	requested = ""
	_point(bag.get_global_rect().get_center())
	t.check(bag.is_hovered() and _button("Buy_motor").has_focus() and shop._name.text=="Motor","hover alone changes nothing")
	_point(bag.get_global_rect().get_center(),true)
	t.check(requested.is_empty() and bag.has_focus() and shop._name.text=="Roomy Bag" and k.cash==167,"a click selects without paying")
	_point(shop._buy.get_global_rect().get_center(),true)
	t.check(requested=="bag" and k.buy(requested),"the buy button pays for the selected row")
	shop.refresh()
	t.check(k.cash==92 and _said()=="Roomy Bag  −$75","receipt after a click: "+_said())
	_key(KEY_ENTER)
	requested = ""
	_button("Buy_wide").grab_focus()
	_key(KEY_ENTER)
	t.check(requested=="wide","the keyboard still buys from the row after a click")
	shop.close_shop()


func _paced_drives() -> void:
	var j := _fresh(1000000,PacedJourney) as PacedJourney
	j.drives_paced = true
	var k := j.kit
	k.levels.vacuum = 1
	k.levels.motor = 3
	await _open(j)
	t.check(_button("Buy_motor").has_focus() and _status("motor")=="Ready","open gate keeps Motor first and Ready")
	shop.close_shop()
	j.test_gate = {"room":2,"label":"Ballroom 25%","target":250000,"cleaned":1200,"key":"key101"}
	await _open(j)
	t.check(shop._picked not in ["motor",""] and _status(shop._picked)=="Ready","a closed Motor starts on something to buy now: "+shop._picked)
	_button("Buy_motor").grab_focus()
	t.check(_said()=="Opens at Ballroom 25%" and shop._note.text=="Or bring the Room 101 key" and shop._receipt.get_theme_color("font_color")==P.STEEL_LIGHT,
			"closed drive: "+_said()+" / "+shop._note.text)
	var spoken := _button("Buy_motor").accessibility_name
	t.check(spoken.contains("opens at Ballroom 25%") and spoken.contains("1,200 of 250,000 cleaned") and spoken.contains("Room 101 key")
			and spoken.contains("affordable now"),"locked drive reads its reason aloud: "+spoken)
	_layout("paced locked")
	var cash := k.cash
	_press("Buy_motor")
	shop.refresh()
	t.check(requested=="motor" and k.cash==cash and _said()=="Opens at Ballroom 25%","the host decides, no charge")
	k.cash = k.price("motor")-40
	shop.refresh()
	t.check(_button("Buy_motor").accessibility_name.contains("need $40"),"deficit spoken with the gate")
	k.cash = 1000000
	j.test_gate = {}
	shop.refresh()
	t.check(_status("motor")=="Ready" and _buy(k,"motor") and _said().begins_with("Motor IV  −$"),"open drive IV buys at once: "+_said())
	j.test_gate = {"room":5,"label":"Neon 25%","target":1000,"cleaned":10,"key":""}
	shop.refresh()
	t.check(_status("motor")=="Neon 25%" and not _button("Buy_motor").accessibility_name.contains(" key"),"gate without a key shows no shortcut")
	shop.close_shop()


# Opening from the "B · Find $45" hint shows Find without buying it.
func _find_suggestion() -> void:
	var j := _fresh(49)
	j.kit.levels.vacuum = 1
	await _open(j,{},true)
	var tab := _button("AbilitiesTab")
	t.check(tab.has_focus() and shop._name.text=="Find" and tab.accessibility_description.contains("$45"),"the hint opens Skills on Find with the tab focused")
	_layout("find suggestion")
	_press("AbilitiesTab")
	t.check(tab.has_focus() and shop._name.text=="Find" and j.kit.cash==49,"confirming the open tab buys nothing")
	j.kit.cash = 10
	t.check(not _buy(j.kit,"find") and _said()=="Need $35","host refuses Find at $10")
	j.kit.cash = 49
	t.check(_buy(j.kit,"find") and _said()=="Find  −$45" and tab.accessibility_description.is_empty()
			and _button("Buy_find").get_node("Key").text=="F","buying Find ends the hint and shows its key")
	shop.close_shop()
	await _open(j)
	_press("AbilitiesTab")
	t.check(tab.accessibility_description.is_empty(),"ordinary entry suggests nothing")
	shop.close_shop()


# Held paper counts toward a price only in words, never as money.
func _pending_pay() -> void:
	var j := _fresh(0,PacedJourney)
	var k := j.kit
	k.levels.vacuum = 1
	k.levels.bag = 3
	t.check(k.deposit(136) and k.pending()==136 and k.price("motor")==160,"bag holds $136 against a $160 Motor")
	await _open(j)
	t.check(_status("motor")=="Short $24" and _said()=="$24 short after selling your bag","shortfall names the sale it assumes: "+_said())
	t.check(_button("Buy_motor").accessibility_name.ends_with("$160 Short $24 after the $136 pending sale"),"the spoken text says why")
	t.check(_status("wide")=="Unload first" and k.cash==0 and k.pending()==136,"rendering spends nothing")
	t.check(not _buy(k,"motor") and _button("Buy_motor").has_focus() and k.pending()==136,"host refuses Motor at 0/136")
	k.cash = 24
	shop.refresh()
	t.check(_said()=="Unload first" and shop._receipt.get_theme_color("font_color")==P.AMBER,"24/136 vs 160: the sale covers Motor")
	k.cash = 160
	shop.refresh()
	t.check(_status("motor")=="Ready" and _said().is_empty() and shop._buy.theme_type_variation=="Button","160: Ready")
	k.cash = 0
	t.check(k.unload()==136,"sell")
	shop.refresh()
	t.check(_said()=="Need $24","after the sale the same gap is Need $24")
	_layout("post-sale need")
	k.levels.vacuum = 0
	shop.refresh()
	t.check(_status("motor")=="Needs vacuum" and _status("wide")=="Needs vacuum","vacuum stays authoritative")
	shop.close_shop()


# A Garden ride taken before Shockwave stays visible after reload and leaves
# on purchase. Looking never spends or grants the live reservation.
func _garden_charge() -> void:
	var j := _fresh(200)
	j.kit.levels.vacuum = 1
	t.check(j.kit.belt.grant_garden() and j.kit.belt.has_garden_charge() and j.kit.belt.charge==0,"locked Garden ride reserves, grants nothing")
	var saved := j.kit.snapshot()
	j = _fresh()
	var k := j.kit
	t.check(k.restore(saved) and k.cash==200 and k.belt.has_garden_charge() and not k.level("shock"),"reload keeps the reservation")
	await _open(j,{"wind":true})
	_press("AbilitiesTab")
	_button("Buy_shock").grab_focus()
	var belt := k.belt.snapshot()
	t.check(shop._note.text=="Q charge saved for Shockwave" and _price("shock")=="$150","the saved charge is named: "+shop._note.text)
	shop.refresh()
	t.check(k.belt.snapshot()==belt and k.belt.has_garden_charge() and k.cash==200,"looking spends and grants nothing")
	t.check(_buy(k,"shock") and not k.belt.has_garden_charge() and k.belt.charge==k.belt.max_charge() and k.belt.charge>0,"purchase turns it into a real charge")
	t.check(not shop._note.text.contains("saved"),"no stale saved line once owned: "+shop._note.text)
	shop.close_shop()


# The stage shows today's level first and the next one only when asked.
func _next_level() -> void:
	var j := _fresh(100000)
	j.kit.levels.merge({"vacuum":1,"shock":2,"motor":2},true)
	await _open(j)
	t.check(shop._badge.text=="Motor II" and shop._peek.visible and shop._peek.text.contains("motor III"),"the machine as it is: "+shop._badge.text)
	var before := j.kit.snapshot()
	_press("NextStage")
	t.check(shop._badge.text=="Motor III" and shop._peek.text.contains("Back to II") and j.kit.snapshot()==before,"one press shows the next machine, for free")
	_press("AbilitiesTab")
	_button("Buy_shock").grab_focus()
	t.check(shop._badge.text=="Stage 2" and not shop._next,"another item starts at its current stage")
	_key(KEY_N)
	t.check(shop._badge.text=="Stage 3","N shows the next stage")
	_key(KEY_N)
	t.check(shop._badge.text=="Stage 2","N again returns")
	_button("Buy_magnet").grab_focus()
	t.check(shop._badge.text=="Stage 1" and not shop._peek.visible,"an unowned skill shows its first stage only")
	j.kit.levels.shock = Kit.COSTS.shock.size()
	_button("Buy_shock").grab_focus()
	shop.refresh()
	t.check(not shop._peek.visible,"no next stage at the top")
	shop.close_shop()


func _run() -> void:
	var host := Control.new()
	root.size = Vector2i(1280,720)
	root.add_child(host)
	host.size = Vector2(1280,720)
	host.add_child(shop)
	shop.purchase.connect(func(id: String): requested = id)
	shop.closed.connect(func(): exits += 1)
	_rehearsal_input(host)
	await _whole_ladder()
	await _service_and_empty()
	await _pointer_sales()
	await _paced_drives()
	await _find_suggestion()
	await _pending_pay()
	await _garden_charge()
	await _next_level()
	t.check(not shop.visible,"closed")
	host.free()
	t.finish(self)
