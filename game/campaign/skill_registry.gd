class_name SkillRegistry
extends RefCounted
## Data-driven catalogue of belt skills. The three built-ins keep their tables
## in upgrade_trials.gd and ability_belt.gd; they are listed here only so the
## HUD, the shop and the belt can name, colour and swap them. Plug-in skills
## carry their whole stage table here: register one spec and it can be bought,
## equipped on Q, C or X and fired without touching any room code.
##
## Spec fields: id, plugin (bool), name, short_desc, icon_path, accent (Color),
## charge_mode ("pulls", "burst" or "cooldown"), max_stage, requires_vacuum,
## costs (price of stage n+1 at index n), cooldowns, radii and multipliers
## (indexed by stage, index 0 = not owned), stage_names, behavior_script,
## vfx_script, sfx_pattern (printf pattern taking the stage) and mechanic
## ("aoe", "slam", "vortex" share the aimed single-transaction cast; "swarm",
## "chain" and "corridor" dispatch to their own behavior_script entry points).

const DEFAULTS := {
	"plugin": true,
	"name": "",
	"short_desc": "",
	"icon_path": "",
	"accent": Color("69f4de"),
	"charge_mode": "cooldown",
	"max_stage": 1,
	"requires_vacuum": false,
	"costs": [],
	"cooldowns": [],
	"radii": [],
	"multipliers": [],
	"stage_names": [],
	"behavior_script": "",
	"vfx_script": "",
	"sfx_pattern": "",
	"mechanic": "aoe",
}

const BUILT_IN := ["shock", "overdrive", "magnet"]
const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const Prism = preload("res://game/campaign/skills/prism_ricochet_behavior.gd")
const Express = preload("res://game/campaign/skills/phantom_express_behavior.gd")
const Swarm = preload("res://game/campaign/skills/typhoon_drones_behavior.gd")

static var _table := {}
static var _order: Array[String] = []
static var _icons := {}
static var _initialised := false
# vfx_script path -> loaded Script with a static spawn(), or null if unusable.
static var _vfx_script_cache := {}
# behavior_script path -> loaded Script, or null if missing.
static var _behavior_script_cache := {}

## Used when a plug-in names no vfx_script or its script cannot be loaded.
const FALLBACK_VFX := "res://game/campaign/skills/annihilator_vfx.gd"

# The normal casts and arena ultras use the same imported scenes. Keep a
# strong reference for the session so a finished cast doesn't evict its GLB.
const CAST_MODELS := {
	"annihilator": "res://assets/props/skills/skill_annihilator_relics.glb",
	"solar_guillotine": "res://assets/props/skills/skill_solar_guillotine.glb",
	"chrono_singularity": "res://assets/props/skills/skill_chrono_singularity.glb",
	"typhoon_drones": "res://assets/props/skills/skill_typhoon_drones.glb",
	"prism_ricochet": "res://assets/props/skills/skill_prism_ricochet.glb",
	"phantom_express": "res://assets/props/skills/skill_phantom_express.glb",
}


# Match VolumetricVfx.prepare_shaders(), but request only one renderer
# handle per idle frame. These programs are shared across all six skills.
const COMMON_PROGRAMS := [Vfx.BEAM,Vfx.AURA,Vfx.POOL,Vfx.CRATER,Vfx.GODRAY_FAN,Vfx.REFRACTION]
static var _common_index := 0

static func _warm_program() -> bool:
	if _common_index < COMMON_PROGRAMS.size():
		var body: String = COMMON_PROGRAMS[_common_index]
		Vfx.program(body,"" if body == Vfx.REFRACTION else Vfx.COMMON).get_rid()
		_common_index += 1
	return _common_index == COMMON_PROGRAMS.size()


# The engine corrupts its heap when several skill models are read on threads
# at once. It showed up later, as a crash in every tenth shutdown from the
# pause menu. So one background read at a time, across all jobs.
static var _reading := ""

static func reading() -> bool:
	return not _reading.is_empty() and ResourceLoader.load_threaded_get_status(_reading) == ResourceLoader.THREAD_LOAD_IN_PROGRESS


## Starts the one background read for another owner, such as the Supplies page.
## False while a skill is being read, or when the file cannot be read this way.
static func read_aside(tree: SceneTree, file: String, type: String) -> bool:
	if reading() or ResourceLoader.load_threaded_request(file, type) != OK:
		return false
	_reading = file
	if not tree.root.tree_exiting.is_connected(_stop_reading):
		tree.root.tree_exiting.connect(_stop_reading, CONNECT_ONE_SHOT)
	return true


