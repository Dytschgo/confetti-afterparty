extends RefCounted
## Two alternating, checksummed generations. The last complete shift survives a torn write.
signal paper_collected(amount: int)

const ClaimTicket = preload("res://game/scale/claim_ticket.gd")
const Identity = preload("res://game/campaign/venue_identity.gd")
const Foil = preload("res://game/campaign/foil.gd")
const NAMES := ["Sunrise Ballroom", "Winter Garden", "Ocean Terminal", "Neon Arena", "Orbital Pavilion", "Aurora Grand Finale", "Ember Foundry", "Tidal Observatory", "Midnight Express"]
const TOTALS := Identity.HALL_TOTALS
const TITLES := ["Lobby Vac", "Twin turbine", "Crosswind", "Vortex", "Floor harvester", "Aurora drive", "Blast bellows", "Nautilus", "Night piston"]
# Let an upgrade clear the previous footprint faster without cancelling out
# the next contract's increase in paper. Permanent perks multiply this base.
const BASE_POWER := [650,1450,3300,7000,9800,13200]
const BRANCHES := ["Turbine", "Intake", "Logistics"]
const PERKS := [["Boost", "Overdrive"], ["Wide mouth", "Long reach"], ["Deep bin", "Auto-transfer"]]
const LAST := Identity.END-Identity.HOTEL_COUNT-1
# Motors are rebuilt at each promotion. Workshop fittings travel with the
# machine, so their price depends on their own tier, independent of rank.
# Tier one matches the lobby prices. Later tiers fit the larger contracts.
const UPGRADE_IDS := ["motor","wide","speed","bag","tips","empty","shock"]
const FITTING_PRICES := {"wide":85,"speed":95,"bag":75,"tips":120,"empty":65,"shock":150}
const HOTEL_FITTINGS := {"width":"wide","speed":"speed","capacity":"bag","value":"tips","unload":"empty"}
const PRICE_STEPS := [1,6,36,216]
# Each Tip Jar tier earns one extra dollar per 10,000 scraps. The last
# tier can pay for itself within a 100M contract after 76.8M scraps.
const TIP_PRICE_STEPS := [1,4,16,64]
# With Tip Jar II, Motor I and II plus the last seal cost the value
# of 21M scraps. That puts Shockwave IV at the 70% Arena gate.
const SHOCK_PRICE_STEPS := [1,6,36,160]
const MAX_LEVEL := 4
const ELITE := ["Momentum", "Gravity", "Capacitor"]
const TRAITS := [
	["Slipstream", "Quick draw", "Afterburner"],
	["Long haul", "Orbit", "Wild sweep"],
	["Flash charge", "Reservoir", "Supernova"]
]
const EFFECTS := [
	["Move 20% faster", "Build flow twice as fast", "Keep flow for 4 seconds"],
	["Reach 1.5 metres farther", "Widen the intake by 40 cm", "Auto-aim on a missed sweep"],
	["Charge in half the time", "Store two shockwaves", "Shockwaves reach 5 metres"]
]
var elite := [0,0,0]
var feats := 0
var stage := 0
var rank := 0:
	get:
		return mini(5,kit.machine()) if kit else rank
var skills := [0,0,0]
const Supplies = preload("res://game/campaign/supplies.gd")
var kit: Supplies

var cash := 0:
	get:
		return kit.cash if kit else cash
	set(value):
		if kit:
			kit.cash = value
		else:
			cash = value
var bin := 0:
	get:
		return kit.count if kit else bin
var motor := 0:
	get:
		return mini(4,kit.levels.motor) if kit else motor
var upgrades := {"wide":0,"speed":0,"bag":0,"tips":0,"empty":0,"shock":0}
var tip_tenths := 0
var removed := 0
var medals := 0
var laps := 0
var generation := 0
# Import evidence from the slot actually selected by restore. A gallery
# stamp can be inferred on an older generation without a ticket field.
var legacy_ticket_missing := false
var root := ""
var introduction_started := false
var saved_field := {}
var claim_ticket := ClaimTicket.new()

# One brass finish per profile. Both the unpaid stamp and installed finish
# travel with the fittings. Never infer a stamp from medals or seal progress.
enum Temper { NONE, STAMPED, FITTED }
const TEMPER_PRICE := 12000
var temper: int = Temper.NONE

# The fitting belongs to the player. Water pressure belongs to this lap.
const RIPTIDE_PRICE := 24000
const NAUTILUS_REACH := 1.5
const RIPTIDE_REACH := 2.0
var riptide := false

