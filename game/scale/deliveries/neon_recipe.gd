extends "res://game/scale/deliveries/recipe.gd"
## The Neon Arena's two encores. Each comes down one section at a time, a
## few bars of music apart, so the player chases the light over the floor.
## The first is rings: three round the middle of the crowd floor, one round
## each side wing and one behind the stage. The two wide rings come in
## halves, one from each cannon. The second is a big star, then the wings, the walk
## behind the stage, the spaces between the star's arms, and last its heart.
const BEAT := 0.47622 # neon.ogg plays at 126 beats a minute.
const CENTRE := Vector2(0,-0.4)
const RINGS := [2.9,5.8,8.7]
const BAND := 1.12
const HALL_X := 12.4
const FRONT_Z := -10.4
const BACK_Z := -10.9
const WING_Z := -0.45
const TIP := 9.2
const NOTCH := 4.1
const HEART := 2.7
const POINTS := 5
enum Kind { RING, HALF, POINT, SPACE, WEST, EAST, BACK, HEART }
## Every section in landing order: its kind and which one of that kind.
const FIGURES := [
	[[Kind.RING,0],[Kind.WEST,0],[Kind.HALF,0],[Kind.HALF,1],[Kind.EAST,0],[Kind.EAST,1],[Kind.BACK,0],[Kind.HALF,2],[Kind.HALF,3]],
	[[Kind.POINT,0],[Kind.WEST,0],[Kind.POINT,4],[Kind.POINT,2],[Kind.EAST,0],[Kind.EAST,1],[Kind.POINT,1],[Kind.POINT,3],
		[Kind.BACK,0],[Kind.BACK,1],[Kind.SPACE,4],[Kind.SPACE,1],[Kind.SPACE,3],[Kind.SPACE,0],[Kind.SPACE,2],[Kind.HEART,0]],
]
## Beats from one section to the next, and beats in which one lands.
const EVERY := [16,12]
const LANDS := 4.6
const FIGURE_SHARE := 0.36
const WING_SHARE := 0.36
const BACK_SHARE := 0.42

## Seconds from the first to the last landing.
static func length(wave: int) -> float:
	return ((FIGURES[wave].size()-1)*EVERY[wave]+LANDS)*BEAT

## When the first paper of a section lands.
static func start(wave: int, index: int) -> float:
	return index*EVERY[wave]*BEAT

func share(wave: int, p: Vector2) -> float:
	if p.y < BACK_Z and absf(p.x) <= HALL_X:
		return BACK_SHARE*smoothstep(0.0,0.8,BACK_Z-p.y)
	if absf(p.x) > HALL_X:
		return WING_SHARE*smoothstep(0.0,0.7,absf(p.x)-HALL_X)
	if p.y < FRONT_Z:
		return 0.0
	if wave == 1:
		return FIGURE_SHARE
	# The rings lie one step apart, so the nearest one is a division away.
	var r := p.distance_to(CENTRE)
	var gap := absf(r-clampf(roundf(r/RINGS[0]),1.0,3.0)*RINGS[0])
	return FIGURE_SHARE*(1.0-smoothstep(BAND*0.62,BAND,gap))

## Landing times worked out ahead, so that calling an encore costs no frame.
var _ready := {}
var _ready_wave := -1
var _next := 0

func front(wave: int, p: Vector2) -> float:
	if wave == _ready_wave:
		var known = _ready.get(p)
		if known != null:
			return known
	return _front(wave,p)

## Work out some of the next encore's landing times.
func prepare(field, count: int) -> void:
	var wave: int = field.released
	if wave >= field.waves:
		if not _ready.is_empty():
			_ready.clear()
			_ready_wave = -1
		return
	if wave != _ready_wave:
		_ready = {}
		_ready_wave = wave
		_next = 0
	var held: PackedInt32Array = field._held[wave]
	var stop := mini(field.cell_count,_next+20000)
	while _next < stop and count > 0:
		if held[_next]:
			var p: Vector2 = field.centers[_next]
			_ready[p] = _front(wave,p)
			count -= 1
		_next += 1

func _front(wave: int, p: Vector2) -> float:
	var q := p-CENTRE
	var index := section(wave,p)
	var run := 0.0
	match FIGURES[wave][index][0]:
		Kind.RING:
			# Both cannons draw at once, from the stage round to the door.
			run = absf(atan2(q.x,-q.y))/PI
		Kind.HALF:
			run = absf(atan2(q.x,-q.y))/PI
		Kind.POINT:
			run = (q.length()-HEART)/(TIP-HEART)
		Kind.SPACE:
			run = (q.length()-NOTCH)/9.0
		Kind.WEST, Kind.EAST:
			run = (absf(p.x)-HALL_X)/16.0
		Kind.BACK:
			run = (p.x+HALL_X)/(HALL_X*2.0) if wave == 0 else absf(p.x)/HALL_X
		Kind.HEART:
			run = q.length()/HEART
	return (start(wave,index)+clampf(run,0.0,1.0)*LANDS*BEAT)/length(wave)

func trigger(wave: int) -> float:
	return 0.07 if wave == 0 else 0.06

