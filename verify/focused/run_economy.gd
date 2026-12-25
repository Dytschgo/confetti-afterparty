extends SceneTree
## Arithmetic black box for the eleven-room campaign. Feed actual storage-
## bounded lots to Supplies. This does not test field geometry, human pace,
## walking, hit rate, dialogue, animation, side discoveries or the door UI.
## First-clear bonuses are external. A separate route claims the actual fitting.
const Old = preload("res://verify/focused/old_perks.gd")
const Store = preload("res://game/campaign/supplies.gd")
const Progress = preload("res://game/campaign/milestones.gd")
const ROOMS := [520,1380,1000000,3000000,10000000,30000000,60000000,100000000,40000000,70000000,100000000]
const COMPLETE := 414001900
const DOLLAR := 1000000
const DONATION := 500000
# Motor-first and early-return shopping lists. Nothing waits on a door,
# unknown discovery, optional reward, prestige or a grant to afford Motor III.
const BASIC := ["vacuum","motor","motor","motor","bag","speed","walk","sprint","wide","shock","motor"]
const RETURN := ["vacuum","tips","bag","motor","tips","speed","walk","sprint","motor","tips","motor","shock","find","wide","motor","overdrive","magnet"]
const REST := ["motor","tips","speed","shock","bag","motor","wide","sprint","empty","motor","shock","overdrive","magnet","motor","motor","shock","motor","motor"]
const SHOP := ["motor","tips","bag","shock","speed","wide","empty","sprint","walk","find","magnet","overdrive"]
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 10:
			printerr("FAIL ",message)
	return ok

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_mixed()
	_service()
	var stock := _run(Progress.new(),BASIC,false,"motor-first")
	var sell := _run(Progress.new(),RETURN,false,"early-tips")
	var gift := _run(Progress.new(),RETURN,true,"early-tips-mail")
	var voucher := _run(Progress.new(),RETURN,true,"service-mail",COMPLETE,true)
	check(voucher.spent==gift.spent and voucher.refund==1228 and voucher.sold==gift.sold,"with or without service")
	var plain := _run(Progress.new(),BASIC,false,"no-tips",COMPLETE,false,true)
	var standard := _run(Progress.new(),RETURN,false,"service",COMPLETE,true)
	var quick := _run(Progress.new(),RETURN,false,"ten-k-early",COMPLETE,true,false,10000)
	var slow := _run(Progress.new(),BASIC,false,"ten-k-flat",COMPLETE,true,true,10000)
	check(stock.late==0 and sell.late==0 and gift.late==0,"one-rate builds exhaust retail before Ember")
	check(plain.spent==464568-8560 and plain.gross==(COMPLETE+500)*DOLLAR,"all except Tip Jar at a flat dollar")
	check(sell.gross-gift.gross==DONATION*5*DOLLAR and voucher.gross==gift.gross+1228*DOLLAR,"exact donation opportunity cost and reimbursement")
	check(standard.maxed==sell.maxed and standard.cash==sell.cash+1228,"full-bag service affects wallet only")
	check(quick.maxed<standard.maxed and quick.maxed>0 and quick.sales>standard.sales,"smaller early sales advance the last tier at a cost in trips")
	check(quick.first.motor11<slow.first.motor11 and quick.maxed<slow.maxed,"same batch limit, early tips fund the kit sooner")
	check(stock.first.motor1<sell.first.motor1 and stock.first.motor4>sell.first.motor4,"early tip tradeoff reverses at Motor IV")
	check(quick.first.shock4==41900 and quick.first.motor11==71900 and quick.maxed==101900,"early sale benchmarks include the 1,900 hotel pickups")
	check(stock.spent==464568 and sell.spent==stock.spent and gift.spent==stock.spent,"all retail tiers reachable at advertised combined cost")
	check(stock.pieces==COMPLETE and sell.pieces==COMPLETE and gift.pieces==COMPLETE,"both policies finish")
	check(sell.gross > gift.gross and gift.donated==DONATION and gift.sold+DONATION==COMPLETE,"donation substitutes for paid sales")
	_replay()
	print("FOCUSED run-economy %s: %d checks, %d failures" % ["PASS" if failures==0 else "FAIL",checks,failures])
	quit(1 if failures else 0)

