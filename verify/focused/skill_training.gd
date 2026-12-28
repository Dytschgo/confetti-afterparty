extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Training = Journey.Training
const Games = Journey.Activities
var t := Fixture.new("skill-training")
var awards := []

class Practice extends Journey:
	var writable := true
	func checkpoint(_snap: Dictionary = {}, _background := false, _urgent := false) -> bool:
		return writable

func _initialize() -> void:
	_run.call_deferred()

func _open(path: String) -> Journey:
	var campaign := Journey.Campaign.new()
	campaign.open(path,true)
	var h := Journey.Ledger.new()
	t.check(h.setup(4819,campaign.hotel_path),"set up isolated hotel")
	campaign.check_hotel(h)
	var j := Journey.new()
	j.collection = true
	t.check(j.open(campaign,h),"open campaign")
	return j

func _paths() -> void:
	var j := Practice.new()
	j.collection = true
	j.kit = Journey.Kit.new(true)
	j.kit.cash = 500_000_000
	j.skill_points_earned.connect(func(reason,amount,balance): awards.append([reason,amount,balance]))
	var belt := j.kit.belt
	t.check(j.skill_points()==2 and not j.train_skill("annihilator") and not j.train_skill("shock"),"new run requires Find before training")
	t.check(not j.kit.level("find") and belt.equipped_ids()==["","",""] and belt.boss_passives()==["",""],"no default grants")
	j.writable = false
	var before := j.kit.snapshot()
	t.check(not j.train_skill("find") and before==j.kit.snapshot(),"root purchase rolls back when saving fails")
	j.writable = true
	t.check(j.train_skill("find") and not j.train_skill("find") and j.skill_points()==1,"root costs one and has no paid tiers")
	t.check(j.train_skill("phantom_express") and not j.train_skill("phantom_express") and j.skill_points()==0,"first choice before vacuum, no overdraft")
	t.check(belt==j.kit.belt and belt.equipped_ids()==["phantom_express","",""],"live belt reference and first open socket")
	t.check(j.kit.grant_free_upgrade("vacuum"),"equipment prizes still work")
	for id in ["find"] + Training.ACTIVES + Training.PASSIVES:
		t.check(j.kit.price(id)==-1 and not j.kit.buy(id) and not j.fit_skill(id) and not j.kit.grant_free_upgrade(id)
			and id not in j.kit.eligible_free_upgrades(),"no cash or prize bypass for "+id)
	t.check(not j.train_skill("motor") and not j.train_skill("luck"),"equipment stays outside tree")
	j.clocks[0].commit(Journey.TOTALS[0])
	j.clocks[1].commit(Journey.TOTALS[1])
	j.clocks[2].commit(249999)
	t.check(j.skill_points()==4,"small floors pay only for completion")
	j.clocks[2].commit(250000)
	j.refresh_skill_points()
	t.check(j.skill_points()==6 and awards.size()==3 and "25%" in awards.back()[0],"first quarter pays once at threshold")
	j.clocks[2].commit(999999)
	t.check(j.skill_points()==10,"several crossed thresholds pay together")
	j.clocks[2].commit(1000000)
	t.check(j.skill_points()==10,"Sunrise still needs every gallery portrait")
	j.rooms["2"] = {"gallery_mask":7}
	t.check(j.skill_points()==12,"gallery unlocks last quarter")
	for id in ["phantom_express","typhoon_drones"]:
		while j.kit.level(id)<3:
			if not t.check(j.train_skill(id),"train initial pair"):
				return
	t.check(j.skill_points()==1 and belt.training.overdrive==1 and belt.boss_passives()==["overdrive",""],"first passive free at 13 spent")
	t.check(not j.train_skill("overdrive") and not j.train_skill("magnet"),"passive upgrade and pair gates")
	for room in Journey.Identity.ORDER:
		j.clocks[room].commit(Journey.TOTALS[room])
	t.check(j.skill_rewards().earned==82,"all 11 floors plus Aurora")
	j.valley_swept = 75_000_000
	t.check(j.skill_rewards().earned==88,"Works quarter milestones")
	j.valley_cleared = true
	t.check(j.skill_rewards().earned==90,"Works clear without full historic counter")
	for room in Games.DIRECT + Games.PARTS.keys():
		j.rooms[str(room)] = {Games.field(room):Games.ALL}
	t.check(j.skill_rewards().earned==141,"17 wins, no credit for an unplaced boat")
	j.race_gold = true
	j.kit.items.skate = true
	for room in range(2,11):
		j.kit.items[Journey.Identity.guest_key(room)] = true
	t.check(j.skill_rewards().earned==156,"first place and six full sets")
	j.kit.items.remote = true
	for part in Games.PARTS.values():
		j.kit.items[part] = true
	j.refresh_skill_points()
	j.refresh_skill_points()
	t.check(awards.size()==70 and j.skill_rewards().earned==164,"70 distinct receipts before the boss")
	var cash := j.kit.cash
	for id in Training.ACTIVES:
		while j.kit.level(id)<6:
			var prior := j.kit.level(id)
			var points := j.skill_points()
			var power := j.kit.skill_power(id)
			if not t.check(j.train_skill(id),"train "+id):
				return
			var stronger := j.kit.skill_power(id)>power
			if id=="typhoon_drones":
				stronger = Journey.Kit.Skills.Swarm.stage_drone_count(j.kit.level(id))==prior+1
			t.check(stronger and j.skill_points()==points-prior-1,"active level affects power and debit "+id)
		t.check(not j.train_skill(id),"six levels for "+id)
	t.check(belt.find_phase()==3 and belt.training.size()==13 and j.skill_points()==37,"six passives and Afterglow are automatic")
	t.check(belt.equipped_ids()==["phantom_express","typhoon_drones","annihilator"],"other unlocks do not displace the loadout")
	j.tour.kit = j.kit
	j.tour.stage = 6
	j.tour.removed = 1
	t.check(not j.tour.stamp_temper(7),"unmastered Shockwave cannot stamp Sunfire")
	for id in Training.PASSIVES:
		var points := j.skill_points()
		t.check(j.train_skill(id) and j.skill_points()==points-2 and j.train_skill(id) and j.skill_points()==points-6
			and not j.train_skill(id),"free, then 2 and 4 SP for "+id)
	t.check(j.kit.cash==cash and j.skill_points()==1 and j.skill_rewards().spent==163,"whole ring costs 163 SP and no cash")
	t.check(not j.tour.stamp_temper(6) and j.tour.stamp_temper(7) and j.tour.fit_temper()
		and j.kit.cash==cash-Journey.Tour.TEMPER_PRICE and not j.tour.fit_temper(),
		"Shockwave III and all seals qualify for the one-time cosmetic fitting")
	j.boss_defeated = true
	t.check(j.skill_points()==3 and j.skill_rewards().earned==166,"boss adds two once")
	t.check(j.fit_skill("annihilator",0) and j.fit_skill("magnet",4) and j.fit_skill("",1) and j.fit_skill("",3),"move, swap and unequip")
	t.check(not j.fit_skill("find",0) and not j.fit_skill("annihilator",4) and not j.fit_skill("magnet",1),"no scanner, wrong types or duplicates")
	before = j.kit.snapshot()
	j.writable = false
	t.check(not j.fit_skill("annihilator",1) and not j.reset_skills() and before==j.kit.snapshot(),"failed write restores sockets, cash, timers and points")
	j.writable = true
	j.kit.cash = Training.RESET_PRICE-1
	t.check(not j.reset_skills() and j.skill_points()==3,"insufficient reset funds")
	j.kit.cash = Training.RESET_PRICE
	t.check(j.reset_skills() and j.kit.cash==0 and j.skill_points()==165 and belt.training=={"find":1}
		and belt.equipped_ids()==["","",""] and belt.boss_passives()==["",""] and belt.find_phase()==0,"reset refunds all but Find")
	j.kit.cash = Training.RESET_PRICE
	t.check(not j.reset_skills() and j.kit.cash==Training.RESET_PRICE,"no charge for an empty build")

