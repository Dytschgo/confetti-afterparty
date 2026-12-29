extends RefCounted
## Run inventory supplies the purchased level and any pre-perk inherited floor.
## No door, service, vacuum or motor can raise this base during play.
const BASE := [18, 100, 500, 5000, 25000, 120000, 350000, 800000, 1000000,
	2500000, 5000000, 10000000, 20000000, 50000000, 100000000]
const COSTS := [30, 120, 650, 3000, 18000, 75000, 140000, 260000, 400000,
	1500000, 5000000, 15000000, 60000000, 120000000]
# The last three single-payment bags shrank in Collection format 4. These
# old sizes are also the only valid carryovers from a prior Collection bag.
const OLD_SLOTS := {3:50000, 4:150000, 5:250000}
const MAX_LEVEL := 14
const KEY_IDS := ["key101", "key102", "key103", "key104", "key105",
	"key106", "key107", "key108", "key109"]


static func base_slots(level: int, retained_base := 0, half := false) -> int:
	if level < 0 or level > MAX_LEVEL or retained_base < 0:
		return 0
	var slots: int = BASE[level]
	if half and level >= 5 and level < MAX_LEVEL:
		slots = (slots + BASE[level+1])/2
	return maxi(slots, retained_base)


static func wall_slots(items: Dictionary) -> int:
	var extra := 15 if items.get("skate", false) == true else 0
	for id in items:
		if id in KEY_IDS and items[id] == true:
			extra += 1
	return extra


static func capacity(level: int, bag_percent: int, items: Dictionary, retained_base := 0) -> int:
	var base := base_slots(level, retained_base)
	if base == 0 or bag_percent <= 0:
		return 0
	return base * bag_percent / 100 + wall_slots(items)


## On conversion, credit only ladder steps covered by the old unmodified
## storage. Store the exact old amount as well, including between-step values.
static func credited_level(retained_base: int, previous := false) -> int:
	var level := 0
	while level < MAX_LEVEL:
		var slots: int = OLD_SLOTS.get(level+1, BASE[level+1]) if previous else BASE[level+1]
		if slots > retained_base:
			break
		level += 1
	return level


static func next_level(level: int, retained_base := 0) -> int:
	if level < 0 or level >= MAX_LEVEL or retained_base < 0:
		return -1
	var covered := maxi(level, credited_level(retained_base))
	return covered + 1 if covered < MAX_LEVEL else -1


static func price(level: int, retained_base := 0) -> int:
	var target := next_level(level, retained_base)
	return COSTS[target - 1] if target > 0 else -1


## Includes the held paper and final cash-out. The caller supplies only
## remaining floor paper, excluding anything already inside the bag.
static func loads_left(remaining: int, held: int, slots: int) -> int:
	if slots <= 0 or remaining < 0 or held < 0 or held > slots:
		return -1
	if remaining == 0 and held == 0:
		return 0
	return 1 + (remaining + held - 1) / slots
