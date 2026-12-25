extends "res://verify/focused/journey_upgrade.gd"
## A synthetic, unspent journey-1.save from f65334a (before rate_version).
## Saved by Journey.checkpoint and read by the old Journey.open, not emitted
## by the code under test. The e7caa97 price formula is identical. Store the
## actual checksummed bytes as zlib/base64 to freeze both JSON and SHA256.
## Staged seed 4819, one money perk, $110k before purchases, 5 After Hours
## IDs, 3742 bulk, 845 already deposited, active C and X, primed Q.
const FROZEN := (
	"eNrtWM1u4zgMvs9j6OwNZDmO4wBzmAX2AfYcFIYiM4kQ2fJKsoOi6LsPKTlNOpiZ47aLtQs2Ji3+fBINkhZCioOqN3WRCyhr" +
	"KA4t59tcKa5aUW9rcSir6sh5K3gpDwe1aXO5ripR5hsh1wK+vDAfpAvQsl1wI2TsbAMYtnthEzivbc92ImMOJp0YnjEPtHq9" +
	"zeuMHWR/aRwoPQDb5RlT0p/xhldVLejpie2Kal1lbIC+1T2xqOWs7eJyAxMYH71JNY5J2NlgHS7M2FW3kFwO0SefTeJv0IOP" +
	"oUE3hOcoukpziQb84HQf4u1R90nPn61KTy0Ca52eUsCdPPVAa18xeAPSkZ/9URoPWfz/ROiNVmyXhMhhgPDGHmX/dn/DOLMe" +
	"QkA+4bNm7AjMqioz1kvnJKJsTlKjer4qk/ce7iJBBnqvg540IcxXCMPYa3Nycjhr5d/8TP65V7fz8+Mh6GDAJ8ErQfQX5Pbs" +
	"299//bnQQv8t+vqVZexbupbtWGihhRZaaKHfEMO2dbDUPFLTvufYO25Wm5quLa/FpsyLCpdI3c1P/+Ar8UT9ezdIfeqbd1MB" +
	"NpEXHaiN/WQN+7tpQ9mRjKR5I44xzSwqb3w7ohHBSdM5DGJbbEQZwzU6NEFqnHy265I6bzdpRRDmHvsAJrybimjYOUt3QoMF" +
	"p6lAUZwEjPr0k3Qt9A8zAxl8MBd0h4bI4AM6ka8wnDvExL/SpsSx5OWXW0FrrEOTzWCv4OIGzgIlB6n0vOOzzMlWj34O1cBJ" +
	"qufbOjpIHocGd/E/AnZj+u0BpxDZ0YxBBvQRCA+dBF0lTXuzdmd7eI46tzy4B3jLEfRm5BBFylgPbYNsMj1HsedZmfGf/z29" +
	"xkSikZUyYnQO5lQy0odGXmWCTgNsTOgizZ9+VjCYZuTiPdJgg0STpeBp4JvestnjMNinJB89qBQ2pRkZwTcIX5wQoeN71N6W" +
	"JTQDvlKazD4kQdTC8/up+7zYPvovH/2X/4b/eJ4fugXFx4cw78Jn2IYPjWHDP89ZfGgQ608QQ/X/OwxUDE5O6etkB600SeUI" +
	"0RreoVv6MrdPhQH9XLQx/kEQtLpQxeSx5CQl7DycvfvD9mSuT04PIfYz8RHVCtsNBsJDGZ9rp4Mwuvnj6FmnUoaFx90XUuGV" +
	"qSx5+IdK9nfxlW3i"
)
const BALANCE := 107792
const OLD := 39
const NEW := 16871
const CARRY := 357250

func _initialize() -> void:
	t = Fixture.new("price-migration")
	var path := Fixture.arg("save-dir")
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or args not in [PackedStringArray(["--save-dir="+path]),PackedStringArray(["--save-dir="+path,"--verify-v1"])] \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var base := Fixture.arg("save-dir")
	var folder := base.path_join("original")
	var raw := Marshalls.base64_to_raw(FROZEN).decompress(5562,FileAccess.COMPRESSION_DEFLATE)
	var source := folder.path_join("journey-1.save")
	if raw.size()!=5562 or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		quit(2)
		return
	var file := FileAccess.open(source,FileAccess.WRITE)
	if not file:
		quit(2)
		return
	file.store_buffer(raw)
	file.close()
	var r := Journey.Records.new()
	var v1 := r._read(source)
	if not t.check(not v1.is_empty() and not v1.kit.has("rate_version") and v1.hotel.pending==OLD,
			"old checksum, missing rate_version, real ledger pending"):
		t.finish(self)
		return
	var old_units := 836250 + 20*150*10000 + (3742+845)*12*150
	t.check(old_units==39092850 and int(old_units/1000000)==OLD,"independent old mixed price including split tail")
	var v1_only := Fixture.flag("verify-v1")
	var j := _open(folder)
	_held(j,v1,OLD if v1_only else NEW)
	for bogus in [OLD+1,NEW]:
		var forged := v1.duplicate(true)
		forged.hotel.pending = bogus
		_reject(base.path_join("wrong-old-%d"%bogus),forged)
	if v1_only:
		t.check(j.hotel.begin_unload() and j.hotel.step_unload(3.0,true)==OLD and j.kit.carry==92850,
			"old binary sells the original held bag at its legacy rate")
	else:
		_upgrade(base,j,v1)
		_split(base.path_join("split"))
	t.finish(self)

