extends RefCounted
## What the skill pages say about a skill. Every number comes from the tables
## the rooms and the fight read; only the sentences live here.
const Skills = preload("res://game/campaign/skill_registry.gd")
const Ring = preload("res://game/campaign/skill_ring.gd")
const Build = preload("res://game/campaign/boss_build.gd")
const CLEAN := {
	"phantom_express": "Send a train straight ahead to sweep a wide lane.",
	"typhoon_drones": "Send a squad of drones to clean nearby piles on their own.",
	"annihilator": "Blast a circle at your crosshair and collect the paper in it.",
	"solar_guillotine": "Drop a blazing sword on a pile and collect the paper around it.",
	"prism_ricochet": "Fire a beam that jumps from pile to pile, collecting paper with every hit.",
	"chrono_singularity": "Open a vortex at your crosshair and draw the paper into one point."}
const FIGHT := {
	"phantom_express": "Each hit builds damage. The train also clears incoming hazards.",
	"typhoon_drones": "The swarm attacks the Proprietor and restores your stamina.",
	"annihilator": "Break the Proprietor’s poise. A hit during recovery deals double stagger.",
	"solar_guillotine": "Land the final strike in an opening for extra damage.",
	"prism_ricochet": "Shoot the exposed core during the Ultra for bonus weak-point damage.",
	"chrono_singularity": "Slow the Proprietor while the vortex tears through the arena."}
# The grey scene behind the details, where the artwork has one.
const WAKE := {"phantom_express": "wake_train", "solar_guillotine": "wake_saw", "prism_ricochet": "wake_prism"}


static func about(id: String, boss: bool, node := {}) -> String:
	if id in Ring.PASSIVES:
		return Ring.FIGHT[id] if boss else Ring.CLEAN[id]
	return (FIGHT if boss else CLEAN).get(id, str(node.get("description", "")))


static func number(value: float, digits := 1) -> String:
	var words := ("%.*f" % [digits, value])
	return words.rstrip("0").trim_suffix(".") if "." in words else words


## Rows of [name, value at `level`, value at `level` + 1]. An empty value means
## there is none: nothing owned yet, or nothing left to train.
static func figures(id: String, level: int, boss: bool) -> Array:
	var top := Ring.limit(id)
	var rows := []
	var add := func(name: String, read: Callable) -> void:
		rows.append([name, read.call(level) if level else "", read.call(level + 1) if level < top else ""])
	if id in Ring.PASSIVES:
		var waits: Array = Ring.BOSS_WAIT if boss else Ring.CLEAN_WAIT
		add.call("Cooldown", func(n: int) -> String: return "%d s" % waits[n])
		return rows
	if id not in Ring.ACTIVES:
		return rows
	if boss:
		add.call("Ultra power", func(n: int) -> String: return "%d%%" % Build.POWER[n])
		var trait_of := func(key: String, words: String) -> Callable:
			return func(n: int) -> String: return words % number(Build.profile(id, n, Ring.signature(n))[key], 2)
		match id:
			"annihilator": add.call("Stagger", trait_of.call("stagger", "%s"))
			"solar_guillotine": add.call("Finisher", trait_of.call("finish", "+%s%%"))
			"chrono_singularity": add.call("Slow duration", trait_of.call("slow", "%s s"))
			"typhoon_drones": add.call("Stamina restored", trait_of.call("restore", "%s"))
			"prism_ricochet": add.call("Weak-point bonus", trait_of.call("precision", "+%s%%"))
			"phantom_express":
				add.call("Damage per hit", trait_of.call("per_hit", "+%s%%"))
				add.call("Hazards cleared", trait_of.call("clears", "%s"))
		return rows
	match id:
		"phantom_express":
			add.call("Lane length", func(n: int) -> String: return number(Skills.Express.CORRIDOR_LENGTH[n]) + " m")
			add.call("Lane width", func(n: int) -> String: return number(Skills.Express.CORRIDOR_WIDTH[n]) + " m")
		"typhoon_drones":
			add.call("Drones", func(n: int) -> String: return str(Skills.Swarm.stage_drone_count(n)))
			add.call("Flight time", func(n: int) -> String: return number(Skills.Swarm.stage_duration(n)) + " s")
		"prism_ricochet":
			add.call("Hits", func(n: int) -> String: return str(Skills.Prism.BOUNCES[n]))
			add.call("Jump range", func(n: int) -> String: return number(Skills.Prism.HOP_RANGE[n]) + " m")
		_:
			add.call("Radius", func(n: int) -> String: return number(Skills.stage_radius(id, n)) + " m")
			add.call("Pull power", func(n: int) -> String: return "%d×" % Skills.stage_multiplier(id, n))
	add.call("Cooldown", func(n: int) -> String: return number(Skills.stage_cooldown(id, n)) + " s")
	return rows
