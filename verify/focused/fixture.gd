extends RefCounted
## Shared helpers for the focused cases in verify/focused/. Each case is a short, isolated
## Godot process started by scripts/verify-focused.ps1; this file keeps their checks,
## argument parsing and save staging consistent.

const Ledger = preload("res://game/ledger.gd")
const Field = preload("res://game/paper_field.gd")

var case_name := ""
var failures := 0
var passes := 0

func _init(name: String) -> void:
	case_name = name

func check(condition: bool, detail: String) -> bool:
	if condition:
		passes += 1
		print("PASS: ", detail)
	else:
		failures += 1
		printerr("FAIL: ", detail)
	return condition

func finish(tree: SceneTree) -> void:
	print("FOCUSED %s %s: %d checks, %d failures" % [case_name, "PASS" if failures == 0 else "FAIL", passes + failures, failures])
	tree.quit(0 if failures == 0 else 1)

static func arg(name: String, fallback := "") -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % name):
			return argument.trim_prefix("--%s=" % name)
	return fallback

static func flag(name: String) -> bool:
	return ("--" + name) in OS.get_cmdline_user_args()

## Returns a fresh, empty directory under --save-dir, or "" (and fails) when none was passed.
func work_dir(sub: String) -> String:
	var base := arg("save-dir")
	if not check(not base.is_empty(), "runner passed an isolated --save-dir"):
		return ""
	var path := base.path_join(sub)
	DirAccess.make_dir_recursive_absolute(path)
	check(not FileAccess.file_exists(path.path_join("shift-0.save"))
		and not FileAccess.file_exists(path.path_join("shift-1.save")), "%s save directory starts empty" % sub)
	return path

## Brute-force view of the visible surface, independent of the field's own column cache.
static func surface_truth(field: Field) -> Dictionary:
	var tops := {}
	for id in field.points.size():
		if field.alive[id] and field.heights[id] > 0.0:
			var column := field.stack_key(field.points[id])
			tops[column] = maxf(float(tops.get(column, 0.0)), field.heights[id])
	return tops

static func tops_match(field: Field) -> bool:
	var truth := surface_truth(field)
	if truth.size() != field.stack_tops.size():
		return false
	for column: Vector2i in truth:
		if not is_equal_approx(float(truth[column]), float(field.stack_tops.get(column, -1.0))):
			return false
	return true

## Each ID appears once in the bin of its current point.
static func index_valid(field: Field) -> bool:
	var seen := PackedByteArray()
	seen.resize(field.points.size())
	for cell: Vector2i in field.bins:
		for id: int in field.bins[cell]:
			if id < 0 or id >= field.points.size() or seen[id] or field.key(field.points[id]) != cell:
				return false
			seen[id] = 1
	return seen.count(1) == field.points.size()

## Stages a dance-floor shift at the stage fan: tool owned, remote found, runway cleared
## except `lane_left_over` obstructions. Returns the staged ledger (already saved).
static func stage_fan_shift(path: String, lane_left_over: int) -> Ledger:
	var game := Ledger.new()
	game.setup(4819, path)
	game.room = 1
	game.levels = {"vacuum": 1, "width": 2, "capacity": 3}
	game.relic = true
	game.remote = true
	game.settings.volume = 0.75
	var field: Field = game.fields[1]
	var lane := field.lane_ids
	var clear := PackedInt32Array()
	for index in maxi(0, lane.size() - lane_left_over):
		clear.append(lane[index])
	field.remove(clear, clear.size())
	# Stand on the runway facing the fan pile at the north end of the lane.
	game.position = Vector3(0.0, 0.0, 3.6)
	game.yaw = 0.0
	game.pitch = -0.34
	game.save_game()
	return game
