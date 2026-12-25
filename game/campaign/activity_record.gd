extends RefCounted
## Optional challenges have no paper IDs. Their three completion bits and
## physical prize claim travel with the venue, never with its display number.
## The old Orrery draft already uses this encoding. Keep its on-disk field.
const Orrery = preload("res://game/campaign/orrery_record.gd")
const OCEAN := 4
const NEON := 5
const ORBIT := Orrery.ROOM
const EMBER := 8
const TIDAL := 9
const EXPRESS := 10
const ALL := 7
const CLAIMED := 15
const PARTS := {ORBIT:"lens", TIDAL:"impeller", EXPRESS:"cam"}
const DIRECT := [OCEAN, NEON, EMBER]

static func field(room: int) -> String:
	return "orrery" if room == ORBIT else "activities"

static func has_record(data: Dictionary) -> bool:
	return data.has("orrery") or data.has("activities")

## Callers validate the original service array before reading it. A finished
## site remains finished. An old partly swept site still owns its scrap count.
static func bits(room: int, data: Dictionary) -> int:
	var prior := Orrery.inherited(data) if PARTS.has(room) else 0
	return int(data.get(field(room),prior))

static func count_done(mask: int) -> int:
	return (mask & 1) + ((mask >> 1) & 1) + ((mask >> 2) & 1)

static func valid(room: int, data: Dictionary) -> bool:
	if not has_record(data):
		return true
	if room == ORBIT:
		return not data.has("activities") and Orrery.valid(room,data)
	if data.has("orrery") or (room not in DIRECT and not PARTS.has(room)):
		return false
	var raw: Variant = data.activities
	if not (raw is float or raw is int) or not is_finite(raw) or raw < 1 or raw > CLAIMED or int(raw) != raw:
		return false
	var mask := int(raw)
	if room in DIRECT:
		# The glass sun, its stamped frame and the crane form one sequence.
		return mask in [1,3,ALL] if room == EMBER else mask <= ALL
	if mask > ALL and mask != CLAIMED:
		return false
	var inherited := Orrery.inherited(data)
	if room==EXPRESS and mask!=CLAIMED:
		# Old coaches could be cleaned in any order. Preserve those bits,
		# then add new deliveries in journey order, skipping completed sites.
		var allowed := inherited
		for site in 3:
			if mask==allowed:
				return true
			allowed |= 1<<site
		return mask==allowed
	return (inherited & mask) == inherited

## Missing fields have already been filled from the current live snapshot.
## No game, including replay, may rewind progress or issue service pickups.
static func accepts(room: int, prior: Dictionary, next: Dictionary) -> bool:
	if not valid(room,next):
		return false
	var before := bits(room,prior)
	var after := bits(room,next)
	if (before & after) != before:
		return false
	if PARTS.has(room) and (has_record(prior) or has_record(next)):
		if after==CLAIMED and before not in [ALL,CLAIMED]:
			return false
		return prior.get("service",[]) == next.get("service",[])
	return true
