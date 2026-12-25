extends RefCounted
## Floor geometry in local XZ metres. The floor's outer contour can be
## concave. Islands are solid interiors such as a kiosk or planting bed.
## A low fixture may block paper without blocking a view over its top.
const PLAYER_RADIUS := 0.28
const TILE := 3.2
var hall := -1
var landmarks: Dictionary = {}
var targets: Array[Vector3] = []
var _edge_bins := {}
var _edge_boxes: Array[Rect2] = []
var _island_boxes: Array[Rect2] = []
# The obstacles around one region, for thousands of small queries inside it.
var _region := Rect2()
var _region_boxes: Array[Rect2] = []
var floor_bounds: Rect2
var outline := PackedVector2Array()
var islands: Array[PackedVector2Array] = []
var keep_out: Array[Rect2] = []
var solids: Array[AABB] = []
var furniture: Array[Rect2] = []

func add_box(at: Vector2, size: Vector2, height: float, margin: float, blocks_walking := true) -> void:
	var base := at-size*0.5
	keep_out.append(Rect2(base,size).grow(margin))
	_region = Rect2()
	solids.append(AABB(Vector3(base.x,0,base.y),Vector3(size.x,height,size.y)))
	if blocks_walking:
		furniture.append(Rect2(base,size))

# Keep control faces and approaches visible even on a fully loaded floor.
# Lower the pile without granting, moving or pre-collecting any pieces.
func low_ceiling(point: Vector2, edge: float) -> float:
	return ceiling_near(keep_out,targets,point,edge)

static func ceiling_near(boxes: Array[Rect2], faces: Array[Vector3], point: Vector2, edge: float) -> float:
	var near := edge
	for box in boxes:
		var offset := (point-box.get_center()).abs()-box.size*0.5
		near = minf(near,maxf(offset.x,offset.y))
	for target in faces:
		near = minf(near,point.distance_to(Vector2(target.x,target.z))-1.05)
	return near

# Each local instrument is operated from its marked side. Its own face
# may be inside its collision box, so test the walk up to the operator,
# and the sight line only as far as the front of the cabinet.
func console_at(eye: Vector3, forward: Vector3) -> int:
	var here := Vector2(eye.x,eye.z)
	var express := hall == 8
	var max_reach := 3.65 if express else 2.65
	var min_dot := 0.50 if express else 0.68
	var stand_reach := 3.25 if express else 1.63
	for i in targets.size():
		var delta := targets[i]-eye
		if delta.length_squared()>max_reach*max_reach or forward.dot(delta.normalized())<min_dot:
			continue
		var stand: Vector2 = landmarks.get("site_%d"%i,Vector2.INF)
		if here.distance_squared_to(stand)>stand_reach*stand_reach or not same_area(here,stand):
			continue
		var to_front := targets[i].move_toward(eye,0.68)
		if clear_sight(eye,to_front):
			return i
	return -1

func approach_console(eye: Vector3, forward: Vector3) -> int:
	if hall != 8:
		return -1
	var here := Vector2(eye.x,eye.z)
	for i in targets.size():
		var delta := targets[i]-eye
		var d2 := delta.length_squared()
		if d2 <= 3.65*3.65 or d2 > 7.0*7.0 or forward.dot(delta.normalized()) < 0.72:
			continue
		var stand: Vector2 = landmarks.get("site_%d"%i,Vector2.INF)
		if not same_area(here,stand):
			continue
		var to_front := targets[i].move_toward(eye,0.68)
		if clear_sight(eye,to_front):
			return i
	return -1

static func touches_box(boxes: Array[Rect2], point: Vector2, radius: float) -> bool:
	for rect in boxes:
		if rect.grow(radius).has_point(point):
			return true
	return false

