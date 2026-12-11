extends RefCounted

const Field = preload("res://game/paper_field.gd")
const VERSION := 2
const FIRST_TOOL_COST := 108
const UPGRADES := {
	"vacuum": ["Lobby Vac", "Aim and sweep several pieces at once.", [FIRST_TOOL_COST]],
	"width": ["Wide nozzle", "Wider clean stripes with every pass.", [85, 210, 420]],
	"speed": ["High-flow motor", "Draw paper into the nozzle faster.", [95, 220, 430]],
	"capacity": ["Bag liner", "Carry more paper between station visits.", [75, 185, 360]],
	"value": ["Paper sorting", "Better payout on every new pickup.", [120, 240, 520]],
	"unload": ["Quick release", "Empty the bag in less time.", [65, 160, 320]]
}

var fields: Array = []
var seed_value := 4819
var cash := 0
var bag := 0
var pending := 0
var room := 0
var levels := {}
var settings := {"volume": 0.75, "sensitivity": 1.0, "low_graphics": false}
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
var revision := 0
var save_dir := ""

func setup(seed_input: int, path: String, stress := 0) -> void:
	save_dir = path
	seed_value = seed_input
	if not path.is_empty():
		DirAccess.make_dir_recursive_absolute(path)
	var previous := latest()
	if not previous.is_empty():
		seed_value = previous.seed
	for index in 2:
		var field := Field.new()
		field.setup(index, seed_value, stress if index == 1 else 0)
		fields.append(field)
	if not previous.is_empty():
		restore(previous)

func level(id: String) -> int:
	return int(levels.get(id, 0))

func capacity() -> int:
	return (84 if level("vacuum") else 18) + level("capacity") * 52 + (15 if relic else 0)

func piece_value() -> int:
	return (1 if room == 0 else 2) + level("value")

func gate_target() -> int:
	return ceili(fields[0].points.size() * 0.73)

func gate_open() -> bool:
	return fields[0].points.size() - fields[0].left >= gate_target()

func radius() -> float:
	return 0.61 if not level("vacuum") else 0.74 + 0.32 * level("width")

func cadence() -> float:
	return 0.84 if not level("vacuum") else 0.19 / (1.0 + 0.34 * level("speed"))

func take(point: Vector2) -> PackedInt32Array:
	if bag >= capacity() or unload_elapsed >= 0.0:
		return PackedInt32Array()
	var field = fields[room]
	var limit := mini(capacity() - bag, (6 + 3 * level("speed")) if level("vacuum") else 1)
	var ids: PackedInt32Array = field.nearby(point, radius(), limit, room == 1 and not fan)
	ids = field.remove(ids, limit)
	bag += ids.size()
	pending += ids.size() * piece_value()
	return ids

func begin_unload() -> bool:
	if bag == 0 or unload_elapsed >= 0.0:
		return false
	unload_duration = 2.8 / (1.0 + level("unload") * 0.65)
	unload_elapsed = 0.0
	return true

func step_unload(delta: float, within_station: bool) -> int:
	if unload_elapsed < 0.0:
		return 0
	if not within_station:
		unload_elapsed = -1.0
		return 0
	unload_elapsed += delta
	if unload_elapsed < unload_duration:
		return 0
	var amount := pending
	cash += amount
	bag = 0
	pending = 0
	unload_elapsed = -1.0
	return amount

func buy(id: String) -> bool:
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
	fan = true
	fields[1].move_pile()
	return true

func reward_clear() -> int:
	if fields[room].left > 0 or cleared[room]:
		return 0
	cleared[room] = true
	var reward := 150 if room == 0 else 350
	cash += reward
	return reward

func snapshot() -> Dictionary:
	var masks := []
	for field in fields:
		masks.append(Marshalls.raw_to_base64(field.alive))
	return {"version": VERSION, "revision": revision, "seed": seed_value, "cash": cash, "bag": bag,
		"pending": pending, "room": room, "levels": levels, "cleared": cleared, "relic": relic,
		"remote": remote, "fan": fan, "ending": ending, "settings": settings, "masks": masks,
		"position": [position.x, position.z], "aim": [yaw, pitch]}

func restore(data: Dictionary) -> void:
	revision = data.revision
	cash = data.cash
	bag = data.bag
	pending = data.pending
	room = data.room
	levels = data.levels
	cleared = data.cleared
	relic = data.relic
	remote = data.remote
	fan = data.fan
	ending = data.ending
	settings.merge(data.settings, true)
	position = Vector3(data.position[0], 0.0, data.position[1])
	yaw = data.aim[0]
	pitch = data.aim[1]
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
	if parsed is Dictionary and parsed.get("version", 0) == VERSION:
		return parsed
	return {}

func save_game() -> bool:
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

