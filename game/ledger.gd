extends RefCounted

const Field = preload("res://game/paper_field.gd")
const CampaignBank = preload("res://game/buried/campaign_bank.gd")
const PackedPile = preload("res://game/buried/packed_pile.gd")
const Chokepoint = preload("res://game/buried/packed_chokepoint.gd")
const Options = preload("res://game/options.gd")
const VERSION := 2
const PACKED_TRIAL_DIR := "packed-trial-v1"
const CHOKEPOINT_DIR := "packed-chokepoint-proof-v1"
const PACKED_COUNT := 50000
const PACKED_STRESS_COUNT := 100000
const PACKED_PER_SLOT := 100
const PACKED_CENTS_PER_DOLLAR := 100
const PACKED_PULSE_LIMIT := 32
const FIRST_TOOL_COST := 108
const UPGRADES := {
	"vacuum": ["Lobby Vac", "Grab handfuls with every sweep.", [FIRST_TOOL_COST]],
	"width": ["Big Sweep", "Sweep a wider path each pass.", [85, 210, 420]],
	"speed": ["Fast Motor", "Slurp paper in faster.", [95, 220, 430]],
	"capacity": ["Roomy Bag", "More room between unload trips.", [75, 185, 360]],
	"value": ["Tip Jar", "Better pay for every pickup.", [120, 240, 520]],
	"unload": ["Easy Empty", "Unload the bag in a flash.", [65, 160, 320]]
}

var fields: Array = []
var bank: CampaignBank
var packed: PackedPile
var packed_bag := 0
var packed_carry := 0
var bank_recipe: Variant = CampaignBank.RECIPE_VERSION
var seed_value := 4819
const Supplies = preload("res://game/campaign/supplies.gd")
const Foil = preload("res://game/campaign/foil.gd")
var kit: Supplies
var static_group := PackedInt32Array()

var cash := 0:
	get:
		return kit.cash if kit else cash
	set(value):
		if kit:
			kit.cash = value
		else:
			cash = value
var bag := 0:
	get:
		return kit.count if kit else bag
var pending := 0:
	get:
		return kit.pending() if kit else pending
var shock_active := false
var room := 0
var levels := {}
var settings := {"volume": 0.75, "narrator_gain": 1.5, "cleaner_gain": 1.2, "sensitivity": 1.0, "low_graphics": false, "vsync": true, "subtitles": true, "reduce_motion": false}
var cleared := [false, false]
var relic := false
var remote := false
var fan := false
var ending := false
var unload_elapsed := -1.0
var unload_duration := 0.0
var position := Vector3(0, 0, 6.7)
var yaw := 0.0
var pitch := -0.20
var narrator_seen: Array[String] = []
var campaign_started := false
# Older slots either omitted the route or only wrote a true value.
# An explicit false keeps a chosen hotel even on a timestamp tie.
var route_known := false
var prefer_tour := false
var revision := 0
var save_dir := ""

func setup(seed_input: int, path: String, stress := 0, packed_count := 0, chokepoint := false) -> bool:
	save_dir = path
	seed_value = seed_input
	if not path.is_empty() and path.simplify_path().get_file().to_lower() in [PACKED_TRIAL_DIR, CHOKEPOINT_DIR]:
		return false
	if chokepoint and (path.is_empty() or packed_count != PACKED_STRESS_COUNT):
		return false
	if packed_count != 0 and (packed_count not in [PACKED_COUNT, PACKED_STRESS_COUNT] or stress != 0):
		return false
	var previous := {} if chokepoint else latest()
	var trial_resume := false
	if packed_count != 0 and not path.is_empty():
		save_dir = path.path_join(CHOKEPOINT_DIR if chokepoint else PACKED_TRIAL_DIR)
		var trial := latest()
		if has_save_files():
			if not trial.has("packed_recipe"):
				return false
			previous = trial
			trial_resume = true
		elif not chokepoint and not legacy_source_readable(path):
			return false
	elif previous.has("packed_recipe"):
		return false
	if not previous.is_empty():
		seed_value = previous.seed
	for index in 2:
		var field := Field.new()
		field.setup(index, seed_value, stress if index == 1 else 0)
		fields.append(field)
	if not previous.is_empty():
		restore(previous)
	if packed_count != 0:
		# A legacy lobby save with an open gate may already have visited the dance floor.
		if not trial_resume and not previous.is_empty() and (previous.has("packed_recipe") or room != 0 \
			or gate_open() or relic or remote or fan or ending or cleared[1] \
			or Marshalls.base64_to_raw(previous.masks[1]) != fields[1].alive \
			or fields[1].alive.count(1) != Field.DANCE):
			return false
		if not setup_packed(packed_count, previous if trial_resume else {}, chokepoint):
			return false
		if not trial_resume:
			revision = 0
	elif fields[1].points.size() == Field.DANCE:
		var candidate := CampaignBank.new()
		if bank_recipe == CampaignBank.RECIPE_VERSION and candidate.setup(fields[1], seed_value, int(bank_recipe)):
			bank = candidate
		else:
			push_warning("Could not load campaign bank recipe %s" % str(bank_recipe))
	return save_dir.is_empty() or DirAccess.make_dir_recursive_absolute(save_dir) == OK