func _disk() -> void:
	var path := t.work_dir("training")
	var j := _open(path)
	t.check(j.begin() and j.kit.grant_free_upgrade("vacuum"),"start an isolated save")
	j.hotel.fields[0].remove(PackedInt32Array(range(520)),520)
	j.tick(0.25)
	t.check(j.checkpoint() and j.skill_points()==4,"bank a real Lobby clear")
	var prior := j._snapshot().duplicate(true)
	var untrained := prior.duplicate(true)
	untrained.travel.training.legacy = 0
	t.check(j._restore(untrained,true),"allow zero legacy SP before Find")
	for credit in [1,161]:
		untrained.travel.training.legacy = credit
		t.check(not j._restore(untrained,true),"reject %d legacy SP without Find" % credit)
	t.check(j.train_skill("find") and j.train_skill("prism_ricochet") and j.train_skill("prism_ricochet")
		and j.fit_skill("prism_ricochet",2),"checkpoint training and binding")
	j = _open(path)
	if j.blocked:
		return
	t.check(j.skill_points()==0 and j.kit.level("prism_ricochet")==2 and j.kit.belt.equipped_id(2)=="prism_ricochet","cold reopen retains the level, socket and points")
	var state := j._snapshot().duplicate(true)
	for credit in [161,true,"1",-1,0.5,null]:
		var inflated := state.duplicate(true)
		inflated.travel.training.legacy = credit
		t.check(not j._restore(inflated,true),"reject legacy SP value %s after training" % str(credit))
	for version in [true,"2",0.5,3,null]:
		for value in ["belt","training"]:
			var broken := state.duplicate(true)
			if value=="belt":
				broken.kit.belt.version = version
			else:
				broken.travel.training.version = version
			t.check(not j._restore(broken) and j.skill_points()==0,"reject invalid "+value+" version "+str(version))
	state.travel.training.balance = 500
	t.check(j._restore(state) and j.skill_points()==0,"stale cached balance cannot mint points")
	for ranks in [{"find":1,"prism_ricochet":3},{"find":1,"magnet":1},{"find":0.25},{"invented":1},{"prism_ricochet":2}]:
		var bad := state.duplicate(true)
		bad.kit.belt.ranks = ranks
		t.check(not j._restore(bad) and j.skill_points()==0,"refuse overspent, fractional or disconnected ranks "+str(ranks))
	for keys in [["prism_ricochet","","prism_ricochet"],["","","magnet"],["phantom_express","",""]]:
		var bad := state.duplicate(true)
		bad.kit.belt.equipped = keys
		t.check(not j._restore(bad),"refuse malformed slots")
	var old := Journey.Kit.Belt.new()
	old.collection = true
	prior.kit.levels.shock = 5
	prior.kit.levels.find = 1
	prior.hotel.levels = prior.kit.levels.duplicate()
	t.check(old.configure(prior.kit.levels) and old.set_skill_level("prism_ricochet",4)
		and old.activate("prism_ricochet"),"create a pre-ring purchase and live timer")
	old.tick(2.0)
	prior.kit.belt = old.snapshot()
	prior.travel.training = {"ranks":{"shock":1},"race_gold":false}
	var invalid := prior.duplicate(true)
	invalid.travel.training.ranks.shock = 2
	t.check(not j._restore(invalid),"old ranks still need their original receipts")
	if not t.check(j._restore(prior),"convert the validated previous build"):
		return
	j._bind()
	var belt := j.kit.belt
	t.check(j.kit.cash==prior.kit.cash and belt.skill_level("shock")==2 and belt.boss_passives()[0]=="shock"
		and belt.equipped_id(1)=="prism_ricochet" and is_equal_approx(belt.slot("prism_ricochet").seconds,old.slot("prism_ricochet").seconds)
		and j.skill_points()==0 and j.skill_rewards().legacy>0,"old cash, benefits, timers, and assignments survive")
	var converted := j.kit.snapshot()
	t.check(j.checkpoint(),"save the converted ring")
	j = _open(path)
	t.check(not j.blocked and j.kit.snapshot()==converted and j.skill_points()==0,"migration never repeats")
	prior.travel.erase("training")
	t.check(j._restore(prior) and j.kit.level("find")==1 and j.kit.level("prism_ricochet")==4,"pre-training saves retain cash tiers")

