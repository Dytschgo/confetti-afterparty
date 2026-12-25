extends "res://game/campaign/room_surface.gd"
## Static hotel geometry in world metres. Walkable trim can still hide floor paper.
## These volumes use the cabinet, riser, trolley and furniture bounds in Venue.
## No physics world or imported meshes are needed to regenerate an old mask.
const MARGIN := 0.42 # player radius 0.28 + spare reach; folded Low bank radius < 0.19
const FRINGE := 1
const LOBBY_SEATS := [-6.2,3.3]
const CLUB_SEATS := [-5.7,0.3,5.0]
# The west bay is between the pillars at z = -8 and -4. Leave 26 mm
# between the 3.30 x 2.30 m mat and the graphite kick plate at x = -12.236.
const CLUB_COUNTER := Vector2(-11.06,-6.0)
const CABINET := Vector2(2.30,1.0)
## Guest 101's bell cart: its bumper, square to the room.
const BELL_CART := Vector2(2.9,1.4)
const BELL_CART_SIZE := Vector2(1.17,0.65)
## The vacuum the Lobby lends stands beside it until the player takes it along.
const DEMO_VAC := Vector2(2.0,2.15)
const DEMO_VAC_SIZE := Vector2(0.62,0.62)

static func station_at(room: int, layout: int) -> Vector2:
	if room == 0:
		return Vector2(-5.7,6.0)
	return CLUB_COUNTER if layout == FRINGE else Vector2(-8.6,6.4)

static func station_front(room: int, layout: int) -> Vector2:
	return Vector2.RIGHT if room == 1 and layout == FRINGE else Vector2.UP

static func cabinet_bounds(room: int, layout: int) -> Rect2:
	var normal := station_front(room,layout)
	var size := Vector2(CABINET.y,CABINET.x) if normal.x else CABINET
	return Rect2(station_at(room,layout)-normal*0.18-size*0.5,size)

func _init(room: int, layout := 0) -> void:
	var dance := room == 1
	var fringe := layout == FRINGE
	var extent := Vector2(11.40, 9.76) if dance else Vector2(8.08, 8.98)
	floor_bounds = Rect2(-extent, extent * 2.0)
	var station := station_at(room,layout)
	var cabinet := cabinet_bounds(room,layout)
	# The 8 cm high rubber pad is wider than the actual solid cabinet.
	if dance and fringe:
		_box(station, Vector2(2.30,3.30), 0.088)
		_box(cabinet.get_center(), cabinet.size, 1.47)
		_box(station + Vector2(-0.28,-0.59), Vector2(0.86,0.76), 2.09)
	else:
		_box(station, Vector2(3.30, 2.30), 0.088)
		_box(station + Vector2(0, 0.18), CABINET, 1.47)
		_box(station + Vector2(-0.59, 0.28), Vector2(0.76, 0.86), 2.09)
	if dance:
		for x in [-2.15, 2.15]:
			_box(Vector2(x, 10.575), Vector2(3.34, 0.42), 3.02)
		# Lit runway strips rise 25 mm above the 16 mm paper origin.
		for x in [-1.22, 1.22]:
			keep_out.append(Rect2(x - 0.15, -7.92, 0.30, 10.04))
		_box(Vector2(0, -9.91), Vector2(11.70, 1.75), 0.55)
		for side in [-1, 1]:
			_box(Vector2(6.38 * side, -9.8), Vector2(1.0, 0.88), 1.83)
		_box(Vector2(8.60, -8.92), Vector2(2.34, 2.68), 2.55)
		# Keep clear of the inaccessible slots behind stage speakers and fan.
		keep_out.append(Rect2(-7.35, -11, 17.6, 2.02))
		for z in CLUB_SEATS:
			_booth(Vector2(10.63, z),fringe)
		_box(Vector2(9.15, 6.02), Vector2.ONE, 0.33)
	else:
		_box(Vector2(0, -9.725), Vector2(3.34, 0.42), 3.02)
		_box(Vector2(-4.65, -8.94), Vector2(4.12, 1.80), 2.43)
		for z in LOBBY_SEATS:
			_booth(Vector2(7.1, z),fringe)
			_palm(Vector2(7.78, z + 2.16))
		_palm(Vector2(6.8, -8.75))
		_box(Vector2(6.1, 4.15), Vector2.ONE, 0.33)
		# Low enough to clean across: the deck and the luggage, not the thin hoops.
		_box(BELL_CART, BELL_CART_SIZE, 0.84)
		# Nothing to clean lies under the machine. It does not block the way or the view.
		keep_out.append(Rect2(DEMO_VAC-DEMO_VAC_SIZE*0.5,DEMO_VAC_SIZE).grow(0.12))

func _box(at: Vector2, size: Vector2, height: float, margin := MARGIN) -> void:
	# The hotel registers solid props at build time. This layer also
	# contains low walkable trim and deliberately wider paper exclusions.
	add_box(at,size,height,margin,false)

func _booth(at: Vector2, fringe: bool) -> void:
	var margin := 0.30 if fringe else MARGIN
	_box(at, Vector2(1.15, 2.70), 1.26, margin)
	_box(at + Vector2(-1.27, 0), Vector2(0.94, 0.94), 1.06, margin)
	if fringe:
		# Keep the sofa back and narrow slot behind the table closed. Both
		# exposed shoulders of the seat can now receive loose paper.
		keep_out.append(Rect2(at-Vector2(0.575,1.35),Vector2(3.0,2.70)).grow(margin))
		return
	# Avoid the narrow alley behind the sofa and both table/seat gaps.
	keep_out.append(Rect2(at - Vector2(1.74, 1.35), Vector2(4, 2.70)).grow(MARGIN))

func _palm(at: Vector2) -> void:
	_box(at, Vector2(0.65, 0.65), 1.47)
	keep_out.append(Rect2(at - Vector2.ONE, Vector2.ONE * 2.0))
