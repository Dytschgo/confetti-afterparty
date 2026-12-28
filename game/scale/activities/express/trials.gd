extends RefCounted
## Pure deterministic simulation for the three Midnight Express optional minigames.
## Completely independent of scene tree, saves, audio, and room globals.
##   0: Clocktower Junction  - 3-lever miniature railway routing 3 missing luggage parcels
##   1: The Velvet Limited   - 6x6 physical sliding luggage puzzle to free Suitcase 101
##   2: Summit Run           - drive and brake the Rail Collector through drifts to Mountain Station

enum Site { JUNCTION, VELVET, SUMMIT }
enum TrainPhase { STAGED, ROLLING, REVERSING, DELIVERED }

const NAMES: Array[String] = [
	"Clocktower Junction",
	"Suitcase 101",
	"Summit Run",
]

# -- Site 0: Clocktower Junction -----------------------------------------------
const DEPOT_NAMES: Array[String] = ["Mail", "Clock", "Aurora", "Annex"]
const LEVER_NAMES: Array[String] = ["MAIN FORK", "WEST SWITCH", "EAST SWITCH"]
const LEVER_KEYS: Array[String] = ["1 / A", "2 / S", "3 / D"]
# Sequence of 3 missing parcels: each starts routed to the WRONG depot so idle
# or unswitched dispatches never auto-win.
# Depot index = switches[0] * 2 + (switches[2] if switches[0] == 1 else switches[1])
# Start switches = [0, 0, 0] -> Depot 0.
const PARCEL_TARGETS: Array[int] = [1, 3, 2]
const JUNCTION_FORK_T := 0.34
const JUNCTION_BRANCH_T := 0.67

# Track 2D waypoints (in diorama tabletop metres, +Z toward player console).
# 4 complete paths from tunnel portal (0.0, -3.5) to each depot:
const TRACK_PATHS := [
	# 0: North Mail Depot (Left -> Left)
	[
		Vector2(0.0, -3.55),
		Vector2(0.0, -2.05),
		Vector2(-0.55, -1.15),
		Vector2(-1.65, -0.45),
		Vector2(-2.65, 0.25),
		Vector2(-3.35, 1.15),
		Vector2(-3.55, 2.05),
	],
	# 1: Clocktower Platform (Left -> Right)
	[
		Vector2(0.0, -3.55),
		Vector2(0.0, -2.05),
		Vector2(-0.55, -1.15),
		Vector2(-1.65, -0.45),
		Vector2(-1.35, 0.55),
		Vector2(-1.15, 1.35),
		Vector2(-1.15, 2.05),
	],
	# 2: Aurora Viaduct Pier (Right -> Left)
	[
		Vector2(0.0, -3.55),
		Vector2(0.0, -2.05),
		Vector2(0.55, -1.15),
		Vector2(1.65, -0.45),
		Vector2(1.35, 0.55),
		Vector2(1.15, 1.35),
		Vector2(1.15, 2.05),
	],
	# 3: Grand Hotel Annex (Right -> Right)
	[
		Vector2(0.0, -3.55),
		Vector2(0.0, -2.05),
		Vector2(0.55, -1.15),
		Vector2(1.65, -0.45),
		Vector2(2.65, 0.25),
		Vector2(3.35, 1.15),
		Vector2(3.55, 2.05),
	],
]

# -- Site 1: The Velvet Limited (Suitcase 101 sliding luggage bay) -------------
const BOARD_SIZE := 6
const EXIT_ROW := 2
const EXIT_X := 4
# Each trunk: {id, tag, name, x, y, len, horiz, style}
# Verified zero-overlap 6x6 board, solvable in 8 optimal slides, so a first try is
# short: Navy Steamer (2) and Mahogany Crate (3) one right, Emerald Wardrobe (1) two
# down, then Suitcase 101 (0) four out. An idle player is shown the next slide.
const TRUNK_DEFS := [
	{"tag": "101", "name": "Suitcase 101",     "x": 0, "y": 2, "len": 2, "horiz": true,  "style": 0},
	{"tag": "2",   "name": "Emerald Wardrobe", "x": 2, "y": 1, "len": 3, "horiz": false, "style": 1},
	{"tag": "3",   "name": "Navy Steamer",     "x": 2, "y": 4, "len": 3, "horiz": true,  "style": 2},
	{"tag": "4",   "name": "Mahogany Crate",   "x": 2, "y": 5, "len": 3, "horiz": true,  "style": 3},
	{"tag": "5",   "name": "Teal Pullman",     "x": 4, "y": 0, "len": 2, "horiz": false, "style": 4},
	{"tag": "6",   "name": "Ivory Hatbox",     "x": 1, "y": 0, "len": 3, "horiz": true,  "style": 5},
	{"tag": "7",   "name": "Plum Bandbox",     "x": 5, "y": 0, "len": 2, "horiz": false, "style": 6},
	{"tag": "8",   "name": "Brass Valise",     "x": 0, "y": 3, "len": 2, "horiz": false, "style": 7},
]

