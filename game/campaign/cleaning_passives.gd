extends RefCounted
## Only a normal, productive vacuum pulse can start another sweep. Each host
## commits paper through its own floor and inventory, then reports actual hits.
const Ring = preload("res://game/campaign/skill_ring.gd")
const Swarm = preload("res://game/campaign/skills/typhoon_drones_behavior.gd")
const RANGE := 7.5
const SEPARATION := 1.6
const LOOK_AGAIN := 0.35
const SCAN_RADIUS := 3.5
const EMPTY := "Empty slot   ·   Equip a skill in Supplies"
const FIND_LOCKED := "Find   ·   Unlock with 1 SP in Supplies"

static func can_magnet(kit) -> bool:
	return kit and kit.belt.ring and kit.level("vacuum") and not kit.trying() and kit.belt.ready("magnet")

## Clamp every hit separately. Leave the cooldown ready on empty or occluded
## targets. The callback only commits the pickup, never triggers another sweep.
static func sweep(kit, origin: Vector3, amount: int, space: int, targets: Callable, collect: Callable,
		scan := false, context := {}, shock_radius := 0.0) -> Dictionary:
	if not kit or not kit.belt.ring or kit.trying() or space <= 0 or not origin.is_finite():
		return {}
	var belt = kit.belt
	var base: int = kit.power(context.get("chain",0))
	var id := ""
	var points: Array[Vector3] = []
	var radius := SCAN_RADIUS
	var power := 4*base
	if scan:
		if belt.find_phase() != 3 or belt.effects.sweep_wait > belt.effects.EPS:
			return {}
		id = "find"
		points.append(origin)
	else:
		if amount <= 0 or not kit.level("vacuum") or belt.effects.check_in > 0.0:
			return {}
		var shock: bool = belt.ready("shock")
		var nova: bool = belt.ready("supernova") and amount >= maxi(3,ceili(0.8*base))
		var disco: bool = belt.ready("disco_ball")
		if not (shock or nova or disco):
			return {}
		belt.effects.check_in = LOOK_AGAIN
		var piles: Array[Vector3] = targets.call()
		if shock and _surrounded(origin,piles):
			id = "shock"
			radius = shock_radius if shock_radius > 0.0 else kit.shock_reach()
			power = kit.shock_power(context)
			points.append(origin)
		elif nova and piles.size() >= 2:
			id = "supernova"
			radius = 2.2
			power = 5*base
			points = piles.slice(0,3)
		elif disco and piles.size() >= 3:
			id = "disco_ball"
			radius = 1.25
			power = 3*base
			points = piles.slice(0,5)
		else:
			return {}
	var hits: Array[Vector3] = []
	var taken := 0
	for point in points:
		var n: int = collect.call(point,radius,mini(space-taken,power))
		if n > 0:
			hits.append(point)
			taken += n
		if taken >= space:
			break
	if taken == 0:
		return {}
	if scan:
		belt.effects.sweep_wait = Ring.FIND_SECONDS
	else:
		belt.effects.fire(id,belt.training)
	return {"id":id,"taken":taken,"points":hits,"radius":radius,
		"name":Ring.FIND_NAMES[3] if scan else Ring.NAMES[id]}

static func _surrounded(origin: Vector3, piles: Array[Vector3]) -> bool:
	var near := 0
	for p in piles:
		if Vector2(p.x-origin.x,p.z-origin.z).length_squared() <= 25.0:
			near += 1
	return near >= 3

static func hotel_targets(ledger, eye: Vector3) -> Array[Vector3]:
	return Swarm.find_swarm_targets_hotel(ledger.fields[ledger.room],eye,9,RANGE,ledger)

static func hotel_pulse(point: Vector3, radius: float, limit: int, ledger, eye: Vector3, ids: PackedInt32Array) -> int:
	var result := Swarm.pulse_hotel(ledger.fields[ledger.room],point,limit,limit,radius,ledger,eye)
	ids.append_array(result.ids)
	return result.taken

## Probe a fixed local window. A hundred-million-piece venue never needs a
## whole-floor target search on a vacuum tick. Use placed, exposed columns.
static func field_targets(field, eye: Vector3) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var center := Vector2(eye.x,eye.z)
	var nearest := {}
	for row in range(-12,13):
		for col in range(-12,13):
			var spot := center+Vector2(col,row)*0.6
			if spot.distance_squared_to(center) > RANGE*RANGE:
				continue
			var c: int = field.column_at(spot.x,spot.y)
			if c < 0 or field.remaining[c] <= 0:
				continue
			var pos: Vector2 = field.centers[c]
			if pos.y < field.open_min_z or pos.distance_squared_to(center) > RANGE*RANGE:
				continue
			var key := Vector2i((pos/SEPARATION).floor())
			if not nearest.has(key) or field.remaining[c] > field.remaining[nearest[key]]:
				nearest[key] = c
	var order := nearest.values()
	order.sort_custom(func(a: int,b: int) -> bool: return field.centers[a].distance_squared_to(center) < field.centers[b].distance_squared_to(center))
	for c: int in order:
		var p: Vector2 = field.centers[c]
		var top := Vector3(p.x,field.remaining[c]*field.rise,p.y)
		var clear := true
		for old in found:
			if Vector2(p.x-old.x,p.y-old.z).length_squared() < SEPARATION*SEPARATION:
				clear = false
				break
		if clear and not field.obstructed(eye,top):
			found.append(top)
			if found.size() >= 8:
				break
	return found

static func field_pulse(point: Vector3, radius: float, limit: int, field, eye: Vector3, core := false) -> int:
	field.taken.clear()
	field.dirty_prefix = 0
	return field._take_disc(eye,point,limit,radius,core)
