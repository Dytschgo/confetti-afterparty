extends RefCounted
## One instance per campaign run. Configure from the shop before restoring,
## then snapshot with the paper, bag and Garden Pass in the same transaction.
## Tick only in gameplay. No input, pickup, camera, wallet or file access here.
signal passive_fired(id: String)

const Trial = preload("res://game/campaign/upgrade_trials.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const Training = preload("res://game/campaign/skill_training.gd")
const Ring = preload("res://game/campaign/skill_ring.gd")
const Passives = preload("res://game/campaign/skill_passives.gd")
var ring := false
var legacy_credit := 0
# A successful loadout edit restores fresh timers into the live belt. Room
# listeners stay on the belt and never see the discarded timers again.
var effects: Passives:
	set(value):
		if effects:
			effects.fired.disconnect(_on_passive_fired)
		effects = value
		effects.fired.connect(_on_passive_fired)
var _boss: Array[String] = ["",""]
var training := {}
var collection := false
# A cast that crosses the format boundary completes with its original profile.
var _old_cast := {}

const IDS := ["shock", "overdrive", "magnet"]
const BURSTS := ["overdrive", "magnet"]
const RECOVERY := 0.6
const MAX_LEVEL := 4
const EPS := 1.0e-8
var charge := 0
var garden_claimed := false
var _reserved := false
var _level := {"shock":0, "overdrive":0, "magnet":0}
var _elite := 0
var _recovery := 0.0
# Seconds to ready include both phases. Freeze the activation tier so a shop
# upgrade mid-burst never extends, strengthens or refreshes that use.
var _timers := {"overdrive":0.0, "magnet":0.0}
var _fired := {"overdrive":0, "magnet":0}
# Swappable sockets. Built-ins keep their tiers in _level; plug-in skills keep
# their owned stage and remaining cooldown here. The default belt with no
# plug-in owned snapshots exactly as it always has.
const DEFAULT_EQUIPPED := ["shock", "overdrive", "magnet"]
const SOCKET_KEYS := [KEY_Q, KEY_C, KEY_X]
const SOCKET_LABELS := ["Q", "C", "X"]
var _equipped: Array[String] = ["shock", "overdrive", "magnet"]
var _skill_levels: Dictionary = {}
var _skill_timers: Dictionary = {}

func _init() -> void:
	effects = Passives.new()

func _on_passive_fired(id: String) -> void:
	if ring:
		passive_fired.emit(id)

## Collection saves carry one canonical rank map. The classic cash belt
## remains readable until Journey validates and converts the old award record.
func set_build(ranks: Dictionary, active_slots: Array, passive_slots: Array) -> bool:
	if not Ring.valid(ranks):
		return false
	var owned := {}
	for id in ranks:
		owned[id] = int(ranks[id])
	Ring.unlock_pairs(owned)
	if not Ring.valid_slots(active_slots,owned,false) or not Ring.valid_slots(passive_slots,owned,true):
		return false
	collection = true
	ring = true
	training = owned
	if Ring.count(owned)<Ring.PASSIVES.size():
		effects.sweep_wait = 0.0
	_equipped.assign(active_slots)
	_boss.assign(passive_slots)
	_skill_levels.clear()
	for id in _skill_timers.keys():
		if not training.has(id):
			_skill_timers.erase(id)
		else:
			_skill_timers[id] = minf(_skill_timers[id],Skills.stage_cooldown(id,training[id]))
	for id in effects.waits.keys():
		if not training.has(id):
			effects.waits.erase(id)
			effects.active.erase(id)
		else:
			effects.waits[id] = minf(effects.waits[id],Ring.CLEAN_WAIT[training[id]])
	return true

func boss_passives() -> Array[String]:
	return _boss.duplicate()

func find_phase() -> int:
	return Ring.count(training)/2 if ring else 0

func passive_status(id: String) -> Dictionary:
	return effects.status(id,training)

func train(id: String) -> bool:
	var rank := int(training.get(id,0))
	if not ring or not Ring.cost(id,rank) or (id != "find" and not training.has("find")):
		return false
	var owned := training.duplicate()
	owned[id] = rank+1
	var actives := equipped_ids()
	var passives := boss_passives()
	if id in Ring.ACTIVES and rank == 0 and "" in actives:
		actives[actives.find("")] = id
	for unlocked in Ring.unlock_pairs(owned):
		if "" in passives:
			passives[passives.find("")] = unlocked
	return set_build(owned,actives,passives)

func _fit_ring(index: int, id: String) -> bool:
	if index < 0 or index > 4:
		return false
	var boss := index >= 3
	var slots := _boss if boss else _equipped
	var at := index-3 if boss else index
	if id != "" and (not training.has(id) or id not in (Ring.PASSIVES if boss else Ring.ACTIVES)):
		return false
	if slots[at] == id:
		return true
	if id != "" and id in slots:
		slots[slots.find(id)] = slots[at]
	slots[at] = id
	return true

func _restore_ring(data: Dictionary) -> bool:
	if not collection or not data.get("ranks") is Dictionary or not data.get("garden") is bool \
			or not data.get("equipped") is Array or not data.get("boss") is Array or not data.get("skill_timers") is Dictionary:
		return false
	var ranks: Dictionary = data.ranks
	if not Ring.valid(ranks) or not Ring.unlock_pairs(ranks.duplicate()).is_empty():
		return false
	var timers := {}
	for id in data.skill_timers:
		var left: Variant = data.skill_timers[id]
		if id not in Ring.ACTIVES or not ranks.has(id) or not _seconds(left):
			return false
		if left > EPS:
			timers[id] = minf(left,Skills.stage_cooldown(id,int(ranks[id])))
	var fresh := Passives.new()
	var whole := {}
	for id in ranks:
		whole[id] = int(ranks[id])
	if not fresh.restore(data.get("passives"),whole) or not set_build(whole,data.equipped,data.boss):
		return false
	garden_claimed = data.garden
	_skill_timers = timers
	effects = fresh
	return true

func _tick_ring(delta: float, can_pull: bool, can_widen: bool) -> void:
	if effects.ready("time_warp",training):
		var cooling := 0
		for id in _equipped:
			if _skill_timers.has(id):
				cooling += 1
		if cooling >= 2:
			effects.fire("time_warp",training)
	var bonus := minf(delta,float(effects.active.get("time_warp",0.0)))
	effects.tick(delta,can_pull,can_widen)
	_tick_skills(delta+bonus)

func _tick_skills(delta: float) -> void:
	for id in _skill_timers.keys():
		var rest := float(_skill_timers[id]) - delta
		if rest < EPS:
			_skill_timers.erase(id)
		else:
			_skill_timers[id] = rest

static func _integer(value: Variant, cap: int) -> bool:
	return (value is int or value is float) and value >= 0 and value <= cap and value == int(value)

## A save may hold a longer wait than today's tables allow. restore() cuts it:
## a retuned skill must never make a whole save unreadable.
static func _seconds(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and is_finite(value)

## Repeating this call is free of gameplay effects. Purchases only increase
## tiers. A new run starts a new belt, never a downgrade of a live belt.
func configure(levels: Dictionary, elite := 0) -> bool:
	if elite < _elite or elite > 3:
		return false
	for id in IDS:
		var tier = levels.get(id, 0)
		if not _integer(tier, Trial.COSTS[id].size() if collection else MAX_LEVEL) or tier < _level[id]:
			return false
	for id in IDS:
		_level[id] = int(levels.get(id, 0))
	_elite = elite
	charge = mini(max_charge(), charge)
	# A higher tier waits less, also for the shot already recovering.
	_recovery = minf(_recovery, shock_rest())
	if _reserved and _level.shock > 0:
		_reserved = false
		grant_shock()
	return true

## True only while a Garden ride is waiting for the first Q tier.
## Read-only view for the shop; garden_claimed alone also covers used passes.
func has_garden_charge() -> bool:
	return _reserved

func charge_cost() -> int:
	if collection and _level.shock:
		return maxi(1, int(Trial.SHOCK_PULSES[_level.shock]) - (16 if _elite else 0))
	return (16 if _elite > 0 else 32) - 2 * _level.shock

func max_charge() -> int:
	if ring:
		return 0
	return 0 if not _level.shock else charge_cost() * (2 if _elite >= 2 else 1)

func shock_multiplier() -> int:
	if ring:
		return 18 if training.has("shock") else 0
	if collection:
		return Trial.SHOCK_MULTIPLIER[_level.shock] + Training.SHOCK[training.get("shock",0)]
	return 8 + 4 * _level.shock if _level.shock else 0

## Absolute radius before room-specific discovery bonuses.
func shock_radius() -> float:
	if ring:
		return 5.0 if training.has("shock") else 0.0
	if not _level.shock:
		return 0.0
	if collection:
		return Trial.SHOCK_RADIUS_M[_level.shock] + (1.4 if _elite >= 3 else 0.0)
	return (5.0 if _elite >= 3 else 3.6) + 0.35 * _level.shock

func grant_shock() -> bool:
	if ring:
		return effects.waits.erase("shock")
	var before := charge
	charge = mini(charge + charge_cost(), max_charge())
	return charge > before

## Call only on real first crossing, including when Q is still locked.
## Only new rides while locked create a pending entitlement. Spending never
## clears this flag. Legacy already-used passes can mark it at migration.
func grant_garden() -> bool:
	if garden_claimed:
		return false
	garden_claimed = true
	_reserved = not ring and _level.shock == 0
	grant_shock()
	return true

func ready(id: String) -> bool:
	if ring and id not in Ring.ACTIVES:
		return effects.ready(id,training)
	if Skills.is_plugin(id):
		return skill_level(id) > 0 and float(_skill_timers.get(id, 0.0)) <= EPS
	if not _level.get(id, 0):
		return false
	if id == "shock":
		return charge >= charge_cost() and _recovery == 0.0
	return _timers[id] == 0.0

## Check ready("shock") before attempting a Q pull. Call this once with
## the committed pickup count, before any grant triggered by that pickup.
## Only ordinary productive pulses charge Q, regardless of paper count.
func record_pull(taken: int, burst := false) -> bool:
	if ring:
		return taken > 0 and burst and effects.fire("shock",training)
	if taken <= 0:
		return false
	if burst:
		if not ready("shock"):
			return false
		charge -= charge_cost()
		_recovery = shock_rest()
	elif charge < max_charge():
		charge += 1
	else:
		return false
	return true

static func duration(tier: int) -> float:
	return 3.0 + tier if tier > 0 else 0.0

static func cooldown(tier: int) -> float:
	return 20.0 - tier * 2.0 if tier > 0 else 0.0

func active_duration(tier: int) -> float:
	return Trial.ACTIVE_SECONDS[tier] if collection else duration(tier)

func rest_duration(tier: int) -> float:
	return Trial.REST_SECONDS[tier] if collection else cooldown(tier)

func shock_rest() -> float:
	return maxf(RECOVERY, Trial.SHOCK_REST_SECONDS[_level.shock]) if collection else RECOVERY

func pull_percent(tier: int) -> int:
	if ring:
		return 200 if tier else 100
	if collection:
		return Trial.OVERDRIVE_PERCENT[tier] + Training.PULL[training.get("overdrive",0)]
	return 100 + (25 * (1 + tier) if tier else 0)

func magnet_radius(tier: int) -> float:
	if ring:
		return Passives.EXTRA_REACH if tier else 0.0
	if collection:
		return Trial.MAGNET_M[tier] + Training.REACH[training.get("magnet",0)]
	return 0.35 + 0.25 * tier if tier else 0.0

func _rest(id: String) -> float:
	return cooldown(_fired[id]) if _old_cast.has(id) else rest_duration(_fired[id])

func _duration(id: String) -> float:
	return duration(_fired[id]) if _old_cast.has(id) else active_duration(_fired[id])

func convert_active_casts() -> void:
	collection = true
	for id in BURSTS:
		if _fired[id]:
			_old_cast[id] = true

## Discrete C and X presses only. Activation does not take paper. Q is
## resolved by record_pull after the room has verified reach and bin space.
func activate(id: String) -> bool:
	if ring and id not in Ring.ACTIVES:
		return false
	if Skills.is_plugin(id):
		return activate_skill(id)
	if id not in BURSTS or not ready(id):
		return false
	var tier := int(_level[id])
	_fired[id] = tier
	_timers[id] = active_duration(tier) + rest_duration(tier)
	return true

## Reserve active seconds while that attachment is stowed. Recovery and
## spent cooldowns still advance, including Q on maintenance jobs.
func tick(delta: float, can_pull := true, can_widen := true) -> void:
	if not is_finite(delta) or delta <= 0:
		return
	if ring:
		_tick_ring(delta,can_pull,can_widen)
		return
	_recovery = maxf(0.0, _recovery - delta)
	if _recovery < EPS:
		_recovery = 0.0
	for id in BURSTS:
		if _fired[id] == 0:
			continue
		if not (can_pull if id == "overdrive" else can_widen) and _active_seconds(id) > 0.0:
			continue
		var left := float(_timers[id]) - delta
		if left < EPS:
			_timers[id] = 0.0
			_fired[id] = 0
			_old_cast.erase(id)
		else:
			_timers[id] = left
	_tick_skills(delta)

func _active_seconds(id: String) -> float:
	var left := float(_timers[id]) - _rest(id)
	return left if left > EPS else 0.0

func overdriving() -> bool:
	if ring:
		return effects.active.has("overdrive")
	return _active_seconds("overdrive")>0.0

## Apply only to manual ordinary pickups before capacity clamping. Round
## fractional boosts up so even a single-scrap pull can benefit.
func pull_limit(base: int) -> int:
	if not overdriving():
		return base
	if ring:
		return 2*base
	if collection and not _old_cast.has("overdrive"):
		return (base * pull_percent(_fired.overdrive) + 99) / 100
	return base + (base * (1 + int(_fired.overdrive)) + 3) / 4

func radius_bonus() -> float:
	if ring:
		return Passives.EXTRA_REACH if effects.active.has("magnet") else 0.0
	if _active_seconds("magnet") == 0:
		return 0.0
	return 0.35 + 0.25 * _fired.magnet if _old_cast.has("magnet") else magnet_radius(_fired.magnet)

## Seconds = time until timer-ready, excluding any unearned Q pulses.
## Fraction = 0 locked or 1 ready. Q uses the slower of the recovery and
## pulse gates, including when a reservoir has stored a second shot. C/X
## count down their active fill, then count back up during cooldown.
func slot(id: String) -> Dictionary:
	if ring and (id in Ring.PASSIVES or id.is_empty()):
		var status := passive_status(id)
		status.id = id
		status.active = status.active_seconds > 0.0
		status.fraction = 1.0 - status.seconds/Ring.CLEAN_WAIT[status.level] if status.level else 0.0
		status.pulls_needed = 0
		status.charges = 0
		return status
	if Skills.is_plugin(id):
		return _plugin_slot(id)
	if not _level.has(id):
		return {}
	var data := {"level":_level[id], "active":false, "ready":ready(id), "seconds":0.0,
		"active_seconds":0.0, "fraction":0.0, "pulls_needed":0, "charges":0}
	if not _level[id]:
		return data
	if id == "shock":
		data.seconds = _recovery
		data.charges = charge / charge_cost()
		data.pulls_needed = maxi(0, charge_cost() - charge)
		data.fraction = minf(1.0 - _recovery / shock_rest(), float(charge) / charge_cost())
	elif _fired[id] != 0:
		data.active_seconds = _active_seconds(id)
		data.active = data.active_seconds > 0
		data.seconds = _timers[id]
		data.fraction = data.active_seconds / _duration(id) if data.active else maxf(0, 1.0 - data.seconds / _rest(id))
	else:
		data.fraction = 1.0
	return data

func snapshot() -> Dictionary:
	if ring:
		return {"version":2,"garden":garden_claimed,"ranks":training.duplicate(),
			"equipped":equipped_ids(),"boss":boss_passives(),"skill_timers":_skill_timers.duplicate(),
			"passives":effects.snapshot()}
	var state := {"version":1, "charge":charge, "recovery":_recovery, "garden":garden_claimed, "reserved":_reserved,
		"timers":_timers.duplicate(), "fired":_fired.duplicate()}
	if collection:
		state.old_cast = _old_cast.duplicate()
	if not _skill_levels.is_empty() or not _is_default():
		state.equipped = _equipped.duplicate()
		state.skill_levels = _skill_levels.duplicate()
		state.skill_timers = _skill_timers.duplicate()
	return state

## Reject partial snapshots atomically. Legacy saves without a belt should
## use a fresh instance. Reopening never replays activations or grants.
func restore(saved: Dictionary) -> bool:
	if not _integer(saved.get("version"),2):
		return false
	if saved.version == 2:
		return _restore_ring(saved)
	if saved.version != 1:
		return false
	if not _integer(saved.get("charge"), max_charge()) or typeof(saved.get("garden")) != TYPE_BOOL:
		return false
	if typeof(saved.get("reserved")) != TYPE_BOOL or (saved.reserved and (not saved.garden or _level.shock != 0)):
		return false
	if not _seconds(saved.get("recovery")):
		return false
	if not saved.get("timers") is Dictionary or not saved.get("fired") is Dictionary:
		return false
	var old = saved.get("old_cast",{})
	if not old is Dictionary or (not collection and saved.has("old_cast")):
		return false
	for id in old:
		if id not in BURSTS or old[id] != true or not _integer(saved.fired.get(id),MAX_LEVEL) or not saved.fired[id]:
			return false
	var waits := {}
	for id in BURSTS:
		var tier = saved.fired.get(id)
		if not _integer(tier, _level[id]):
			return false
		var left = saved.timers.get(id)
		var bound := duration(tier) + cooldown(tier) if old.has(id) else active_duration(tier) + rest_duration(tier)
		if not _seconds(left) or (left == 0) != (tier == 0):
			return false
		waits[id] = minf(left, bound)
	var sockets := _valid_sockets(saved)
	if sockets.is_empty():
		return false
	ring = false
	_old_cast = old.duplicate()
	charge = int(saved.charge)
	_recovery = minf(saved.recovery, shock_rest() if _level.shock else 0.0)
	garden_claimed = saved.garden
	_reserved = saved.reserved
	for id in BURSTS:
		_timers[id] = waits[id]
		_fired[id] = int(saved.fired[id])
	_equipped.assign(sockets.equipped)
	_skill_levels = sockets.levels
	_skill_timers = sockets.timers
	return true


# --- Swappable sockets and plug-in skills -----------------------------------

func _is_default() -> bool:
	for i in 3:
		if _equipped[i] != DEFAULT_EQUIPPED[i]:
			return false
	return true

## Validated copy of the socket fields, or {} if any is malformed. Saves
## written before sockets existed restore onto the default belt.
func _valid_sockets(saved: Dictionary) -> Dictionary:
	if not (saved.has("equipped") or saved.has("skill_levels") or saved.has("skill_timers")):
		return {"equipped": DEFAULT_EQUIPPED.duplicate(), "levels": {}, "timers": {}}
	var eq = saved.get("equipped", DEFAULT_EQUIPPED)
	var lv = saved.get("skill_levels", {})
	var tm = saved.get("skill_timers", {})
	if not eq is Array or eq.size() != 3 or not lv is Dictionary or not tm is Dictionary:
		return {}
	var levels := {}
	for id in lv:
		if not (id is String or id is StringName) or not Skills.is_plugin(str(id)):
			return {}
		var stage = lv[id]
		if not _integer(stage, Skills.max_stage(str(id))) or stage < 1:
			return {}
		levels[str(id)] = int(stage)
	var timers := {}
	for id in tm:
		if not (id is String or id is StringName) or not levels.has(str(id)):
			return {}
		var left = tm[id]
		if not _seconds(left):
			return {}
		left = minf(left, Skills.stage_cooldown(str(id), levels[str(id)]))
		if left > EPS:
			timers[str(id)] = left
	var sockets: Array[String] = []
	for id in eq:
		if not (id is String or id is StringName) or not Skills.has_skill(str(id)) or str(id) in sockets:
			return {}
		if Skills.is_plugin(str(id)) and not levels.has(str(id)):
			return {}
		sockets.append(str(id))
	return {"equipped": sockets, "levels": levels, "timers": timers}

func equipped_ids() -> Array[String]:
	return _equipped.duplicate()

func equipped_id(slot_index: int) -> String:
	return _equipped[slot_index] if slot_index >= 0 and slot_index < 3 else ""

func slot_for(id: String) -> int:
	return -1 if id.is_empty() else _equipped.find(id)

func key_for(id: String) -> Key:
	var slot_index := slot_for(id)
	return SOCKET_KEYS[slot_index] if slot_index >= 0 else KEY_NONE

func key_label(id: String, fallback := "") -> String:
	var slot_index := slot_for(id)
	return SOCKET_LABELS[slot_index] if slot_index >= 0 else fallback

func skill_level(id: String) -> int:
	if ring:
		return int(training.get(id,0))
	if _level.has(id):
		return int(_level[id])
	return int(_skill_levels.get(id, 0))

## Binds a skill to Q (0), C (1) or X (2). A skill already on another socket
## trades places, so no skill is ever bound twice.
func equip(slot_index: int, id: String) -> bool:
	if ring:
		return _fit_ring(slot_index,id)
	if slot_index < 0 or slot_index >= 3 or not Skills.has_skill(id):
		return false
	if Skills.is_plugin(id) and skill_level(id) <= 0:
		return false
	var other := slot_for(id)
	if other == slot_index:
		return true
	if other >= 0:
		_equipped[other] = _equipped[slot_index]
	_equipped[slot_index] = id
	return true

## Plug-in skills only. Stage 0 removes the skill and gives its socket back
## to a default skill. A first unlock takes the first socket still empty.
func set_skill_level(id: String, stage: int) -> bool:
	if ring:
		return false
	if not Skills.is_plugin(id) or stage < 0 or stage > Skills.max_stage(id):
		return false
	if stage == 0:
		_skill_levels.erase(id)
		_skill_timers.erase(id)
		var at := slot_for(id)
		if at >= 0:
			var fallback: String = DEFAULT_EQUIPPED[at]
			if fallback in _equipped:
				for candidate: String in DEFAULT_EQUIPPED:
					if candidate not in _equipped:
						fallback = candidate
						break
			_equipped[at] = fallback
		return true
	_skill_levels[id] = stage
	# The new stage may wait less than the cast that is still recovering. A
	# longer wait than the stage allows would also make the save unreadable.
	if _skill_timers.has(id):
		_skill_timers[id] = minf(float(_skill_timers[id]), Skills.stage_cooldown(id, stage))
	if slot_for(id) == -1:
		for i in 3:
			if skill_level(_equipped[i]) == 0:
				_equipped[i] = id
				break
	return true

## Plug-in skills only: starts the stage's cooldown. The room resolves the
## effect itself (aim, pickup and bag space) after this returns true.
func activate_skill(id: String) -> bool:
	if not Skills.is_plugin(id) or not ready(id):
		return false
	var wait := Skills.stage_cooldown(id, skill_level(id))
	if wait > EPS:
		_skill_timers[id] = wait
	return true

func _plugin_slot(id: String) -> Dictionary:
	var lvl := skill_level(id)
	var rem := float(_skill_timers.get(id, 0.0))
	var max_cd := Skills.stage_cooldown(id, lvl)
	var frac := 0.0
	if lvl > 0:
		frac = 1.0 if rem <= EPS or max_cd <= EPS else clampf(1.0 - rem / max_cd, 0.0, 1.0)
	return {"id": id, "level": lvl, "stage": lvl, "active": false, "ready": ready(id), "seconds": rem,
		"active_seconds": 0.0, "fraction": frac, "pulls_needed": 0, "charges": 0}

## Status of whatever is bound to socket 0..2, with its id.
func slot_at(slot_index: int) -> Dictionary:
	var id := equipped_id(slot_index)
	var data := slot(id)
	data["id"] = id
	return data
