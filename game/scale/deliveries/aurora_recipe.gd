extends "res://game/scale/deliveries/recipe.gd"
## The sky comes down twice. The first curtain of light walks across the whole
## floor and lays its paper in long folds under its hem. The second one falls
## as three columns of light, and each opens in a ring when somebody steps in.
## What lies there on arrival is low between the door, the palace and the
## Works, so the first look finds the stairs, the bare ice and the great door.
## Heights are in metres.
const ACROSS := Vector2(0.92,0.392)
const SPAN := Vector2(-32.4,30.0)
## Where the three columns stand, in the order they light up.
const COLUMNS := [Vector2(23.0,-3.6),Vector2(2.9,2.2),Vector2(-15.2,-14.2)]
## A ring has reached the last of its paper at this distance.
const RING := 15.0
const RING_SHARE := 0.92
## Thirty-five and sixty-five million swept are steps of the northern light.
## Five million then still lie on the floor, so nobody has to hunt the last
## scraps for the next curtain (verify/focused/aurora_sky.gd checks both).
const LEFT := 0.0502
const KEY := Vector2(1.4,-3.8)
const TILE := 0.8
const STEP := 0.2
## Bare ice from the door past the compass rose to the Works and the palace.
const PATH := [Vector2(-9.2,10.4),Vector2(-6.6,4.4),Vector2(-1.0,1.6),Vector2(0,-9.8)]
const BRANCH := [Vector2(-6.6,4.4),Vector2(-9.4,-7.0),Vector2(-15.6,-13.6)]

func count() -> int:
	return 2

## Height of the tallest bank, all layers together.
func crest() -> float:
	return 3.3

## How far the hem runs ahead of a straight line, u metres along the curtain.
static func hem(u: float) -> float:
	return 1.15*sin(0.36*u)+0.45*sin(0.91*u)

## Metres along the crossing, from the side where the curtain comes down.
static func run(p: Vector2) -> float:
	return p.dot(ACROSS)-hem(p.dot(ACROSS.orthogonal()))

## The column of light whose ring lays the paper at p.
static func column(p: Vector2) -> int:
	var best := 0
	for i in range(1,COLUMNS.size()):
		if p.distance_squared_to(COLUMNS[i]) < p.distance_squared_to(COLUMNS[best]):
			best = i
	return best

static func _off(p: Vector2, line: Array) -> float:
	var best := INF
	for i in range(1,line.size()):
		best = minf(best,p.distance_to(Geometry2D.get_closest_point_to_segment(p,line[i-1],line[i])))
	return best

# Metres from the bare way, with a soft edge.
static func _beside(p: Vector2) -> float:
	return minf(_off(p,PATH),_off(p,BRANCH))+0.35*sin(p.x*1.1)*cos(p.y*0.9)

# Wind drifts: hardly a step high before the palace, high banks in the east,
# behind the Works and in the far south-west corner.
func _drift(p: Vector2) -> float:
	var ripple := 0.5+0.28*sin(0.9*p.x+0.5*p.y+1.1*sin(0.31*p.y))+0.22*cos(1.3*p.y-0.7*p.x+1.7*sin(0.23*p.x+0.41*p.y))
	var h := 0.24+0.42*ripple
	var far := maxf(smoothstep(6.5,15.0,p.x),smoothstep(-17.0,-25.0,p.y)*smoothstep(-13.0,-5.0,p.x))
	far = maxf(far,smoothstep(-15.5,-20.0,p.x)*smoothstep(-6.0,0.0,p.y))
	h = lerpf(h,1.05+1.0*ripple,far)
	h *= smoothstep(0.9,3.6,_beside(p))
	# The buried key lies under a little hill of its own.
	return maxf(h,0.62*(1.0-smoothstep(0.7,2.2,p.distance_to(KEY))))

func _layers(p: Vector2) -> Vector3:
	var free := smoothstep(1.2,3.0,p.distance_to(KEY))
	var fold := 0.62+0.38*sin(run(p)*1.55)
	var off := p.distance_to(COLUMNS[column(p)])
	# Rings round each column, low where the player stands and at the seams.
	var ring := (0.60+0.40*cos((off-3.4)*1.85))*smoothstep(0.4,3.2,off)*(1.0-0.55*smoothstep(7.0,RING,off))
	# The first curtain alone covers the bare way, so that nothing lies there
	# on arrival: two shares of one column always leave a scrap behind.
	ring *= smoothstep(0.9,2.4,_beside(p))
	return Vector3(_drift(p),1.09106*fold*free,1.77222*ring*free)

## Depth of all paper at p for the field, edge metres from the rail.
func relief(p: Vector2, edge: float) -> float:
	var h := _layers(p)
	return (0.02+0.98*smoothstep(0.35,2.4,edge))*(h.x+h.y+h.z)

func share(wave: int, p: Vector2) -> float:
	var h := _layers(p)
	return h[wave+1]/maxf(0.0001,h.x+h.y+h.z)

func front(wave: int, p: Vector2) -> float:
	# A tile of paper lands in a few drops and its neighbours at other moments,
	# which spreads the work of rebuilding the floor over all frames.
	var tile := (p/TILE).floor()
	var offset := fposmod(tile.x*0.618+tile.y*0.382,1.0)*STEP
	if wave == 1:
		var i := column(p)
		var r := floorf((p.distance_to(COLUMNS[i])+offset)/STEP)*STEP
		return (i+0.02+(RING_SHARE-0.02)*clampf(r/RING,0.0,1.0))/COLUMNS.size()
	var s := floorf((run(p)+offset)/STEP)*STEP
	return clampf((s-SPAN.x)/(SPAN.y-SPAN.x),0.0,1.0)

func trigger(_wave: int) -> float:
	return LEFT