# Sweep the entire step against the player's radius. Motion along a face
# survives and a long step cannot jump across a narrow counter.
static func slide_boxes(boxes: Array[Rect2], from: Vector2, to: Vector2, axis: int, radius: float) -> Vector2:
	var cross_axis := 1-axis
	for rect in boxes:
		var area := rect.grow(radius)
		if from[cross_axis] < area.position[cross_axis] or from[cross_axis] >= area.end[cross_axis]:
			continue
		if from[axis] < area.position[axis] and to[axis] >= area.position[axis]:
			to[axis] = area.position[axis] - 0.001
		elif from[axis] >= area.end[axis] and to[axis] < area.end[axis]:
			to[axis] = area.end[axis] + 0.001
	return to

func slide_axis(from: Vector2, to: Vector2, axis: int) -> Vector2:
	return slide_boxes(furniture,from,to,axis,PLAYER_RADIUS)

func shaped() -> bool:
	return not outline.is_empty() or not islands.is_empty()

# The inspector, glasswork and rails can describe hundreds of segments.
# During a pull we only need edges within one tile of the start of each
# short ray. Include both sides of a grid line, even on cardinal beams.
func index_edges() -> void:
	_edge_bins.clear()
	_edge_boxes.clear()
	_region = Rect2()
	_island_boxes.clear()
	_index_loop(outline)
	for island in islands:
		_index_loop(island)
		var box := Rect2(island[0],Vector2.ZERO)
		for p in island:
			box = box.expand(p)
		_island_boxes.append(box.grow(0.001))

func _index_loop(loop: PackedVector2Array) -> void:
	for i in loop.size():
		var a := loop[i-1]
		var b := loop[i]
		var edge := Rect2(a,b-a).abs().grow(0.0001)
		_edge_boxes.append(edge)
		var low := Vector2i((edge.position/TILE).floor())-Vector2i.ONE
		var high := Vector2i((edge.end/TILE).floor())+Vector2i.ONE
		for x in range(low.x,high.x+1):
			for y in range(low.y,high.y+1):
				var key := Vector2i(x,y)
				if not _edge_bins.has(key):
					_edge_bins[key] = PackedVector2Array()
				_edge_bins[key].append(a)
				_edge_bins[key].append(b)

# Capped at one tile. Both the banking and the torn fringe reach full
# density within this distance. No change to the exact clearance query.
func bank_distance(p: Vector2) -> float:
	if _edge_bins.is_empty():
		return clearance(p)
	var lo := p-floor_bounds.position
	var hi := floor_bounds.end-p
	var d := minf(minf(lo.x,lo.y),minf(hi.x,hi.y))
	if d <= 0.0 or (not outline.is_empty() and not Geometry2D.is_point_in_polygon(p,outline)):
		return -INF
	for i in _island_boxes.size():
		if _island_boxes[i].has_point(p) and Geometry2D.is_point_in_polygon(p,islands[i]):
			return -INF
	var best := minf(TILE*TILE,d*d)
	var edges: PackedVector2Array = _edge_bins.get(Vector2i((p/TILE).floor()),PackedVector2Array())
	for i in range(0,edges.size(),2):
		var near := Geometry2D.get_closest_point_to_segment(p,edges[i],edges[i+1])
		best = minf(best,p.distance_squared_to(near))
	return sqrt(best)

# A single signed distance supplies walking clearance and the falloff of
# the paper border. Negative space is always outside the playable surface.
func clearance(p: Vector2) -> float:
	var lo := p-floor_bounds.position
	var hi := floor_bounds.end-p
	var d := minf(minf(lo.x,lo.y),minf(hi.x,hi.y))
	if d<=0.0:
		return d
	if not outline.is_empty():
		if not Geometry2D.is_point_in_polygon(p,outline):
			return -INF
		d = minf(d,_distance(p,outline))
	for island in islands:
		if Geometry2D.is_point_in_polygon(p,island):
			return -INF
		d = minf(d,_distance(p,island))
	return d

static func _distance(p: Vector2, loop: PackedVector2Array) -> float:
	var best := INF
	for i in loop.size():
		var q := Geometry2D.get_closest_point_to_segment(p,loop[i-1],loop[i])
		best = minf(best,p.distance_squared_to(q))
	return sqrt(best)