## The game ends. Let the file in hand finish while there is still a renderer.
static func _stop_reading() -> void:
	# A finished request still owns a loader handle until it is collected.
	# The shop may have disappeared between its last poll and shutdown.
	if not _reading.is_empty() and ResourceLoader.load_threaded_get_status(_reading) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_get(_reading)
	_reading = ""


# Mesh and shader creation stays on the main thread. Supplies can spread
# the work over menu frames, while a room load can finish it in one pass.
class CastPreparation:
	const POLISH_MS := 12
	var id: String
	var path: String
	var model: PackedScene
	var effect: Script
	var step := 0
	var meshes: Array[Mesh] = [] # Still to polish.
	var effect_path := ""
	var reading_effect := false
	var reading_model := false
	var asked := ""

	func _init(skill_id: String) -> void:
		id = skill_id
		path = CAST_MODELS[id]
		effect_path = SkillRegistry.spec(id).get("vfx_script","")

	## Marks this job for background reads. advance() starts them one by one.
	func prefetch() -> void:
		reading_model = true
		reading_effect = not effect_path.is_empty() and not SkillRegistry._vfx_script_cache.has(effect_path) and ResourceLoader.exists(effect_path)

	## True once the file is ready to be collected.
	func _read(file: String, type: String) -> bool:
		if asked != file:
			if SkillRegistry.reading():
				return false
			if ResourceLoader.load_threaded_request(file, type) != OK:
				return true
			asked = file
			SkillRegistry._reading = file
		return ResourceLoader.load_threaded_get_status(file) != ResourceLoader.THREAD_LOAD_IN_PROGRESS

	func _collect(file: String, type: String) -> Resource:
		if asked == file:
			asked = ""
			return ResourceLoader.load_threaded_get(file)
		while SkillRegistry.reading():
			OS.delay_msec(1)
		return ResourceLoader.load(file, type)

	func advance(tree: SceneTree, blocking := false) -> bool:
		var pool: Dictionary = tree.get_meta(&"cast_resources", {})
		if pool.has(path):
			return true
		# Only the room-load path may wait for IO. Poll before getting a
		# resource, and keep the model private until its finishes are ready.
		if not blocking:
			if step == 0 and reading_effect and not _read(effect_path, "Script"):
				return false
			if step == 1 and reading_model and not _read(path, "PackedScene"):
				return false
			if step == 2 and reading_model and pool.is_empty() and not SkillRegistry._warm_program():
				return false
		step += 1
		match step:
			1:
				var loaded: Script = _collect(effect_path, "Script") as Script if reading_effect else null
				effect = SkillRegistry._vfx_script(effect_path,loaded)
				SkillRegistry.behavior_script(id)
			2:
				model = _collect(path, "PackedScene") as PackedScene
				if not model or not SkillRegistry.is_plugin(id):
					return true
			3:
				if pool.is_empty() and (blocking or not reading_model):
					Vfx.prepare_shaders()
			4:
				if effect and effect.has_method("prepare_shaders"):
					effect.call("prepare_shaders")
			_:
				if step == 5 and effect and effect.has_method("polish_model"):
					var sample := model.instantiate()
					for part: MeshInstance3D in sample.find_children("*", "MeshInstance3D", true, false):
						if part.mesh and part.mesh not in meshes:
							meshes.append(part.mesh)
					sample.free()
				# Mesh by mesh: the whole model in one go held a picture up for 0.11 s.
				var start := Time.get_ticks_msec()
				while not meshes.is_empty():
					if not blocking and Time.get_ticks_msec() - start >= POLISH_MS:
						return false
					var stand := Node3D.new()
					var part := MeshInstance3D.new()
					part.mesh = meshes.pop_back()
					stand.add_child(part)
					effect.call("polish_model", stand, Vfx.model_finishes(model))
					stand.free()
				pool[path] = model
				if not tree.has_meta(&"cast_resources"):
					tree.set_meta(&"cast_resources", pool)
					tree.root.tree_exiting.connect(func() -> void: pool.clear(), CONNECT_ONE_SHOT)
				return true
		return false

	func finish(tree: SceneTree) -> void:
		while not advance(tree,true):
			pass


