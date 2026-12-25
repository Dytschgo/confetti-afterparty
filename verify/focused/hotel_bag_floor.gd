extends "res://verify/focused/journey_upgrade.gd"
## Use the split writer and the actual connected reader in disposable folders.
## IDs are selected directly. No wallet edits or Tour staging.
func _initialize() -> void:
	t = Fixture.new("hotel-bag-floor")
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path) \
			or OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]):
		quit(2)
		return
	_cases.call_deferred()

func _cases() -> void:
	for n in [104,106,136]:
		_case(t.work_dir("held-%d"%n),n)
	for level in range(1,4):
		for skate in [false,true]:
			_older(t.work_dir("bag-%d-%d"%[level,int(skate)]),level,skate)
	t.finish(self)

func _case(path: String, held: int) -> void:
	var h := Ledger.new()
	if not t.check(not path.is_empty() and h.setup(4819,path),"clean split hotel"):
		return
	h.campaign_started = true
	for i in 6:
		if not t.check(h._commit_pickup(PackedInt32Array(range(18*i,18*i+18))).size()==18 \
				and h.begin_unload() and h.step_unload(4.0,true)==18,"hand deposit"):
			return
	if not t.check(h.buy("vacuum") and h.cash==0 and h._commit_pickup(PackedInt32Array(range(108,183))).size()==75 \
			and h.begin_unload() and h.step_unload(4.0,true)==75 and h.buy("capacity") and h.cash==0 \
			and h.capacity()==136,"earn and buy the legacy vac and bag"):
		return
	if not t.check(h._commit_pickup(PackedInt32Array(range(183,183+held))).size()==held \
			and h.bag==held and h.pending==held and h.save_game(),"legacy export"):
		return
	var file := path.path_join("shift-1.save")
	var digest := FileAccess.get_sha256(file)
	var j := _open(path)
	if j.blocked:
		return
	t.check(j.kit.capacity()==136 and j.kit.count==held and j.kit.pending()==held,
			"old bag floor imported even below 105, held=%d"%held)
	if held==136 or held==104:
		_split_fallback(j._snapshot().duplicate(true),held)
	if held==104:
		# Even a previously merged load below the new 105 threshold can
		# recover all 136 slots if its original paid shift is present.
		var prior := j._snapshot()
		prior.kit.erase("hotel_tiers")
		if not t.check(j.records.save(prior),"fixture writes pre-fix partial connected bag"):
			return
		j = _open(path)
		if not t.check(not j.blocked and j.kit.hotel_tiers==1 and j.kit.capacity()==136
				and j.kit.count==104 and j.kit.pending()==104,"surviving shift proves Bag I below ordinary capacity"):
			return
	if not t.check(j.checkpoint(),"first merged checkpoint while carrying"):
		return
	j = _open(path)
	if not t.check(not j.blocked and j.kit.count==held and j.kit.capacity()==136 and j.kit.pending()==held \
			and j.milestone.lifetime==183+held,"Resume before first sale, held=%d"%held):
		return
	if not t.check(j.hotel.begin_unload() and j.hotel.step_unload(4.0,true)==held and j.checkpoint(),"pay once"):
		return
	j = _open(path)
	t.check(not j.blocked and j.kit.count==0 and j.kit.cash==held and j.kit.capacity()==136 \
			and not j.hotel.begin_unload() and j.milestone.lifetime==183+held and not digest.is_empty() \
			and FileAccess.get_sha256(file)==digest,"sale and original split retained")

# A disconnected earlier split must not veto an overfilled, fully paid
# unified bag. Equal counts from a different playthrough are not proof
# of larger fittings for an ordinary 104-piece load, either.
func _split_fallback(old: Dictionary, held: int) -> void:
	old.kit.erase("hotel_tiers")
	var path := t.work_dir("fallback-shift-%d"%held)
	var h := Ledger.new()
	if not t.check(h.setup(4819,path) and _sell(h,0,108) and h.buy("vacuum") and _sell(h,108,75),"earn the same original vacuum"):
		return
	h.campaign_started = true
	if held==104:
		# Same seed and pickup total, different set of IDs.
		if not t.check(h.buy("capacity") and h._commit_pickup(PackedInt32Array(range(184,184+held))).size()==held,"different historic set"):
			return
	var records := Journey.Records.new()
	records.folder = path
	if not t.check(h.save_game() and records.save(old),"only a pre-purchase or unrelated shift survives"):
		return
	var torn := FileAccess.open(path.path_join("shift-0.save"),FileAccess.WRITE)
	torn.store_string("partial")
	torn.close()
	var j := _open(path)
	var expected := 136 if held==136 else 105
	if not t.check(not j.blocked and j.kit.capacity()==expected and j.kit.count==held
			and j.kit.cash==0 and j.kit.pending()==held,"earlier and unrelated shifts cannot supply evidence"):
		return
	if not t.check(j.hotel.begin_unload() and j.hotel.step_unload(4.0,true)==held and j.checkpoint(),"recover the old sale once"):
		return
	j = _open(path)
	t.check(not j.blocked and j.kit.capacity()==expected and j.kit.cash==held and not j.kit.count
			and j.milestone.lifetime==183+held and not j.hotel.begin_unload(),"fallback recovery payment and lifetime survive another read")

# Build a richer legacy hotel from legal single deposits. All pickups
# use real IDs and all three upgrades are bought from the split wallet.
func _sell(h: Ledger, first: int, total: int) -> bool:
	while total > 0:
		var amount := mini(total,h.capacity())
		var value := amount*h.piece_value()
		if h._commit_pickup(PackedInt32Array(range(first,first+amount))).size()!=amount or not h.begin_unload() or h.step_unload(5.0,true)!=value:
			return false
		total -= amount
		first += amount
	return true