func _held(j: Journey, old: Dictionary, due: int) -> void:
	var k := j.kit
	t.check(not j.blocked and not j.records.damaged and j.current==1 and j.milestone.money_percent()==150
			and k.cash==BALANCE and k.count==3747 and k.hotel_count==5 and k.hotel_due==20
			and k.carry==836250 and k.split_tail==845,"held inventory, legacy guarantee, balance and fractional units")
	t.check(JSON.parse_string(JSON.stringify(k.levels))==old.kit.levels and JSON.parse_string(JSON.stringify(k.belt.snapshot()))==old.kit.belt
			and k.belt.ready("shock") and k.belt.slot("magnet").active and k.belt.slot("overdrive").active,
			"purchases, active durations and charged Q unchanged")
	t.check(j.hotel.pending==due and k.pending()==due and j.tour.pending_cash()==due,
			"one pending value across hotel and Tour: %d"%due)

func _seed(folder: String, data: Dictionary) -> bool:
	var r := Journey.Records.new()
	r.folder = folder
	return t.check(r.save(data) and not r._read(r.path(1)).is_empty(),"valid checksum for "+folder.get_file())

func _reject(folder: String, data: Dictionary) -> void:
	if _seed(folder,data):
		var j := _open(folder,false)
		t.check(j.blocked and not j.started,"reject "+folder.get_file()+" without a fallback slot")

func _upgrade(base: String, j: Journey, old: Dictionary) -> void:
	# All live freight receives the new price. The five hotel pieces retain
	# the higher $20 guarantee. Only the previously deposited tail uses v1.
	var units := 836250 + (20 + 3742*3)*150*10000 + 845*12*150
	t.check(units==NEW*1000000+CARRY,"new mixed total in millionths")
	if not t.check(j.checkpoint(),"save before unloading"):
		return
	var folder := j.records.folder
	var v2 := j.records._read(j.records.path(0))
	if not t.check(v2.kit.get("rate_version")==2 and v2.hotel.pending==NEW,"explicit v2 with recomputed pending"):
		return
	var early := v2.duplicate(true)
	early.kit.erase("split_tips")
	_donate(base.path_join("partial-v1"),old,3741)
	_donate(base.path_join("partial-v2"),early,3741)
	_donate(base.path_join("full-v2"),early,3742)
	var bad_rates := [-1,1.25,3,"2",null]
	for i in bad_rates.size():
		var invalid := v2.duplicate(true)
		invalid.kit.split_tips = bad_rates[i]
		_reject(base.path_join("invalid-tail-%d"%i),invalid)
	var orphan := v2.duplicate(true)
	orphan.kit.split_tail = 0
	orphan.hotel.pending = 16869
	_reject(base.path_join("rate-without-tail"),orphan)
	var forged := v2.duplicate(true)
	forged.hotel.pending = OLD
	_reject(base.path_join("v2-with-old-pending"),forged)
	var upgraded := _open(folder)
	_held(upgraded,old,NEW)
	var h := upgraded.hotel
	t.check(h.begin_unload() and h.step_unload(3.0,true)==NEW and not h.begin_unload()
			and h.step_unload(3.0,true)==0 and upgraded.tour.unload()==0,"one actual hotel sale, no second Tour payout")
	t.check(upgraded.checkpoint(),"save after sale")
	var paid := _open(folder)
	var k := paid.kit
	t.check(not paid.records.damaged and k.cash==BALANCE+NEW and k.count==0 and k.hotel_count==0 and k.hotel_due==0
			and k.carry==CARRY and k.split_tail==0 and k.pending()==0 and not paid.hotel.begin_unload()
			and JSON.parse_string(JSON.stringify(k.belt.snapshot()))==old.kit.belt,"paid reload cannot repeat either old tail or live stock")
	t.check(k.deposit_hotel(1,1) and k.hotel_due==3 and k.unload()==4 and k.carry==857250,
			"new After Hours scrap uses $1 plus tips with original carry")
	# Inverse edge. An older low hotel promise must not cap repricing.
	var less := old.duplicate(true)
	less.kit.hotel_due = 10
	less.hotel.pending = 24
	var lower := base.path_join("lower-guarantee")
	if _seed(lower,less):
		var low := _open(lower)
		t.check(low.kit.pending()==16863 and low.kit.unload()==16863 and low.kit.carry==857250,
				"five held hotel pieces reprice above a lower old guarantee")
	var future := v2.duplicate(true)
	future.kit.rate_version = 3
	_reject(base.path_join("future-rate"),future)
	var hotel_only := old.duplicate(true)
	hotel_only.kit.count = 5
	hotel_only.hotel.bag = 5
	hotel_only.hotel.pending = 30
	var deferred := base.path_join("hotel-only")
	if _seed(deferred,hotel_only):
		var stay := _open(deferred)
		t.check(stay.kit.unload()==30 and stay.kit.carry==836250 and stay.kit.split_tail==845
				and stay.checkpoint(),"hotel-only payment cannot redeem a previously deposited tail")
		var next := _open(deferred)
		t.check(next.kit.deposit(1) and next.kit.unload()==6 and next.kit.carry==857250
				and next.kit.split_tail==0 and next.kit.unload()==0,"next freight pays that tail once")


