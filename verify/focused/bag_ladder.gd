extends SceneTree
## Standalone in-memory contract. No saves, renderer, scene or player state.
const Fixture = preload("res://verify/focused/fixture.gd")
const Ladder = preload("res://game/campaign/bag_ladder.gd")
const SLOTS := [18, 100, 500, 5000, 25000, 120000, 350000, 800000, 1000000,
	2500000, 5000000, 10000000, 20000000, 50000000, 100000000]
const SPEND := [0, 30, 150, 800, 3800, 21800, 96800, 236800, 496800,
	896800, 2396800, 7396800, 22396800, 82396800, 202396800]


func _initialize() -> void:
	var t := Fixture.new("bag-ladder")
	t.check(Ladder.MAX_LEVEL == 14 and Ladder.COSTS.size() == 14 and Ladder.BASE == SLOTS,
			"18 by hand and exactly 14 storage tiers")
	var wall := {"skate":true, "lens":true, "cam":true, "remote":true, "impeller":true}
	for number in range(101, 110):
		wall["key%d" % number] = true
	var original := wall.duplicate()
	t.check(Ladder.wall_slots(wall) == 24 and Ladder.capacity(0, 100, wall) == 42,
			"new run with Skate and all nine keys keeps a base of 18")
	t.check(Ladder.capacity(0, 200, wall) == 60 and Ladder.capacity(0, 150, {}) == 27,
			"wall bonuses stay outside permanent multipliers")
	t.check(Ladder.wall_slots({"skate":false, "key101":false, "key100":true, "keyboard":true}) == 0,
			"unearned and unknown wall items grant nothing")
	var paid := 0
	for level in SLOTS.size():
		var slots: int = SLOTS[level]
		t.check(Ladder.base_slots(level) == slots and Ladder.credited_level(slots) == level,
				"exact tier %d and import boundary" % level)
		for percent: int in [100, 150, 200]:
			t.check(Ladder.capacity(level, percent, wall) == slots * percent / 100 + 24,
					"one permanent multiplier and one archive at %d, %d%%" % [level, percent])
		if level == Ladder.MAX_LEVEL:
			break
		var price := Ladder.price(level)
		paid += price
		t.check(price > 0 and paid == SPEND[level + 1] and Ladder.next_level(level) == level + 1,
				"whole tier price from %d" % level)
		if level >= 5:
			var fitted: int = (slots + SLOTS[level+1])/2
			t.check(Ladder.base_slots(level,0,true) == fitted and Ladder.base_slots(level,fitted+1,true) == fitted+1,
					"first fitting gives half the gain without shrinking retained storage at %d" % level)
		var between: int = SLOTS[level + 1] - 1
		t.check(Ladder.credited_level(between) == level and Ladder.base_slots(0, between) == between
				and Ladder.next_level(0, between) == level + 1 and Ladder.price(0, between) == price,
				"pay only for a genuine increase at %d" % between)
	t.check(wall == original and Ladder.next_level(14) == -1 and Ladder.price(14) == -1,
			"no mutation and no purchase at maximum")
	t.check(Ladder.price(-1) == -1 and Ladder.price(15) == -1 and Ladder.base_slots(-1) == 0
			and Ladder.capacity(15, 100, wall) == 0 and Ladder.next_level(2, -1) == -1,
			"invalid ranks and floors do not index the ladder")
	for retained: int in [5200000, 6500000, 9999999, 9000000]:
		t.check(Ladder.credited_level(retained) == 10 and Ladder.capacity(10, 150, wall, retained)
				== retained * 150 / 100 + 24 and Ladder.price(10, retained) == 5000000
				and Ladder.capacity(11, 150, wall, retained) == 15000024,
				"retained %d is never rounded down or multiplied twice" % retained)
	t.check(Ladder.price(0, 120000000) == -1 and Ladder.capacity(14, 200, wall, 120000000) == 240000024,
			"larger old storage remains usable, with no dead purchase")
	t.check(Ladder.loads_left(0, 0, 18) == 0 and Ladder.loads_left(0, 18, 18) == 1
			and Ladder.loads_left(1, 18, 18) == 2 and Ladder.loads_left(1, 17, 18) == 1
			and Ladder.loads_left(1000000, 0, 50000) == 20 and Ladder.loads_left(250000000, 0, 100000000) == 3,
			"remaining loads include exact-full and final cash-out")
	t.check(Ladder.loads_left(1, 0, 0) == -1 and Ladder.loads_left(1, 19, 18) == -1
			and Ladder.loads_left(-1, 1, 18) == -1 and Ladder.loads_left(1, -1, 18) == -1,
			"bad preview inputs fail closed")
	t.finish(self)
