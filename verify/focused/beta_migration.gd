extends SceneTree
## Start with real Collection 2 kits from 36dc407. Change only disposable
## copies, writing the next slot through the game's normal envelope and claim.
const Fixture = preload("res://verify/focused/fixture.gd")
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = Facts.Journey
const Belt = Journey.Kit.Belt
const Games = Journey.Activities
var t := Fixture.new("beta-migration")

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or not path.is_absolute_path() \
			or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):
		quit(2)
		return
	_run.call_deferred()

func _stage(path: String, save: Dictionary, change: Callable) -> bool:
	Facts.place(save,path)
	var records := Journey.Records.new()
	var prior := {}
	var capture := func(data: Dictionary) -> bool:
		prior.merge(data)
		return data.kit.collection == 2 and data.kit.belt.version == 1 and not data.travel.has("training")
	if not t.check(records.open(path.path_join(Journey.Records.ROOT),capture) and records.generation > 0,
			"read the archived pre-ring checkpoint"):
		return false
	return t.check(change.call(prior) and records.save(prior), "write a second legacy slot")

# Beta.15 still used the cash belt. Its waits were longer than 36dc407's.
# Finish the old casts before starting new ones on that version's schedule.
func _casts(data: Dictionary, old: Belt) -> bool:
	old.collection = true
	if not old.configure(data.kit.levels) or not old.restore(data.kit.belt):
		return false
	old.tick(120.0)
	if not old.equip(0,"magnet") or not old.equip(1,"annihilator") or not old.equip(2,"overdrive") \
			or not old.activate("magnet"):
		return false
	old.tick(10.0)
	old.grant_shock()
	if not old.equip(0,"shock") or not old.record_pull(1,true) or not old.equip(0,"magnet") \
			or not old.activate("annihilator") or not old.activate("overdrive"):
		return false
	old.tick(2.0)
	data.kit.belt = old.snapshot()
	return old.slot("overdrive").active and not old.slot("magnet").active and not old.ready("magnet")

func _paid(j: Journey, old: Belt, cash: int) -> void:
	var belt := j.kit.belt
	var rewards := j.skill_rewards()
	# 126 for six max actives, 18 for the three upgraded pairs and 1 for Find.
	# The old route yields 82 including the start, 36 from games and 6 from sets.
	t.check(rewards.spent == 145 and rewards.legacy == 21 and j.skill_points() == 0 and j.kit.cash == cash,
		"cover only the shortfall, without refunding cash or granting extra SP")
	t.check(belt.key_for("annihilator") == KEY_C and belt.equipped_ids() == ["","annihilator",""]
		and belt.boss_passives() == ["magnet","overdrive"], "retain C and move Q and X to boss slots in order")
	var fight := Journey.Training.Build.new(belt)
	t.check(fight.ultras == ["annihilator"] and fight.trigger("magnet") and fight.trigger("overdrive")
		and not fight.trigger("shock"), "only compatible bindings reach the arena")
	for id in ["overdrive","magnet","shock","annihilator"]:
		t.check(is_equal_approx(belt.slot(id).seconds,old.slot(id).seconds) and not belt.ready(id),
			"retain the remaining wait for "+id)
	t.check(belt.pull_limit(7) == 14 and is_zero_approx(belt.radius_bonus()) and not belt.activate("annihilator")
		and not belt.record_pull(1,true), "only the live boost takes effect, without replaying a spent cast")

func _slots(records: Journey.Records) -> Array:
	return [FileAccess.get_sha256(records.path(0)),FileAccess.get_sha256(records.path(1))]