func _reopen(s: Store, m: Progress) -> Store:
	var raw = JSON.parse_string(JSON.stringify(s.snapshot()))
	var next := Store.new()
	next.bonuses(m)
	check(next.restore(raw) and JSON.parse_string(JSON.stringify(next.snapshot()))==raw, "shop and exact remainder survive JSON")
	return next

func _mixed() -> void:
	var s := Store.new()
	check(not s.buy("vacuum") and not s.buy("motor") and s.cash==0,"fresh cannot overspend")
	check(not s.deposit(0) and not s.deposit(19),"bad or overflowing deposit")
	for j in 6:
		check(s.deposit_hotel(18,0) and s.unload()==18,"first 6 loads")
	check(s.buy("vacuum") and s.cash==0 and not s.buy("vacuum"),"first purchase at $108")
	for j in 2:
		check(s.deposit_hotel(60,0) and s.unload()==60,"earn Tip Jar")
	check(s.deposit_hotel(1,0) and s.deposit_hotel(2,1) and s.deposit(10),"carry mixed bag")
	check(s.buy("tips") and s.deposit_hotel(3,1),"buying a tip reprices everything held")
	check(not s.donate(11) and s.donate(9) and not s.donate(2),"cannot donate hotel items")
	s = _reopen(s,Progress.new())
	check(s.pending()==14 and s.unload()==14 and s.carry==0,"mixed valuation after donation")
	for batch in [13,1,32,37,29,75,9,67,15,50,57,49,53,41,73,77,83,71,5,30,64,68]:
		check(s.deposit(batch),"small receipt")
		s.unload()
	check(s.cash==2012 and s.carry==0,"1000 freight and six hotel scraps at two dollars")
	var m := Progress.new()
	m.credit(0,2,1000000)
	_reset(m,["money"])
	var odd := Store.new()
	odd.bonuses(m)
	check(odd.deposit_hotel(1,1) and odd.unload()==1 and odd.carry==500000,"Money I carries a half-dollar")
	odd = _reopen(odd,m)
	check(odd.deposit(1) and odd.pending()==2 and odd.unload()==2 and odd.cash==3 and not odd.carry,"fraction consumed once after reopen")
	check(odd.deposit_hotel(1,0) and odd.deposit(2) and odd.donate(1) and odd.unload()==3,"mixed subtotal includes only sold paper")

