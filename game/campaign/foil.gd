extends RefCounted
## Gold foil breaks into loose scraps as it enters the vacuum. A bundle
## occupies one original pickup slot, so old floor masks and route lengths
## stay valid. The desk buys the extra scraps immediately at face value.
## Face value per find, indexed by physical venue ID, then the Works.
# The Works is the last shopping floor. Its high-value bundles leave room
# for a player who only starts investing in Luck on their first Works sale.
const VALUE := [8,12,10,11,12,13,15,18,14,16,17,70]
const SLOTS := [2,0,4,1,3]

## One extra find per hundred at each Luck level. Each 20-piece section
## hides one possible find. Vary its position without saving an RNG stream.
## Count only the current partial hundred, even for a million-piece sweep.
static func total(room: int, swept: int, luck: int) -> int:
	if luck <= 0:
		return 0
	# The first six hand bags teach the $108 Lobby Vac purchase.
	if room == 0:
		swept = maxi(0,swept-108)
	var group := swept/100
	var tail := swept%100
	var finds := group*luck
	for i in luck:
		var slot: int = SLOTS[i] if group%2==0 else 4-SLOTS[i]
		var offset := (room*7 + group*13 + group/7 + slot*9)%20
		if tail > slot*20+offset:
			finds += 1
	return finds*VALUE[room]

static func pickup(kit, room: int, after: int, pieces: int) -> int:
	if not kit or not kit.collection or pieces <= 0 or after < pieces:
		return 0
	var luck: int = kit.level("luck")
	if not luck:
		return 0
	# Both ends use today's rate. A purchase never pays for the old floor.
	var extra := total(room,after,luck)-total(room,after-pieces,luck)
	kit.cash += extra
	kit.foil_earned += extra
	return extra

static func prize(room: int) -> int:
	# One sealed envelope in each optional cabinet, only on the first win.
	return [0,0,0,0,75000,180000,350000,0,250000,420000,600000][room]