func _migrate(save: Dictionary) -> void:
	var path := t.work_dir("works")
	var old := Belt.new()
	if not _stage(path,save,_casts.bind(old)):
		return
	var j := Facts.open(path)
	var peer := Facts.open(path)
	if not t.check(j != null and peer != null, "two sessions resume the beta.15 loadout"):
		return
	var cash := int(save.facts.cash)
	_paid(j,old,cash)
	if not t.check(peer.checkpoint(), "the other session saves the converted ring first"):
		return
	var disk := _slots(peer.records)
	var kit := j.kit.snapshot()
	t.check(not j.reset_skills() and j.records.superseded and j.kit.snapshot() == kit
		and j.skill_points() == 0 and "" not in disk and _slots(j.records) == disk,
		"a stale reset takes no cash and changes neither the live kit nor either checkpoint")
	j = Facts.open(path)
	if not t.check(j != null, "recover by resuming the winning checkpoint"):
		return
	_paid(j,old,cash)
	var live: float = old.slot("overdrive").active_seconds
	j.tick(live-0.25)
	t.check(j.kit.belt.pull_limit(7) == 14, "Overdrive retains its last fraction of a second")
	j.tick(0.25)
	t.check(j.kit.belt.pull_limit(7) == 7 and not j.kit.belt.ready("overdrive"), "the boost ends before recovery")
	j.tick(old.slot("annihilator").seconds-live-0.25)
	t.check(not j.kit.belt.activate("annihilator"), "C cannot fire early")
	j.tick(0.25)
	t.check(j.kit.belt.activate("annihilator") and not j.kit.belt.activate("annihilator"), "C fires once when ready")
	var notices := []
	j.skill_points_earned.connect(func(_reason,amount,_balance): notices.append(amount))
	if not t.check(j.reset_skills() and not j.reset_skills() and notices.is_empty(), "reset once without a new SP award"):
		return
	j = Facts.open(path)
	if not t.check(j != null and j.kit.cash == cash-10_000_000 and j.skill_points() == 144
			and j.skill_rewards().spent == 1 and j.skill_rewards().legacy == 21, "one fee and all SP back except Find"):
		return
	t.check(j.kit.level("find") == 1 and j.kit.belt.find_phase() == 0 and j.kit.belt.equipped_ids() == ["","",""]
		and j.kit.belt.boss_passives() == ["",""] and not j.kit.belt.ready("shock"),
		"old cash tiers cannot rebuild the reset ring")
	t.check(j.train_skill("annihilator") and j.kit.belt.activate("annihilator") and j.skill_points() == 143,
		"spend a returned point without reviving the old cooldown")
	_awards(j,path)

func _awards(j: Journey, path: String) -> void:
	t.check(j.record_valley_cleared() and j.skill_points() == 151 and j.record_proprietor_victory({"victory":true})
		and j.skill_points() == 153, "first Works and Proprietor awards still add eight and two")
	t.check(j.earn("key101") and j.earn("key102") and j.checkpoint() and j.skill_points() == 157,
		"two new lost-property sets pay four")
	if not t.check(j.travel(Games.EXPRESS), "return to the Express"):
		return
	var room := j.tour.saved_field.duplicate(true)
	room.activities = Games.ALL
	if not t.check(j.checkpoint(room) and j.skill_points() == 160 and j.travel(Games.NEON),
			"finish the last delivery and return to Neon"):
		return
	j = Facts.open(path)
	if not t.check(j != null and j.skill_rewards().earned == 162, "cold resume four SP below the cap"):
		return
	var awards := []
	j.skill_points_earned.connect(func(reason,amount,balance): awards.append([reason,amount,balance]))
	room = j.tour.saved_field.duplicate(true)
	room.activities = Games.ALL
	room.lost_key = true
	t.check(j.checkpoint(room) and j.skill_rewards().earned == 166 and j.skill_rewards().legacy == 20,
		"the Neon game and key replace one credit point at the cap")
	var venue := j.place_title(Games.NEON)
	t.check(awards.size() == 2 and venue in awards[0][0] and venue in awards[1][0]
		and "Game 3" in awards[0][0] and awards[0].slice(1) == [3,164]
		and "collection" in awards[1][0] and awards[1].slice(1) == [1,164],
		"announce three for the win and one for the set, got %s" % [awards])
	awards.clear()
	if not t.check(j.checkpoint(room) and j.travel(Games.EXPRESS) and awards.is_empty(), "saving the same win adds nothing"):
		return
	room = j.tour.saved_field.duplicate(true)
	room.activities = Games.CLAIMED
	t.check(j.checkpoint(room) and j.skill_points() == 164 and j.skill_rewards().legacy == 18,
		"the Cam replaces two credit points at the cap")
	j.refresh_skill_points()
	t.check(awards.is_empty(), "no phantom SP notice for the Cam at the cap, got %s" % [awards])
	j = Facts.open(path)
	t.check(j != null and j.skill_points() == 164 and j.skill_rewards().earned == 166
		and j.skill_rewards().legacy == 18 and not j.earn("cam") and not j.record_proprietor_victory({"victory":true}),
		"real awards replace credit permanently and cannot pay twice on reload")