func _run(m: Progress, policy: Array, mail: bool, label: String, stop := COMPLETE, claim := false, skip_tips := false, early_cap := 0) -> Dictionary:
	var s := Store.new()
	s.bonuses(m)
	var order := policy.duplicate()
	order.append_array(REST)
	for id in SHOP:
		for tier in Store.COSTS[id].size():
			order.append(id)
	if skip_tips:
		while order.has("tips"):
			order.erase("tips")
	var start := m.lifetime
	var result := {"gross":0,"refund":0,"spent":0,"pieces":0,"sold":0,"donated":0,"sales":0,"late":0,"motor":0,
		"maxed":0,"first":{},"retail_cap":464568-(8560 if skip_tips else 0)}
	var power_percent := 100 + 35*int(m.perks.power)
	var money_percent := 100 + 50*int(m.perks.money)
	check(not s.count and not s.cash and s.level("motor")==0 and not s.level("vacuum"),"fresh run")
	for room in ROOMS.size():
		if result.pieces >= stop:
			break
		var quantity := mini(ROOMS[room], stop-result.pieces)
		var removed := 0
		var loads := 0
		var room_spend: int = result.spent
		while removed < quantity:
			if not check(loads<2000 and s.capacity()>0 and s.power()>0,"no stranded player"):
				return result
			var amount := mini(s.capacity(),quantity-removed)
			if early_cap and not result.maxed and room>=2:
				amount = mini(amount,early_cap)
			var ok := s.deposit_hotel(amount,room) if room < 2 else s.deposit(amount)
			if not check(ok,"pack real capacity"):
				return result
			removed += amount
			result.pieces += amount
			check(m.credit(m.run,room,removed)==amount and m.credit(m.run,room,removed)==0,"unique cumulative pickups")
			if loads == 0:
				s = _reopen(s,m)
			var parcel := 0
			if room == 4 and mail and result.donated < DONATION:
				parcel = mini(amount,DONATION-result.donated)
				var cash := s.cash
				check(s.donate(parcel) and s.cash==cash,"mail gives no cash")
				result.donated += parcel
			var tips := s.level("tips")
			# Independent microdollar ledger, with no rounding per load.
			var unit := (1+tips)*10000
			result.gross += (amount-parcel)*unit*money_percent
			result.sold += amount-parcel
			var expected: int = result.gross / DOLLAR - result.spent - s.cash
			check(s.pending()==expected and s.unload()==expected and s.unload()==0,"one exact sale")
			check(s.count==0 and s.carry==result.gross%DOLLAR,"sold count and residual")
			loads += 1
			result.sales += 1
			if room<2 and removed==ROOMS[room]:
				var bonus := 150 if room==0 else 350
				s.cash += bonus
				result.gross += bonus*DOLLAR
			while not order.is_empty():
				var id: String = order.front()
				var price := s.price(id)
				if price<0:
					order.pop_front()
					continue
				var old := s.level(id)
				var before := s.cash
				if before<price:
					check(not s.buy(id) and s.cash==before and s.level(id)==old,"insufficient funds atomic")
					break
				if not check(s.buy(id) and s.level(id)==old+1 and s.cash==before-price,"exact purchase "+id):
					return result
				order.pop_front()
				result.spent += price
				if id in ["tips","motor","speed","shock"] and old+1 in [1,3,4,11]:
					result.first[id+str(old+1)] = result.pieces
				if result.spent==result.retail_cap:
					result.maxed = result.pieces
					print("SHOP MAX ",label," room=",room," room_scraps=",removed," lots_in_room=",loads," wallet=",s.cash)
				if room>=8:
					result.late += price
			check((s.cash+result.spent)*DOLLAR+s.carry==result.gross,"balanced through purchases")
		check(m.lifetime-start==result.pieces and result.pieces==result.sold+result.donated,"all paper accounted")
		if room == 1:
			check(s.level("motor")>=3,"rational player enters Ballroom with bulk kit")
			if claim:
				var before := s.cash
				check(s.claim_service(true) and s.cash==before+1228,"claim previously paid Motor III on route")
				result.refund = 1228
				result.gross += 1228*DOLLAR
				s = _reopen(s,m)
		if claim and room >= 1:
			check(not s.claim_service(true) and s.serviced,"room changes do not reset service")
		if room == 10:
			check(result.maxed>0 and result.maxed<=ROOMS[2]+1900,"stock exhausted in first million")
			for id in SHOP:
				if id=="tips" and skip_tips:
					check(not s.level("tips"),"no Tip Jar at any stage")
					continue
				check(s.price(id)<0 and not s.buy(id), "all tiers affordable and capped "+id)
			check(s.power()>=66528*power_percent/100 and s.level("motor")==11 and s.title()=="Void Vacuum","earn Void Vacuum without gifts")
		result.motor = s.level("motor")
		print("ECON ",label," room=",room," loads=",loads," cash=",s.cash," spend=",result.spent-room_spend," motor=",s.level("motor")," tips=",s.level("tips")," stock_power=",s.power())
	check(result.pieces==stop,"requested pickup total")
	result.cash = s.cash
	check((s.cash+result.spent)*DOLLAR+s.carry==result.gross,"final wallet including bonuses and refund")
	print("ECON TOTAL ",label," ",JSON.stringify(result))
	return result

func _reset(m: Progress, picks: Array) -> void:
	check(Old.spend(m,picks),"bonuses as older versions sold them")
	var restored := Progress.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(m.snapshot()))) and restored.snapshot()==m.snapshot(),"milestones survive restart")

func _replay() -> void:
	var m := Progress.new()
	_run(m,RETURN,true,"bank-three",5000000)
	check(m.run==0 and m.lifetime==5000000,"five million before the first restart")
	_reset(m,["money","bag","power"])
	_run(m,RETURN,true,"perks-3")
	check(m.lifetime==5000000+COMPLETE,"a full run with three bonuses")
	_reset(m,["money","power","bag","speed"])
	_run(m,RETURN,false,"perks-7")
	check(m.lifetime==5000000+2*COMPLETE,"second complete replay below 1B")
	_reset(m,[])
	_run(m,RETURN,true,"reach-1B")
	check(m.lifetime==5000000+3*COMPLETE,"cross billion")
	_reset(m,["speed"])
	check(m.speed_percent()==130,"all permanent improvements")

