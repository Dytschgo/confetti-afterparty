extends RefCounted
## One recorder per main floor. Only the active room's play loop calls advance,
## after processing that frame's pickups. No wall clock or automatic processing.

const MAX_BINS := 128
const USEC := 1_000_000
const MAX_SAFE := 9_007_199_254_740_991

var total := 0
var removed := 0
var baseline := 0
var seconds := 0.0
var _width := USEC
var _counts: Array[int] = []
var cash_paid := 0
var shock_uses := 0
var stats_partial := false
var _shocks: Array[int] = []


## A legacy floor can have known removals but no timing for them.
func setup(room_total: int, already_removed: int = 0) -> bool:
	if room_total <= 0 or room_total > MAX_SAFE or already_removed < 0 or already_removed > room_total:
		return false
	total = room_total
	baseline = already_removed
	removed = baseline
	seconds = 0.0
	_width = USEC
	_counts.clear()
	cash_paid = 0
	shock_uses = 0
	stats_partial = already_removed > 0
	_shocks.clear()
	return true


func advance(delta: float, total_removed: int) -> void:
	if removed == total or total_removed < removed or total_removed > total:
		return
	if not is_finite(delta) or delta <= 0.0 or (seconds + delta) * USEC > MAX_SAFE:
		return
	# Retain sub-microsecond fractions between frames. Use the same rounded
	# clock for bin edges and JSON so that 60 frames at 60 Hz end in bin one.
	seconds += delta
	var elapsed := _usec()
	while elapsed > MAX_BINS * _width:
		_width *= 2
		if shock_uses > MAX_BINS:
			_compact_shocks()
		for i in range(1, _counts.size(), 2):
			_counts[i >> 1] = _counts[i - 1] + _counts[i]
		if _counts.size() % 2:
			_counts[_counts.size() >> 1] = _counts.back()
		_counts.resize((_counts.size() + 1) >> 1)
	# An observation belongs at its frame end. Skipped intervals stay empty.
	while _counts.size() * _width < elapsed:
		_counts.append(0)
	_counts[-1] += total_removed - removed
	removed = total_removed


## A pickup can request a checkpoint inside the input callback, between
## simulation ticks. Attribute it to the open bin without inventing time.
func commit(total_removed: int) -> void:
	if total_removed <= removed or total_removed > total:
		return
	if _counts.is_empty():
		baseline = total_removed
	else:
		_counts[-1] += total_removed - removed
	removed = total_removed


func _usec() -> int:
	return maxi(1, roundi(seconds * USEC)) if seconds > 0.0 else 0


## Only the selling room receives the actual payout. An imported wallet,
## a gift, a room bonus or an unsold bag never supplies this amount.
func record_sale(paid: int) -> bool:
	if total <= 0 or paid <= 0 or paid > MAX_SAFE - cash_paid:
		return false
	cash_paid += paid
	return true


## Call on a productive discharge before its checkpoint, including a side job.
## Use the room clock at that instant, even between ticks or after floor clear.
## Keep every time until capacity, then the last real time per graph interval.
func record_shock(taken: int) -> bool:
	if total <= 0 or taken <= 0 or shock_uses >= MAX_SAFE:
		return false
	shock_uses += 1
	var now := _usec()
	if shock_uses == MAX_BINS + 1:
		_compact_shocks()
	if shock_uses > MAX_BINS and _slot(_shocks.back(),_width) == _slot(now,_width):
		_shocks[-1] = now
	else:
		_shocks.append(now)
	return true


## Ascending active microseconds, not wall time or estimated bin centres.
func shock_times() -> Array[int]:
	return _shocks.duplicate()


func mark_stats_partial() -> void:
	stats_partial = true


static func _slot(stamp: int, width: int) -> int:
	return maxi(0,stamp - 1) / width


func _compact_shocks() -> void:
	var out := 0
	for stamp in _shocks:
		if out == 0 or _slot(_shocks[out-1],_width) != _slot(stamp,_width):
			out += 1
		_shocks[out-1] = stamp
	_shocks.resize(out)


func average() -> float:
	return (removed - baseline) / seconds if seconds > 0.0 else 0.0


## Each bar spans its actual duration. Join a short tail to the preceding
## interval so a final pickup just past a boundary can't create a huge spike.
func _bars() -> Array[Vector2]:
	var bars: Array[Vector2] = []
	var elapsed := _usec()
	for i in _counts.size():
		var start := i * _width
		var count := _counts[i]
		var end := mini(start + _width, elapsed)
		if end < elapsed and elapsed - end < _width:
			count += _counts[i + 1]
			end = elapsed
		bars.append(Vector2(float(end) / elapsed, float(count) * USEC / (end - start)))
		if end == elapsed:
			break
	return bars


func peak() -> float:
	var best := 0.0
	for bar in _bars():
		best = maxf(best, bar.y)
	return best


func snapshot() -> Dictionary:
	return {"version": 1, "total": total, "removed": removed, "baseline": baseline,
		"usec": _usec(), "counts": _counts.duplicate(),
		"stats": {"paid": cash_paid, "uses": shock_uses, "partial": stats_partial, "times": shock_times()}}


