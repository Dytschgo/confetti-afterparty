extends RefCounted
## Keep each physical stack in reach without changing a single saved address.
## An obstructed column shares a neighbouring patch of floor with at most one
## other column. Both keep their own IDs, counters, dye, and accepted hit spans.
## Placements depend on the initial recipe, never the order of collection.
const Station = preload("res://game/scale/service_station.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
var floor_area: Plan.Surface
var valid := true
# 0 ordinary, -(host+1) displaced source, +(source+1) receiving patch.
var links := PackedInt32Array()
var displaced := PackedInt32Array()
var exposed := PackedByteArray()
var margin := 0.0
var inner := Rect2()
var edge_margin := 0.0
var windows := PackedInt32Array()
var _clear_half_size := Vector2.ZERO

static func blocked(stage: int, furnished: bool, p: Vector2, fringe := false, mapped := false) -> bool:
	# The shader clamps a scrap's centre to 112 mm inside the wall. Leave
	# the last 100 mm row clear so it never draws in an adjacent aim cell.
	var x := absf(p.x)
	if not mapped and (x > 11.90 or absf(p.y) > 9.90):
		return true
	# Doors on both facades and the frame of the outgoing gate. Keep
	# 200 mm inside the floor edge for the nearest brass sill.
	if p.y < -9.80 and p.y > -11.40 and absf(p.x-Plan.forward_door(stage).x) < 2.20:
		return true
	if p.y > 9.80 and p.y < 11.40 and absf(p.x-Plan.BACK_DOOR.x) < 2.20:
		return true
	if fringe and stage!=Plan.SUNRISE and Plan.near_fixture(stage,p):
		return true
	# Include the projecting worktop, old recessed tread, and palm bases.
	if p.y<11.32 and ((p.y > 9.63 and x < 1.15) or (furnished and p.y > 9.04 and x < 1.67)):
		return true
	if furnished and x<12.42:
		for z: float in Station.LOUNGES:
			if x > 9.78 and absf(p.y-z) < 1.41 and (not fringe or Station.booth_clearance(p,z)<Station.BOOTH_MARGIN):
				return true
	if Plan.has_service(stage) and p.distance_squared_to(Plan.service(stage)) < 0.36*0.36:
		return true
	if (stage==Plan.EXPRESS or (mapped and stage==Plan.AURORA)) and Plan.in_bay(stage,p,0.78,1.34):
		return true
	if stage==Plan.FOUNDRY and x>11.67:
		for z: float in Plan.SHUTTERS:
			if absf(p.y-z)<0.44:
				return true
	return false

# Leave tongues of paper between scuffed patches of tile. The bias varies
# along the wall and the cell noise breaks up the outlines of each patch.
# Move complete stacks inland so every piece still has its original ID.
func _wall_gap(p: Vector2, phase: float, c: int, seed_value: int) -> bool:
	var edge := floor_area.clearance(p) if floor_area and floor_area.shaped() else Plan.wall_distance(p)
	return gap_at(p,phase,c,seed_value,edge)

static func gap_at(p: Vector2, phase: float, c: int, seed_value: int, edge: float) -> bool:
	if edge>1.65:
		return false
	var swell := sin(2.07*p.x-1.91*p.y+phase)*cos(0.89*p.x+1.17*p.y)
	var chop := sin(5.17*p.y+5.41*p.x-phase+1.9*swell)
	var depth := 0.76+0.63*swell+0.32*chop+0.10*cos(11.3*p.x+10.6*p.y)
	var density := 0.055+0.945*smoothstep(depth-0.66,depth+0.42,edge)
	var h := posmod(c*197+c*c*37+seed_value*71,104729)
	return h >= roundi(density*104729)

# The window tiles continue to x = 13. A few low stacks from the old
# perimeter row can rest on the unused strip. Keep a clear route around
# both ends of every booth, the gallery thresholds and the corner posts.
static func _window_spill(p: Vector2, c: int, phase: float, seed_value: int) -> float:
	if absf(p.x)<11.90 or absf(p.y)>9.10 or (p.x>0 and absf(p.y)>7.40):
		return 0.0
	for z: float in Station.LOUNGES:
		if absf(p.y-z)<1.58:
			return 0.0
	var fan := sin(3.1*p.y+phase+signf(p.x))*0.5+0.5
	var h := posmod(c*13397+c*c*37+seed_value*71,104729)
	if h>104729*(0.10+fan*0.72):
		return 0.0
	var t := posmod(c*2417+c*c*307+seed_value*433,8191)/8191.0
	return signf(p.x)*(12.06+0.37*t*(0.6+0.4*fan))

func arrange(stage: int, furnished: bool, points: PackedVector2Array, first: PackedInt32Array,
		width: int, pitch: float, fringe := false, seed_value := 0, loose_walls := false) -> void:
	# The side strips and window bays use edge_margin. Inside the strips,
	# bound the empty space between displaced stacks at opposite ends.
	_clear_half_size = Vector2(9.0-pitch,8.50-pitch) if loose_walls else Vector2.ZERO
	links.resize(points.size())
	exposed.resize(points.size())
	if floor_area and floor_area.hall>=0:
		# The mapped recipe removes every solid and fringe gap before ID
		# allocation. Each live column is already its own physical host.
		return
	var covered := PackedInt32Array()
	var empty := PackedInt32Array()
	var phase := posmod(seed_value,1009)*TAU/1009.0
	var spill := loose_walls and Plan.window_tiles(stage)
	for c in points.size():
		if spill and first[c+1]>first[c] and absf(points[c].x)>11.9:
			var side := _window_spill(points[c],c,phase,seed_value)
			if side!=0.0:
				windows.append(c)
				links[c]=-1
				points[c]=Vector2(side,points[c].y)
				continue
		if fringe and first[c+1]==first[c] and absf(points[c].x)>=9.85:
			empty.append(c)
		elif first[c+1]>first[c] and (blocked(stage,furnished,points[c],fringe) \
				or (floor_area and not floor_area.open_floor(points[c])) \
				or (loose_walls and _wall_gap(points[c],phase,c,seed_value))):
			links[c]=-1
			covered.append(c)
	for c in covered:
		var slot := _free(c,stage,width,points,first)
		# Each contact zone has a larger open apron. Never erase a stack
		# even if a future layout accidentally removes all its neighbours.
		if slot < 0:
			links[c]=0
			valid = false
			push_error("Missing paper apron at "+str(points[c]))
			continue
		_move(c,slot,width,pitch,points)
	if fringe:
		_scatter(stage,empty,points,first,width,pitch,seed_value)
	for c in windows:
		links[c]=0
		exposed[c]=1
		edge_margin=maxf(edge_margin,absf(points[c].x)-11.95+pitch)

func _move(c: int, slot: int, width: int, pitch: float, points: PackedVector2Array) -> void:
	displaced.append(c)
	exposed[c] = 1
	exposed[slot] = 1
	# The vacated column used to shelter the edges of its neighbours.
	for step: int in [-width,width,-1,1]:
		var i := c+step
		if i>=0 and i<points.size() and abs(i%width-c%width)<=1:
			exposed[i] = 1
	var dest:=points[slot]
	var distance:=points[c].distance_to(dest)+pitch
	if absf(dest.x)>9.0 or absf(dest.y)>8.50:
		edge_margin=maxf(distance,edge_margin)
	else:
		if _clear_half_size.y>0.0:
			_clear_half_size.y=minf(_clear_half_size.y,absf(dest.y)-pitch)
		inner=Rect2(dest,Vector2.ZERO) if margin==0.0 else inner.expand(dest)
		margin=maxf(distance,margin)
	links[slot]=c+1
	links[c]=-slot-1
	points[c]=dest

# Reflect a few whole columns across the nearest edge of the old rectangle.
# Each source has a unique destination. A scalloped probability band leaves
# clumps, gaps and isolated flecks on both sides of the former straight line.
# Read first[] only, so a half-swept save can never rearrange its survivors.
func _scatter(stage: int, empty: PackedInt32Array, points: PackedVector2Array, first: PackedInt32Array,
		width: int, pitch: float, seed_value: int) -> void:
	var phase := posmod(seed_value,1009)*TAU/1009.0
	for slot in empty:
		var p := points[slot]
		if links[slot] or absf(p.x)>11.90 or Station.reserved(p,true):
			continue
		if stage!=Plan.SUNRISE and blocked(stage,true,p,true):
			continue
		if floor_area and not floor_area.open_floor(p,Station.BOOTH_MARGIN):
			continue
		for z: float in Station.LOUNGES:
			if absf(p.y-z)>=1.46:
				continue
			var dx := absf(p.x)-9.8
			var dz := 1.5-absf(p.y-z)
			var length := roundi(2.0*minf(dx,dz)/pitch)
			var step := -int(signf(p.x)) if dx<dz else width*int(signf(p.y-z))
			var c := slot+length*step
			if c<0 or c>=points.size() or links[c] or first[c]==first[c+1]:
				continue
			if not _same_section(stage,points[c],p):
				continue
			var ripple := sin(8.1*p.x+4.2*p.y+phase)*cos(7.5*p.y-2.1*p.x)
			var density := 0.55+0.34*ripple-0.42*minf(dx,dz)
			var hash_value := posmod(slot*197+slot*slot*37+seed_value*71,1009)
			if hash_value<density*1009:
				_move(c,slot,width,pitch,points)

func _same_section(stage: int, source: Vector2, dest: Vector2) -> bool:
	if not Plan.same_section(stage,source,dest):
		return false
	return not floor_area or not floor_area.shaped() or floor_area.same_area(source,dest)

# Search outward in deterministic rings, without wrapping into a neighbouring
# row or moving anything through an optional Foundry shutter.
func _free(c:int,stage:int,w:int,points:PackedVector2Array,first:PackedInt32Array) -> int:
	var x:=c%w
	var row:=c/w
	for r in range(1,25):
		for z in range(maxi(row-r,0),mini(row+r+1,points.size()/w)):
			var step:=1 if abs(z-row)==r else r*2
			for i in range(x-r,x+r+1,step):
				if i<0 or i>=w:
					continue
				var h:=z*w+i
				if links[h]!=0 or first[h]==first[h+1]:
					continue
				var p:=points[h]
				if not _same_section(stage,points[c],p):
					continue
				if stage==4 and p.distance_squared_to(Vector2(0,5.65))<0.65*0.65:
					continue
				if stage==8 and absf(p.x)<0.34:
					continue
				return h
	return -1

# Expand only the candidate scan. Hit tests and collection still use the
# exact original brush radius, reach, and current physical surface.
func padding(p: Vector2,r:float) -> float:
	# A full cell of clearance also covers the central hit on a tiny brush.
	if _clear_half_size.y>0.0 and absf(p.x)+r<_clear_half_size.x and absf(p.y)+r<_clear_half_size.y:
		return 0.0
	var extra:=edge_margin if absf(p.x)+r>=9 or absf(p.y)+r>=8.5 else 0.0
	if margin>extra and inner.grow(r+0.001).has_point(p):
		extra=margin
	return extra
