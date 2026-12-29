extends "res://game/factory/boss/proprietor_rig.gd"
## The Proprietor come down to fight. Five and a half metres of the same gilt
## and paper, standing on his own two brass legs, with the minute hand of the
## hotel clock for a sword. Everything here is physical: the arms never leave
## his shoulders, the feet stay where they are planted, and the arena reads
## blade_segment() and hurt_capsules() to decide who was hit by what.
##
## Poses are written in metres in his own frame: +Z is forward, -X his right.

const LIMBS_SCENE := preload("res://game/factory/boss/assets/proprietor_limbs.glb")
const SWORD_SCENE := preload("res://game/factory/boss/assets/proprietor_sword.glb")
const SIZE := 0.42
const BLADE_FROM := 0.45
const BLADE_TO := 3.75
const HILT := 0.62
const UPPER_ARM := 1.32
const FOREARM := 1.30
const THIGH := 1.26
const SHIN := 1.26
const HIP := Vector3(0.40, 2.28, 0.0)
const STANCE := [Vector3(-0.62, 0, -0.34), Vector3(0.60, 0, 0.36)]
const PALM := 0.80
## The big sword blows start with a stamp of the front boot.
const STAMPS := [&"cleave", &"backhand", &"overhead", &"thrust", &"claw",
	&"lift", &"false_hour", &"stutter", &"snatch", &"impale"]
const Forms = preload("res://game/factory/boss/proprietor_forms.gd")

## grip, aim: where the sword hand is and where the blade points.
## yaw, pitch: the turn and bow of the chest. drop: how deep he sinks.
## off: the free hand, or both hands on the hilt when `two` is set.
const REST := {"grip": Vector3(-1.30, 1.85, 1.10), "aim": Vector3(-0.30, -0.42, 0.85), "yaw": -0.18, "pitch": 0.06,
	"drop": 0.12, "off": Vector3(1.35, 2.25, 1.05), "two": 0.0, "go": 0.0, "up": 0.0, "turn": 0.0}