# -- Site 2: Summit Run (Rail Collector mountain viaduct delivery) -------------
const SUMMIT_LENGTH := 220.0
const ROAD_HALF_WIDTH := 5.2
const DRIVE_MAX_LAT := 4.25
const BAY_S_MIN := 205.5
const BAY_S_MAX := 218.5
const BAY_MAX_LAT := 3.65
const BAY_STOP_SPEED := 0.95
const SUMMIT_STEP := 1.0 / 120.0
const ARCH_STATIONS: Array[float] = [44.0, 92.0, 140.0, 182.0]
# 12 snow-and-confetti drifts placed along the viaduct (s, lateral_x, radius).
const DRIFT_SPECS := [
	[24.0, -2.1, 1.95],
	[36.0,  2.3, 2.05],
	[56.0, -0.4, 2.10],
	[69.0,  2.4, 1.95],
	[81.0, -2.5, 2.05],
	[104.0, 1.9, 2.15],
	[117.0, -2.2, 2.00],
	[129.0, 0.3, 2.10],
	[152.0, -2.4, 2.05],
	[164.0, 2.3, 2.05],
	[175.0, -1.6, 1.90],
	[192.0, 1.8, 1.95],
]

# Mail parcels beside the line, clear of every drift (s, lateral_x). The middle
# of the line still gets there; steering out for a parcel makes the prize bigger.
const MAIL_SPECS := [[46.0, -2.7], [92.0, 2.7], [140.0, -2.7], [182.0, 2.7]]
const MAIL_REACH := 1.55
const MAIL_BONUS := 5
# In a bend the Collector is carried to the outer rail. Steering holds the line;
# W alone scrapes along the rail. Calm motion keeps the old, easy line.
const BEND_PULL := 0.5

# -- Shared attempt state ------------------------------------------------------
var site: int = Site.JUNCTION
var won := false
var failed := false
var started := false
var score := 0
var misses := 0
var feedback := ""
var feedback_left := 0.0
var age := 0.0
var event_pulse := 0
var _slow := false

# -- Site 0 state: Clocktower Junction -----------------------------------------
var switches := PackedInt32Array([0, 0, 0])
var lever_anim := PackedFloat32Array([0.0, 0.0, 0.0])
var train_phase: int = TrainPhase.STAGED
var train_t := 0.0
var train_route := 0
var train_fast := false
var train_pause := 0.0
var parcel_index := 0
var delivered_depots := PackedInt32Array([0, 0, 0, 0])
var wrong_depot := -1
var wrong_glow := 0.0

# -- Site 1 state: The Velvet Limited ------------------------------------------
var trunks: Array[Dictionary] = []
var selected_trunk := 0
var moves := 0
var undo_stack: Array[Dictionary] = []
var suitcase_exit_slide := 0.0
var blocked_bump := 0.0
var blocked_dir := Vector2.ZERO
var velvet_idle := 0.0
# Transient details of the current feedback. The scope supplies the player's
# controls without parsing a sentence or running the hint search again.
var feedback_trunk := -1
var feedback_slide := ""

# -- Site 2 state: Summit Run --------------------------------------------------
var cart_s := 0.0
var cart_lat := 0.0
var cart_heading := 0.0
var cart_speed := 0.0
var cart_steer := 0.0
var cart_braking := false
var cart_clock := 0.0
var cart_brake_lever := 0.0
var arch_passed := 0
var mail_taken := PackedByteArray([0, 0, 0, 0])
var arch_glow := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var drift_squash := PackedFloat32Array()
var drift_hit_glow := 0.0
var wall_hit_glow := 0.0
var bay_progress := 0.0
var suitcase_unload := 0.0


func _init(index: int, reduced: bool) -> void:
	site = clampi(index, Site.JUNCTION, Site.SUMMIT)
	_slow = reduced
	drift_squash.resize(DRIFT_SPECS.size())
	reset()