func setup_packed(count: int, state: Dictionary, chokepoint := false) -> bool:
	var recipe := {"version": Chokepoint.VERSION if chokepoint else PackedPile.CAMPAIGN_RECIPE_VERSION,
		"seed": seed_value, "count": count}
	var candidate: PackedPile
	if not state.is_empty():
		var saved_recipe: Variant = state.get("packed_recipe")
		if not saved_recipe is Dictionary or saved_recipe.get("version") != recipe.version \
				or saved_recipe.get("seed") != recipe.seed or saved_recipe.get("count") != recipe.count:
			return false
	if chokepoint:
		var experiment := Chokepoint.new()
		if not experiment.setup_experiment(seed_value):
			return false
		candidate = experiment
	else:
		candidate = PackedPile.new()
		if not candidate.setup(seed_value, count, recipe.version):
			return false
	if not state.is_empty():
		var mask: Variant = state.get("packed_spent")
		var stored_bag: Variant = state.get("packed_bag")
		var stored_carry: Variant = state.get("packed_carry")
		if not mask is String or not candidate.restore(Marshalls.base64_to_raw(mask)) \
				or not valid_packed_number(stored_bag, count - candidate.live_count) \
				or not valid_packed_number(stored_carry, PACKED_CENTS_PER_DOLLAR - 1):
			return false
		packed_bag = int(stored_bag)
		packed_carry = int(stored_carry)
		if bag_units() > capacity() * PACKED_PER_SLOT \
				or packed_carry != (count - candidate.live_count - packed_bag) % PACKED_CENTS_PER_DOLLAR \
				or (cleared[1] and (fields[1].left > 0 or candidate.live_count > 0)):
			return false
	if fan and candidate is Chokepoint:
		candidate.settle()
	packed = candidate
	return true

static func valid_packed_number(value: Variant, maximum: int) -> bool:
	return (value is int or value is float) and value >= 0 and value <= maximum and value == floorf(value)

func has_save_files() -> bool:
	for index in 2:
		if FileAccess.file_exists(save_dir.path_join("shift-%d.save" % index)):
			return true
	return false

func legacy_source_readable(path: String) -> bool:
	# A torn or incomplete source slot could be newer than the readable legacy progress.
	for index in 2:
		var slot := path.path_join("shift-%d.save" % index)
		if FileAccess.file_exists(slot + ".writing") or (FileAccess.file_exists(slot) and read_snapshot(slot).is_empty()):
			return false
	return true

func level(id: String) -> int:
	if kit:
		if id == "vacuum" and kit.trying():
			return 1
		return kit.level(id)
	return int(levels.get(id, 0))

func capacity() -> int:
	if kit:
		return kit.capacity()
	return (84 if level("vacuum") else 18) + level("capacity") * Supplies.SHIFT_SLOTS + (15 if relic else 0)

func piece_value() -> int:
	return kit.piece_value() if kit else (1 if room == 0 else 2) + level("value")

func gate_target() -> int:
	if kit:
		return fields[0].points.size()
	return ceili(fields[0].points.size() * 0.73)

func gate_open() -> bool:
	return fields[0].points.size() - fields[0].left >= gate_target()

