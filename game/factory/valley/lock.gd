extends RefCounted
## The lock on a workshop's core. Each mill has its own, worked with one key,
## and each asks for something else:
##   ROLL  the ribbon press: tap as the needle crosses the gold. Teaches the dial.
##   HOUR  the clocktower: hold to wind the hand, let go on the marked hour.
##   FLOW  the waterwheel: hold and ease off, to keep the wheel in the gold.
##   PACK  the packaging works: tap when the arm points to the parcel wanted next.
## Three good moves arm it. `wide` is the assisted timing.
enum { FLOW, HOUR, ROLL, PACK } # In the order of the mills.
const HOURS: Array[int] = [4, 9, 12]
const WIND := 4.0 # Hours a second.
## A pin of the waterwheel needs this long in the gold.
const HOLD := 1.0
const WANTED: Array[int] = [1, 2, 0]
const ROUTE: Array[int] = [0, 2, 1, 0, 2, 1, 0, 1, 2, 1, 0, 2]
const TOO_FAR := 2.5
const SWEEP := 0.375 # The flow gauge spans three quarters of the face.
var kind := ROLL
var wide := false
var hits := 0
## Where the needle stands: a turn from the top, clockwise.
var needle := 0.5
## Set by a wrong move, until the next one.
var missed := false
var _turn := 0.0
var _last := -1
var _speed := 0.0
var _flow := 0.0
var _inside := 0.0
var _hand := 0.0
var _base := 0.0
var _winding := false
var _stop := 0
var _rest := 0.0


func _init(mill := ROLL, assisted := false) -> void:
	kind = mill
	wide = assisted
	_place()


static func band(mill: int, assisted: bool) -> Vector2:
	match mill:
		FLOW:
			return Vector2(0.50, 0.86) if assisted else Vector2(0.56, 0.80)
		HOUR:
			return Vector2(-0.85, 0.85) if assisted else Vector2(-0.5, 0.5)
	return Vector2(-0.23, 0.23) if assisted else Vector2(-0.16, 0.16)


## The gold part of the face now, as turns from the top.
func gold() -> Vector2:
	var b := band(kind, wide)
	match kind:
		FLOW:
			return (b * 2.0 - Vector2.ONE) * SWEEP
		HOUR:
			return (b + Vector2.ONE * wanted()) / 12.0
		PACK:
			return Vector2(wanted() - 1, wanted() - 1) * 0.25 + Vector2(-0.07, 0.07)
	return b


## The hour, or the parcel, that comes next.
func wanted() -> int:
	return (HOURS if kind == HOUR else WANTED)[mini(hits, 2)]


func prompt() -> String:
	match kind:
		FLOW:
			return "E  Hold and ease off: stay in the gold"
		HOUR:
			return "E  Hold to wind, let go at %d" % wanted()
		PACK:
			return "E  Tap when the arm points to %s" % numeral(wanted())
	return "E  Tap on gold"


static func numeral(stop: int) -> String:
	return ["I", "II", "III"][stop]


## What the middle of the dial says, so that no lock is read by colour alone.
func word() -> String:
	if missed:
		return "MISS"
	if kind != FLOW:
		return "%d / 3" % hits
	var b := band(FLOW, wide)
	return "LOW" if _flow < b.x else ("HIGH" if _flow > b.y else "GOOD")


## How far the next pin of the waterwheel is, 0 to 1.
func filling() -> float:
	return clampf(_inside / HOLD, 0.0, 1.0)


## How hard the mill works while its lock is turned: 1 is as always.
func effort() -> float:
	match kind:
		FLOW:
			return 0.3 + 2.4 * _flow
		HOUR:
			return 2.2 if _winding else 0.5
	return 1.0


func in_gold() -> bool:
	match kind:
		FLOW:
			var b := band(FLOW, wide)
			return _flow >= b.x and _flow <= b.y
		HOUR:
			return absf(_hand - wanted()) <= band(HOUR, wide).y
		PACK:
			return _stop == wanted()
	return absf(fposmod(_turn, 1.0) - 0.5) <= band(ROLL, wide).y


## True when this press sank a pin.
func press() -> bool:
	missed = false
	match kind:
		ROLL:
			if floori(_turn) == _last:
				return false
			if in_gold():
				_last = floori(_turn)
				return _pin()
			missed = true
		PACK:
			if _stop == _last:
				return false
			_last = _stop
			if in_gold():
				return _pin()
			missed = true
		HOUR:
			_winding = true
	return false


func release() -> bool:
	missed = false
	if kind != HOUR or not _winding:
		return false
	_winding = false
	if in_gold():
		_base = wanted()
		return _pin()
	missed = true
	return false


## The player walked off or paused: nothing is lost and nothing is missed.
func let_go() -> void:
	_winding = false


## Returns "tick" for a notch, "pin" when the waterwheel has sunk one.
func tick(dt: float, held: bool) -> String:
	var said := ""
	match kind:
		ROLL:
			var before := _turn
			_turn += dt / 1.26
			if floori(before + 0.5) != floori(_turn + 0.5):
				said = "tick"
		FLOW:
			_speed = move_toward(_speed, 0.62 if held else -0.46, dt * 2.6)
			_flow = clampf(_flow + _speed * dt, 0.0, 1.0)
			if _flow in [0.0, 1.0]:
				_speed = 0.0
			if in_gold():
				var before := _inside
				_inside += dt
				if floori(before * 3.0) != floori(_inside * 3.0):
					said = "tick"
				if _inside >= HOLD:
					_inside = 0.0
					_pin()
					said = "pin"
			else:
				_inside = maxf(0.0, _inside - dt * 0.7)
		HOUR:
			var before := _hand
			if _winding:
				_hand += WIND * dt
				if _hand > wanted() + TOO_FAR:
					_winding = false
					missed = true
			else:
				_hand = move_toward(_hand, _base, dt * 14.0)
			if floori(before) != floori(_hand):
				said = "tick"
		PACK:
			_rest -= dt
			if _rest <= 0.0:
				_turn = fposmod(_turn + 1.0, ROUTE.size())
				_stop = ROUTE[int(_turn)]
				_rest = 1.25 if wide else 0.85
				_last = -1
				said = "tick"
	_place()
	return said


func _pin() -> bool:
	hits += 1
	return true


func _place() -> void:
	match kind:
		FLOW:
			needle = (_flow * 2.0 - 1.0) * SWEEP
		HOUR:
			needle = _hand / 12.0
		PACK:
			needle = lerpf(needle, (_stop - 1) * 0.25, 0.35)
		_:
			needle = _turn - 0.5


## Whether a mark on the brass face, measured from the top, is a gold one.
static func gold_mark(mill: int, turn: float, assisted: bool) -> bool:
	var near := fposmod(turn + 0.5, 1.0) - 0.5
	match mill:
		FLOW:
			var b := (band(FLOW, assisted) * 2.0 - Vector2.ONE) * SWEEP
			return near >= b.x - 0.001 and near <= b.y + 0.001
		HOUR:
			for hour in HOURS:
				if absf(fposmod(near - hour / 12.0 + 0.5, 1.0) - 0.5) < 0.026:
					return true
			return false
		PACK:
			return minf(absf(near), absf(absf(near) - 0.25)) < 0.06
	return absf(near) <= band(ROLL, assisted).y
