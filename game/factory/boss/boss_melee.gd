extends RefCounted
## Nick's close combat, in the manner of a Souls game. Every swing is a
## commitment: a wind-up he cannot leave, a short cut that can connect, and a
## recovery that only a roll or the next swing may end early. The arena owns
## damage, stamina and movement; this file owns the timing.

const SLASH := &"slash"
const BACKSLASH := &"backslash"
const OVERHEAD := &"overhead"
const HEAVY := &"heavy"
const THRUST := &"thrust"
const RISING := &"rising"
const PLUNGE := &"plunge"

## Seconds: windup, cut, recover. `chain` and `roll` are seconds into the
## recovery at which the next swing or a roll may take over. `step` is how far
## the swing carries Nick.
const MOVES := {
	&"slash": {"windup": 0.28, "cut": 0.16, "recover": 0.40, "chain": 0.08, "roll": 0.16, "step": 1.5,
		"damage": 39.0, "poise": 10.0, "stamina": 18.0, "next": BACKSLASH},
	&"backslash": {"windup": 0.24, "cut": 0.16, "recover": 0.42, "chain": 0.10, "roll": 0.18, "step": 1.3,
		"damage": 39.0, "poise": 10.0, "stamina": 18.0, "next": OVERHEAD},
	&"overhead": {"windup": 0.40, "cut": 0.16, "recover": 0.58, "chain": 0.24, "roll": 0.22, "step": 1.8,
		"damage": 60.0, "poise": 18.0, "stamina": 24.0, "next": SLASH},
	&"heavy": {"windup": 0.62, "cut": 0.20, "recover": 0.70, "chain": 0.34, "roll": 0.38, "step": 2.2,
		"damage": 80.0, "poise": 28.0, "stamina": 28.0, "next": SLASH},
	&"thrust": {"windup": 0.26, "cut": 0.17, "recover": 0.52, "chain": 0.18, "roll": 0.26, "step": 3.6,
		"damage": 52.0, "poise": 14.0, "stamina": 20.0, "next": BACKSLASH},
	&"rising": {"windup": 0.18, "cut": 0.16, "recover": 0.40, "chain": 0.12, "roll": 0.18, "step": 1.6,
		"damage": 35.0, "poise": 8.0, "stamina": 14.0, "next": BACKSLASH},
	&"plunge": {"windup": 0.20, "cut": 0.18, "recover": 0.62, "chain": 0.30, "roll": 0.36, "step": 0.0,
		"damage": 72.0, "poise": 26.0, "stamina": 20.0, "next": SLASH},
}
## Holding the button through a first swing's wind-up turns it into the heavy,
## which then gathers for up to this long and hits up to this much harder.
const CHARGE_TIME := 0.62
const CHARGE_DAMAGE := 1.65
const CHARGE_POISE := 1.55

var move: StringName = &""
var time := 0.0
var struck := false
## 0..1, how far a held heavy has gathered.
var charge := 0.0
var _from_light := false
## The press that began this swing is still down. Once it is let go it never
## counts again: another press is the next swing, not this one held.
var _gripped := false
## A swing that became a heavy already has the blade drawn back.
var _drawn := false


func busy() -> bool:
	return move != &""


func start(kind: StringName) -> void:
	move = kind
	time = 0.0
	struck = false
	charge = 0.0
	_drawn = false
	_gripped = true
	_from_light = kind == SLASH or kind == RISING


func cancel() -> void:
	move = &""
	time = 0.0
	charge = 0.0
	struck = false


func let_go() -> void:
	_gripped = false


func spec() -> Dictionary:
	return MOVES[move]


func cutting() -> bool:
	return busy() and time >= float(spec().windup) and time < float(spec().windup) + float(spec().cut)


## Seconds into the recovery, negative before it.
func recovered() -> float:
	return time - float(spec().windup) - float(spec().cut)


func can_chain() -> bool:
	return busy() and recovered() >= float(spec().chain)


func can_roll() -> bool:
	return not busy() or recovered() >= float(spec().roll)


func damage() -> float:
	return float(spec().damage) * lerpf(1.0, CHARGE_DAMAGE, charge)


func poise() -> float:
	return minf(12.0,float(spec().poise)*0.60) * lerpf(1.0, CHARGE_POISE, charge)


## Wind-up, cut and settle, each 0..1, for the body to follow.
func progress() -> Vector3:
	if not busy():
		return Vector3.ZERO
	var s := spec()
	return Vector3(1.0 if _drawn else clampf(time / float(s.windup), 0.0, 1.0),
			clampf((time - float(s.windup)) / float(s.cut), 0.0, 1.0),
			clampf(recovered() / float(s.recover), 0.0, 1.0))


## How far a swing that became a heavy has been lifted from the light one's
## draw to its own, 0..1.
func raised() -> float:
	if not _drawn:
		return 1.0
	var from := float(MOVES[SLASH].windup)
	return clampf((time - from) / (float(spec().windup) - from), 0.0, 1.0)


## A hold that grew out of a light swing takes as long as any other.
func _charge_time() -> float:
	return CHARGE_TIME + (float(MOVES[HEAVY].windup) - float(MOVES[SLASH].windup) if _drawn else 0.0)


## Advance the swing. `held` is the attack button, `aloft` that Nick is still
## in the air. Returns the metres he moves forward and whether the cut begins.
func step(delta: float, held: bool, aloft := false) -> Dictionary:
	var out := {"advance": 0.0, "cut": false, "ended": false, "gathered": false}
	if not busy():
		return out
	_gripped = _gripped and held
	held = _gripped
	var windup := float(spec().windup)
	if time < windup and time + delta >= windup:
		if _from_light and held:
			# The press was a hold all along: keep raising the blade.
			move = HEAVY
			_drawn = true
			_from_light = false
			out.gathered = true
			windup = float(spec().windup)
		elif move == HEAVY and held and charge < 1.0:
			charge = minf(1.0, charge + delta / _charge_time())
			return out
		elif move == PLUNGE and aloft:
			# The blade stays up until the boots are nearly down.
			return out
	if move == HEAVY and _drawn and held and time < windup:
		# A press that became a hold gathers from here on, without a pause.
		charge = minf(1.0, charge + delta / _charge_time())
	var before := time
	time += delta
	var ends := windup + float(spec().cut)
	# Most of the step lands with the cut, so the blow carries his weight.
	out.advance = float(spec().step) * (_carry(time, windup, ends) - _carry(before, windup, ends))
	if before < windup and time >= windup:
		out.cut = true
	if time >= ends + float(spec().recover):
		cancel()
		out.ended = true
	return out


func _carry(at: float, windup: float, ends: float) -> float:
	return smoothstep(windup * 0.55, ends, at)