func _legacy_credit() -> void:
	var path := t.work_dir("legacy-credit")
	var j := _open(path)
	if not t.check(j.begin() and j.kit.grant_free_upgrade("vacuum"),"start before any floor rewards"):
		return
	# Cash purchases had no clear gate. Only the starter SP offset this old build.
	j.kit.cash = Training.RESET_PRICE
	j.kit.levels.merge({"shock":8,"overdrive":8,"magnet":8},true)
	var old := Journey.Kit.Belt.new()
	old.collection = true
	if not t.check(old.configure(j.kit.levels),"stage the three old passive upgrades"):
		return
	for id in Training.ACTIVES:
		if not t.check(old.set_skill_level(id,6),"stage the old maximum for "+id):
			return
	j.kit.belt = old
	if not t.check(j.checkpoint(),"save the cash-only belt"):
		return
	j = _open(path)
	if not t.check(not j.blocked and j.skill_rewards().spent==145 and j.skill_rewards().legacy==143
			and j.skill_points()==0 and j.checkpoint(),"convert Find, six actives and three paid passives"):
		return
	var inflated := j._snapshot().duplicate(true)
	inflated.travel.training.legacy = 144
	t.check(not j._restore(inflated) and j.skill_points()==0,"reject one SP above the largest conversion")
	j = _open(path)
	if not t.check(not j.blocked and j.skill_points()==0 and j.reset_skills(),"reopen and reset the largest conversion"):
		return
	j = _open(path)
	t.check(not j.blocked and j.kit.belt.training=={"find":1} and j.skill_rewards().legacy==143
		and j.skill_points()==144 and j.kit.cash==0,"reset keeps the original credit and refunds all but Find")
	t.check(j.earn("skate") and j.earn("remote") and j.train_skill("annihilator"),"earn and retrain after reset")
	j = _open(path)
	t.check(not j.blocked and j.skill_rewards().legacy==143 and j.skill_points()==145,
		"later awards and a smaller build do not reduce the saved credit")
	t.check(not j.restart(6121).is_empty(),"restart a migrated campaign")
	j = _open(path)
	t.check(not j.blocked and j.kit.belt.training.is_empty() and j.skill_rewards().legacy==0
		and j.skill_points()==4,"a new run keeps the set and drops migration credit")

