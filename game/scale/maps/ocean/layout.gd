extends Node3D
## Ocean Terminal. North is -Z. The common door occupies a free-standing
## gatehouse between two open arches. Both routes come out on the same quay.
const Surface = preload("res://game/campaign/room_surface.gd")
const Harbour = preload("harbour.gd")
const Departures = preload("departures.gd")
const Freight = preload("freight.gd")
const Island = preload("island.gd")
const Roadstead = preload("roadstead.gd")

const CLOCK := Vector2(-5.35,-1.45)
const SCALE := Vector2(5.80,-1.70)
const BEACON := Vector2(9.00,-33.85)
const SORTER := Vector2(CLOCK.x,1.94)
const CRANE := Vector2(-3.35,-16.15)
const HELM := Vector2(15.42,-31.00)
const TUNNEL := Vector2(-7.15,-13.50)
const FEET := [Vector2(-10.95,-19.05),Vector2(0.65,-19.05)]
const BACKS := [Vector2(-12.64,-5.60),Vector2(12.64,-5.60),
	Vector2(-12.64,4.60),Vector2(12.64,4.60)]
const CONSOLE_SIZE := Vector2(1.78,0.72)
const RIM := [
	Vector2(-12.85,10.28), Vector2(-12.85,-10.28),
	Vector2(-16.50,-13.60), Vector2(-16.50,-21.60), Vector2(-14.80,-23.30),
	Vector2(-1.80,-23.30), Vector2(1.70,-21.80), Vector2(3.80,-18.65),
	# The planked causeway bends to the west before meeting the island.
	Vector2(5.70,-18.65), Vector2(6.45,-22.80), Vector2(5.20,-27.80),
	Vector2(2.80,-29.40), Vector2(1.75,-32.80), Vector2(3.40,-36.65),
	Vector2(7.00,-38.60), Vector2(11.40,-38.60), Vector2(14.70,-36.25),
	Vector2(16.10,-33.25), Vector2(16.10,-29.60), Vector2(13.85,-27.80),
	Vector2(10.00,-27.80), Vector2(11.05,-22.80), Vector2(10.25,-18.65),
	Vector2(11.35,-18.65), Vector2(13.10,-16.35), Vector2(13.10,-10.28),
	# Open lookout beside Port Mail. The packet boat casts off to the east.
	Vector2(13.10,-3.70), Vector2(15.00,-2.90), Vector2(15.00,-0.60),
	Vector2(13.10,0.15), Vector2(13.10,10.28),
]

var _board: Node3D
var _hall: Departures
var _yard: Freight
var _island: Island
var _sea: Roadstead
var _still := false


static func _round_base(center: Vector2, radius: float) -> PackedVector2Array:
	var loop := PackedVector2Array()
	for i in 24:
		loop.append(center+Vector2.from_angle(i*TAU/24.0)*radius)
	return loop


static func _block(area: Surface, center: Vector2, size: Vector2) -> void:
	var half := size*0.5
	var cross_corner := Vector2(half.x,-half.y)
	area.islands.append(PackedVector2Array([center-half,center+cross_corner,
		center+half,center-cross_corner]))


static func shape(area: Surface) -> void:
	area.outline = PackedVector2Array(RIM)
	area.floor_bounds = Rect2(RIM[0],Vector2.ZERO)
	for p: Vector2 in RIM:
		area.floor_bounds = area.floor_bounds.expand(p)
	area.islands.append(_round_base(CLOCK,2.68))
	area.islands.append(_round_base(BEACON,2.13))
	_block(area,Vector2(0,-11.02),Vector2(4.36,1.50))
	# The two long walls are separate. The green container has no end
	# caps or raised sill. The west wall shares its pad with the red stack.
	_block(area,TUNNEL+Vector2(-2.80,0),Vector2(2.56,4.20))
	_block(area,TUNNEL+Vector2(1.66,0),Vector2(0.28,4.20))
	for foot: Vector2 in FEET:
		_block(area,foot,Vector2(1.26,2.40))
	# Return columns project into the usable floor at the angled corners.
	# Keep individual posts solid without closing the packet-boat lookout.
	area.add_box(Vector2(-12.85,-10.52),Vector2(0.60,0.60),Departures.ROOF,0.19)
	for z: float in Departures.EAST_POSTS:
		if z<10.28:
			area.add_box(Vector2(13.10,z),Vector2(0.60,0.60),Departures.ROOF,0.19)
	area.add_box(Vector2(-15.10,-18.30),Vector2(2.80,5.40),5.14,0.23)
	area.add_box(SCALE,Vector2(2.58,1.36),2.18,0.24)
	# The host seats stop at |x|=12.19. Fill the gap to the new perimeter
	# so neither a player nor a lone stack can slip behind an upholstered back.
	for back: Vector2 in BACKS:
		area.add_box(back,Vector2(0.92,2.44),1.33,0.21)
	# The east Mail Ship donation hatch stands on deck here; the west chute
	# is retired in mapped Ocean Terminal so only the east hatch keeps a box.
	area.add_box(Vector2(12.41,1.83),Vector2(0.96,1.52),2.36,0.20)
	# Stops are on the outer rims, 4 cm proud of each pedestal's AABB.
	for stop: Vector2 in [SORTER,CRANE]:
		area.add_box(stop+Vector2.UP*0.40,CONSOLE_SIZE,1.74,0.23)
	area.add_box(HELM+Vector2.RIGHT*0.40,Vector2(CONSOLE_SIZE.y,CONSOLE_SIZE.x),1.74,0.23)


