extends RefCounted
## Presentation clock for the room report. It only reveals values that the
## recorder already holds. It never reads, advances or pauses the room's active
## time, never waits before input, and always lands on the exact final figures.

const DURATION := 1.2
## Reported by DisplayServer accessibility queries when the platform says yes.
const PLATFORM_YES := 1

var elapsed := 0.0
var duration := DURATION


func _init(instant := false) -> void:
	if instant:
		elapsed = duration


## Interface seconds from _process. Ignores non-finite or negative steps.
func step(delta: float) -> void:
	if is_finite(delta) and delta > 0.0:
		elapsed = minf(elapsed + delta, duration)


func finish() -> void:
	elapsed = duration


func done() -> bool:
	return elapsed >= duration


## Fraction of the active-time axis drawn so far. Cubic ease-out: the pen moves
## briskly and settles on the final value instead of stopping abruptly.
func head() -> float:
	if done():
		return 1.0
	var p := clampf(elapsed / duration, 0.0, 1.0)
	return 1.0 - pow(1.0 - p, 3.0)


## Cumulative fraction on the plotted line at x, by linear interpolation
## between the recorded bin ends. Series x values ascend from 0 to 1.
static func value_at(series: PackedVector2Array, x: float) -> float:
	if series.is_empty():
		return 0.0
	if x <= series[0].x:
		return series[0].y
	for i in range(1, series.size()):
		var a := series[i - 1]
		var b := series[i]
		if x <= b.x:
			return lerpf(a.y, b.y, inverse_lerp(a.x, b.x, x)) if b.x > a.x else b.y
	return series[-1].y


## The drawn prefix of the line, ending exactly at the pen.
static func clip(series: PackedVector2Array, x: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point in series:
		if point.x > x:
			break
		out.append(point)
	if out.is_empty() or out[-1].x < x:
		out.append(Vector2(x, value_at(series, x)))
	return out


static func dots_until(dots: PackedVector2Array, x: float) -> int:
	var n := 0
	for dot in dots:
		if dot.x <= x:
			n += 1
	return n


## The rate bars store (end fraction, pieces/s). Show only completed
## intervals for both rates. Weight by time since the last bar can include
## a short tail and can be longer than its neighbours.
static func rates_until(bars: Array[Vector2], x: float) -> Vector2:
	var weighted := 0.0
	var through := 0.0
	var best := 0.0
	for bar in bars:
		if bar.x > x:
			break
		weighted += (bar.x - through) * bar.y
		through = bar.x
		best = maxf(best, bar.y)
	return Vector2(weighted / through, best) if through > 0.0 else Vector2.ZERO


## Shockwave count at the pen. Exact when every cast time is kept; scaled by
## the kept samples when the recorder compacted them; never above the total.
static func shocks_until(dots: PackedVector2Array, uses: int, x: float) -> int:
	if x >= 1.0 or uses <= 0:
		return maxi(uses, 0)
	if dots.is_empty():
		return floori(uses * x)
	return mini(uses, floori(float(uses) * dots_until(dots, x) / dots.size()))


## Untimed totals (bag sales) count up with the pen and land on the total.
static func count_up(total: int, x: float) -> int:
	return total if x >= 1.0 else floori(total * clampf(x, 0.0, 1.0))


## Only the final sale amount is recorded. Reveal that amount in proportion
## to the pickups already drawn. A $1 floor with no carry always shows a
## dollar for every displayed piece. With no pickups (a carried sale only),
## the time axis still gives an untimed receipt its full count-up.
static func sales_at(paid: int, picked: int, measured: int, x: float) -> int:
	if x >= 1.0:
		return paid
	if measured <= 0:
		return count_up(paid, x)
	var shown := clampi(picked, 0, measured)
	if paid == measured:
		return shown
	return count_up(paid, float(shown) / measured)


## A saved preference, a platform request to reduce animation, or an active
## screen reader shows the finished report at once.
static func prefers_instant(settings: Dictionary) -> bool:
	if bool(settings.get("reduce_motion", false)):
		return true
	for query in [&"accessibility_should_reduce_animation", &"accessibility_screen_reader_active"]:
		if DisplayServer.has_method(query) and int(DisplayServer.call(query)) == PLATFORM_YES:
			return true
	return false
