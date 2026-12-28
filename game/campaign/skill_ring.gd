extends RefCounted
## Clockwise, starting with the train at twelve o'clock. Each passive sits
## between the active at its index and the next active, including the wrap.
const ACTIVES := ["phantom_express","typhoon_drones","annihilator","solar_guillotine","prism_ricochet","chrono_singularity"]
const PASSIVES := ["overdrive","shock","supernova","disco_ball","magnet","time_warp"]
const NAMES := {"overdrive":"Overdrive","shock":"Shockwave","supernova":"Supernova",
	"disco_ball":"Disco Ball","magnet":"Magnet","time_warp":"Time Warp"}
const FIND_SECONDS := 8.0
const FIND_NAMES := ["Find","Enhanced Find","Master Find","Afterglow"]
const FIND_TEXT := [
	"Mark remaining paper for 8 seconds.",
	"Mark remaining paper and highlight dense piles for 8 seconds.",
	"Highlight paper, dense piles and gold foil for 8 seconds.",
	"Reveal paper, dense piles and gold foil, then sweep nearby paper."]
const CLEAN := {
	"overdrive":"Sustain a pull to double vacuum power for 10 seconds.",
	"shock":"When dense paper surrounds you, sweep a circle around you.",
	"supernova":"Collect a large pile to start a chain of blasts through nearby piles.",
	"disco_ball":"When several piles are in reach, sweep them with beams of light.",
	"magnet":"When paper lies just beyond reach, boost suction range for 12 seconds.",
	"time_warp":"When two equipped skills are cooling down, recharge twice as fast for 15 seconds."}
const FIGHT := {
	"overdrive":"Below 25% stamina, recover twice as fast for 5 seconds.",
	"shock":"Hit with Rift Tear during recovery to deal extra stagger.",
	"supernova":"Land a riposte to detonate the exposed core for extra damage.",
	"disco_ball":"Destroy a crane to reflect beams into the rest of the swarm.",
	"magnet":"Land a blade hit while low on ammo to recover extra tickets.",
	"time_warp":"Jump over a ground wave to gain bonus Ultra charge."}
const CLEAN_WAIT := [0,90,75,60]
const BOSS_WAIT := [0,45,35,25]
const DURATION := {"overdrive":10.0,"magnet":12.0,"time_warp":15.0}
const PAIR_LEVEL := 3
const PASSIVE_PRICE := [0,2,4]
const MAX_SPENT := 163

static func parents(id: String) -> Array:
	var i := PASSIVES.find(id)
	return [ACTIVES[i],ACTIVES[(i+1)%6]] if i >= 0 else []

static func links(id: String) -> Array:
	if id == "find":
		return ACTIVES.duplicate()
	var i := ACTIVES.find(id)
	return [PASSIVES[(i+5)%6],PASSIVES[i]] if i >= 0 else parents(id)

static func limit(id: String) -> int:
	if id == "find":
		return 1
	if id in ACTIVES:
		return 6
	return 3 if id in PASSIVES else 0

static func cost(id: String, level: int) -> int:
	if level < 0 or level >= limit(id):
		return 0
	return PASSIVE_PRICE[level] if id in PASSIVES else level+1

static func spent(ranks: Dictionary) -> int:
	var points := int(ranks.get("find",0))
	for id in ACTIVES:
		var level := int(ranks.get(id,0))
		points += level*(level+1)/2
	for id in PASSIVES:
		for level in int(ranks.get(id,0)):
			points += PASSIVE_PRICE[level]
	return points

static func count(ranks: Dictionary) -> int:
	var total := 0
	for id in PASSIVES:
		total += int(ranks.has(id))
	return total

## A passive's free first level is derived, never a separate purchase.
static func unlock_pairs(ranks: Dictionary) -> Array[String]:
	var unlocked: Array[String] = []
	for i in 6:
		if ranks.has(PASSIVES[i]):
			continue
		if ranks.get(ACTIVES[i],0) >= PAIR_LEVEL and ranks.get(ACTIVES[(i+1)%6],0) >= PAIR_LEVEL:
			ranks[PASSIVES[i]] = 1
			unlocked.append(PASSIVES[i])
	return unlocked

static func valid(ranks: Dictionary) -> bool:
	if not ranks.is_empty() and not ranks.has("find"):
		return false
	for id in ranks:
		var n: Variant = ranks[id]
		if not id is String or not (n is int or n is float) or not is_finite(n) or n < 1 or n > limit(id) or n != int(n):
			return false
		if id in PASSIVES:
			for parent in parents(id):
				var level: Variant = ranks.get(parent,0)
				if not (level is int or level is float) or level < PAIR_LEVEL:
					return false
	return true

static func valid_slots(slots: Array, ranks: Dictionary, boss: bool) -> bool:
	if slots.size() != (2 if boss else 3):
		return false
	var allowed := PASSIVES if boss else ACTIVES
	var seen := {}
	for id in slots:
		if id is String and id.is_empty():
			continue
		if not id is String or id not in allowed or not ranks.has(id) or seen.has(id):
			return false
		seen[id] = true
	return true

static func signature(level: int) -> int:
	return 2 if level >= 6 else (1 if level >= 3 else 0)