func radius() -> float:
	if kit:
		if shock_active:
			return kit.shock_reach()
		var total: int = fields[room].points.size()
		return kit.floor_radius(total-fields[room].left,total) + kit.belt.radius_bonus()
	return 0.61 if not level("vacuum") else 0.74 + 0.32 * level("width")

func cadence() -> float:
	if kit:
		return kit.cadence()
	return 0.84 if not level("vacuum") else 0.19 / (1.0 + 0.34 * level("speed"))

func can_lift(point: Vector2, eye: Vector3) -> bool:
	return _pickup_limit() > 0 and fields[room].has_exposed(point, radius(), room == 1 and not fan, loose_exclusion(), eye)

func take(point: Vector2, eye := Vector3.INF, extra_radius := 0.0) -> PackedInt32Array:
	static_group.clear()
	var limit := _pickup_limit()
	if limit <= 0:
		return PackedInt32Array()
	var field: Field = fields[room]
	var ids: PackedInt32Array = field.exposed(point, radius()+extra_radius, limit, room == 1 and not fan,
		level("vacuum") == 0, loose_exclusion(), eye)
	if room==1 and kit and kit.collection and kit.level("vacuum") and not shock_active and not field.cling.is_empty():
		_cling(field,ids,eye)
	return _commit_pickup(ids)

func _cling(field: Field, ids: PackedInt32Array, eye: Vector3) -> void:
	# One static cluster per sweep. Start on a real exposed scrap. The
	# fan, blocked sightlines and the last available bag slot still apply.
	var first := -1
	for id in ids:
		if field.cling[id]:
			first = id
			break
	if first<0:
		return
	var joined := PackedInt32Array([first])
	var cap := mini(capacity()-bag,ids.size()+6)
	var near := field.exposed(field.points[first],0.91,32,not fan,false,loose_exclusion(),eye)
	for id in near:
		if id==first or not field.cling[id]:
			continue
		if not ids.has(id):
			if ids.size()>=cap:
				continue
			ids.append(id)
		joined.append(id)
		if joined.size()==7:
			break
	if joined.size()>1:
		static_group = joined

func take_bank(hits: Array[CampaignBank.Hit]) -> PackedInt32Array:
	var limit := _pickup_limit()
	if room != 1 or bank == null or limit <= 0:
		return PackedInt32Array()
	return bank.take_hits(hits, limit, _commit_pickup)

func take_packed(hits: Array) -> PackedInt32Array:
	if room != 1 or packed == null or unload_elapsed >= 0.0:
		return PackedInt32Array()
	var limit := mini(capacity() * PACKED_PER_SLOT - bag_units(), PACKED_PULSE_LIMIT if level("vacuum") else 1)
	return packed.take_hits(hits, limit, _accept_packed)

func _accept_packed(ids: PackedInt32Array) -> PackedInt32Array:
	packed_bag += ids.size()
	return ids

func loose_exclusion() -> Callable:
	if room == 1 and packed != null:
		return _packed_covers
	return bank.owns if room == 1 and bank != null else Callable()

func _packed_covers(id: int) -> bool:
	return packed.height_at(fields[1].points[id]) > PackedPile.WALK_HEIGHT

func bag_units() -> int:
	return bag * PACKED_PER_SLOT + packed_bag

func bag_full() -> bool:
	if kit and kit.trying():
		return false
	return bag_units() >= capacity() * PACKED_PER_SLOT

func pending_text() -> String:
	if packed_bag == 0 and packed_carry == 0:
		return "$%d" % pending
	var cents := packed_bag + packed_carry
	@warning_ignore("integer_division")
	return "$%d.%02d" % [pending + cents / PACKED_CENTS_PER_DOLLAR, cents % PACKED_CENTS_PER_DOLLAR]

func _pickup_limit() -> int:
	if unload_elapsed >= 0.0:
		return 0
	if kit:
		if kit.trying():
			return mini(kit.demo,kit.power())
		if not kit.level("vacuum"):
			return mini(capacity()-bag,Supplies.HANDFUL)
		var power := kit.shock_power() if shock_active else kit.ordinary_limit(kit.power())
		return mini(capacity()-bag,power)
	@warning_ignore("integer_division")
	return mini((capacity() * PACKED_PER_SLOT - bag_units()) / PACKED_PER_SLOT,
		(6 + 3 * level("speed")) if level("vacuum") else 1)