# The two-rank preview wrote a Collection 3 kit with a v1 belt and cached
# receipts. Beta.15 had no training field. Four clears and one set paid 9 SP.
func _ranked(data: Dictionary, overspent: bool) -> bool:
	var kit := Journey.Kit.new(true)
	kit.items = data.wall.duplicate()
	if not kit.restore(data.kit) or not kit.equip_skill(2,"annihilator"):
		return false
	# Keep the archived ledger and v1 belt. The two-rank preview granted
	# Find and added Luck and the stock tuning counter to Collection 2.
	data.kit.collection = 3
	data.kit.levels.find = 1
	data.kit.levels.luck = 0
	data.kit.motor_steps = 0
	data.kit.belt = kit.belt.snapshot()
	data.hotel.levels = data.kit.levels.duplicate()
	data.travel.training = {"ranks":{"shock":2,"annihilator":2},"race_gold":false,
		"claims":["stage/0","stage/1","set/1","stage/2","stage/3"],"balance":1}
	if overspent:
		data.travel.training.ranks.magnet = 2 # Eleven spent despite the cached positive balance.
	return data.kit.collection == 3 and data.kit.belt.version == 1 \
			and not data.kit.has("tune_gifts") and not data.kit.has("pull_parts") and not data.kit.has("old_bag")

func _previous_training(save: Dictionary) -> void:
	var path := t.work_dir("ranked")
	if not _stage(path,save,_ranked.bind(false)):
		return
	var j := Facts.open(path)
	if not t.check(j != null and j.checkpoint(), "convert paid ranks on their original receipts"):
		return
	j = Facts.open(path)
	if not t.check(j != null and j.kit.cash == int(save.facts.cash) and j.skill_rewards().spent == 55
			and j.skill_rewards().legacy == 31 and j.skill_points() == 0, "retain the paid signature and cover only its shortfall"):
		return
	var fight := Journey.Training.Build.new(j.kit.belt)
	t.check(j.kit.belt.key_for("typhoon_drones") == KEY_Q and j.kit.belt.key_for("annihilator") == KEY_X
		and fight.ultras == ["typhoon_drones","annihilator"] and fight.skills.annihilator.mastered
		and j.kit.level("shock") == 3 and j.kit.level("typhoon_drones") == 3,
		"paid second rank keeps the mastered Ultra on X and unlocks Shockwave's other parent on Q")
	path = t.work_dir("overspent")
	if _stage(path,save,_ranked.bind(true)):
		t.check(Facts.open(path) == null, "new starter and quarter awards cannot fund an impossible old purchase")

func _run() -> void:
	var archive := FileAccess.get_sha256(Facts.PACK)
	var saves := Facts.unpack()
	if t.check(saves.has_all(["00-lobby-start","04-ocean-start","11-works-start"]), "archive contains all three prior builds"):
		var path := t.work_dir("lobby")
		Facts.place(saves["00-lobby-start"],path)
		var j := Facts.open(path)
		t.check(j != null and j.kit.level("find") == 1 and j.skill_rewards().legacy == 0 and j.skill_points() == 1
			and not j.train_skill("find") and j.train_skill("typhoon_drones") and j.skill_points() == 0,
			"without a shortfall the old Lobby gets Find and just one spendable point")
		_previous_training(saves["04-ocean-start"])
		_migrate(saves["11-works-start"])
	t.check(not archive.is_empty() and FileAccess.get_sha256(Facts.PACK) == archive, "archive stays byte-identical")
	t.finish(self)
