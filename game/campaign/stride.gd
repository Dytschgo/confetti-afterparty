extends RefCounted
## Shared on-foot movement. Fatigue belongs to the run. Input and motion
## belong only to the current frame and must never resume from disk.
const Trial = preload("res://game/campaign/upgrade_trials.gd")
const MAX_LEVEL := 4
var collection := false
var retained_walk := 0
var retained_sprint := 0
# First half of the next tier, Collection only.
var walk_half := false
var sprint_half := false
const MAX_STEP := 0.1
const RECOVERY_DELAY := 0.5
const REFILL_SECONDS := 3.0
const REARM := 0.5
const EPS := 1e-8

var walk_level := 0:
	set(value):
		walk_level = clampi(value, 0, Trial.COSTS.walk.size() if collection else MAX_LEVEL)
var sprint_level := 0:
	set(value):
		sprint_level = clampi(value, 0, Trial.COSTS.sprint.size() if collection else MAX_LEVEL)
		if sprint_level == 0:
			reset()
var stamina := 1.0
var active := false
var exhausted := false
var visible: bool:
	get:
		return sprint_level > 0 and (active or stamina < 1.0)
var _delay := 0.0

static func walk_speed(level: int, speed_percent := 100) -> float:
	return (3.7 + 0.3 * clampi(level, 0, MAX_LEVEL)) * speed_percent / 100.0

static func sprint_speed(walk: int, sprint: int, speed_percent := 100) -> float:
	var extra := 0.0 if sprint <= 0 else 1.4 + 0.3 * mini(sprint, MAX_LEVEL)
	return (walk_speed(walk) + extra) * speed_percent / 100.0

static func sprint_duration(level: int) -> float:
	return 0.0 if level <= 0 else 2.0 + mini(level, MAX_LEVEL)

func walking(speed_percent := 100) -> float:
	if collection:
		return maxf(walk_speed(retained_walk),Trial.at(Trial.WALK_MPS,walk_level,walk_half)) * speed_percent / 100.0
	return walk_speed(walk_level,speed_percent)

func sprinting(speed_percent := 100) -> float:
	if collection:
		var bonus := maxf(sprint_speed(0,retained_sprint)-walk_speed(0),Trial.at(Trial.SPRINT_MPS,sprint_level,sprint_half))
		return (walking() + bonus) * speed_percent / 100.0
	return sprint_speed(walk_level,sprint_level,speed_percent)

func tank() -> float:
	return Trial.at(Trial.SPRINT_SECONDS,sprint_level,sprint_half) if collection else sprint_duration(sprint_level)

func reset() -> void:
	stamina = 1.0
	_delay = 0.0
	active = false
	exhausted = false

func snapshot() -> Dictionary:
	return {"stamina":stamina,"delay":_delay,"exhausted":exhausted}

static func _in_range(n: Variant, high: float) -> bool:
	return (n is float or n is int) and n >= 0 and n <= high

## Configure the purchased tier first. Reject impossible tank and lock
## combinations before changing any live state.
func restore(data: Variant) -> bool:
	if not data is Dictionary or not _in_range(data.get("stamina"),1.0) \
			or not _in_range(data.get("delay"),RECOVERY_DELAY) or not data.get("exhausted") is bool:
		return false
	if data.stamina == 0 and not data.exhausted:
		return false
	if data.exhausted and (data.stamina >= REARM or (data.stamina > 0 and data.delay > 0)):
		return false
	if (sprint_level == 0 and data.stamina != 1) or (data.stamina == 1 and data.delay > 0):
		return false
	stamina = float(data.stamina)
	_delay = float(data.delay)
	exhausted = data.exhausted
	active = false
	return true

func _recover(seconds: float) -> void:
	var rest := minf(seconds, _delay)
	_delay -= rest
	stamina += (seconds - rest) / REFILL_SECONDS
	if stamina >= 1.0 - EPS:
		stamina = 1.0
	if stamina >= REARM - EPS:
		exhausted = false

## Return average speed in m/s. Multiply by the original delta once, using a
## normalized direction. Skip paused/menu frames or pass zero delta. The caller
## handles vehicle and vacuum assistance separately from on-foot sprint input.
func step(delta: float, moving: bool, sprint_pressed: bool, speed_percent := 100) -> float:
	active = false
	if not is_finite(delta) or delta <= 0.0:
		return 0.0
	var elapsed := minf(delta, MAX_STEP)
	var base := walking(speed_percent)
	if not moving or not sprint_pressed or sprint_level == 0:
		_recover(elapsed)
		return base * elapsed / delta if moving else 0.0

	# Split a mixed frame at the exact rearm or depletion instant. MAX_STEP
	# is shorter than recovery delay, so a frame never needs a second burst.
	var available := elapsed
	if exhausted:
		var waiting := minf(elapsed, _delay + maxf(0, REARM - stamina) * REFILL_SECONDS)
		_recover(waiting)
		available -= waiting
	var duration := tank()
	var burst := minf(available, stamina * duration)
	if burst > EPS:
		stamina -= burst / duration
		_delay = RECOVERY_DELAY
		if stamina <= EPS:
			stamina = 0.0
			exhausted = true
			_recover(available - burst)
		else:
			active = true
	var boosted := sprinting(speed_percent)
	return (burst * boosted + (elapsed - burst) * base) / delta