func open_floor(point: Vector2, margin := 0.0) -> bool:
	if not floor_bounds.has_point(point):
		return false
	if (shaped() or margin>0.0) and (bank_distance(point) if margin<TILE else clearance(point))<=margin:
		return false
	for rect in keep_out:
		if rect.has_point(point):
			return false
	return true

static func _crosses(a: Vector2, b: Vector2, loop: PackedVector2Array) -> bool:
	for i in loop.size():
		if Geometry2D.segment_intersects_segment(a,b,loop[i-1],loop[i])!=null:
			return true
	return false

# Endpoints alone miss a short cut across the inside of a bend, or a
# thin planting bed between two open tiles. Use the same test for walking,
# moving a displaced stack to a neighbour, and aiming the vacuum.
func same_area(a: Vector2, b: Vector2) -> bool:
	if not _edge_bins.is_empty():
		var steps := maxi(1,ceili(a.distance_to(b)/TILE))
		for step in steps:
			var start := a.lerp(b,float(step)/steps)
			var key := Vector2i((start/TILE).floor())
			if not _edge_bins.has(key):
				continue
			var edges: PackedVector2Array = _edge_bins[key]
			var end := a.lerp(b,float(step+1)/steps)
			for i in range(0,edges.size(),2):
				if Geometry2D.segment_intersects_segment(start,end,edges[i],edges[i+1])!=null:
					return false
		return true
	if _crosses(a,b,outline):
		return false
	for island in islands:
		if _crosses(a,b,island):
			return false
	return true

# Reject an entire brush cheaply before testing any individual column.
func near_obstacle(area: Rect2) -> bool:
	if shaped() and _edge_boxes.is_empty():
		return true
	if _region.has_area() and _region.encloses(area):
		for box in _region_boxes:
			if area.intersects(box,true):
				return true
		return false
	for edge in _edge_boxes:
		if area.intersects(edge,true):
			return true
	for rect in keep_out:
		if area.intersects(rect,true):
			return true
	return false

# Queries inside this region then skip every obstacle that lies outside it.
# The answers stay the same. Queries that reach further test all of them.
func focus(region: Rect2) -> void:
	_region_boxes.clear()
	for edge in _edge_boxes:
		if region.intersects(edge,true):
			_region_boxes.append(edge)
	for rect in keep_out:
		if region.intersects(rect,true):
			_region_boxes.append(rect)
	_region = region

func clear_sight(eye: Vector3, target: Vector3) -> bool:
	if shaped() and not same_area(Vector2(eye.x,eye.z),Vector2(target.x,target.z)):
		return false
	for solid in solids:
		if solid.intersects_segment(eye,target)!=null:
			return false
	return true

# A wide cast can touch tens of thousands of columns from the same eye.
# Discard distant fixtures once. Keep the exact contour and height tests
# for rays that might cross an edge or pass over a low console.
class BrushSight:
	var eye: Vector3
	var origin: Vector2
	var walls: Array[Rect2] = []
	var fixtures: Array[AABB] = []
	var same_area: Callable

	func clear(point: Vector2, height: float) -> bool:
		if not walls.is_empty():
			var path := Rect2(origin,point-origin).abs()
			for wall in walls:
				if path.intersects(wall,true):
					if not same_area.call(origin,point):
						return false
					break
		var peak := Vector3(point.x,height,point.y)
		for body in fixtures:
			if body.intersects_segment(eye,peak) != null:
				return false
		return true

func brush_sight(eye: Vector3, center: Vector2, radius: float) -> BrushSight:
	var sight := BrushSight.new()
	sight.eye = eye
	sight.origin = Vector2(eye.x,eye.z)
	sight.same_area = same_area
	var box := Rect2(center,Vector2.ZERO).grow(radius).expand(sight.origin)
	for body in solids:
		var face := Rect2(Vector2(body.position.x,body.position.z),Vector2(body.size.x,body.size.z))
		if face.intersects(box,true):
			sight.fixtures.append(body)
	for edge in _edge_boxes:
		if box.intersects(edge,true):
			sight.walls.append(edge)
	if shaped() and _edge_boxes.is_empty():
		sight.walls.append(box)
	return sight
