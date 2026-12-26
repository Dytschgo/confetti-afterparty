extends "res://game/scale/deliveries/recipe.gd"
## The pavilion's floor is a clock. Paper lies in three layers: the drifts on
## arrival, the two inner orbits of the first strike, and the rim and the outer
## orbit of the second. Heights are in metres before the field scales them.
## All layers share one rim slope, so a share never depends on the edge.
const ORBITS := [3.0,6.2,9.4]
const HALF := [1.35,1.5,1.3]
## The piers begin here. The outer orbit crosses them.
const PIER := 12.6
const CREST := [1.35,1.7,1.0]
## The gold stars start the clock, so nothing ever falls on them again.
const STARS := Vector2(0,5.65)
## The field keeps the guest key under paper of its own from the start.
const KEY := Vector2(-3,2.1)
## Where the west door lets the player in, and the foot of the onward door.
const ARRIVAL := Vector2(-8.76,9.3)
const DOOR := Vector2(1.6,-10.5)
## Share of the hall still lying when the clock strikes: IIII at a third
## cleaned, VIII at two thirds. verify/focused/orbital_strikes.gd checks both.
const TRIGGERS := [0.0924,0.0395]

func count() -> int:
	return 2

## Smooth 0 to 1 cross-section of one orbit.
static func band(orbit: int, r: float) -> float:
	return 1.0-smoothstep(0.22,1.0,absf(r-ORBITS[orbit])/HALF[orbit])

## Turn of the dial at p: 0 at the north door, clockwise to 1.
static func turn(p: Vector2) -> float:
	return fposmod(atan2(p.x,-p.y),TAU)/TAU

## Which ring of the four p belongs to, or -1.
static func ring_at(p: Vector2) -> int:
	if absf(p.x) >= PIER:
		return 3
	var r := p.length()
	for i in 3:
		if absf(r-ORBITS[i]) < HALF[i]:
			return i
	return -1

# Loose drifts in the shape of a two-armed galaxy, low in front of the player.
func _drift(p: Vector2, r: float) -> float:
	if absf(p.x) >= PIER:
		return 0.75+0.14*sin(p.x*1.1+p.y*0.7)
	var arm := 0.5+0.5*cos(2.0*(atan2(p.x,-p.y)-0.34*r)-1.15)
	var bank := smoothstep(0.18,0.95,arm)*smoothstep(3.4,8.8,r)
	bank *= smoothstep(1.7,5.2,absf(p.x)+0.16*minf(p.y,0.0))
	# Whoever comes in by the west door looks across here at the clock and the
	# door below it. What would stand on that line lies at the sides instead.
	var way := Geometry2D.get_closest_point_to_segment(p,ARRIVAL,DOOR)
	var open := smoothstep(2.6,5.4,p.distance_to(way)+0.14*(ARRIVAL.y-way.y))
	bank *= lerpf(0.06,1.0,open)*lerpf(1.0,0.25,smoothstep(4.5,8.0,p.y)*smoothstep(11.0,8.0,absf(p.x)))
	bank *= 1.0+0.12*smoothstep(6.5,12.0,absf(p.x))
	var ripple := 0.05*sin(2.3*p.x+1.1*p.y)+0.04*cos(2.9*p.y-0.8*p.x)
	# The dial and its hands lie open: the floor is a clock from the first look.
	return (0.24+ripple)*smoothstep(2.5,3.6,r)+1.4*bank

func _strike(wave: int, p: Vector2, r: float) -> float:
	var ring := ring_at(p)
	if ring < 0 or ring/2 != wave:
		return 0.0
	var free := smoothstep(1.0,1.7,p.distance_to(STARS))*smoothstep(1.2,1.8,p.distance_to(KEY))
	var lumps := 0.90+0.10*sin(p.x*1.9+0.6)*cos(p.y*1.7)
	if ring == 3:
		return 1.75*lumps*smoothstep(PIER,PIER+1.4,absf(p.x))
	return CREST[ring]*band(ring,r)*lumps*free

## Replaces the older halls' hills. edge is the distance to the nearest rim.
func relief(p: Vector2, edge: float) -> float:
	var r := p.length()
	var rim := 0.03+0.97*smoothstep(0.6,2.2,edge)
	return rim*(_drift(p,r)+_strike(0,p,r)+_strike(1,p,r))

func share(wave: int, p: Vector2) -> float:
	var r := p.length()
	var coming := _strike(wave,p,r)
	# No spot belongs to both strikes, so the drift is all that lies below.
	return coming/(_drift(p,r)+coming) if coming > 0.0 else 0.0

## At four the paper follows the clock's hand once round each ring. At eight it
## comes down both sides of the rim at once and closes in the south, then runs
## in from the far ends of the piers.
func front(_wave: int, p: Vector2) -> float:
	var ring := ring_at(p)
	if ring < 0:
		return 0.5
	if ring == 3:
		return 0.5+0.42*clampf((29.5-absf(p.x))/16.9,0.0,1.0)
	var across: float = absf(p.length()-ORBITS[ring])/HALF[ring]
	var way := 1.0-absf(1.0-2.0*turn(p)) if ring == 2 else turn(p)
	return (0.5 if ring == 1 else 0.0)+0.5*(0.86*way+0.04*across)

## Paper piles up in portions behind the hand: a long slope, not a wall. Where
## the round begins it also runs out a little against the hand.
const PORTIONS := 7
const TRAIL := 0.05
const RUNOUT := 0.17

func rise(wave: int, p: Vector2, k: int) -> float:
	var at := front(wave,p)
	var ring := ring_at(p)
	if ring == 0 or ring == 1:
		var early := (turn(p)-1.0+RUNOUT)/RUNOUT-(k+0.5)/PORTIONS
		if early > 0.0:
			return (0.5 if ring == 1 else 0.0)+0.05*(1.0-early)
	return minf(1.0,at+TRAIL*k/(PORTIONS-1.0))

func trigger(wave: int) -> float:
	return TRIGGERS[wave]
