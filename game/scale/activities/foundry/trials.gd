extends RefCounted
## One optional Ember Foundry attempt, as a model only. It never reads the hall,
## wallet, abilities, saves or renderer. A miss explains what to change and
## costs nothing but a moment. Every attempt can be left at any time.
enum Site { GLASS, PRESS, CRANE }
const NAMES := ["Glassworks", "Sun Press", "Magnetic Crane"]
const OBJECTIVES := [
	"Turn the channels and cast glass into the sun mould",
	"Strike each glowing seam to forge the golden frame",
	"Carry the finished disc and seat it for the Sunfire",
]
const REWARDS := ["Sun glass cast", "Golden frame forged", "Sunfire lit"]
const SLOTS := [1, 4, 3]
const STEP := 1.0/120.0

# Glassworks. Directions are bit flags; quarter turns are clockwise on screen.
const COLS := 5
const ROWS := 3
const N := 1
const E := 2
const S := 4
const W := 8
enum Tile { STRAIGHT, BEND }
## Row-major [kind, starting quarter turns]. Glass enters the top-left tile
## from above and must leave the bottom-right tile to the right, into the mould.
## Two route tiles start correct so the first glance already shows a channel.
const BOARD := [
	[Tile.BEND,1],[Tile.STRAIGHT,0],[Tile.BEND,2],[Tile.BEND,0],[Tile.STRAIGHT,0],
	[Tile.STRAIGHT,1],[Tile.BEND,3],[Tile.STRAIGHT,1],[Tile.BEND,1],[Tile.STRAIGHT,1],
	[Tile.BEND,2],[Tile.STRAIGHT,0],[Tile.BEND,3],[Tile.STRAIGHT,1],[Tile.STRAIGHT,0],
]
const FLOW_RATE := 3.2
const CAST_TIME := 1.8
const COOL_TIME := 1.6

# Sun Press. The turntable carries four seams under a fixed hammer.
const SEAMS := 4
const HAMMER := PI*0.5
const SEAM_OFFSET := 0.35
const STRIKE_TIME := 0.55
const IMPACT := 0.11
const RING := 1.5

# Crane Bay. A side-on gantry in metres: x along the rail, y up.
const RAIL := 3.2
const FLOOR := -2.4
## [centre x, half width, top y]
const RACK := Vector3(-4.3,0.8,-1.3)
const SEAT := Vector3(4.1,0.85,-0.9)
const TROLLEY_LIMIT := 5.2
const DISC_R := 0.62
const DISC_H := 0.16
const MAGNET_H := 0.28
const MAGNET_R := 0.42
const LIFT_MIN := 0.7
const GRAB_REACH := 0.45
const GRAB_GAP := 0.3
const SEAT_TOLERANCE := 0.3
const RELEASE_HEIGHT := 0.7
const SETTLED := 0.8
const GRAVITY := 9.8

var site: int
var won := false
var started := false
var score := 0
var misses := 0
var feedback := ""
var feedback_left := 0.0
var age := 0.0
## One-frame cues for the view: rotate, pour, block, cast, strike, miss,
## grab, set, refuse, seat. The arcade clears them after presenting.
var cues := PackedStringArray()
var _slow: bool

var turns := PackedInt32Array()
var cursor := Vector2i.ZERO
## Tiles the glass can reach, in order, with each tile's entry and exit side.
var channel := PackedInt32Array()
var channel_in := PackedInt32Array()
var channel_out := PackedInt32Array()
var open := false
var blocked := -1
## True when the channel runs off the board instead of into a closed side.
var spills := false
var flow := -1.0
var cast := 0.0
var cooling := 0.0

var spin := 0.0
var forged := 0
var strike := 0.0
var struck_well := false
var streak := 0
var assist := false

var trolley := -1.6
var trolley_v := 0.0
var cable := 1.6
var swing := 0.0
var swing_v := 0.0
var carrying := false
var disc := Vector2(RACK.x,RACK.z)
var seated := false
var lifted := false
var over_seat := false

func _init(index: int, reduced: bool) -> void:
	site = clampi(index,0,2)
	_slow = reduced
	if site == Site.GLASS:
		for cell in BOARD:
			turns.append(int(cell[1]))
		_trace()

func _tell(text: String, hold := 2.4) -> void:
	feedback = text
	feedback_left = hold

func _cue(name: String) -> void:
	cues.append(name)

func progress() -> float:
	match site:
		Site.GLASS:
			return cast
		Site.PRESS:
			return float(score)/SEAMS
	return (float(lifted)+float(over_seat or seated)+float(seated))/3.0

func advance(delta: float, axis: Vector2) -> void:
	# A zero-time flush may deliver a press win, never a cable acceleration.
	if delta<=0.0:
		return
	feedback_left = maxf(0.0,feedback_left-delta)
	age += delta
	match site:
		Site.GLASS:
			_glass(delta)
		Site.PRESS:
			_press(delta)
		Site.CRANE:
			_crane(delta,axis)

# Glassworks ------------------------------------------------------------------