## A floor change may replace the overlay during a speculative read. The
## successor adopts those exact jobs, including any partly prepared model.
static func pending_casts(tree: SceneTree) -> Array[CastPreparation]:
	if not tree.has_meta(&"cast_jobs"):
		var jobs: Array[CastPreparation] = []
		tree.set_meta(&"cast_jobs", jobs)
		if not tree.root.tree_exiting.is_connected(_stop_reading):
			tree.root.tree_exiting.connect(_stop_reading, CONNECT_ONE_SHOT)
	return tree.get_meta(&"cast_jobs")


static func plan_cast(tree: SceneTree, id: String) -> CastPreparation:
	if not tree or DisplayServer.get_name() == "headless" or not CAST_MODELS.has(id) or not is_plugin(id):
		return null
	var path: String = CAST_MODELS[id]
	if tree.get_meta(&"cast_resources", {}).has(path) or not ResourceLoader.exists(path, "PackedScene"):
		return null
	for job in pending_casts(tree):
		if job.id == id:
			return job
	return CastPreparation.new(id)


static func prepare_casts(tree: SceneTree, equipped: Array) -> void:
	for id: String in equipped:
		var job := plan_cast(tree, id)
		if job:
			job.finish(tree)
			pending_casts(tree).erase(job)


## No skill comes back sooner than this, whatever its stage.
const MIN_COOLDOWN := 30.0


