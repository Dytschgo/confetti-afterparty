extends SceneTree
## Check prices, promotion rules, partial tips and both save generations without a viewport.
const Fixture = preload("res://verify/focused/fixture.gd")
const Tour = preload("res://game/scale/tour.gd")
var t := Fixture.new("tour-upgrades")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("tour-upgrades")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	_prices()
	_prestige_exits()
	_progress(path.path_join("progress"))
	_tips(path.path_join("tips"))
	_legacy(path.path_join("legacy"))
	_capacity(path.path_join("capacity"))
	_contract_storage(path.path_join("contract-storage"))
	_inherit(path.path_join("hotel"))
	t.finish(self)

func _prices() -> void:
	var a := Tour.new()
	var prices := {"motor":50,"wide":85,"speed":95,"bag":75,"tips":120,"empty":65,"shock":150}
	t.check(Tour.UPGRADE_IDS == prices.keys(),"the same seven equipment rows are available from the start")
	t.check(a.capacity()==200000 and a.power()==650 and is_equal_approx(a.radius(),0.72)
		and a.sweep_interval()==0.10 and a.quick_bonus()==0.0 and a.shock_multiplier()==8
		and a.shock_radius_bonus()==0.0 and a.charge_discount()==0,"legacy defaults")
	for tier in 4:
		for id: String in Tour.UPGRADE_IDS:
			var price: int = prices[id] * ((1<<tier) if id=="motor" else [1,6,36,216][tier])
			if id == "tips":
				price = [120,480,1920,7680][tier]
			elif id == "shock":
				price = [150,900,5400,24000][tier]
			t.check(a.upgrade_cost(id)==price and a.upgrade_level(id)==tier,"%s tier %d price"%[id,tier+1])
			a.cash = price-1
			t.check(not a.buy_upgrade(id) and a.cash==price-1 and a.upgrade_level(id)==tier,"short payment rejected")
			a.cash = price
			t.check(a.buy_upgrade(id) and a.cash==0 and a.upgrade_level(id)==tier+1,"exact debit and single level")
		var level := tier+1
		t.check(is_equal_approx(a.radius(),0.72+level*0.25) and a.capacity()==(200000+50000*level)*(4+level)/4,"wider brush and larger bin")
		t.check(is_equal_approx(a.sweep_interval(),0.1-level*0.01) and a.quick_bonus()==level*2.0,"speed and post-unload duration")
		t.check(a.shock_multiplier()==8+level*4 and is_equal_approx(a.shock_radius_bonus(),0.35*level)
			and a.charge_discount()==level*2,"Q tier changes volume, radius and recharge together")
	a.cash = 1000000
	for id: String in Tour.UPGRADE_IDS:
		t.check(a.upgrade_cost(id)==0 and not a.buy_upgrade(id) and a.upgrade_level(id)==4 and a.cash==1000000,"maximum "+id)
	t.check(not a.buy_upgrade("unknown") and a.cash==1000000 and a.upgrades.size()==6,"unknown row cannot debit")
	t.check(Tour.new().upgrades.values().max()==0,"independent profiles")

func _prestige_exits() -> void:
	var a := Tour.new()
	a.stage = 6
	a.rank = 4
	a.skills = [2,2,0]
	a.removed = a.quota()
	t.check(a.removed==28000000 and a.prestige_target()==60000000 and not a.can_earn_prestige_here()
		and not a.can_prestige(),"Ember cannot offer rank five at quota")
	a.removed = a.total()
	t.check(a.removed==40000000 and not a.can_earn_prestige_here() and not a.advance(2),
		"even perfect Ember falls short of rank five")
	t.check(a.advance(-1) and a.stage==7 and a.rank==4,"carry rank four to Tidal")
	a.removed = a.quota()
	t.check(a.removed==49000000 and a.can_earn_prestige_here() and not a.can_prestige()
		and not a.advance(2),"Tidal can promise prestige at quota but cannot award it yet")
	a.removed = a.total()
	t.check(a.removed==70000000 and a.can_prestige() and a.advance(2) and a.rank==5,
		"perfect Tidal earns the fifth promotion")
	var late := Tour.new()
	for i in 5:
		late.removed = late.quota()
		t.check(late.advance(-1) and late.rank==0,"skip promotion at early exit %d"%i)
	for branch in 3:
		late.removed = late.total()
		t.check(late.can_earn_prestige_here() and late.advance(branch),"catch up one rank per remaining exit")
	late.removed = late.total()
	t.check(late.stage==Tour.LAST and late.rank==3 and not late.can_earn_prestige_here()
		and not late.can_prestige() and not late.advance(0),"five early exits leave at most three promotions before the terminus")