static func tile_mask(kind: int, quarter: int) -> int:
	var mask := (N|S) if kind == Tile.STRAIGHT else (N|E)
	for i in quarter%4:
		mask = ((mask << 1) | (mask >> 3)) & 15
	return mask

static func opposite(side: int) -> int:
	return ((side << 2) | (side >> 2)) & 15

static func step_of(side: int) -> Vector2i:
	match side:
		N: return Vector2i(0,-1)
		E: return Vector2i(1,0)
		S: return Vector2i(0,1)
	return Vector2i(-1,0)

func kind_at(index: int) -> int:
	return int(BOARD[index][0])

func mask_at(index: int) -> int:
	return tile_mask(kind_at(index),turns[index])

func busy() -> bool:
	return flow >= 0.0 or cooling > 0.0

func move(direction: Vector2i) -> void:
	if won or site != Site.GLASS:
		return
	var next := (cursor+direction).clamp(Vector2i.ZERO,Vector2i(COLS-1,ROWS-1))
	if next != cursor:
		cursor = next
		_cue("move")

func turn() -> void:
	if won or site != Site.GLASS:
		return
	if busy():
		_tell("Let the glass drain before turning channels",1.4)
		return
	started = true
	var index := cursor.y*COLS+cursor.x
	turns[index] = (turns[index]+1)%4
	_trace()
	_cue("rotate")

func pour() -> void:
	if won or site != Site.GLASS or busy():
		return
	started = true
	flow = 0.0
	feedback_left = 0.0
	_cue("pour")

func _trace() -> void:
	channel.clear()
	channel_in.clear()
	channel_out.clear()
	open = false
	blocked = -1
	spills = false
	var cell := Vector2i.ZERO
	var entry := N
	for i in COLS*ROWS:
		var index := cell.y*COLS+cell.x
		var mask := mask_at(index)
		if (mask & entry) == 0:
			blocked = index
			return
		var exit := mask & ~entry
		channel.append(index)
		channel_in.append(entry)
		channel_out.append(exit)
		var next := cell+step_of(exit)
		if exit == E and next == Vector2i(COLS,ROWS-1):
			open = true
			return
		if next.x < 0 or next.y < 0 or next.x >= COLS or next.y >= ROWS:
			blocked = index
			spills = true
			return
		cell = next
		entry = opposite(exit)

func _glass(delta: float) -> void:
	if won:
		return
	if cooling > 0.0:
		cooling -= delta
		if cooling <= 0.0:
			cooling = 0.0
			flow = -1.0
		return
	if flow < 0.0:
		return
	if flow < channel.size():
		flow = minf(channel.size(),flow+delta*FLOW_RATE)
		return
	if open:
		cast = minf(1.0,cast+delta/CAST_TIME)
		if cast >= 1.0:
			score = 1
			won = true
			_cue("cast")
		return
	misses += 1
	cooling = COOL_TIME
	_cue("block")
	if spills:
		_tell("The glass ran off the board edge   ·   Turn the marked tile, then pour again")
	else:
		_tell("The glass stopped at the marked tile   ·   Turn it, then pour again")

# Sun Press --------------------------------------------------------------------

func seam_angle(index: int) -> float:
	return spin+index*TAU/SEAMS+SEAM_OFFSET

func is_forged(index: int) -> bool:
	return (forged & (1 << index)) != 0

func speed() -> float:
	var base := 0.8 if _slow else 1.05+0.2*score
	return base*(0.65 if assist else 1.0)

func window() -> float:
	return (0.3 if _slow else 0.21)+(0.08 if assist else 0.0)

## The unforged seam nearest the hammer and its signed angle still to travel.
func nearest() -> Vector2:
	var best := -1
	var gap := INF
	for i in SEAMS:
		if is_forged(i):
			continue
		var d := angle_difference(seam_angle(i),HAMMER)
		if absf(d) < absf(gap):
			gap = d
			best = i
	return Vector2(best,gap)

func closeness() -> float:
	var n := nearest()
	if n.x < 0.0:
		return 0.0
	return 1.0-clampf(absf(n.y)/0.9,0.0,1.0)

func in_window() -> bool:
	var n := nearest()
	return n.x >= 0.0 and absf(n.y) <= window()

func hammer() -> void:
	if won or site != Site.PRESS or strike > 0.0:
		return
	started = true
	strike = STRIKE_TIME
	var n := nearest()
	struck_well = n.x >= 0.0 and absf(n.y) <= window()
	if struck_well:
		forged |= 1 << int(n.x)
		score += 1
		streak = 0
		_cue("strike")
		if score == SEAMS:
			won = true
			return
		_tell("Seam %d of %d forged" % [score,SEAMS],1.4)
		return
	misses += 1
	streak += 1
	_cue("miss")
	if streak >= 2 and not assist:
		assist = true
		_tell("Turntable slowed   ·   Strike as a glowing seam meets the marker")
	elif n.y > 0.0:
		_tell("A touch early   ·   Wait for the seam to reach the marker",1.8)
	else:
		_tell("A touch late   ·   The next seam is on its way",1.8)

