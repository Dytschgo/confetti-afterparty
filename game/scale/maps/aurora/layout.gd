extends Node3D
## The Hotel du Méridien and the high road over the ice. All coordinates
## are local XZ metres. The visual shell follows the same floor survey.
const Plan := preload("res://game/campaign/hall_plan.gd")
const Surface = preload("res://game/campaign/room_surface.gd")
const Works = preload("res://game/scale/maps/aurora/atelier.gd")
const Terrace = preload("res://game/scale/maps/aurora/terrace.gd")
const Palace = preload("res://game/scale/maps/aurora/palace.gd")
const Meridian = preload("res://game/scale/maps/aurora/sundial.gd")
const Glacier = preload("res://game/scale/maps/aurora/glacier.gd")
const Alps = preload("res://game/scale/maps/aurora/alps.gd")
const CART = preload("res://assets/props/rebuild/aurora_cart_vane.glb")

const DIAL := Vector2(0,-14.45)
const GAUGE := Vector2(1.0,-27.45)
const HOTEL := Vector2(-19.5,-17.5)
const MOUTH := Vector2(14.6,-10.3)
const AXIS := Vector2(0.8,-0.6)
const CROSS := Vector2(0.6,0.8)
const LENGTH := 9.0
const HALF_SPAN := 4.6
const PIER := 2.4
const WELL := Vector2(-19.7,-4.5)
const GAUGE_FOOT := Vector2(1.62,1.34)
const ARCTIC := Vector2(3.71,10.2)

# The south curb stops at the original landings. The long diagonal is the
# hotel facade. Beyond the arch a second road wraps around BOTH ice piers.
const RIM := [
	Vector2(-10.25,10),Vector2(-13.8,9.6),Vector2(-16.8,7.94),
	Vector2(-19.2,5.72),Vector2(-22.1,4.95),Vector2(-26.55,3.1),
	Vector2(-29.15,-0.45),Vector2(-29.75,-4.8),Vector2(-29.75,-7.25),
	Vector2(-9.25,-27.75),Vector2(-6,-28),Vector2(-3.3,-31.1),
	Vector2(0.6,-32.35),Vector2(5.2,-31.85),Vector2(8.5,-29.3),
	Vector2(11.75,-28.25),Vector2(18,-28.5),Vector2(23,-27.15),
	Vector2(26.4,-24.45),Vector2(27.6,-21.4),Vector2(31.8,-17.3),
	Vector2(33.65,-12.65),Vector2(33.4,-7.75),Vector2(31.3,-3.45),
	Vector2(27.5,-0.25),Vector2(22.45,2.4),Vector2(20.55,3.75),
	Vector2(18.5,6.65),Vector2(16.5,8.43),Vector2(13.56,9.55),Vector2(10.25,10)
]

var _still := true
var _last_time := -INF
var _works: Works
var _alps: Alps
var _meridian: Meridian
var _propeller: Node3D

static func shape(area: Surface) -> void:
	area.outline = PackedVector2Array(RIM)
	area.floor_bounds = Rect2(RIM[0],Vector2.ZERO)
	for corner: Vector2 in RIM:
		area.floor_bounds = area.floor_bounds.expand(corner)
	# Cut the south chord flat. The real forward leaf occupies the recess
	# behind z = -10. Its landing, the key (1.4,-3.8) and the low centre
	# of the banks are on the unobstructed line to the cleanup station.
	var dial := PackedVector2Array()
	var toe := Vector2(2.2,4.45)
	var start := toe.angle()
	for i in 33:
		dial.append(DIAL + Vector2.from_angle(lerpf(start,PI-start-TAU,i/32.0))*toe.length())
	dial[0] = Vector2(2.2,-10)
	dial[32] = Vector2(-2.2,-10)
	area.islands.append(dial)
	var rift := PackedVector2Array()
	for i in 18:
		rift.append(WELL + Vector2.from_angle(i*TAU/18.0)*Vector2(2.85,2.48))
	area.islands.append(rift)
	for side: int in [-1,1]:
		var heel := MOUTH + CROSS * (side*HALF_SPAN)
		var span := AXIS*LENGTH
		var foot := CROSS*(side*PIER)
		area.islands.append(PackedVector2Array([heel,heel+span,heel+span+foot,heel+foot]))
	area.add_box(GAUGE,GAUGE_FOOT,3.85,0.19)
	# The existing Polar beacon straddles the curb. These two footings
	# reserve only the projecting sill edges, leaving the arch itself open.
	for side: int in [-1,1]:
		area.add_box(ARCTIC+Vector2(side*1.595,0),Vector2(0.75,0.74),3.2,0.19)

static func landmarks() -> Dictionary:
	# Use the road centres, never the objects themselves. Each goal has a
	# parking apron for the 1.92 x 1.14 m collector and a side step of 1.03 m.
	return {
		"Compass rose":Vector2(0,3.4),
		"Meridian":Vector2(0,-7.25),
		"Hotel arcade":Vector2(-16.4,-14.4),
		"West balcony":Vector2(-25.8,-4.5),
		"Glacier bridge":Vector2(-19.7,0.9),
		"West lounge drive":Vector2(-15.2,4.9),
		"Observatory bend":Vector2(-8.15,-20.85),
		"Wind terrace":Vector2(1,-24.2),
		"North lookout":Vector2(5.75,-27.6),
		"Sapphire pass":MOUTH+AXIS*(LENGTH*0.5),
		"East lookout":Vector2(28.9,-15.6),
		"Moonlit return":Vector2(23.3,-2.55),
		"East arcade":Vector2(14.75,-0.55),
		"East lounge drive":Vector2(15.2,4.9),
		"Arctic passage":ARCTIC-Vector2(0,2.25),
	}

