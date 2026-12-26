extends Control
## East counter at Ocean Terminal. Only the host commits sales and donations.
signal action(id: String, value: Variant)

const Journey = preload("res://game/campaign/journey.gd")
const Ship = Journey.Ship
const A = preload("res://ui/ui_assets.gd")
const P = preload("res://ui/ui_theme.gd")
const FRAME := Vector2(824,510)
# Header text stays on the cream strip; the fit check measures it.
const PLATE_SCALE := 0.8
const STRIP := Rect2(122,20,FRAME.x-244,25)
var _journey: Journey
var _shell := Panel.new()
var _sale := Control.new()
var _review := Control.new()
var _meter := TextureRect.new()
var _sell: Button
var _donate: Button
var _back: Button
var _cancel: Button
var _confirm: Button
var _amount := HSlider.new()
var _pending := false
var _limit := 0
var _count := 0
var _due := 0
var _loaded := 0


func _place(parent: Control, node: Control, id: String, rect: Rect2) -> void:
	node.name = id
	parent.add_child(node)
	node.position = rect.position
	node.size = rect.size
	if not (node is Button or node is HSlider):
		node.mouse_filter = MOUSE_FILTER_IGNORE


func _text(parent: Control, id: String, variant: String, rect: Rect2, text := "") -> Label:
	var label := Label.new()
	label.theme_type_variation = variant
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text = text
	_place(parent,label,id,rect)
	return label