## Distance from the middle to the edge of the star in the direction of q.
static func star_edge(q: Vector2) -> float:
	var sector := TAU/POINTS
	var a := absf(wrapf(atan2(q.x,-q.y),-sector*0.5,sector*0.5))
	# The straight edge from the tip (a = 0) to the notch (a = half a sector).
	var tip := Vector2(TIP,0)
	var notch := Vector2.from_angle(sector*0.5)*NOTCH
	return tip.cross(notch)/Vector2.from_angle(a).cross(notch-tip)

## Which section of FIGURES the point belongs to, valid where share() is not 0.
static func section(wave: int, p: Vector2) -> int:
	var q := p-CENTRE
	var kind := Kind.RING
	var which := 0
	if absf(p.x) > HALL_X:
		kind = Kind.WEST if p.x < 0.0 else Kind.EAST
		# The wide east wing fills in two goes, far side first.
		which = int(p.x > 0.0 and p.y > WING_Z)
	elif p.y < BACK_Z:
		kind = Kind.BACK
		which = int(wave == 1 and p.x > 0.0)
	elif wave == 0:
		for i in RINGS.size():
			if absf(q.length()-RINGS[i]) < absf(q.length()-RINGS[which]):
				which = i
		if which:
			kind = Kind.HALF
			which = which*2-2+int(q.x >= seam(q.length()))
	elif q.length() < HEART:
		kind = Kind.HEART
	else:
		var turn := atan2(q.x,-q.y)/(TAU/POINTS)
		kind = Kind.POINT if q.length() < star_edge(q) else Kind.SPACE
		which = posmod(roundi(turn) if kind == Kind.POINT else floori(turn),POINTS)
	return _index(wave,kind,which)

## Where the two halves of a wide ring meet. A wavy line, so that the paper
## of the first half does not end in a straight wall.
static func seam(r: float) -> float:
	return 0.34*sin(r*5.3)+0.20*sin(r*12.7+1.0)+0.09*sin(r*31.0)

static func _index(wave: int, kind: int, which: int) -> int:
	for i in FIGURES[wave].size():
		if FIGURES[wave][i][0] == kind and FIGURES[wave][i][1] == which:
			return i
	return 0

## The outline of a section on the floor, for the light.
static func outline(wave: int, index: int) -> PackedVector2Array:
	var path := PackedVector2Array()
	var which: int = FIGURES[wave][index][1]
	var half := TAU/POINTS*0.5
	match FIGURES[wave][index][0]:
		Kind.RING, Kind.HEART:
			var r: float = RINGS[which] if FIGURES[wave][index][0] == Kind.RING else HEART
			for i in 65:
				path.append(CENTRE+Vector2(0,-r).rotated(TAU*i/64))
		Kind.HALF:
			for i in 41:
				path.append(CENTRE+Vector2(0,-RINGS[1+which/2]).rotated(PI*i/40*(1.0 if which%2 else -1.0)))
		Kind.POINT:
			for step: Array in [[-half,NOTCH],[0.0,TIP],[half,NOTCH]]:
				path.append(CENTRE+Vector2(0,-float(step[1])).rotated(which*half*2.0+float(step[0])))
		Kind.SPACE:
			for step: Array in [[0.0,TIP],[half,NOTCH],[half*2.0,TIP]]:
				path.append(CENTRE+Vector2(0,-float(step[1])).rotated(which*half*2.0+float(step[0])))
		Kind.BACK:
			for p: Vector2 in [Vector2(-9.4,-11.6),Vector2(-7.6,-14.6),Vector2(-4.0,-16.2),Vector2(4.0,-16.2),Vector2(7.6,-14.6),Vector2(9.4,-11.6)]:
				path.append(p)
			if wave == 1:
				# Half the walk, on the side of the cannon that fills it.
				var side := 1.0 if which else -1.0
				path = PackedVector2Array([Vector2(0.4*side,-11.6),Vector2(0.4*side,-16.2),Vector2(4.0*side,-16.2),
					Vector2(7.6*side,-14.6),Vector2(9.4*side,-11.6)])
		_:
			var west: bool = FIGURES[wave][index][0] == Kind.WEST
			var middle := Vector2(-18.0,-0.5) if west else Vector2(20.2,-0.45)
			var size := Vector2(4.5,2.55) if west else Vector2(6.0,4.25)
			if west:
				for i in 49:
					path.append(middle+Vector2(1.0 if west else -1.0,0).rotated(TAU*i/48)*size)
			else:
				# Half the wing, closed a little short of the other half.
				var way := 1.0 if which else -1.0
				for i in 25:
					path.append(middle+Vector2(cos(PI*i/24)*size.x,way*(0.2+sin(PI*i/24)*(size.y-0.2))))
				path.append(path[0])
	# Neighbours share an edge, so draw each a little inside its own.
	if FIGURES[wave][index][0] in [Kind.POINT,Kind.SPACE]:
		var middle := Vector2.ZERO
		for p in path:
			middle += p/path.size()
		for i in path.size():
			path[i] = path[i].move_toward(middle,0.45)
	return path

## Where the cannons aim for a section.
static func middle_of(wave: int, index: int) -> Vector2:
	var kind: int = FIGURES[wave][index][0]
	if kind in [Kind.RING,Kind.HEART]:
		return CENTRE
	if kind == Kind.SPACE:
		return CENTRE+Vector2(0,-7.6).rotated((FIGURES[wave][index][1]+0.5)*TAU/POINTS)
	var sum := Vector2.ZERO
	var path := outline(wave,index)
	for p in path:
		sum += p
	return sum/path.size()
