extends SceneTree
## Layout stress only. A synthetic wallet and bag exercise each upper bound
## together, independent of which room granted them. No profile IO.
const Old = preload("res://verify/focused/old_perks.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Metal = preload("res://ui/ui_theme.gd")
const HUD = preload("res://ui/hud.gd")
const Counts = preload("res://ui/shift_counts.gd")
const Fit = preload("res://verify/ui_fit.gd")
const Shop = preload("res://ui/campaign_shop.gd")
const Port = preload("res://ui/port_counter.gd")
const Menu = preload("res://ui/campaign_menus.gd")
const CASH := 4140019000
var t := Fixture.new("campaign-money-fit")
var screen: Control
var tag := ""

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _settle() -> void:
	for i in 4:
		await process_frame

func _fits(label: Label, expected: String) -> void:
	if not t.check(label!=null and label.is_visible_in_tree() and label.text==expected,tag+" displays "+expected):
		return
	var font := label.get_theme_font("font")
	var px := label.get_theme_font_size("font_size")
	var width := font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var inset := label.get_theme_stylebox("normal").get_minimum_size()
	var room := label.size-inset
	var detail := "%s %s %s %.0f/%.0f px, box %s"%[tag,label.name,expected,width,room.x,label.get_global_rect()]
	t.check(width<=room.x+0.01 and label.get_line_count()==1 and font.get_height(px)<=room.y+0.01
			and screen.get_global_rect().encloses(label.get_global_rect()),detail)

func _apart(a: Control,b: Control) -> void:
	t.check(not a.get_global_rect().intersects(b.get_global_rect()),
			"%s %s %s outside %s %s"%[tag,a.name,a.get_global_rect(),b.name,b.get_global_rect()])

func _faultless(shop: Shop, what: String) -> void:
	var faults := Fit.faults(shop,shop._shell,Shop.STRIP,screen.get_global_rect())
	t.check(faults.is_empty(),"%s %s fits %s"%[tag,what,faults])

# Every price on its row, and the same price with its shortfall beside the
# picked item. short is what the bag already covers.
func _prices(shop: Shop, j: Journey, due := 0) -> void:
	for b: Button in shop.find_children("Buy_*","Button",true,false):
		if not b.is_visible_in_tree():
			continue
		var id := str(b.name).trim_prefix("Buy_")
		var cost := j.kit.price(id) if j.kit.COSTS.has(id) else 0
		if cost<1:
			continue
		b.grab_focus()
		await process_frame
		_fits(b.get_node("Price"),Metal.money(cost))
		_fits(shop._receipt,"Unload first" if cost<=due else (Metal.money(cost-due)+" short after selling your bag" if due else "Need "+Metal.money(cost)))
		_faultless(shop,id)


# With cash at $0 and a bag that cannot cover the dearest price, every
# uncovered item says what the sale leaves short and the header shows the bag.
func _short_prices(shop: Shop, j: Journey) -> void:
	shop.refresh()
	await _settle()
	var due := j.kit.pending()
	t.check(j.kit.cash==0 and due>0 and due<j.kit.price("motor"),tag+" bag below the dearest Motor: "+str(due))
	_fits(shop._pending,"+"+Metal.money(due)+" in the bag")
	await _prices(shop,j,due)

func _data() -> Journey:
	var j := Journey.new()
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819,"")
	j.milestone.credit(0,10,100000000)
	t.check(Old.spend(j.milestone,["money","money","bag","bag"]),"stage 200% capacity and payment from an older save")
	j.milestone.credit(1,10,100000000)
	j.kit.bonuses(j.milestone)
	j.kit.levels.merge({"vacuum":1,"motor":11,"bag":4,"tips":4},true)
	j.kit.items.skate = true
	for n in 9:
		j.kit.items["key%d"%(101+n)] = true
	j.kit.cash = CASH
	j.tour.kit = j.kit
	j.tour.upgrades = j.kit.levels
	t.check(j.kit.deposit(j.kit.capacity()) and j.kit.pending()==1024000240,"full bag with Skate and nine keys")
	return j

func _hud(j: Journey) -> void:
	var hud := HUD.new()
	screen.add_child(hud)
	var due := j.kit.pending()
	hud.update({"cash":CASH-due})
	await _settle()
	var notice := "Claim 101 sent to Express   ·   +"+Metal.money(due)
	hud.update({"cash":CASH,"pending":due,"notice":notice})
	hud._delta_tween.pause()
	hud._notice_tween.pause()
	Counts.apply(hud,99999999,100000000,j.kit.count,j.kit.capacity())
	await _settle()
	_fits(hud.cash_label,Metal.money(CASH))
	_fits(hud.pending_label,"+"+Metal.money(due)+" pending")
	_fits(hud.delta_label,"+"+Metal.money(due))
	_apart(hud.cash_label,hud.cash_panel.find_child("CashIcon",true,false))
	for plate in [hud.cash_panel,hud.pending_panel,hud.delta_label]:
		t.check(screen.get_global_rect().encloses(plate.get_global_rect()),tag+" inside screen "+str(plate.name))
		for center in [hud.progress_panel,hud.gate_panel,hud.notice_panel]:
			_apart(plate,center)
	_apart(hud.delta_label,hud.pending_panel)
	t.check(hud.notice_label.text==notice and hud.notice_label.get_line_count()<=2
			and hud.notice_panel.get_global_rect().encloses(hud.notice_label.get_global_rect()),
			tag+" full sale notice "+str(hud.notice_label.get_global_rect()))
	hud.free()

