extends RefCounted
## Freeze only what Nick brought to this attempt. The belt owns purchases,
## training and bindings. There is no second unlock table or save record.
signal fired(id: String)

const Skills = preload("res://game/campaign/skill_registry.gd")
const Ring = preload("res://game/campaign/skill_ring.gd")
const ULTRAS: Array[String] = [
	"annihilator", "solar_guillotine", "chrono_singularity",
	"typhoon_drones", "prism_ricochet", "phantom_express"]
const POWER := [0, 60, 68, 76, 84, 92, 100]
const STAGGER := [10, 15, 20]
const FINISH := [10, 25, 40]
const SLOW_SECONDS := [0.85, 1.10, 1.40]
const RESTORE := [18, 30, 42]
const PRECISION := [40, 70, 100]
const PER_HIT := [4, 7, 10]
const RATE := 2.2
# Only the waiting time scales. Each trigger has the same payoff at every rank.
const SHOCK_POISE := 12.0
const SUPERNOVA_DAMAGE := 40.0
const MAGNET_TICKETS := 4
const WARP_CHARGE := 12.0

var ultras: Array[String] = []
var skills := {}
var rift_stagger := 0.0
var ticket_bonus := 0
var stamina_multiplier := 1.0
var passives: Array[String] = []
var cooldowns := {}
var _boost := 0.0


func _init(belt: RefCounted = null, maxed_practice := false) -> void:
	if not belt and not maxed_practice:
		return
	# Only the standalone arena has no belt and all twelve combat skills.
	# A real belt always takes precedence, including its normal slot limits.
	if not belt or belt.ring:
		for id: String in (belt.equipped_ids() if belt else ULTRAS):
			var level: int = belt.skill_level(id) if belt else Ring.limit(id)
			if id in ULTRAS and level > 0:
				ultras.append(id)
				skills[id] = profile(id,level,Ring.signature(level))
		for id: String in (belt.boss_passives() if belt else Ring.PASSIVES):
			var level: int = belt.skill_level(id) if belt else Ring.limit(id)
			if level > 0 and id in Ring.PASSIVES:
				passives.append(id)
				skills[id] = passive_profile(id,level)
		return
	for id: String in belt.equipped_ids():
		var effect := profile(id, belt.skill_level(id), belt.training.get(id, 0))
		if effect.is_empty() or skills.has(id):
			continue
		skills[id] = effect
		match id:
			"shock": rift_stagger = effect.stagger
			"magnet": ticket_bonus = effect.tickets
			"overdrive": stamina_multiplier += effect.regen * 0.01
			_: ultras.append(id)


## Every new attempt starts ready. Nothing activates until its own combat
## event succeeds. Arena timers never advance the cleaning belt.
static func passive_profile(id: String, level: int) -> Dictionary:
	if id not in Ring.PASSIVES or level < 1 or level > 3:
		return {}
	return {"tier":level,"rank":level-1,"mastered":level == 3,"cooldown":Ring.BOSS_WAIT[level]}

func ready(id: String) -> bool:
	return id in passives and not cooldowns.has(id)

func trigger(id: String) -> bool:
	if not ready(id):
		return false
	cooldowns[id] = float(skills[id].cooldown)
	if id == "overdrive":
		_boost = 5.0
	fired.emit(id)
	return true

func tick(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	_boost = maxf(0.0,_boost-delta)
	for id in cooldowns.keys():
		cooldowns[id] -= delta
		if cooldowns[id] <= 0.00000001:
			cooldowns.erase(id)

func stamina_rate() -> float:
	return 2.0 if _boost > 0.0 else stamina_multiplier

## Preserve the original active power and signature tables, including
## classic belts that trained a signature separately from its cash tier.
static func profile(id: String, tier: int, rank: int) -> Dictionary:
	if tier < 1 or (id not in ULTRAS and id not in ["shock", "magnet", "overdrive"]):
		return {}
	var top := Skills.max_stage(id)
	tier = mini(tier, top)
	rank = clampi(rank, 0, 2)
	var effect := {"tier": tier, "rank": rank, "mastered": tier == top and rank == 2}
	match id:
		"shock": effect.stagger = 0.5 * tier + rank
		"magnet": effect.tickets = 5 + tier * 3 + rank * 10
		"overdrive": effect.regen = tier + rank * 4
		_:
			effect.power = POWER[tier]
			match id:
				"annihilator": effect.stagger = STAGGER[rank]
				"solar_guillotine": effect.finish = FINISH[rank]
				"chrono_singularity": effect.slow = SLOW_SECONDS[rank]
				"typhoon_drones": effect.restore = RESTORE[rank]
				"prism_ricochet": effect.precision = PRECISION[rank]
				"phantom_express":
					effect.per_hit = PER_HIT[rank]
					effect.clears = 1 + rank
	return effect


static func benefit(id: String, effect: Dictionary) -> String:
	if effect.is_empty():
		return "Not owned"
	if effect.has("cooldown"):
		return "%s  ·  %d s" % [Ring.FIGHT[id],effect.cooldown]
	match id:
		"shock": return "Rift Tear  +%s stagger" % str(effect.stagger).trim_suffix(".0")
		"magnet": return "+%d%% ammo from blade hits" % effect.tickets
		"overdrive": return "+%d%% stamina recovery" % effect.regen
		"annihilator": return "%d stagger, double in recovery" % effect.stagger
		"solar_guillotine": return "+%d%% finisher on openings" % effect.finish
		"chrono_singularity": return "Slow for %.2f s" % effect.slow
		"typhoon_drones": return "Restore %d stamina" % effect.restore
		"prism_ricochet": return "+%d%% weak-point shots during cast" % effect.precision
		"phantom_express":
			return "+%d%% per hit, %d hazard clear%s" % [effect.per_hit, effect.clears, "" if effect.clears == 1 else "s"]
	return ""


static func value(id: String, tier: int, rank: int) -> String:
	var effect := profile(id, tier, rank)
	var prefix := "%d%% power · " % effect.power if effect.has("power") else ""
	return prefix + benefit(id, effect)
