extends SceneTree
## Buy equipment through real shop quotes. No skill purchases, respecs,
## free service, postcards, key prizes, inherited perks or replay income.
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Kit = Journey.Kit
const Foil = Journey.Tour.Foil
const Works = preload("res://game/factory/valley/valley_paper.gd")
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const Shopper = preload("res://verify/focused/collection_shopper.gd")
const PURCHASES := 193
const BUDGET := 1_546_058_778
# Entry purchases and gross earnings precede the first Works pickup.
# Paid steps, cash and Motor are the final state. Finish is the Works
# percentage when every track is complete, or zero if some remain open.
const OUTCOMES := {
	"route": {"entry":187, "gross":1114059213, "paid":193, "cash":118000435, "motor":11, "finish":80},
	"eco": {"entry":187, "gross":1141982728, "paid":193, "cash":145923950, "motor":11, "finish":80},
	"motor": {"entry":186, "gross":1073590710, "paid":193, "cash":77531932, "motor":11, "finish":90},
	"bank": {"entry":182, "gross":1147478890, "paid":193, "cash":151420112, "motor":11, "finish":80},
	"carry": {"entry":187, "gross":1114059213, "paid":193, "cash":118000435, "motor":11, "finish":100},
	"checkpoint": {"entry":187, "gross":1114059213, "paid":193, "cash":118000435, "motor":11, "finish":100},
	"bag-only": {"entry":187, "gross":1110497252, "paid":193, "cash":114438474, "motor":11, "finish":100},
	"tips-last": {"entry":160, "gross":720578884, "paid":189, "cash":43120106, "motor":9.5, "finish":0},
	"luck-last": {"entry":174, "gross":793891294, "paid":190, "cash":25932516, "motor":9.5, "finish":0},
	"low": {"entry":141, "gross":414001900, "paid":146, "cash":19320727, "motor":8, "finish":0},
	"reserve": {"entry":184, "gross":997206400, "paid":192, "cash":47897622, "motor":10.5, "finish":0},
}
const BY_STAGE := {
	"route":[11,23,58,79,102,124,139,155,168,179,187,193],
	"eco":[11,23,58,80,101,123,140,157,169,180,187,193],
	"motor":[11,23,58,78,99,117,134,150,164,177,186,193],
}
var t := Fixture.new("collection-economy")
const EQUIPMENT := Kit.Trial.EQUIPMENT

func _initialize() -> void:
	_run.call_deferred()

func _simulate(label: String, share := 1.0) -> void:
	var player := Shopper.new(label)
	var kit := player.kit
	var expected: Dictionary = OUTCOMES[label]
	var total := 0
	var foil := 0
	var percent := 0
	var stage := 0
	for room: int in Journey.Identity.ORDER+[Journey.WORKS]:
		var size: int = Journey.TOTALS[room] if room<Journey.WORKS else Works.TOTAL
		var available := roundi(size*share)
		var swept := 0
		var before := player.purchases
		var entry := player.rate()
		var cleanup := 0.0
		if room==Journey.WORKS:
			t.check(before==expected.entry and kit.cash+player.spent==expected.gross,
				"purchases and income before sweeping the Works "+label)
		player.fittings.clear()
		while swept<available:
			var keep_bag := room==Journey.WORKS and label=="carry"
			var pieces := mini(available-swept,mini(kit.capacity()-kit.count,maxi(1,size/10)))
			if not cleanup and swept+pieces>size*4/5:
				cleanup = player.rate()
			var ok := kit.deposit_hotel(pieces,room) if room<2 else kit.deposit(pieces)
			if not ok or pieces<=0:
				t.check(false,"deposit at %d" % room)
				return
			swept += pieces
			total += pieces
			foil += Foil.pickup(kit,room,swept,pieces)
			if not keep_bag or kit.count==kit.capacity() or swept==size:
				kit.unload()
			if not t.check(player.shop(room,swept),"valid purchases on "+label):
				return
			if keep_bag and swept==size*4/10:
				t.check(kit.count==40000000 and player.drive()==9.5 and kit.pending()==80000000
					and kit.cash<kit.price("motor") and kit.cash+kit.pending()>=kit.price("motor"),
					"pending paper cannot buy the second half of Motor X")
			if player.purchases==PURCHASES and not percent:
				t.check(room==Journey.WORKS,"first full loadout in the Works "+label)
				percent = ceili(100.0*swept/size)
				print("MAX %s room %d at %d%%" % [label,room,percent])
		print("ECON %s %d  base %d  foil %d  earned %d  purchases %d (+%d)  cash %d  luck %d tips %.1f motor %.1f rate %.0f>%.0f fittings %s" % [label,room,total,foil,kit.cash+player.spent,player.purchases,player.purchases-before,kit.cash,kit.level("luck"),kit.progress("tips"),player.drive(),entry,cleanup,player.fittings])
		if label in BY_STAGE:
			t.check(player.purchases==BY_STAGE[label][stage],"paced purchases in room %d %s"%[room,label])
			if room>=Journey.Identity.HOTEL_COUNT:
				t.check(cleanup>entry*1.2,"stronger before cleanup in room %d %s"%[room,label])
		if label=="bank" and room==Journey.Activities.ORBIT:
			t.check(kit.level("tips")==10 and kit.level("luck")==5 and player.drive()==10
				and not kit.level("pull"),"saving reaches Motor X in Orbital at the cost of Pull Power")
		stage+=1
	t.check(player.purchases==expected.paid and kit.cash==expected.cash and player.drive()==expected.motor
		and percent==expected.finish,"final purchases, wallet, Motor and completion point "+label)
	var copy := Kit.new(true)
	if not t.check(copy.restore(kit.snapshot()) and copy.cash==kit.cash and copy.carry==kit.carry,"reload equipment "+label):
		return
	var steps := 0
	for id: String in EQUIPMENT:
		var complete := kit.level(id)==kit.max_level(id)
		steps+=copy.step_index(id)
		t.check(copy.progress(id)==kit.progress(id) and copy.price(id)==kit.price(id)
			and (kit.price(id)==-1 if complete else kit.price(id)>0),"%s reloads the next %s quote" % [label,id])
	t.check(steps==player.purchases and (steps==PURCHASES)==(player.spent==BUDGET),"paid steps reconcile "+label)
	if not expected.finish:
		t.check(player.final_room==-1 and kit.price("motor")>kit.cash and player.spent<BUDGET,
			"the unfinished Motor still has an unaffordable next part "+label)
		return
	if label=="bank":
		var tidal := Journey.Identity.room_for("tidal")
		t.check(player.final_room==tidal and player.final_at==Journey.TOTALS[tidal]*4/5,
			"saving for Motor XI buys it at 80% of Tidal without a room lock")
	else:
		t.check(player.final_room==Journey.WORKS and player.final_at==Works.TOTAL*expected.finish/100,
			"last Motor purchase "+label)
	var extras := Journey.Tour.RIPTIDE_PRICE+Journey.Tour.TEMPER_PRICE+Valley.HELP.tonic+Valley.HELP.second_try+Journey.Training.RESET_PRICE
	t.check(kit.cash>=extras,"money for both fight aids, both fittings and a skill reset "+label)