func _progress(path: String) -> void:
	var a := Tour.new()
	a.cash = 700
	for id: String in Tour.UPGRADE_IDS:
		t.check(a.buy_upgrade(id),"buy first tier with the opening quota")
	var gear := a.upgrades.duplicate()
	for stage in 9:
		a.root = path
		t.check(a.stage==stage and a.upgrades==gear and a.upgrade_cost("shock")==900,"permanent gear in room %d"%stage)
		a.removed = a.total()-1234
		t.check(a.collect(1234),"complete room")
		a.unload()
		t.check(a.save({}),"save before advancing")
		var resumed := Tour.new()
		t.check(resumed.restore(path) and resumed.stage==stage and resumed.upgrades==gear
			and resumed.motor==a.motor and resumed.tip_tenths==a.tip_tenths and resumed.cash==a.cash,"restore equipment and money")
		a = resumed
		if stage < 5:
			t.check(a.advance([0,1,2,0,1][stage]) and a.upgrades==gear and a.motor==0 and a.tip_tenths==0 and a.cash==0,"prestige retains fittings only")
			a.cash = a.cost()
			t.check(a.buy_upgrade("motor"),"legacy motor price still follows promotion")
		elif stage < Tour.LAST:
			var cash := a.cash
			var tips := a.tip_tenths
			t.check(a.advance(-1) and a.upgrades==gear and a.motor==1 and a.cash==cash and a.tip_tenths==tips,"ordinary transfer preserves machine and credit")
	t.check(a.new_lap() and a.stage==0 and a.upgrades==gear and a.motor==0 and a.cash==0 and a.tip_tenths==0,"fittings survive a new lap")

func _tips(path: String) -> void:
	var a := Tour.new()
	a.root = path
	a.cash = 120
	t.check(a.buy_upgrade("tips") and a.collect(999) and a.pending_cash()==0 and a.unload()==0,"no early rounding")
	t.check(a.collect(8001) and a.pending_cash()==9 and a.unload()==9 and a.tip_tenths==9,"fraction banked")
	t.check(a.unload()==0 and a.tip_tenths==9 and a.save({}),"repeat cannot spend fraction")
	var b := Tour.new()
	t.check(b.restore(path) and b.collect(1000) and b.pending_cash()==2 and b.unload()==2 and b.cash==11
		and b.tip_tenths==0 and b.unload()==0,"exact carry through save and reload")
	for tier in 5:
		var split := Tour.new()
		split.upgrades.tips = tier
		for i in 100:
			split.collect(100)
			split.unload()
		t.check(split.cash==10+tier and split.tip_tenths==0,"small deposits conserve tips at tier %d"%tier)

func _write(path: String, slot: int, body: Dictionary) -> void:
	var text := JSON.stringify(body)
	var f := FileAccess.open(path.path_join("tour-%d.save"%slot),FileAccess.WRITE)
	f.store_line(text.sha256_text())
	f.store_line(text)
	f.close()

