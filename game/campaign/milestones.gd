extends RefCounted
## Lifetime pickups across runs. Older versions sold permanent bonuses for them
## (Late Checkout); those stay on the saves that own them and none are sold now.
## The caller persists snapshot() with the associated campaign checkpoint.
## Count committed, cumulative paper counts, never pull attempts, deposits,
## guest keys, fan movement, contracts unlocked or cosmetic particles.
const Hotel = preload("res://game/paper_field.gd")
const Tour = preload("res://game/scale/tour.gd")
const GOALS := [1000000, 2500000, 5000000, 10000000, 25000000, 50000000, 100000000, 1000000000]
const BRANCHES := ["money", "bag", "power", "speed"]
const GAINS := {"money":50, "bag":50, "power":35, "speed":15}
const MAX_TIER := 2
const SIDE_ROOMS := Tour.Identity.SIDE
const SITE_SIZE := 640
const MAIN := Tour.Identity.END
const MAX_EXACT := 9007199254740991 # JSON round trips through binary64.
const VERSION := 1

var lifetime := 0
var run := 0
var new_games := 0
var perks := {"money":0, "bag":0, "power":0, "speed":0}
# One counter per source in this run. On an encore only Tour counters roll.
# A run token belongs to the source checkpoint, never the currently open UI.
var _marks: Array[int] = []
var _lap := 0
var _closed_laps := 0

func _init() -> void:
	_marks.resize(MAIN + SIDE_ROOMS.size())
	_marks.fill(0)

static func _limit(index: int) -> int:
	if index < 2:
		return Hotel.LOBBY if index == 0 else Hotel.DANCE
	return Tour.TOTALS[index - 2] if index < MAIN else 3 * SITE_SIZE

static func _valid(value: Variant, maximum := MAX_EXACT) -> bool:
	return (value is int or value is float) and value >= 0 and value <= maximum and value == int(value)

func _spent() -> int:
	return perks.money + perks.bag + perks.power + perks.speed

func money_percent() -> int:
	return 100 + perks.money * GAINS.money

func bag_percent() -> int:
	return 100 + perks.bag * GAINS.bag

func power_percent() -> int:
	return 100 + perks.power * GAINS.power

func speed_percent() -> int:
	return 100 + perks.speed * GAINS.speed

## room 0/1 = hotel, room 2..10 = Tour stage + 2. For a service passage
## use side=true and the cumulative 1920 minus the three live counters.
## Returns the new pickup count, zero for stale/duplicate, -1 for invalid.
func credit(run_id: int, room: int, removed: int, lap := 0, side := false) -> int:
	if run_id < 0 or run_id > run or room < 0 or room >= MAIN or lap < 0:
		return -1
	var source := room
	if side:
		var index := SIDE_ROOMS.find(room)
		if index < 0:
			return -1
		source = MAIN + index
	if removed < 0 or removed > _limit(source) or (room < 2 and lap != 0):
		return -1
	if run_id < run or (room >= 2 and lap < _lap):
		return 0
	var rollover := room >= 2 and lap > _lap
	if rollover and (lap != _lap + 1 or _closed_laps >= MAX_EXACT):
		return -1
	var delta := removed if rollover else removed - _marks[source]
	if delta <= 0 and not rollover:
		return 0
	if lifetime > MAX_EXACT - delta:
		return -1
	if rollover:
		for i in range(2, _marks.size()):
			_marks[i] = 0
		_lap = lap
		_closed_laps += 1
	_marks[source] = removed
	lifetime += delta
	return delta

## The side job may have advanced since the last save. An older site
## snapshot must never be paired with a newer lifetime count on disk.
func credit_service(room: int, remaining: int, lap: int) -> bool:
	var taken := 3*SITE_SIZE - remaining
	if credit(run,room,taken,lap,true) < 0:
		return false
	return lap == _lap and _marks[MAIN+SIDE_ROOMS.find(room)] == taken

## Deliberately choosing New Game retires a partial run and
## keeps the count.
func fresh_campaign() -> bool:
	if run >= MAX_EXACT:
		return false
	run += 1
	new_games += 1
	_lap = 0
	_marks.fill(0)
	return true

func snapshot() -> Dictionary:
	return {"version":VERSION, "run":run, "new_games":new_games, "lifetime":lifetime, "perks":perks.duplicate(),
		"lap":_lap, "closed_laps":_closed_laps, "marks":_marks.duplicate()}