func current_ready(pumps: PackedInt32Array) -> bool:
	return pumps.size()==3 and pumps_ready(pumps.count(0))

func pumps_ready(count: int) -> bool:
	if stage!=7 or count not in [2,3]:
		return false
	# In Collection the head changes on the first fitting. Count the
	# completed drive so the first half of Motor VIII cannot power the jets.
	if kit and kit.collection:
		return kit.level("motor")>=8 and kit.level("wide")>=MAX_LEVEL
	return (machine()==7 or (kit != null and machine()==8)) and upgrades.wide>=MAX_LEVEL

# The paid Tidal fitting includes the Nautilus inlet on compatible motors.
# The normal Void ray, other rooms and the service passage stay unchanged.
func riptide_reach() -> float:
	return reach() + NAUTILUS_REACH + RIPTIDE_REACH

func riptide_metres() -> String:
	# Reach fittings can add centimetres, even between named tiers.
	return ("%.2f"%riptide_reach()).trim_suffix("0")

func fit_riptide(pumps: PackedInt32Array) -> bool:
	return pumps.size()==3 and fit_with_pumps(pumps.count(0))

func fit_with_pumps(count: int) -> bool:
	if riptide or cash<RIPTIDE_PRICE or not pumps_ready(count):
		return false
	cash -= RIPTIDE_PRICE
	riptide = true
	return true

func shock_mastered() -> bool:
	if kit and kit.belt.ring:
		return kit.level("shock") >= Supplies.Belt.Ring.limit("shock")
	return upgrades.shock >= MAX_LEVEL

func stamp_temper(seals: int) -> bool:
	if stage != 6 or removed <= 0 or seals != 7 or not shock_mastered() or temper != Temper.NONE:
		return false
	temper = Temper.STAMPED
	return true

func fit_temper() -> bool:
	if temper != Temper.STAMPED or not shock_mastered() or cash < TEMPER_PRICE:
		return false
	cash -= TEMPER_PRICE
	temper = Temper.FITTED
	return true

func tempered() -> bool:
	return temper == Temper.FITTED

func stars() -> int:
	var earned := 0
	for i in TOTALS.size():
		if medals & (1 << i):
			earned += 1
	return earned - elite[0] - elite[1] - elite[2]

func specialize(branch: int) -> bool:
	if branch < 0 or branch >= elite.size() or elite[branch] >= 3 or stars() <= 0:
		return false
	elite[branch] += 1
	return true

func reach() -> float:
	return (6.5 if skills[1] == 2 else 4.5) + (1.5 if elite[1] >= 1 else 0.0) + (kit.direct_bonus() if kit else 0.0)

func machine() -> int:
	if kit:
		return kit.machine()
	return stage if stage >= 6 and rank == 5 else rank

func full_clear_only() -> bool:
	if kit:
		return true
	return stage == 5 or stage == LAST

func total() -> int:
	return TOTALS[stage]

func seed_value() -> int:
	return Identity.field_seed(stage,laps)

func quota() -> int:
	if kit:
		return total()
	return total() if full_clear_only() else int(total() * 0.7)

func prestige_target() -> int:
	# A later hall can catch up a missed promotion, but never offers
	# a cheaper perfect clear than that rank's original contract.
	return maxi(total(), TOTALS[rank])

func can_earn_prestige_here() -> bool:
	if kit:
		return false
	return stage < LAST and rank < 5 and total() >= prestige_target()

func can_prestige() -> bool:
	if kit:
		return false
	return can_earn_prestige_here() and removed >= prestige_target()

func capacity() -> int:
	if kit:
		return kit.capacity()
	return _capacity_for(stage, motor, rank, skills[2], upgrades.bag)

static func _capacity_for(room: int, engine: int, promotion: int, logistics: int, bag: int) -> int:
	# Large contracts provide extra storage for under-ranked machines.
	# Each promotion still improves capacity at equal equipment. The usual
	# five-promotion route always exceeds this floor without assistance.
	# Once a depot expands, keep it for the rest of this tour. Ember follows
	# Aurora and would otherwise silently take 4M of storage back.
	var storage := 8 if room >= 5 else clampi(int(TOTALS[room]) / 10000000 - 1, 0, 8)
	var factor := maxi(1 << promotion, storage + promotion)
	var base := (200000 + engine * 50000) * factor * (2 if logistics > 0 else 1)
	return base + (base / 4) * bag

