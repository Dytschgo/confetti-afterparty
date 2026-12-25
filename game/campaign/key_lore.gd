class_name KeyLore
extends RefCounted
## Unique room-key names, GLB paths, and next-room hint descriptions written
## so every key previews the venue waiting beyond the next threshold.

const KEY_DIR := "res://assets/props/keys/"

## Indexed by Tour stage (0..8) matching key101..key109 and VenueIdentity.ORDER:
## 0 Sunrise -> Winter Garden
## 1 Winter  -> Ocean Terminal
## 2 Ocean   -> Neon Arena
## 3 Neon    -> Ember Foundry
## 4 Orbital -> Tidal Observatory
## 5 Aurora  -> Confetti Works Valley
## 6 Foundry -> Orbital Pavilion
## 7 Tidal   -> Midnight Express
## 8 Express -> Aurora Grand Finale
const ENTRIES := {
	0: {
		"id": "key101",
		"glb": KEY_DIR + "key_101.glb",
		"title": "Frost-Glass Key",
		"next_room": "Winter Garden",
		"hint": "Cold to the touch, filigree shaped like greenhouse frost. Beyond the next doors, snow drifts indoors under glass—and rumor says tiny botanical tonics lie buried beneath the paper.",
		"wall_missing": "Find the Frost-Glass Key in Sunrise Ballroom   ·   Unlocks a free Store upgrade",
	},
	1: {
		"id": "key102",
		"glb": KEY_DIR + "key_102.glb",
		"title": "Harbour Helm Key",
		"next_room": "Ocean Terminal",
		"hint": "Smells faintly of sea salt and polished brass. Up ahead, ocean liners wait at the pier, baggage chutes are jammed, and the harbour cutters are revving for a race.",
		"wall_missing": "Find the Harbour Helm Key in Winter Garden   ·   Unlocks a free Store upgrade",
	},
	2: {
		"id": "key103",
		"glb": KEY_DIR + "key_103.glb",
		"title": "Synth-Star Key",
		"next_room": "Neon Arena",
		"hint": "Hums like a bass amp left on overnight. The next hall burns neon from floor to skyline—expect stage drums, star pinball, and a rooftop kart circuit built for speed.",
		"wall_missing": "Find the Synth-Star Key in Ocean Terminal   ·   Unlocks a free Store upgrade",
	},
	3: {
		"id": "key104",
		"glb": KEY_DIR + "key_104.glb",
		"title": "Sun-Forge Key",
		"next_room": "Ember Foundry",
		"hint": "Still warm from the furnace. Beyond the arena, molten glass pours through Venetian canals, overhead cranes haul hot iron, and the Sun Press stamps gold in the dark.",
		"wall_missing": "Find the Sun-Forge Key in Neon Arena   ·   Unlocks a free Store upgrade",
	},
	4: {
		"id": "key105",
		"glb": KEY_DIR + "key_105.glb",
		"title": "Abyssal Nautilus Key",
		"next_room": "Tidal Observatory",
		"hint": "Coiled like a deep-sea shell and glistening with saltwater. Next stop sits beneath an ocean dome where glowing whales cruise the glass and sunken treasure waits below.",
		"wall_missing": "Find the Abyssal Nautilus Key in Orbital Pavilion   ·   Unlocks a free Store upgrade",
	},
	5: {
		"id": "key106",
		"glb": KEY_DIR + "key_106.glb",
		"title": "Confetti Works Master Key",
		"next_room": "Confetti Works Valley",
		"hint": "Stamped with twin smokestacks and a folded paper crane. This opens the service exit to the valley itself—four roaring factories and the Proprietor who started this mess.",
		"wall_missing": "Find the Confetti Works Master Key in Aurora Grand Finale   ·   Unlocks a free Store upgrade",
	},
	6: {
		"id": "key107",
		"glb": KEY_DIR + "key_107.glb",
		"title": "Celestial Orrery Key",
		"next_room": "Orbital Pavilion",
		"hint": "Balanced on tiny interlocking brass rings. Past the foundry doors, miniature planets orbit overhead, an eclipse waits to align, and rocket gliders tear through an ice belt.",
		"wall_missing": "Find the Celestial Orrery Key in Ember Foundry   ·   Unlocks a free Store upgrade",
	},
	7: {
		"id": "key108",
		"glb": KEY_DIR + "key_108.glb",
		"title": "Conductor's Express Key",
		"next_room": "Midnight Express",
		"hint": "A winged rail wheel with a ruby lantern glint. Ahead lies the alpine concourse—switching tracks at Clocktower Junction, velvet Pullman cars, and a steam run up the summit.",
		"wall_missing": "Find the Conductor's Express Key in Tidal Observatory   ·   Unlocks a free Store upgrade",
	},
	8: {
		"id": "key109",
		"glb": KEY_DIR + "key_109.glb",
		"title": "Aurora Crown Key",
		"next_room": "Aurora Grand Finale",
		"hint": "Cuts the light into green and violet ribbons. Only the grand polar ballroom remains now—curtains of northern light above, a hundred million scraps below, and the final door beyond.",
		"wall_missing": "Find the Aurora Crown Key in Midnight Express   ·   Unlocks a free Store upgrade",
	},
}

static func entry(stage: int) -> Dictionary:
	return ENTRIES.get(stage, ENTRIES[0])

static func glb_path(stage: int) -> String:
	return str(entry(stage).get("glb", ""))

static func title(stage: int) -> String:
	return str(entry(stage).get("title", "Room %d Key" % (101 + stage)))

static func hint(stage: int) -> String:
	return str(entry(stage).get("hint", ""))

static func next_room(stage: int) -> String:
	return str(entry(stage).get("next_room", ""))

static func load_model(stage: int) -> Node3D:
	var path := glb_path(stage)
	if not path.is_empty() and ResourceLoader.exists(path):
		var packed := ResourceLoader.load(path) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				return inst
	return null
