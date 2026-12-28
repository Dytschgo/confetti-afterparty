extends RefCounted
## The campaign earns points from its existing floor and collection records.
## Rebuilding the receipts on load prevents repeat rewards from replays.
const Venue = preload("res://game/campaign/venue_identity.gd")
const Games = preload("res://game/campaign/activity_record.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const Build = preload("res://game/campaign/boss_build.gd")
const Ring = preload("res://game/campaign/skill_ring.gd")
const START := 2
const CLEAR := 2
const FINALE_BONUS := 4
const WIN := 3
const SET_BONUS := 2
const MAX_EARNED := 166
const RESET_PRICE := 10_000_000
const ACTIVES := Ring.ACTIVES
const PASSIVES := Ring.PASSIVES
# Pre-ring saved tiers and two-rank training. Never offered on new builds.
const OLD_PATHS := [
	["shock","annihilator","solar_guillotine"],
	["magnet","prism_ricochet","chrono_singularity"],
	["overdrive","typhoon_drones","phantom_express"]]
const OLD_PRICES := [[1,2],[2,3],[4,6]]
const SHOCK := [0,2,4]
const PULL := [0,20,40]
const REACH := [0.0,0.2,0.4]
const CAPACITY := [100,115,130]

static func _quarters(result: Dictionary, room: int, removed: int, total: int) -> void:
	for part in range(1,4):
		if removed*4 < total*part:
			break
		result["quarter/%d/%d" % [room,part*25]] = CLEAR

static func stamps(clocks: Array, rooms: Dictionary, items: Dictionary, works: bool, boss: bool, gold: bool,
		works_removed := 0, credit := 0) -> Dictionary:
	var result := {"start/0":START}
	for room in Venue.ORDER:
		var data: Dictionary = rooms.get(str(room),{})
		if room >= Venue.HOTEL_COUNT:
			_quarters(result,room,clocks[room].removed,Venue.TOTALS[room])
		if clocks[room].removed == Venue.TOTALS[room] and (room != 2 or data.get("gallery_mask",0) == 7):
			result["stage/%d" % room] = CLEAR + (FINALE_BONUS if room == Venue.FINAL else 0)
		if room in Games.DIRECT or Games.PARTS.has(room):
			var mask := Games.bits(room,data)
			for site in 3:
				# Lighthouse Island stamps the postcard for any finish.
				if room == Games.OCEAN and site == 2 and not gold:
					continue
				if mask & (1 << site):
					result["game/%d/%d" % [room,site]] = WIN
		if room == 1 and items.has("skate") and items.has("remote"):
			result["set/1"] = SET_BONUS
		elif room >= 2 and items.has(Venue.guest_key(room)) and (not Games.PARTS.has(room) or items.has(Games.PARTS[room])):
			result["set/%d" % room] = SET_BONUS
	_quarters(result,Venue.END,Venue.WORKS_TOTAL if works else works_removed,Venue.WORKS_TOTAL)
	if works or works_removed == Venue.WORKS_TOTAL:
		result["stage/%d" % Venue.END] = CLEAR
	if boss:
		result["stage/%d" % (Venue.END+1)] = CLEAR
	if credit > 0:
		var allowance := mini(credit,MAX_EARNED-balance(result,{}))
		if allowance > 0:
			result["legacy/0"] = allowance
	return result

static func balance(claims: Dictionary, ranks: Dictionary) -> int:
	var points := 0
	for value in claims.values():
		points += int(value)
	return points-Ring.spent(ranks)

static func rewards(claims: Dictionary, ranks: Dictionary) -> Dictionary:
	var result := {"start":0,"stages":0,"games":0,"sets":0,"legacy":0,"spent":Ring.spent(ranks),"earned":0}
	for key: String in claims:
		var kind := key.get_slice("/",0)
		match kind:
			"game": result.games += claims[key]
			"set": result.sets += claims[key]
			"start","legacy": result[kind] += claims[key]
			_: result.stages += claims[key]
		result.earned += claims[key]
	return result

static func _value(id: String, level: int, phase: int) -> String:
	if not level:
		return "Locked"
	if id == "find":
		return Ring.FIND_NAMES[phase]
	if id in PASSIVES:
		return "%d s cooldown" % Ring.CLEAN_WAIT[level]
	return "%s · %d s" % [Skills.footprint(id,level),int(Skills.stage_cooldown(id,level))]

static func _combat(id: String, level: int) -> String:
	if id == "find":
		return ""
	if id in PASSIVES:
		return Ring.FIGHT[id] + (" · %d s" % Ring.BOSS_WAIT[level] if level else "")
	return Build.value(id,level,Ring.signature(level))

static func tree(kit, claims: Dictionary) -> Array[Array]:
	var groups: Array[Array] = []
	var ranks: Dictionary = kit.belt.training
	var points := balance(claims,ranks)
	var phase: int = kit.belt.find_phase()
	var slots: Array = kit.belt.equipped_ids()+kit.belt.boss_passives()
	for ids in [["find"],ACTIVES,PASSIVES]:
		var group := []
		for id: String in ids:
			var level := int(ranks.get(id,0))
			var limit := Ring.limit(id)
			var next := mini(level+1,limit)
			var cost := Ring.cost(id,level)
			var kind := "active" if id in ACTIVES else ("passive" if id in PASSIVES else "root")
			var need := ""
			if id != "find" and not ranks.has("find"):
				need = "Unlock Find first"
			elif kind == "passive" and not level:
				need = "Reach level 3 in both linked skills"
			var title: String = Ring.FIND_NAMES[phase]
			var description: String = Ring.FIND_TEXT[phase]
			var color := Color("69f4de")
			if kind == "passive":
				title = Ring.NAMES[id]
				description = Ring.CLEAN[id]
				color = Color("ffcc6b")
			elif kind == "active":
				var spec := Skills.spec(id)
				title = spec.name
				description = spec.short_desc
				color = spec.accent
			var node := {"id":id,"kind":kind,"name":title,"rank":level,"tier":level,"max_rank":limit,
				"cost":cost,"available":cost>0 and cost<=points and need.is_empty(),"requirement":need,
				"description":description,"accent":color,"parents":Ring.parents(id),"links":Ring.links(id),
				"current":_value(id,level,phase),"next":_value(id,next,phase) if level < limit else "Max level",
				"combat":_combat(id,level),"next_combat":_combat(id,next) if level < limit else "",
				"slot":slots.find(id),"cooldown":0.0,"boss_cooldown":0}
			if kind == "passive":
				node.cooldown = Ring.CLEAN_WAIT[level]
				node.boss_cooldown = Ring.BOSS_WAIT[level]
			elif kind == "active":
				node.cooldown = Skills.stage_cooldown(id,level)
			group.append(node)
		groups.append(group)
	return groups

## Validate old training against its original gates before converting it.
## Cash-only tiers had no clear gate. A newer reward cannot repair an
## impossible purchase in an older save.
static func _valid_previous(kit, claims: Dictionary, ranks: Dictionary) -> bool:
	var clears := 0
	var points := 0
	for key: String in claims:
		if key.begins_with("stage/"):
			clears += 1
			points += claims[key]
		elif key.begins_with("game/") or key.begins_with("set/"):
			points += 1
	var known := 0
	for path in OLD_PATHS:
		for depth in path.size():
			var id: String = path[depth]
			if not ranks.has(id):
				continue
			var n: Variant = ranks[id]
			if not (n is float or n is int) or not is_finite(n) or n < 1 or n > 2 or n != int(n):
				return false
			if not kit.level("vacuum") or not kit.level(id) or clears < [0,2,5][depth]:
				return false
			if depth > 0 and not ranks.has(path[depth-1]):
				return false
			for index in int(n):
				points -= OLD_PRICES[depth][index]
			known += 1
	return known == ranks.size() and points >= 0

## The old profile is validated on a disposable kit. Retain the player's
## chosen keys, cash tiers, signature bonuses and unfinished recoveries.
## A migrated active ranks high enough to keep its old arena signature.
static func migrate(kit, claims: Dictionary, old: Dictionary) -> bool:
	if kit.belt.ring or not _valid_previous(kit,claims,old):
		return false
	var ranks := {"find":1}
	var actives := ["","",""]
	var passives := ["",""]
	var belt = kit.belt
	var prior: Array = belt.equipped_ids()
	for id in ACTIVES:
		var level := maxi(kit.level(id),int(old.get(id,0))*3)
		if level > 0:
			ranks[id] = level
			if id in prior:
				actives[prior.find(id)] = id
	for id in prior + belt.IDS:
		if id not in belt.IDS or not kit.level(id) or ranks.has(id):
			continue
		for parent in Ring.parents(id):
			ranks[parent] = maxi(Ring.PAIR_LEVEL,ranks.get(parent,0))
		var tier: int = kit.level(id)
		ranks[id] = maxi(1+int(old.get(id,0)),3 if tier >= 8 else (2 if tier >= 4 else 1))
		if id in prior and "" in passives:
			passives[passives.find("")] = id
		var slot: Dictionary = belt.slot(id)
		if slot.seconds > 0.0:
			belt.effects.waits[id] = minf(slot.seconds,Ring.CLEAN_WAIT[ranks[id]])
			if slot.active_seconds > 0.0:
				belt.effects.active[id] = minf(slot.active_seconds,Ring.DURATION[id])
	if not belt.set_build(ranks,actives,passives):
		return false
	kit.levels.find = 1
	# Only cover a shortfall on first conversion. Future rewards are capped
	# at the same lifetime total as a new run, even after a reset.
	belt.legacy_credit = maxi(0,-balance(claims,belt.training))
	return true

## Only the old belt's three abilities could convert above the free passive tier.
## A reset keeps Find and the original credit, even after more awards or retraining.
static func _legacy_limit(belt) -> int:
	if not belt.training.has("find"):
		return 0
	var ranks := {"find":1}
	for id in ACTIVES + belt.IDS:
		ranks[id] = Ring.limit(id)
	return Ring.spent(ranks)-START

static func restore(kit, claims: Dictionary, saved: Variant) -> bool:
	if not saved is Dictionary:
		return false
	if not kit.belt.ring:
		return not saved.has("version") and saved.get("ranks") is Dictionary and migrate(kit,claims,saved.ranks)
	if not kit.integer(saved.get("version"),2) or saved.version != 2 or saved.has("ranks"):
		return false
	var credit: Variant = saved.get("legacy",0)
	if not kit.integer(credit,_legacy_limit(kit.belt)):
		return false
	kit.belt.legacy_credit = int(credit)
	return balance(claims,kit.belt.training)+kit.belt.legacy_credit >= 0