func power_for_motor(level: int) -> int:
	return int(BASE_POWER[rank] * (1 + level * 0.45 + level * level * 0.035) * (1 + skills[0] * 0.25))

func power(chain := 0) -> int:
	if kit:
		return kit.power(chain)
	var base := power_for_motor(motor)
	return base + int(base * clampi(int(chain / 6.0),0,4) * 0.25)

func radius() -> float:
	if kit:
		return kit.radius()
	return 0.72 + rank * 0.25 + motor * 0.10 + (0.4 if skills[1] else 0.0) + (0.4 if elite[1] >= 2 else 0.0) + 0.15 * int(upgrades.wide)

func sweep_interval() -> float:
	if kit:
		return kit.cadence()
	return (100 - 10 * int(upgrades.speed)) / 1000.0

func shock_multiplier() -> int:
	if kit:
		return kit.belt.shock_multiplier()
	return 8 + 4 * int(upgrades.shock)

func shock_radius_bonus() -> float:
	return 0.35 * int(upgrades.shock)

func charge_discount() -> int:
	return 2 * int(upgrades.shock)

# Transfer is already instant in Grand Tour. Easy Empty gives the next
# sweep a head start, measured in seconds from a successful transfer.
func quick_bonus() -> float:
	return 2.0 * int(upgrades.empty)

func cost() -> int:
	if kit:
		return kit.price("motor")
	return (50 << motor) * (1 << rank)

func upgrade_level(id: String) -> int:
	if kit:
		return kit.level(id)
	return motor if id == "motor" else int(upgrades.get(id,0))

func upgrade_cost(id: String) -> int:
	if kit:
		return kit.price(id)
	var tier := upgrade_level(id)
	if tier >= MAX_LEVEL:
		return 0
	if id == "motor":
		return cost()
	var steps := PRICE_STEPS
	if id == "tips":
		steps = TIP_PRICE_STEPS
	elif id == "shock":
		steps = SHOCK_PRICE_STEPS
	return int(FITTING_PRICES.get(id,0)) * int(steps[tier])

func buy_upgrade(id: String) -> bool:
	if kit:
		return kit.buy(id)
	if id == "motor":
		return upgrade()
	var price := upgrade_cost(id)
	if price <= 0 or cash < price:
		return false
	cash -= price
	upgrades[id] += 1
	return true

# The hotel saves only purchased levels. Validate the full fitting set
# before changing anything, then keep the higher tier from either mode.
# Only a real increase needs a fresh Tour checkpoint.
func inherit_hotel(levels: Dictionary) -> bool:
	for key in HOTEL_FITTINGS:
		var value: Variant = levels.get(key,0)
		if not _counter(value) or value > 3:
			return false
	var changed := false
	for key in HOTEL_FITTINGS:
		var id: String = HOTEL_FITTINGS[key]
		var tier := int(levels.get(key,0))
		if tier > upgrades[id]:
			upgrades[id] = tier
			changed = true
	return changed

func collect(amount: int) -> bool:
	if amount <= 0 or amount > mini(capacity() - bin, total() - removed):
		return false
	if kit:
		if not kit.deposit(amount):
			return false
		Foil.pickup(kit,stage+2,removed+amount,amount)
	else:
		bin += amount
	removed += amount
	if removed == total():
		medals |= 1 << stage
	paper_collected.emit(amount)
	return true

## Cargo that goes straight aboard a ship and never passes the bag.
func load_aboard(amount: int) -> int:
	if not kit or amount <= 0 or amount > total() - removed:
		return 0
	removed += amount
	if removed == total():
		medals |= 1 << stage
	return kit.sell_direct(amount) + Foil.pickup(kit,stage+2,removed,amount)

func _pending_tenths() -> int:
	# Pay once per completed thousand, as before. Bank fractions of the
	# bonus so many small deposits pay exactly as much as one large one.
	var units := removed / 1000 - (removed - bin) / 1000
	return units * (10 + int(upgrades.tips)) + tip_tenths

func pending_cash() -> int:
	if kit:
		return kit.pending()
	return _pending_tenths() / 10

func unload() -> int:
	if kit:
		return kit.unload()
	var tenths := _pending_tenths()
	var paid := tenths / 10
	tip_tenths = tenths % 10
	cash += paid
	bin = 0
	return paid

func upgrade() -> bool:
	if kit:
		return kit.buy("motor")
	if motor >= 4 or cash < cost():
		return false
	cash -= cost()
	motor += 1
	return true