static func _defaults() -> Array:
	return [
		{"id": "shock", "plugin": false, "name": "Shockwave",
			"icon_path": "res://assets/art/skills/skill_shock.png",
			"accent": Color("69f4de"), "charge_mode": "pulls", "max_stage": 10, "requires_vacuum": true},
		{"id": "overdrive", "plugin": false, "name": "Overdrive",
			"icon_path": "res://assets/art/skills/skill_overdrive.png",
			"accent": Color("ffcc6b"), "charge_mode": "burst", "max_stage": 10, "requires_vacuum": true},
		{"id": "magnet", "plugin": false, "name": "Magnet",
			"icon_path": "res://assets/art/skills/skill_magnet.png",
			"accent": Color("7fe8ff"), "charge_mode": "burst", "max_stage": 10, "requires_vacuum": true},
		{"id": "annihilator", "plugin": true, "name": "Annihilator",
			"short_desc": "Bags all the paper in a circle where you aim",
			"icon_path": "res://assets/art/skills/skill_annihilator.png",
			"accent": Color("ff6ef7"), "charge_mode": "cooldown", "max_stage": 6,
			"requires_vacuum": false, "mechanic": "aoe",
			"costs": [140, 20000, 320000, 2200000, 9000000, 27000000],
			"cooldowns": [0.0, 70.0, 62.0, 54.0, 46.0, 38.0, 30.0],
			"radii": [0.0, 2.6, 3.6, 4.8, 6.2, 7.8, 9.8],
			"multipliers": [0, 12, 18, 26, 36, 48, 62],
			"stage_names": ["", "Initiate Sigil", "Twin Concentric Rings", "Runic Lattice",
				"Orbital Pillar", "Super-Tier Cataclysm", "OMEGA ANNIHILATOR"],
			"behavior_script": "res://game/campaign/skills/annihilator_behavior.gd",
			"vfx_script": "res://game/campaign/skills/annihilator_vfx.gd",
			"sfx_pattern": "res://assets/audio/skills/annihilator_t%d.wav"},
		{"id": "solar_guillotine", "plugin": true, "name": "Solar Guillotine",
			"short_desc": "A sword drops where you aim and bags the paper around it",
			"icon_path": "res://assets/art/skills/skill_solar_guillotine.png",
			"accent": Color("ff9e3b"), "charge_mode": "cooldown", "max_stage": 6,
			"requires_vacuum": false, "mechanic": "slam",
			"costs": [9000, 150000, 900000, 4500000, 13000000, 32000000],
			"cooldowns": [0.0, 74.0, 66.0, 58.0, 49.0, 41.0, 32.0],
			"radii": [0.0, 2.8, 3.9, 5.1, 6.5, 8.1, 10.2],
			"multipliers": [0, 15, 22, 32, 44, 58, 74],
			"stage_names": ["", "Brass Drop", "Twin Sunburst", "Valkyrie Lance",
				"Celestial Rail-Drop", "Judgment Spire", "ADRASTEA NOVA"],
			"behavior_script": "res://game/campaign/skills/annihilator_behavior.gd",
			"vfx_script": "res://game/campaign/skills/solar_guillotine_vfx.gd",
			"sfx_pattern": "res://assets/audio/skills/solar_guillotine_t%d.wav"},
		{"id": "chrono_singularity", "plugin": true, "name": "Chrono Singularity",
			"short_desc": "Pulls the paper around your aim into one point",
			"icon_path": "res://assets/art/skills/skill_chrono_singularity.png",
			"accent": Color("6ce8ff"), "charge_mode": "cooldown", "max_stage": 6,
			"requires_vacuum": false, "mechanic": "vortex",
			"costs": [1100000, 3200000, 7000000, 14000000, 24000000, 38000000],
			"cooldowns": [0.0, 80.0, 71.0, 62.0, 53.0, 45.0, 36.0],
			"radii": [0.0, 3.0, 4.2, 5.5, 7.0, 8.6, 11.0],
			"multipliers": [0, 17, 26, 38, 52, 68, 88],
			"stage_names": ["", "Pocket Well", "Clockwork Pull", "Gravity Gear",
				"Event Horizon", "Severed Second", "ETERNITY COLLAPSE"],
			"behavior_script": "res://game/campaign/skills/annihilator_behavior.gd",
			"vfx_script": "res://game/campaign/skills/chrono_singularity_vfx.gd",
			"sfx_pattern": "res://assets/audio/skills/chrono_singularity_t%d.wav"},
		{"id": "typhoon_drones", "plugin": true, "name": "Typhoon Servitors",
			"short_desc": "Drones fly out and clean piles by themselves",
			"icon_path": "res://assets/art/skills/skill_typhoon_drones.png",
			"accent": Color("3bf2a8"), "charge_mode": "cooldown", "max_stage": 6,
			"requires_vacuum": false, "mechanic": "swarm",
			"costs": [380000, 1800000, 5000000, 10000000, 18000000, 30000000],
			"cooldowns": [0.0, 90.0, 80.0, 70.0, 60.0, 50.0, 40.0],
			"radii": [0.0, 1.8, 2.2, 2.6, 3.1, 3.6, 4.2],
			"multipliers": [0, 1, 1, 1, 1, 1, 1],
			"stage_names": ["", "Bellhop Scout", "Twin Turbines", "Lobby Trio",
				"Quadra Sweep", "Pentagon Gale", "GRAND CONCIERGE ARMADA"],
			"behavior_script": "res://game/campaign/skills/typhoon_drones_behavior.gd",
			"vfx_script": "res://game/campaign/skills/typhoon_drones_vfx.gd",
			"sfx_pattern": "res://assets/audio/skills/typhoon_drones_t%d.wav"},
		{"id": "prism_ricochet", "plugin": true, "name": "Prism Ricochet",
			"short_desc": "A beam jumps from pile to pile and bags each one",
			"icon_path": "res://assets/art/skills/skill_prism_ricochet.png",
			"accent": Color("ff4fd8"), "charge_mode": "cooldown", "max_stage": 6,
			"requires_vacuum": false, "mechanic": "chain",
			"costs": [45000, 280000, 1600000, 6000000, 15000000, 31000000],
			"cooldowns": [0.0, 72.0, 64.0, 55.0, 47.0, 39.0, 30.0],
			"radii": [0.0, 7.0, 9.0, 11.0, 13.0, 15.5, 18.0],
			"multipliers": [0, 4, 5, 7, 9, 11, 14],
			"stage_names": ["", "Tri-Prism Arc", "Penta Refractor", "Hepta Lattice",
				"Nona Cascade", "Undeca Storm", "CHROMA CONSTELLATION"],
			"behavior_script": "res://game/campaign/skills/prism_ricochet_behavior.gd",
			"vfx_script": "res://game/campaign/skills/prism_ricochet_vfx.gd",
			"sfx_pattern": "res://assets/audio/skills/prism_ricochet_t%d.wav"},
		{"id": "phantom_express", "plugin": true, "name": "Juggernaut Express",
			"short_desc": "A train clears a long lane straight ahead",
			"icon_path": "res://assets/art/skills/skill_phantom_express.png",
			"accent": Color("ffd147"), "charge_mode": "cooldown", "max_stage": 6,
			"requires_vacuum": false, "mechanic": "corridor",
			"costs": [2600000, 5600000, 11000000, 19000000, 29000000, 42000000],
			"cooldowns": [0.0, 78.0, 69.0, 60.0, 51.0, 43.0, 34.0],
			"radii": [0.0, 10.0, 14.0, 18.0, 23.0, 28.0, 34.0],
			"multipliers": [0, 14, 20, 29, 40, 54, 70],
			"stage_names": ["", "Brass Handcar", "Night Tram", "Velvet Flyer",
				"Silver Streamliner", "Aurora Bullet", "GALAXY EXPRESS 999"],
			"behavior_script": "res://game/campaign/skills/phantom_express_behavior.gd",
			"vfx_script": "res://game/campaign/skills/phantom_express_vfx.gd",
			"sfx_pattern": "res://assets/audio/skills/phantom_express_t%d.wav"},
	]