func reset() -> void:
	won = false
	failed = false
	started = false
	score = 0
	misses = 0
	_tell("", 0.0)
	age = 0.0
	event_pulse = 0
	match site:
		Site.JUNCTION:
			for i in 3:
				switches[i] = 0
				lever_anim[i] = 0.0
			for i in 4:
				delivered_depots[i] = 0
			parcel_index = 0
			train_phase = TrainPhase.STAGED
			train_t = 0.0
			train_route = active_route()
			train_fast = false
			train_pause = 0.0
			wrong_depot = -1
			wrong_glow = 0.0
			_tell("Parcel 1 to %s   ·   Click the levers, then the track" % target_depot_name(), 2.4)
		Site.VELVET:
			trunks.clear()
			for i in TRUNK_DEFS.size():
				var d: Dictionary = TRUNK_DEFS[i]
				trunks.append({
					"id": i,
					"tag": str(d["tag"]),
					"name": str(d["name"]),
					"x": int(d["x"]),
					"y": int(d["y"]),
					"len": int(d["len"]),
					"horiz": bool(d["horiz"]),
					"style": int(d["style"]),
					"vis_x": float(d["x"]),
					"vis_y": float(d["y"]),
				})
			selected_trunk = 0
			moves = 0
			undo_stack.clear()
			velvet_idle = 0.0
			suitcase_exit_slide = 0.0
			blocked_bump = 0.0
			blocked_dir = Vector2.ZERO
		Site.SUMMIT:
			cart_s = 0.0
			cart_lat = 0.0
			cart_heading = 0.0
			cart_speed = 0.0
			cart_steer = 0.0
			cart_braking = false
			cart_clock = 0.0
			cart_brake_lever = 0.0
			arch_passed = 0
			mail_taken.fill(0)
			for i in arch_glow.size():
				arch_glow[i] = 0.0
			for i in drift_squash.size():
				drift_squash[i] = 0.0
			drift_hit_glow = 0.0
			wall_hit_glow = 0.0
			bay_progress = 0.0
			suitcase_unload = 0.0
			_tell("Hold left click or W, then stop at Mountain Station", 2.4)


func _tell(text: String, duration := 1.6, trunk := -1, slide := "") -> void:
	feedback = text
	feedback_left = duration
	feedback_trunk = trunk
	feedback_slide = slide


func _pulse() -> void:
	event_pulse += 1


# ==============================================================================
# Site 0: Clocktower Junction (Miniature Railway Routing)
# ==============================================================================

func target_depot() -> int:
	return PARCEL_TARGETS[clampi(parcel_index, 0, PARCEL_TARGETS.size() - 1)]


func target_depot_name() -> String:
	return DEPOT_NAMES[target_depot()]


func active_route() -> int:
	var fork := switches[0]
	var branch := switches[2] if fork == 1 else switches[1]
	return fork * 2 + branch


func lever_locked(index: int) -> bool:
	if train_phase != TrainPhase.ROLLING:
		return false
	if index == 0:
		return train_t >= JUNCTION_FORK_T - 0.03
	return train_t >= JUNCTION_BRANCH_T - 0.03


func throw_lever(index: int) -> bool:
	if site != Site.JUNCTION or won or index < 0 or index > 2:
		return false
	if lever_locked(index):
		_tell("%s locked while express crosses junction" % LEVER_NAMES[index], 1.1)
		return false
	started = true
	switches[index] = 1 - switches[index]
	if train_phase != TrainPhase.REVERSING:
		train_route = active_route()
	_pulse()
	var dir_txt := "RIGHT" if switches[index] == 1 else "LEFT"
	_tell("%s set %s   ·   Line points to %s" % [LEVER_NAMES[index], dir_txt, DEPOT_NAMES[active_route()]], 1.4)
	return true


func dispatch_train() -> bool:
	if site != Site.JUNCTION or won:
		return false
	if train_phase != TrainPhase.STAGED:
		return false
	started = true
	train_route = active_route()
	train_phase = TrainPhase.ROLLING
	train_t = 0.0
	wrong_depot = -1
	_pulse()
	_tell("Express dispatched toward %s" % DEPOT_NAMES[train_route], 1.4)
	return true