func _button(parent: Control, id: String, text: String, rect: Rect2, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	button.theme_type_variation = "Button" if primary else "GhostButton"
	button.text = text
	_place(parent,button,id,rect)
	button.pressed.connect(callback)
	return button


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = P.build()
	_shell.add_theme_stylebox_override("panel",A.plate("shop_shell",[0.17,0.2,0.17,0.07],[0,0,0,0],Color.WHITE,[0.0,0.0,0.0,0.0],PLATE_SCALE))
	_place(self,_shell,"PortShell",Rect2((size-FRAME)*0.5,FRAME))
	_shell.set_anchors_preset(Control.PRESET_CENTER)
	_text(_shell,"Heading","InkHeading",STRIP,"Ocean Terminal   ·   East Port Mail")
	_text(_shell,"Goal","Eyebrow",Rect2(48,63,728,24),"SHIP LOADED").horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_text(_shell,"Manifest","CardCost",Rect2(48,59,728,31)).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var track := Panel.new()
	track.add_theme_stylebox_override("panel",A.plate("slider_track",[0.06,0.3,0.06,0.3],[0,0,0,0]))
	_place(_shell,track,"Track",Rect2(44,93,736,20))
	_meter.texture = A.tex("slider_fill")
	_meter.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_place(track,_meter,"Cargo",Rect2(5,5,0,10))
	_text(_shell,"Award","MutedDark",Rect2(44,121,736,26))

	_place(_shell,_sale,"Options",Rect2(44,164,736,305))
	for i in 2:
		var panel := Panel.new()
		panel.theme_type_variation = "SlotOwned" if i==0 else "SlotEmpty"
		_place(_sale,panel,"SalePlate" if i==0 else "DonationPlate",Rect2(i*377,0,359,225))
	_text(_sale,"Price","Heading",Rect2(10,24,339,47))
	_text(_sale,"Bag","CardTitle",Rect2(10,79,339,28))
	_text(_sale,"SaleHint","MutedDark",Rect2(10,109,339,26),"Sell everything in the bag")
	_sell = _button(_sale,"SellCargo","Sell bag",Rect2(33,155,293,45),_submit.bind("sell"),true)
	_text(_sale,"Zero","Heading",Rect2(387,24,339,47),"$0").add_theme_color_override("font_color",P.AMBER)
	_text(_sale,"Freight","CardTitle",Rect2(387,79,339,28))
	_text(_sale,"GiftHint","MutedDark",Rect2(387,109,339,26))
	_donate = _button(_sale,"DonateCargo","Choose donation",Rect2(410,155,293,45),_choose)
	_back = _button(_sale,"PortBack","Back to the floor",Rect2(220,253,296,44),back)

	_place(_shell,_review,"Donation",Rect2(44,164,736,305))
	_text(_review,"Question","CardTitle",Rect2(0,5,736,28),"How much freight should we load?")
	_text(_review,"Amount","Heading",Rect2(0,41,736,46))
	_amount.step = 1
	_amount.min_value = 1
	_amount.focus_mode = FOCUS_ALL
	_amount.scrollable = false
	_amount.add_theme_stylebox_override("focus",P.focus_box(P.TEAL_LIGHT,4))
	_amount.value_changed.connect(_preview)
	_place(_review,_amount,"DonationAmount",Rect2(59,104,618,31))
	_text(_review,"After","Body",Rect2(0,151,736,27))
	_text(_review,"Warning","CardTitle",Rect2(0,190,736,29),"No payment. This donation is final.").add_theme_color_override("font_color",P.AMBER)
	# Offset from the original Choose donation button. A double-click cannot commit.
	_confirm = _button(_review,"ConfirmDonation","Donate for $0",Rect2(50,246,304,45),_submit.bind("donate"))
	_cancel = _button(_review,"CancelDonation","Cancel",Rect2(382,246,304,45),back,true)


func _cycle(controls: Array[Control]) -> void:
	for i in controls.size():
		var c := controls[i]
		c.focus_previous = c.get_path_to(controls[i-1])
		c.focus_next = c.get_path_to(controls[(i+1)%controls.size()])
		c.focus_neighbor_left = c.focus_previous
		c.focus_neighbor_top = c.focus_previous
		c.focus_neighbor_right = c.focus_next
		c.focus_neighbor_bottom = c.focus_next


func _available() -> int:
	return clampi(_journey.kit.freight(),0,Ship.GOAL-_journey.donated)


func _pieces(n: int) -> String:
	return "1 piece" if n==1 else "%s pieces"%P.count(n)

func open_counter(journey: Journey) -> void:
	_journey = journey
	_pending = false
	_limit = _available()
	_count = journey.kit.count
	_due = journey.kit.pending()
	_loaded = journey.donated
	var goal := P.count(Ship.GOAL)
	var full := _loaded==Ship.GOAL
	_shell.get_node("Goal").text = "SHIP DEPARTED" if full else "CARGO LOADED"
	_shell.get_node("Manifest").text = "%s / %s"%[P.count(_loaded),goal]
	_meter.size.x = 726.0*_loaded/Ship.GOAL
	_meter.visible = _loaded>0
	_shell.get_node("Award").text = "Achievement earned   ·   "+Ship.ACHIEVEMENT if journey.ship_award else "Fill the ship to unlock   ·   "+Ship.ACHIEVEMENT
	_sale.get_node("Price").text = P.money(_due)
	_sale.get_node("Bag").text = "%s in the bag"%P.count(_count)
	_sale.get_node("Freight").text = "Shipment complete" if full else "Up to "+_pieces(_limit)
	_sale.get_node("GiftHint").text = "Thanks for the cargo!" if full else (("Hotel scraps stay in the bag" if journey.kit.hotel_count else "A gift: it pays no cash") if _limit else "Collect freight to donate")
	_sell.disabled = not _count
	_donate.disabled = not _limit
	_sell.accessibility_name = "Sell %s for %s"%[_pieces(_count),P.money(_due)]
	_donate.accessibility_name = "Choose a donation of up to %s for zero dollars"%_pieces(_limit)
	show()
	_options()


func _options() -> void:
	_review.hide()
	_sale.show()
	var choices: Array[Control] = []
	if not _sell.disabled:
		choices.append(_sell)
	if not _donate.disabled:
		choices.append(_donate)
	choices.append(_back)
	_cycle(choices)
	choices[0].grab_focus()


func _choose() -> void:
	if _pending or not _sale.is_visible_in_tree() or _limit<=0:
		return
	_sale.hide()
	_review.show()
	_amount.max_value = _limit
	_amount.value = _limit
	_amount.visible = _limit>1
	_preview(_limit)
	var choices: Array[Control] = [_cancel,_confirm]
	if _amount.visible:
		choices.append(_amount)
	_cycle(choices)
	_cancel.focus_neighbor_left = _cancel.get_path_to(_confirm)
	_confirm.focus_neighbor_right = _confirm.get_path_to(_cancel)
	_cancel.grab_focus()


func _preview(value: float) -> void:
	var n := int(value)
	_review.get_node("Amount").text = _pieces(n)
	_review.get_node("After").text = "Ship   %s / %s      ·      Left in bag   %s"%[P.count(_loaded+n),P.count(Ship.GOAL),P.count(_count-n)]
	_amount.accessibility_name = "Freight to donate, "+_pieces(n)
	_confirm.accessibility_name = "Donate %s for zero dollars"%_pieces(n)


func _submit(id: String) -> void:
	if _pending or not is_visible_in_tree() or not _journey:
		return
	if _journey.current!=4 or _count!=_journey.kit.count or _loaded!=_journey.donated or _limit!=_available() or _due!=_journey.kit.pending():
		return
	if id=="donate":
		if not _review.visible or _amount.value<1 or _amount.value>_limit:
			return
	elif not _sale.visible or _count==0:
		return
	_pending = true
	action.emit(id,int(_amount.value) if id=="donate" else null)


func back() -> void:
	if not is_visible_in_tree() or _pending:
		return
	if _review.visible:
		_options()
	else:
		action.emit("resume",null)


func close_counter() -> void:
	hide()
	_journey = null