func _commit_pickup(ids: PackedInt32Array) -> PackedInt32Array:
	var removed: PackedInt32Array = fields[room].remove(ids, ids.size())
	if kit and kit.collection:
		Foil.pickup(kit,room,fields[room].alive.size()-fields[room].left,removed.size())
	if kit and kit.trying():
		kit.demo -= removed.size()
		kit.sell_direct(removed.size())
	elif kit:
		kit.deposit_hotel(removed.size(),room)
	else:
		bag += removed.size()
		pending += removed.size() * piece_value()
	return removed

# Both scene controllers use this timer on the shared campaign bag. The
# countdown is transient. A checkpoint during it still owns the whole bag.
const UNLOADING := "Unloading"
const CANCELLED := "Unload cancelled — paper kept"

func unload_progress() -> float:
	return unload_elapsed / unload_duration if unload_elapsed >= 0.0 and unload_duration > 0.0 else -1.0

func begin_unload() -> bool:
	if bag_units() == 0 or unload_elapsed >= 0.0:
		return false
	unload_duration = kit.unload_seconds() if kit else 2.8 / (1.0 + level("unload") * 0.65)
	unload_elapsed = 0.0
	return true

func step_unload(delta: float, within_station: bool) -> int:
	if unload_elapsed < 0.0:
		return 0
	if not within_station:
		unload_elapsed = -1.0
		return 0
	unload_elapsed += delta
	# Do not charge one extra physics tick for floating point residue.
	if unload_elapsed + 0.000001 < unload_duration:
		return 0
	if kit:
		unload_elapsed = -1.0
		return kit.unload()
	var cents := packed_bag + packed_carry
	@warning_ignore("integer_division")
	var amount := pending + cents / PACKED_CENTS_PER_DOLLAR
	cash += amount
	bag = 0
	pending = 0
	packed_bag = 0
	packed_carry = cents % PACKED_CENTS_PER_DOLLAR
	unload_elapsed = -1.0
	return amount

func buy(id: String) -> bool:
	if kit:
		return kit.buy(Supplies.HOTEL.get(id,id))
	if not UPGRADES.has(id) or (id != "vacuum" and not level("vacuum")):
		return false
	var prices: Array = UPGRADES[id][2]
	var count := level(id)
	if count >= prices.size() or cash < prices[count]:
		return false
	cash -= prices[count]
	levels[id] = count + 1
	return true

func upgrade_rows() -> Array:
	var rows := []
	for id in UPGRADES:
		var item: Array = UPGRADES[id]
		var count := level(id)
		var maxed: bool = count >= item[2].size()
		var cost: int = 0 if maxed else item[2][count]
		var locked_by_tool: bool = id != "vacuum" and level("vacuum") == 0
		rows.append({"id": id, "name": item[0], "detail": item[1], "cost": cost, "owned": maxed,
			"available": not maxed and cash >= cost and not locked_by_tool, "level": count, "locked_by_tool": locked_by_tool})
	return rows

func lane_left() -> int:
	return fields[1].live_pile

func fan_on() -> bool:
	if fan or not remote:
		return false
	if packed is Chokepoint:
		packed.settle()
	fan = true
	fields[1].move_pile()
	return true

func reward_clear() -> int:
	if fields[room].left > 0 or cleared[room] or (room == 1 and packed != null and packed.live_count > 0):
		return 0
	cleared[room] = true
	var reward := 150 if room == 0 else 350
	cash += reward
	return reward

func mark_narrator_seen(id: StringName) -> bool:
	var key := str(id)
	if key.is_empty() or narrator_seen.has(key):
		return false
	narrator_seen.append(key)
	return true

func has_progress() -> bool:
	# Old slots predate the start bit. A settings-only save does not count.
	return revision > 0 and (campaign_started or room != 0 or cash > 0 or bag_units() > 0 \
		or level("vacuum") > 0 or fields[0].left < Field.LOBBY or ending \
		or not narrator_seen.is_empty() or not position.is_equal_approx(Vector3(0,0,6.7)))