## Freeze the v2 records a player already saved. Re-running migration under
## a revised starting grant would silently change the original 143 credit.
func _saved_credit() -> void:
	var j := _open(t.work_dir("saved-credit"))
	if not t.check(j.begin(),"stage an untouched historical Lobby"):
		return
	var state := j._snapshot().duplicate(true)
	state.kit.levels.merge({"vacuum":1,"find":1,"shock":8,"overdrive":8,"magnet":8},true)
	state.hotel.levels = state.kit.levels.duplicate()
	state.kit.cash = 10_000_000
	state.hotel.cash = state.kit.cash
	state.travel.training = {"version":2,"race_gold":false,"legacy":143}
	state.kit.belt.ranks = {"find":1,"phantom_express":6,"typhoon_drones":6,"annihilator":6,
		"solar_guillotine":6,"prism_ricochet":6,"chrono_singularity":6,"overdrive":3,"shock":3,
		"supernova":1,"disco_ball":1,"magnet":3,"time_warp":1}
	state.kit.belt.boss = ["shock","overdrive"]
	t.check(j._restore(state) and j.skill_rewards().spent==145 and j.kit.belt.legacy_credit==143,
		"historical converted build reopens with its saved 143 credit")
	# This is a second saved profile. It must be checked even if loading
	# the first one failed, without relying on a new reset succeeding.
	state.kit.cash = 0
	state.hotel.cash = 0
	state.kit.belt.ranks = {"find":1}
	state.kit.belt.boss = ["",""]
	t.check(j._restore(state) and j.skill_rewards().spent==1 and j.kit.belt.legacy_credit==143,
		"historical reset build reopens with its saved 143 credit")