# Compare two actual full-hotel checkpoints with the service offer declined
# and accepted. Keep all other room routes at retail to prove it is optional.
func _service() -> void:
	var m := Progress.new()
	m.credit(0,2,1000000)
	_reset(m,["money"])
	var hand := Store.new()
	hand.bonuses(m)
	_clear_hotel(hand)
	check(hand.cash==3350,"all hand + 50 percent, bonuses unchanged")
	# Restore the prior retail budgets through actual Ballroom receipts.
	# The hotel pays $1,380 less now, or $2,070 less with Money I.
	_fund_gap(hand)
	check(hand.cash==5420,"Money I extra freight funds the original shopping list")
	for id in ["walk","walk","walk","walk","find"]:
		check(hand.buy(id),"pre-vacuum retail")
	var declined := _reopen(hand,m)
	var loads := 0
	while not declined.affordable("vacuum") and loads<3000:
		declined.deposit(declined.capacity())
		declined.unload()
		loads += 1
	check(loads==1,"motor-only offer still needs the vacuum")
	print("RETAIL Money I hand replay loads until vacuum=",loads)
	_claim(hand,m,0)
	check(hand.cash==100 and hand.level("walk")==4 and hand.level("find")==1,"pre-vacuum purchases survive")

	var base := Progress.new()
	var forged := Store.new().snapshot()
	forged.serviced = true
	check(not Store.new().restore(forged),"claimed without fitting rejected")
	forged.serviced = 1
	check(not Store.new().restore(forged),"numeric flag rejected")
	forged.erase("serviced")
	var old := Store.new()
	check(old.restore(forged) and not old.serviced,"pre-service profile can still claim")
	var hotel := Store.new()
	_clear_hotel(hotel)
	check(hotel.cash==2400 and not hotel.serviced,"complete without buying")
	for tier in 5:
		var kit := _reopen(hotel,base)
		check(kit.buy("vacuum"),"paid vacuum")
		if tier==0 or tier==4:
			_fund_gap(kit)
		for i in tier:
			check(kit.buy("motor"),"paid motor")
		if tier == 0:
			for id in ["walk","walk","walk","sprint","shock","shock","overdrive","overdrive"]:
				check(kit.buy(id),"extras before drive")
			var recovery := _reopen(kit,base)
			check(kit.cash==2 and not recovery.affordable("motor"),"extras first leaves two dollars")
			for trip in 2:
				check(recovery.deposit(84) and recovery.unload()==84 and recovery.affordable("motor")==bool(trip),"two retail recovery loads")
			check(kit.belt.activate("overdrive"),"live ability during service")
		check(kit.deposit(13),"small freight before claim")
		_claim(kit,base,[108,268,608,1228,1228][tier])
		if tier == 0:
			check(kit.cash==110 and kit.capacity()==100000 and kit.power()==650,"ten loads restore practical access")
		if tier == 4:
			check(kit.level("motor")==4 and kit.cash==2030,"preserve paid Motor IV without refunding it")

func _fund_gap(kit: Store) -> void:
	var left := 1380
	while left:
		var n := mini(kit.capacity(),left)
		check(kit.deposit(n) and kit.unload()>0,"retail recovery by bounded freight sale")
		left -= n

func _clear_hotel(kit: Store) -> void:
	for room in 2:
		var left: int = ROOMS[room]
		while left>0:
			var n := mini(left,kit.capacity())
			if not check(kit.deposit_hotel(n,room),"hand lot"):
				return
			kit.unload()
			left -= n
		kit.cash += 150 if room==0 else 350

func _claim(kit: Store, progress: Progress, expected: int) -> void:
	var old := kit.snapshot()
	check(not kit.service_ready(false) and not kit.claim_service(false) and kit.snapshot()==old,"incomplete hotel rejected")
	check(kit.service_ready(true) and kit.service_refund()==expected and kit.snapshot()==old,"explicit service preview is pure")
	check(kit.claim_service(true) and kit.serviced,"claim at counter")
	check(kit.level("vacuum")==1 and kit.level("motor")==maxi(old.levels.motor,3) and kit.cash==old.cash+expected,"only purchased invoices reimbursed")
	check(kit.count==old.count and kit.carry==old.carry and kit.belt.snapshot()==old.belt,"preserve bag, residue and belt")
	var reopened := _reopen(kit,progress)
	for s: Store in [kit,reopened]:
		var state := s.snapshot()
		check(s.serviced and not s.service_ready(true) and not s.claim_service(true) and s.snapshot()==state,"claim cannot be repeated")
	print("SERVICE motor=",old.levels.motor," refund=",expected," cash=",kit.cash," capacity=",kit.capacity())