func _run() -> void:
	var kit := Kit.new(true)
	for id: String in EQUIPMENT:
		var cost := 0
		for price in kit.costs()[id]:
			cost += int(price)
		if id=="motor":
			cost += Kit.Trial.TUNE_COST.reduce(func(x,y):return x+y)
		print("TRACK %s  tiers %d  cost %d" % [id,kit.max_level(id),cost])
	_foil()
	_funded_lobby()
	_partial_income()
	_riptide()
	for build in ["route","eco","motor","bank","carry","tips-last","luck-last","low"]:
		_simulate(build)
	# Spending sensitivity only. Leaving 10% of every room is not a travel route.
	_simulate("reserve",0.90)
	t.finish(self)

# Give a fresh Lobby shopper enough cash to buy everything, even while
# carrying the first scrap. No room clear, key, service or milestone credit.
func _funded_lobby() -> void:
	var player := Shopper.new()
	var game := player.game
	var kit := player.kit
	kit.cash = BUDGET+37
	t.check(kit.affordable("bag") and not game.buy("motor") and kit.deposit_hotel(1,0),
		"Roomy Bag can precede the vacuum, Motor requires it")
	var steps := 0
	for id: String in EQUIPMENT:
		var previous := 0
		for step in kit.step_count(id):
			var cost := kit.price(id)
			var wallet := kit.cash
			var offer := kit.preview_upgrade(id)
			if cost<=previous or offer.get("price")!=cost or offer.get("step")!=step \
					or offer.get("part")!=kit.part_index(id)+1 or offer.get("parts")!=kit.part_count(id):
				t.check(false,"incorrect next quote for %s step %d"%[id,step+1])
				return
			previous = cost
			kit.cash = cost-1
			var short := kit.snapshot()
			if kit.affordable(id) or game.buy(id) or kit.snapshot()!=short:
				t.check(false,"one dollar short for %s step %d"%[id,step+1])
				return
			kit.cash = wallet
			if id=="motor" and kit.level(id)>=3:
				t.check(game.fitting_notice().contains("Motor ") and not game.fitting_notice(),
					"one reminder per part while carrying paper")
				game.seen_drive = game.unseen_drive()
			var power := kit.power()
			var slots := kit.capacity()
			var cents := kit.cents_per_piece()
			if not kit.affordable(id) or not game.buy(id) or kit.cash!=wallet-cost or kit.step_index(id)!=step+1:
				t.check(false,"funded Lobby purchase or change for %s step %d"%[id,step+1])
				return
			if (id in ["motor","pull"] and kit.power()<=power) or (id=="bag" and kit.capacity()<=slots) \
					or (id=="tips" and kit.cents_per_piece()-cents!=(10 if step<2 else 5)):
				t.check(false,"ineffective %s step %d"%[id,step+1])
				return
			steps+=1
			var copy := Kit.new(true)
			if not copy.restore(kit.snapshot()) or copy.price(id)!=kit.price(id) or copy.progress(id)!=kit.progress(id) \
					or copy.step_index(id)!=step+1 or copy.power()!=kit.power() \
					or copy.machine()!=kit.machine() or copy.capacity()!=kit.capacity() or copy.cents_per_piece()!=kit.cents_per_piece():
				t.check(false,"restore and next quote for %s step %d"%[id,step+1])
				return
		t.check(kit.price(id)==-1 and not game.buy(id) and kit.level(id)==kit.max_level(id),
			"no extra sale after the last "+id+" part")
		if id=="motor":
			t.check(kit.machine()==8 and kit.power()==54000,"Motor XI at full base power in the Lobby")
	t.check(steps==PURCHASES and kit.cash==37 and kit.power()==189000 and kit.capacity()==100000000
		and game.current==0 and game.visited==1 and not game.milestone.lifetime and kit.items.is_empty(),
		"all 193 purchases for the quoted budget with no other progress")

