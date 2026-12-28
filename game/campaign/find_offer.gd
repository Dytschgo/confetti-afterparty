extends RefCounted
## One quiet suggestion per payment state on a stalled floor search.
## Only time spent in control counts. The caller replaces this on travel.
const Kit = preload("res://game/campaign/supplies.gd")
const P = preload("res://ui/ui_theme.gd")
# The last pieces blown onto the dance floor can remain in one lane.
# Match the existing F prompt there. Scattered scraps retain the smaller limit.
const LAST_MARKS := 37
const STALL_SECONDS := 20.0
const SHOW_SECONDS := 8.0
const COUNTER_SECONDS := 8.0
const SELL := 1
const BUY := 2
const USE := 4
var _seen := 0
var _active := 0
var _seconds := 0.0
var _remaining := 0.0
var _last := -1

func dismiss() -> void:
	_active = 0
	_remaining = 0.0
	_seconds = 0.0

func _offer(kit: Kit) -> int:
	if kit.level("find"):
		return USE
	if kit.collection:
		return BUY
	if not kit.level("vacuum"):
		return 0
	var price := kit.price("find")
	if kit.cash >= price:
		return BUY
	return SELL if kit.cash+kit.pending() >= price else 0

func advance(delta: float, kit: Kit, left: int, available: bool, at_counter := false, lane_only := false) -> void:
	advance_near_end(delta,kit,left,available,LAST_MARKS if lane_only else 10,at_counter)

func advance_near_end(delta: float, kit: Kit, left: int, available: bool, limit: int, at_counter := false) -> void:
	if _last != left:
		_last = left
		dismiss()
		return
	if left < 1 or left > limit or not available:
		dismiss()
		return
	_seconds += delta
	var offer := _offer(kit)
	if _active != offer or _remaining <= delta:
		_active = 0
		_remaining = 0.0
	else:
		_remaining -= delta
	# At a station, explain the sale while E is useful. Away from it give
	# the player a full twenty seconds to solve the search unprompted.
	# If the sale covered Find, show the now-affordable option straight away.
	var actionable := at_counter and offer==SELL and _seconds >= COUNTER_SECONDS
	var funded := at_counter and offer==BUY and (_seen & SELL)!=0
	if offer and not (_seen & offer) and (actionable or funded or _seconds+0.00001 >= STALL_SECONDS):
		_seen |= offer
		_active = offer
		_remaining = SHOW_SECONDS

func hint(kit: Kit, left: int, at_counter := false) -> String:
	if _last != left or not _active or _active != _offer(kit):
		return ""
	if _active == USE:
		return "F  ·  Mark remaining paper"
	if kit.collection:
		return "B  ·  Unlock Find for 1 SP in the skill tree"
	if _active == SELL and at_counter:
		return "E  ·  Sell, then Find %s" % P.money(kit.price("find"))
	var prompt := "B  ·  Find %s in Skills" if _active == BUY else "Sell first  ·  Find %s"
	return prompt % P.money(kit.price("find"))

func buying(kit: Kit, left: int) -> bool:
	return _active == BUY and not hint(kit,left).is_empty()