static func landmarks() -> Dictionary:
	return {
		"site_0":SORTER+Vector2.DOWN*1.55, "site_1":CRANE+Vector2.DOWN*1.55,
		"site_2":HELM+Vector2.LEFT*1.55,
		"Clock promenade":Vector2(-8.95,-1.45), "Porters' scales":Vector2(5.80,0.55),
		"Packet boat lookout":Vector2(14.05,-1.75), "West arch":Vector2(-7.15,-9.75),
		"East arch":Vector2(7.75,-10.30), "Container passage":TUNNEL,
		"Loading bay":Vector2(-7.15,-18.95), "Crane rail":Vector2(-3.35,-21.65),
		"Quay crossing":Vector2(3.60,-15.40), "Pier head":Vector2(8.05,-18.65),
		"Pier bend":Vector2(8.75,-22.80), "Landing":Vector2(7.60,-28.70),
		"Keeper's walk":Vector2(4.95,-33.85), "Lantern terrace":Vector2(9,-37.10),
	}


static func targets() -> Array[Vector3]:
	return [Vector3(SORTER.x,1.23,SORTER.y),Vector3(CRANE.x,1.23,CRANE.y),
		Vector3(HELM.x,1.23,HELM.y)]


func build(low: bool, reduced: bool) -> void:
	name = "OceanTerminal"
	_still = low or reduced
	var plan := Surface.new()
	shape(plan)
	_sea = Roadstead.new(low)
	_sea.build(self)
	Harbour.new(low).build(self,plan.outline,plan.islands,CLOCK,Departures.EAST_POSTS,_still)
	_hall = Departures.new(low)
	_hall.build(self,CLOCK,SCALE,SORTER,BACKS)
	_board = get_node("TideBoard")
	_yard = Freight.new(low)
	_yard.build(self,TUNNEL,FEET,CRANE)
	_island = Island.new(low)
	_island.build(self,BEACON,HELM)
	# Local fill follows the actual fixtures beyond the shared four lights.
	_pool(Vector3(CLOCK.x,3.56,0.64),Color("ffbd72"),5.9,1.48)
	_pool(Vector3(-4.0,5.40,-16.85),Color("ffdda6"),10.3,1.84)
	_pool(Vector3(11.62,4.03,-30.20),Color("ffe5b6"),9.4,1.65)
	if not low:
		_pool(Vector3(TUNNEL.x,3.74,TUNNEL.y),Color("ffad50"),5.0,1.5)
		_pool(Vector3(6.6,4.44,-35.90),Color("a0e6ff"),7.7,1.24)
	advance(0.0)


func _pool(at: Vector3, tint: Color, reach: float, power: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = power
	lamp.light_specular = 0.52
	lamp.omni_range = reach
	lamp.omni_attenuation = 0.92
	add_child(lamp)


# The nine single-sided labels all face the quay.
func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	if eye and _board:
		_board.visible = to_local(eye.global_position).z < -11.76

func advance(seconds: float) -> void:
	if _still and seconds!=0.0:
		return
	_hall.advance(seconds)
	_yard.advance(seconds)
	_island.advance(seconds)
	_sea.advance(seconds)
