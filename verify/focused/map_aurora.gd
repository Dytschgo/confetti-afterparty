extends SceneTree
## In-memory survey of Aurora's mapped deck, parking aprons and return lanes.
const Fixture = preload("res://verify/focused/fixture.gd")
const Layout = preload("res://game/scale/maps/aurora/layout.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const Field = preload("res://game/scale/field.gd")
const Ride = preload("res://game/scale/ride_collector.gd")
const Station = preload("res://game/scale/service_station.gd")
const Polar = preload("res://game/scale/polar_expedition.gd")
const HALL := Plan.Identity.FINAL-Plan.Identity.HOTEL_COUNT
const DOCK := Vector2(0,8)
var t := Fixture.new("map-aurora")
var area: Plan.Surface
var ride := Ride.new()

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	area = Plan.surface(HALL,true)
	if not t.check(area.hall==HALL and area.islands.size()==4 and area.landmarks.size()>=15,
			"the Aurora catalog entry carries the whole road survey"):
		t.finish(self)
		return
	_approaches()
	_routes()
	_paper()
	_geometry(false,false)
	_geometry(false,true)
	_geometry(true,false)
	t.finish(self)

func _walk(p: Vector2) -> bool:
	return Plan.contains_player(HALL,p,area) and Station.accessible(p,true)

func _allowed(p: Vector2) -> bool:
	return _walk(p) and not Station.reserved(p)

# Nine probes at 10 cm intervals in each direction, plus continuous sight
# across each chord. Check parking at all eight compass headings separately.
func _open(points: Array[Vector2],driving := true) -> bool:
	for i in range(1,points.size()):
		var a := points[i-1]
		var b := points[i]
		if not area.same_area(a,b) or not area.same_area(b,a):
			return false
		var yaw := -Vector2.UP.angle_to(b-a)
		var n := maxi(1,ceili(a.distance_to(b)/0.1))
		for j in n+1:
			var p := a.lerp(b,float(j)/n)
			if not _walk(p) or (driving and (not ride._fits(p,yaw,_allowed) or not ride._fits(p,yaw+PI,_allowed))):
				return false
	return true

func _park(p: Vector2) -> bool:
	var cart := Ride.new()
	for i in 8:
		if not cart.setup(p,i*PI*0.25,_allowed) or not cart.mount(p):
			return false
		var step := cart.dismount()
		if not step.is_finite() or not _walk(step) or not cart.can_board(step):
			return false
	return true

func _approaches() -> void:
	var key: Vector2 = Plan.GUEST_KEYS[HALL]
	var shelf: Vector2 = area.landmarks["Arctic passage"]
	t.check(Station.in_reach(DOCK) and _open([Vector2(-8.76,9.3),Vector2(-7.43,8.85),DOCK,
		Vector2(7.43,8.85),Vector2(8.76,9.3)],false),"both hotel landings lead to the station")
	t.check(_open([DOCK,Vector2(0,3.4),key,Vector2(0,-8.8),Vector2(-1.33,-9.3)],false),
			"the lost key and the forward landing share a clear central approach")
	t.check(shelf.distance_to(Polar.ENTRY)<=Polar.RANGE and _open([DOCK,shelf],false),
			"the original Arctic passage is reachable from its actual return")
	t.check(ride.setup(Plan.park(HALL),PI*0.5,_allowed) and ride.mount(Plan.park(HALL)+Vector2(0,-1.5)) and ride.dismount().is_finite()
			and ride.setup(DOCK,0.0,_allowed),"the parked and recalled collector both fit")
	for label: String in area.landmarks:
		t.check(_park(area.landmarks[label]),"board, step off and reboard at "+label)
	t.check(not area.same_area(Vector2(-7,-14.45),Vector2(7,-14.45))
			and not area.same_area(Vector2(-25,-4.5),Vector2(-15,-4.5))
			and not _walk(Layout.GAUGE),"no shortcuts through the dial, open shaft or aneroid")

func _routes() -> void:
	var s := area.landmarks
	t.check(_open([DOCK,Vector2(1.16,3.4),s["Compass rose"],s["Meridian"],
			Vector2(-7.8,-8.23),Vector2(-7.9,-14.0),s["Observatory bend"],s["Wind terrace"],
			s["North lookout"]]),"the station reaches the north turnout past the western side of the dial")
	t.check(_open([s["Compass rose"],Vector2(-6,1.75),Vector2(-11.5,-0.4),s["Glacier bridge"],
			Vector2(-24,-0.9),s["West balcony"],Vector2(-25,-6.7),s["Hotel arcade"],s["Observatory bend"]])
			and _open([Vector2(-11.5,-0.4),Vector2(-14.6,-3.75),Vector2(-15,-9),s["Hotel arcade"]]),
			"both roads around the west crevasse reach the hotel")
	var junction := Vector2(24.72,-17.89)
	t.check(_open([s["Meridian"],Vector2(7,-8.35),Vector2(11.56,-9.7),Layout.MOUTH,
			s["Sapphire pass"],Layout.MOUTH+Layout.AXIS*Layout.LENGTH,junction,s["East lookout"],
			Vector2(29.1,-8.4),Vector2(27,-5),s["Moonlit return"],s["East arcade"],
			Vector2(10.5,-0.4),Vector2(6,1.7),s["Compass rose"]]),"the ice passage and outer loop connect")
	t.check(_open([s["Wind terrace"],Vector2(12,-24.5),Vector2(19,-24),Vector2(24,-21),junction])
			and _open([Layout.MOUTH,s["East arcade"]]),"the northern and southern bypasses are open")
	for side: int in [-1,1]:
		var label := "East lounge drive" if side>0 else "West lounge drive"
		t.check(_open([DOCK,Vector2(side*3.71,7.95),Vector2(side*12,7.78),s[label],
				Vector2(side*15.47,1.78),Vector2(side*14.11,-0.39)]),label+" returns behind the sofa")
		t.check(_lap(Layout.DIAL,7.5,side) and _lap(Layout.WELL,5.2,side),
				"the collector can steer a full circuit around both islands in direction %d"%side)

# Use the real bicycle model at steady speed, with the wheels already set
# to the required steering angle. The 0.32 rad lock is the top-speed lock
# in Ride._drive. This checks curved motion in addition to the line probes.
func _lap(center: Vector2,radius: float,side: int) -> bool:
	var cart := Ride.new()
	var start := center+Vector2.DOWN*radius
	if not cart.setup(start,side*PI*0.5,_allowed) or not cart.mount(start):
		return false
	cart.speed = Ride.TOP_SPEED
	cart.steering = side*atan(Ride.WHEELBASE/radius)
	var steer := cart.steering/0.32
	var duration := TAU*radius/cart.speed
	var steps := ceili(duration*90.0)
	for i in steps:
		cart._drive(duration/steps,1.0,steer,false)
		if cart.blocked:
			return false
	cart.park()
	return cart.pos.distance_to(start)<0.025 and cart.dismount().is_finite()

func _paper() -> void:
	var field := Field.new()
	if not t.check(field.setup_hall(HALL,0,{},true,true) and field.fringe_recipe==Field.MAP_FRINGE,
			"the mapped recipe fits the extended lattice"):
		return
	# Reach, counts and gates concern the whole hall, deliveries included.
	field.land_all()
	var total := 0
	var north := 0
	var west := 0
	var east := 0
	var inside := true
	for i in field.cell_count:
		var amount := field.remaining[i]
		if amount==0:
			continue
		var p := field.centers[i]
		total += amount
		if p.x < -15:
			west += amount
		if p.x > 15:
			east += amount
		if p.y < -20:
			north += amount
		if not area.open_floor(p,Station.BOOTH_MARGIN):
			inside = false
	t.check(inside and total==100000000 and field.live_count==total and mini(north,mini(east,west))>0,
			"all 100 million pieces occupy open floor, including the outer roads")
	var key: Vector2 = Plan.GUEST_KEYS[HALL]
	var index := field.grid_at(key.x,key.y)
	t.check(index>=0 and field.remaining[index]>0,"the original key has a covering stack")

func _area(loop: PackedVector2Array) -> float:
	var sum := 0.0
	for i in loop.size():
		sum += loop[i-1].cross(loop[i])
	return 0.5*absf(sum)

func _geometry(low: bool,reduced: bool) -> void:
	var scene := Layout.new()
	root.add_child(scene)
	scene.build(low,reduced)
	var deck := scene.get_node("LapisPaving") as MeshInstance3D
	var expected := _area(area.outline)
	for loop in area.islands:
		expected -= _area(loop)
	# Include both visible sill extensions beyond the player's stop lines.
	expected += 20.50*1.24+4.40*1.20
	var measured := 0.0
	var fronts := true
	var vertices := deck.mesh.get_faces()
	for i in range(0,vertices.size(),3):
		var cross := (vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i])
		fronts = fronts and cross.y<=0.0
		measured += 0.5*absf(cross.y)
	t.check(fronts and absf(expected-measured)<0.05,"the paving matches the survey with every island cut out")
	for part: String in ["IceTeeth","RimeVault"]:
		var ice := scene.get_node(part) as MeshInstance3D
		t.check(ice.get_aabb().position.y>7.1,part+" clears the loaded banks and both camera rigs")
	var cups := scene.get_node("WindCups") as MeshInstance3D
	var initial := cups.transform
	scene.advance(1.25)
	var pose := cups.transform
	scene.advance(9.0)
	scene.advance(1.25)
	t.check(initial.is_equal_approx(pose)==(low or reduced) and cups.transform.is_equal_approx(pose),
			"the wind gauge obeys absolute time, Low and reduced motion")
	scene.free()
