extends RefCounted
## A steady hand for the four workshop locks: whether the key should be down now.
## Not a test. Used by the tests and tools that play the Works.
const Lock = preload("res://game/factory/valley/lock.gd")
var down := false
var _saw := 0.0


func wants(lock: Lock, dt: float) -> bool:
	var gold := lock.in_gold()
	_saw = _saw + dt if gold else 0.0
	match lock.kind:
		Lock.ROLL, Lock.PACK:
			down = _saw > (0.12 if lock.kind == Lock.ROLL else 0.32) and not down
		Lock.HOUR:
			down = not gold or _saw < 0.08
		Lock.FLOW:
			down = lock._flow < (0.72 if down else 0.64)
	return down
