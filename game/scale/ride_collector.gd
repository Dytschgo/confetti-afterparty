extends RefCounted
## C04 ride-on sweeper. One vehicle per room. The caller owns controls,
## camera, visuals, save cadence and transitions back to the walking rig.
## XZ metres, Godot yaw (zero looks north). Positive steering turns right.
const Field = preload("res://game/scale/field.gd")
const Tour = preload("res://game/scale/tour.gd")
const TOP_SPEED := 6.8
const REVERSE := 2.7
const ACCEL := 8.5
const BRAKING := 16.0
const WHEELBASE := 1.16
const TIRE_RADIUS := 0.23
const REACH := 1.85
const HALF_WIDTH := 0.57
const HALF_LENGTH := 0.96
const BRUSH := 0.89
const OUTER_INLET := 0.48
const INLETS := [0.0,-OUTER_INLET,OUTER_INLET]
const BRUSH_LIFT := 0.22
const BRUSH_REACH := 0.24

var pos := Vector2.ZERO
var yaw := 0.0
var speed := 0.0
var steering := 0.0
var wheel_angle := 0.0
var mounted := false
var blocked := false
var brake_light := false
var _allowed: Callable
var _cooldown := 0.0

# allowed(point) must exclude the station, walls, furniture and closed gates.
# It should use the room's player-centre bounds, not field.can_walk:
# this brush rides over paper using field.footing like the on-foot rig.
func setup(park: Vector2, heading: float, allowed: Callable) -> bool:
	if mounted or not allowed.is_valid():
		return false
	if not _fits(park,heading,allowed):
		return false
	pos = park
	yaw = heading
	_allowed = allowed
	_cooldown = 0.0
	wheel_angle = 0.0
	park()
	return true

func park() -> void:
	speed = 0.0
	steering = 0.0
	brake_light = false
	blocked = false

func _fits(center: Vector2, facing: float, allowed: Callable) -> bool:
	var nose := Vector2.UP.rotated(-facing) * HALF_LENGTH
	var side := nose.orthogonal() * (HALF_WIDTH / HALF_LENGTH)
	for p: Vector2 in [center,center+nose,center-nose]:
		if not allowed.call(p) or not allowed.call(p+side) or not allowed.call(p-side):
			return false
	return true

func _clear_step(point: Vector2) -> bool:
	if not _allowed.is_valid() or pos.distance_squared_to(point) > REACH * REACH:
		return false
	# A nearby seat on the other side of a divider cannot be mounted.
	for i in range(1,11):
		if not _allowed.call(pos.lerp(point,i*0.1)):
			return false
	return true

func can_board(player: Vector2) -> bool:
	return not mounted and _clear_step(player) and _fits(pos,yaw,_allowed)

func mount(player: Vector2) -> bool:
	if not can_board(player):
		return false
	mounted = true
	return true

# The dashboard and the V action consult the same clearance check.
func step_off_point() -> Vector2:
	if not mounted or absf(speed)>0.05:
		return Vector2.INF
	var nose := Vector2.UP.rotated(-yaw)
	var side := nose.orthogonal() * 1.03
	for delta: Vector2 in [-side,side,-nose*1.42,nose*1.42]:
		if _clear_step(pos+delta):
			return pos+delta
	return Vector2.INF

func dismount() -> Vector2:
	var step := step_off_point()
	if step.is_finite():
		mounted = false
		park()
	return step

func braking_point() -> Vector2:
	return pos + Vector2.UP.rotated(-yaw)*(speed*absf(speed)/(2.0*BRAKING))

func brush_center() -> Vector2:
	return pos + Vector2.UP.rotated(-yaw)*BRUSH

func _drive(dt: float, throttle: float, steer: float, brake: bool) -> void:
	# Reverse pedal brakes through zero before changing gear. Smooth steering
	# has a progressively smaller lock at speed, no rotation while parked.
	var target := clampf(throttle,-1,1) * (TOP_SPEED if throttle >= 0 else REVERSE)
	brake_light = brake or target*speed < 0
	var previous := speed
	var rate := BRAKING if brake_light else (ACCEL if target else 4.25)
	speed = move_toward(speed,0.0 if brake_light else target,rate*dt)
	var lock := lerpf(0.60,0.32,absf(speed)/TOP_SPEED)
	steering = move_toward(steering,clampf(steer,-1,1)*lock,3.6*dt)
	var travel := (previous+speed)*0.5*dt
	if travel == 0:
		return
	var turn := -travel*tan(steering)/WHEELBASE
	var next := pos + Vector2.UP.rotated(-yaw-turn*0.5)*travel
	if not _fits(next,yaw+turn,_allowed):
		blocked = true
		speed = 0.0
		brake_light = true
		return
	pos = next
	yaw = wrapf(yaw+turn,-PI,PI)
	wheel_angle = wrapf(wheel_angle+travel/TIRE_RADIUS,-PI,PI)