func _inherit(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)
	_write(path,1,{"version":1,"seq":1,"stage":0,"rank":0,"skills":[0,0,0],
		"cash":360,"bin":611,"motor":2,"removed":8611,"medals":0,"field":{"legacy":true}})
	var a := Tour.new()
	t.check(a.restore(path) and a.generation==1,"read a pre-workshop tour")
	t.check(not a.inherit_hotel({}) and not a.inherit_hotel({"width":0.0,"vacuum":1,"cash":99,"motor":3,"shock":3}),"empty hotel does not import unrelated gear or money")
	for bad: Variant in [-1,4,2.5,true,"3",[],{},null,INF,NAN]:
		t.check(not a.inherit_hotel({"width":1,"unload":bad}) and a.upgrades.values().max()==0,"malformed tier rejects whole import "+str(bad))
	var hotel: Dictionary = JSON.parse_string('{"vacuum":1,"width":2,"speed":3,"capacity":1,"value":2,"unload":3}')
	var original := hotel.duplicate()
	var expected := {"wide":2,"speed":3,"bag":1,"tips":2,"empty":3,"shock":0}
	t.check(a.inherit_hotel(hotel) and a.upgrades==expected and hotel==original,"JSON hotel levels map to five fittings without mutating source")
	t.check(a.generation==1 and a.cash==360 and a.motor==2 and a.bin==611 and a.removed==8611 and a.tip_tenths==0,"import itself never spends, pays, empties or writes")
	t.check(not a.inherit_hotel(hotel) and a.upgrades==expected,"repeat import is idempotent")
	t.check(a.save(a.saved_field),"save inherited fittings")
	var b := Tour.new()
	t.check(b.restore(path) and b.generation==2 and b.upgrades==expected and b.saved_field=={"legacy":true}
		and b.cash==360 and b.bin==611 and b.motor==2 and not b.inherit_hotel(hotel),"reload inherited legacy tour once")
	b.upgrades.speed = 4
	b.upgrades.shock = 2
	b.tip_tenths = 7
	t.check(b.inherit_hotel({"width":1,"speed":3,"capacity":3,"shock":3}) and b.upgrades.bag==3
		and b.upgrades.wide==2 and b.upgrades.speed==4 and b.upgrades.shock==2 and b.tip_tenths==7,"later hotel improvements preserve Tour-only tiers and tip remainder")
	t.check(not b.inherit_hotel({"capacity":2}) and b.upgrades.bag==3,"older hotel save cannot downgrade current gear")

func _capacity(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)
	var good := {"version":1,"seq":1,"stage":0,"rank":0,"skills":[0,0,0],"cash":80,
		"bin":200000,"motor":0,"removed":500000,"medals":0,"field":{}}
	_write(path,1,good)
	var bad := good.duplicate(true)
	bad.seq = 2
	bad.bin += 1
	_write(path,0,bad)
	var a := Tour.new()
	t.check(a.restore(path) and a.generation==1 and a.bin==a.capacity(),"legacy overfill falls back to exact full bag")
	a.stage = 1
	a.rank = 1
	a.skills = [0,0,1]
	a.motor = 1
	a.upgrades.bag = 4
	a.bin = 2000000
	a.removed = a.bin + 1
	t.check(a.save({}),"save fully expanded bag")
	bad.seq = 3
	bad.bin = 500000
	_write(path,1,bad)
	var b := Tour.new()
	t.check(b.restore(path) and b.generation==2 and b.bin==2000000 and b.bin==b.capacity(),"validate each slot using its own motor, rank, logistics and bag")
	var over := JSON.parse_string(FileAccess.get_file_as_string(path.path_join("tour-0.save")).get_slice("\n",1)) as Dictionary
	over.bin += 1
	_write(path,0,over)
	t.check(not Tour.new().restore(path),"two overfilled slots are refused")