## Before a rebalance, 28 stage SP, the hotel set, two Ocean wins and
## the starting grant funded this 37-SP Afterglow build with one to spare.
func _saved_afterglow() -> void:
	var path := t.work_dir("saved-afterglow")
	var j := _open(path)
	if not t.check(j.begin(),"start historical Ocean route"):
		return
	for room in 5:
		if not t.check(Facts.clean(j,room,1.0),"clear historical floor %d" % room):
			return
		if room==1:
			j.earn("skate")
		j.kit.unload()
		if room<4 and not t.check(j.travel(room+1),"leave historical floor %d" % room):
			return
	var earned := j.skill_points()
	var saved := j._snapshot().duplicate(true)
	if not t.check(saved.wall.size()==2 and saved.wall.has("skate") and saved.wall.has("remote") \
			and Games.bits(Games.OCEAN,saved.rooms["4"])==3,"historical Ocean has two wins and no guest keys"):
		return
	saved.kit.levels.find = 1
	saved.hotel.levels.find = 1
	saved.kit.belt.ranks = {"find":1,"phantom_express":3,"typhoon_drones":3,"annihilator":3,
		"solar_guillotine":3,"prism_ricochet":3,"chrono_singularity":3,"overdrive":1,"shock":1,
		"supernova":1,"disco_ball":1,"magnet":1,"time_warp":1}
	saved.kit.belt.equipped = ["phantom_express","typhoon_drones","annihilator"]
	saved.kit.belt.boss = ["overdrive","shock"]
	var control := saved.duplicate(true)
	control.kit.belt.ranks.chrono_singularity = 2
	control.kit.belt.ranks.erase("magnet")
	control.kit.belt.ranks.erase("time_warp")
	t.check(j._restore(control,true),"historical Ocean accepts the same progress with a cheaper build")
	if not t.check(j._restore(saved) and j.kit.belt.find_phase()==3 and j.skill_rewards().spent==37 \
			and j.skill_points()==earned-37,"historical Ocean reopens the 37 SP Afterglow build with %d earned" % earned):
		return
	j._bind()
	if not t.check(j.checkpoint(),"save the restored Ocean profile"):
		return
	j = _open(path)
	t.check(not j.blocked and j.kit.belt.training==saved.kit.belt.ranks and j.skill_points()==earned-37,
		"historical Ocean keeps its ranks and remaining SP on cold reopen")

func _restarts() -> void:
	var path := t.work_dir("keepsakes")
	var j := _open(path)
	t.check(j.begin() and j.earn("skate") and j.skill_points()==2,"a partial collection gives no SP")
	t.check(j.earn("remote") and j.skill_points()==4 and j.train_skill("find"),"the completed set pays once")
	for i in 2:
		t.check(not j.restart(6100+i).is_empty(),"restart with the collection wall")
		j = _open(path)
		var rewards := j.skill_rewards()
		t.check(rewards.start==2 and rewards.sets==2 and rewards.spent==0 and rewards.earned==4
			and not j.earn("remote") and j.skill_points()==4,"each restart retains one set and clears training")
	t.check(not j.clean_slate(6120).is_empty(),"publish a clean slate")
	j = _open(path)
	t.check(j.skill_points()==2 and j.skill_rewards().sets==0 and not j.kit.level("find"),"clean slate restores just the starter grant")

func _run() -> void:
	_paths()
	_disk()
	_legacy_credit()
	_saved_credit()
	_saved_afterglow()
	_restarts()
	t.finish(self)
