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
const PURCHASES := 171
const BUDGET := 1187641968
var t := Fixture.new("collection-economy")
const EQUIPMENT := Kit.Trial.EQUIPMENT

func _initialize() -> void:
	_run.call_deferred()

func _simulate(label: String, share := 1.0) -> void:
	var player := Shopper.new(label)
	var kit := player.kit
	var total := 0
	var foil := 0
	var percent := 0
	for room: int in Journey.Identity.ORDER+[Journey.WORKS]:
		var size: int = Journey.TOTALS[room] if room<Journey.WORKS else Works.TOTAL
		var available := roundi(size*share)
		var swept := 0
		var before := player.purchases
		var entry := player.rate()
		player.fittings.clear()
		while swept<available:
			var keep_bag := room==Journey.WORKS and label=="carry"
			var pieces := mini(available-swept,mini(kit.capacity()-kit.count,maxi(1,size/10)))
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
				t.check(kit.count==40000000 and kit.level("motor")==11 and kit.pending()==80000000,
					"the Works can fit the final Motor without emptying the bag")
			if player.purchases==PURCHASES and not percent:
				percent = ceili(100.0*swept/size)
				print("MAX %s room %d at %d%%" % [label,room,percent])
		print("ECON %s %d  base %d  foil %d  earned %d  purchases %d (+%d)  cash %d  luck %d tips %d motor %.1f rate %.0f>%.0f fittings %s" % [label,room,total,foil,kit.cash+player.spent,player.purchases,player.purchases-before,kit.cash,kit.level("luck"),kit.level("tips"),player.drive(),entry,player.rate(),player.fittings])
		if label=="route" and room in [1,2,4,6]:
			var bands := {1:[8,20],2:[24,36],4:[44,60],6:[70,85]}
			var progress := 100.0 * player.purchases / PURCHASES
			t.check(progress>=bands[room][0] and progress<=bands[room][1],"paced at "+str(room))
		if room==8:
			t.check(player.drive()<=8.0,"Foundry cannot sell the final three drives "+label)
			if label=="bank":
				t.check(kit.level("tips")==10 and kit.level("luck")==5 and kit.cash>107153030,"stage 7 can still bank an entire Motor line")
		if label in ["route","eco","motor","bank"] and room>=2:
			t.check(player.rate()>entry*1.2 and not player.fittings.is_empty() and player.fittings[0]<0.8*size,"stronger before cleanup in room %d %s"%[room,label])
	for id: String in EQUIPMENT:
		t.check(kit.price(id)<0 and kit.level(id)==kit.max_level(id),"%s max %s" % [label,id])
	var extras := Journey.Tour.RIPTIDE_PRICE+Journey.Tour.TEMPER_PRICE+Valley.HELP.tonic+Valley.HELP.second_try
	t.check(player.spent==BUDGET and player.purchases==PURCHASES,"all equipment, no skill spending "+label)
	t.check(player.final_room==Journey.WORKS and player.final_at>=Works.TOTAL*35/100,"final Motor belongs in the Works "+label)
	t.check(percent>0 and percent<100,"finish before the last sweep "+label)
	t.check(kit.cash>=extras,"money for optional fight help and both fittings "+label)
	var copy := Kit.new(true)
	t.check(copy.restore(kit.snapshot()) and copy.cash==kit.cash,"reload maximum equipment "+label)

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
	_drive_stops()
	for build in ["route","eco","motor","bank","carry","tips-last","luck-last"]:
		_simulate(build)
	_simulate("reserve",0.90)
	t.finish(self)

func _drive_stops() -> void:
	# A funded player with every guest key still has to clean the named
	# floor. Test both sides of each boundary, including rooms out of ID order.
	var player := Shopper.new()
	var game := player.game
	var kit := player.kit
	kit.cash = 2000000000
	for room in range(2,Journey.WORKS):
		kit.items[Journey.Identity.guest_key(room)] = true
	t.check(kit.buy("vacuum"),"buy the vac for the drive tour")
	for i in 6:
		t.check(game.drive_gate().is_empty() and game.buy("motor"),"opening purchases stay in the Lobby")
	var stops := [[1,20],[1,70],[2,5],[2,45],[3,15],[3,50],[4,15],[4,50],[5,15],[5,50],
			[8,15],[8,50],[6,15],[6,50],[9,25],[10,30],[7,30],[11,35]]
	for step: Array in stops:
		var room: int = step[0]
		var total: int = Works.TOTAL if room==Journey.WORKS else Journey.TOTALS[room]
		var target: int = (total*step[1]+99)/100
		player.advance(room,target-1)
		var gate := game.drive_gate()
		var before := kit.snapshot()
		t.check(gate.get("room")==room and gate.get("target")==target and gate.get("cleaned")==target-1,
				"the shop names the actual next stop "+str(step))
		t.check(not game.buy("motor") and not kit.grant_free_upgrade("motor") and not "motor" in kit.eligible_free_upgrades()
				and kit.snapshot()==before,"one piece early, even with all keys "+str(step))
		player.advance(room,target)
		var first := kit.half_next("motor")
		if room>=2:
			t.check(kit.deposit(1) and game.fitting_notice().contains("Motor ") and not game.fitting_notice(),
				"one reminder per part even when carrying paper "+str(step))
			game.seen_drive = game.unseen_drive()
			kit.unload()
			before = kit.snapshot()
		var power := kit.power()
		var cost := kit.price("motor")
		t.check(game.drive_gate().is_empty() and kit.affordable("motor") and (("motor" in kit.eligible_free_upgrades())!=first),
				"the first part alone cannot be turned into a whole-tier prize "+str(step))
		t.check(game.buy("motor") and kit.power()>power and kit.half("motor")==first and kit.cash==before.cash-cost,
				"exact purchase at "+str(step))
		if room==9:
			kit.levels.wide = 4
			t.check(kit.machine()==7 and not game.tour.fit_with_pumps(1) and game.tour.fit_with_pumps(2),
					"the Nautilus inlet can use both pumps during Tidal")
		var copy := Kit.new(true)
		t.check(copy.restore(kit.snapshot()) and copy.power()==kit.power() and copy.machine()==kit.machine(),"preserve fitted head "+str(step))
	t.check(kit.price("motor")==-1 and game.drive_gate().is_empty() and kit.power()==66528,"full power before the fight")
	player.advance(0,0)
	t.check(kit.power()==66528 and kit.machine()==8,"the final drive retains its full power at the hotel")

func _foil() -> void:
	var kit := Kit.new(true)
	kit.cash = 5000000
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