func _split(path: String) -> void:
	# A separate Tour at base price already deposited 900. The hotel had
	# Tip Jar I and the merged player buys II before their first sale.
	var h := Ledger.new()
	if not t.check(h.setup(4819,path),"create split hotel"):
		return
	h.campaign_started = true
	h.route_known = true
	h.prefer_tour = true
	h.cash = 1000
	t.check(h.buy("vacuum") and h.buy("value") and h.save_game(),"hotel Tip I")
	var r := Tour.new()
	r.root = path.path_join("grand-tour-v1")
	var field := Field.new()
	field.setup(r.total(),r.seed_value(),{},true,true)
	if not t.check(field.pull(Vector3(0,3,0),Vector3.DOWN,901,1.4)==901 and r.collect(900)
			and r.unload()==0 and r.collect(1) and r.save(field.snapshot()),"stage 900 deposited and one held"):
		return
	var j := _open(path)
	t.check(j.kit.pending()==2 and j.kit.buy("tips") and j.kit.pending()==3
			and j.checkpoint(),"900 at base plus one live at II, no whole-dollar carry yet")
	j = _open(path)
	t.check(j.kit.split_tail==900 and j.tour.unload()==3 and j.kit.carry==900000
			and j.kit.cash==535 and j.checkpoint(),"deposit preserves pre-merge rate across a paid upgrade and reload")
	j = _open(path)
	t.check(j.kit.pending()==0 and j.tour.unload()==0 and j.kit.carry==900000 and j.kit.cash==535,
			"no repeat on the second split reload")

func _donate(path: String, data: Dictionary, amount: int) -> void:
	# Stage Port Mail as the selected room without editing the frozen bag.
	var port := data.duplicate(true)
	port.current = 4
	port.visited = int(port.visited) | (1 << 4)
	if not _seed(path,port):
		return
	var j := _open(path)
	var ship := Journey.Ship.new()
	t.check(j.kit.pending()==NEW and j.contribute(ship,amount)==amount
			and j.kit.cash==BALANCE and j.kit.hotel_count==5 and j.kit.count==3747-amount
			and j.checkpoint(),"only freight leaves the bag, no donation payout")
	ship.free()
	j = _open(path)
	var partial := amount==3741
	t.check(j.donated==amount and j.kit.pending()==(36 if partial else 30)
			and j.kit.split_tail==845 and j.kit.carry==836250,"reload exact gift, quote and unpaid tail")
	t.check(j.kit.buy("tips") and j.kit.cash==BALANCE-520 and j.kit.pending()==(38 if partial else 30)
			and j.checkpoint(),"Tip III changes live freight only, hotel guarantee remains covered")
	j = _open(path)
	var due := 38 if partial else 30
	t.check(j.hotel.pending==due and j.tour.pending_cash()==due and j.tour.unload()==due
			and j.kit.carry==(357250 if partial else 836250) and j.kit.split_tail==(0 if partial else 845)
			and j.checkpoint(),"only a sale with freight redeems the original 1.521 credit")
	j = _open(path)
	if not partial:
		t.check(j.kit.pending()==0 and j.tour.unload()==0 and j.kit.deposit(1)
				and j.kit.pending()==8 and j.tour.unload()==8 and j.checkpoint(),"next freight pays six plus deferred credit once")
		j = _open(path)
	t.check(j.donated==amount and j.kit.cash==BALANCE-520+38 and j.kit.carry==357250
			and j.kit.count==0 and j.kit.pending()==0 and j.kit.split_tail==0 and j.tour.unload()==0,
			"partial and full gifts converge after selling one live freight, no duplicate credit")