## Every move is a list of keys: [seconds, easing, pose changes]. `tell` is when
## the blow is let go, `hit` when it can no longer hurt, `end` when he may act
## again, `chain` when a string may continue. `go` is metres of advance so far,
## `turn` his whole body turning, `up` the height of a leap. `hold` marks the
## key that a delayed release waits on.
const MOVES := {
	&"flick": Forms.FLICK, &"needle": Forms.NEEDLE, &"lift": Forms.LIFT,
	&"kick": Forms.KICK, &"snatch": Forms.SNATCH, &"traverse": Forms.TRAVERSE,
	&"false_hour": Forms.FALSE_HOUR, &"stutter": Forms.STUTTER, &"reap": Forms.REAP,
	&"intercept": Forms.INTERCEPT,
	&"impale": Forms.IMPALE, &"wing_cut": Forms.WING_CUT, &"plummet": Forms.PLUMMET,
	&"cleave": {"tell": 0.85, "hit": 1.27, "chain": 1.47, "end": 2.12, "damage": 24.0, "keys": [
		[0.52, "out", {"grip": Vector3(-2.00, 3.35, -0.30), "aim": Vector3(-0.62, 0.62, -0.48), "yaw": -0.85, "pitch": -0.04, "drop": 0.14, "off": Vector3(0.95, 2.60, 1.55)}],
		[0.80, "hold", {"grip": Vector3(-1.95, 3.25, -0.55), "aim": Vector3(-0.60, 0.50, -0.62), "yaw": -1.02, "drop": 0.34}],
		[0.94, "in", {"yaw": -0.66, "drop": 0.46, "pitch": 0.06, "go": 0.35, "grip": Vector3(-2.00, 3.00, -0.45)}],
		[1.04, "in", {"grip": Vector3(-1.95, 2.05, 0.75), "aim": Vector3(-0.96, 0.04, 0.26), "yaw": -0.42, "pitch": 0.10, "drop": 0.40, "go": 0.5}],
		[1.12, "line", {"grip": Vector3(-0.35, 1.55, 2.10), "aim": Vector3(-0.05, -0.12, 0.99), "yaw": 0.12, "pitch": 0.20, "go": 1.2, "off": Vector3(1.60, 2.30, 0.10)}],
		[1.22, "line", {"grip": Vector3(1.15, 1.60, 1.55), "aim": Vector3(0.96, -0.10, 0.24), "yaw": 0.72, "go": 1.6}],
		[1.43, "out", {"grip": Vector3(1.35, 2.00, 0.80), "aim": Vector3(0.80, 0.16, -0.58), "yaw": 0.98, "pitch": 0.12, "drop": 0.30, "off": Vector3(1.75, 2.10, -0.60)}],
		[2.12, "slow", {}]]},
	&"backhand": {"tell": 0.59, "hit": 1.04, "chain": 1.25, "end": 1.89, "damage": 22.0, "keys": [
		[0.36, "out", {"grip": Vector3(1.10, 2.75, 0.55), "aim": Vector3(0.62, 0.40, -0.68), "yaw": 1.00, "pitch": -0.02, "drop": 0.12, "off": Vector3(1.60, 2.30, -0.20)}],
		[0.55, "hold", {"grip": Vector3(1.05, 2.70, 0.45), "aim": Vector3(0.50, 0.34, -0.80), "yaw": 1.12, "drop": 0.32}],
		[0.70, "in", {"yaw": 0.80, "drop": 0.44, "pitch": 0.06, "go": 0.30, "grip": Vector3(1.10, 2.50, 0.60)}],
		[0.80, "in", {"grip": Vector3(1.25, 1.95, 1.30), "aim": Vector3(0.96, 0.02, 0.28), "yaw": 0.55, "pitch": 0.10, "drop": 0.38, "go": 0.4}],
		[0.88, "line", {"grip": Vector3(-0.05, 1.55, 2.15), "aim": Vector3(0.05, -0.12, 0.99), "yaw": 0.0, "pitch": 0.18, "go": 1.1}],
		[0.98, "line", {"grip": Vector3(-1.70, 1.65, 1.35), "aim": Vector3(-0.96, -0.08, 0.26), "yaw": -0.66, "go": 1.5, "off": Vector3(1.30, 2.30, 0.90)}],
		[1.21, "out", {"grip": Vector3(-2.05, 2.15, 0.10), "aim": Vector3(-0.80, 0.22, -0.55), "yaw": -0.92, "drop": 0.28}],
		[1.89, "slow", {}]]},
	&"overhead": {"tell": 0.95, "hit": 1.31, "chain": 9.00, "end": 2.45, "damage": 34.0, "floor": true, "keys": [
		[0.62, "out", {"grip": Vector3(-1.40, 4.08, 1.38), "aim": Vector3(-0.46, 0.87, -0.10), "yaw": -0.36, "pitch": -0.16, "drop": 0.02, "two": 1.0}],
		[0.91, "hold", {"grip": Vector3(-1.50, 4.24, 1.14), "aim": Vector3(-0.56, 0.72, -0.40), "yaw": -0.52, "pitch": -0.28, "drop": 0.16}],
		[1.12, "in", {"grip": Vector3(-1.42, 3.92, 2.12), "aim": Vector3(-0.08, 0.64, 0.76), "pitch": 0.05, "yaw": 0.0, "drop": 0.30, "go": 0.7}],
		[1.24, "line", {"grip": Vector3(-0.15, 1.45, 2.15), "aim": Vector3(0.0, -0.36, 0.93), "pitch": 0.52, "drop": 0.62, "go": 1.7}],
		[1.95, "hold2", {"pitch": 0.50, "drop": 0.66}],
		[2.45, "slow", {}]]},
	&"thrust": {"tell": 0.88, "hit": 1.37, "chain": 1.63, "end": 2.08, "damage": 30.0, "lunge": 4.0, "keys": [
		[0.56, "out", {"grip": Vector3(-1.65, 2.35, -0.95), "aim": Vector3(0.10, -0.06, 0.99), "yaw": -0.92, "pitch": 0.02, "drop": 0.30, "off": Vector3(0.10, 2.35, 1.95)}],
		[0.84, "hold", {"grip": Vector3(-1.70, 2.30, -1.20), "aim": Vector3(0.12, -0.07, 0.99), "yaw": -1.05, "drop": 0.46}],
		[1.03, "out", {"grip": Vector3(-1.55, 2.05, -0.80), "yaw": -0.62, "pitch": 0.22, "drop": 0.62, "go": 0.7, "off": Vector3(1.20, 2.10, 1.10)}],
		[1.16, "in", {"grip": Vector3(-0.12, 1.42, 2.25), "aim": Vector3(-0.02, -0.09, 0.99), "yaw": 0.40, "pitch": 0.28, "drop": 0.52, "go": 3.0, "off": Vector3(1.70, 2.20, -0.60)}],
		[1.34, "out", {"grip": Vector3(-0.08, 1.38, 2.35), "yaw": 0.52, "go": 4.0}],
		[1.59, "hold2", {}],
		[2.08, "slow", {}]]},
	&"spin": {"tell": 0.59, "hit": 1.46, "chain": 9.00, "end": 2.54, "damage": 26.0, "keys": [
		[0.46, "out", {"grip": Vector3(-1.75, 2.30, -0.60), "aim": Vector3(-0.62, 0.02, -0.78), "yaw": -1.00, "pitch": 0.12, "drop": 0.52, "off": Vector3(0.90, 2.20, 1.60)}],
		[0.55, "hold", {"yaw": -1.15, "drop": 0.70}],
		[0.80, "in", {"grip": Vector3(-1.95, 1.45, 0.80), "aim": Vector3(-0.92, -0.10, 0.38), "yaw": -0.30, "pitch": 0.18, "drop": 0.66, "turn": 0.6, "off": Vector3(1.80, 2.20, 0.0)}],
		[1.46, "line", {"turn": 6.5, "go": 1.2}],
		[1.68, "out", {"turn": TAU + 0.9, "grip": Vector3(-0.20, 1.70, 1.90), "aim": Vector3(0.55, -0.25, 0.80), "yaw": 0.50}],
		[2.09, "hold2", {"turn": TAU, "drop": 0.86}],
		[2.54, "slow", {"turn": TAU}]]},
	&"leap": {"tell": 0.99, "hit": 1.30, "chain": 9.0, "end": 2.38, "damage": 34.0, "floor": true, "reach": true, "keys": [
		# The free hand leads the vault, then sweeps back for balance. Carry the
		# minute hand outside the crown until the point swings past the face.
		[0.44, "out", {"grip": Vector3(-1.70, 3.10, -0.80), "aim": Vector3(-0.25, 0.55, -0.80), "yaw": -0.45, "pitch": 0.34, "drop": 0.86, "off": Vector3(0.90, 2.05, 1.65)}],
		[0.56, "hold", {"drop": 0.98}],
		[0.84, "out", {"grip": Vector3(-1.96, 5.18, -0.10), "aim": Vector3(-0.10, 0.60, -0.80), "yaw": -0.1, "pitch": -0.30, "drop": -0.10, "up": 2.9, "go": 0.55, "off": Vector3(1.6, 4.50, 1.95)}],
		[1.12, "in", {"grip": Vector3(-1.86, 4.90, 1.76), "aim": Vector3(-0.10, 0.92, 0.25), "pitch": 0.06, "up": 1.3, "go": 0.92, "off": Vector3(2.5, 3.30, -0.4)}],
		[1.23, "line", {"grip": Vector3(-0.15, 1.35, 2.15), "aim": Vector3(0.0, -0.33, 0.94), "pitch": 0.56, "drop": 0.80, "up": 0.0, "go": 1.0}],
		[1.80, "hold2", {"drop": 0.76}],
		[2.38, "slow", {}]]},
	## The free glove, for whoever hugs his knees.
	&"claw": {"tell": 0.48, "hit": 0.89, "chain": 1.03, "end": 1.53, "damage": 19.0, "glove": true, "keys": [
		[0.36, "out", {"grip": Vector3(-1.60, 1.90, 0.40), "aim": Vector3(-0.60, -0.30, 0.74), "yaw": 0.98, "pitch": 0.0, "drop": 0.24, "off": Vector3(2.75, 3.70, -0.85)}],
		[0.45, "hold", {"yaw": 1.20, "off": Vector3(2.75, 3.80, -1.25), "drop": 0.42}],
		[0.57, "out", {"yaw": 0.72, "pitch": 0.16, "drop": 0.58, "go": 0.45, "off": Vector3(2.60, 3.10, 0.20)}],
		[0.70, "in", {"off": Vector3(1.35, 1.45, 2.05), "yaw": 0.08, "pitch": 0.26, "drop": 0.54, "go": 0.7}],
		[0.87, "line", {"off": Vector3(-0.95, 1.25, 1.80), "yaw": -0.66, "go": 1.0}],
		[1.03, "out", {"off": Vector3(-1.10, 1.70, 1.10), "yaw": -0.80}],
		[1.53, "slow", {}]]},
	## He springs away and leaves the blade behind for whoever follows.
	&"retreat": {"tell": 0.54, "hit": 1.05, "chain": 1.27, "end": 1.67, "damage": 22.0, "keys": [
		[0.36, "out", {"grip": Vector3(1.35, 1.55, 0.75), "aim": Vector3(0.86, -0.34, -0.38), "yaw": 0.95, "pitch": -0.16, "drop": 0.80, "off": Vector3(1.95, 2.90, 0.10)}],
		[0.51, "hold", {"drop": 1.05, "yaw": 1.12, "pitch": -0.26, "go": -0.4}],
		[0.72, "in", {"grip": Vector3(1.25, 1.50, 1.35), "aim": Vector3(0.90, -0.10, 0.42), "yaw": 0.45, "pitch": 0.10, "drop": 0.30, "go": -1.1, "up": 0.35}],
		[0.94, "line", {"grip": Vector3(-1.55, 1.55, 1.45), "aim": Vector3(-0.90, -0.12, 0.42), "yaw": -0.66, "go": -3.4, "up": 0.5}],
		[1.19, "out", {"yaw": -0.82, "go": -4.6, "up": 0.0, "drop": 0.56}],
		[1.67, "slow", {}]]},
	## Phase two: the wings throw him across the arena behind the point.
	&"dash": {"tell": 0.94, "hit": 1.53, "chain": 1.73, "end": 2.36, "damage": 32.0, "floor": true, "reach": true, "wings": true, "keys": [
		[0.60, "out", {"grip": Vector3(-1.65, 2.35, -0.95), "aim": Vector3(0.10, -0.06, 0.99), "yaw": -0.95, "pitch": 0.20, "drop": 0.72, "off": Vector3(0.10, 2.35, 1.95)}],
		[0.90, "hold", {"drop": 0.88, "yaw": -1.05}],
		[1.10, "out", {"grip": Vector3(-1.50, 2.00, -0.75), "yaw": -0.60, "pitch": 0.40, "drop": 0.98, "go": 0.03, "off": Vector3(1.40, 2.20, 0.60)}],
		[1.20, "in", {"drop": 0.80, "grip": Vector3(-0.12, 1.30, 2.25), "aim": Vector3(-0.02, -0.10, 0.99), "yaw": 0.40, "pitch": 0.42, "go": 0.25, "up": 0.25, "off": Vector3(1.80, 2.60, -1.00)}],
		[1.49, "line", {"go": 1.0, "up": 0.2}],
		[1.77, "hold2", {"up": 0.0, "drop": 0.60}],
		[2.36, "slow", {}]]},
}

