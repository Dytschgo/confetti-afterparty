extends RefCounted
## Cleaning timers run on floor time. The arena owns fresh per-attempt timers.
## A ready effect does not spend its wait until the caller commits useful work.
signal fired(id: String)

const Ring = preload("res://game/campaign/skill_ring.gd")
const EPS := 1.0e-8
const EXTRA_REACH := 1.9
var check_in := 0.0 # Time until the next local pile query, distinct from a spent cooldown.
# Closing a menu or changing floors dismisses the marks. It must not grant
# a second Afterglow pickup in the same eight seconds of play.
var sweep_wait := 0.0
var waits := {}
var active := {}
var _streak := 0
var _gap := 0.0

func ready(id: String, ranks: Dictionary) -> bool:
	return id in Ring.PASSIVES and ranks.has(id) and not waits.has(id)

func status(id: String, ranks: Dictionary) -> Dictionary:
	return {"level":int(ranks.get(id,0)), "ready":ready(id,ranks),
		"seconds":float(waits.get(id,0.0)), "active_seconds":float(active.get(id,0.0))}

func fire(id: String, ranks: Dictionary) -> bool:
	if not ready(id,ranks):
		return false
	waits[id] = float(Ring.CLEAN_WAIT[ranks[id]])
	if Ring.DURATION.has(id):
		active[id] = Ring.DURATION[id]
	fired.emit(id)
	return true

## Consecutive, productive vacuum pulses. Empty pulls and pauses cannot
## arm an activation far away from the next pile.
func pulled(n: int, cadence: float, ranks: Dictionary) -> bool:
	if n <= 0 or not ready("overdrive",ranks):
		_streak = 0
		return false
	_streak += 1
	_gap = maxf(0.45, cadence*1.75)
	if _streak < 3:
		return false
	_streak = 0
	return fire("overdrive",ranks)

func tick(delta: float, can_pull: bool, can_widen: bool) -> void:
	sweep_wait = maxf(0.0,sweep_wait-delta)
	check_in = maxf(0.0,check_in-delta)
	_gap = maxf(0.0,_gap-delta)
	if _gap <= EPS or not can_pull:
		_streak = 0
	for id in waits.keys():
		if active.has(id):
			if (id == "magnet" and not can_widen) or (id == "overdrive" and not can_pull):
				continue
			active[id] -= delta
			if active[id] <= EPS:
				active.erase(id)
		waits[id] -= delta
		if waits[id] <= EPS:
			waits.erase(id)

func snapshot() -> Dictionary:
	var saved := {"waits":waits.duplicate(),"active":active.duplicate()}
	if sweep_wait > EPS:
		saved.afterglow = sweep_wait
	return saved

func restore(saved: Variant, ranks: Dictionary) -> bool:
	if not saved is Dictionary or not saved.get("waits") is Dictionary or not saved.get("active") is Dictionary:
		return false
	if saved.has("afterglow") and (not _positive(saved.afterglow) or Ring.count(ranks) != Ring.PASSIVES.size()):
		return false
	var remaining := {}
	var live := {}
	for id in saved.waits:
		var seconds: Variant = saved.waits[id]
		if id not in Ring.PASSIVES or not ranks.has(id) or not _positive(seconds):
			return false
		remaining[id] = minf(seconds,Ring.CLEAN_WAIT[ranks[id]])
	for id in saved.active:
		var seconds: Variant = saved.active[id]
		if not Ring.DURATION.has(id) or not remaining.has(id) or not _positive(seconds):
			return false
		live[id] = minf(remaining[id],minf(seconds,Ring.DURATION[id]))
	sweep_wait = minf(Ring.FIND_SECONDS,saved.get("afterglow",0.0))
	waits = remaining
	active = live
	return true

static func _positive(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value > 0.0
