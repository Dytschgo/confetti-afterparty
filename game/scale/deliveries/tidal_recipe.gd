extends "res://game/scale/deliveries/recipe.gd"
## Four tides, each with its own way over the floor. The flood runs in from the
## whale windows in the west, the next one from the liner in the east. The
## spring tide comes from both sides and meets at the tank. The ebb runs once
## round the tank, like water round a drain. Each lays its paper down under its
## own front. tide_front.gdshaderinc draws the same front: keep reach() and
## tide_reach() in step.
enum { WEST_TIDE, EAST_TIDE, SPRING, EBB }
const WEST := -12.95
const SPAN := 25.90
## The bay in the front: its middle runs ahead of its two ends.
const BOW := 1.7
## Paper comes to rest under the roller, never ahead of it.
const LIE := 0.55
const SPREAD := 1.1
const LINES := 2.9
const GATE := Vector2(-8.05,-8.55)
const FREE := 2.6
## field.gd keeps this far round the lost key free of coming paper.
const KEY_FREE := 1.44
const TRIGGERS := [0.12,0.07,0.06,0.05]
const HUB := Vector2(0.0,-1.30)
## The ebb: how long its way round is counted, how far its outer end hangs back.
const ROUND := 46.0
const TRAIL := 0.011
## How far each front travels, from its sill to its last ripple.
const RUN := [SPAN+BOW+3.4,SPAN+BOW+3.4,SPAN*0.5+BOW+3.4,ROUND+3.4]

## Metres the front has to travel before it reaches p.
static func reach(wave: int, p: Vector2) -> float:
	if wave == EBB:
		var q := p-HUB
		var r := q.length()
		# One turn, clockwise from behind the tank, in front of the exit.
		return fposmod(atan2(q.x,-q.y)/TAU+r*TRAIL,1.0)*ROUND+0.34*sin(r*1.27)+0.34
	var x := p.x-WEST
	if wave == EAST_TIDE:
		x = -p.x-WEST
	elif wave == SPRING:
		x = -WEST-absf(p.x)
	return x+BOW*(1.0-cos(p.y*0.29))*0.5+0.34*sin(p.y*1.27+wave*2.1)

func share(wave: int, p: Vector2) -> float:
	# The threshold of the sea gate stays free. See maps/tidal/crossing.gd.
	return 0.0 if p.distance_squared_to(GATE) < FREE else _part(wave,p)

func _part(wave: int, p: Vector2) -> float:
	# Two tides share one pattern: the second fills the hollows of the first.
	# Together they take the same part of every hill, so the hall starts
	# without a groove in it.
	var line := 0.0
	if wave <= EAST_TIDE:
		line = 0.5+0.5*sin(reach(0,p)*TAU/LINES+0.6*sin(p.y*0.55))
	else:
		line = 0.5+0.5*sin(p.distance_to(HUB)*TAU/LINES+0.7*sin(p.x*0.5+p.y*0.3))
	line = smoothstep(0.30,0.72,line)
	# Broken here and there, like a real strand.
	var gap := 0.5+0.5*sin(p.y*0.83+p.x*0.21)
	return 0.035+0.27*(line if wave%2 == 0 else 1.0-line)*(0.70+0.30*gap)

## Round the lost key and at the gate nothing is held back, so that paper used
## to stand up like a sail from the lowered floor beside it. Make the pile there
## as much lower as the others are on arrival. The change is only in this hall.
func level(p: Vector2, key: Vector2) -> float:
	if p.distance_squared_to(GATE) >= FREE and p.distance_squared_to(key) >= KEY_FREE:
		return 1.0
	var coming := 0.0
	for wave in count():
		coming += _part(wave,p)
	return 1.0-coming

func count() -> int:
	return 4

func front(wave: int, p: Vector2) -> float:
	var speck := sin(p.x*127.1+p.y*311.7)*43758.5453
	return clampf((reach(wave,p)+LIE+SPREAD*(speck-floorf(speck)))/RUN[wave],0.0,1.0)

## True until the clam in the sea dome is open. The crossing sets it. Saves keep
## the clam itself, not this.
var clam_waits := false

## A tide comes while there is still paper to rescue. The second gives the
## player time for the walk: it waits for the clam. crossing.gd ends the wait.
func trigger(wave: int) -> float:
	if wave == EAST_TIDE and clam_waits:
		return -1.0
	return TRIGGERS[wave]