static func _whole(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= MAX_SAFE and floorf(value) == value


static func _width_for(elapsed: int) -> int:
	var width := USEC
	while elapsed > MAX_BINS * width:
		width *= 2
	return width


static func _valid_stats(stats: Variant, elapsed: int, width: int) -> bool:
	if not stats is Dictionary or stats.size()!=4 or not stats.get("partial") is bool:
		return false
	if not _whole(stats.get("paid")) or not _whole(stats.get("uses")) or not stats.get("times") is Array:
		return false
	var samples: int = stats.times.size()
	var compact: bool = stats.uses > MAX_BINS
	if samples > MAX_BINS or (samples == 0 if compact else samples != stats.uses):
		return false
	var last := -1
	for stamp: Variant in stats.times:
		if not _whole(stamp) or stamp > elapsed or stamp < last:
			return false
		if compact and last >= 0 and _slot(last,width) == _slot(int(stamp),width):
			return false
		last = int(stamp)
	return true


static func valid(saved: Variant, expected_total: int = -1, expected_removed: int = -1) -> bool:
	if not saved is Dictionary or saved.size() != 6 + int(saved.has("stats")):
		return false
	for key in ["version", "total", "removed", "baseline", "usec"]:
		if not _whole(saved.get(key)):
			return false
	if saved.version != 1 or saved.total == 0 or saved.baseline > saved.removed or saved.removed > saved.total:
		return false
	if expected_total != -1 and saved.total != expected_total:
		return false
	if expected_removed != -1 and saved.removed != expected_removed:
		return false
	if not saved.get("counts") is Array or saved.counts.size() > MAX_BINS:
		return false
	var width := _width_for(int(saved.usec))
	if saved.has("stats") and not _valid_stats(saved.stats,int(saved.usec),width):
		return false
	var end: int = saved.counts.size() * width
	if saved.usec > end or saved.usec <= end - width:
		return false
	var remaining := int(saved.removed) - int(saved.baseline)
	for count: Variant in saved.counts:
		if not _whole(count) or count > remaining:
			return false
		remaining -= int(count)
	if saved.total == saved.removed and saved.usec > 0 and saved.counts.back() == 0:
		return false
	return remaining == 0


func restore(saved: Variant) -> bool:
	if not valid(saved):
		return false
	setup(int(saved.total), int(saved.baseline))
	removed = int(saved.removed)
	seconds = float(saved.usec) / USEC
	_width = _width_for(int(saved.usec))
	for count: Variant in saved.counts:
		_counts.append(int(count))
	# Original six-field pace snapshots never tracked sales or Q events.
	if saved.has("stats"):
		cash_paid = int(saved.stats.paid)
		shock_uses = int(saved.stats.uses)
		stats_partial = saved.stats.partial
		for stamp: Variant in saved.stats.times:
			_shocks.append(int(stamp))
	else:
		mark_stats_partial()
	return true


## A static reading for a door panel. The parent supplies the metal surface
## and theme. No input handling, polling, or live reference to the recorder.
class Graph extends Control:
	const P = preload("res://ui/ui_theme.gd")
	var _data: Array[Vector2] = []
	var _average := 0.0
	var _peak := 0.0
	var _seconds := 0.0
	var _partial := false

	func _init() -> void:
		custom_minimum_size = Vector2(360, 150)
		mouse_filter = MOUSE_FILTER_IGNORE

	func setup(pace) -> void:
		_data = pace._bars()
		_average = pace.average()
		_peak = 0.0
		for bar in _data:
			_peak = maxf(_peak, bar.y)
		_seconds = pace.seconds
		_partial = pace.baseline > 0
		queue_redraw()

	func _rate(value: float) -> String:
		if value >= 1000000:
			return "%.1fM" % (value / 1000000)
		if value >= 1000:
			return "%.1fk" % (value / 1000)
		if value > 0 and value < 1.0:
			return "<0.001" if value < 0.001 else String.num(value, 3)
		return "%.1f" % value

	func _time() -> String:
		if _seconds < 60:
			return "<0.1 s" if _seconds < 0.1 else "%.1f s" % _seconds
		if _seconds < 3600:
			return "%dm %02ds" % [floori(_seconds / 60), int(_seconds) % 60]
		return "%dh %02dm" % [floori(_seconds / 3600), floori(_seconds / 60) % 60]

	func _draw() -> void:
		var font := get_theme_font("font", "HudNumber")
		if _data.is_empty():
			var message := "No pace recorded for this save" if _partial else "No active play yet"
			draw_string(font, Vector2(0, size.y / 2 + 5), message, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, P.STEEL_LIGHT)
			return
		var summary := "Avg  " + _rate(_average)
		if _data.size() > 1 and _peak > 0:
			summary += "     Peak  " + _rate(_peak)
		draw_string(font, Vector2(0, 16), "Pieces/s", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, P.IVORY)
		draw_string(font, Vector2(0, 16), summary, HORIZONTAL_ALIGNMENT_RIGHT, size.x, 15, P.TEAL_LIGHT)
		var ceiling := _peak if _peak > 0 else 1.0
		var left := 56.0
		var bottom := size.y - 28
		var height := bottom - 36
		for t in [0.0, 0.5, 1.0]:
			var y: float = bottom - height * t
			draw_line(Vector2(left, y), Vector2(size.x, y), Color(P.STEEL, 0.45))
			var label := _rate(ceiling * t) if t > 0 else "0"
			draw_string(font, Vector2(0, y + 5), label, HORIZONTAL_ALIGNMENT_RIGHT, left - 7, 13, P.STEEL_LIGHT)
		var start := left
		for bar in _data:
			var end := left + (size.x - left) * bar.x
			var h := height * bar.y / ceiling
			if h > 0:
				draw_rect(Rect2(start, bottom - h, end - start - 1, h), P.TEAL_LIGHT)
			start = end
		var axis := "Active time (partial)" if _partial else "Active time"
		draw_string(font, Vector2(left, bottom + 21), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.STEEL_LIGHT)
		draw_string(font, Vector2(left, bottom + 21), axis, HORIZONTAL_ALIGNMENT_CENTER, size.x - left, 13, P.IVORY)
		draw_string(font, Vector2(left, bottom + 21), _time(), HORIZONTAL_ALIGNMENT_RIGHT, size.x - left, 13, P.STEEL_LIGHT)