## Validate before replacing live data. A failed load cannot issue points
## or authorize a reset. Older counters from a rolled-back source never pay.
func restore(data: Variant) -> bool:
	if not data is Dictionary or not _valid(data.get("version"), VERSION) or data.version != VERSION:
		return false
	for key in ["run", "lifetime", "lap", "closed_laps"]:
		if not _valid(data.get(key)):
			return false
	if data.run < run or data.lifetime < lifetime or data.closed_laps < _closed_laps or data.lap > data.closed_laps:
		return false
	if data.run == run and (data.lap < _lap or int(data.lap)-_lap != int(data.closed_laps)-_closed_laps):
		return false
	if not data.get("marks") is Array or data.marks.size() != _marks.size():
		return false
	var next_marks: Array[int] = []
	var current := 0
	var per_lap := 0
	for i in _marks.size():
		if not _valid(data.marks[i], _limit(i)):
			return false
		var n := int(data.marks[i])
		if data.run == run and (i < 2 or data.lap == _lap) and n < _marks[i]:
			return false
		next_marks.append(n)
		current += n
		if i >= 2:
			per_lap += _limit(i)
	var retired := int(data.lifetime) - current
	# Bound the cumulative history without multiplying arbitrary JSON numbers.
	var room_sets := int(data.run) + int(data.closed_laps)
	if retired < 0 or (room_sets <= MAX_EXACT / per_lap and retired > room_sets * per_lap + int(data.run) * (Hotel.LOBBY + Hotel.DANCE)):
		return false
	# Within an existing run, a checkpoint cannot rewrite closed history.
	if data.run == run and data.lap == _lap:
		var previous := lifetime
		for mark in _marks:
			previous -= mark
		if retired != previous:
			return false
	if not data.get("perks") is Dictionary or data.perks.size() != BRANCHES.size():
		return false
	var allocation := {}
	var spent := 0
	for id in BRANCHES:
		if not _valid(data.perks.get(id), MAX_TIER) or data.perks[id] < perks[id]:
			return false
		allocation[id] = int(data.perks[id])
		spent += allocation[id]
	# Permanent ranks must have been affordable *before* this lobby began.
	if data.run == run and allocation != perks:
		return false
	if spent > 0 and (data.run == 0 or retired < GOALS[spent - 1]):
		return false
	# Each reset without a new perk requires at least an Express worth of
	# retired paper. Prior hotel/Tour rooms may be absent on a migrated run.
	# Check only newly closed history when restoring over a live model.
	if not _valid(data.get("new_games",0),int(data.run)):
		return false
	var fresh := int(data.get("new_games",0))-new_games
	if fresh < 0 or fresh > int(data.run)-run or (spent > _spent() and int(data.run)-run == fresh):
		return false
	var plain := int(data.run) - run - (spent - _spent()) - fresh
	var prior := lifetime
	for mark in _marks:
		prior -= mark
	if plain > 0 and plain > (retired - prior) / int(Tour.TOTALS[Tour.LAST]):
		return false
	new_games += fresh
	run = int(data.run)
	lifetime = int(data.lifetime)
	_lap = int(data.lap)
	_closed_laps = int(data.closed_laps)
	_marks = next_marks
	perks = allocation
	return true

## Call once for a profile without milestones, after validating its hotel
## masks and Tour field. Hotel = [520 - lobby.left, 1380 - dance.left].
## Only a perfect-clear medal proves a departed room's exact total. Count
## each medal at most once, never extrapolate from rank, cash or lap count.
## A medal for a still-incomplete current room belongs to a previous lap.
func import_legacy(hotel: Array, tour: Dictionary) -> bool:
	if run or lifetime or _closed_laps or hotel.size() != 2:
		return false
	var old := snapshot()
	for i in 2:
		if not _valid(hotel[i], _limit(i)):
			return false
		old.marks[i] = int(hotel[i])
		old.lifetime += int(hotel[i])
	if tour.is_empty():
		return restore(old)
	if not _valid(tour.get("stage"), Tour.LAST) or not _valid(tour.get("laps", 0)) or not _valid(tour.get("medals", 0), 511):
		return false
	var stage := int(tour.stage)
	var field: Variant = tour.get("field", {})
	if not _valid(tour.get("removed"), Tour.TOTALS[stage]) or not field is Dictionary:
		return false
	var amount := int(tour.removed)
	if field.has("live") and (not _valid(field.live) or field.live != Tour.TOTALS[stage] - amount):
		return false
	old.lap = int(tour.get("laps",0))
	old.closed_laps = old.lap
	old.marks[stage+2] = amount
	old.lifetime += amount
	for i in Tour.TOTALS.size():
		if not (int(tour.get("medals",0)) & (1 << i)):
			continue
		if i < stage:
			old.marks[i+2] = Tour.TOTALS[i]
		elif i == stage and amount == Tour.TOTALS[i]:
			continue # The live field already proves this medal.
		elif not old.lap:
			return false
		old.lifetime += Tour.TOTALS[i]
	if field.has("service"):
		var index := SIDE_ROOMS.find(stage+2)
		var state: Variant = field.service
		if index < 0 or not state is Array or state.size() != 4 or not state[3] is bool:
			return false
		var count := 3 * SITE_SIZE
		for i in 3:
			if not _valid(state[i], SITE_SIZE):
				return false
			count -= int(state[i])
		if state[3] and count != 3 * SITE_SIZE:
			return false
		old.marks[MAIN+index] = count
		old.lifetime += count
	return restore(old)
