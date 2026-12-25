extends RefCounted
## The historical service array counts actual removed scraps. Never turn a
## new game victory into a pickup, even in a partially cleaned old Annex.
const ROOM := 6 # Persisted Orbital Pavilion ID, independent of display order.
const COMPLETE := 7
const LENS := 15

static func inherited(data: Dictionary) -> int:
	if not data.has("service"):
		return 0
	var old: Array = data.service
	var bits := 0
	for i in 3:
		if old[i]==0:
			bits |= 1<<i
	return LENS if old[3] else bits

# Call after validating the original service array.
static func valid(room: int, data: Dictionary) -> bool:
	if not data.has("orrery"):
		return true
	var n: Variant = data.orrery
	if room!=ROOM or not (n is int or n is float) or not is_finite(n) or n<1 or n>LENS or n!=int(n):
		return false
	var bits := int(n)
	if bits>COMPLETE and bits!=LENS:
		return false
	var prior := inherited(data)
	return (prior & bits)==prior
