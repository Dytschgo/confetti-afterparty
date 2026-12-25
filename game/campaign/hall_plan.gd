extends RefCounted
## Room-local metres, stable hall index (not the room number on the HUD).
## Props, player bounds, gateways and paper placement read the same anchors.
## The paper grid is an address space. A playable outline can have returns,
## closed sections and cut-outs within it. A gallery can extend beyond it.
const Identity = preload("res://game/campaign/venue_identity.gd")
const Surface = preload("res://game/campaign/room_surface.gd")
const Maps = preload("res://game/scale/maps/catalog.gd")
const HALF_X := 12.0
const HALF_Z := 10.0
const PLAYER_INSET := 0.55
const JAMB := HALF_X-PLAYER_INSET
const WALK_END := HALF_Z-PLAYER_INSET
const COUNTER := Vector2(0,10.17)
const LOUNGES := [-5.6,4.6]
const SEAT_X := 11.67
const SEAT_SCALE := 0.90
const TABLE_X := SEAT_X-1.27*SEAT_SCALE
const DESK_SCALE := 0.82
const SERVICE := Vector2(-1.14,6.40)
const PARK := Vector2(1.16,6.66)
# The Express keeps both beside the station, clear of the first view north.
# The boarding sign stands east, on the side of the Velvet Limited's arch.
const EXPRESS_PARK := Vector2(-3.55,8.0)
# The finale parks lengthwise at the south wall, beside the first view.
const AURORA_PARK := Vector2(-3.45,8.78)
const EXPRESS_SERVICE := Vector2(2.62,7.30)
const HOTEL_DOOR := Vector3(7.43,0,10.60)
const BACK_DOOR := Vector3(-7.43,0,10.60)
const GARDEN_ARCHES := [Vector2(-7.43,-10.52),Vector2(-3.71,10.52)]
const GARDEN_COUNTER := Rect2(-4.5,-0.9,2.8,1.8)
const MAIL_CHUTES := [Vector2(-12.41,-1.83),Vector2(12.41,1.83)]
const SHUTTERS := [0.0,-4.0]
const GUEST_KEYS := [Vector2(-2.6,2.4),Vector2(2.5,-0.4),Vector2(-1,-4.6),Vector2(3.1,-1),
	Vector2(-3,2.1),Vector2(1.4,-3.8),Vector2(4.4,2),Vector2(-4.8,-2.4),Vector2(2.8,4)]
const SUNRISE := 0
const WINTER := 1
const OCEAN := 2
const FOUNDRY := 6
const EXPRESS := Identity.EXPRESS-Identity.HOTEL_COUNT
const AURORA := Identity.FINAL-Identity.HOTEL_COUNT

static func forward_door(stage: int) -> Vector3:
	return Vector3(BACK_DOOR.x if stage==EXPRESS else 0.0,0,-BACK_DOOR.z)

static func park(stage: int) -> Vector2:
	return EXPRESS_PARK if stage==EXPRESS else AURORA_PARK if stage==AURORA else PARK

## True within so many metres beside and before the middle of the parked machine.
static func in_bay(stage: int, p: Vector2, beside: float, ahead: float) -> bool:
	var gap := (p-park(stage)).abs()
	return gap.x<ahead and gap.y<beside if stage==AURORA else gap.x<beside and gap.y<ahead

static func service(stage: int) -> Vector2:
	return EXPRESS_SERVICE if stage==EXPRESS else SERVICE

static func has_service(stage: int) -> bool:
	return stage+Identity.HOTEL_COUNT in Identity.SIDE

# Delay any spill beyond the playable grid until that venue's glazing and
# fixtures have been checked. Interior thinning works on every new floor.
static func window_tiles(stage: int) -> bool:
	return stage==SUNRISE

static func wall_distance(p: Vector2) -> float:
	return minf(HALF_X-absf(p.x),HALF_Z-absf(p.y))

# Build these volumes once per field, including on restore. All dimensions
# use the same scale and anchors as the rendered station and banquettes.
# A new footprint gets a new saved recipe before changing its outline.
static func surface(stage: int, mapped := false) -> Surface:
	var floor_area := Surface.new()
	floor_area.floor_bounds = Rect2(-HALF_X,-HALF_Z,2*HALF_X,2*HALF_Z)
	if mapped:
		Maps.configure(stage,floor_area)
	floor_area.add_box(COUNTER+Vector2(0,0.18)*DESK_SCALE,Vector2(2.30,1.0)*DESK_SCALE,1.47*DESK_SCALE,0.19)
	for side in [-1,1]:
		for z: float in LOUNGES:
			floor_area.add_box(Vector2(side*SEAT_X,z),Vector2(1.15,2.70)*SEAT_SCALE,1.26*SEAT_SCALE,0.0)
			# The circular brass rim has its own radial placement margin.
			# Inscribe the solid box so a ray brushing the corner stays valid.
			floor_area.add_box(Vector2(side*TABLE_X,z),Vector2.ONE*0.59,1.06*SEAT_SCALE,0.0,false)
	if has_service(stage):
		# Walking uses the round foot of the sign, as with the tables.
		floor_area.add_box(service(stage),Vector2.ONE*0.14,2.025,0.19,false)
	return floor_area

static func contains_player(stage: int, p: Vector2, floor_area: Surface = null) -> bool:
	if floor_area and Surface.touches_box(floor_area.furniture,p,Surface.PLAYER_RADIUS):
		return false
	if floor_area and floor_area.shaped():
		return floor_area.clearance(p)>=PLAYER_INSET
	if wall_distance(p)>=PLAYER_INSET:
		return true
	# Sunrise's east gallery is walkable through the two end bays only.
	var depth := absf(p.y)
	if stage!=SUNRISE or p.x<JAMB or p.x>18.8 or depth>9.85:
		return false
	if p.x<13.65:
		return depth>=7.96
	if absf(depth-3.275)<0.65:
		return p.x>=15.0 and p.x<=17.50
	return true

static func same_section(stage: int, source: Vector2, dest: Vector2) -> bool:
	if stage==FOUNDRY:
		for z: float in SHUTTERS:
			if (source.y<z)!=(dest.y<z):
				return false
	return true

# These machines sit in the scenery apron. Their projecting parts need
# clearance for the largest Low paper quad as well as its random jitter.
static func near_fixture(stage: int, p: Vector2) -> bool:
	if p.y>9.80 and p.y<11.40 and absf(p.x-HOTEL_DOOR.x)<2.20:
		return true
	if stage==WINTER:
		for arch: Vector2 in GARDEN_ARCHES:
			if absf(p.y-arch.y)<0.83 and absf(p.x-arch.x)<1.25:
				return true
	if stage==OCEAN:
		for chute: Vector2 in MAIL_CHUTES:
			if absf(p.x-chute.x)<0.73 and absf(p.y-chute.y)<0.92:
				return true
	return false