static func _ensure_init() -> void:
	if _initialised:
		return
	_initialised = true
	for entry in _defaults():
		_store(entry)


static func _store(entry: Dictionary) -> void:
	var id := str(entry["id"])
	var full := DEFAULTS.duplicate(true)
	for key in entry:
		full[key] = entry[key] if not (entry[key] is Array or entry[key] is Dictionary) else entry[key].duplicate(true)
	full["id"] = id
	if str(full.name).is_empty():
		full["name"] = id.capitalize()
	full["max_stage"] = maxi(1, int(full.max_stage))
	if not _table.has(id):
		_order.append(id)
	_table[id] = full
	_icons.erase(id)


## Adds or replaces a skill. A spec without "plugin" is a plug-in skill.
static func register(spec: Dictionary) -> bool:
	_ensure_init()
	var id = spec.get("id")
	if not (id is String or id is StringName) or str(id).is_empty():
		return false
	_store(spec)
	return true


## Removes a plug-in skill. Built-ins stay unless force is passed.
static func unregister(id: String, force := false) -> bool:
	_ensure_init()
	if not _table.has(id) or (id in BUILT_IN and not force):
		return false
	_table.erase(id)
	_order.erase(id)
	_icons.erase(id)
	return true


static func reset_defaults() -> void:
	_table.clear()
	_order.clear()
	_icons.clear()
	_initialised = false
	_ensure_init()


static func has_skill(id: String) -> bool:
	_ensure_init()
	return _table.has(id)


static func is_plugin(id: String) -> bool:
	_ensure_init()
	return _table.has(id) and bool(_table[id].plugin)


## A copy: callers can never edit the registry through it.
static func spec(id: String) -> Dictionary:
	_ensure_init()
	return _table[id].duplicate(true) if _table.has(id) else {}


static func ids() -> Array[String]:
	_ensure_init()
	return _order.duplicate()


static func plugin_ids() -> Array[String]:
	_ensure_init()
	var out: Array[String] = []
	for id in _order:
		if bool(_table[id].plugin):
			out.append(id)
	return out


static func display_name(id: String) -> String:
	_ensure_init()
	return str(_table[id].name) if _table.has(id) else id


## Cast family: "aoe", "slam", "vortex" (aimed single transaction), "swarm",
## "chain" or "corridor". Unknown or built-in ids read as "aoe".
static func mechanic(id: String) -> String:
	return str(spec(id).get("mechanic", "aoe"))


## The skill's behavior_script, loaded once and cached; null when the spec
## names none or the file is missing, so callers can refuse the cast cleanly.
static func behavior_script(id: String) -> Script:
	var path := str(spec(id).get("behavior_script", ""))
	if path.is_empty():
		return null
	if _behavior_script_cache.has(path):
		return _behavior_script_cache[path]
	var script: Script = null
	if ResourceLoader.exists(path):
		script = ResourceLoader.load(path) as Script
	if script == null:
		push_warning("Skill behavior %s could not be loaded" % path)
	_behavior_script_cache[path] = script
	return script


## True when the skill's behavior_script loads and defines method.
static func behavior_has(id: String, method: String) -> bool:
	var script := behavior_script(id)
	if script == null:
		return false
	for entry: Dictionary in script.get_script_method_list():
		if str(entry.get("name", "")) == method:
			return true
	return false


static func stage_name(id: String, stage: int) -> String:
	var names := _list(id, "stage_names")
	return str(names[stage]) if stage >= 0 and stage < names.size() else ""


static func swarm_caption(id: String, stage: int) -> String:
	var count := stage
	if behavior_has(id, "stage_drone_count"):
		count = int(behavior_script(id).call("stage_drone_count", stage))
	var fleet := "1 drone" if count == 1 else "%d drones" % count
	return "%s · %s · %s deployed" % [display_name(id), stage_name(id, stage), fleet]


static func max_stage(id: String) -> int:
	_ensure_init()
	return int(_table[id].max_stage) if _table.has(id) else 0