func _press(delta: float) -> void:
	strike = maxf(0.0,strike-delta)
	if not won:
		spin = fmod(spin+speed()*delta,TAU)

# Crane Bay --------------------------------------------------------------------

func hook() -> Vector2:
	return Vector2(trolley+cable*sin(swing),RAIL-cable*cos(swing))

func tip_speed() -> float:
	return absf(swing_v)*cable

func load_height() -> float:
	return MAGNET_H+(DISC_H if carrying else 0.0)

## Highest top under a horizontal span, including the resting disc for an
## empty magnet so it can be lowered onto it but not through it.
func surface(x: float, half: float) -> float:
	var top := FLOOR
	for block in [RACK,SEAT]:
		var b: Vector3 = block
		if absf(x-b.x) < b.y+half:
			top = maxf(top,b.z)
	if not carrying and not seated and absf(x-disc.x) < DISC_R+half:
		top = maxf(top,disc.y+DISC_H)
	elif seated and absf(x-SEAT.x) < DISC_R+half:
		top = maxf(top,SEAT.z+DISC_H)
	return top

## Where a released disc comes to rest: the block under its centre, else the
## floor, nudged clear of a block edge it would otherwise overlap.
func _rest(x: float) -> Vector2:
	for block in [RACK,SEAT]:
		var b: Vector3 = block
		if absf(x-b.x) <= b.y:
			return Vector2(x,b.z)
	for block in [RACK,SEAT]:
		var b: Vector3 = block
		var edge := b.y+DISC_R
		if absf(x-b.x) < edge:
			x = b.x+signf(x-b.x)*edge
	return Vector2(clampf(x,-TROLLEY_LIMIT-0.6,TROLLEY_LIMIT+0.6),FLOOR)

func magnet_gap() -> float:
	return hook().y-MAGNET_H-(disc.y+DISC_H)

func drop_height() -> float:
	var h := hook()
	return h.y-MAGNET_H-DISC_H-_rest(h.x).y

func aligned() -> bool:
	return absf(hook().x-SEAT.x) <= SEAT_TOLERANCE

func magnet() -> void:
	if won or site != Site.CRANE:
		return
	started = true
	var h := hook()
	if not carrying:
		if absf(h.x-disc.x) > GRAB_REACH:
			_tell("Line the magnet up over the disc first   ·   A / D",1.8)
			_cue("refuse")
		elif magnet_gap() > GRAB_GAP:
			_tell("Lower the magnet onto the disc   ·   S",1.8)
			_cue("refuse")
		else:
			carrying = true
			lifted = true
			_tell("Disc held   ·   Raise it and carry it to the ring",1.8)
			_cue("grab")
		return
	if drop_height() > RELEASE_HEIGHT:
		_tell("Lower it closer before releasing   ·   S",1.8)
		_cue("refuse")
		return
	carrying = false
	var x := h.x
	var swinging := tip_speed() > SETTLED
	if absf(x-SEAT.x) <= SEAT.y:
		if absf(x-SEAT.x) <= SEAT_TOLERANCE and not swinging:
			seated = true
			won = true
			score = 1
			disc = Vector2(SEAT.x,SEAT.z)
			_cue("seat")
			return
		misses += 1
		if swinging:
			x += signf(swing_v)*0.4
			_tell("It skidded off the ring   ·   Lift it, let the swing settle, release")
		else:
			_tell("Off the ring mark   ·   Lift it again and centre it")
	else:
		_tell("Set down   ·   Pick it up again whenever you are ready",1.8)
	disc = _rest(x)
	_cue("set")

func _max_cable() -> float:
	var h := hook()
	var half := DISC_R if carrying else MAGNET_R
	var room := RAIL-surface(h.x,half)-load_height()
	return maxf(LIFT_MIN,room/maxf(0.5,cos(swing)))

func _crane(delta: float, axis: Vector2) -> void:
	if won:
		swing_v *= exp(-delta*3.0)
		swing *= exp(-delta*3.0)
		return
	if not axis.is_zero_approx():
		started = true
	var n := maxi(1,ceili(delta/STEP))
	var dt := delta/n
	var damping := 2.2 if _slow else 1.1
	for k in n:
		var before := trolley_v
		trolley_v = lerpf(trolley_v,axis.x*(2.0 if _slow else 2.6),1.0-exp(-dt*4.0))
		var next := clampf(trolley+trolley_v*dt,-TROLLEY_LIMIT,TROLLEY_LIMIT)
		if absf(next) >= TROLLEY_LIMIT:
			trolley_v = 0.0
		trolley = next
		var accel := (trolley_v-before)/dt
		cable = clampf(cable-axis.y*1.5*dt,LIFT_MIN,_max_cable())
		swing_v += (-(GRAVITY/cable)*sin(swing)-(accel/cable)*cos(swing)-damping*swing_v)*dt
		swing = clampf(swing+swing_v*dt,-0.6,0.6)
	if carrying and absf(hook().x-SEAT.x) <= SEAT.y:
		over_seat = true
