extends RefCounted
## One price list, bag and equipped machine per run. No room index participates
## in equipment stats. All money arithmetic here is integer millionths of a dollar.
const Belt = preload("res://game/campaign/ability_belt.gd")
const Stride = preload("res://game/campaign/stride.gd")
const Trial = preload("res://game/campaign/upgrade_trials.gd")
const Bags = preload("res://game/campaign/bag_ladder.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const COLLECTION_FORMAT := 4
const SERVICE_MOTOR := 3
const DOLLAR := 1000000
const RATE_VERSION := 2
const SUPPLIES := ["vacuum","motor","wide","speed","bag","tips","empty","walk","sprint"]
const ABILITIES := ["find","shock","overdrive","magnet"]
const HOTEL := {"width":"wide","speed":"speed","capacity":"bag","value":"tips","unload":"empty"}
const LABELS := {"vacuum":"Lobby Vac","motor":"Motor","wide":"Big Sweep","speed":"Fast Motor",
	"bag":"Roomy Bag","pull":"Pull Power","reach":"Reach","tips":"Tip Jar","empty":"Easy Empty","walk":"Quick Step","sprint":"Second Wind",
	"luck":"Luck","find":"Find Paper","shock":"Shockwave","overdrive":"Overdrive","magnet":"Magnet","annihilator":"Annihilator"}
const COSTS := {
	"vacuum":[108], "motor":[160,340,620,1750,3900,8000,18000,36000,52000,68000,86500],
	"wide":[85,210,420,18360], "speed":[95,220,430,20520], "bag":[75,185,360,16200],
	"tips":[120,240,520,7680], "empty":[65,160,320,14040],
	"walk":[45,190,940,4100], "sprint":[65,260,1180,5600], "find":[45],
	"shock":[150,900,5400,24000], "overdrive":[180,1200,7200,24500], "magnet":[180,1250,7500,24000]}
const PULL := [6,24,104,650,1450,3300,7000,9800,13200,25000,42800,66528]
const STORAGE := [84,192,1200,100000,400000,1100000,3000000,6000000,13000000,14500000,16000000,25600000]
const LIMIT := 9007199254740991
const TRAIL := ["Lobby Vac","Twin Turbine","Crosswind","Vortex","Floor Harvester",
	"Aurora Drive","Blast Bellows","Nautilus","Void Vacuum"]

var cash := 0
# A live HUD counter only. Cash is already in the save, never re-award it.
var foil_earned := 0
var count := 0
var hotel_count := 0
var hotel_due := 0
var carry := 0
# Old contracts sold only whole thousands. These already-deposited pieces
# never paid, never enter this bag and must not be donated or counted twice.
var split_tail := 0
# Freeze only the old Tour tier. The permanent money multiplier belongs
# to this run and cannot change without a restart that discards the bag.
var split_tips := 0
var levels := {}
## Only completed tiers go into levels. Pull VI–X use thirds instead of halves.
var halves := {}
var _pull_parts := 0
# A purchased v2/v3 bag may be larger than today's tier. Keep this separate
# from former_capacity, which belongs to the immutable classic route proof.
var _old_bag := 0
# Track the small fittings separately. The hotel pays them back once, even
# if the player already installed Motor I. Legacy drives never paid for them.
var motor_steps := 0
# Bit 0 is the vacuum, bits 1–3 are Motor I–III. A separate bit per tune
# prevents a gifted tune being refunded later alongside paid components.
var _service_gifts := 0
var _tune_gifts := 0
var serviced := false
var items := {}
## Help for the Proprietor fight, sold in the Works: {tonic: bool, second_try: bool}.
## Missing means none.
var boss_help := {}
var belt := Belt.new()
# Easy Empty starts on a productive sweep. Time at the counter, a missed
# click and an independent Shockwave must not consume the reserved bonus.
var transfer_left := 0.0
var transfer_armed := false
var stride := Stride.new()
## The Lobby lends its vacuum once, for this many more pieces. Never saved and
## never owned: the paper it takes is sold at once at the usual price.
const DEMO := 40
var demo := 0
var demo_held := false
# Preserve the original import terms, including compressor ratings above
# today's working limit. The bag retains every paid slot.
var former_power := 0
var former_capacity := 0
# Roomy Bag in the original hotel added 52 slots per level. Only those
# paid levels use the old size. Later purchases use the connected rate.
const SHIFT_SLOTS := 52
var hotel_tiers := 0
var former_radius := 0.0
var legacy_capacitor := 0
var _money := 100
var _bag := 100
var _power := 100
var _speed := 100

# Classic and Collection saves have different tables. Always validate a classic
# snapshot under the rules it was written with before changing either table.
var collection := false
var _retained := {}
# Fraction of a base piece carried between productive ordinary pulses.
var _pull_remainder := 0

func _init(use_collection := false) -> void:
	collection = use_collection
	belt.collection = collection
	stride.collection = collection
	for id in costs():
		levels[id] = 0
	if collection:
		belt.set_build({},["","",""],["",""])

static func integer(v: Variant, high := LIMIT) -> bool:
	return (v is int or v is float) and v >= 0 and v <= high and v == int(v)

func bonuses(milestones: RefCounted) -> void:
	_money = milestones.money_percent()
	_bag = milestones.bag_percent()
	_power = milestones.power_percent()
	_speed = milestones.speed_percent()

func level(id: String) -> int:
	if belt.ring and id in Belt.Ring.PASSIVES:
		return belt.skill_level(id)
	if Skills.is_plugin(id):
		return belt.skill_level(id)
	return int(levels.get(HOTEL.get(id,id),0))

func costs() -> Dictionary:
	return Trial.COSTS if collection else COSTS

func max_level(id: String) -> int:
	if belt.ring and id in Belt.Ring.PASSIVES:
		return Belt.Ring.limit(id)
	if Skills.is_plugin(id):
		return Skills.max_stage(id)
	return costs().get(id,[]).size()

## Number of purchases in the next named tier. A fitting already covered
## by a retained stat is skipped, leaving one purchase for that tier.
func part_count(id: String) -> int:
	if not collection:
		return 1
	var count := Trial.parts(id,level(id))
	return 1 if count == 2 and not half(id) and not _half_works(id) else count

func part_index(id: String) -> int:
	if id == "pull" and _pull_parts:
		return _pull_parts
	return int(half(id))

func progress(id: String) -> float:
	var part := part_index(id)
	return level(id) + (float(part)/part_count(id) if part else 0.0)

func _steps_to(id: String, tier: int) -> int:
	if not collection:
		return tier
	var steps := Trial.TUNE_COST.size() if id == "motor" else 0
	for i in tier:
		steps += Trial.parts(id,i)
	return steps

## Absolute position on the retail track, including fittings covered by
## gifts, hotel service and converted gear. Refunds use actual receipts.
func step_index(id: String) -> int:
	if collection and id == "motor" and not levels.motor:
		var tune := next_tune()
		return tune if tune >= 0 else Trial.TUNE_COST.size()
	return _steps_to(id,level(id)) + part_index(id)

func step_count(id: String) -> int:
	return _steps_to(id,max_level(id))

func half(id: String) -> bool:
	return collection and halves.has(id) and Trial.parts(id,level(id)) == 2

## The next purchase is only the first half of a tier. A half that a retained
## classic stat would hide is not sold: that tier stays one purchase.
func half_next(id: String) -> bool:
	return not half(id) and part_count(id) == 2

func _half_works(id: String, previous := false) -> bool:
	match id:
		"bag":
			return Bags.base_slots(levels.bag,0,true) > _bag_floor()
		"motor":
			return Trial.at(Trial.OLD_BASE_PULL if previous else Trial.BASE_PULL,levels.motor,true)>former_power
		"speed":
			return _frequency_cadence(true) < float(_retained.get("cadence",1.0))-0.000001
		"wide":
			return 0.74+Trial.at(Trial.WIDE_M,levels.wide,true) > former_radius+0.000001
		"walk":
			return Trial.at(Trial.WALK_MPS,levels.walk,true) > Stride.walk_speed(int(_retained.get("walk",0)))+0.000001
	return true

func _frequency_cadence(halfway: bool) -> float:
	return Trial.BASE_CADENCE_SECONDS*100.0/Trial.at(Trial.FREQUENCY_PERCENT,levels.speed,halfway)

func _stat(table: Array, id: String) -> float:
	return Trial.at(table,int(levels[id]),half(id))

## A classic compressor may already deliver more than the first few fittings.
func next_tune() -> int:
	if collection and not levels.motor:
		for i in range(motor_steps,Trial.TUNE_PULL.size()):
			if Trial.TUNE_PULL[i] > former_power:
				return i
	return -1

## The exact next purchase, including stock tunes and partial tiers.
func price(id: String) -> int:
	if collection and id not in Trial.EQUIPMENT:
		return -1
	if Skills.is_plugin(id):
		return Skills.stage_cost(id, belt.skill_level(id))
	if id == "motor":
		var tune := next_tune()
		if tune >= 0:
			return Trial.TUNE_COST[tune]
	if level(id) >= max_level(id):
		return -1
	if part_count(id) > 1:
		return Trial.part_price(id,level(id),part_index(id))
	return costs()[id][level(id)]

func requires_vacuum(id: String) -> bool:
	if Skills.is_plugin(id):
		return bool(Skills.spec(id).get("requires_vacuum", false)) and not levels.vacuum
	return not levels.vacuum and id not in ["vacuum","walk","sprint","find"] and not (collection and id == "bag")

func _available(id: String, waive_cost: bool) -> bool:
	var cost := price(id)
	return cost >= 0 and (waive_cost or cost <= cash) and not requires_vacuum(id)

func affordable(id: String) -> bool:
	return _available(id,false)

func eligible_free_upgrades() -> Array[String]:
	var eligible: Array[String] = []
	var candidates := Trial.EQUIPMENT if collection else SUPPLIES + ABILITIES
	# Insert after equal prices to preserve the equipment order on ties.
	for id: String in candidates:
		var cost := price(id)
		if cost < 0 or requires_vacuum(id):
			continue
		var index := 0
		while index < eligible.size() and price(eligible[index]) <= cost:
			index += 1
		eligible.insert(index,id)
		if eligible.size() > 3:
			eligible.pop_back()
	return eligible

## The step is the position before accepting the prize. A purchase while
## the card is open invalidates it even if the named tier hasn't changed.
func preview_upgrade(id: String) -> Dictionary:
	if not _available(id,true):
		return {}
	var label: String = LABELS.get(id,id.capitalize())
	var tier := level(id)+1
	var part := part_index(id)+1
	var parts := part_count(id)
	var tune := next_tune()+1 if id=="motor" else 0
	var title_text := "%s Tier %d" % [label,tier]
	if tune:
		title_text = "Motor tune %d/%d" % [tune,Trial.TUNE_COST.size()]
	elif parts > 1:
		title_text += " · Part %d/%d" % [part,parts]
	return {"id":id,"label":label,"next_level":tier,"text":title_text,"step":step_index(id),
		"part":part,"parts":parts,"tune":tune,"price":price(id)}

## Use the live purchase path on a disposable kit for shop comparisons.
## Even a locked item can show what it will do once the vacuum is owned.
func preview_kit(id: String) -> RefCounted:
	if price(id) < 0:
		return self
	var copy = get_script().new(collection)
	copy.items = items.duplicate()
	copy._power = _power
	copy._bag = _bag
	copy._money = _money
	copy._speed = _speed
	if not copy.restore(snapshot()):
		return self
	copy.belt.training = belt.training.duplicate()
	if requires_vacuum(id):
		copy.levels.vacuum = 1
	return copy if copy._equip(id) else self

func pick_random_free_upgrade(rng: RandomNumberGenerator = null) -> Dictionary:
	var eligible := eligible_free_upgrades()
	if eligible.is_empty():
		return {}
	var index := rng.randi_range(0,eligible.size()-1) if rng else randi_range(0,eligible.size()-1)
	return preview_upgrade(eligible[index])

func grant_free_upgrade(id: String, expected_step := -1) -> bool:
	if expected_step != -1 and step_index(id) != expected_step:
		return false
	var tune := next_tune() if id == "motor" else -1
	if not _available(id,true) or not _equip(id):
		return false
	if not serviced:
		if id=="vacuum":
			_service_gifts |= 1
		elif tune >= 0:
			_tune_gifts |= 1 << tune
		elif id=="motor" and levels.motor<=SERVICE_MOTOR and not half(id):
			_service_gifts |= 1 << levels.motor
	return true

func buy(id: String) -> bool:
	if not affordable(id):
		return false
	var cost := price(id)
	if not _equip(id):
		return false
	cash -= cost
	return true

func _equip(id: String) -> bool:
	if Skills.is_plugin(id):
		return belt.set_skill_level(id, belt.skill_level(id) + 1)
	if id=="motor":
		var tune := next_tune()
		if tune>=0:
			motor_steps = tune+1
			return true
	var prior := level(id)
	var prior_part := part_index(id)
	var parts := part_count(id)
	if parts == 3 and prior_part < 2:
		_pull_parts += 1
		return true
	if parts == 2 and not prior_part:
		halves[id] = true
	else:
		levels[id] = prior+1
		halves.erase(id)
		if id == "pull":
			_pull_parts = 0
	if not _configure():
		levels[id] = prior
		if parts == 3:
			_pull_parts = prior_part
		elif prior_part:
			halves[id] = true
		else:
			halves.erase(id)
		_configure()
		return false
	return true

## Both hotels clean earns an optional free shop fitting. The same credit
## is returned for each covered part already paid for, exactly once.
func service_ready(cleared: bool) -> bool:
	return cleared and not serviced and (levels.motor < SERVICE_MOTOR or service_refund() > 0)

func service_refund() -> int:
	if serviced:
		return 0
	var refund: int = costs().vacuum[0] if levels.vacuum and not (_service_gifts & 1) else 0
	for i in motor_steps:
		if Trial.TUNE_PULL[i] > former_power and not (_tune_gifts & (1 << i)):
			refund += Trial.TUNE_COST[i]
	for i in mini(SERVICE_MOTOR, levels.motor):
		if not (_service_gifts & (1 << (i+1))):
			refund += costs().motor[i]
	return refund

func claim_service(cleared: bool) -> bool:
	if not service_ready(cleared):
		return false
	cash += service_refund()
	motor_steps = 0
	_service_gifts = 0
	_tune_gifts = 0
	levels.vacuum = 1
	levels.motor = maxi(SERVICE_MOTOR,levels.motor)
	serviced = true
	return true

func _configure() -> bool:
	if not belt.configure(levels,legacy_capacitor):
		return false
	stride.collection = collection
	stride.retained_walk = int(_retained.get("walk",0))
	stride.retained_sprint = int(_retained.get("sprint",0))
	stride.walk_level = levels.walk
	stride.sprint_level = levels.sprint
	stride.walk_half = half("walk")
	stride.sprint_half = half("sprint")
	return true

func trying() -> bool:
	return demo_held and demo > 0 and not levels.vacuum

func machine() -> int:
	# The first fitting installs the new head, the second completes its
	# power. In particular the Nautilus inlet is usable at the Tidal pumps.
	return maxi(0,levels.motor+int(half("motor"))-3)

func title() -> String:
	return TRAIL[machine()] if levels.vacuum else "By hand"

func _bag_floor() -> int:
	return maxi(former_capacity, _old_bag)

func base_slots() -> int:
	if collection:
		return Bags.base_slots(level("bag"),_bag_floor(),half("bag"))
	var base: int = STORAGE[levels.motor] if levels.vacuum else 18
	var pack := base + base*int(levels.bag)/4
	if hotel_tiers and levels.motor == 0:
		pack += (SHIFT_SLOTS - base/4) * hotel_tiers
	return maxi(former_capacity,pack)

func bag_percent() -> int:
	return _bag

func wall_slots() -> int:
	if collection:
		return Bags.wall_slots(items)
	var bonus := 15 if items.has("skate") else 0
	for key in items:
		if str(key).begins_with("key"):
			bonus += 1
	return bonus

func capacity() -> int:
	return base_slots()*_bag/100 + wall_slots()

## Room 101's skate: ten percent more speed on foot, in every hall. Unlike its
## fifteen bag slots it is still worth having at the end of the campaign.
const SKATE_PERCENT := 10

func foot_percent() -> int:
	return _speed + (SKATE_PERCENT if items.get("skate",false) == true else 0)

func walk_mps() -> float:
	return stride.walking(foot_percent())

func sprint_mps() -> float:
	return stride.sprinting(foot_percent())

func sprint_seconds() -> float:
	return stride.tank()

func direct_bonus() -> float:
	return snappedf(_stat(Trial.REACH_M,"reach"),0.01) if collection and levels.vacuum else 0.0

func pull_percent() -> int:
	if _pull_parts:
		var base: int = Trial.PULL_PERCENT[levels.pull]
		return base + (int(Trial.PULL_PERCENT[levels.pull+1])-base)*_pull_parts/3
	return int(_stat(Trial.PULL_PERCENT,"pull")) if collection else 100

func _scaled_pull() -> int:
	var base: int = Trial.TUNE_PULL[motor_steps-1] if motor_steps and not levels.motor else int(_stat(Trial.BASE_PULL,"motor"))
	# The original compressor stays in the import proof. Apply the Collection
	# ceiling before Pull Power, perks, chains and temporary abilities.
	return mini(maxi(former_power,base),Trial.BASE_PULL[-1]) * pull_percent()

# Productive pulses alternate two integer sizes. Apply the permanent perk
# to each size before weighting, just as power() does on the floor.
func mean_power_hundredths() -> int:
	if not collection or not levels.vacuum:
		return power()*100
	var units := _scaled_pull()
	var whole := units/100
	var tail := units%100
	return (whole*_power/100)*(100-tail) + ((whole+1)*_power/100)*tail


func power(chain := 0) -> int:
	if not levels.vacuum and not trying():
		return 1
	var base := maxi(former_power,int(PULL[levels.motor]) + (3*int(levels.speed) if levels.motor < 3 else 0))
	if collection:
		base = (_scaled_pull()+_pull_remainder)/100
	base = maxi(1,base*_power/100)
	return base + base*clampi(chain/6,0,4)/4

# The ability card and the actual shot use the same active modifiers.
# Service piles are a separate repair job and never enter the sale bag.
func shock_power(context: Dictionary = {}) -> int:
	var amount := power(int(context.get("chain",0)))*belt.shock_multiplier()
	if context.get("coach",false) and machine()!=8:
		amount += amount/4
	if context.get("wind",false):
		amount += amount/2
	return amount*3 if context.get("rollers",false) else amount

## Socket binding for the shop. Saved with the belt, no level change.
func equip_skill(slot_index: int, id: String) -> bool:
	return belt.equip(slot_index, id)

## Pieces one cast of a plug-in skill can take, with the same active
## modifiers as shock_power. Zero while the skill is not owned.
func skill_power(id: String, context: Dictionary = {}) -> int:
	var amount := maxi(1, power(int(context.get("chain",0)))) * Skills.stage_multiplier(id, level(id))
	if not belt.ring and belt.training.has(id):
		amount = (amount * Belt.Training.CAPACITY[belt.training[id]] + 99) / 100
	if context.get("coach",false) and machine()!=8:
		amount += amount/4
	if context.get("wind",false):
		amount += amount/2
	return amount*3 if context.get("rollers",false) else amount

func skill_radius(id: String, extra := 0.0) -> float:
	var r := Skills.stage_radius(id, level(id))
	return 0.0 if r <= 0.0 else r + (1.0 if items.has("lens") else 0.0) + extra

func shock_reach(seals := 0.0) -> float:
	return belt.shock_radius() + (1.0 if items.has("lens") else 0.0) + seals

## A hand takes what lies together, twice a second.
const HAND_SECONDS := 0.48
const HAND_REACH_M := 0.72
const HANDFUL := 3

func radius() -> float:
	if not levels.vacuum and not trying():
		return HAND_REACH_M
	if collection:
		return maxf(former_radius,0.74 + _stat(Trial.WIDE_M,"wide"))
	return maxf(former_radius,0.74 + 0.32 * levels.wide + 0.15 * levels.motor)

## Permanent vacuum sweep shown by Supplies, before chain or active abilities.
## Keep the base radius separate for the collector and non-vacuum tools.
func sweep_radius() -> float:
	return radius() + (0.8 if levels.vacuum and items.has("impeller") else 0.0)

## Widen ordinary sweeps through the last piles. Every room starts with
## the full purchased radius. The bonus is local to that floor and is
## reconstructed from its saved cleanup count, including on a return trip.
func floor_radius(swept: int, total: int) -> float:
	var base := sweep_radius()
	if not collection or not levels.vacuum or not levels.wide or total<=0 or swept*100<=total*Trial.WIDE_START:
		return base
	var amount := inverse_lerp(Trial.WIDE_START,Trial.WIDE_FULL,100.0*swept/total)
	return base+_stat(Trial.WIDE_M,"wide")*Trial.WIDE_FINISH*minf(1.0,amount)

func cadence() -> float:
	if not levels.vacuum and not trying():
		return HAND_SECONDS
	if collection:
		var fitted := _frequency_cadence(half("speed"))
		if _retained.is_empty():
			return fitted
		# A faster classic interval already credits every Fast Motor tier.
		var fastest: float = Trial.BASE_CADENCE_SECONDS*100.0/Trial.FREQUENCY_PERCENT[-1]
		return clampf(_retained.cadence,fastest,fitted)
	return maxf(0.060,0.19/(1.0+0.34*levels.speed+0.10*levels.motor))

func unload_seconds() -> float:
	if collection:
		return minf(float(_retained.get("unload",2.8)),_stat(Trial.UNLOAD_SECONDS,"empty"))
	return 2.8/(1.0+levels.empty*0.65)

func transfer_seconds() -> float:
	return _stat(Trial.TRANSFER_SECONDS,"empty") if collection else 2.0 * level("empty")

func tick_transfer(delta: float) -> void:
	if not transfer_armed and transfer_left>0.0:
		transfer_left = maxf(0.0,transfer_left-delta)
		if transfer_left<0.000001:
			transfer_left = 0.0

func ordinary_limit(base: int) -> int:
	var limit := belt.pull_limit(base)
	return limit+limit/2 if transfer_left>0.0 else limit

func record_intake(n: int, shock: bool) -> bool:
	if n>0 and not shock:
		transfer_armed = false
		if collection and levels.vacuum:
			_pull_remainder = (_pull_remainder + _scaled_pull())%100
			if belt.ring:
				return belt.effects.pulled(n,cadence(),belt.training)
	return belt.record_pull(n,shock)

func step(delta: float, moving: bool, shift: bool) -> float:
	return stride.step(delta,moving,shift,foot_percent())

# Only the equipped Tip Jar and permanent pay perk set the sale rate.
# Origin still matters for the optional ship, never for new paper prices.
func _base_cents() -> int:
	if collection:
		return maxi(int(_retained.get("cents",100)),int(_stat(Trial.TIP_CENTS,"tips")))
	return (1 + int(levels.tips))*100

# The shift mirror stores only guaranteed whole dollars per hotel piece.
# The actual payout includes cents and keeps sub-dollar change across sales.
func piece_value() -> int:
	return _base_cents()/100

## Exact sale value in millionths of a dollar. With the legacy +50% perk
## and half a Tip Jar tier, one piece can pay a fraction of a cent.
func sale_units(pieces := 1) -> int:
	return pieces*_base_cents()*_money*(DOLLAR/10000)

func cents_per_piece() -> int:
	return sale_units()/(DOLLAR/100)

func hotel_value(_room: int) -> int:
	return piece_value()

func deposit_hotel(pieces: int, room: int) -> bool:
	if room not in [0,1] or pieces <= 0 or count+pieces > capacity():
		return false
	hotel_due += pieces*hotel_value(room)
	hotel_count += pieces
	count += pieces
	return true

func deposit(pieces: int) -> bool:
	if pieces <= 0 or count+pieces > capacity():
		return false
	count += pieces
	return true

func freight() -> int:
	return count-hotel_count

func donate(pieces: int) -> bool:
	if pieces <= 0 or pieces > freight():
		return false
	count -= pieces
	return true

func _amount() -> int:
	# Reprice the whole bag together, even if Tip Jar was bought while full.
	# Honour a higher hotel promise made by the previous build. New deposits
	# never create a premium because the Tip Jar can only increase this run.
	var owed_cents := maxi(0,hotel_due*100-hotel_count*_base_cents())
	# A split save's tail already left the bag before this campaign existed.
	# Finish that fractional sale at its original rate once, with freight.
	var tail := split_tail*(10+split_tips)*_money if freight() else 0
	return carry + sale_units(count) + owed_cents*_money*(DOLLAR/10000) + tail

func saved_pending(data: Dictionary) -> int:
	if data.has("rate_version"):
		return pending()
	# An unversioned campaign duplicated its original quote on the hotel
	# ledger. Verify it before accepting the slot, then use the new rate.
	var bulk := freight()+split_tail if freight() else 0
	return (carry + hotel_due*_money*10000 + bulk*(10+int(levels.tips))*_money)/DOLLAR

func pending() -> int:
	return _amount()/DOLLAR

func unload() -> int:
	if count <= 0:
		return 0
	var due := _amount()
	var paid := due/DOLLAR
	if freight():
		split_tail = 0
		split_tips = 0
	carry = due%DOLLAR
	cash += paid
	if paid>0:
		transfer_left = transfer_seconds()
		transfer_armed = transfer_left>0.0
	count = 0
	hotel_count = 0
	hotel_due = 0
	return paid

## Pieces sold without passing the bag, at the price of any other sale.
func sell_direct(pieces: int) -> int:
	var due := carry + sale_units(pieces)
	carry = due%DOLLAR
	cash += due/DOLLAR
	return due/DOLLAR

func snapshot() -> Dictionary:
	var state := {"rate_version":RATE_VERSION,"levels":levels.duplicate(),"cash":cash,"count":count,"hotel_count":hotel_count,
		"hotel_due":hotel_due,"carry":carry,"split_tail":split_tail,"split_tips":split_tips,
		"transfer_left":transfer_left,"transfer_armed":transfer_armed,
		"serviced":serviced,"belt":belt.snapshot(),"stride":stride.snapshot(),"former_power":former_power,
		"hotel_tiers":hotel_tiers,"former_capacity":former_capacity,"former_radius":former_radius,"legacy_capacitor":legacy_capacitor}
	if not boss_help.is_empty():
		state.boss_help = boss_help.duplicate()
	if _service_gifts:
		state.service_gifts = _service_gifts
	if collection:
		state.collection = COLLECTION_FORMAT
		state.motor_steps = motor_steps
		state.retained = _retained.duplicate()
		state.pull_remainder = _pull_remainder
		if _pull_parts:
			state.pull_parts = _pull_parts
		if _tune_gifts:
			state.tune_gifts = _tune_gifts
		if _old_bag > Bags.base_slots(levels.bag,former_capacity,half("bag")):
			state.old_bag = _old_bag
		var parts := {}
		for id: String in halves:
			if half(id):
				parts[id] = true
		if not parts.is_empty():
			state.halves = parts
	return state

## Restore into a new instance after binding the item archive and permanent
## multipliers. Callers publish the new instance only after all checks pass.
func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("levels") is Dictionary:
		return false
	var old_kit: bool = collection and data.get("collection")==2
	var previous: bool = collection and data.get("collection") != COLLECTION_FORMAT
	if (not collection or previous) and (data.has("old_bag") or data.has("pull_parts") or data.has("tune_gifts")):
		return false
	if data.levels.size() != costs().size()-int(old_kit):
		return false
	if collection:
		if not integer(data.get("collection"),COLLECTION_FORMAT) or data.collection < 2 or data.get("rate_version") != RATE_VERSION:
			return false
		if old_kit and (data.has("motor_steps") or data.levels.has("luck")):
			return false
		if not old_kit and not integer(data.get("motor_steps"),Trial.TUNE_COST.size()):
			return false
		motor_steps = int(data.get("motor_steps",0))
		if not integer(data.get("pull_remainder"),99) or not _valid_retained(data.get("retained")):
			return false
		_retained = data.retained.duplicate()
		_pull_remainder = int(data.pull_remainder)
	elif data.has("collection") or data.has("retained") or data.has("pull_remainder") or data.has("halves") or data.has("motor_steps"):
		return false
	if data.has("rate_version") and (not integer(data.rate_version,RATE_VERSION) or data.rate_version!=RATE_VERSION):
		return false
	var help = data.get("boss_help",{})
	if not help is Dictionary:
		return false
	for id in help:
		if id not in ["tonic","second_try"] or not help[id] is bool:
			return false
	boss_help = help.duplicate()
	for id in costs():
		if old_kit and id=="luck":
			levels.luck = 0
			continue
		# The persisted cash ledger can contain the ten legacy tiers.
		if not integer(data.levels.get(id),costs()[id].size()):
			return false
		levels[id] = int(data.levels[id])
	if not data.get("belt") is Dictionary or not integer(data.belt.get("version"),2):
		return false
	if collection and data.belt.version == 1:
		# Validate the original charges/timers before Journey converts a v1 belt.
		belt.ring = false
		levels.find = 1
	if collection and int(_retained.get("cents",100))>100 and level("tips")!=max_level("tips"):
		return false
	# Missing in saves from before tiers were sold in halves.
	var parts = data.get("halves",{})
	if not parts is Dictionary:
		return false
	for id in parts:
		if not id is String or not parts[id] is bool or not parts[id] or Trial.parts(id,level(id),previous) != 2:
			return false
	halves = parts.duplicate()
	if data.has("pull_parts"):
		if not integer(data.pull_parts,2) or not data.pull_parts or Trial.parts("pull",levels.pull) != 3:
			return false
		_pull_parts = int(data.pull_parts)
	for id in levels:
		if levels[id] and requires_vacuum(id):
			return false
	for key in ["cash","count","hotel_count","hotel_due","carry","former_power","former_capacity","legacy_capacitor"]:
		if not integer(data.get(key)):
			return false
		set(key,int(data[key]))
	if not integer(data.get("hotel_tiers",0),mini(3,levels.bag)):
		return false
	hotel_tiers = int(data.get("hotel_tiers",0))
	if collection and (hotel_tiers or level("bag") < Bags.credited_level(former_capacity,previous)):
		return false
	if previous:
		# Check held paper against the exact original capacity before crediting
		# any rungs from the new table. All other bag sizes are unchanged.
		_old_bag = Bags.OLD_SLOTS.get(levels.bag,0)
	elif data.has("old_bag"):
		if not integer(data.old_bag) or int(data.old_bag) not in Bags.OLD_SLOTS.values():
			return false
		_old_bag = int(data.old_bag)
		if levels.bag != Bags.credited_level(_old_bag) or _old_bag <= Bags.base_slots(levels.bag,former_capacity,half("bag")):
			return false
	if not integer(data.get("split_tail",0),999):
		return false
	split_tail = int(data.get("split_tail",0))
	# Old unified saves only retain the merged tier. Preserve exactly the
	# rate quoted on their last save, even when the bag has no freight.
	var quoted := level("tips") if split_tail else 0
	if collection:
		quoted = mini(4,piece_value()-1) if split_tail else 0
		if not data.has("split_tips"):
			return false
	if data.has("split_tips") and (not data.has("rate_version") or not integer(data.split_tips,quoted)):
		return false
	split_tips = int(data.get("split_tips",quoted))
	if data.has("transfer_left") != data.has("transfer_armed"):
		return false
	var left = data.get("transfer_left",0.0)
	var armed = data.get("transfer_armed",false)
	if not (left is float or left is int) or not is_finite(left) or left<0.0 or left>transfer_seconds() \
			or not armed is bool or (armed and (left<=0 or fmod(float(left),1.0 if collection else 2.0)!=0)):
		return false
	transfer_left = float(left)
	transfer_armed = armed
	if not data.get("serviced",false) is bool:
		return false
	serviced = data.get("serviced",false)
	if motor_steps and (not levels.vacuum or serviced or Trial.TUNE_PULL[motor_steps-1]<=former_power):
		return false
	if serviced and levels.motor < SERVICE_MOTOR:
		return false
	# A motor requires the vacuum and every earlier tier, so the owned bits are contiguous.
	var covered: int = 0 if serviced else levels.vacuum + mini(SERVICE_MOTOR,levels.motor)
	if not integer(data.get("service_gifts",0),(1 << covered)-1):
		return false
	_service_gifts = int(data.get("service_gifts",0))
	if not integer(data.get("tune_gifts",0),(1 << motor_steps)-1):
		return false
	_tune_gifts = int(data.get("tune_gifts",0))
	for i in motor_steps:
		if (_tune_gifts & (1 << i)) and Trial.TUNE_PULL[i] <= former_power:
			return false
	var r = data.get("former_radius")
	if not (r is float or r is int) or not is_finite(r) or r < 0.0 or r > 10.0:
		return false
	former_radius = float(r)
	for id: String in halves:
		# A valid paid drive head can now lie under a classic compressor.
		# Keep the head on later reads even when the new midpoint is lower.
		if _half_works(id,previous):
			continue
		if previous or id != "motor" or not _half_works(id,true) or Trial.BASE_PULL[levels.motor+1] <= former_power:
			return false
	if carry >= DOLLAR or hotel_count > 1900 or hotel_count > count or hotel_due > hotel_count*6 \
			or hotel_due < hotel_count or former_capacity > 120000000 or former_power > 1000000 \
			or legacy_capacitor > 3 or count > capacity():
		return false
	if not _configure() or not belt.restore(data.belt):
		return false
	if belt.ring and levels.find != belt.skill_level("find"):
		return false
	if not data.has("stride"):
		stride.reset() # Old saves never recorded fatigue.
	elif not stride.restore(data.stride):
		return false
	if previous:
		levels.bag = maxi(levels.bag,Bags.credited_level(_bag_floor()))
		if halves.has("pull") and Trial.parts("pull",levels.pull) == 3:
			halves.erase("pull")
			_pull_parts = 2
		if half("motor") and Trial.BASE_PULL[levels.motor+1] <= former_power:
			# The fitted head already supplies the entire new tier.
			halves.erase("motor")
			levels.motor += 1
	return true

# Immutable conversion terms mirrored with the imported route entitlement.
# Record fractional timers as integer microseconds across JSON round trips.
func legacy_terms() -> Dictionary:
	if _retained.is_empty():
		return {}
	return {"base":former_capacity, "power":former_power, "radius_um":roundi(former_radius*1000000),
		"capacitor":legacy_capacitor, "walk":int(_retained.walk), "sprint":int(_retained.sprint),
		"pulse_us":roundi(_retained.cadence*1000000), "unload_us":roundi(_retained.unload*1000000),
		"cents":int(_retained.cents)}


static func _valid_retained(v: Variant) -> bool:
	if not v is Dictionary:
		return false
	if v.is_empty():
		return true
	if v.size()!=5 or not integer(v.get("walk"),4) or not integer(v.get("sprint"),4):
		return false
	if not integer(v.get("cents"),500) or v.cents<100 or int(v.cents)%100:
		return false
	for key in ["cadence","unload"]:
		if not (v.get(key) is int or v.get(key) is float) or not is_finite(v[key]):
			return false
	return v.cadence>=0.060 and v.cadence<=0.84 and v.unload>=0.5 and v.unload<=2.8

## The old model has passed every validator including the duplicate pending
## quote. Convert before a loaded model is published, never during a sale.
func adopt_collection() -> bool:
	if collection:
		return false
	var raw := base_slots()
	var old_rate := _base_cents()
	var step := cadence()
	var drain := unload_seconds()
	var span := radius()
	var paid := levels.duplicate()
	if levels.vacuum:
		var extra := 3*int(levels.speed) if levels.motor<3 else 0
		former_power = maxi(former_power,int(PULL[levels.motor])+extra)
		former_radius = span
	former_capacity = raw
	hotel_tiers = 0
	_retained = {"walk":paid.walk,"sprint":paid.sprint,"cadence":step,"unload":drain,"cents":old_rate}
	levels.bag = Bags.credited_level(raw)
	levels.pull = 0
	levels.reach = 0
	levels.luck = 0
	levels.find = 1
	# Any paid legacy tip already meets or exceeds the trial's maximum.
	levels.tips = Trial.COSTS.tips.size() if paid.tips else 0
	if paid.vacuum:
		while levels.speed < Trial.COSTS.speed.size() and Trial.BASE_CADENCE_SECONDS*100.0/Trial.FREQUENCY_PERCENT[levels.speed+1] >= step-0.000001:
			levels.speed += 1
		while levels.wide < Trial.COSTS.wide.size() and 0.74+Trial.WIDE_M[levels.wide+1] <= span+0.000001:
			levels.wide += 1
	while levels.walk < Trial.COSTS.walk.size() and Trial.WALK_MPS[levels.walk+1] <= Stride.walk_speed(paid.walk)+0.000001:
		levels.walk += 1
	# Match the old Q multiplier, radius and charge cost. C/X currently
	# in flight retain their *fired* tier and exact seconds independently.
	levels.shock = [0,1,3,5,7][paid.shock]
	levels.overdrive = [0,1,4,6,9][paid.overdrive]
	levels.magnet = [0,1,4,6,9][paid.magnet]
	belt.convert_active_casts()
	collection = true
	return _configure()