func sample_track(route: int, t: float) -> Vector2:
	var pts: Array = TRACK_PATHS[clampi(route, 0, TRACK_PATHS.size() - 1)]
	var segs := pts.size() - 1
	var scaled := clampf(t, 0.0, 1.0) * float(segs)
	var idx := mini(int(floor(scaled)), segs - 1)
	var u := scaled - float(idx)
	var p0: Vector2 = pts[maxi(0, idx - 1)]
	var p1: Vector2 = pts[idx]
	var p2: Vector2 = pts[idx + 1]
	var p3: Vector2 = pts[mini(segs, idx + 2)]
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * u
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3
	)


func sample_track_tangent(route: int, t: float) -> Vector2:
	var a := sample_track(route, maxf(0.0, t - 0.015))
	var b := sample_track(route, minf(1.0, t + 0.015))
	var diff := b - a
	return diff.normalized() if diff.length_squared() > 0.000001 else Vector2(0.0, 1.0)


func _advance_junction(delta: float, fast_hold: bool) -> void:
	train_fast = fast_hold
	wrong_glow = maxf(0.0, wrong_glow - delta * 1.4)
	for i in 3:
		var target := float(switches[i])
		lever_anim[i] = lerpf(lever_anim[i], target, 1.0 - exp(-delta * 14.0)) if delta > 0.0 else lever_anim[i]
	if won or delta <= 0.0:
		return
	match train_phase:
		TrainPhase.STAGED:
			train_route = active_route()
		TrainPhase.ROLLING:
			# Update route dynamically only before passing each switch.
			if train_t < JUNCTION_FORK_T - 0.03:
				train_route = active_route()
			elif train_t < JUNCTION_BRANCH_T - 0.03:
				var locked_fork := train_route >> 1
				var branch := switches[2] if locked_fork == 1 else switches[1]
				train_route = locked_fork * 2 + branch
			var base_rate := 0.38 if _slow else 0.50
			var mult := 1.65 if train_fast else 1.0
			train_t = minf(1.0, train_t + delta * base_rate * mult)
			if train_t >= 1.0:
				var want := target_depot()
				if train_route == want:
					delivered_depots[want] = 1
					score += 1
					_pulse()
					if score >= PARCEL_TARGETS.size():
						won = true
						train_phase = TrainPhase.DELIVERED
						_tell("All parcels routed! Clocktower chiming!", 3.0)
					else:
						train_phase = TrainPhase.DELIVERED
						train_pause = 0.55
						_tell("Parcel %d delivered to %s!" % [score, DEPOT_NAMES[want]], 1.5)
				else:
					misses += 1
					wrong_depot = train_route
					wrong_glow = 1.0
					train_phase = TrainPhase.REVERSING
					_tell("Wrong depot (%s)   ·   Needs %s" % [DEPOT_NAMES[train_route], DEPOT_NAMES[want]], 2.0)
		TrainPhase.DELIVERED:
			train_pause -= delta
			if train_pause <= 0.0:
				parcel_index = mini(score, PARCEL_TARGETS.size() - 1)
				train_phase = TrainPhase.STAGED
				train_t = 0.0
				train_route = active_route()
				_tell("Next parcel: route to %s" % target_depot_name(), 1.8)
		TrainPhase.REVERSING:
			var rev_rate := 0.72 if _slow else 0.90
			train_t = maxf(0.0, train_t - delta * rev_rate)
			if train_t <= 0.0:
				train_phase = TrainPhase.STAGED
				train_route = active_route()
				_tell("Back at tunnel   ·   Throw switches for %s" % target_depot_name(), 1.8)


# ==============================================================================
# Site 1: The Velvet Limited (Suitcase 101 Physical Sliding Luggage Puzzle)
# ==============================================================================

func _occupant_at(gx: int, gy: int, ignore_id := -1) -> int:
	if gx < 0 or gx >= BOARD_SIZE or gy < 0 or gy >= BOARD_SIZE:
		return -2
	for i in trunks.size():
		if i == ignore_id:
			continue
		var tr: Dictionary = trunks[i]
		var tx: int = int(tr["x"])
		var ty: int = int(tr["y"])
		var length: int = int(tr["len"])
		if bool(tr["horiz"]):
			if gy == ty and gx >= tx and gx < tx + length:
				return i
		else:
			if gx == tx and gy >= ty and gy < ty + length:
				return i
	return -1