func _older(path: String, level: int, skate: bool) -> void:
	var h := Ledger.new()
	if not t.check(h.setup(4819,path) and _sell(h,0,108) and h.buy("vacuum") and _sell(h,108,412),
			"funded full hotel lobby"):
		return
	h.room = 1
	h.relic = skate
	if not t.check(_sell(h,0,400),"earn first dance floor deposits"):
		return
	for i in level:
		if not t.check(h.buy("capacity"),"buy original bag tier"):
			return
	var held := 84 + 52*level + (15 if skate else 0)
	var cash := h.cash
	if not t.check(h.capacity()==held and h._commit_pickup(PackedInt32Array(range(400,400+held))).size()==held
			and h.begin_unload() and h.step_unload(0.18,true)==0 and h.save_game(),"old in-flight full bag"):
		return
	var file := path.path_join("shift-1.save")
	var hash_before := FileAccess.get_sha256(file)
	var j := _open(path)
	if not t.check(not j.blocked and j.kit.hotel_tiers==level and j.kit.count==held
			and j.kit.capacity()==held and j.kit.cash==cash and j.kit.pending()==2*held
			and j.milestone.lifetime==920+held,"preserve paid capacity, skate and older $2 quote"):
		return
	# Rebuild a pre-fix connected checkpoint from these exact receipts.
	# One reader has both old and new slots. One has the connected copy alone.
	var old := j._snapshot()
	old.kit.erase("hotel_tiers")
	if level==1 and not skate:
		_recovery_bounds(old)
	var standalone := t.work_dir("copied-%d-%d"%[level,int(skate)])
	var copied := Journey.Records.new()
	copied.folder=standalone
	if not t.check(copied.save(old) and j.records.save(old),"two copies of a pre-fix checkpoint"):
		return
	for source in [path,standalone]:
		j = _open(source)
		if not t.check(not j.blocked and j.kit.capacity()==held and j.kit.count==held
				and j.kit.pending()==2*held and j.kit.hotel_tiers==level,"recover from prior writer"):
			return
		var corrupt := j._snapshot()
		corrupt.kit.hotel_tiers=0
		t.check(not j._restore(corrupt,true),"marked current overfill still rejected")
		corrupt.kit.hotel_tiers=level+1
		t.check(not j._restore(corrupt,true),"cannot grandfather an unpaid tier")
		corrupt.kit.erase("hotel_tiers")
		corrupt.kit.count+=1
		corrupt.kit.hotel_count+=1
		corrupt.kit.hotel_due+=2
		corrupt.hotel.bag+=1
		corrupt.hotel.pending+=2
		t.check(not j._restore(corrupt,true),"one over the actual historic limit stays invalid")
		if not t.check(j.checkpoint(),"republish one connected checkpoint"):
			return
		j = _open(source)
		if not t.check(j.kit.count==held and j.kit.cash==cash and j.hotel.begin_unload()
				and j.hotel.step_unload(4.0,true)==2*held and j.checkpoint(),"release the exact earlier quote once"):
			return
		j = _open(source)
		if not t.check(not j.blocked and j.kit.cash==cash+2*held and not j.kit.count
				and not j.hotel.begin_unload() and j.kit.capacity()==held
				and j.milestone.lifetime==920+held,"no double payout, bonus, or pickup"):
			return
		if level<3:
			var cost := j.kit.price("bag")
			t.check(j.kit.buy("bag") and j.kit.cash==cash+2*held-cost
					and j.kit.capacity()==held+21,"one new tier adds 21 slots, old tiers retain 52 each")
		t.check(j.kit.buy("motor") and j.kit.capacity()>held,"a fitted motor improves on every older bag")
		var motor_cash := j.kit.cash
		var expected := 192 + 48*mini(level+1,3) + (15 if skate else 0)
		if not t.check(j.checkpoint(),"checkpoint after paid Motor I"):
			return
		j = _open(source)
		if not t.check(not j.blocked and j.kit.cash==motor_cash and j.kit.hotel_tiers==level
				and j.kit.levels.motor==1 and j.kit.capacity()==expected
				and not j.kit.count and not j.kit.pending(),"motor supersedes old slots exactly once after Resume"):
			return
		var reset := j.restart(228)
		j = _open(source)
		t.check(not reset.is_empty() and not j.kit.hotel_tiers and not j.kit.count
				and j.kit.capacity()==18+(15 if skate else 0),"restart drops run upgrades but keeps skate once")
	t.check(not hash_before.is_empty() and FileAccess.get_sha256(file)==hash_before,"original split writer untouched")

func _recovery_bounds(old: Dictionary) -> void:
	for test in [[2,136,1,157],[2,137,2,188],[3,189,3,240],[4,241,-1,0]]:
		var copy := old.duplicate(true)
		copy.kit.levels.bag=test[0]
		copy.hotel.levels.bag=test[0]
		copy.kit.count=test[1]
		copy.kit.hotel_count=test[1]
		copy.kit.hotel_due=2*test[1]
		copy.hotel.bag=test[1]
		copy.hotel.pending=2*test[1]
		var path := t.work_dir("copied-bound-%d"%test[1])
		var records := Journey.Records.new()
		records.folder=path
		if not t.check(records.save(copy),"copy old session after further connected purchase"):
			return
		var j := _open(path,test[2]>0)
		if test[2]>0:
			t.check(not j.blocked and j.kit.count==test[1] and j.kit.hotel_tiers==test[2]
					and j.kit.capacity()==test[3],"only proven original fittings, held %d"%test[1])
		else:
			t.check(j.blocked,"a fourth tier cannot justify more than 240 old scraps")
