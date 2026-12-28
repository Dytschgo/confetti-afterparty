extends RefCounted
## The walkable component of the station landing. A shallow, reachable
## fringe may extend past it. An isolated strip behind glass may not.
## No player input, save state or random numbers affect this grid.
const Plan = preload("res://game/campaign/hall_plan.gd")
const Station = preload("res://game/scale/service_station.gd")
const Surface = preload("res://game/campaign/room_surface.gd")
const STEP := 0.40
const START := Vector2(0,8)
const LIMIT := 5
var _area: Surface
var _origin: Vector2i
var _width: int
var _height: int
var _open := PackedByteArray()
var _station := PackedInt32Array()
var _exit := PackedInt32Array()
var _landmark := Vector2.INF
var _route := PackedInt32Array()
var _prior_from := Vector2.INF
var _prior_goal := Vector2.INF
var _prior_waypoint := Vector2.INF

func _layout(area: Surface) -> int:
	_area = area
	_origin = Vector2i((area.floor_bounds.position/STEP).floor())-Vector2i.ONE
	var size := Vector2i((area.floor_bounds.end/STEP).ceil())-_origin+Vector2i(2,2)
	_width = size.x
	_height = size.y
	return _cell(START)

# Only the snapped landing can make setup fail. A cleared save needs
# that same sample, but will never ask for a route from it.
func validate_start(area: Surface) -> bool:
	var start := _layout(area)
	return start>=0 and _stand(_point(start))

func setup(area: Surface) -> bool:
	var start := _layout(area)
	_open.resize(_width*_height)
	for i in _open.size():
		var p := _point(i)
		if _stand(p):
			_open[i] = 1
	if start<0 or not _open[start]:
		return false
	_station = _flood(start)
	return true

func _cell(p: Vector2) -> int:
	var local := Vector2i((p/STEP).round())-_origin
	if local.x<0 or local.y<0 or local.x>=_width or local.y>=_height:
		return -1
	return local.x+_width*local.y

func _point(i: int) -> Vector2:
	return Vector2(i%_width+_origin.x,i/_width+_origin.y)*STEP

func _stand(p: Vector2) -> bool:
	if _area.bank_distance(p)<Plan.PLAYER_INSET or not Station.accessible(p,true):
		return false
	if Surface.touches_box(_area.furniture,p,Surface.PLAYER_RADIUS):
		return false
	if Plan.has_service(_area.hall) and p.distance_squared_to(Plan.service(_area.hall))<0.46*0.46:
		return false
	# Never rely on walking through the counter after it rises. Paper
	# covering it is still accessible from the perimeter before the lift.
	if _area.hall==Plan.WINTER and Plan.GARDEN_COUNTER.grow(Surface.PLAYER_RADIUS).has_point(p):
		return false
	if _area.hall in [Plan.EXPRESS,Plan.AURORA] and Plan.in_bay(_area.hall,p,0.9,1.32):
		return false
	return true

func _flood(start: int) -> PackedInt32Array:
	var queue := PackedInt32Array([start])
	var parent := PackedInt32Array()
	parent.resize(_open.size())
	parent.fill(-1)
	parent[start] = start
	var shifts := PackedInt32Array([-1,1,-_width,_width])
	var cursor := 0
	while cursor<queue.size():
		var at := queue[cursor]
		cursor += 1
		# The padding around the contour is always closed. Adjacent
		# samples are closer than the diameter of the walking body.
		for shift in shifts:
			var next := at+shift
			if _open[next] and parent[next]<0:
				parent[next] = at
				queue.append(next)
	return parent

## A point on the floor that can be reached from the station.
func walkable(p: Vector2) -> bool:
	var i := _cell(p)
	return i>=0 and _station[i]>=0

func bounds() -> Rect2:
	return _area.floor_bounds

# Underfoot points need no cone search. At a protected edge, require an
# actual unobstructed ray back to a reachable stance within two metres.
func stance(p: Vector2) -> int:
	var middle := _cell(p)
	if middle<0:
		return -1
	if _station[middle]>=0:
		return middle
	var center := Vector2i(middle%_width,middle/_width)
	for r in range(1,LIMIT+1):
		for y in range(maxi(0,center.y-r),mini(_height,center.y+r+1)):
			for x in range(maxi(0,center.x-r),mini(_width,center.x+r+1)):
				if absi(x-center.x)!=r and absi(y-center.y)!=r:
					continue
				var i := y*_width+x
				if _station[i]<0:
					continue
				var near := _point(i)
				if near.distance_squared_to(p)<=4.0 and _area.clear_sight(Vector3(near.x,1.64,near.y),Vector3(p.x,0.001,p.y)):
					return i
	return -1

# The goal is always a walk-up point, never the door buried in the wall.
# Use the same graph for the compass as for the reachable-paper mask.
func next_step(from: Vector2, station: bool) -> Vector2:
	var door := Plan.forward_door(_area.hall)
	var goal := START if station else Vector2(door.x,-8.8)
	if from.distance_squared_to(goal)<1.0:
		return Plan.COUNTER if station else Vector2(door.x,door.z)
	if not station and _exit.is_empty():
		var end := stance(goal)
		if end<0:
			return goal
		_exit = _flood(end)
	return _follow(from,goal,_station if station else _exit)

# A game cabinet can be across water or behind a wall. Keep one optional
# route at a time, rooted at its operator mark rather than the solid prop.
func next_landmark(from: Vector2, goal: Vector2) -> Vector2:
	if goal!=_landmark:
		var end := stance(goal)
		if end<0:
			return goal
		_landmark = goal
		_route = _flood(end)
	return _follow(from,goal,_route)

func _follow(from: Vector2, goal: Vector2, parents: PackedInt32Array) -> Vector2:
	if goal==_prior_goal and from.distance_squared_to(_prior_from)<0.04:
		return _prior_waypoint
	var index := stance(from)
	if index<0:
		return goal
	var best := _point(index)
	for step in 18:
		var next := parents[index]
		if next<0 or next==index:
			break
		var point := _point(next)
		if step>0 and not _walk_line(from,point):
			break
		best = point
		index = next
	_prior_goal = goal
	_prior_from = from
	_prior_waypoint = best
	return best

func _walk_line(a: Vector2, b: Vector2) -> bool:
	var steps := maxi(1,ceili(a.distance_to(b)/0.18))
	for i in range(1,steps):
		if not _stand(a.lerp(b,float(i)/steps)):
			return false
	return true
