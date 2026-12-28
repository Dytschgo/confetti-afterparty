class_name BoostManager
extends RefCounted
## Timed, stackable boosts owned by Journey (journey.boosts), so they survive
## every room and scene change and are cleared only by a fresh run.
##
## Producers call grant(). The journey calls tick() once per play frame and
## apply_to_kit() so stride speed and pull power follow the active boosts.
## Views read active_list(); in-world effects read boost_intensity() and
## primary_vfx_tag(). Nothing here is saved unless a host opts into
## snapshot()/restore().

signal changed
signal boost_started(id: StringName)
signal boost_ended(id: StringName)

const Registry = preload("res://game/campaign/boost_registry.gd")
# Stacked boosts add up, then stop at a ceiling that keeps the walk readable
# and the per-pull budget inside what one field pass can pay out.
const SPEED_CAP := 150
const POWER_CAP := 150
const REACH_CAP := 1.6
# In-world effects ease in after a grant and out before the timer ends.
const FADE_IN := 0.35
const FADE_OUT := 1.5

# id -> live entry: the merged spec plus remaining, duration and order.
var _active := {}
var _order := 0
# True while the kit carries boost multipliers that must be removed later.
var _applied := false


## Starts a boost, or refreshes it if already running. A refresh never
## shortens the timer or weakens the boost. duration <= 0 uses the spec.
## overrides may set any spec field: speed_pct, power_pct, reach_m, label…
func grant(id: StringName, duration := -1.0, overrides := {}) -> void:
	if id == &"":
		return
	var spec := Registry.spec(id)
	spec.merge(overrides, true)
	var seconds := float(duration) if duration > 0.0 else float(spec.get("duration", 30.0))
	if not is_finite(seconds) or seconds <= 0.0:
		return
	var fresh := not _active.has(id)
	var entry: Dictionary = spec
	entry.speed_pct = maxi(0, int(spec.speed_pct))
	entry.power_pct = maxi(0, int(spec.power_pct))
	entry.reach_m = maxf(0.0, float(spec.reach_m))
	if fresh:
		_order += 1
		entry.order = _order
		entry.remaining = seconds
		entry.duration = seconds
	else:
		var old: Dictionary = _active[id]
		entry.order = old.order
		entry.speed_pct = maxi(entry.speed_pct, int(old.speed_pct))
		entry.power_pct = maxi(entry.power_pct, int(old.power_pct))
		entry.reach_m = maxf(entry.reach_m, float(old.reach_m))
		entry.remaining = maxf(float(old.remaining), seconds)
		entry.duration = maxf(seconds, float(entry.remaining))
	_active[id] = entry
	if fresh:
		boost_started.emit(id)
	changed.emit()


## Another name on the badge, for a boost that also counts something down.
func relabel(id: StringName, text: String) -> void:
	if _active.has(id):
		_active[id].label = text


## Ends one boost early. Returns false if it was not running.
func end(id: StringName) -> bool:
	if not _active.has(id):
		return false
	_active.erase(id)
	boost_ended.emit(id)
	changed.emit()
	return true


func has(id: StringName) -> bool:
	return _active.has(id)


func remaining(id: StringName) -> float:
	return float(_active[id].remaining) if _active.has(id) else 0.0


## Counts timers down. Hosts pass active_play = false for menus, pauses,
## service rooms and minigames, so a boost is only spent on the floor.
func tick(delta: float, active_play := true) -> void:
	if not active_play or _active.is_empty() or not is_finite(delta) or delta <= 0.0:
		return
	var ended: Array[StringName] = []
	for id: StringName in _active:
		var entry: Dictionary = _active[id]
		entry.remaining = maxf(0.0, float(entry.remaining) - delta)
		# At 60 Hz, 30 seconds can leave 4e-13 seconds after the last tick.
		if entry.remaining <= 1.0e-9:
			ended.append(id)
	for id in ended:
		_active.erase(id)
		boost_ended.emit(id)
	if not ended.is_empty():
		changed.emit()


