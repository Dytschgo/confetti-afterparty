extends RefCounted
## One Q, one field transaction. The advertised multiplier is a budget in
## paper IDs, not permission to reach through shutters or invent a payout.
const Field = preload("res://game/scale/field.gd")
const Ride = preload("res://game/scale/ride_collector.gd")
const MAX_RADIUS := 8.0
const EXTRA := 2.4
var radius := 0.0
var reason := ""
var requested := 0
var taken := 0

func _start(field: Field, power: int, space: int, base: float) -> bool:
	radius = clampf(base, 0.0, MAX_RADIUS)
	requested = power
	taken = 0
	reason = "Aim at paper"
	field.taken.clear()
	field.dirty_prefix = 0
	if field.live_count == 0:
		reason = "Room clear"
		return false
	if space <= 0:
		reason = "Bag full"
		return false
	return power > 0 and radius > 0.0 and is_finite(base)

func pull(field: Field, eye: Vector3, direction: Vector3, power: int, space: int,
		base: float, reach: float, core := false) -> int:
	if not _start(field,power,space,base):
		return 0
	return _cast(field,eye,direction,space,reach,core)

# Use the same three inlets, interior contact and ground clearance as
# Ride.pull. Only a direct hit may spend a charge. Never try a second disc
# once one of the inlets has collected anything.
func rollers(field: Field, ride: Ride, power: int, space: int, base: float, core := false) -> int:
	if not _start(field,power,space,base) or not ride.mounted:
		return 0
	var point := ride.brush_center()
	var side := Vector2.RIGHT.rotated(-ride.yaw)
	for offset: float in Ride.INLETS:
		var inlet := point+side*offset
		var eye := Vector3(inlet.x,field.height(inlet)+Ride.BRUSH_LIFT,inlet.y)
		if _cast(field,eye,Vector3.DOWN,space,Ride.BRUSH_REACH,core)>0:
			return taken
	var extra := ride.interior_eye(field)
	if not extra.is_finite():
		return 0
	return _cast(field,extra,Vector3.DOWN,space,Ride.BRUSH_REACH,core,true)

func _cast(field: Field, eye: Vector3, direction: Vector3, space: int, reach: float, core: bool,
		guard_roller := false) -> int:
	if eye.z<field.open_min_z or not eye.is_finite() or not direction.is_finite() or not is_finite(reach):
		return 0
	var hit := field.aim(eye,direction,reach)
	if not hit.is_finite():
		return 0
	var limit := mini(requested,space)
	radius = _pressure(field,eye,Vector2(hit.x,hit.z),limit,guard_roller)
	# Reuse the normal pull, including the optional Room 101 core,
	# original ID span order, one pulse, and the renderer dirty prefix.
	taken = field.pull(eye,direction,limit,radius,reach,core,guard_roller)
	if taken>0:
		reason = ""
		if field.live_count==0:
			reason = "Room clear"
		elif taken < limit:
			reason = "Local limit"
		elif taken < requested:
			reason = "Bag full"
	return taken

# One bounded count in near-to-far rows, no sorting or per-ID arrays.
# Dense centres stop as soon as the original disc alone can pay for Q.
# If not, admit the smallest of three extra bands that can do so.
func _pressure(field: Field, eye: Vector3, target: Vector2, need: int, guard_roller := false) -> float:
	var outer := minf(MAX_RADIUS,radius+EXTRA)
	if outer==radius:
		return radius
	var a := lerpf(radius,outer,1.0/3.0)
	var b := lerpf(radius,outer,2.0/3.0)
	var r0 := radius*radius
	var r1 := a*a
	var r2 := b*b
	var r3 := outer*outer
	var count_a := 0
	var count_b := 0
	var count_c := 0
	var depth := field.pressure_depth(eye,target,outer,guard_roller)
	var centers := field.centers
	var links := field.links
	var paired := not links.is_empty()
	var z0 := maxi(roundi((field.open_min_z-field.min_z)/Field.PITCH),floori((target.y-outer-field.min_z)/Field.PITCH))
	var z1 := mini(field.rows-1,floori((target.y+outer-field.min_z)/Field.PITCH))
	var mid := floori((target.y-field.min_z)/Field.PITCH)
	for k in 2*maxi(mid-z0,z1-mid)+1:
		var z := mid+(k/2 if k%2==0 else -(k+1)/2)
		if z<z0 or z>z1:
			continue
		var row := z*field.cols
		var dz := field.cell_center(row).y-target.y
		var span := sqrt(maxf(0.0,r3-dz*dz))
		var left := maxi(0,floori((target.x-span-field.min_x)/Field.PITCH))
		var right := mini(field.cols-1,floori((target.x+span-field.min_x)/Field.PITCH))
		for c in range(row+left,row+right+1):
			var n := depth[c]
			if paired:
				var link := links[c]
				if link<0:
					continue
				if link>0:
					n+=depth[link-1]
			if n==0:
				continue
			var d := centers[c].distance_squared_to(target)
			if d<r0:
				need-=n
				if need<=0:
					return radius
			elif d<r1:
				count_a+=n
			elif d<r2:
				count_b+=n
			elif d<r3:
				count_c+=n
	if count_a>=need:
		return a
	if count_a+count_b>=need:
		return b
	# No need to animate an empty outer band.
	return outer if count_c else (b if count_b else (a if count_a else radius))
