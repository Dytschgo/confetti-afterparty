extends RefCounted
## One manual pull, including any relays, is still one Field pulse and one
## deposit. Temporary suction and pressure use gameplay seconds, so a menu
## freezes them. The floor itself remains reconstructible from its columns.
const Field = preload("res://game/scale/field.gd")
const Finish = Field.Finish
const Kit = preload("res://game/campaign/supplies.gd")
const GOLD_TIME := 2.25
const GOLD_PERCENT := 30
const RELEASE_TIME := 0.48
const RELAY_TIME := 0.46
const MAX_HOPS := 2
const HOP_REACH := 4.65
const SHOCK_LOOSE := 3.5
const HOLD := {Finish.FROST:0.24,Finish.DAMP:0.25,Finish.TIDE:0.30}
const GRIP := {Finish.FROST:0.57,Finish.DAMP:0.62,Finish.TIDE:0.48}
var field: Field
var kit: Kit
var clock := 0.0
var gold := 0.0
var rush := 0.0
var kind := Finish.PLAIN
var origin := Vector3.INF
var radius := 0.0
var limit := 0
var paths := PackedVector3Array()
var released := false
var started := false
var straining := false
var flash := 0.0
var far := false
var _pressed := Vector3.INF
var _pressure := 0.0
var _required := 0.0
var _press_kind := Finish.PLAIN
var _opened := -INF
var _relay_at := 0.0
var _pop_at := 0.0
var _shock := Vector3.INF
var _shock_radius := 0.0
var _loosened := 0.0
var _last_wave := 0

func _init(pile: Field, equipment: Kit) -> void:
	field = pile
	kit = equipment
	_last_wave = field.released

func tick(delta: float, held: bool) -> void:
	clock += delta
	gold = maxf(0.0,gold-delta)
	flash = maxf(0.0,flash-delta)
	rush = maxf(0.0,rush-delta)
	if field.released != _last_wave:
		_last_wave = field.released
		# Newly deposited paper has a fresh surface.
		_loosened = 0.0
		_reset_hold()
	if field.landing() and field.finishes.family in [Finish.DRAFT,Finish.TIDE,Finish.HEAT]:
		rush = 2.0
	if not held:
		_reset_hold()
	elif straining:
		_pressure = minf(_required,_pressure+delta)

func _reset_hold() -> void:
	_pressure = 0.0
	_required = 0.0
	_opened = -INF
	straining = false
	_press_kind = Finish.PLAIN
	_pressed = Vector3.INF

func pressure() -> float:
	return _pressure/_required if _required>0.0 else 0.0

func release_due(eye: Vector3, direction: Vector3, reach: float) -> bool:
	# Spend the loaded sheet immediately when the gauge fills, instead of
	# waiting a second motor interval. It cannot be fired into a new pile.
	if not straining or _pressure+0.00001<_required:
		return false
	var hit := field.aim(eye,direction,reach)
	if field.finish_at(hit)==_press_kind and _near(hit,_pressed,1.45):
		return true
	_reset_hold()
	return false

func opened(tag: int) -> bool:
	return _opened!=-INF and _press_kind==tag

func _begin(hit: Vector3, width: float) -> void:
	kind = field.finish_at(hit)
	origin = hit
	paths.clear()
	radius = width
	limit = 0
	started = false
	released = false
	far = false

func shock(hit: Vector3, width: float) -> void:
	# The paid cast already removed its own IDs. Leave the remaining
	# crust inside the actual blast easy to lift for a few seconds.
	_begin(hit,width)
	# The blast may have removed the very last piece at its centre.
	if kind==Finish.PLAIN and hit.is_finite():
		var c := field.column_at(hit.x,hit.z)
		if c>=0:
			kind = field.finishes.tags[c]
	_shock = hit
	_shock_radius = width
	_loosened = clock+SHOCK_LOOSE
	if straining and _near(hit,_pressed,width):
		kind = _press_kind
	_reset_hold()
	if Finish.stuck(kind):
		released = true
		flash = 0.26