## Called with the ground position each time a boot comes down hard.
var on_step := Callable()

var move: StringName = &""
var move_time := 0.0
## Seconds the blow is held back at the end of the wind-up.
var delay := 0.0
var tempo := 1.0
## How far a leap or a dash has to carry him.
var reach := 5.0
## How far he draws an overhead in, to bring it down on someone at his knees.
var tuck := 0.0

var _now := {}
var _from := {}
var _keys: Array = []
var _go_before := 0.0
var _turn_before := 0.0
var _weapon: Node3D
var _weapon_mat: StandardMaterial3D
var _edge := Vector3.UP
var _tip_was := Vector3.ZERO
var _coat: Node3D
var _wing_thin := [0.0, 0.0]
var _wing_paint := Meshes.FadedSurfaces.new()
var _wing_parts: Array[Array] = []
var _wing_wait := [0.0, 0.0]
var _wing_delta := 0.0
## The front boot that comes down ahead of a big blow.
var _stamped := false
var _legs: Array[Dictionary] = []
var _elbows: Array[Node3D] = []
var _forearms: Array[Node3D] = []
## Open only while he is being built.
var _limb_art: Node
var _recoil_dir := Vector3.ZERO
var _recoil_k := 0.0
var _recoil_amp := 0.0
## 1 when the legs took it, 0 when the chest did.
var _recoil_low := 0.0
## How far his heading is off Nick, and whether he is stepping round to him.
var heading_error := 0.0
var pivoting := false
var _look := 0.0
var _clear := 0.0
var _solid: Array[Node] = []
## His weight going back while a blow is held, and coming forward to throw it.
var _sway := 0.0
## The blade catches the light as a held blow comes loose.
var _glint := 0.0
## 0..1: the blow he is throwing will run on through the floor.
var omen := 0.0
var _omen := 0.0
var _landing := 0.0
## The heavy cloth comes round after him.
var _drag := 0.0
var _faced := 0.0
var _segment := [Vector3.ZERO, Vector3.ZERO]
var _stride := 0.0
var _support := 0.0
var _double_support := 0.0
var _ribbon := ImmediateMesh.new()
var _trail: Array[Array] = []


func _build_frame() -> void:
	_now = REST.duplicate()
	_from = REST.duplicate()
	_limb_art = LIMBS_SCENE.instantiate()
	# The source stays on the rig until both sleeves have taken their
	# elbows, so leaving halfway through assembly also frees the source.
	(_limb_art as Node3D).hide()
	add_child(_limb_art)
	super()


func _finish_build() -> void:
	super()
	_limb_art.free()
	scale = Vector3.ONE * SIZE
	_wing_paint.prepare(_wings, true)
	for wing in _wing_nodes:
		_wing_parts.append(wing.find_children("*", "GeometryInstance3D", true, false))
	_flock.visible = false
	if is_inside_tree():
		_apply_pose_now()


# --- what the arena asks ----------------------------------------------------

func start_move(kind: StringName, hold := 0.0, speed := 1.0, distance := 5.0) -> void:
	move = kind
	move_time = 0.0
	delay = hold
	tempo = speed
	reach = distance
	_go_before = 0.0
	_turn_before = 0.0
	_stamped = false
	_from = _now.duplicate()
	_from.go = 0.0
	_from.turn = 0.0
	# Each key only names what changes; carry the rest forward, home at the end.
	_keys = [[0.0, "line", _from]]
	var last := REST.duplicate()
	for key: Array in MOVES[kind].keys:
		var pose: Dictionary = last.duplicate()
		if (key[2] as Dictionary).is_empty() or key[1] == "slow":
			var home := REST.duplicate()
			home.go = last.go
			home.turn = last.turn
			pose = home
		pose.merge(key[2], true)
		_keys.append([key[0], key[1], pose])
		last = pose


func stop_move() -> void:
	move = &""
	_sway = 0.0
	_glint = 0.0
	omen = 0.0
	_now.go = 0.0
	_now.turn = 0.0


## The clock of a move: `delay` stretches the moment before the blow.
func _clock() -> float:
	var hold_at := float(MOVES[move].tell) - 0.04
	return move_time if move_time < hold_at else maxf(hold_at, move_time - delay)


func step(delta: float) -> void:
	_wing_delta = delta
	super(delta)


func move_clock() -> float:
	return _clock() if move != &"" else 0.0


func lift_height() -> float:
	return _now.up


## Advance a move. Returns the ground he covers and the turn of his body.
func step_move(delta: float) -> Dictionary:
	var out := {"advance": 0.0, "turn": 0.0}
	if move == &"":
		return out
	# Wind-ups follow the tempo of the string. A blow is always a blow.
	var windup := _clock() < float(MOVES[move].tell)
	move_time += delta / (tempo if windup else 1.0)
	var now := _sample(_clock())
	var far := 1.0
	if bool(MOVES[move].get("reach", false)):
		far = reach
	elif MOVES[move].has("lunge"):
		# A lunge stretches to whoever backs away from it.
		far = clampf(reach / float(MOVES[move].lunge), 0.75, 1.7)
	out.advance = (float(now.go) - _go_before) * far
	out.turn = float(now.turn) - _turn_before
	_go_before = now.go
	_turn_before = now.turn
	_now = _strain(now)
	if move == &"snatch":
		# Fold his elbow before the fingers close on a point-blank target.
		_now.off.z -= tuck * smoothstep(0.73, 0.94, _clock()) * (1.0 - smoothstep(1.10, 1.44, _clock()))
	if tuck > 0.0 and move in [&"overhead", &"leap", &"backhand", &"spin", &"cleave", &"reap", &"wing_cut", &"false_hour", &"lift", &"flick", &"traverse", &"plummet"]:
		# In a two-handed chop, pull in low. Pulling in while still raised
		# would drag the left arm through the chest.
		var low := 1.0 - smoothstep(1.7, 3.5, float(_now.grip.y)) if move == &"overhead" else 1.0
		_now.grip.z -= tuck * low * smoothstep(0.4, 1.6, float(_now.grip.z))
	return out


## A held blow is never still. He sinks and coils further the longer he waits,
## and in the last quarter of a second his weight tips forward: that is the cue.
func _strain(pose: Dictionary) -> Dictionary:
	var held := move_time - (float(MOVES[move].tell) - 0.04)
	_sway = 0.0
	_glint = 0.0
	if delay <= 0.0:
		return _throw(pose)
	if held <= 0.0:
		return pose
	var after := 1.0 - smoothstep(0.0, 0.14, held - delay)
	# Never eased to a stop: he is still winding when he lets go.
	var coil := clampf(held / maxf(0.1, delay - 0.22), 0.0, 1.0) * after
	var tip := smoothstep(maxf(0.0, delay - 0.28), delay, held) * after
	var side := signf(float(pose.yaw)) if absf(float(pose.yaw)) > 0.2 else 0.0
	var out := pose.duplicate()
	_sway = -0.75 * coil + 1.25 * tip
	# The edge catches the light once, the moment his weight starts to tip.
	_glint = smoothstep(maxf(0.0, delay - 0.30), maxf(0.02, delay - 0.24), held) * after * (1.0 - 0.6 * tip)
	out.drop += 0.62 * coil - 0.18 * tip
	out.yaw += side * (0.58 * coil - 0.74 * tip)
	out.pitch += -0.20 * coil + 0.46 * tip
	out.grip += Vector3(0.0, 0.30 * coil - 0.16 * tip, -0.58 * coil + 0.74 * tip)
	out.off += Vector3(0.0, 0.45 * coil - 0.50 * tip, 0.35 * coil - 0.55 * tip)
	if not reduced_motion:
		out.grip.y += sin(move_time * 41.0) * 0.03 * coil * (1.0 - tip)
	return out