# Call once per physics tick while playing, never to catch up a paused menu.
# On a positive result consume field.taken immediately, before the next tick.
# The caller can reuse its own flow multiplier without an extra ledger debit.
func tick(delta: float, throttle: float, steer: float, brake: bool, suction: bool,
		field: Field, tour: Tour, chain := 0) -> int:
	if not mounted or delta <= 0 or not _allowed.is_valid():
		return 0
	var dt := minf(delta,0.10)
	var steps := ceili(dt*90.0)
	blocked = false
	for i in steps:
		_drive(dt/steps,throttle,steer,brake)
		if blocked:
			break
	_cooldown = maxf(0.0,_cooldown-dt)
	if not suction or _cooldown>0.000001 or tour.bin>=tour.capacity() or field.live_count<=0:
		return 0
	# Reject stale scene bindings before the destructive Field.pull call.
	if field.total!=tour.total() or field.seed_value!=tour.seed_value() or field.live_count+tour.removed!=tour.total():
		return 0
	_cooldown = tour.sweep_interval()
	var limit := mini(tour.capacity()-tour.bin,tour.power(chain)*3)
	var radius := minf(2.25,0.88+tour.radius()*0.44)
	var count := pull(field,limit,radius)
	if count>0:
		var accepted := tour.collect(count)
		assert(accepted)
	return count

# Integrated play calls tick with suction off. GrandTour._sweep owns the
# budget, cooldown, ledger, audio and presentation when using this entry.
func pull(field: Field, limit: int, radius: float) -> int:
	if not mounted or limit<=0 or radius<=0.0:
		return 0
	var point := brush_center()
	var side := Vector2.RIGHT.rotated(-yaw)
	# Three inlets share one budget. If the centre runs dry, try either edge.
	# At most one successful pull per tick keeps the live ID span list intact.
	for offset: float in INLETS:
		var inlet := point+side*offset
		var eye := Vector3(inlet.x,field.height(inlet)+BRUSH_LIFT,inlet.y)
		var count := field.pull(eye,Vector3.DOWN,limit,radius,BRUSH_REACH)
		if count>0:
			return count
	var extra := interior_eye(field)
	if not extra.is_finite():
		return 0
	return field.pull(extra,Vector3.DOWN,limit,radius,BRUSH_REACH,false,true)

# Shared by suction and a mounted Shockwave. An occupied but occluded
# primary inlet is not a miss. Only use paper in the physical opening.
func interior_eye(field: Field) -> Vector3:
	if not mounted or not field.live_count or not _allowed.is_valid():
		return Vector3.INF
	var point := brush_center()
	var side := Vector2.RIGHT.rotated(-yaw)
	for offset: float in INLETS:
		if field.height(point+side*offset)>0.0:
			return Vector3.INF
	var contact := _between_inlets(field,point,side)
	if not contact.is_finite():
		return Vector3.INF
	return Vector3(contact.x,field.height(contact)+BRUSH_LIFT,contact.y)

# Walk the 0.96 m roller segment through the XZ grid. A fixed set of extra
# rays would still miss diagonal slivers. Sample each positive chord at its
# midpoint, preferring the closest to centre, left first for symmetric ties.
func _between_inlets(field: Field, point: Vector2, side: Vector2) -> Vector2:
	var dx := Field.PITCH/absf(side.x) if absf(side.x)>0.0000001 else INF
	var dz := Field.PITCH/absf(side.y) if absf(side.y)>0.0000001 else INF
	var tx := _boundary(point.x-side.x*OUTER_INLET-field.min_x,side.x)
	var tz := _boundary(point.y-side.y*OUTER_INLET-field.min_z,side.y)
	var entry := 0.0
	var nearest := INF
	var result := Vector2.INF
	while entry<2.0*OUTER_INLET:
		var end := minf(minf(tx,tz),2.0*OUTER_INLET)
		var offset := (entry+end)*0.5-OUTER_INLET
		# Reject corner-only tangencies and float noise at exact grid crossings.
		if end-entry>0.00001 and absf(offset)<nearest-0.000001:
			# Scalar grid math retains double precision. Reject contacts
			# that would round into a different cell as a rendered Vector2.
			var x := point.x+side.x*offset
			var z := point.y+side.y*offset
			var sample := Vector2(x,z)
			var cell := field.grid_at(x,z)
			var column := field.visible_column(cell) if cell==field.grid_at(sample.x,sample.y) else -1
			if column>=0 and field.remaining[column]>0 and sample.y>=field.open_min_z \
					and _allowed.call(sample) and (not field.furnished or not Field._over_reservation(point,sample)):
				result=sample
				nearest=absf(offset)
		if tx<=end:
			tx+=dx
		if tz<=end:
			tz+=dz
		entry=end
	return result

static func _boundary(coord: float, direction: float) -> float:
	if absf(direction)<0.0000001:
		return INF
	var line := floori(coord/Field.PITCH)+int(direction>0.0)
	return maxf(0.0,(line*Field.PITCH-coord)/direction)
