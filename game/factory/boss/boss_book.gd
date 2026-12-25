extends RefCounted
## The Proprietor's page in the campaign save: how often he won, and the
## player's best win. Anything unreadable in it is dropped, never the save.

const LONGEST := 36000.0
## Pieces of confetti in one shot, and the shots a lost try brings, up to 200.
const SHOT := 500000
const SHOTS_PER_LOSS := 30
const MOST_SHOTS := 200


## The paper for the next try after losing one with `paper`. A supply without a
## number (0, an old save) or a bigger one stays as it is.
static func after_loss(paper: int) -> int:
	return paper if paper <= 0 or paper >= MOST_SHOTS * SHOT else mini(paper + SHOTS_PER_LOSS * SHOT, MOST_SHOTS * SHOT)


## The part of a fight's summary worth keeping. Empty without a time.
static func win(summary: Dictionary) -> Dictionary:
	var seconds: Variant = summary.get("time_seconds")
	if not (seconds is float or seconds is int) or not is_finite(seconds) or seconds <= 0.0 or seconds > LONGEST:
		return {}
	return {"time_seconds": snappedf(seconds, 0.1), "tries": _count(summary.get("tries"), 1),
		"half": is_same(summary.get("half"), true), "second_try": is_same(summary.get("second_try"), true)}


## Smaller is better.
static func rank(entry: Dictionary) -> float:
	return float(entry.time_seconds) + LONGEST * (2.0 * float(entry.half) + float(entry.second_try))


static func read(stored: Variant) -> Dictionary:
	var out := {}
	if not stored is Dictionary:
		return out
	var losses := _count(stored.get("losses"), 0)
	if losses > 0:
		out.losses = losses
	var best: Variant = stored.get("win")
	if best is Dictionary:
		best = win(best)
		if not best.is_empty():
			out.win = best
	return out


## How a win was won, in plain words.
static func words(entry: Dictionary) -> String:
	var tries := int(entry.get("tries", 1))
	var seconds := int(entry.get("time_seconds", 0.0))
	var said := "Won in %d:%02d, %s" % [seconds / 60, seconds % 60, "at the first try" if tries <= 1 else "at try %d" % tries]
	if entry.get("half", false):
		said += ", from the second half"
	if entry.get("second_try", false):
		said += ", with a second try"
	return said + "."


static func _count(value: Variant, least: int) -> int:
	if not (value is float or value is int) or not is_finite(value):
		return least
	return clampi(int(value), least, 9999)