func advance(branch: int) -> bool:
	if kit:
		return false
	if stage >= LAST or removed < quota() or branch < -1 or branch >= skills.size():
		return false
	if branch >= 0:
		if not can_prestige() or skills[branch] >= 2:
			return false
		rank += 1
		skills[branch] += 1
		cash = 0
		tip_tenths = 0
		motor = 0
	elif bin > 0:
		return false
	stage += 1
	bin = 0
	removed = 0
	introduction_started = false
	saved_field = {}
	return true

func new_lap() -> bool:
	if kit:
		return false
	if not full_clear_only() or removed != total():
		return false
	# Five promotions earn five points. Starting an encore at full rank
	# after the 100M clear fills the last unearned tier exactly once.
	if rank == 5:
		skills = [2,2,2]
	laps += 1
	claim_ticket = ClaimTicket.new()
	stage = 0
	cash = 0
	tip_tenths = 0
	motor = 0
	bin = 0
	removed = 0
	introduction_started = false
	saved_field = {}
	return true

func save(data: Dictionary) -> bool:
	if kit:
		return false
	if root.is_empty() or DirAccess.make_dir_recursive_absolute(root) != OK:
		return false
	var next := generation + 1
	var data_record := {"version":1,"seq":next,"stage":stage,"rank":rank,"skills":skills,
		"claim_ticket":claim_ticket.state,
		"upgrades":upgrades,"tip_tenths":tip_tenths,
		"cash":cash,"bin":bin,"motor":motor,"removed":removed,"medals":medals,"feats":feats,"elite":elite,"laps":laps,"introduction_started":introduction_started,"field":data}
	if temper != Temper.NONE:
		data_record.temper = temper
	if riptide:
		data_record.riptide = true
	var body := JSON.stringify(data_record)
	# An interrupted first handoff has no alternate Tour slot yet. Only
	# expose a .save after the complete record is flushed and verified.
	var slot := root.path_join("tour-%d.save" % (next % 2))
	var pending := slot + ".writing"
	var f := FileAccess.open(pending, FileAccess.WRITE)
	if not f:
		return false
	var digest := body.sha256_text()
	f.store_line(digest)
	f.store_line(body)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok:
		return false
	if generation == 0:
		var check := FileAccess.open(pending, FileAccess.READ)
		if not check:
			return false
		ok = check.get_line() == digest and check.get_line() == body
		check.close()
	if not ok or DirAccess.rename_absolute(pending, slot) != OK:
		return false
	generation = next
	return true