func select_trunk(index: int) -> void:
	if site != Site.VELVET or won or trunks.is_empty():
		return
	var next := posmod(index, trunks.size())
	velvet_idle = 0.0
	if next != selected_trunk:
		selected_trunk = next
		_pulse()
		# Cycling to the suggested trunk can take several presses of View.
		# Keep the direction visible until the board changes or the hint ends.
		if feedback_left > 0.0 and not feedback_slide.is_empty():
			return
		var tr: Dictionary = trunks[selected_trunk]
		var axis_txt := "Left / Right" if bool(tr["horiz"]) else "Up / Down"
		_tell("Selected #%s %s (%s)" % [str(tr["tag"]), str(tr["name"]), axis_txt], 1.2)


func cycle_trunk(step: int) -> void:
	select_trunk(selected_trunk + step)


func focus_blocker_or_hero() -> void:
	if site != Site.VELVET or won or trunks.is_empty():
		return
	var tr: Dictionary = trunks[selected_trunk]
	var tx: int = int(tr["x"])
	var length: int = int(tr["len"])
	# If Suitcase 101 is selected, jump to the first trunk blocking its exit path.
	if selected_trunk == 0:
		for x in range(tx + length, BOARD_SIZE):
			var occ := _occupant_at(x, EXIT_ROW, 0)
			if occ >= 0:
				select_trunk(occ)
				return
	else:
		# Otherwise jump back to Suitcase 101 directly.
		select_trunk(0)


func undo_velvet_move() -> bool:
	if site != Site.VELVET or won or undo_stack.is_empty():
		return false
	var last: Dictionary = undo_stack.pop_back()
	var idx: int = int(last["id"])
	trunks[idx]["x"] = int(last["x"])
	trunks[idx]["y"] = int(last["y"])
	selected_trunk = idx
	moves = maxi(0, moves - 1)
	score = velvet_progress_steps()
	_pulse()
	_tell("Undid move on %s" % str(trunks[idx]["name"]), 1.0)
	return true


func velvet_progress_steps() -> int:
	if won:
		return 5
	# One step for a free way to the door, one for each column of the case. The
	# fifth is the door itself.
	var hero: Dictionary = trunks[0]
	var hx: int = int(hero["x"])
	var free := 1
	for col in range(hx + 2, BOARD_SIZE):
		if _occupant_at(col, EXIT_ROW, 0) != -1:
			free = 0
	return clampi(hx + free, 0, 4)


func _select_neighbor_in_direction(dir: Vector2i) -> void:
	var cur: Dictionary = trunks[selected_trunk]
	var cx: float = float(cur["x"]) + (float(cur["len"]) * 0.5 if bool(cur["horiz"]) else 0.5)
	var cy: float = float(cur["y"]) + (0.5 if bool(cur["horiz"]) else float(cur["len"]) * 0.5)
	var dvec := Vector2(float(dir.x), float(dir.y)).normalized()
	var best_id := -1
	var best_cost := INF
	for i in trunks.size():
		if i == selected_trunk:
			continue
		var tr: Dictionary = trunks[i]
		var tx: float = float(tr["x"]) + (float(tr["len"]) * 0.5 if bool(tr["horiz"]) else 0.5)
		var ty: float = float(tr["y"]) + (0.5 if bool(tr["horiz"]) else float(tr["len"]) * 0.5)
		var diff := Vector2(tx - cx, ty - cy)
		var along := diff.dot(dvec)
		if along <= 0.15:
			continue
		var perp := absf(diff.x * (-dvec.y) + diff.y * dvec.x)
		var cost := along + perp * 1.45
		if cost < best_cost:
			best_cost = cost
			best_id = i
	if best_id >= 0:
		select_trunk(best_id)


const HINT_AFTER := 7.0

# The next slide on a shortest way out: [trunk, direction]. A breadth-first
# search over the few hundred boards that can be reached in that many slides.
func velvet_hint() -> Array:
	if site != Site.VELVET or won:
		return []
	var size := trunks.size()
	var start := PackedByteArray()
	var lengths := PackedInt32Array()
	var steps := PackedInt32Array()
	var bases := PackedInt32Array()
	for tr: Dictionary in trunks:
		var horiz := bool(tr["horiz"])
		start.append(int(tr["x"]) if horiz else int(tr["y"]))
		lengths.append(int(tr["len"]))
		steps.append(1 if horiz else BOARD_SIZE)
		bases.append(int(tr["y"]) * BOARD_SIZE if horiz else int(tr["x"]))
	var seen := {start: true}
	var queue := [start]
	var firsts := [[]]
	var cursor := 0
	while cursor < queue.size():
		var board: PackedByteArray = queue[cursor]
		var first: Array = firsts[cursor]
		cursor += 1
		if board[0] >= EXIT_X:
			return first
		var taken := PackedByteArray()
		taken.resize(BOARD_SIZE * BOARD_SIZE)
		for i in size:
			for k in lengths[i]:
				taken[bases[i] + (board[i] + k) * steps[i]] = 1
		for i in size:
			for dir: int in [-1, 1]:
				var lead := board[i] + (lengths[i] if dir > 0 else -1)
				if lead < 0 or lead >= BOARD_SIZE or taken[bases[i] + lead * steps[i]]:
					continue
				var next := board.duplicate()
				next[i] = board[i] + dir
				if not seen.has(next):
					seen[next] = true
					queue.append(next)
					firsts.append(first if not first.is_empty() else [i, dir])
	return []