## Every other blow starts from the floor too: the weight rocks back, then his
## shoulders drop into it and the edge glints as he lets go.
func _throw(pose: Dictionary) -> Dictionary:
	var t := _clock() - float(MOVES[move].tell)
	# The three that are hardest to read from below commit a little sooner and
	# with more of his body.
	var plain := 1.0
	if move in [&"claw", &"retreat", &"thrust"]:
		t += 0.07
		plain = 1.6
	var back := smoothstep(-0.20, -0.07, t) * (1.0 - smoothstep(-0.05, 0.05, t))
	var fall := smoothstep(-0.05, 0.08, t) * (1.0 - smoothstep(0.16, 0.36, t))
	_glint = 0.0 if bool(MOVES[move].get("glove", false)) else smoothstep(-0.05, 0.0, t) * (1.0 - smoothstep(0.08, 0.18, t))
	if back + fall <= 0.0:
		return pose
	var out := pose.duplicate()
	_sway = (-0.42 * back + 0.62 * fall) * plain
	out.drop += (-0.10 * back + 0.20 * fall) * plain
	out.pitch += (-0.13 * back + 0.17 * fall) * plain
	# And no two of them alike: elbow, heel, open palm.
	match move:
		&"thrust":
			out.grip += Vector3(-0.15, 0.10, -0.55) * back
			out.yaw -= 0.22 * back
		&"retreat":
			out.drop += 0.22 * back
			out.pitch += 0.16 * back
		&"claw":
			out.off += Vector3(0.35, 0.55, -0.25) * back
	return out