func _counter(j: Journey) -> void:
	var port := Port.new()
	screen.add_child(port)
	j.current = 4
	port.open_counter(j)
	await _settle()
	var options := port.get_node("PortShell/Options")
	var price := options.get_node("Price") as Label
	_fits(price,Metal.money(j.kit.pending()))
	_fits(options.get_node("Zero"),"$0")
	_apart(price,options.get_node("Zero"))
	_apart(price,options.get_node("Bag"))
	t.check(options.get_node("SalePlate").get_global_rect().encloses(price.get_global_rect()),
			tag+" Port Mail price inside sale plate")
	port.free()

func _menus(j: Journey) -> void:
	var menus := Menu.new()
	screen.add_child(menus)
	j.current = 10
	j.tour.stage = 8
	j.tour.removed = 100000000
	j.pace().record_sale(CASH)
	menus.open_door(j,11)
	await _settle()
	var paid := menus.find_child("ReportPaid",true,false) as Label
	_fits(paid,"+"+Metal.money(CASH))
	_apart(paid,menus.find_child("ReportShocks",true,false))
	_apart(paid,menus.find_child("ReportTime",true,false))
	t.check(screen.get_global_rect().encloses(menus.find_child("CampaignCard",true,false).get_global_rect()),
			tag+" report card on canvas")
	menus.free()

func _shop(j: Journey) -> void:
	var shop := Shop.new()
	screen.add_child(shop)
	shop.open_shop(j)
	await _settle()
	var shell := shop.get_node("SupplyShell")
	var pending := shell.get_node("Pending") as Label
	_fits(shell.get_node("ShopCash"),Metal.money(CASH))
	_fits(pending,"+"+Metal.money(j.kit.pending())+" in the bag")
	_apart(pending,shell.get_node("ShopCash"))
	_apart(pending,shop._tabs[1])
	_faultless(shop,"full wallet and bag")
	# Motor X before paying for XI. Keep this bag inside Motor X capacity.
	j.kit.levels.motor = 10
	j.kit.count = j.kit.capacity()
	shop.refresh()
	await _settle()
	var motor := shop.find_child("Buy_motor",true,false) as Button
	var price := j.kit.price("motor")
	_fits(motor.get_node("Price"),Metal.money(price))
	motor.pressed.emit()
	t.check(j.kit.buy("motor"),tag+" buy XI")
	shop.refresh()
	await _settle()
	_fits(shell.get_node("ShopCash"),Metal.money(CASH-price))
	var chip := shell.get_node("Receipt") as Label
	_fits(chip,"Motor XI  −"+Metal.money(price))
	_faultless(shop,"receipt")
	# A zero balance exposes the largest possible shortfall labels.
	j.kit.count = 0
	j.kit.cash = 0
	for id in j.kit.COSTS:
		if id!="vacuum":
			j.kit.levels[id] = j.kit.COSTS[id].size()-1
	shop.refresh()
	await _settle()
	await _prices(shop,j)
	shop.find_child("AbilitiesTab",true,false).pressed.emit()
	await _settle()
	await _prices(shop,j)
	# Smallest bag: the longest shortfalls. Every drive key is held, so no gate
	# replaces them.
	shop.find_child("SuppliesTab",true,false).pressed.emit()
	j.drives_paced = true
	while j.kit.pending()==0 and j.kit.deposit(1):
		pass
	await _short_prices(shop,j)
	# Largest bag that still leaves Motor XI short, then a named receipt.
	var more := 80000*j.kit.count/j.kit.pending()-j.kit.count
	t.check(more<=0 or j.kit.deposit(more),tag+" fill toward $80,000")
	await _short_prices(shop,j)
	var walk := j.kit.price("walk")
	j.kit.cash = walk
	shop.refresh()
	shop.find_child("Buy_walk",true,false).pressed.emit()
	t.check(j.kit.buy("walk"),tag+" buy Quick Step beside a short header")
	shop.refresh()
	await _settle()
	_fits(chip,"Quick Step  −"+Metal.money(walk))
	_faultless(shop,"named receipt")
	shop.free()

func _run() -> void:
	for size in [Vector2(1280,720),Vector2(1920,1080),Vector2(3440,1440)]:
		tag = str(size)
		screen = Control.new()
		screen.theme = Metal.build()
		root.add_child(screen)
		screen.scale = Vector2.ONE*(size.y/720.0)
		screen.size = size/screen.scale
		var j := _data()
		await _hud(j)
		await _counter(j)
		await _menus(j)
		await _shop(j)
		screen.free()
	t.finish(self)