# Only a new connected campaign opts in. Older split shifts, trials and
# benchmarks keep their original setup and save shape.
func hotel_fields(layout: int) -> Array:
	var result := []
	for index in 2:
		var field := Field.new()
		field.setup(index,seed_value,0,layout)
		result.append(field)
	return result

func snapshot() -> Dictionary:
	var masks := []
	for field in fields:
		masks.append(Marshalls.raw_to_base64(field.alive))
	var state := {"version": VERSION, "revision": revision, "seed": seed_value, "bank_recipe": bank_recipe, "cash": cash, "bag": bag,
		"pending": pending, "room": room, "levels": levels, "cleared": cleared, "relic": relic,
		"remote": remote, "fan": fan, "ending": ending, "settings": settings, "masks": masks,
		"position": [position.x, position.z], "aim": [yaw, pitch]}
	if fields[0].layout:
		state.paper_layout = fields[0].layout
	if fields[1].fan_wake:
		state.fan_wake = true
	if campaign_started:
		state.campaign_started = true
	if route_known or prefer_tour:
		state.prefer_tour = prefer_tour
	if not narrator_seen.is_empty():
		state.narrator_seen = narrator_seen.duplicate()
	if packed != null:
		state.packed_recipe = {"version": packed.recipe_version, "seed": packed.seed_value, "count": packed.initial_count}
		state.packed_spent = Marshalls.raw_to_base64(packed.spent_mask())
		state.packed_bag = packed_bag
		state.packed_carry = packed_carry
	return state

func restore(data: Dictionary) -> void:
	var layout := int(data.get("paper_layout",0))
	if layout != fields[0].layout:
		fields = hotel_fields(layout)
	revision = data.revision
	campaign_started = data.get("campaign_started", false) == true
	route_known = data.get("prefer_tour") is bool
	prefer_tour = route_known and data.prefer_tour
	bank_recipe = data.get("bank_recipe", CampaignBank.RECIPE_VERSION)
	cash = data.cash
	bag = data.bag
	pending = data.pending
	room = data.room
	levels = data.levels
	cleared = data.cleared
	relic = data.relic
	remote = data.remote
	fan = data.fan
	fields[1].fan_wake = data.get("fan_wake",false)==true
	ending = data.ending
	settings.merge(data.settings, true)
	for key: String in Options.DEFAULTS:
		if settings.has(key):
			settings[key] = Options.clean(key, settings[key])
	position = Vector3(data.position[0], 0.0, data.position[1])
	yaw = data.aim[0]
	pitch = data.aim[1]
	narrator_seen.clear()
	for item in data.get("narrator_seen", []):
		mark_narrator_seen(StringName(str(item)))
	for index in 2:
		fields[index].restore(Marshalls.base64_to_raw(data.masks[index]))
	if fan:
		fields[1].move_pile()

func latest() -> Dictionary:
	var result := {}
	if save_dir.is_empty():
		return result
	for index in 2:
		var parsed := read_snapshot(save_dir.path_join("shift-%d.save" % index))
		if parsed.get("revision", 0) > result.get("revision", 0):
			result = parsed
	return result

func read_snapshot(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var digest := file.get_line()
	var data := file.get_buffer(file.get_length() - file.get_position()).get_string_from_utf8()
	if data.sha256_text() != digest:
		return {}
	var parsed: Variant = JSON.parse_string(data)
	if parsed is Dictionary and parsed.get("version", 0) == VERSION and Field.valid_layout(parsed):
		return parsed
	return {}

func save_game() -> bool:
	if kit:
		return false # A connected checkpoint must also contain the other rooms.
	if save_dir.is_empty():
		return true
	var next_revision := revision + 1
	var state := snapshot()
	state.revision = next_revision
	var data := JSON.stringify(state)
	var path := save_dir.path_join("shift-%d.save" % (next_revision % 2))
	var pending_path := path + ".writing"
	var file := FileAccess.open(pending_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_line(data.sha256_text())
	file.store_string(data)
	file.flush()
	file.close()
	var written := read_snapshot(pending_path)
	if written.get("revision", -1) != next_revision:
		return false
	if DirAccess.rename_absolute(pending_path, path) != OK:
		return false
	revision = next_revision
	return true