func _partial_income() -> void:
	var kit := Kit.new(true)
	kit.cash = 300000
	t.check(kit.buy("vacuum") and kit.buy("tips") and kit.buy("tips") and kit.deposit(3)
		and kit.price("tips")==90000 and kit.buy("tips") and kit.price("tips")==110000
		and kit.level("tips")==2 and kit.progress("tips")==2.5 and kit.cents_per_piece()==125,
		"Tip Jar III first installment already reprices a held bag")
	t.check(kit.unload()==3 and kit.carry==750000 and kit.deposit(1) and kit.unload()==2 and not kit.carry,
		"two small sales keep every cent at the half tier")
	t.check(kit.belt.set_build({"find":1,"annihilator":1},["annihilator","",""],["",""]),
		"equip an active skill for a fixed-rank power comparison")
	var active := kit.skill_power("annihilator")
	t.check(active>0 and kit.buy("motor") and kit.skill_power("annihilator")>active,
		"the first stock fitting improves active skill power")

func _riptide() -> void:
	var player := Shopper.new()
	var kit := player.kit
	var tour := player.game.tour
	kit.cash = BUDGET
	player.advance(Journey.Identity.room_for("tidal"),0)
	if not t.check(kit.buy("vacuum"),"buy the Tidal test vacuum"):
		return
	for id: String in ["motor","wide"]:
		var target := 7.5 if id=="motor" else 3.5
		while kit.progress(id)<target:
			if not kit.buy(id):
				t.check(false,"prepare the Tidal "+id+" test")
				return
	var narrow := Shopper.new()
	narrow.advance(Journey.Identity.room_for("tidal"),0)
	t.check(narrow.kit.restore(kit.snapshot()) and narrow.kit.buy("motor") and not narrow.game.tour.pumps_ready(2),
		"Motor VIII still needs the second half of Big Sweep IV")
	t.check(kit.buy("wide") and not tour.pumps_ready(2),"half of Motor VIII cannot power Riptide")
	t.check(kit.buy("motor") and not tour.fit_with_pumps(1) and tour.pumps_ready(2) and tour.pumps_ready(3),
		"completed Motor VIII, Big Sweep IV and two pumps qualify")
	player.advance(Journey.Identity.room_for("orbit"),0)
	t.check(not tour.fit_with_pumps(2),"the pumps only work in Tidal")
	player.advance(Journey.Identity.room_for("tidal"),0)
	kit.cash = Journey.Tour.RIPTIDE_PRICE-1
	t.check(not tour.fit_with_pumps(2),"the pump fitting still requires payment")
	kit.cash = 2*Journey.Tour.RIPTIDE_PRICE
	t.check(tour.fit_with_pumps(2) and tour.riptide and not tour.fit_with_pumps(3) and kit.cash==Journey.Tour.RIPTIDE_PRICE,
		"charge exactly once for the Tidal fitting")

func _foil() -> void:
	var kit := Kit.new(true)
	kit.cash = 12000000
	t.check(kit.buy("vacuum") and not kit.level("luck"),"a stock vacuum finds no foil")
	for rank in 6:
		if rank:
			t.check(kit.buy("luck") and kit.level("luck")==rank,"buy Luck "+str(rank))
		for room in 12:
			var start := 108 if room==0 else 0
			var earned := 0
			var before := kit.cash
			for n in range(1,501+start):
				earned += Foil.pickup(kit,room,n,1)
			var expected: int = Foil.VALUE[room]*rank*5
			t.check(earned==expected and kit.cash==before+expected and not Foil.total(room,start,rank),"per-piece foil, room %d Luck %d"%[room,rank])
			t.check(Foil.pickup(kit,room,500+start,500+start)==expected,"one large cast matches single pickups, room %d Luck %d"%[room,rank])
			t.check(not Foil.pickup(kit,room,408,0) and not Foil.pickup(kit,room,2,3),"invalid batches pay nothing")
			var sample := Foil.total(room,247+start,rank)
			t.check(Foil.pickup(kit,room,300+start,53)==3*rank*int(Foil.VALUE[room])-sample,"a partial hundred pays only the new finds")
	t.check(not kit.buy("luck") and kit.price("luck")==-1,"Luck caps at five finds per hundred")