## Oldest first, so HUD badges keep their places while timers run.
func active_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: StringName in _active:
		var e: Dictionary = _active[id]
		var duration := maxf(0.001, float(e.duration))
		out.append({
			"id": id,
			"label": str(e.label),
			"short": str(e.short),
			"icon": str(e.icon),
			"color": e.color if e.color is Color else Color(str(e.color)),
			"remaining": float(e.remaining),
			"duration": float(e.duration),
			"ratio": clampf(float(e.remaining) / duration, 0.0, 1.0),
			"speed_pct": int(e.speed_pct),
			"power_pct": int(e.power_pct),
			"reach_m": float(e.reach_m),
			"vfx_tag": StringName(e.vfx_tag),
			"order": int(e.order),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	return out


func is_boosted() -> bool:
	return not _active.is_empty()


func total_speed_pct() -> int:
	var sum := 0
	for e: Dictionary in _active.values():
		sum += int(e.speed_pct)
	return mini(SPEED_CAP, sum)


func total_power_pct() -> int:
	var sum := 0
	for e: Dictionary in _active.values():
		sum += int(e.power_pct)
	return mini(POWER_CAP, sum)


func total_reach_m() -> float:
	var sum := 0.0
	for e: Dictionary in _active.values():
		sum += float(e.reach_m)
	return minf(REACH_CAP, sum)


## Extra brush reach in metres for the primary sweep.
func reach_bonus() -> float:
	return total_reach_m()


## The tag of the strongest running boost, or &"" when nothing runs.
func primary_vfx_tag() -> StringName:
	var best := &""
	var score := -1.0
	for e: Dictionary in _active.values():
		var s := _strength(e)
		if s > score:
			score = s
			best = StringName(e.vfx_tag)
	return best


## 0..1 for speed lines, FOV kick and similar in-world effects. It eases in
## right after a grant and out over the last FADE_OUT seconds.
func boost_intensity() -> float:
	var best := 0.0
	for e: Dictionary in _active.values():
		var age := float(e.duration) - float(e.remaining)
		var envelope := minf(1.0, age / FADE_IN) * minf(1.0, float(e.remaining) / FADE_OUT)
		best = maxf(best, _strength(e) * envelope)
	return clampf(best, 0.0, 1.0)


static func _strength(e: Dictionary) -> float:
	return clampf((int(e.speed_pct) + int(e.power_pct)) / 120.0 + float(e.reach_m) * 0.5, 0.25, 1.0)


## Writes the boosted percentages onto the kit on top of the permanent
## milestone perks. With nothing running it restores the perks once and then
## leaves the kit alone, so other writers are never clobbered every frame.
func apply_to_kit(kit, milestone) -> void:
	if kit == null or milestone == null:
		return
	var boosted := is_boosted()
	if not boosted and not _applied:
		return
	kit._power = roundi(milestone.power_percent() * (1.0 + total_power_pct() / 100.0))
	kit._speed = roundi(milestone.speed_percent() * (1.0 + total_speed_pct() / 100.0))
	_applied = boosted


## Ends every boost. Journey calls this for a clean slate or a fresh run,
## never for ordinary room travel.
func clear() -> void:
	if _active.is_empty():
		return
	var ids: Array = _active.keys()
	_active.clear()
	for id: StringName in ids:
		boost_ended.emit(id)
	changed.emit()


func snapshot() -> Array:
	var out := []
	for e in active_list():
		out.append({"id": str(e.id), "remaining": e.remaining, "duration": e.duration,
			"speed_pct": e.speed_pct, "power_pct": e.power_pct, "reach_m": e.reach_m})
	return out


## Accepts only well-formed entries; anything else is skipped silently.
func restore(data: Array) -> void:
	clear()
	for item in data:
		if not item is Dictionary or not item.get("id") is String:
			continue
		var left = item.get("remaining")
		var total = item.get("duration", left)
		if not (left is float or left is int) or not (total is float or total is int):
			continue
		if not is_finite(left) or left <= 0.0 or not is_finite(total) or total < left or total > 3600.0:
			continue
		var overrides := {}
		for key in ["speed_pct", "power_pct"]:
			var n = item.get(key)
			if (n is int or n is float) and is_finite(n) and n >= 0 and n <= 1000:
				overrides[key] = int(n)
		var reach = item.get("reach_m")
		if (reach is int or reach is float) and is_finite(reach) and reach >= 0.0 and reach <= 10.0:
			overrides.reach_m = float(reach)
		var id := StringName(item.id)
		grant(id, float(total), overrides)
		if _active.has(id):
			_active[id].remaining = float(left)