func build(low: bool, reduced: bool) -> void:
	name = "AuroraTerrace"
	_still = low or reduced
	var area := Surface.new()
	shape(area)
	_works = Works.new(low)
	_alps = Alps.new()
	_alps.build(self,_works)
	Terrace.new().build(self,_works,area,DIAL,WELL,_still)
	Palace.new().build(self,_works,HOTEL)
	_meridian = Meridian.new()
	_meridian.build(self,_works,DIAL,area.islands[0],GAUGE)
	Glacier.new().build(self,_works,MOUTH,AXIS,CROSS,LENGTH,HALF_SPAN,PIER)
	_keepsakes()
	_bay()
	_works.lights(self)
	# The shelf has its own sky at x=384. Cut these meshes by distance
	# as well as by its far plane, including at the corners of a wide view.
	for part in get_children():
		if part is GeometryInstance3D:
			part.visibility_range_end = 175.0
	advance(0.0)

# The wind-vane clock stands on the pass's near footing, clear of the lane; the
# porter's cart waits on the hotel's first-floor terrace.
func _keepsakes() -> void:
	var model := CART.instantiate() as Node3D
	var clock := model.find_child("WindVaneClock",true,false) as MeshInstance3D
	var cart := model.find_child("LuggageCart",true,false) as MeshInstance3D
	_propeller = model.find_child("VanePropeller",true,false) as MeshInstance3D
	for part: Node3D in [clock,cart,_propeller]:
		part.get_parent().remove_child(part)
		part.owner = null
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.free()
	var tower := Node3D.new()
	tower.name = "WindVaneCorner"
	tower.position = Vector3(11.48,0,-15.21)
	tower.rotation.y = atan2(-AXIS.x,-AXIS.y)
	add_child(tower)
	tower.add_child(clock)
	tower.add_child(_propeller)
	cart.position = Vector3(HOTEL.x,4.12,HOTEL.y)+Palace.X*8.9-Palace.Z*1.35
	cart.basis = Palace.FRONT.scaled(Vector3.ONE*1.5)
	add_child(cart)
	_works.glow(tower.position+Vector3.UP*3.14,1.15,Color("ffc766"))

# The collector's bay at the south wall, inlaid in the paving.
func _bay() -> void:
	var at := Plan.AURORA_PARK
	# Drawn upright and laid along the wall, nose to the west: the station closes the east.
	var lay := func(p: Vector2,y: float) -> Vector3: return Works.ground(at+Vector2(p.y,-p.x),y)
	# Inlaid in its own plate, so that the older floor lines end at its frame.
	var up := 0.010
	for x_side: Array in [[0.58,1.20],[0.80,0.98]]:
		_works.panel(Works.ground(at,0.0065),Vector3.RIGHT*x_side[1],Vector3.FORWARD*x_side[0],Works.INK)
	for side: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var a := side*Vector2(0.58,1.20)
		var b := side*Vector2(0.80,0.98)
		var c := side*Vector2(0.58,0.98)
		if side.x*side.y > 0.0:
			_works.tri(lay.call(a,0.0065),lay.call(b,0.0065),lay.call(c,0.0065),Works.INK)
		else:
			_works.tri(lay.call(b,0.0065),lay.call(a,0.0065),lay.call(c,0.0065),Works.INK)
	for ring: Array in [[0.80,1.20,0.045,Works.GOLD],[0.70,1.10,0.018,Works.AQUA]]:
		var x: float = ring[0]
		var z: float = ring[1]
		var cut := 0.22
		var loop := [Vector2(-x+cut,-z),Vector2(x-cut,-z),Vector2(x,-z+cut),Vector2(x,z-cut),
				Vector2(x-cut,z),Vector2(-x+cut,z),Vector2(-x,z-cut),Vector2(-x,-z+cut)]
		for i in loop.size():
			# A little longer than the side, which closes the mitre.
			var a: Vector2 = loop[i-1]
			var b: Vector2 = loop[i]
			var lap: Vector2 = (b-a).normalized()*ring[2]*0.207
			_works.line(lay.call(a-lap,up+i*0.0001),lay.call(b+lap,up+i*0.0001),ring[2],ring[3])
	for k in 3:
		var tip := Vector2(0,-0.72+k*0.30)
		for side: int in [-1,1]:
			var wing := tip+Vector2(side*0.34,0.26)
			var u: Vector3 = lay.call((tip+wing)*0.5,up)
			_works.panel(u,(lay.call(wing,up)-lay.call(tip,up))*0.5,Vector3.LEFT*side*0.045,Works.GOLD if k==0 else Works.BRONZE)
	_works.rose(lay.call(Vector2(0,0.62),up),Vector3.RIGHT,Vector3.FORWARD,0.30)
	_works.flush(self,&"CollectorBay")

# The host advances a single absolute clock, including during replay.
func advance(seconds: float) -> void:
	var t := 0.0 if _still else seconds
	if _last_time==t:
		return
	_last_time = t
	_works.finish.set_shader_parameter(&"phase",t)
	_alps.advance(t)
	_meridian.advance(t)
	_propeller.rotation.z = fposmod(t*1.6,TAU)
