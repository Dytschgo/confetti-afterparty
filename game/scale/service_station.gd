extends Node3D
## Station and perimeter lounges share a footprint with the paper recipe.
const Marquee = preload("res://game/station_marquee.gd")
const CABINET := preload("res://assets/props/cleanup-station.glb")
const VAC := preload("res://assets/props/lobby-vac.glb")
const BOOTH := preload("res://assets/props/booth-furniture.glb")
const CUP := preload("res://assets/props/paper-cup.glb")
const DEBRIS := preload("res://assets/props/party-debris.glb")
## A guest left the souvenir of the house on the table nearest to the station.
## Model, turn and, in a kit of several, the part. By touring stage.
const SOUVENIRS := {
	1: ["winter_blossom_tree", 0.5], 2: ["ocean_mail_boat", 0.7], 3: ["neon_kart", 0.6], 4: ["orbital_shuttle", 0.6],
	5: ["aurora_hamlet_kit", 0.4, "ChaletLodge"], 6: ["foundry_gondola", 0.8], 7: ["tidal_submersible", 0.8], 8: ["express_locomotive", 0.7],
}
const SOUVENIR_SIZE := 0.46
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

## Seat, back and piping of the benches in each hall. The Ballroom keeps the
## coral and petrol of the hotel.
const UPHOLSTERY := {
	1:["5c8a5f","2b4a3c","e0cf94"],
	2:["2f6396","1b3350","f0e4c8"],
	3:["b8327f","251a48","4fdcea"],
	4:["6a55ad","241f4c","cdb9ff"],
	5:["4a9aa8","1f3b5a","e2f7f3"],
	6:["b56a30","47271f","edb65f"],
	7:["2c9490","113a48","aeebd8"],
	8:["8a2a3c","2a1a28","dfae60"],
}

static func dye_booth(seat: Node3D, coat: Array) -> void:
	if coat.is_empty():
		return
	for piece: MeshInstance3D in seat.find_children("*","MeshInstance3D",true,false):
		for i in piece.mesh.get_surface_count():
			var cloth := piece.mesh.surface_get_material(i) as StandardMaterial3D
			var part := ["Coral upholstery","Petrol upholstery","Coral piping"].find(cloth.resource_name) if cloth else -1
			if part >= 0:
				var own := cloth.duplicate() as StandardMaterial3D
				own.albedo_color = Color(coat[part])
				piece.set_surface_override_material(i,own)

## What the guests left. -1 is the table of the souvenir.
func _lay_table(seat: Node3D, stage: int, kind: int) -> void:
	if kind == -1 and SOUVENIRS.has(stage):
		var toy := _souvenir("res://assets/props/rebuild/%s.glb" % SOUVENIRS[stage][0],SOUVENIRS[stage][2] if SOUVENIRS[stage].size()>2 else "")
		if toy:
			seat.add_child(toy)
			toy.position = Vector3(-1.27,0.91,0.0)
			toy.rotation.y = SOUVENIRS[stage][1]
			_prop(seat,CUP,Vector3(-1.07,0.91,0.21),0.37)
			return
	match absi(kind):
		0:
			_prop(seat,CUP,Vector3(-1.41,0.91,0.09),0.37)
			var tipped := _prop(seat,CUP,Vector3(-1.11,0.9672,-0.13),-0.6)
			tipped.rotation.z = atan2(0.058,0.010)
		1:
			for i in 3:
				_prop(seat,CUP,Vector3(-1.30,0.91+i*0.032,0.12),i*0.8)
			_prop(seat,CUP,Vector3(-1.13,0.91,-0.14),1.1)
		2:
			for at: Vector2 in [Vector2(-1.45,0.05),Vector2(-1.20,0.21),Vector2(-1.16,-0.16)]:
				_prop(seat,CUP,Vector3(at.x,0.91,at.y),at.x*7.0)
		3:
			_prop(seat,DEBRIS,Vector3(-1.27,0.905,0.02),0.9)

## The model of the hall itself, small enough to take home.
static func _souvenir(path: String, only := "") -> Node3D:
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var model := scene.instantiate() as Node3D
	var box := AABB()
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if only and mesh.name != only:
			mesh.hide()
			continue
		var pose := mesh.transform
		var up := mesh.get_parent()
		while up != model and up is Node3D:
			pose = (up as Node3D).transform*pose
			up = up.get_parent()
		var part := pose*mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if box.size == Vector3.ZERO:
		model.free()
		return null
	var holder := Node3D.new()
	holder.name = "Souvenir"
	holder.add_child(model)
	var small := SOUVENIR_SIZE/maxf(box.size.x,maxf(box.size.y,box.size.z))
	model.scale = Vector3.ONE*small
	model.position = -Vector3(box.get_center().x,box.position.y,box.get_center().z)*small
	return holder

func build(has_lounges: bool, stage := 0) -> void:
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
			dye_booth(seat,UPHOLSTERY.get(stage,[]))
			_lay_table(seat,stage,(int(side>0)+2*int(z<0)+stage)%4 if z<0 or side<0 else -1)
		_prop(self,PALM,Vector3(side*1.24,0,9.99),side*0.7,0.8)