func _show_hint() -> void:
	var hint := velvet_hint()
	if hint.is_empty():
		return
	var tr: Dictionary = trunks[hint[0]]
	var key := ("D" if hint[1] > 0 else "A") if bool(tr["horiz"]) else ("S" if hint[1] > 0 else "W")
	var label := str(tr["name"]) if hint[0] == 0 else "#%s %s" % [tr["tag"], tr["name"]]
	_tell("Hint   ·   " + label, 6.0, hint[0], key)


func velvet_direction(dir: Vector2i) -> bool:
	velvet_idle = 0.0
	if site != Site.VELVET or won or trunks.is_empty():
		return false
	if dir == Vector2i.ZERO:
		return false
	started = true
	var tr: Dictionary = trunks[selected_trunk]
	var horiz: bool = bool(tr["horiz"])
	var aligned := (horiz and dir.x != 0 and dir.y == 0) or (not horiz and dir.y != 0 and dir.x == 0)
	if not aligned:
		_select_neighbor_in_direction(dir)
		return false
	var old_x: int = int(tr["x"])
	var old_y: int = int(tr["y"])
	var length: int = int(tr["len"])
	var nx := old_x + dir.x
	var ny := old_y + dir.y
	# Check leading cell bounds & occupancy.
	var check_x := nx + (length - 1) if dir.x > 0 else nx
	var check_y := ny + (length - 1) if dir.y > 0 else ny
	var occ := _occupant_at(check_x, check_y, selected_trunk)
	if occ != -1:
		blocked_bump = 1.0
		blocked_dir = Vector2(float(dir.x), float(dir.y))
		if occ >= 0:
			var blocker: Dictionary = trunks[occ]
			_tell("Blocked by #%s %s" % [blocker["tag"], blocker["name"]], 1.4, occ)
		else:
			_tell("Brass luggage rack edge", 0.9)
		return false
	undo_stack.append({"id": selected_trunk, "x": old_x, "y": old_y})
	tr["x"] = nx
	tr["y"] = ny
	moves += 1
	_pulse()
	if selected_trunk == 0 and nx >= EXIT_X and ny == EXIT_ROW:
		won = true
		score = 5
		_tell("Suitcase 101 retrieved in %d moves!" % moves, 3.0)
		return true
	score = velvet_progress_steps()
	_tell("%s slid   ·   %d moves" % [str(tr["name"]), moves], 0.95)
	return true


func _advance_velvet(delta: float) -> void:
	blocked_bump = maxf(0.0, blocked_bump - delta * 5.0)
	if delta <= 0.0:
		return
	if not won:
		velvet_idle += delta
		if velvet_idle >= HINT_AFTER:
			velvet_idle = 0.0
			_show_hint()
	var k := 1.0 - exp(-delta * (10.0 if _slow else 16.0))
	for i in trunks.size():
		var tr: Dictionary = trunks[i]
		tr["vis_x"] = lerpf(float(tr["vis_x"]), float(tr["x"]), k)
		tr["vis_y"] = lerpf(float(tr["vis_y"]), float(tr["y"]), k)
	if won:
		suitcase_exit_slide = minf(1.0, suitcase_exit_slide + delta * (0.95 if _slow else 1.35))


# ==============================================================================
# Site 2: Summit Run (Rail Collector Mountain Viaduct Delivery)
# ==============================================================================