func _contract_storage(path: String) -> void:
	var a := Tour.new()
	for room in Tour.TOTALS.size():
		a.stage = room
		var previous := 0
		for promotion in 6:
			a.rank = promotion
			var slots := a.capacity()
			t.check(slots>previous,"rank increases storage in room %d at rank %d"%[room,promotion])
			if room<=2 or promotion==mini(room,5):
				t.check(slots==(200000 << promotion),"small contracts and standard progression unchanged")
			previous = slots
	a.stage = 5
	a.rank = 0
	a.root = path
	t.check(a.capacity()==1600000,"Aurora stock relief is bounded at eight times base")
	a.motor = 4
	t.check(a.capacity()==3200000,"motor doubles large-contract storage")
	a.upgrades.bag = 4
	t.check(a.capacity()==6400000,"Roomy Bag doubles expanded storage")
	t.check(a.collect(800000) and a.save({}),"save at the previous rank-zero limit")
	var resumed := Tour.new()
	t.check(resumed.restore(path) and resumed.bin==800000 and resumed.pending_cash()==800,"old load and credit remain intact")
	t.check(resumed.collect(5600000) and not resumed.collect(1) and resumed.save({}),"stop at the new bin limit")
	var b := Tour.new()
	t.check(b.restore(path) and b.bin==6400000 and b.capacity()==b.bin,"new full load survives save validation")
	var stops := 0
	while b.removed<b.total():
		stops += 1
		if stops>15 or b.unload()!=6400 or not b.collect(mini(b.capacity(),b.total()-b.removed)):
			t.check(false,"unexpected Aurora collection or payment")
			return
	t.check(stops==15 and b.unload()==4000 and b.unload()==0 and b.cash==100000,"15 interruptions and final sale pay exactly once")

	t.check(b.advance(-1) and b.stage==6 and b.capacity()==6400000,"Aurora storage travels to Ember")
	t.check(b.collect(6400000) and b.save({}),"save an expanded Ember bin")
	var ember := Tour.new()
	t.check(ember.restore(path) and ember.stage==6 and ember.bin==6400000,"expanded Ember load reopens")
	b.bin += 1
	b.removed += 1
	var fallback := Tour.new()
	t.check(b.save({}) and b.generation==ember.generation+1 and fallback.restore(path)
		and fallback.generation==ember.generation and fallback.stage==6 and fallback.bin==6400000,
		"fresh profile rejects overfill and loads the prior Ember generation")

func _legacy(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)
	var good := {"version":1,"seq":3,"stage":0,"rank":0,"skills":[0,0,0],"cash":90,
		"bin":123,"motor":2,"removed":123,"medals":0,"field":{}}
	_write(path,1,good)
	var a := Tour.new()
	t.check(a.restore(path) and a.motor==2 and a.bin==123 and a.cash==90 and a.upgrades.values().max()==0,"legacy v1 motor and bin")
	var newer := good.duplicate(true)
	newer.seq = 4
	newer.upgrades = a.upgrades.duplicate()
	newer.upgrades.shock = 2
	newer.tip_tenths = 0
	newer.cash = 8
	for value: Variant in [-1,5,0.5,"2",true,null,{},[]]:
		var bad := newer.duplicate(true)
		bad.upgrades.shock = value
		_write(path,0,bad)
		var b := Tour.new()
		t.check(b.restore(path) and b.cash==90 and b.generation==3 and b.upgrade_level("shock")==0,"skip malformed gear "+str(value))
	for fault in ["missing","extra","gear","remainder","fraction","unearned"]:
		var bad := newer.duplicate(true)
		match fault:
			"missing": bad.upgrades.erase("speed")
			"extra": bad.upgrades.motor = 1
			"gear": bad.upgrades = []
			"remainder": bad.erase("tip_tenths")
			"fraction": bad.tip_tenths = 10
			"unearned": bad.tip_tenths = 2
		_write(path,0,bad)
		var b := Tour.new()
		t.check(b.restore(path) and b.generation==3 and b.cash==90,"skip invalid record "+fault)
	_write(path,0,newer)
	good.seq = 5
	_write(path,1,good)
	var old := Tour.new()
	t.check(old.restore(path) and old.generation==5 and old.upgrade_level("shock")==0,"latest pre-workshop save clears stale equipment")
