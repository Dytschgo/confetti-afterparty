extends RefCounted
## Gallery and timing fixtures start directly in a requested room. Stage the
## missing SP on a fresh, disposable profile, then exercise real unlocks,
## slot placement, cooldowns and saves. Route tests earn their points instead.
const Journey = preload("res://game/campaign/journey.gd")
const Ring = Journey.Training.Ring

# These fixtures skip the preceding rooms. Fit their specified equipment
# before starting the clock, paying for both halves of split tiers.
static func equipment(j: Journey, target: Dictionary) -> bool:
	var gate := j.kit.motor_offer
	j.kit.motor_offer = Callable()
	for id: String in target:
		while j.kit.level(id) < target[id]:
			if not j.kit.buy(id):
				j.kit.motor_offer = gate
				push_error("Could not stage %s level %d" % [id, target[id]])
				return false
	j.kit.motor_offer = gate
	return true

static func prepare(j: Journey, target: Dictionary) -> bool:
	if not j.collection or not j.kit.belt.ring or not j.kit.belt.training.is_empty():
		return false
	var ranks := {"find":1}
	ranks.merge(target,true)
	if not Ring.valid(ranks):
		return false
	var cash := j.kit.cash
	j.kit.belt.legacy_credit = maxi(0,Ring.spent(ranks)-j.skill_points())
	for group in [["find"],target.keys().filter(func(id): return id in Ring.ACTIVES),Ring.PASSIVES]:
		for id in group:
			while j.kit.level(id) < ranks.get(id,0):
				if not j.train_skill(id):
					return false
	return j.kit.cash == cash and j.skill_points() >= 0
