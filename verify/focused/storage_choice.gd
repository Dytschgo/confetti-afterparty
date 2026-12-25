extends SceneTree
## Staged JSON kit snapshots only. Never opens a real save or initializes a scene.
const Kit = preload("res://game/campaign/supplies.gd")
const Tour = preload("res://game/scale/tour.gd")
const Progress = preload("res://game/campaign/milestones.gd")
const OLD := [84,192,1200,100000,220000,520000,1200000,2500000,4800000,8600000,16000000,25600000]
const NEW := [84,192,1200,100000,400000,1100000,3000000,6000000,13000000,14500000,16000000,25600000]
var checks := 0
var failed := 0

func check(ok: bool, tag: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		if failed <= 10:
			printerr("FAIL ", tag)
	return ok

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save-dir="):
			path = arg.trim_prefix("--save-dir=")
	if not path.is_absolute_path() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	for motor in OLD.size():
		for bag in 5:
			for perk in 3:
				_matrix(motor,bag,perk,0)
				_matrix(motor,bag,perk,120000000)
	_matrix(8,4,1,15000000) # Former cap between old and new VIII with Bag IV.
	_mixed()
	_burst(false)
	_burst(true)
	print("FOCUSED storage-choice ", "PASS" if failed==0 else "FAIL", " checks=",checks," failures=",failed)
	quit(0 if failed==0 else 1)

func _read(data: Dictionary, items: Dictionary, bag := 0, money := 0) -> Kit:
	var perks := Progress.new()
	perks.perks.bag = bag
	perks.perks.money = money
	var k := Kit.new()
	k.items = items.duplicate()
	k.bonuses(perks)
	if not check(k.restore(JSON.parse_string(JSON.stringify(data))),"restore motor %s"%data.levels.motor):
		return null
	return k

func _matrix(motor: int, bag: int, perk: int, former: int) -> void:
	var data := Kit.new().snapshot()
	data.levels.vacuum = 1
	data.levels.motor = motor
	data.levels.bag = bag
	data.levels.shock = 1
	data.former_capacity = former
	var factor := 100 + 50*perk
	var prior := maxi(former,int(OLD[motor])*(4+bag)/4)*factor/100+16
	var target := maxi(former,int(NEW[motor])*(4+bag)/4)*factor/100+16
	data.count = prior
	var k := _read(data,{"skate":true,"key101":true},perk)
	var tag := "motor=%d bag=%d perk=%d former=%d"%[motor,bag,perk,former]
	if not k or not check(k.capacity()==target and k.count==prior and k.pending()==prior and target>=prior,tag):
		return
	if target>prior:
		check(k.deposit(target-prior) and k.pending()==target,tag+" expanded")
	check(not k.deposit(1) and not k.deposit_hotel(1,0) and k.pending()==target,tag+" full")
	var saved := k.snapshot()
	saved.count = target+1
	var reject := Kit.new()
	var bonus := Progress.new()
	bonus.perks.bag = perk
	reject.bonuses(bonus)
	reject.items = k.items.duplicate()
	check(not reject.restore(saved),tag+" reject over-cap")
	saved.count = target-1
	k = _read(saved,{"skate":true,"key101":true},perk)
	if not k:
		return
	check(not k.deposit(2) and not k.record_intake(0,false) and k.belt.charge==0,tag+" miss")
	check(k.deposit(1) and k.record_intake(1,false) and k.belt.charge==1
			and k.pending()==target and k.count==target,tag+" one slot")

func _mixed() -> void:
	# Old IV partial, five premium hotel pieces plus 110k Tour. Tail was already deposited.
	var data := Kit.new().snapshot()
	data.levels.vacuum = 1
	data.levels.motor = 4
	data.levels.tips = 1
	data.count = 110005
	data.hotel_count = 5
	data.hotel_due = 20
	data.split_tail = 250
	data.split_tips = 1
	data.carry = 700000
	data.cash = 240
	var k := _read(data,{},0,1)
	if not k:
		return
	check(k.capacity()==400000 and k.pending()==330031 and k.freight()==110000,"legacy premium and tail")
	check(k.buy("tips") and k.cash==0 and k.pending()==495031,"Tip II reprices live only")
	k = _read(k.snapshot(),{},0,1)
	if not k:
		return
	var tour := Tour.new()
	tour.stage = 1
	tour.kit = k
	check(tour.collect(1) and tour.pending_cash()==495035 and k.hotel_due==20,"mixed fresh pickup")
	# (110001*3+20)*1.5 + .700000 + 250*11*150/1e6 = 495035.612500
	check(tour.unload()==495035 and k.cash==495035 and k.carry==612500,"mixed paid and carry")
	tour.kit = _read(k.snapshot(),{},0,1)
	if not tour.kit:
		return
	check(tour.bin==0 and tour.kit.split_tail==0 and tour.pending_cash()==0 and tour.unload()==0
			and tour.cash==495035 and tour.kit.carry==612500,"cold second unload is inert")

func _burst(rollers: bool) -> void:
	var data := Kit.new().snapshot()
	data.levels.vacuum = 1
	data.levels.motor = 8
	data.levels.bag = 4
	data.levels.shock = 4
	# Real former full VIII with five earlier keys. Reach the 25M boundary after expansion.
	data.count = 9600020
	var k := _read(data,{"skate":true,"key101":true,"key102":true,"key103":true,"key104":true,"key105":true})
	if not k:
		return
	var tour := Tour.new()
	tour.stage = 8 if rollers else 5
	tour.kit = k
	tour.removed = k.count
	for i in 24:
		check(tour.collect(1) and k.record_intake(1,false),"charge from productive pulls")
	check(tour.collect(25000000-tour.bin) and tour.capacity()-tour.bin==1000020 and k.belt.ready("shock"),"25M headroom")
	var power := k.shock_power({"rollers":rollers})
	check(power==(950400 if rollers else 316800),"Q IV contextual power")
	if rollers:
		check(tour.collect(tour.capacity()-tour.bin-1) and not tour.collect(2),"roller one slot left")
	var take := mini(power,tour.capacity()-tour.bin)
	check(take==(1 if rollers else 316800) and tour.collect(take) and k.record_intake(take,true),"bounded productive Q")
	check(k.belt.charge==0 and not k.record_intake(0,true) and tour.pending_cash()==tour.removed,"charge and credit")
	var due := tour.removed
	check(tour.unload()==due and tour.unload()==0 and tour.cash==due,"one full sale")