static func _near(a: Vector3, b: Vector3, distance: float) -> bool:
	return Vector2(a.x-b.x,a.z-b.z).length_squared()<=distance*distance

func _adhesion(jet: bool) -> float:
	var same := _press_kind==kind and _near(origin,_pressed,1.45)
	var motor := kit.level("motor")+(0.5 if kit.half("motor") else 0.0)
	var pull := kit.level("pull") + (0.5 if kit.half("pull") else 0.0)
	var free := jet or kit.belt.overdriving() or (clock<_loosened and _near(origin,_shock,_shock_radius))
	if not same:
		_reset_hold()
		_press_kind = kind
		_pressed = origin
		_required = float(HOLD[kind])*maxf(0.25,1.0-motor*0.046-pull*0.026)
		started = true
	if _opened != -INF:
		return 1.32 if clock-_opened<RELEASE_TIME else 1.08
	if free or _pressure+0.00001>=_required:
		_opened = clock
		straining = false
		released = true
		flash = 0.30
		return 1.40 if free else 2.15
	straining = true
	# Always bring some paper in on contact, even at the weakest motor.
	# A stronger tool both loads faster and leaves less behind on that pull.
	return lerpf(GRIP[kind],1.0,clampf((motor+pull*0.8)/18.0,0.0,1.0))

## Preserve the ordinary ray exactly. Extended range only acquires an
## airborne column, never dry paper in front of it or a spent floor tile.
func air_aim(eye: Vector3, direction: Vector3, reach: float) -> Vector3:
	if not field.finishes.family in [Finish.ORBIT,Finish.HEAT,Finish.PRISM]:
		return Vector3.INF
	var extra := 1.65+kit.belt.radius_bonus()
	var hit := field.aim(eye,direction,reach+extra,true)
	if not hit.is_finite() or eye.distance_to(hit)<=reach:
		return Vector3.INF
	var tag := field.finish_at(hit)
	if tag==Finish.ORBIT or (tag==Finish.HEAT and kit.belt.radius_bonus()>0.0):
		return hit
	return Vector3.INF

func footprint(tag: int, width: float, jet: bool) -> float:
	match tag:
		Finish.ORBIT:
			return width+0.26+kit.belt.radius_bonus()*0.6
		Finish.HEAT:
			return width+0.14+kit.belt.radius_bonus()*0.55
		Finish.TIDE:
			return width+(0.75 if jet else 0.0)
	return width

func pull(eye: Vector3, direction: Vector3, power: int, space: int, width: float, reach: float,
		jet := false, jet_reach := 0.0) -> int:
	field.dirty_prefix = 0
	field.taken.clear()
	_begin(Vector3.INF,width)
	if mini(power,space)<=0 or width<=0.0 or field.live_count<=0:
		return 0
	var hit := field.aim(eye,direction,reach,true)
	var long := false
	if not hit.is_finite() and jet and jet_reach>reach:
		hit = field.aim(eye,direction,jet_reach,true)
		long = hit.is_finite() and eye.distance_to(hit)>reach
		if not long:
			hit = Vector3.INF
	if not hit.is_finite():
		hit = air_aim(eye,direction,reach)
	if not hit.is_finite():
		_reset_hold()
		return 0
	_begin(hit,width)
	far = long
	var factor := 1.0
	radius = footprint(kind,width,jet)
	if not Finish.stuck(kind):
		_reset_hold()
	match kind:
		Finish.DAMP,Finish.FROST,Finish.TIDE:
			factor = _adhesion(jet and kind==Finish.TIDE)
			if kind==Finish.TIDE and rush>0.0:
				factor *= 1.32
		Finish.GOLD:
			started = gold<=0.0
			gold = GOLD_TIME
		Finish.ORBIT:
			factor = 1.18 if kit.belt.radius_bonus()==0.0 else 1.55
		Finish.HEAT:
			factor = 1.30 + (0.32 if rush>0.0 else 0.0) + (0.25 if kit.belt.radius_bonus()>0.0 else 0.0)
		Finish.DRAFT:
			factor = 1.32 if rush>0.0 else 1.10
	if gold>0.0:
		factor *= 1.0+GOLD_PERCENT*0.01
	limit = mini(space,maxi(1,roundi(power*factor)))
	var before := field.pulse
	var n := field._take_disc(eye,hit,limit,radius,false)
	if n<=0:
		return 0
	if kind==Finish.ARC and clock>=_relay_at and space>n:
		n += _relay(eye,power,space-n)
		_relay_at = clock+RELAY_TIME
	elif kind==Finish.DRAFT and space>n:
		n += _wake(eye,power,space-n)
	if not paths.is_empty():
		field.last_hit = hit
		field.last_take = n
		field.dirty_prefix = 0
		field.pulse = before+1
		flash = 0.25
	elif not straining and kind!=Finish.PLAIN and clock>=_pop_at:
		flash = maxf(flash,0.18)
		_pop_at = clock+0.45
	return n