# JSON numbers arrive as floats. Validate the entire record before reading
# any fields into the live tour, even if its checksum matches.
static func _counter(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	var number := float(value)
	return is_finite(number) and number >= 0 and number <= 9007199254740991.0 and floorf(number) == number

static func _service_valid(stage_id: int, state: Variant) -> bool:
	if stage_id not in [4,7,8] or not state is Array or state.size()!=4 or typeof(state[3])!=TYPE_BOOL:
		return false
	for i in 3:
		if not _counter(state[i]) or state[i]>640 or (state[3] and state[i]!=0):
			return false
	return true

static func _valid_numbers(record: Dictionary) -> bool:
	for key in ["seq","stage","rank","cash","bin","motor","removed","medals"]:
		if not _counter(record.get(key)):
			return false
	if not _counter(record.get("feats",0)) or record.get("feats",0)>7:
		return false
	if not _counter(record.get("laps",0)):
		return false
	if record.has("upgrades") or record.has("tip_tenths"):
		var fittings: Variant = record.get("upgrades")
		if not fittings is Dictionary or fittings.size() != FITTING_PRICES.size():
			return false
		for id in FITTING_PRICES:
			if not _counter(fittings.get(id)) or fittings[id] > MAX_LEVEL:
				return false
		if not _counter(record.get("tip_tenths")) or record.tip_tenths > 9 or (fittings.tips == 0 and record.tip_tenths != 0):
			return false
	for branch: Variant in [record.get("skills"),record.get("elite",[0,0,0])]:
		if not branch is Array or branch.size() != 3:
			return false
		for point: Variant in branch:
			if not _counter(point):
				return false
	return true

func restore(path: String, only_generation := 0) -> bool:
	root = path
	var found := false
	for i in 2:
		var file := root.path_join("tour-%d.save" % i)
		if not FileAccess.file_exists(file):
			continue
		found = true
		var f := FileAccess.open(file, FileAccess.READ)
		if not f:
			continue
		var digest := f.get_line()
		var body := f.get_line()
		f.close()
		if digest != body.sha256_text():
			continue
		var d: Variant = JSON.parse_string(body)
		if not d is Dictionary or d.get("version") != 1 or not _valid_numbers(d) or d.seq <= generation:
			continue
		# A split import may ask for the specific other slot. Never use
		# the current or a non-adjacent checkpoint in its place.
		if only_generation>0 and (d.seq!=only_generation or i!=only_generation%2):
			continue
		var n := int(d.get("stage",-1))
		if n < 0 or n > LAST or not d.get("field") is Dictionary:
			continue
		if d.field.has("service") and not _service_valid(n,d.field.service):
			continue
		var mask: Variant = d.field.get("gallery_mask",0)
		var bonus: Variant = d.field.get("gallery_bonus",false)
		if not _counter(mask) or mask > 7 or typeof(bonus) != TYPE_BOOL:
			continue
		if (mask != 0 and n != 0) or (bonus and mask != 7):
			continue
		# Legacy saves can prove a solved case only while the gallery mask survives.
		var legacy_ticket := ClaimTicket.STAMPED if n == 0 and mask == 7 else ClaimTicket.NONE
		var ticket: Variant = d.get("claim_ticket", legacy_ticket)
		if not _counter(ticket) or not ClaimTicket.valid(int(ticket),n,int(mask)):
			continue
		var tree := [int(d.skills[0]), int(d.skills[1]), int(d.skills[2])]
		var completed := int(d.get("laps",0))
		var unlocks: Variant = d.get("elite",[0,0,0])
		var flags := int(d.get("medals",0))
		if flags >= (1 << TOTALS.size()):
			continue
		var points := 0
		for medal in TOTALS.size():
			if flags & (1 << medal):
				points += 1
		var paths := [int(unlocks[0]),int(unlocks[1]),int(unlocks[2])]
		if paths.min()<0 or paths.max()>3 or paths[0]+paths[1]+paths[2]>points:
			continue
		if n > 5 and (flags & 32) == 0:
			continue
		var mastery: bool = completed > 0 and d.rank == 5 and tree == [2,2,2] and (int(d.get("medals",0)) & 32) != 0
		if completed < 0 or tree.min() < 0 or tree.max() > 2 or (tree[0]+tree[1]+tree[2] != d.rank and not mastery) or d.rank > (5 if completed > 0 else mini(n,5)):
			continue
		if d.removed < 0 or d.removed > TOTALS[n] or d.cash < 0 or d.bin < 0 or d.bin > d.removed or d.motor < 0 or d.motor > 4:
			continue
		var fittings: Dictionary = d.get("upgrades",{})
		var fitted: Variant = d.get("riptide",false)
		if typeof(fitted)!=TYPE_BOOL:
			continue
		if fitted:
			if d.rank!=5 or fittings.get("wide",0)!=MAX_LEVEL:
				continue
			# The first crossing requires actual pump evidence. A later lap
			# can legitimately have an installed part with no pressure yet.
			if completed==0:
				if n<7:
					continue
				if n==7:
					var job: Array = d.field.get("service",[])
					if job.size()!=4 or PackedInt32Array(job.slice(0,3)).count(0)<2:
						continue
		var mark: Variant = d.get("temper",Temper.NONE)
		if not _counter(mark) or mark > Temper.FITTED:
			continue
		if mark and (fittings.get("shock",0) != MAX_LEVEL or (completed == 0 and (n < 6 or (n == 6 and d.removed == 0)))):
			continue
		if d.bin > _capacity_for(n,int(d.motor),int(d.rank),tree[2],int(fittings.get("bag",0))):
			continue
		generation = int(d.seq)
		legacy_ticket_missing = not d.has("claim_ticket")
		laps = completed
		stage = n
		claim_ticket.state = int(ticket)
		temper = int(mark)
		riptide = fitted
		skills = tree
		elite = paths
		rank = int(d.rank)
		removed = int(d.removed)
		bin = int(d.bin)
		cash = int(d.cash)
		motor = int(d.motor)
		# Pre-workshop generations have neither field. Clear every fitting
		# even if the first slot we read contained a newer-format record.
		for id in FITTING_PRICES:
			upgrades[id] = int(fittings.get(id,0))
		tip_tenths = int(d.get("tip_tenths",0))
		medals = int(d.medals)
		feats = int(d.get("feats",0))
		introduction_started = d.get("introduction_started",false) == true
		saved_field = d.field
	return not found or generation > 0