func _sample(at: float) -> Dictionary:
	for i in range(1, _keys.size()):
		if at > float(_keys[i][0]) and i < _keys.size() - 1:
			continue
		var a: Array = _keys[i - 1]
		var b: Array = _keys[i]
		var k := clampf((at - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
		match String(b[1]):
			"in": k = k * k
			"out", "hold2": k = 1.0 - (1.0 - k) * (1.0 - k)
			"hold", "slow": k = smoothstep(0.0, 1.0, k)
		return _blend(a[2], b[2], k)
	return _now


func _blend(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for id: String in a:
		if id == "aim":
			var from := (a.aim as Vector3).normalized()
			var to := (b.aim as Vector3).normalized()
			out.aim = _swing(from, to if from.dot(to) > -0.995 else Vector3(0, 0.1, 1).normalized(), k)
		else:
			out[id] = lerp(a[id], b[id], k)
	return out


## Vector3.slerp for directions. Two that all but agree have a cross product too
## short to give it a turning axis; there the straight line is the same path.
static func _swing(from: Vector3, to: Vector3, k: float) -> Vector3:
	return from.lerp(to, k).normalized() if from.cross(to).length_squared() < 1e-12 else from.slerp(to, k)


## The live edge of the sword in the world, hilt first.
func blade_segment() -> Array:
	return _segment


func elbow(side: int) -> Vector3:
	return _elbows[side].global_position


func glove_position() -> Vector3:
	return _hands[LEFT].global_transform * Vector3(0, PALM, 0.3)

func knee_position(side: int) -> Vector3:
	return _legs[side].knee_at


func boot_segment() -> Array:
	var leg := _legs[LEFT]
	return [leg.knee_at, (leg.boot as Node3D).to_global(Vector3(0, 0, 1.18))]


func glove_reach() -> Vector3:
	return _hands[LEFT].global_basis.y.normalized() * 0.75


## What a blade can bite: [from, to, radius] in the world.
func hurt_capsules() -> Array:
	var pelvis := _body.to_global(Vector3(0, 5.0, 0))
	var chest := _torso.to_global(Vector3(0, 3.2, 0))
	var out := [[pelvis, chest, 0.62], [pelvis + Vector3(0, 0.1, 0), pelvis - Vector3(0, 0.95, 0), 0.55]]
	for leg in _legs:
		out.append([leg.hip_at, leg.knee_at, 0.24])
		out.append([leg.knee_at, leg.foot_at, 0.24])
	for side in 2:
		out.append([_elbows[side].global_position, _hands[side].global_position, 0.28])
	return out


## A blow lands on him: what it struck gives, the rest of him follows. `weight`
## runs from about 0.5 for a cut to 1.4 for the riposte.
func take_hit(along: Vector3, weight: float, spot := Vector3.INF) -> void:
	_recoil_dir = (global_basis.inverse() * along).normalized()
	# Nothing strikes him dead centre: the shoulder that was hit goes back.
	if absf(_recoil_dir.x) < 0.45 and spot != Vector3.INF:
		_recoil_dir = (_recoil_dir + Vector3(0.45 * (1.0 if to_local(spot).x < 0.0 else -1.0), 0, 0)).normalized()
	_recoil_k = 1.0
	_recoil_amp = weight
	_recoil_low = 0.0 if spot == Vector3.INF else 1.0 - smoothstep(1.5, 2.7, spot.y - global_position.y)

## Metres of clear air a wing has to leave in front of the lens.
const WING_ROOM := 6.0

func rehearse_wings(fade: float) -> void:
	_wings.visible = fade >= 0.0
	for parts in _wing_parts:
		for part: GeometryInstance3D in parts:
			part.transparency = maxf(fade, 0.0)
			_wing_paint.update(part)

## A wing between the lens and the fight thins out until it has passed. What
## has to stay in sight is Nick, the floor at his feet, and the sword.
func _part_wings(eye: Vector3) -> void:
	if not _wings.visible:
		return
	var step := _wing_delta
	var sword := blade_segment()
	var marks: Array[Vector3] = [look_target, look_target + Vector3(0, -1.5, 0), look_target + Vector3(0, -1.5, 0) + global_basis.x * 0.8,
		look_target + Vector3(0, -1.5, 0) - global_basis.x * 0.8, sword[0], (sword[0] + sword[1]) * 0.5, sword[1]]
	for i in _wing_nodes.size():
		var hides := false
		# Seen from the side, the near one hangs across half the view.
		var out := (_wing_nodes[i].global_transform * Vector3(5.0, 2.0, 0.0) - core_position())
		var broad := out.dot((eye - core_position()).normalized()) > 1.6 and eye.distance_to(core_position()) < 14.0
		for part: Node in _wing_parts[i]:
			var shape := part as GeometryInstance3D
			var into := shape.global_transform.affine_inverse()
			var box := shape.get_aabb()
			for mark in marks:
				if box.intersects_segment(into * eye, into * mark):
					hides = true
					break
		# Nor may it hang in front of the lens like a curtain.
		if not hides:
			var centre := eye.distance_to(core_position())
			for part: Node in _wing_parts[i]:
				var shape := part as GeometryInstance3D
				var near := eye.distance_to(shape.global_transform * (shape.global_transform.affine_inverse() * eye).clamp(shape.get_aabb().position, shape.get_aabb().end))
				if near < minf(WING_ROOM, centre * 0.72):
					hides = true
					break
		# Once thinned it stays so for a moment: a breath must not make it flicker.
		_wing_wait[i] = 0.45 if hides else maxf(0.0, _wing_wait[i] - step)
		hides = _wing_wait[i] > 0.0
		_wing_thin[i] = move_toward(_wing_thin[i], 0.92 if hides else (0.84 if broad else 0.0), step * (0.82 / 0.08 if hides else 0.82 / 0.22))
		for part: GeometryInstance3D in _wing_parts[i]:
			part.transparency = _wing_thin[i]
			_wing_paint.update(part)


## A lens that ends up against him looks past him, not at a wall of coat. An
## arm or a sleeve that swings close to it goes on its own.
func fade_near(eye: Vector3, _still := false) -> void:
	_part_wings(eye)
	var off := Vector2(eye.x - global_position.x, eye.z - global_position.z).length()
	var body := 0.0 if eye.y > 6.0 else snappedf(1.0 - smoothstep(2.3, 3.9, off), 0.05)
	if off > 7.5 and _clear <= 0.0:
		return
	if _solid.is_empty():
		_solid = find_children("*", "GeometryInstance3D", true, false)
	_clear = 0.0
	for part: Node in _solid:
		if not is_instance_valid(part):
			continue
		var shape := part as GeometryInstance3D
		var box := shape.global_transform * shape.get_aabb()
		var clear := maxf(body, snappedf(1.0 - smoothstep(1.2, 2.6, eye.distance_to(eye.clamp(box.position, box.end))), 0.05))
		if _wings.is_ancestor_of(part):
			clear = maxf(clear, _wing_thin[0 if _wing_nodes[0].is_ancestor_of(part) else 1])
		if _weapon.is_ancestor_of(part):
			# The sword is never lost from sight altogether.
			clear = minf(clear, 0.6)
		_clear = maxf(_clear, clear)
		if not is_equal_approx(shape.transparency, clear):
			shape.transparency = clear

func body_axis() -> PackedVector3Array:
	return PackedVector3Array([_body.to_global(Vector3(0, 3.0, 0)), _torso.to_global(Vector3(0, 4.4, 0))])


# --- pose -------------------------------------------------------------------

func _goal_pose() -> Dictionary:
	var p := REST.duplicate()
	var breath := 0.0 if reduced_motion else sin(_time * 1.5)
	p.grip += Vector3(0, 0.04 * breath, 0)
	p.pitch += 0.015 * breath
	match _pose:
		&"stagger":
			p.merge({"grip": Vector3(-1.15, 1.75, 1.10), "aim": Vector3(-0.12, -0.97, 0.20), "yaw": -0.10, "pitch": 0.62,
				"drop": 1.28, "off": Vector3(0.85, 0.62, 1.20)}, true)
		# Half his clockwork gives: he is thrown upright, not onto his knees.
		&"arch":
			p.merge({"grip": Vector3(-2.35, 2.30, -0.55), "aim": Vector3(-0.80, -0.35, -0.45), "yaw": 0.30, "pitch": -0.62,
				"drop": -0.05, "off": Vector3(2.35, 2.45, -0.55)}, true)
		&"exhausted":
			p.merge({"grip": Vector3(-1.2, 1.7, 1.3), "aim": Vector3(-0.1, -0.5, 0.86), "pitch": 0.45, "drop": 0.6}, true)
		&"roar", &"wings_flare":
			p.merge({"grip": Vector3(-2.35, 3.60, 0.35), "aim": Vector3(-0.55, 0.80, 0.10), "yaw": -0.06, "pitch": -0.22,
				"drop": 0.02, "off": Vector3(2.35, 3.60, 0.45)}, true)
		# The gust: he folds in on himself, then throws everything open.
		&"gather":
			p.merge({"grip": Vector3(0.55, 2.05, 1.15), "aim": Vector3(0.80, 0.55, -0.25), "yaw": 0.30, "pitch": 0.42,
				"drop": 0.80, "off": Vector3(-0.35, 2.20, 1.25)}, true)
		&"burst":
			p.merge({"grip": Vector3(-2.45, 2.70, 0.55), "aim": Vector3(-0.92, 0.12, 0.36), "yaw": -0.10, "pitch": -0.24,
				"drop": 0.10, "off": Vector3(2.45, 2.70, 0.55)}, true)
		# The rush: the blade goes up in both hands and into the floor, once for each wave.
		&"raise":
			p.merge({"grip": Vector3(-0.20, 4.45, 1.70), "aim": Vector3(0.0, -0.95, 0.30), "pitch": -0.26, "drop": -0.06, "two": 1.0}, true)
		&"plant":
			p.merge({"grip": Vector3(-0.10, 2.95, 1.45), "aim": Vector3(0.0, -0.99, 0.12), "pitch": 0.50, "drop": 0.72, "two": 1.0}, true)
		&"conduct":
			var sway := 0.0 if reduced_motion else sin(_time * 5.0) * 0.25
			p.merge({"off": Vector3(1.5 + sway, 4.9, 0.7), "yaw": 0.10, "pitch": -0.08}, true)
	return p


func _step_body(delta: float) -> void:
	if move == &"":
		var goal := _goal_pose()
		var rate := 5.5 if _pose == &"idle" else (26.0 if _pose in [&"burst", &"plant", &"arch"] else 9.0)
		_now = _blend(_now, goal, 1.0 if delta <= 0.0 else _smooth(rate, delta))
	_recoil_k = maxf(0.0, _recoil_k - delta / lerpf(0.30, 0.62, clampf(_recoil_amp, 0.0, 1.0)))
	# Struck in two frames, then the clockwork swings back past upright.
	var since := 1.0 - _recoil_k
	var give := smoothstep(0.0, 0.14, since) * cos(minf(since, 1.0) * PI * 0.72) * (1.0 - since) * 1.35 * _recoil_amp * (0.25 if reduced_motion else 1.0)
	# A blow already on its way is not knocked off its line.
	if move != &"":
		give *= lerpf(1.0, 0.3, smoothstep(float(MOVES[move].tell) - 0.12, float(MOVES[move].tell), _clock()) * (1.0 - smoothstep(float(MOVES[move].hit), float(MOVES[move].hit) + 0.12, _clock())))
	var push := _recoil_dir * (0.22 + 0.10 * _recoil_low) * give
	var high := 1.0 - _recoil_low
	# Eyes and shoulders find Nick before the feet do.
	_look = lerpf(_look, clampf(heading_error, -0.55, 0.55) if move == &"" and _pose != &"stagger" else 0.0, 1.0 if delta <= 0.0 else _smooth(9.0, delta))
	var want := Vector2(clampf(glide_velocity.z * 0.035, -0.12, 0.14), clampf(-glide_velocity.x * 0.03, -0.10, 0.10))
	_lean = _lean.lerp(want, 1.0 if delta <= 0.0 else _smooth(5.0, delta))
	# Follow the actual boots. When the right leg swings, carry his weight
	# over the planted left one. The shoulders turn against the pelvis.
	var walking := move == &"" and _pose == &"idle" and glide_velocity.length() > 0.1
	var stepping := 0.0
	var bob := 0.0
	for i in _legs.size():
		var leg := _legs[i]
		if float(leg.k) < 1.0:
			var swing := sin(PI * float(leg.k))
			bob = maxf(bob, swing * 0.07)
			stepping += swing * (1.0 if i == RIGHT else -1.0)
	var lead := 0.0
	if walking:
		var spread: Vector3 = _legs[LEFT].at - _legs[RIGHT].at
		lead = clampf(spread.dot(global_basis.z.normalized()) - (STANCE[LEFT].z - STANCE[RIGHT].z), -1.0, 1.0)
	var weight := 0.35 if reduced_motion else 1.0
	_stride = lerpf(_stride, lead * weight, _smooth(14.0, delta))
	_support = lerpf(_support, stepping * weight if walking else 0.0, _smooth(19.0, delta))
	var height := HIP.y + 0.16 - float(_now.drop) + float(_now.up) + bob - (0.10 + 0.16 * _recoil_low) * absf(give)
	_body.position = Vector3(push.x + _support * 0.10, height, push.z + (_sway if move != &"" else 0.0)) / SIZE - Vector3(0, 5.2, 0)
	_body.rotation = Vector3(_lean.x + _recoil_dir.z * 0.12 * _recoil_low * give, _recoil_dir.x * 0.14 * _recoil_low * give - 0.07 * _stride, _lean.y - _recoil_dir.x * 0.13 * _recoil_low * give)
	var shake := 0.0 if reduced_motion else sin(_time * 34.0) * _wobble * 0.035
	_torso.rotation = Vector3(float(_now.pitch) + _recoil_dir.z * (0.14 + 0.18 * high) * give, float(_now.yaw) + _look + 0.16 * _stride + _recoil_dir.x * (0.14 + 0.26 * high) * give,
		shake + _support * 0.025 - _recoil_dir.x * 0.14 * high * give)
	if _coat != null:
		if delta > 0.0:
			var spun := angle_difference(_faced, rotation.y) / delta
			_drag = lerpf(_drag, clampf(-spun * 0.03, -0.32, 0.32), _smooth(9.0, delta))
		_faced = rotation.y
		_coat.rotation.y = float(_now.yaw) * 0.45 + _drag
	_head_pitch_extra = -float(_now.pitch) * 0.75 - _recoil_dir.z * 0.35 * give + (0.5 if _pose == &"stagger" and move == &"" else 0.0)


func _step_hands(delta: float) -> void:
	_step_legs(delta)
	var shoulder_frame := _body.transform * _torso.transform
	var grip: Vector3 = _now.grip
	grip.y += float(_now.up)
	grip += Vector3(0, 0.045, 0.17) * _stride
	if move == &"":
		grip += Vector3(-0.20, 0.10, -0.35) * _recoil_k * sin(PI * minf(1.0, (1.0 - _recoil_k) * 1.6)) * _recoil_amp * (0.0 if reduced_motion else 1.0)
	var aim := (_now.aim as Vector3).normalized()
	var arm_max := UPPER_ARM + FOREARM + PALM * SIZE * 0.6
	var from := shoulder_frame * _shoulders[RIGHT] * SIZE
	grip = from + (grip - from).limit_length(arm_max)
	# The edge leads the way the tip is going.
	var tip := grip + aim * BLADE_TO
	if delta > 0.0:
		var travel := (tip - _tip_was).slide(aim)
		if travel.length() > delta * 3.0:
			_edge = _swing(_edge, travel.normalized(), _smooth(22.0, delta)) if _edge.dot(travel.normalized()) > -0.99 else travel.normalized()
	_tip_was = tip
	var edge := _edge.slide(aim)
	edge = edge.normalized() if edge.length() > 0.05 else aim.cross(Vector3.RIGHT).normalized()
	_weapon.transform = Transform3D(Basis(edge, aim.cross(edge), aim).orthonormalized().scaled(Vector3.ONE / SIZE), grip / SIZE)
	_hands[RIGHT].transform = _closed_hand(RIGHT, grip, aim, from)
	_curl(RIGHT, 0.95)
	_reach_arm(RIGHT, from)
	var other := shoulder_frame * _shoulders[LEFT] * SIZE
	var off: Vector3 = _now.off
	off.y += float(_now.up)
	off += Vector3(0, -0.065, -0.36) * _stride
	# The free arm is flung by a blow; the sword arm only if it was not busy.
	var jolt := _recoil_k * sin(PI * minf(1.0, (1.0 - _recoil_k) * 1.6)) * _recoil_amp * (0.0 if reduced_motion else 1.0)
	off += Vector3(0.25, 0.30, -0.45) * jolt
	var two := float(_now.two)
	off = off.lerp(grip - aim * HILT * 0.8, two)
	# Reach round the furnace, even when the sword is drawn in close.
	off += Vector3(0, 0.32, 1.25) * sin(PI * two)
	off = other + (off - other).limit_length(arm_max)
	# Rotate the wrist into the hilt over the reach, then close the fingers.
	# Switching the whole hand halfway used to snap the gauntlet by 67°.
	var wrist := smoothstep(0.08, 0.92, two)
	var hand := _open_hand(off, other)
	if wrist > 0.0:
		hand = hand.interpolate_with(_closed_hand(LEFT, off, aim, other), wrist)
	_hands[LEFT].transform = hand
	var curl := 0.42 if move == &"claw" else 0.22
	if move == &"snatch":
		curl = 0.08 + 0.9 * smoothstep(0.89, 1.06, _clock()) * (1.0 - smoothstep(1.35, 1.80, _clock()))
	_curl(LEFT, lerpf(curl, 0.95, smoothstep(0.54, 0.98, two)))
	_reach_arm(LEFT, other)
	if is_inside_tree():
		_segment = [to_global((grip + aim * BLADE_FROM) / SIZE), to_global((grip + aim * BLADE_TO) / SIZE)]
	var hot := move != &"" and move != &"kick" and not bool(MOVES[move].get("glove", false)) and _clock() >= float(MOVES[move].tell) - 0.02 and _clock() < float(MOVES[move].hit)
	_weapon_mat.emission_energy_multiplier = lerpf(_weapon_mat.emission_energy_multiplier,
		(2.1 if hot else 0.35) + 4.2 * _glint + (0.5 if _phase_two else 0.0) + _flash * 0.4, 1.0 if delta <= 0.0 else _smooth(16.0, delta))
	_omen = maxf(omen, _omen - delta * 2.5)
	_weapon_mat.emission = Color(1.0, 0.66, 0.24).lerp(Color(0.42, 0.05, 1.0), _omen)
	_weapon_mat.emission_energy_multiplier = lerpf(_weapon_mat.emission_energy_multiplier, 1.5, _omen)
	_step_trail(delta, hot)


## A closed fist around a hilt that runs along `aim`.
func _closed_hand(side: int, grip: Vector3, aim: Vector3, shoulder: Vector3) -> Transform3D:
	var fingers := (grip - shoulder).slide(aim)
	fingers = fingers.normalized() if fingers.length() > 0.05 else aim.cross(Vector3.RIGHT).normalized()
	var x := aim if side == RIGHT else -aim
	var turn := Basis(x, fingers, x.cross(fingers)).orthonormalized()
	return Transform3D(turn.scaled(Vector3.ONE * 0.92), grip / SIZE - turn * Vector3(0, PALM, 0.36) * 0.92)


func _open_hand(at: Vector3, shoulder: Vector3) -> Transform3D:
	var along := (at - shoulder).normalized()
	var clawing := move in [&"claw", &"snatch"]
	var palm := (Vector3(-1, -0.1, 0.5) if clawing else Vector3(-0.35, -0.75, 0.2)).slide(along)
	palm = palm.normalized() if palm.length() > 0.05 else Vector3.BACK.slide(along).normalized()
	var turn := Basis(along.cross(palm), along, palm).orthonormalized()
	return Transform3D(turn.scaled(Vector3.ONE * 0.98), at / SIZE - turn * Vector3(0, PALM * 0.5, 0))


func _curl(side: int, amount: float) -> void:
	_hand_curl[side] = amount
	for joint: Dictionary in _finger_joints[side]:
		(joint.node as Node3D).basis = (joint.rest as Basis) * Basis(Vector3.RIGHT, amount * float(joint.k))


## Shoulder, elbow, wrist: two bones that always meet.
func _reach_arm(side: int, shoulder: Vector3) -> void:
	_hand_pos[side] = _hands[side].position
	var s := -1.0 if side == RIGHT else 1.0
	var wrist := (_hands[side].position - _hands[side].basis.y.normalized() * 0.85) * SIZE
	var pole := Vector3(s * 0.55, -1.0, -0.45)
	var elbow := _bend(shoulder, wrist, UPPER_ARM, FOREARM, pole)
	_span(_sleeves[side], shoulder, elbow, 0.62)
	_span(_forearms[side], elbow, wrist, 0.46)
	_elbows[side].transform = _joint(shoulder, elbow, wrist, _hinge(shoulder, wrist, pole))
	_cuffs[side].transform = Transform3D(_frame(wrist - elbow).scaled(Vector3.ONE * 0.62), wrist / SIZE)


func _bend(a: Vector3, c: Vector3, upper: float, lower: float, pole: Vector3) -> Vector3:
	var line := c - a
	var d := clampf(line.length(), 0.05, upper + lower - 0.001)
	var dir := line.normalized()
	var along := (upper * upper - lower * lower + d * d) / (2.0 * d)
	var out := pole.slide(dir).normalized()
	return a + dir * along + out * sqrt(maxf(0.0, upper * upper - along * along))


func _frame(along: Vector3) -> Basis:
	var up := along.normalized()
	var ref := Vector3.FORWARD if absf(up.z) < 0.92 else Vector3.RIGHT
	var x := ref.cross(up).normalized()
	return Basis(x, up, x.cross(up))


## The pin a limb bends on. It never flips, however far the limb folds.
func _hinge(a: Vector3, c: Vector3, pole: Vector3) -> Vector3:
	return (c - a).cross(pole).normalized()


## A joint sits square between its two bones, with its front to the outside.
func _joint(a: Vector3, mid: Vector3, c: Vector3, hinge: Vector3) -> Transform3D:
	var up := ((mid - a).normalized() + (c - mid).normalized()).normalized()
	return Transform3D(Basis(hinge, up, hinge.cross(up)), mid / SIZE)


## Stretch a limb mesh (one unit long) between two points. A limb with a front
## and a back is held square to its `hinge`.
func _span(limb: Node3D, a: Vector3, b: Vector3, width: float, hinge := Vector3.ZERO) -> void:
	var f := _frame(b - a)
	if hinge != Vector3.ZERO:
		f = Basis(hinge, f.y, hinge.cross(f.y))
	var long := a.distance_to(b) / SIZE
	limb.transform = Transform3D(Basis(f.x * width, f.y * long, f.z * width), (a + b) * 0.5 / SIZE)


# --- legs -------------------------------------------------------------------

func _step_legs(delta: float) -> void:
	if not is_inside_tree():
		return
	# He spins off the floor: no boot can turn that fast and stay planted.
	var spinning := move in [&"spin", &"reap"]
	var whirl := spinning and _clock() > float(MOVES[move].tell) + 0.19 and _clock() < float(MOVES[move].hit) + 0.04
	var aloft := float(_now.up) > 0.12 or whirl
	var fast := glide_velocity.length() > 4.0 or move != &""
	_double_support = 0.0 if fast or pivoting else maxf(0.0, _double_support - delta)
	var moving: int = 0
	# The front boot lifts as he winds up, and stamps down before the blade
	# comes: the blow is thrown from the floor, and that stamp is the cue.
	var stamp := move in STAMPS and not aloft
	var till := (_clock() - float(MOVES[move].tell)) if stamp else 0.0
	if stamp and not _stamped and till > -0.03 and move_time > delay:
		_stamped = true
		var front := _legs[LEFT]
		front.from = front.at
		front.yaw_from = front.yaw
		front.k = 0.0
	for leg in _legs:
		moving += int(float(leg.k) < 1.0)
	for i in 2:
		var leg := _legs[i]
		var home := STANCE[i] as Vector3
		if _pose == &"stagger" and move == &"":
			home = Vector3(home.x, 0, 0.55 if i == 1 else -0.75)
		# Step past the resting spot, so the stride leads the body.
		var lead := Vector3(glide_velocity.x, 0, glide_velocity.z) * (0.10 if fast else 0.20)
		if _stamped and i == LEFT and stamp:
			lead = Vector3(0, 0, 0.75)
		var spot := to_global((home + lead.limit_length(0.8)) / SIZE)
		spot.y = 0.0
		if delta <= 0.0:
			leg.at = spot
			leg.yaw = global_rotation.y + _toe(i)
			leg.k = 1.0
		elif aloft:
			var hang := to_global((home * 0.8 + Vector3(0, float(_now.up) + (0.14 if whirl else 0.25) + 0.35 * i, -0.45 + 0.7 * i)) / SIZE)
			leg.at = (leg.at as Vector3).lerp(hang, _smooth(16.0, delta))
			leg.k = 1.0
			leg.yaw = global_rotation.y
			leg.air = true
		elif bool(leg.air) and i == RIGHT and spinning and _landing < 0.07:
			# One boot catches him, then the other.
			_landing += delta
		elif bool(leg.air):
			leg.at = Vector3(spot.x, 0, spot.z)
			leg.air = false
			_landing = 0.0
			if on_step.is_valid() and spinning:
				on_step.call(leg.at, 1.0)
		elif float(leg.k) < 1.0:
			leg.k = minf(1.0, float(leg.k) + delta / (0.12 if fast else (0.22 if pivoting else 0.26)))
			var k := smoothstep(0.0, 1.0, float(leg.k))
			leg.yaw = lerp_angle(leg.yaw_from, global_rotation.y + _toe(i), k)
			leg.at = (leg.from as Vector3).lerp(spot, k) + Vector3(0, sin(PI * k) * ((0.42 if _stamped and i == LEFT else 0.22) if fast else 0.34), 0)
			if float(leg.k) >= 1.0:
				# Walking has a short weight transfer with both feet down.
				if not fast and not pivoting:
					_double_support = 0.045
				if on_step.is_valid():
					on_step.call(leg.at, 1.0 if fast else 0.6)
		else:
			var off := Vector2(spot.x - leg.at.x, spot.z - leg.at.z).length()
			var twist := absf(angle_difference(leg.yaw, global_rotation.y + _toe(i)))
			var threshold := 0.22 if fast or pivoting or _recoil_k > 0.2 else 0.55
			var supported := moving == 0 and _double_support <= 0.0
			if (off > threshold or twist > 0.15) and (supported or off > 1.5):
				leg.from = leg.at
				leg.yaw_from = leg.yaw
				leg.k = 0.0
				moving += 1
		_place_leg(i, leg)


## A swordsman stands with his feet turned out.
func _toe(i: int) -> float:
	return -0.16 if i == RIGHT else 0.16


func _place_leg(i: int, leg: Dictionary) -> void:
	var s := -1.0 if i == RIGHT else 1.0
	var hip := (_body.transform * Vector3(s * HIP.x / SIZE, 4.95, 0)) * SIZE
	var foot := to_local(leg.at) * SIZE + Vector3(0, 0.16, 0)
	# Solve this through the normal knee and boot pivots. Loading the hip
	# before extension gives Nick a tell even with the sword out of shot.
	var kick := 0.0
	if i == LEFT and move == &"kick":
		var t := _clock()
		var knee_up := smoothstep(0.06, 0.34, t) * (1.0 - smoothstep(0.76, 1.03, t))
		kick = smoothstep(0.43, 0.62, t) * (1.0 - smoothstep(0.69, 0.92, t))
		foot = foot.lerp(Vector3(0.38, 0.91, 0.74), knee_up).lerp(Vector3(0.04, 1.18, 2.5), kick)
	foot = hip + (foot - hip).limit_length(THIGH + SHIN - 0.02)
	# The back heel comes up as his weight goes over the front foot.
	var heel := 0.0
	if i == RIGHT and move in STAMPS and _stamped:
		var spec: Dictionary = MOVES[move]
		heel = smoothstep(float(spec.tell) + 0.02, float(spec.tell) + 0.16, _clock()) * (1.0 - smoothstep(float(spec.hit) + 0.1, float(spec.hit) + 0.45, _clock()))
		foot += Vector3(0, 0.26, 0.12) * heel
	# Rock off the toe, clear the ground, then lead with the heel. On a
	# sidestep or a turn the boot stays level. Use the sculpted sole limits.
	var pitch := 0.55 * heel - 0.55 * kick
	if move == &"" and float(leg.k) < 1.0:
		var advance := clampf(glide_velocity.z / 2.3, -1.0, 1.0)
		pitch = sin(TAU * float(leg.k)) * advance * 0.23
		foot.y = maxf(foot.y, 0.16 + maxf(0.55 * sin(pitch), -0.21 * sin(pitch)))
	var pole := Vector3(s * 0.28, 0.1, 1.0)
	var knee := _bend(hip, foot, THIGH, SHIN, pole)
	var hinge := _hinge(hip, foot, pole)
	_span(leg.thigh, hip, knee, 1.0, hinge)
	_span(leg.shin, knee, foot, 1.0, hinge)
	(leg.knee as Node3D).transform = _joint(hip, knee, foot, hinge)
	(leg.boot as Node3D).position = foot / SIZE
	(leg.boot as Node3D).rotation = Vector3(pitch, angle_difference(global_rotation.y, leg.yaw), 0)
	leg.hip_at = to_global(hip / SIZE)
	leg.knee_at = to_global(knee / SIZE)
	leg.foot_at = to_global(foot / SIZE)


# --- build ------------------------------------------------------------------

func _build_body() -> void:
	super()
	_build_weapon()
	_build_legs()
	# Cut the ball-gown to a tail coat, so his legs show.
	_coat = _part(_body, "Coat")
	if _coat != null:
		_coat.scale = Vector3(0.64, 0.74, 0.64)
		_coat.rotation.x = 0.11
		_coat.position = Vector3(0, 5.76, -0.12) - _coat.basis * Vector3(0, 5.76, 0)


func _build_sleeve(side: int) -> void:
	super(side)
	var forearm := _sleeves[side].duplicate() as MeshInstance3D
	forearm.name = "Forearm%d" % side
	add_child(forearm)
	_forearms.append(forearm)
	var elbow := Node3D.new()
	elbow.name = "Elbow%d" % side
	add_child(elbow)
	_dress(elbow, "Elbow")
	_elbows.append(elbow)


## Hang one part of the sculpted limbs on a pivot. Braid and buckle belong on
## the outside, so those parts have a left twin.
func _dress(pivot: Node3D, part: String) -> void:
	var art := _part(_limb_art, part).duplicate() as MeshInstance3D
	pivot.add_child(art)
	_skin(art)
	# The bones run on into the joint, and their shadow is all it needs.
	if part in ["Knee", "Elbow"]:
		art.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_legs() -> void:
	for i in 2:
		var leg := {"k": 1.0, "yaw": 0.0, "yaw_from": 0.0, "at": Vector3.ZERO, "from": Vector3.ZERO, "air": false,
			"hip_at": Vector3.ZERO, "knee_at": Vector3.ZERO, "foot_at": Vector3.ZERO}
		for part: String in ["thigh", "shin", "knee", "boot"]:
			var pivot := Node3D.new()
			pivot.name = part.capitalize() + str(i)
			add_child(pivot)
			_dress(pivot, part.capitalize() + ("_L" if i == LEFT and part in ["thigh", "boot"] else ""))
			leg[part] = pivot
		_legs.append(leg)


## The minute hand: a long gilt leaf with an open eye above the guard and the
## arrowhead of a clock at the end. Width runs along X, the point along +Z to
## BLADE_TO. Its bright surface is `_weapon_mat`, which glows with the blow.
func _build_weapon() -> void:
	_weapon = Node3D.new()
	_weapon.name = "MinuteHand"
	add_child(_weapon)
	_weapon_mat = Meshes.paper(Color(1.0, 0.80, 0.40), 0.26, 0.75)
	_weapon_mat.emission_enabled = true
	_weapon_mat.emission = Color(1.0, 0.66, 0.24)
	_weapon_mat.emission_energy_multiplier = 0.35
	_glb_mats["PR_Blade"] = _weapon_mat
	_adopt(SWORD_SCENE, _weapon, "MinuteHandArt")
	var ribbon := MeshInstance3D.new()
	ribbon.name = "SwordTrail"
	ribbon.mesh = _ribbon
	ribbon.top_level = true
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := Meshes.additive(Color.WHITE)
	glow.vertex_color_use_as_albedo = true
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	ribbon.material_override = glow
	add_child(ribbon)


func _step_trail(delta: float, hot: bool) -> void:
	for edge in _trail:
		edge[2] += delta
	while not _trail.is_empty() and float(_trail[0][2]) > 0.17:
		_trail.pop_front()
	if move != &"" and bool(MOVES[move].get("glove", false)) and delta > 0.0 and _clock() >= float(MOVES[move].tell) and _clock() < float(MOVES[move].hit):
		_trail.append([glove_position(), glove_position() + glove_reach() * 1.5, 0.0])
	elif move == &"kick" and delta > 0.0 and _clock() >= Forms.KICK.tell and _clock() < Forms.KICK.hit:
		var boot := boot_segment()
		_trail.append([boot[0], boot[1], 0.0])
	elif hot and delta > 0.0:
		var base: Vector3 = (_segment[0] as Vector3).lerp(_segment[1], 0.45)
		_trail.append([base, _segment[1], 0.0])
	_ribbon.clear_surfaces()
	if _trail.size() < 2 or reduced_motion or _shattered:
		return
	_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for edge in _trail:
		var fade := 1.0 - float(edge[2]) / 0.17
		var tint := Color(0.80, 0.52, 1.0) if _phase_two else Color(1.0, 0.70, 0.28)
		_ribbon.surface_set_color(Color(tint, 0.0))
		_ribbon.surface_add_vertex(edge[0])
		_ribbon.surface_set_color(Color(tint, 0.5 * fade * fade))
		_ribbon.surface_add_vertex(edge[1])
	_ribbon.surface_end()


func _step_flock(_delta: float) -> void:
	pass


func shatter() -> void:
	stop_move()
	_trail.clear()
	_ribbon.clear_surfaces()
	super()


func begin_transition() -> void:
	stop_move()
	super()