func _surface(eye: Vector3, p: Vector2) -> Vector3:
	if p.y<field.open_min_z:
		return Vector3.INF
	var c := field.column_at(p.x,p.y)
	if c<0 or field.remaining[c]<=0 or field._behind(eye,c):
		return Vector3.INF
	var tag := field.finishes.tags[c]
	if tag==Finish.PLAIN or (tag!=kind and field.finishes.family!=Finish.PRISM):
		return Vector3.INF
	return Vector3(p.x,field.remaining[c]*field.rise,p.y)

func _relay(eye: Vector3, power: int, space: int) -> int:
	var n := 0
	var start := origin
	var source := Finish.tile_at(Vector2(origin.x,origin.z))
	for hop in MAX_HOPS:
		var point := Vector3.INF
		var best := HOP_REACH*HOP_REACH
		for p in field.finishes.arc_sites:
			var d := Vector2(start.x,start.z).distance_squared_to(p)
			if d>=best or d<1.35 or Finish.tile_at(p)==source:
				continue
			var end := _surface(eye,p)
			if not end.is_finite():
				# The centre may already be clear. Look for a live edge of
				# this electrode before skipping to a more distant bank.
				for axis: Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
					var q := p+0.54*axis
					var distance := Vector2(start.x,start.z).distance_squared_to(q)
					if distance>=best:
						continue
					var edge := _surface(eye,q)
					if edge.is_finite() and not field.obstructed(start,edge):
						point = edge
						best = distance
				continue
			if not field.obstructed(start,end):
				point = end
				best = d
		if not point.is_finite():
			break
		var portion := mini(space-n,maxi(1,power/(3+hop)))
		var got := field._take_disc(eye,point,portion,minf(0.94,radius),false)
		if got<=0:
			break
		n += got
		paths.append(point)
		if n==space:
			break
		start = point
	return n

func _windrow(eye: Vector3, p: Vector2) -> Vector3:
	# The centre of a windrow can cross the swept platform walk. Follow
	# its live edge, staying inside the same marked strip.
	for x: float in [p.x,p.x-0.22,p.x+0.22,p.x-0.44,p.x+0.44,p.x-0.65,p.x+0.65]:
		var point := _surface(eye,Vector2(x,p.y))
		if point.is_finite() and not field.obstructed(origin,point):
			return point
	return Vector3.INF

func _wake(eye: Vector3, power: int, space: int) -> int:
	# Windrows lie along the rails. A fresh train reaches one bank farther.
	var n := 0
	var p := Vector2(origin.x,origin.z)
	var step := 1.0 if origin.z>eye.z else -1.0
	for i in (3 if rush>0.0 else 2):
		p.y += step*(radius*0.68 if i==0 else 0.85)
		var end := _windrow(eye,p)
		# Against a buffer stop, pick up the contiguous trail on the
		# other side of the nozzle. Never hop across a wall or a gap.
		if i==0 and not end.is_finite():
			step = -step
			p.y = origin.z + step*radius*0.68
			end = _windrow(eye,p)
		if not end.is_finite():
			break
		p.x = end.x
		var got := field._take_disc(eye,end,mini(space-n,maxi(1,power/5)),0.60,false)
		if got<=0:
			break
		n += got
		paths.append(end)
		if n==space:
			break
	return n
