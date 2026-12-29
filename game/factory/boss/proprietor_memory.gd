extends RefCounted
## Observed movement, never input buffers. The director can only use a
## gesture once it has been visible for the recognition interval. Losing
## sight discards unread events. Long-term habits fade between exchanges.
const READ_TIME := 0.20
const ROLL_MEMORY := 7.5
const HABIT_HALF_LIFE := 18.0

var aggression := 0.0
var fire := 0.0
var last_roll := -INF
var panic := 0.0
var early := 0.0
var away := 0.0
var left := 0.0
var right := 0.0
var inward := 0.0
var gesture: StringName = &""
var until := 0.0
var _unread: Array[Dictionary] = []


func see(now: float, event: StringName) -> void:
	_unread.append({"at":now, "event":event})


func obscure() -> void:
	_unread.clear()
	gesture = &""


func update(now: float, dt: float, visible: bool) -> void:
	var fade := pow(0.5, dt / HABIT_HALF_LIFE)
	away *= fade
	left *= fade
	right *= fade
	inward *= fade
	early *= fade
	panic = move_toward(panic, 0.0, dt * 0.35)
	aggression = move_toward(aggression, 0.0, dt * 0.67)
	fire = move_toward(fire, 0.0, dt * 1.3)
	if not visible:
		obscure()
		return
	if now > until:
		gesture = &""
	while not _unread.is_empty() and now >= float(_unread[0].at) + READ_TIME:
		var seen: Dictionary = _unread.pop_front()
		var kind: StringName = seen.event
		var when: float = seen.at
		match kind:
			&"swing": aggression = minf(4.0, aggression + 1.24)
			&"shot": fire = minf(6.0, fire + 1.0)
			&"early": early = minf(4.0, early + 1.0)
			&"left", &"right", &"in", &"out":
				if when - last_roll < 1.18:
					panic = minf(3.0, panic + 1.5)
				last_roll = when
				# A change of direction also weakens the old bet.
				left = minf(4.0, left * 0.78 + float(kind == &"left"))
				right = minf(4.0, right * 0.78 + float(kind == &"right"))
				inward = minf(4.0, inward * 0.78 + float(kind == &"in"))
				away = minf(4.0, away * 0.78 + float(kind == &"out"))
			_:
				gesture = kind
				until = when + (1.25 if kind == &"drink" else 0.94)


func repeated_side(now: float) -> float:
	if now - last_roll > ROLL_MEMORY:
		return 0.0
	if maxf(left, right) < 1.45:
		return 0.0
	return clampf(right - left, -2.0, 2.0)


func classify(roll: Vector3, ahead: Vector3) -> StringName:
	var outward := ahead.dot(roll)
	if absf(outward) > 0.70:
		return &"out" if outward > 0.0 else &"in"
	# His right, looking past his mask at Nick. This is the same axis as
	# the director's measured tangential velocity.
	return &"right" if roll.dot(ahead.cross(Vector3.UP)) > 0.0 else &"left"
