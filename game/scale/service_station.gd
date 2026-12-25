extends Node3D
## Station and perimeter lounges share a footprint with the paper recipe.
const Marquee = preload("res://game/station_marquee.gd")
const CABINET := preload("res://assets/props/cleanup-station.glb")
const VAC := preload("res://assets/props/lobby-vac.glb")
const BOOTH := preload("res://assets/props/booth-furniture.glb")
const CUP := preload("res://assets/props/paper-cup.glb")
const PALM := preload("res://assets/props/potted-palm.glb")
const Plan = preload("res://game/campaign/hall_plan.gd")
const CENTER := Plan.COUNTER
const RANGE := 2.48
const Sack := preload("res://game/unload_sack.gd")
const THROW := Sack.THROW
const LOUNGES := Plan.LOUNGES
const BOOTH_MARGIN := 0.19
var furnished := false
var bag := Sack.new()
var slot := Vector3.ZERO

static func reserved(p: Vector2, fringe := false) -> bool:
	if p.y > 9.1 and p.y < 11.27 and absf(p.x) < 1.55:
		return true
	if absf(p.x) < 9.85 or absf(p.x)>12.42:
		return false
	for z: float in LOUNGES:
		if absf(p.y-z) < 1.46 and (not fringe or booth_clearance(p,z) < BOOTH_MARGIN):
			return true
	return false

static func fringe_distance(p: Vector2) -> float:
	var x := absf(p.x)
	var d := maxf(x-1.42,absf(p.y-CENTER.y)-0.88)
	if x>=8.3 and x<14.3:
		for z: float in LOUNGES:
			d = minf(d,maxf(x-12.19,booth_clearance(p,z)))
	return d

# BoothFurniture is scaled to 90%. Round the table's front to the brass
# rim, then close the slot between it and the sofa. The seat and its back
# stay solid all the way to the wall. Allow for jitter and a full Low quad.
static func booth_clearance(p: Vector2, z: float) -> float:
	var x := absf(p.x)
	var dz := absf(p.y-z)
	var seat := maxf(11.15-x,dz-1.215)
	var table := Vector2(minf(x-Plan.TABLE_X,0.0),dz).length()-0.423
	return minf(seat,table)

static func accessible(p: Vector2, has_lounges: bool) -> bool:
	if not has_lounges:
		return true
	var x := absf(p.x)
	if x < 9.81 or x > 12.48:
		return true
	for z: float in LOUNGES:
		if (x > 10.82 and absf(p.y-z) < 1.5) or Vector2(x-10.53,p.y-z).length_squared() < 0.71*0.71:
			return false
	return true

func can_walk(p: Vector2) -> bool:
	return accessible(p,furnished)

static func in_reach(p: Vector2) -> bool:
	return p.distance_squared_to(CENTER) <= RANGE*RANGE

func _prop(parent: Node3D, prefab: PackedScene, at: Vector3, yaw := 0.0, factor := 1.0) -> Node3D:
	var obj := prefab.instantiate() as Node3D
	parent.add_child(obj)
	obj.position = at
	obj.rotation.y = yaw
	obj.scale = Vector3.ONE*factor
	return obj

func build(has_lounges: bool) -> void:
	furnished = has_lounges
	name = "CleanupStation"
	# Keep old checkpoints' ID spans intact. Recess the original floor pad
	# under the paving in those rooms, where paper reaches the back wall.
	# The 88 mm tread at 82% scale needs 72.16 mm of clearance.
	var base := Vector3(CENTER.x,0 if furnished else -0.075,CENTER.y)
	var station := _prop(self,CABINET,base,0.0,Plan.DESK_SCALE)
	_prop(station,VAC,Vector3(-0.59,1.467,0.28),0.34,0.82)
	add_child(bag)
	bag.setup(station)
	slot = bag.slot
	Marquee.mount(self,base,false)
	if not furnished:
		return
	for side in [-1,1]:
		for z: float in LOUNGES:
			var seat := _prop(self, BOOTH,Vector3(side*Plan.SEAT_X,0,z),PI if side<0 else 0.0,Plan.SEAT_SCALE)
			_prop(seat,CUP,Vector3(-1.41,0.91,0.09),0.37)
			var tipped := _prop(seat,CUP,Vector3(-1.11,0.9672,-0.13),-0.6)
			tipped.rotation.z = atan2(0.058,0.010)
		_prop(self,PALM,Vector3(side*1.24,0,9.99),side*0.7,0.8)