## Price of the next stage when owned_stage are owned; -1 if maxed or unknown.
static func stage_cost(id: String, owned_stage: int) -> int:
	var costs := _list(id, "costs")
	if owned_stage < 0 or owned_stage >= mini(costs.size(), max_stage(id)):
		return -1
	return int(costs[owned_stage])


static func stage_radius(id: String, stage: int) -> float:
	var radii := _list(id, "radii")
	return float(radii[stage]) if stage > 0 and stage < radii.size() else 0.0


## Read the cast tables directly. The lens and room bonuses enlarge aimed
## discs, but never extend the train route or Prism's individual jumps.
static func footprint(id: String, stage: int, lens := 0.0, room_bonus := 0.0) -> String:
	if stage < 1 or stage > max_stage(id):
		return ""
	var radius := stage_radius(id,stage) + lens
	match id:
		"prism_ricochet":
			return "%d hits · %s m jumps · %s m splash" % [Prism.BOUNCES[stage],
					str(Prism.HOP_RANGE[stage]).trim_suffix(".0"),str(Prism.SPLASH_RADIUS[stage]).trim_suffix(".0")]
		"phantom_express":
			return "%d × %.1f m lane" % [int(Express.CORRIDOR_LENGTH[stage]),Express.CORRIDOR_WIDTH[stage]]
		"typhoon_drones":
			var drones := Swarm.stage_drone_count(stage)
			return "%s · %.1f m pulses · %s s" % ["1 drone" if drones == 1 else "%d drones" % drones,
					radius,str(Swarm.stage_duration(stage)).trim_suffix(".0")]
		"solar_guillotine":
			return "Sword slam · %.1f m radius" % (radius + room_bonus)
		"chrono_singularity":
			return "Instant pull · %.1f m radius" % (radius + room_bonus)
		_:
			return "Aimed blast · %.1f m radius" % (radius + room_bonus)


static func stage_multiplier(id: String, stage: int) -> int:
	var table := _list(id, "multipliers")
	return int(table[stage]) if stage > 0 and stage < table.size() else 0


static func stage_cooldown(id: String, stage: int) -> float:
	var table := _list(id, "cooldowns")
	return float(table[stage]) if stage > 0 and stage < table.size() else 0.0


## Cached icon, or null headless, unregistered or when the file is missing.
static func icon_texture(id: String) -> Texture2D:
	_ensure_init()
	if not _table.has(id) or DisplayServer.get_name() == "headless":
		return null
	if _icons.has(id):
		return _icons[id]
	var path := str(_table[id].icon_path)
	var tex: Texture2D = null
	if not path.is_empty() and ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	_icons[id] = tex
	return tex


static func _list(id: String, key: String) -> Array:
	_ensure_init()
	if not _table.has(id):
		return []
	var value = _table[id].get(key, [])
	return value if value is Array else []


## Spawns the cast effect a skill names in vfx_script under parent. Every VFX
## script exposes static spawn(parent, world_pos, tier, radius, bag_origin,
## reduced_motion) -> Node3D, so a new plug-in needs no room code. A spec
## without a usable vfx_script falls back to the Annihilator circle.
static func spawn_vfx(id: String, parent: Node3D, world_pos: Vector3, tier: int, radius: float,
		bag_origin: Vector3 = Vector3.INF, reduced_motion := false) -> Node3D:
	if parent == null:
		return null
	var script := _vfx_script(str(spec(id).get("vfx_script", "")))
	if script == null:
		script = _vfx_script(FALLBACK_VFX)
	if script == null:
		return null
	return script.call("spawn", parent, world_pos, tier, radius, bag_origin, reduced_motion) as Node3D


## Duration of the authored visual, so a cast can time its hit at any tier.
static func cast_duration(id: String, tier: int) -> float:
	var script := _vfx_script(str(spec(id).get("vfx_script", "")))
	if script:
		for method: Dictionary in script.get_script_method_list():
			if method.name == "stage_duration":
				return float(script.call("stage_duration", tier))
	return 0.0


static func _vfx_script(path: String, loaded: Script = null) -> Script:
	if path.is_empty():
		return null
	if _vfx_script_cache.has(path):
		return _vfx_script_cache[path]
	var script := loaded
	if not script and ResourceLoader.exists(path):
		script = ResourceLoader.load(path) as Script
	if script:
		var found := false
		for method: Dictionary in script.get_script_method_list():
			if str(method.get("name", "")) == "spawn":
				found = true
				break
		if not found:
			push_warning("Skill VFX %s has no static spawn()" % path)
			script = null
	_vfx_script_cache[path] = script
	return script
