extends "res://game/scale/deliveries/recipe.gd"
## Two pours from the great crucible. The load runs down the brass channel in
## the middle of the floor and spreads away from it: the first mostly to the
## west, to the kilns, the second mostly to the east, to the lifting bay.
## The three layers below are the height of the paper in metres and shape the
## whole hall: what lies there on arrival, and what each pour adds. Nothing is
## poured over a seal or over the guest key, so a finished seal stays clear.
const SEALS := [Vector2(7.05,1.85),Vector2(-5.95,-1.85),Vector2(0.05,-6.45)]
const KEY := Vector2(4.4,2.0)
const ARRIVAL := Vector2(0,8)
const DOOR_Z := 10.6
## The channel: a slow bend from under the crucible to the sun in the paving.
const HEAD := Vector2(2.6,-7.0)
const TAIL_Z := 3.4
const PITCH_DOWN := 0.8     # share of the pour's time per metre along
const PITCH_OUT := 1.0      # and per metre away from the channel
const NOSE := 2.4           # metres of round front on the channel itself
const REACH := 37.0         # metres until the farthest corner is reached

static func channel_x(z: float) -> float:
	return 1.3+1.3*cos((z+7.0)*PI/10.4)

static func lane(p: Vector2) -> float:
	return absf(p.x-channel_x(clampf(p.y,HEAD.y,TAIL_Z)))

## Height in metres of the paper on arrival, of the first and of the second
## pour. Low in the middle and in front, so that the crucible, the press and the
## forge stand clear behind it; shoulders rise to the sides.
static func layers(p: Vector2) -> Vector3:
	var off := lane(p)
	var wide := absf(p.x)
	var near := p.distance_to(ARRIVAL)
	var h := 0.24+0.34*smoothstep(0.8,5.0,off)
	h += 0.75*smoothstep(6.8,11.0,wide)*smoothstep(8.5,3.0,p.y)
	h += 0.55*smoothstep(-9.0,-12.5,p.y)+0.45*smoothstep(12.5,17.0,wide)
	# Nothing is poured where bare is 0: on a seal, the key and the arrival.
	var bare := smoothstep(1.25,2.7,p.distance_to(KEY))*lerpf(0.25,1.0,smoothstep(1.2,4.6,near))
	for at: Vector2 in SEALS:
		var d := p.distance_to(at)
		if d < 3.0:
			h += 0.52*(exp(-0.55*d*d)-0.007)
			bare *= smoothstep(1.4,2.8,d)
	h *= 1.0+0.13*sin(1.7*p.x+0.6*p.y)*cos(1.3*p.y-0.4*p.x)
	h *= lerpf(0.45,1.0,smoothstep(1.0,4.0,near))
	# None in the recess of the door out, where it would stay as a last crumb.
	var recess := smoothstep(0.0,0.8,Vector2(maxf(0.0,wide-1.5),maxf(0.0,absf(p.y+DOOR_Z)-0.7)).length())
	# The brass channel lies open round its bend: it leads the eye from the sun in
	# the paving to the crucible.
	var bend := absf(p.y-0.3)-4.4
	h *= maxf(smoothstep(0.6,1.7,off),smoothstep(0.0,1.0,bend))
	h = maxf(0.0 if off < 0.6 else 0.01,h*recess)
	bare *= recess
	if bare <= 0.0:
		return Vector3(h,0,0)
	# Levees on both banks of the channel, then a long even slope outward. The
	# narrow walk behind the press would otherwise fill to the rail.
	var bank := off-2.3
	var load_height := 0.62+0.62*exp(-0.42*bank*bank)-0.36*exp(-2.2*off*off)
	load_height *= bare*lerpf(1.0,0.6,smoothstep(-10.5,-13.5,p.y))
	var wave := 1.15*off-0.55*p.y
	var east := smoothstep(-7.0,7.0,p.x)
	return Vector3(h,load_height*(1.0+0.16*sin(wave))*lerpf(1.24,0.62,east),
		load_height*(1.0+0.16*sin(wave+1.9))*lerpf(0.62,1.24,east))

# The field asks three times for every column. Keep the first answer.
const SPAN := 640
var _known := PackedVector3Array()

func _layers(p: Vector2) -> Vector3:
	var i := floori((p.y+26.0)*10.0)*SPAN+floori((p.x+32.0)*10.0)
	if _known.is_empty():
		_known.resize(SPAN*480)
	if i < 0 or i >= _known.size():
		return layers(p)
	if _known[i].x == 0.0:
		_known[i] = layers(p)
	return _known[i]

## Relative depth of all paper at p for the field, edge metres from the rail.
func relief(p: Vector2, edge: float) -> float:
	var h := _layers(p)
	return 0.03+smoothstep(0.38,2.3,edge)*(h.x+h.y+h.z)

func share(wave: int, p: Vector2) -> float:
	var h := _layers(p)
	return h[wave+1]/(h.x+h.y+h.z)

## The load swells out in tongues, round at the nose and never along a line.
## The second load finds the channel full and runs over at its far end first, by
## the sun, and then back towards the crucible.
## The same sums stand in ridge.gdshader, where the fresh paper glows.
const BACKWARD := 3.0       # metres the metal runs before the first paper

func front(wave: int, p: Vector2) -> float:
	return reached(wave,p)

static func reached(wave: int, p: Vector2) -> float:
	var along := clampf(p.y,HEAD.y,TAIL_Z)
	var off := Vector2(p.x-channel_x(along),p.y-along).length()
	var down := along-HEAD.y if wave == 0 else TAIL_Z-along
	var way := (0.0 if wave == 0 else BACKWARD)+PITCH_DOWN*down+PITCH_OUT*(sqrt(off*off+NOSE*NOSE)-NOSE)
	var tongue := 1.15*sin(0.62*p.x+1.3*sin(0.45*p.y))+0.55*sin(1.15*p.y-0.85*p.x)
	return clampf((way+tongue*smoothstep(0.5,5.0,way))/REACH,0.0,1.0)

## Each column fills in portions over this share of the pour: a slope, no wall.
const PORTIONS := 3
const SWELL := 0.05

func rise(wave: int, p: Vector2, k: int) -> float:
	return minf(1.0,front(wave,p)+SWELL*k/(PORTIONS-1.0))

func trigger(wave: int) -> float:
	return 0.09 if wave == 0 else 0.08
