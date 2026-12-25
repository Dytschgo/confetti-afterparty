extends Node3D
## Campaign skills over the paper of the Works, in the same local
## coordinates as its player. Only VFX cross into world space.
signal collected(pieces: int)

const Paper = preload("res://game/factory/valley/valley_paper.gd")
const Kit = preload("res://game/campaign/supplies.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const Cast = preload("res://game/campaign/skills/skill_cast.gd")
const Sweep = preload("res://game/campaign/skills/annihilator_behavior.gd")
const Prism = preload("res://game/campaign/skills/prism_ricochet_behavior.gd")
const Express = preload("res://game/campaign/skills/phantom_express_behavior.gd")

var _banks: Paper
var _eye: Camera3D
var _kit: Kit
var _room: Callable # Space left in the bag.
var mounted := false
var calm := false
var sound
var card
## What the last cast hit, in world space, for the shared receipt.
var last := {}


func configure(field: Paper, eye: Camera3D, kit: Kit, room: Callable) -> void:
	_banks = field
	_eye = eye
	_kit = kit
	_room = room


func suspend(value: bool) -> void:
	visible = not value
	process_mode = PROCESS_MODE_DISABLED if value else PROCESS_MODE_INHERIT


func _budget(id: String) -> int:
	return mini(_kit.skill_power(id, {"rollers": mounted}), _room.call())


func _mouth() -> Vector3:
	return _eye.global_position + Vector3.DOWN * 0.35


func _targets(count: int) -> Array[Vector3]:
	var points := _banks.crests(_eye.position, _eye.position, 60.0, count)
	for i in points.size():
		points[i] = to_global(points[i])
	return points


func _pulse(world_point: Vector3, id: String, radius: float) -> Dictionary:
	var amount := _banks.collect_area(_eye.position, to_local(world_point), radius, _budget(id))
	if amount > 0:
		collected.emit(amount)
	return {"taken": amount, "stop": _room.call() == 0 or (amount == 0 and _targets(1).is_empty())}


func _deploy(id: String, tier: int, radius: float) -> bool:
	var points := _targets(1)
	if points.is_empty():
		return false
	return Cast.deploy(self, id, tier, radius, points.front(), calm, sound,
			_pulse.bind(id, radius), _targets, _mouth) != null


## A miss spends neither a cooldown nor paper. The caller owns the belt.
func cast(id: String, origin: Vector3) -> bool:
	if not _kit or not _kit.belt.ready(id) or not can_process():
		return false
	var held := _kit.pending()
	var tier := _kit.level(id)
	var radius := _kit.skill_radius(id)
	var mechanic := Skills.mechanic(id)
	if mechanic == "swarm":
		return _deploy(id, tier, radius)
	var budget := _budget(id)
	var direction := -_eye.basis.z
	var points: Array[Vector3] = []
	var hit := Vector3.INF
	var finish := Vector3.INF
	var taken := 0
	if mechanic == "corridor":
		var flat := Vector3(direction.x, 0, direction.z).normalized()
		finish = origin + flat * Express.CORRIDOR_LENGTH[tier]
		radius = Express.CORRIDOR_WIDTH[tier] * 0.5
		taken = _banks.collect_area(origin, origin, radius, budget, finish)
		hit = origin.lerp(finish, 0.5)
	else:
		if mechanic == "chain":
			radius = Prism.SPLASH_RADIUS[tier]
		hit = _banks.aim(_eye.position, direction, maxf(Sweep.AIM_REACH_BASE, radius + 6.0))
		if not hit.is_finite():
			return false
		taken = _banks.collect_area(origin, hit, radius, budget)
		if mechanic == "chain" and taken > 0:
			points.append(hit)
			while points.size() < Prism.BOUNCES[tier]:
				var next := _banks.crests(origin, points.back(), Prism.HOP_RANGE[tier], 1, points, Prism.MIN_HOP)
				if next.is_empty():
					break
				var amount := _banks.collect_area(origin, next.front(), radius, budget)
				if amount <= 0:
					break
				taken += amount
				points.append(next.front())
	if taken == 0:
		return false
	collected.emit(taken)
	for i in points.size():
		points[i] = to_global(points[i])
	last = {"hit": to_global(hit)}
	if mechanic == "chain":
		last["chain"] = points
	elif mechanic == "corridor":
		last.merge({"start": to_global(origin), "end": to_global(finish), "width": radius * 2.0})
	if card:
		card.show_cast(taken, _kit.pending() - held, Skills.display_name(id))
	Cast.present(self, id, tier, last, radius, _mouth(), calm, sound, card, _eye)
	return true
