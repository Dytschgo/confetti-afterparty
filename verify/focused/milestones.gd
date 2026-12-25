extends SceneTree
## In-memory JSON round trips. No player profiles or graphics needed.
const Old = preload("res://verify/focused/old_perks.gd")
const Model = preload("res://game/campaign/milestones.gd")
const Tour = preload("res://game/scale/tour.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func reopened(m: Model) -> Model:
	var next := Model.new()
	check(next.restore(JSON.parse_string(JSON.stringify(m.snapshot()))) and next.snapshot() == m.snapshot(), "JSON round trip")
	return next

func _run() -> void:
	_old_bonuses()
	_billion()
	_laps()
	_migration()
	_bad_data()
	check(checks >= 90,"all sections completed")
	print("FOCUSED milestones %s: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _old_bonuses() -> void:
	var m := Model.new()
	check(m.money_percent()==100 and m.bag_percent()==100 and m.power_percent()==100 and m.speed_percent()==100,"base multipliers")
	check(m.credit(0,0,520)==520 and m.credit(0,1,1380)==1380,"both hotel masks")
	check(m.credit(0,2,1000000)==1000000 and m.credit(0,3,3000000)==3000000 and m.credit(0,4,998100)==998100 and m.lifetime==5000000,"five million")
	m = reopened(m)
	check(m.credit(0,4,998100)==0 and m.credit(0,4,111)==0 and m.credit(0,1,1380)==0 and m.lifetime==5000000,"replay and older source")
	check(Old.spend(m,["money","bag","power"]) and m.run==1,"a save with three bonuses")
	m = reopened(m)
	check(m.money_percent()==150 and m.bag_percent()==150 and m.power_percent()==135 and m.speed_percent()==100,"old bonuses still apply")
	var tampered := m.snapshot()
	tampered.perks.speed = 1
	check(not m.restore(tampered) and not Model.new().restore(tampered),"no unearned permanent tier")
	tampered = m.snapshot()
	tampered.lifetime += 1
	check(not m.restore(tampered),"a closed run cannot gain pickups")
	tampered = m.snapshot()
	tampered.run += 1
	check(not m.restore(tampered),"no unpaid partial replay")
	check(m.credit(0,4,10000000)==0 and m.credit(1,0,520)==520 and m.lifetime==5000520,"previous run cannot replay")
	check(m.fresh_campaign() and m.run==2 and m.new_games==1 and m.money_percent()==150 and m.lifetime==5000520,"a new run keeps the count and the old bonuses")
	m = reopened(m)
	check(m.credit(1,0,520)==0 and m.credit(2,0,520)==520,"the new run counts from zero")

func _billion() -> void:
	var m := Model.new()
	var expected := 0
	for cycle in 3:
		for room in 11:
			var volume: int = [520,1380][room] if room<2 else Tour.TOTALS[room-2]
			check(m.credit(cycle,room,volume-1)==volume-1 and m.credit(cycle,room,volume)==1 and m.credit(cycle,room,volume)==0,"all main paper once")
			expected += volume
			if room in [6,9,10]:
				check(m.credit(cycle,room,640,0,true)==640 and m.credit(cycle,room,1920,0,true)==1280 and m.credit(cycle,room,1920,0,true)==0,"three distinct service jobs per cycle")
				expected += 1920
		check(m.lifetime==expected and expected==(cycle+1)*414007660,"complete run conserved")
		check(m.fresh_campaign(),"next run")
		m = reopened(m)
	check(m.lifetime>1000000000 and m.new_games==3 and m.run==3,"past a billion over three runs")

func _laps() -> void:
	var m := Model.new()
	m.credit(0,1,100)
	m.credit(0,2,830000)
	m.credit(0,6,77,0,true)
	check(m.credit(0,2,0,1)==0 and m.credit(0,2,888888,0)==0,"zero pickup lap rollover rejects old arrivals")
	m = reopened(m)
	check(m.credit(0,2,830000,1)==830000 and m.credit(0,6,77,1,true)==77 and m.credit(0,1,100)==0,"new lap counts Tour and service only")
	check(m.lifetime==1660254,"cumulative laps")
	check(Old.spend(m,["money"]),"a bonus after an encore")
	m = reopened(m)
	check(m.credit(1,2,1)==1 and m.credit(0,2,1000000,1)==0,"lap zero on new run")

func _migration() -> void:
	var m := Model.new()
	var dto := {"stage":4,"laps":0,"removed":1500000,"medals":5,"field":{"live":58500000,"service":[0,640,200,false]}}
	check(m.import_legacy([520,1100],dto) and m.lifetime==12502700,"hotel + two proven prior rooms + active room and partial maintenance")
	m = reopened(m)
	check(not m.import_legacy([520,1100],dto) and m.credit(0,2,1000000)==0 and m.credit(0,6,1500000)==0 and m.credit(0,6,1080,0,true)==0,"reopen proof exactly once")
	check(m.credit(0,6,1920,0,true)==840,"last real service papers")
	var encore := Model.new()
	check(encore.import_legacy([0,0],{"stage":0,"removed":100,"laps":3,"medals":33}) and encore.lifetime==101000100,"old medals once without multiplying by laps")
	encore = reopened(encore)
	check(encore.credit(0,2,100,3)==0 and encore.credit(0,7,1,3)==1,"earlier medals do not prefill future fields")
	var full := Model.new()
	check(full.import_legacy([0,0],{"stage":0,"removed":1000000,"medals":1}) and full.lifetime==1000000,"current medal counted once")
	var hotel := Model.new()
	check(hotel.import_legacy([519,0],{}) and hotel.credit(0,0,520)==1,"hotel only")
	for bad in [{"stage":0,"removed":0,"medals":7},{"stage":1,"removed":20,"field":{"live":2999000}},{"stage":4,"removed":0,"field":{"service":[0,1,0,true]}},{"stage":7,"removed":1,"field":{"service":[0,-1,0,false]}}]:
		var empty := Model.new()
		check(not empty.import_legacy([20,0],bad) and empty.lifetime==0,"reject inconsistent migration")

func _bad_data() -> void:
	var m := Model.new()
	check(m.credit(1,2,1)<0 and m.credit(0,2,-1)<0 and m.credit(0,10,100000001)<0 and m.credit(0,2,3,0,true)<0 and m.credit(0,6,1921,0,true)<0 and m.credit(0,2,100,2)<0,"source bounds")
	m.credit(0,2,1000000)
	var source := m.snapshot()
	for bad in [null,{},true,[],42]:
		check(not m.restore(bad) and m.snapshot()==source,"not a snapshot")
	for entry in [["lifetime",1000001],["run",1],["lap",2],["closed_laps",-1],["version",2],["marks",[]],["perks",{}]]:
		var bad := source.duplicate(true)
		bad[entry[0]] = entry[1]
		check(not Model.new().restore(bad),"reject invalid "+str(entry[0]))
	for value in [false,1.1,-1,INF,NAN,"1",3]:
		var bad := source.duplicate(true)
		bad.perks.bag = value
		check(not Model.new().restore(bad),"tier "+str(value))
	var over_limit := source.duplicate(true)
	over_limit.marks[0] = 521
	over_limit.lifetime += 521
	check(not m.restore(over_limit),"over-capacity lobby")
	m.credit(0,1,10)
	check(not m.restore(source) and m.lifetime==1000010,"stale ledger cannot erase progress")
	source.marks[0] = 100
	source.perks.money = 1
	check(m.snapshot().marks[0]==0 and m.money_percent()==100,"snapshot has no aliases")