static func road_center_x(s: float) -> float:
	# Smooth S-curve alpine viaduct tapering straight at launch (s=0) and Mountain Station (s>=202).
	var t_start := clampf(s / 28.0, 0.0, 1.0)
	var ease_start := t_start * t_start * (3.0 - 2.0 * t_start)
	var t_end := clampf((204.0 - s) / 34.0, 0.0, 1.0)
	var ease_end := t_end * t_end * (3.0 - 2.0 * t_end)
	var env := ease_start * ease_end
	return env * (11.5 * sin(s * 0.032) + 4.2 * sin(s * 0.068 + 0.7))


static func road_slope_dx_ds(s: float) -> float:
	var eps := 0.25
	return (road_center_x(s + eps) - road_center_x(s - eps)) / (2.0 * eps)


## How sharply the road turns: positive bends to the right.
static func road_bend(s: float) -> float:
	return (road_slope_dx_ds(s + 0.5) - road_slope_dx_ds(s - 0.5))


static func road_world_pos(s: float, lat: float) -> Vector3:
	return Vector3(road_center_x(s) + lat, 0.0, -s)


func in_delivery_bay() -> bool:
	return cart_s >= BAY_S_MIN and cart_s <= BAY_S_MAX and absf(cart_lat) <= BAY_MAX_LAT


