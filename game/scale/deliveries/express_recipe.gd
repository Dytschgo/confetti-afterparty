extends "res://game/scale/deliveries/recipe.gd"
## One layer of paper per train on top of the drifts that lie there on arrival.
## The midnight train fills the main hall. The second one banks the west wing
## and the lane the Rail Collector runs. The mail train leaves a heap before
## each of its four wagon doors. Heights are in metres before the field scales
## them. Every layer fades out over a metre or more, so no train leaves a cut.
const HALL_X := 12.4
## Centres of the four wagon doors at Platform 1, and the distance between.
const DOORS := [-5.0,0.05,5.1,10.15]
const DOOR_PITCH := 5.05
## The mail heaps lie a little further in, clear of the lounge in the corner.
const HEAP := -5.2
const HEAP_PITCH := 4.47
## The field keeps the guest key under paper of its own from the start.
const KEY := Vector2(2.8,4)
const WEST := 1
const MAIL := 2

static func wagon(x: float) -> int:
	return clampi(floori((x-DOORS[0])/DOOR_PITCH+0.5),0,3)

static func heap(x: float) -> int:
	return clampi(floori((x-HEAP)/HEAP_PITCH+0.5),0,3)

func count() -> int:
	return 3

# Low where the player walks in and looks at the train, high along the wings.
func _drift(p: Vector2, across: float) -> float:
	var ripple := 0.05*sin(1.9*p.x+0.8*p.y)+0.04*cos(2.3*p.y-0.7*p.x)
	var hall := 0.22+0.56*smoothstep(1.4,8.5,across)
	var h := lerpf(hall,1.95 if p.x > 0.0 else 1.35,smoothstep(9.0,16.0,across))
	# The summit road is far from every track and gets no later load.
	h = lerpf(h,2.9,smoothstep(14.0,18.5,p.x)*smoothstep(1.5,7.0,p.y))
	# A walk swept clear from the arrival to the train shows whose floor it is.
	var walk := smoothstep(1.0,2.1,absf(p.x+0.35*sin(0.6*p.y)))
	walk = maxf(walk,maxf(smoothstep(5.6,6.8,p.y),smoothstep(-7.6,-8.6,p.y)))
	return (h+ripple*(1.0+h))*walk

func _layers(p: Vector2) -> Vector4:
	var across := absf(p.x)
	var h := Vector4(_drift(p,across),0,0,0)
	var free := smoothstep(1.2,2.7,p.distance_to(KEY))
	if across < 15.5 and p.y < 10.5:
		var inside := (1.0-smoothstep(9.0,15.0,across))*free
		var flank := smoothstep(0.8,6.4,across)
		var lumps := 0.92+0.08*sin(1.7*p.x+0.5)*cos(1.3*p.y)
		h.y = inside*lumps*(0.36+1.22*flank)*lerpf(1.18,0.86,clampf((p.y+10.0)/20.0,0.0,1.0))
		# One round heap before each mail wagon, low between two of them.
		var off := (p.x-HEAP)/HEAP_PITCH-heap(p.x)
		var pile := cos(clampf(off,-0.5,0.5)*PI)
		h.w = inside*lumps*(0.24+2.25*pile*(1.0-smoothstep(-6.0,9.0,p.y)))*smoothstep(-9.5,-6.5,p.x)
	if p.x < 9.0 and p.y < 10.5:
		var west := 1.0-smoothstep(-13.0,9.0,p.x)
		var lane := 1.0-smoothstep(2.6,6.4,absf(p.y+0.5))
		h.z = free*west*(0.34+1.95*lane+0.55*smoothstep(12.0,16.0,-p.x))
	return h

## Relative depth of all paper at p for the field, edge metres from the rail.
func relief(p: Vector2, edge: float) -> float:
	var h := _layers(p)
	return (0.03+0.97*smoothstep(0.5,3.0,edge))*(h.x+h.y+h.z+h.w)

func share(wave: int, p: Vector2) -> float:
	# Most of the wings and the summit road wait for no train at all.
	if p.y >= 10.5 or (p.x >= 9.0 if wave == WEST else absf(p.x) >= 15.0) or (wave == MAIL and p.x <= -9.5):
		return 0.0
	var h := _layers(p)
	return h[wave+1]/(h.x+h.y+h.z+h.w)

## On the open walk nothing lies before the trains: the field gives the last
## one what its rounding leaves over, or single pieces would mottle the floor.
func bare(p: Vector2) -> bool:
	return share(MAIL,p) > 0.0 and _layers(p).x < 0.004

func front(wave: int, p: Vector2) -> float:
	if wave == 0:
		# Each door opens a beat after the one before and throws south.
		return 0.19*wagon(p.x)+0.42*clampf((p.y+10.3)/20.6,0.0,1.0)
	if wave == WEST:
		return clampf((p.x+23.0)/32.0,0.0,1.0)
	# The player opens these from the far end towards the exit.
	var out := Vector2(p.x-HEAP-HEAP_PITCH*heap(p.x),p.y+10.3).length()/21.0
	return 0.25*(3-heap(p.x))+0.01+0.23*clampf(out,0.0,1.0)

func trigger(wave: int) -> float:
	return 0.05 if wave == 0 else 0.045
