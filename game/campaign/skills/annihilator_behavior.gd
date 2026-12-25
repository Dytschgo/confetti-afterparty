class_name AnnihilatorBehavior
extends RefCounted

const AIM_REACH_BASE := 14.0


static func aim_tour(field, eye: Vector3, direction: Vector3, radius: float) -> Vector3:
	if not eye.is_finite() or not direction.is_finite() or not is_finite(radius) or radius <= 0.0:
		return Vector3.INF
	return field.aim(eye, direction, maxf(AIM_REACH_BASE, radius + 6.0))


static func _reason(left: int, power: int, space: int, radius: float) -> String:
	if left <= 0:
		return "Room clear"
	if space <= 0:
		return "Bag full"
	if power <= 0 or radius <= 0.0 or not is_finite(radius):
		return "Aim at paper"
	return ""


static func execute_tour(field, eye: Vector3, direction: Vector3, power_budget: int,
		bag_space: int, radius: float, core := false) -> Dictionary:
	field.taken.clear()
	field.dirty_prefix = 0
	var reason := _reason(field.live_count, power_budget, bag_space, radius)
	var hit := Vector3.INF
	var taken := 0
	if reason.is_empty():
		hit = aim_tour(field, eye, direction, radius)
		if hit.is_finite():
			var reach := maxf(AIM_REACH_BASE, radius + 6.0)
			taken = field.pull(eye, direction, mini(power_budget, bag_space), radius, reach, core, false)
			if field.last_hit.is_finite():
				hit = field.last_hit
		if taken == 0:
			reason = "Aim at paper"
	return {"ok": taken > 0, "taken": taken, "hit": hit, "radius": radius, "reason": reason}


## Returned IDs have already been removed. With a ledger they are also deposited.
## Pass the active ledger and eye in the hotel to enforce its loose-paper rules.
static func execute_hotel(paper_field, aim_point: Vector3, power_budget: int,
		bag_space: int, radius: float, ledger = null, eye := Vector3.INF) -> Dictionary:
	var ids := PackedInt32Array()
	var reason := _reason(paper_field.left, power_budget, bag_space, radius)
	if reason.is_empty() and aim_point.is_finite():
		var limit := mini(power_budget, bag_space)
		var locked := false
		var excluded := Callable()
		if ledger != null:
			if ledger.fields[ledger.room] != paper_field or ledger.unload_elapsed >= 0.0:
				limit = 0
			locked = ledger.room == 1 and not ledger.fan
			excluded = ledger.loose_exclusion()
		if limit > 0:
			var point := Vector2(aim_point.x, aim_point.z)
			var candidates: PackedInt32Array = paper_field.exposed(point, radius, limit,
					locked, false, excluded, eye)
			if ledger != null:
				ids = ledger._commit_pickup(candidates)
			else:
				ids = paper_field.remove(candidates, limit)
	if ids.is_empty() and reason.is_empty():
		reason = "Aim at paper"
	return {"ok": not ids.is_empty(), "taken": ids.size(), "ids": ids,
			"hit": aim_point, "radius": radius, "reason": reason}
