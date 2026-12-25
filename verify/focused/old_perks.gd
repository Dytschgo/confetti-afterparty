extends RefCounted
## Builds the saves older versions wrote when lifetime pickups bought permanent
## bonuses (Late Checkout). The game no longer sells them, but must keep
## reading those saves with their bonuses intact.
const Model = preload("res://game/campaign/milestones.gd")


static func banked(m: Model) -> int:
	return Model.GOALS.filter(func(goal: int): return m.lifetime>=goal).size()-m._spent()


static func spend(m: Model, picks: Array) -> bool:
	var next := m.perks.duplicate()
	for pick: String in picks:
		next[pick] += 1
	if picks.size()>banked(m) or next.values().max()>Model.MAX_TIER:
		return false
	m.perks = next
	m.run += 1
	m._lap = 0
	m._marks.fill(0)
	return true


static func restart(j, seed_input: int, picks: Array) -> String:
	var m := Model.new()
	if not j._can_publish_lobby() or not m.restore(j.milestone.snapshot()) or not spend(m,picks):
		return ""
	return j._drop_boosts(j._publish_lobby(seed_input,m,true))
