class_name BoostRegistry
extends RefCounted
## Data-driven catalogue of timed boosts. Adding a boost anywhere in the game
## is one entry in DEFS, or one BoostRegistry.register(id, spec) call at
## runtime. BoostManager reads every field through spec(), so a missing key
## always falls back to DEFAULTS and never breaks the HUD or the kit.
##
## Fields: label (HUD name), short (compact HUD name), icon (res:// path, may
## not exist yet: the HUD draws a fallback badge), color (accent), speed_pct
## and power_pct (whole percent added on top of permanent perks), reach_m
## (metres of extra brush reach), duration (seconds), vfx_tag (in-world hook).

const DEFAULTS := {
	"label": "Boost",
	"short": "",
	"icon": "",
	"color": Color("ffe177"),
	"speed_pct": 0,
	"power_pct": 0,
	"reach_m": 0.0,
	"duration": 30.0,
	"vfx_tag": &"all",
}

const DEFS := {
	&"fruit_tonic": {
		"label": "Citrus Surge", "short": "Citrus",
		"icon": "res://assets/art/boosts/boost_speed.png", "color": Color("ffab35"),
		"speed_pct": 60, "power_pct": 40, "reach_m": 0.0, "duration": 30.0, "vfx_tag": &"speed",
	},
	&"leaf_tonic": {
		"label": "Botanical Reach", "short": "Reach",
		"icon": "res://assets/art/boosts/boost_reach.png", "color": Color("71e7a2"),
		"speed_pct": 15, "power_pct": 20, "reach_m": 0.8, "duration": 30.0, "vfx_tag": &"reach",
	},
	&"venue_boost": {
		"label": "Venue Surge", "short": "Venue",
		"icon": "res://assets/art/boosts/boost_venue.png", "color": Color("49deff"),
		"speed_pct": 35, "power_pct": 35, "reach_m": 0.35, "duration": 30.0, "vfx_tag": &"venue",
	},
	&"speed_surge": {
		"label": "Turbo Stride", "short": "Turbo",
		"icon": "res://assets/art/boosts/boost_speed.png", "color": Color("ffab35"),
		"speed_pct": 50, "power_pct": 0, "reach_m": 0.0, "duration": 25.0, "vfx_tag": &"speed",
	},
	&"suction_surge": {
		"label": "Vortex Pull", "short": "Vortex",
		"icon": "res://assets/art/boosts/boost_power.png", "color": Color("39f4ce"),
		"speed_pct": 0, "power_pct": 60, "reach_m": 0.5, "duration": 25.0, "vfx_tag": &"power",
	},
	&"golden_rush": {
		"label": "Golden Rush", "short": "Golden",
		"icon": "res://assets/art/boosts/boost_all.png", "color": Color("ffe177"),
		"speed_pct": 50, "power_pct": 50, "reach_m": 0.6, "duration": 30.0, "vfx_tag": &"all",
	},
}

# Runtime additions and overrides. Shared by every manager in the process.
static var _extra := {}


## Adds or replaces a boost definition. Unknown keys are kept, so a game can
## carry its own data (a sound id, a particle preset) through active_list().
static func register(id: StringName, spec_data: Dictionary) -> void:
	if id == &"":
		return
	_extra[id] = spec_data.duplicate(true)


static func unregister(id: StringName) -> void:
	_extra.erase(id)


static func has(id: StringName) -> bool:
	return _extra.has(id) or DEFS.has(id)


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in DEFS:
		out.append(id)
	for id in _extra:
		if not DEFS.has(id):
			out.append(id)
	return out


## The full definition with every default filled in. Unknown ids still
## return a usable spec named after the id, so a typo never crashes play.
static func spec(id: StringName) -> Dictionary:
	var out := DEFAULTS.duplicate(true)
	if DEFS.has(id):
		out.merge(DEFS[id], true)
	else:
		out.label = str(id).capitalize()
	if _extra.has(id):
		out.merge(_extra[id], true)
	if str(out.short).is_empty():
		out.short = str(out.label).get_slice(" ", 0)
	return out
