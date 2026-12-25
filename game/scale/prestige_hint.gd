extends RefCounted
## Read-only copy for the exit and pause plates. A rank's minimum and a
## qualifying room's actual perfect-clear total are not interchangeable.
const Tour = preload("res://game/scale/tour.gd")

static func objective(tour: Tour, number: Callable) -> String:
	if tour.rank >= 5:
		return "Permanent skills"
	if tour.can_prestige():
		return "Prestige ready   ·   Choose a skill at the exit"
	if tour.can_earn_prestige_here():
		var left := tour.prestige_target() - tour.removed
		return "Prestige here   ·   %s %s left" % [number.call(left),"scrap" if left == 1 else "scraps"]
	var later := next_room(tour)
	if later < 0:
		return "No prestige at this stop   ·   Start a new tour after a perfect clear"
	return "No prestige here   ·   Clear all %s in %s" % [number.call(Tour.TOTALS[later]),Tour.NAMES[later]]

static func next_room(tour: Tour) -> int:
	var probe := Tour.new()
	probe.rank = tour.rank
	for i in range(tour.stage + 1,Tour.LAST):
		probe.stage = i
		if probe.can_earn_prestige_here():
			return i
	return -1

# Name only things the player actually has. Travel keeps the current kit
# even when the next room unlocks a new machine at maximum prestige.
static func carry(tour: Tour, number: Callable) -> String:
	if tour.cash > 0 and tour.motor > 0:
		return "Keep $%s and Motor %d/4" % [number.call(tour.cash),tour.motor]
	if tour.cash > 0:
		return "Keep $%s" % number.call(tour.cash)
	if tour.motor > 0:
		return "Keep Motor %d/4" % tour.motor
	return "Start with $0 and Motor 0/4"

static func entry(tour: Tour, number: Callable) -> String:
	var choice := "   ·   No new skill" if tour.can_prestige() else ""
	return "Enter %s%s   ·   %s" % [Tour.NAMES[tour.stage+1],choice,carry(tour,number)]

static func reset_cost(tour: Tour, number: Callable) -> String:
	var losses := PackedStringArray()
	if tour.cash > 0:
		losses.append("$%s cash" % number.call(tour.cash))
	if tour.bin > 0:
		var sale := tour.pending_cash()
		losses.append("$%s unsold" % number.call(sale) if sale > 0 else "unsold scraps")
	if tour.motor > 0:
		losses.append("Motor %d/4" % tour.motor)
	var cost := "Lose " + " + ".join(losses) if not losses.is_empty() else "Start with $0 and Motor 0/4"
	return cost + ". Workshop skills stay."

static func travel(tour: Tour, number: Callable) -> String:
	var outcome := carry(tour,number) + "."
	if tour.rank >= 5:
		return outcome + " Permanent skills stay."
	var later := next_room(tour)
	if later < 0:
		var action := "choose a skill" if tour.can_prestige() else "clear every scrap"
		return outcome + "\nThis is the last prestige exit.\nLeave at %d/5 or %s for prestige %d/5." % [tour.rank,action,tour.rank+1]
	var cap := ceiling_after_travel(tour)
	var result := outcome + "\nNext prestige chance   ·   Clear all %s in %s." % [number.call(Tour.TOTALS[later]),Tour.NAMES[later]]
	if cap < 5:
		result += "\nBest possible prestige after leaving now   ·   %d/5 this tour" % cap
	return result

static func ceiling_after_travel(tour: Tour) -> int:
	# There is at most one rank per room. Taking the earliest eligible rank
	# cannot lower the ceiling: delaying it only spends another exit.
	var probe := Tour.new()
	probe.rank = tour.rank
	for i in range(tour.stage + 1,Tour.LAST):
		probe.stage = i
		if probe.can_earn_prestige_here():
			probe.rank += 1
	return probe.rank