func _advance_summit(delta: float, axis: Vector2, handbrake: bool) -> void:
	drift_hit_glow = maxf(0.0, drift_hit_glow - delta * 2.6)
	wall_hit_glow = maxf(0.0, wall_hit_glow - delta * 3.0)
	for i in arch_glow.size():
		arch_glow[i] = maxf(0.0, arch_glow[i] - delta * 1.4)
	if won:
		if delta > 0.0:
			cart_speed = lerpf(cart_speed, 0.0, 1.0 - exp(-delta * 6.0))
			cart_brake_lever = lerpf(cart_brake_lever, 1.0, 1.0 - exp(-delta * 8.0))
			suitcase_unload = minf(1.0, suitcase_unload + delta * (0.85 if _slow else 1.25))
		return
	if failed:
		if delta > 0.0:
			cart_speed = lerpf(cart_speed, 0.0, 1.0 - exp(-delta * 5.0))
		return
	cart_braking = handbrake or (axis.y < -0.15 and cart_speed > 0.25)
	if delta > 0.0:
		var lever_target := 1.0 if cart_braking else 0.0
		cart_brake_lever = lerpf(cart_brake_lever, lever_target, 1.0 - exp(-delta * 14.0))
	if absf(axis.y) > 0.05 or absf(axis.x) > 0.05 or handbrake:
		started = true
	if not started or delta <= 0.0:
		return
	cart_clock += delta
	var steps := maxi(1, ceili(delta / SUMMIT_STEP))
	var dt := delta / float(steps)
	var max_speed := 15.8 if _slow else 18.4
	var min_rev := -5.8
	for _i in steps:
		# Throttle, service brake, reverse, and Space air brake.
		if handbrake:
			cart_speed = move_toward(cart_speed, 0.0, 24.0 * dt)
		elif axis.y > 0.05:
			cart_speed = minf(max_speed, cart_speed + 13.8 * axis.y * dt)
		elif axis.y < -0.05:
			if cart_speed > 0.15:
				cart_speed = maxf(0.0, cart_speed + 20.5 * axis.y * dt)
			else:
				cart_speed = maxf(min_rev, cart_speed + 9.5 * axis.y * dt)
		else:
			# Letting go inside the bay is enough to stop there.
			cart_speed = move_toward(cart_speed, 0.0, (19.0 if in_delivery_bay() else 4.8) * dt)
		# Responsive steering with smooth self-centering along the curved viaduct.
		cart_steer = lerpf(cart_steer, axis.x, 1.0 - exp(-dt * 11.0))
		var speed_factor := clampf(absf(cart_speed) / 4.5, 0.25, 1.0)
		var rev_sign := -1.0 if cart_speed < -0.25 else 1.0
		var target_heading := clampf(cart_steer * rev_sign * 0.44 * speed_factor, -0.48, 0.48)
		cart_heading = lerpf(cart_heading, target_heading, 1.0 - exp(-dt * (7.5 if _slow else 9.5)))
		# Advance along viaduct arc and lateral lane.
		var ds := cart_speed * cos(cart_heading) * dt
		var dlat := cart_speed * sin(cart_heading) * dt
		if not _slow:
			dlat -= road_bend(cart_s) * cart_speed * cart_speed * BEND_PULL * dt
		cart_s += ds
		cart_lat += dlat
		# Road bounds (start buffer and Mountain Station end buffer).
		if cart_s < 0.0:
			cart_s = 0.0
			if cart_speed < 0.0:
				cart_speed = 0.0
		elif cart_s > SUMMIT_LENGTH + 2.2:
			cart_s = SUMMIT_LENGTH + 2.2
			if cart_speed > 0.0:
				cart_speed *= -0.18
				wall_hit_glow = 1.0
				_tell("Overshot bay! Reverse (S) into the green chevron pad", 1.8)
		# Ornate brass viaduct railings containment.
		if absf(cart_lat) > DRIVE_MAX_LAT:
			var edge_sign := 1.0 if cart_lat > 0.0 else -1.0
			cart_lat = edge_sign * DRIVE_MAX_LAT
			if cart_heading * edge_sign > 0.0:
				cart_heading *= 0.35
			cart_speed *= 0.94 if _slow else 0.982
			wall_hit_glow = 1.0
			if not _slow and feedback_left <= 0.0:
				_tell("On the rail! Hold %s" % ("A" if edge_sign > 0.0 else "D"), 0.9)
		# High snow & confetti drifts slow the Collector cleanly without trapping it.
		for d_idx in DRIFT_SPECS.size():
			var spec: Array = DRIFT_SPECS[d_idx]
			var ds_d := cart_s - float(spec[0])
			var dl_d := cart_lat - float(spec[1])
			var rad := float(spec[2]) + 0.85
			if ds_d * ds_d + dl_d * dl_d <= rad * rad:
				if drift_squash[d_idx] < 0.5:
					_pulse()
					_tell("Plowing confetti drift!", 0.85)
				drift_squash[d_idx] = minf(1.0, drift_squash[d_idx] + dt * 4.5)
				drift_hit_glow = 1.0
				if cart_speed > 5.8:
					cart_speed = maxf(5.8, cart_speed - 16.5 * dt)
		for i in MAIL_SPECS.size():
			if not mail_taken[i] and absf(cart_s - float(MAIL_SPECS[i][0])) < 1.8 and absf(cart_lat - float(MAIL_SPECS[i][1])) < MAIL_REACH:
				mail_taken[i] = 1
				_pulse()
				_tell("Mail %d / %d   ·   Venue Surge +%d%%" % [mail_count(), MAIL_SPECS.size(), mail_count() * MAIL_BONUS], 1.4)
		# Aurora Arch milestones (4 arches before the station).
		while arch_passed < ARCH_STATIONS.size() and cart_s >= ARCH_STATIONS[arch_passed]:
			arch_glow[arch_passed] = 1.0
			arch_passed += 1
			score = arch_passed
			_pulse()
			if arch_passed == ARCH_STATIONS.size():
				_tell("Mountain Station ahead! Let go of W in the green bay", 2.0)
			else:
				# News of a parcel taken in the arch goes first.
				if not feedback.begins_with("Mail") or feedback_left <= 0.0:
					_tell("Aurora Arch %d / %d cleared" % [arch_passed, ARCH_STATIONS.size()], 1.0)
		# Delivery bay docking & controlled stop check.
		if in_delivery_bay():
			if absf(cart_speed) <= BAY_STOP_SPEED:
				bay_progress = minf(1.0, bay_progress + dt * 5.0)
				if bay_progress >= 1.0 or absf(cart_speed) <= 0.35:
					cart_speed = 0.0
					won = true
					score = ARCH_STATIONS.size() + 1
					_tell("Suitcase 101 delivered to Mountain Station!", 3.0)
					return
			else:
				bay_progress = maxf(0.0, bay_progress - dt * 2.0)
				if feedback_left <= 0.1:
					_tell("Let go of W or hold Space to stop here!", 0.9)
		else:
			bay_progress = maxf(0.0, bay_progress - dt * 3.0)


# ==============================================================================
# Unified advance tick
# ==============================================================================

func mail_count() -> int:
	return mail_taken.count(1)


## What the parcels add to the prize, in percent.
func bonus() -> int:
	return mail_count() * MAIL_BONUS if site == Site.SUMMIT else 0


func advance(delta: float, axis: Vector2, action_hold := false) -> void:
	var dt := clampf(delta, 0.0, 0.1)
	age += dt
	feedback_left = maxf(0.0, feedback_left - dt)
	match site:
		Site.JUNCTION:
			_advance_junction(dt, action_hold)
		Site.VELVET:
			_advance_velvet(dt)
		Site.SUMMIT:
			_advance_summit(dt, axis, action_hold)
