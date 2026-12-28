extends Node3D
## NICK THE CLEANER: the third-person avatar of the Proprietor fight.
##
## Mounts the Blender-sculpted cleaner_avatar.glb (scripts/blender/cleaner_avatar.py)
## and animates every pivot procedurally in step(): idle breathing, a run cycle,
## eight-way lock-on strafing, the eight-way Souls dodge roll, the athletic
## jump (tucked knees, coat flaring, Curtain Call held steady), the three-beat
## light blast, the braced Rift Tear charge, the four-beat mechanical reload,
## the Overpressure Riposte surge, the Sun Tonic, hit-stagger, the death
## collapse and the victory salute. Curtain Call rides WeaponMount in the right palm; the
## ribbed hose is drawn live from the tank outlet to the right wrist.
##
## The rig faces -Z and stands on its origin. The arena controller turns the
## parent toward Nick's facing and feeds the drive fields below every frame.
## Everything advances in step(delta), so tests stay deterministic.

const Meshes = preload("res://game/factory/boss/boss_meshes.gd")
const AVATAR_PATH := "res://game/factory/boss/assets/cleaner_avatar.glb"

## Curtain Call sockets in its own space (curtain_call.glb Grip and PaperOrigin).
const CURTAIN_GRIP := Vector3(0.075, 0.655, 0.128)
const CURTAIN_BELL := Vector3(0.001, 0.389, -0.791)
const CURTAIN_SCALE := 0.6

const IDLE := &""
const LIGHT := &"light"
const HEAVY := &"heavy"
const ROLL := &"roll"
const DRINK := &"drink"
const HIT := &"hit"
const DEATH := &"death"
const VICTORY := &"victory"
const RELOAD := &"reload"
const BACKSTEP := &"backstep"
const KNOCKDOWN := &"knockdown"
## Actions that hold their last pose until another action replaces them.
const HELD := [&"death", &"victory"]

## Pivot -> [parent, joint position]. Mirrors the Blender JOINTS so a missing or
## unimported GLB still yields a fully articulated (primitive) cleaner.
const JOINTS := {
	&"Pelvis": [&"", Vector3(0.0, 0.95, 0.0)],
	&"Torso": [&"Pelvis", Vector3(0.0, 1.04, 0.0)],
	&"Head": [&"Torso", Vector3(0.0, 1.535, -0.005)],
	&"ArmL": [&"Torso", Vector3(-0.205, 1.43, 0.0)],
	&"ForearmL": [&"ArmL", Vector3(-0.235, 1.15, 0.01)],
	&"ArmR": [&"Torso", Vector3(0.205, 1.43, 0.0)],
	&"ForearmR": [&"ArmR", Vector3(0.235, 1.15, 0.01)],
	&"WeaponMount": [&"ForearmR", Vector3(0.247, 0.835, 0.0)],
	&"HoseInlet": [&"ForearmR", Vector3(0.252, 0.94, 0.04)],
	&"BackpackTank": [&"Torso", Vector3(0.0, 1.27, 0.14)],
	&"HoseOutlet": [&"BackpackTank", Vector3(0.176, 0.995, 0.238)],
	&"TankGauge": [&"BackpackTank", Vector3(0.162, 1.25, 0.3)],
	&"TankNeedle": [&"BackpackTank", Vector3(-0.152, 1.32, 0.3)],
	&"CoatTails": [&"Pelvis", Vector3(0.0, 1.0, 0.115)],
	&"CoatTailL": [&"CoatTails", Vector3(-0.07, 1.0, 0.118)],
	&"CoatTailR": [&"CoatTails", Vector3(0.07, 1.0, 0.118)],
	&"Keyring": [&"Pelvis", Vector3(0.178, 0.962, 0.03)],
	&"LegL": [&"Pelvis", Vector3(-0.095, 0.92, 0.0)],
	&"ShinL": [&"LegL", Vector3(-0.1, 0.5, 0.005)],
	&"FootL": [&"ShinL", Vector3(-0.1, 0.09, 0.012)],
	&"LegR": [&"Pelvis", Vector3(0.095, 0.92, 0.0)],
	&"ShinR": [&"LegR", Vector3(0.1, 0.5, 0.005)],
	&"FootR": [&"ShinR", Vector3(0.1, 0.09, 0.012)],
}
const POSED := [&"Pelvis", &"Torso", &"Head", &"ArmL", &"ArmR", &"ForearmL", &"ForearmR", &"LegL", &"LegR",
	&"ShinL", &"ShinR", &"FootL", &"FootR", &"CoatTails", &"CoatTailL", &"CoatTailR", &"Keyring", &"BackpackTank"]
const THIGH := 0.42
const SHIN := 0.41
const RUN_REFERENCE := 6.6
const HOSE_SEGMENTS := 12
const TEAL := Color(0.12, 0.43, 0.47)
## Reload beats on the 1.15 s manual reload clock: latch, eject, slam, rack.
## The 0.80 s empty reload runs the same beats proportionally faster.
const RELOAD_BEATS := [0.05, 0.28, 0.62, 0.88]
const RELOAD_REFERENCE := 1.15
## Take-off speed of the arena jump, for normalising air_velocity.
const JUMP_REFERENCE := 9.4
const GOLD := Color(0.9, 0.69, 0.29)

var low_graphics := false
var reduced_motion := false

# --- drive (written by the arena every frame) ---------------------------------
## Movement in Nick's own frame: x = right, y = forward. Length ~ speed / run speed.
var move_local := Vector2.ZERO
var speed := 0.0
var sprinting := false
## Signed turn weight, positive for a left turn.
var bank := 0.0
## Jump height above the cobbles.
var airborne := 0.0
## Vertical speed while airborne (m/s, positive rising).
var air_velocity := 0.0
## Radians; positive aims the bell above the horizon.
var aim_pitch := 0.0
var aim_target := Vector3.ZERO
## Where the riposte has to go in, in the world.
var stab_target := Vector3.ZERO
## Hold the weapon up during ADS, lock-on and the hip-fire follow-through.
var aiming := false
## 0..1 tickets left in the magazine, shown on the tank needle and glow.
var tank_level := 1.0
## The swing in progress (boss_melee.gd), with wind-up, cut and settle 0..1.
var swing: StringName = &""
var swing_progress := Vector3.ZERO
var swing_charge := 0.0
## How far a slash that became the heavy has been lifted into it.
var swing_raise := 1.0
## 1 as the bell throws him back, 0 when his boots have stopped sliding.
var shoved := 0.0
## The folded-paper blade is out unless Nick is shooting or drinking.
var blade_out := false
## The gun is the drawn weapon: carried ready, clear of his body.
var gun_out := false
var _gun_size := 0.0
## 1 the moment the weapon starts to fold over, 0 when it has.
var fold := 0.0

var _built := false
var _shadows_ready := false
var _from_glb := false
var _body: Node3D
var _avatar: Node3D
var _nodes := {}
var _rest := {}
var _cur := {}
var _pelvis_rest := Vector3.ZERO
var _pelvis_off := Vector3.ZERO
var _explicit_drop := 0.0
var _auto_ground := true
var _body_angle := 0.0
var _body_axis := Vector3.RIGHT
var _body_pivot := Vector3(0, 0.45, 0)
var _body_shift := Vector3.ZERO
## Yaw of the whole body into a directional roll (radians about +Y).
var _body_yaw := 0.0
var _roll_yaw := 0.0
var _roll_back := false
var _roll_landed := false
var _roll_entry := {}
var _was_air := false
var _land := 0.0

var _action: StringName = IDLE
var _action_time := 0.0
var _action_length := 1.0
var _action_dir := Vector2.ZERO
var _variant := 0
var _release := 0.62
var _time := 0.0
var _phase := 0.0
var _w_move := 0.0
var _stride_lift := 0.0
var _w_aim := 0.0
var _kick := 0.0
var _gauge_speed := 1.0
var _needle := 0.0

var _holder: Node3D
var _hose_root: Node3D
var _hose_segments: Array[MeshInstance3D] = []
var _hose_ribs: Array[MeshInstance3D] = []
var _flask: Node3D
var _blade: Node3D
var _collar: MeshInstance3D
var _fan: Node3D
var _leaves: Array[MeshInstance3D] = []
var _blade_mat: ShaderMaterial
var _blade_size := 0.0
var _trail_mesh := ImmediateMesh.new()
## Recent blade edges in world space: [root, tip, age].
var _trail: Array[Array] = []
var _splash: CPUParticles3D
var _splash_burst: CPUParticles3D
var _tank_mat: StandardMaterial3D
var _tank_light: OmniLight3D

func _ready() -> void:
	if not _built:
		build()

## Build once (from _ready). Set low_graphics / reduced_motion before add_child.
func build() -> void:
	if _built:
		return
	_built = true
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	var scene: PackedScene = null
	if ResourceLoader.exists(AVATAR_PATH):
		scene = load(AVATAR_PATH) as PackedScene
	if scene != null:
		_avatar = scene.instantiate() as Node3D
	if _avatar != null:
		_avatar.name = "CleanerAvatar"
		_body.add_child(_avatar)
		_from_glb = true
		for joint: StringName in JOINTS:
			var node := _avatar.find_child(String(joint), true, false) as Node3D
			if node != null:
				_nodes[joint] = node
	if not _from_glb or _nodes.size() < JOINTS.size():
		_build_fallback()
	for joint: StringName in _nodes:
		_rest[joint] = (_nodes[joint] as Node3D).transform
	for joint: StringName in POSED:
		_cur[joint] = Vector3.ZERO
	_pelvis_rest = (_rest[&"Pelvis"] as Transform3D).origin
	_restyle()
	_build_hose()
	_build_flask()
	_build_blade()
	_build_splash()
	_build_tank_light()
	_apply_pose(_base_pose(), 0.0)

func part(joint: StringName) -> Node3D:
	return _nodes.get(joint) as Node3D

func weapon_mount() -> Node3D:
	return _nodes[&"WeaponMount"] as Node3D

## Seat a weapon so its Grip socket sits in the right palm and its -Z leaves
## along the forearm (forward whenever the arm aims).
func mount_weapon(weapon: Node3D) -> void:
	if _holder == null:
		_holder = Node3D.new()
		_holder.name = "CurtainCallHolder"
		weapon_mount().add_child(_holder)
	_holder.transform = Transform3D(Basis.from_scale(Vector3.ONE * CURTAIN_SCALE), -CURTAIN_GRIP * CURTAIN_SCALE)
	if weapon.get_parent() != null:
		weapon.get_parent().remove_child(weapon)
	_holder.add_child(weapon)

## World position of the Curtain Call bell when a weapon is mounted.
func bell_position() -> Vector3:
	return weapon_mount().global_transform * ((CURTAIN_BELL - CURTAIN_GRIP) * CURTAIN_SCALE)

func head_position() -> Vector3:
	return (_nodes[&"Head"] as Node3D).global_transform * Vector3(0, 0.14, -0.01)

func action() -> StringName:
	return _action

## Start an action pose. `dir` is a direction in Nick's frame (x right, y
## forward) for rolls and knockback; `variant` picks the light-combo beat;
## `release` is the Rift Tear release time, or a roll's travel time.
func play(kind: StringName, length: float, dir := Vector2.ZERO, variant := 0, release := 0.62) -> void:
	_action = kind
	_action_time = 0.0
	_action_length = maxf(length, 0.01)
	_action_dir = dir
	_variant = variant
	_release = release
	if kind == ROLL:
		# Front and side rolls turn the body into the roll; back rolls tumble
		# backwards facing the boss, so Nick never spins around to flee.
		var d := dir.normalized() if dir.length() > 0.05 else Vector2(0, 1)
		_roll_back = d.y < -0.2
		_roll_yaw = atan2(d.x, -d.y) if _roll_back else atan2(-d.x, d.y)
		_roll_landed = false
		_roll_entry = _cur.duplicate()
		_burst_splash()
	if kind == IDLE:
		_body_angle = 0.0
		_body_yaw = 0.0

## Wet-cobble spray at Nick's boots (jump take-off and landing, roll launch).
func burst_dust() -> void:
	_burst_splash()

## Recoil impulse at a shot (light ~1, heavy ~2.4, riposte ~3).
func kick(amount: float) -> void:
	_kick = maxf(_kick, amount)
	_gauge_speed += amount * 6.0

func reset_pose() -> void:
	_action = IDLE
	_action_time = 0.0
	swing = &""
	_trail.clear()
	_kick = 0.0
	_body_angle = 0.0
	_body_yaw = 0.0
	_body_shift = Vector3.ZERO
	_w_move = 0.0
	_w_aim = 0.0
	bank = 0.0
	aiming = false
	sprinting = false
	_phase = 0.0
	weapon_mount().transform = _rest[&"WeaponMount"]
	_land = 0.0
	_was_air = false
	move_local = Vector2.ZERO
	speed = 0.0
	airborne = 0.0
	air_velocity = 0.0
	for joint: StringName in POSED:
		_cur[joint] = Vector3.ZERO
	_apply_pose(_base_pose(), 0.0)

# --- per frame --------------------------------------------------------------------

func step(delta: float) -> void:
	if not _built:
		return
	if not _shadows_ready and not low_graphics:
		_shadows_ready = true
		# The host has chosen which of the large parts cast.
		Meshes.shadows(_body)
	_time += delta
	if _action != IDLE:
		_action_time += delta
		if _action_time >= _action_length and not HELD.has(_action):
			_action = IDLE
			_action_time = 0.0
	_kick *= exp(-11.0 * delta)
	if _action == ROLL and not _roll_landed and _action_time >= _release:
		_roll_landed = true
		_burst_splash()
	if airborne > 0.05:
		_was_air = true
	elif _was_air and airborne <= 0.001:
		_was_air = false
		_land = 1.0
		_burst_splash()
	_land = maxf(0.0, _land - delta * 5.0)
	var attacking := _action == LIGHT or _action == HEAVY
	var raise := aiming or attacking
	_w_aim = move_toward(_w_aim, 1.0 if raise else 0.0, delta * (14.0 if raise else 6.0))
	var target_move := clampf(speed / RUN_REFERENCE, 0.0, 1.5)
	if _action in [ROLL, DEATH, BACKSTEP, KNOCKDOWN] or swing != &"":
		target_move = 0.0
	elif airborne > 0.05:
		target_move *= 0.15
	_w_move = lerpf(_w_move, target_move, 1.0 - exp(-10.0 * delta))
	# Two contacts in one cycle, at the distances used by BossScene._step_sound.
	var stride := 5.0 if sprinting else 3.8
	if airborne <= 0.02 and _action != ROLL:
		_phase = fmod(_phase + delta * TAU * speed / stride, TAU * 64.0)
	var pose := _base_pose()
	_add_locomotion(pose)
	_add_aim(pose)
	_add_action(pose)
	if swing != &"":
		_pose_swing(pose)
	elif shoved > 0.0:
		_pose_shoved(pose)
	elif fold > 0.0 and _action in [IDLE, LIGHT] and airborne <= 0.02:
		_pose_fold(pose)
	_add_air(pose)
	_apply_pose(pose, delta)
	_align_mount()
	if swing == &"riposte" and is_inside_tree():
		_drive_home()
	_lay_blade()
	_step_props(delta)
	_step_hose()
	_step_blade(delta)
	_step_splash()

func _base_pose() -> Dictionary:
	var p := {}
	for joint: StringName in POSED:
		p[joint] = Vector3.ZERO
	var breath := 0.0 if reduced_motion else sin(_time * 1.9)
	p[&"Torso"] = Vector3(-0.03 + breath * 0.014, 0.0, 0.0)
	p[&"Head"] = Vector3(0.03 - breath * 0.012, 0.0, 0.0)
	p[&"ArmL"] = Vector3(0.12, 0.0, -0.15 - breath * 0.012)
	p[&"ForearmL"] = Vector3(0.4, 0.0, 0.0)
	# Low ready: elbow bent so the bell points forward and down.
	p[&"ArmR"] = Vector3(0.3, 0.1, 0.14)
	p[&"ForearmR"] = Vector3(1.0, 0.0, 0.0)
	p[&"LegL"] = Vector3(0.05, 0.06, -0.06)
	p[&"LegR"] = Vector3(-0.05, -0.06, 0.06)
	p[&"ShinL"] = Vector3(-0.12, 0.0, 0.0)
	p[&"ShinR"] = Vector3(-0.1, 0.0, 0.0)
	p[&"FootL"] = Vector3(0.07, 0.0, 0.0)
	p[&"FootR"] = Vector3(0.1, 0.0, 0.0)
	p[&"CoatTails"] = Vector3(-0.04, 0.0, 0.0)
	p[&"CoatTailL"] = Vector3(0.0, 0.0, sin(_time * 1.3) * 0.02)
	p[&"CoatTailR"] = Vector3(0.0, 0.0, sin(_time * 1.3 + 1.1) * 0.02)
	p[&"Keyring"] = Vector3(sin(_time * 1.7) * 0.05, 0.0, sin(_time * 1.1) * 0.04)
	_pelvis_off = Vector3(0.0, breath * 0.004, 0.0)
	_stride_lift = 0.0
	_explicit_drop = 0.0
	_auto_ground = true
	_body_angle = 0.0
	_body_yaw = 0.0
	_body_shift = Vector3.ZERO
	_mix(p, &"ArmR", Vector3(0.62, -0.62, 0.34), _gun_size)
	_mix(p, &"ForearmR", Vector3(1.05, 0, 0), _gun_size)
	p[&"Torso"] += Vector3(-0.03, -0.14, 0.0) * _gun_size
	# Low guard: the blade held out to the side, clear of his silhouette.
	_mix(p, &"ArmR", Vector3(0.42, -0.85, 0.3), _blade_size)
	_mix(p, &"ForearmR", Vector3(0.72, 0, 0), _blade_size)
	p[&"Torso"] += Vector3(-0.05, -0.12, 0.0) * _blade_size
	return p

func _add_locomotion(p: Dictionary) -> void:
	var a := _w_move * (0.7 if reduced_motion else 1.0)
	if a < 0.01:
		return
	var dir := move_local
	if dir.length() < 0.05:
		dir = Vector2(0, 1)
	dir = dir.normalized()
	# A foot meets the ground just past its forward extreme. Its partner
	# leaves toe first, folds under the hip, then opens to catch the load.
	var s := sin(_phase + PI * 0.75)
	var c := cos(_phase + PI * 0.75)
	_stride_leg(p, &"LegL", &"ShinL", &"FootL", -1.0, dir, s, c, a)
	_stride_leg(p, &"LegR", &"ShinR", &"FootR", 1.0, dir, -s, -c, a)
	_stride_lift = smoothstep(0.62, 1.0, absf(s)) * (0.065 if sprinting else 0.032) * a
	var forward := dir.y
	var lean := (-0.3 if sprinting else -0.13) * a * maxf(forward, 0.0) + 0.06 * a * minf(forward, 0.0)
	var tilt := 0.0 if reduced_motion else bank * (0.27 if sprinting else 0.19)
	p[&"Torso"] += Vector3(lean, -0.11 * a * s * forward, tilt - 0.07 * dir.x * a)
	p[&"Head"] += Vector3(0.0, 0.0, -tilt * 0.6)
	_pelvis_off.x += 0.031 * a * c - 0.13 * tilt
	p[&"Pelvis"] += Vector3(0.0, 0.1 * a * s * forward, 0.04 * dir.x * a)
	p[&"Head"] += Vector3(-lean * 0.6, 0.09 * a * s * forward, 0.05 * dir.x * a)
	var swing_arm := (s - 0.12 * c) * a * forward
	p[&"ArmL"] += Vector3(-0.65 * swing_arm, 0.0, -0.06 * a)
	p[&"ForearmL"] += Vector3(0.52 * a - 0.17 * swing_arm, 0.0, 0.0)
	p[&"ArmR"] += Vector3(0.18 * swing_arm, 0.0, 0.0)
	if sprinting:
		var carry := minf(a, 1.0) * (1.0 - _w_aim)
		_mix(p, &"ArmR", Vector3(0.26 + s * 0.12, -0.18, 0.25), carry)
		_mix(p, &"ForearmR", Vector3(0.94 + c * 0.08, 0.0, 0.0), carry)
	p[&"CoatTails"] += Vector3(-0.32 * a - 0.07 * a * absf(sin(_phase * 2.0)), 0.0, -0.1 * dir.x * a)
	p[&"CoatTailL"] += Vector3(-0.08 * a * sin(_phase * 2.0 + 0.4), 0.0, -0.05 * a)
	p[&"CoatTailR"] += Vector3(-0.08 * a * sin(_phase * 2.0 + 1.9), 0.0, 0.05 * a)
	p[&"Keyring"] += Vector3(-0.35 * a * sin(_phase * 2.0), 0.0, 0.18 * a * c)
	p[&"BackpackTank"] += Vector3(0.025 * a * absf(s), 0.0, 0.0)

func _stride_leg(p: Dictionary, hip: StringName, shin: StringName, foot: StringName,
		side: float, dir: Vector2, reach: float, phase: float, amount: float) -> void:
	var load := maxf(0.0, -phase)
	var swing_up := maxf(0.0, phase)
	var flex := 0.16 + 0.44 * load * load + (1.52 if sprinting else 1.18) * swing_up
	var stride := (0.58 if sprinting else 0.52) * dir.y * reach
	var pitch := stride + flex * 0.5 + 0.22 * swing_up * dir.y
	# The inside foot closes up in a strafe without crossing the planted leg.
	var out := maxf(-0.065, side * dir.x * reach * 0.38)
	var splay := side * (0.07 + out)
	var toe := -0.62 * smoothstep(0.45, 1.0, -reach * dir.y) - 0.32 * swing_up
	var weight := minf(1.0, amount * 1.4)
	_mix(p, hip, Vector3(pitch, 0, splay), weight)
	_mix(p, shin, Vector3(-flex, 0, 0), weight)
	_mix(p, foot, Vector3(toe - pitch + flex, 0, -splay), weight)

func _add_aim(p: Dictionary) -> void:
	var w := _w_aim
	if w <= 0.001:
		return
	var pitch := clampf(aim_pitch, -0.6, 0.9)
	_mix(p, &"Torso", Vector3(-0.04 + pitch * 0.24, 0.12, 0.0), w)
	_mix(p, &"ArmR", Vector3(1.46 + pitch * 0.76, -0.12, 0.06), w)
	_mix(p, &"ForearmR", Vector3(0.14, 0.0, 0.0), w)
	_mix(p, &"ArmL", Vector3(0.78 + pitch * 0.6, -0.42, -0.04), w * 0.85)
	_mix(p, &"ForearmL", Vector3(1.05, 0.0, 0.0), w * 0.85)
	p[&"Head"] += Vector3(pitch * 0.3 * w, -0.12 * w, 0.0)

## Correct wrist orientation after stride, torso and arm animation. The
## shoulder still absorbs kick, while the palm stays on the original grip.
func _align_mount() -> void:
	var mount := weapon_mount()
	var rest: Transform3D = _rest[&"WeaponMount"]
	mount.transform = rest
	if _w_aim <= 0.0 or swing != &"" or _action not in [IDLE, LIGHT, HEAVY] or not is_inside_tree():
		return
	var to := aim_target - mount.global_position
	if to.length_squared() < 0.01 or absf(to.normalized().y) > 0.999:
		return
	var target_basis := Basis.looking_at(to, Vector3.UP)
	var local := mount.get_parent_node_3d().global_basis.orthonormalized().inverse() * target_basis
	mount.basis = rest.basis.orthonormalized().slerp(local, _w_aim).scaled(rest.basis.get_scale())

func _add_action(p: Dictionary) -> void:
	if _action == IDLE:
		return
	var t := _action_time
	var length := _action_length
	match _action:
		LIGHT:
			_pose_light(p, t, length)
		HEAVY:
			_pose_heavy(p, t, length)
		ROLL:
			_pose_roll(p, t, length)
		DRINK:
			_pose_drink(p, t)
		HIT:
			_pose_hit(p, t, length)
		BACKSTEP:
			_pose_backstep(p, t, length)
		KNOCKDOWN:
			_pose_knockdown(p, t, length)
		DEATH:
			_pose_death(p, t)
		VICTORY:
			_pose_victory(p, t)
		RELOAD:
			_pose_reload(p, t, length)

func _envelope(t: float, length: float, fade_in: float, fade_out: float) -> float:
	return clampf(minf(t / maxf(fade_in, 0.001), (length - t) / maxf(fade_out, 0.001)), 0.0, 1.0)

func _recoil(p: Dictionary, k: float) -> void:
	p[&"ArmR"] += Vector3(0.3 * k, 0.0, 0.0)
	p[&"ForearmR"] += Vector3(0.24 * k, 0.0, 0.0)
	p[&"ArmL"] += Vector3(0.16 * k, 0.0, 0.0)
	p[&"Torso"] += Vector3(0.09 * k, -0.04 * k, 0.0)
	p[&"Head"] += Vector3(0.05 * k, 0.0, 0.0)
	p[&"CoatTails"] += Vector3(-0.1 * k, 0.0, 0.0)
	_pelvis_off.z += 0.035 * k

## The athletic jump, layered over whatever Nick is doing: knees tucked hard
## on the way up, legs reaching for the cobbles on the way down, the coat
## flaring, and the right arm left alone so Curtain Call stays trained (a
## mid-air Light Blast fires straight). A short knee-bend absorbs the landing.
func _add_air(p: Dictionary) -> void:
	if _action in [ROLL, DEATH, HIT, KNOCKDOWN]:
		return
	if airborne > 0.02:
		var h := clampf(airborne / 0.45, 0.0, 1.0)
		var rise := clampf(air_velocity / JUMP_REFERENCE, -1.0, 1.0)
		var launch := smoothstep(0.68, 1.0, rise)
		var tuck := h * clampf(0.6 + 0.6 * rise, 0.0, 1.0) * (1.0 - launch)
		_mix(p, &"LegR", Vector3(-0.32, 0.0, 0.04), launch)
		_mix(p, &"ShinR", Vector3(-0.08, 0.0, 0.0), launch)
		_mix(p, &"FootR", Vector3(-0.48, 0.0, 0.0), launch)
		_pelvis_off.y += 0.06 * launch
		var reach := h * clampf(-rise * 1.2, 0.0, 1.0) * (1.0 - tuck)
		var flutter := 0.0 if reduced_motion else sin(_time * 23.0) * 0.07 * h
		p[&"LegL"] += Vector3(1.25 * tuck + 0.3 * reach, 0.0, -0.06 * h)
		p[&"ShinL"] += Vector3(-2.0 * tuck - 0.35 * reach, 0, 0)
		p[&"FootL"] += Vector3(0.3 * tuck - 0.25 * reach, 0, 0)
		p[&"LegR"] += Vector3(0.85 * tuck + 0.12 * reach, 0.0, 0.06 * h)
		p[&"ShinR"] += Vector3(-1.6 * tuck - 0.45 * reach, 0, 0)
		p[&"FootR"] += Vector3(0.3 * tuck - 0.25 * reach, 0, 0)
		p[&"Torso"] += Vector3(-0.18 * tuck + 0.06 * reach, 0, 0)
		p[&"Head"] += Vector3(0.12 * tuck, 0, 0)
		p[&"CoatTails"] += Vector3(0.15 * tuck - 0.85 * reach - 0.2 * h + flutter, 0, 0)
		p[&"CoatTailL"] += Vector3(-0.2 * reach, 0, -0.2 * h)
		p[&"CoatTailR"] += Vector3(-0.2 * reach, 0, 0.2 * h)
		p[&"Keyring"] += Vector3(-0.5 * reach + 0.3 * tuck, 0, 0)
		var free_arm := h * (1.0 - _w_aim)
		p[&"ArmL"] += Vector3(0.3, 0.0, -0.6) * free_arm
		_auto_ground = false
	elif _land > 0.01:
		var l := sin(PI * pow(_land, 1.8))
		p[&"LegL"] += Vector3(0.45 * l, 0, 0)
		p[&"LegR"] += Vector3(0.4 * l, 0, 0)
		p[&"ShinL"] += Vector3(-0.9 * l, 0, 0)
		p[&"ShinR"] += Vector3(-0.8 * l, 0, 0)
		p[&"FootL"] += Vector3(0.4 * l, 0, 0)
		p[&"FootR"] += Vector3(0.35 * l, 0, 0)
		p[&"Torso"] += Vector3(-0.14 * l, 0, 0)
		p[&"CoatTails"] += Vector3(-0.3 * l, 0, 0)

## Three rhythmic beats: hip blast, braced sweep and a lunging finisher.
func _pose_light(p: Dictionary, t: float, length: float) -> void:
	# Keep moving feet in the stride cycle during sustained fire.
	var w := _envelope(t, length, 0.025, 0.1) * (1.0 - clampf(_w_move, 0.0, 1.0))
	match _variant % 3:
		0:
			_mix(p, &"LegR", Vector3(0.3, -0.1, 0.08), w)
			_mix(p, &"ShinR", Vector3(-0.35, 0, 0), w)
			_mix(p, &"LegL", Vector3(-0.26, 0.06, -0.09), w)
			_mix(p, &"ShinL", Vector3(-0.2, 0, 0), w)
			p[&"Torso"] += Vector3(-0.06, 0.22, 0.0) * w
		1:
			_mix(p, &"LegL", Vector3(0.36, 0.1, -0.12), w)
			_mix(p, &"ShinL", Vector3(-0.42, 0, 0), w)
			_mix(p, &"LegR", Vector3(-0.3, 0.0, 0.14), w)
			_mix(p, &"ShinR", Vector3(-0.28, 0, 0), w)
			p[&"Torso"] += Vector3(-0.04, -0.18, 0.05) * w
			_mix(p, &"ArmL", Vector3(1.15, -0.55, 0.0), w)
			_mix(p, &"ForearmL", Vector3(0.75, 0, 0), w)
		_:
			_mix(p, &"LegR", Vector3(0.78, 0.0, 0.06), w)
			_mix(p, &"ShinR", Vector3(-0.95, 0, 0), w)
			_mix(p, &"FootR", Vector3(0.25, 0, 0), w)
			_mix(p, &"LegL", Vector3(-0.55, 0.0, -0.07), w)
			_mix(p, &"ShinL", Vector3(-0.38, 0, 0), w)
			_mix(p, &"FootL", Vector3(0.35, 0, 0), w)
			p[&"Torso"] += Vector3(-0.22, 0.12, 0.0) * w
			p[&"Head"] += Vector3(0.16, 0.0, 0.0) * w
			p[&"CoatTails"] += Vector3(-0.25, 0, 0) * w
	_recoil(p, _kick)

## Braced Rift Tear: wide stance and a trembling wind-up, then a heavy kick.
func _pose_heavy(p: Dictionary, t: float, length: float) -> void:
	var w := _envelope(t, length, 0.1, 0.25)
	var charge := clampf(t / maxf(_release, 0.01), 0.0, 1.0)
	_mix(p, &"LegL", Vector3(0.22, 0.08, -0.24), w)
	_mix(p, &"ShinL", Vector3(-0.55, 0, 0), w)
	_mix(p, &"FootL", Vector3(0.2, 0, 0), w)
	_mix(p, &"LegR", Vector3(-0.14, -0.06, 0.24), w)
	_mix(p, &"ShinR", Vector3(-0.5, 0, 0), w)
	_mix(p, &"ArmL", Vector3(1.2, -0.5, 0.0), w)
	_mix(p, &"ForearmL", Vector3(0.62, 0, 0), w)
	var tremble := 0.0 if reduced_motion or t >= _release else sin(t * 70.0) * 0.012 * charge
	# The barrel buzzes harder as the vortex core gathers in the bell.
	var buzz := 0.0 if reduced_motion or t >= _release else sin(t * 97.0) * 0.028 * charge * charge
	p[&"ArmR"] += Vector3(buzz, buzz * 0.6, 0.0) * w
	p[&"ForearmR"] += Vector3(-buzz * 0.7, 0.0, buzz * 0.5) * w
	p[&"Torso"] += Vector3(-0.08 + 0.1 * charge, 0.2, tremble) * w
	p[&"Head"] += Vector3(0.05, -0.1, 0) * w
	p[&"CoatTails"] += Vector3(-0.12 * charge, 0, 0) * w
	_recoil(p, _kick)

## Souls dodge roll in any of eight directions. The body turns into the roll
## (back rolls tumble backwards instead of spinning round), tucks into a tight
## shoulder roll about the hips with the coat trailing, lands feet-planted in
## a crouch and squares back up to the boss upright, ready to aim.
## `_release` holds the travel time; the rest of `length` is the recovery.
func _pose_roll(p: Dictionary, t: float, length: float) -> void:
	var move_time := clampf(_release, 0.05, length)
	var r := clampf(t / move_time, 0.0, 1.0)
	# Blend from the actual stance at push-off, including a cancelled swing.
	if r < 0.20:
		p.merge(_roll_entry, true)
	# Always use the free left shoulder, even when turning to roll right.
	# Landing on the other side would drive Curtain Call into the ground.
	var weight := smoothstep(0.0, 0.20, r) * (1.0 - smoothstep(move_time, length, t))
	var tuck := smoothstep(0.05, 0.31, r) * (1.0 - smoothstep(0.62, 0.96, r))
	var plant := smoothstep(0.65, 0.98, r)
	var brace := sin(PI * smoothstep(0.0, 0.4, r if not _roll_back else 1.0 - r))
	# The leading foot catches him before the trailing knee unfolds. Keep
	# the torso curled until that foot can carry the weight of the tank.
	var bend := 0.39 + 0.61 * tuck + 0.14 * plant
	_mix(p, &"Pelvis", Vector3.ZERO, weight)
	_mix(p, &"LegL", Vector3(1.75 * bend + 0.07 * plant, 0, -0.19), weight)
	_mix(p, &"LegR", Vector3(1.57 * bend - 0.50 * plant, 0, 0.19), weight)
	_mix(p, &"ShinL", Vector3(-2.30 * bend - 0.04 * plant, 0, 0), weight)
	_mix(p, &"ShinR", Vector3(-2.15 * bend - 0.41 * plant, 0, 0), weight)
	_mix(p, &"FootL", Vector3(0.34 * bend + 0.08 * plant, 0, 0.16), weight)
	_mix(p, &"FootR", Vector3(0.35 * bend + 0.63 * plant, 0, -0.16), weight)
	_mix(p, &"Torso", Vector3(-0.42 - 0.67 * tuck, -0.45 * tuck, 0.50 * tuck), weight)
	_mix(p, &"Head", Vector3(0.22 - 0.99 * tuck, 0.51 * tuck, 0), weight)
	_mix(p, &"ArmL", Vector3(1.10 + 0.46 * brace, -0.08, -0.30), weight)
	_mix(p, &"ForearmL", Vector3(1.50 - 1.18 * brace, 0, 0), weight)
	_mix(p, &"ArmR", Vector3(0.72, -0.25, 0.36), weight)
	_mix(p, &"ForearmR", Vector3(1.46, 0, 0), weight)
	var along := 1.0 - r if _roll_back else r
	var hem := 0.0 if reduced_motion else smoothstep(0.53, 0.69, along) * (1.0 - smoothstep(0.72, 0.87, along))
	_mix(p, &"CoatTails", Vector3(-0.32 - 0.28 * tuck + 0.78 * hem, 0, 0), weight)
	_mix(p, &"CoatTailL", Vector3(0, 0, -0.16 * tuck - 0.54 * hem), weight)
	_mix(p, &"CoatTailR", Vector3(0, 0, 0.16 * tuck + 0.54 * hem), weight)
	_mix(p, &"Keyring", Vector3(-0.48 * tuck, 0, 0), weight)
	_mix(p, &"BackpackTank", Vector3(0.06 * tuck, 0, 0), weight)
	# Turn into the roll fast, then square up to the target during recovery.
	var turn_in := smoothstep(0.0, 0.24, r)
	var turn_out := 1.0 - smoothstep(move_time - 0.03, length, t)
	_body_yaw = _roll_yaw * turn_in * turn_out
	if reduced_motion:
		_body_angle = 0.0
	else:
		_body_angle = (TAU if _roll_back else -TAU) * smoothstep(0.06, 0.94, r)
		_body_axis = Vector3(1.0, 0.0, -0.43).normalized()
		_body_pivot = Vector3(0.0, 0.57, -0.12)
		_body_shift = Vector3(-0.08, 0.0, 0.0) * tuck
	_auto_ground = false
	_explicit_drop = 0.38 * tuck

func _pose_drink(p: Dictionary, t: float) -> void:
	# Written on a 0.85 s clock; the real drink is slower and heavier.
	t *= 0.85 / _action_length
	var lift := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.68, 0.85, t))
	var tip := smoothstep(0.22, 0.38, t) * (1.0 - smoothstep(0.6, 0.76, t))
	# The elbow goes out to the side, so the drink shows from behind too.
	_mix(p, &"ArmL", Vector3(1.45, -0.25, -1.10), lift)
	_mix(p, &"ForearmL", Vector3(2.25, 0, 0), lift)
	p[&"Head"] += Vector3(0.38 * tip, 0.1 * tip, 0.0)
	p[&"Torso"] += Vector3(0.16 * tip, 0.24 * lift, 0.0)
	if _flask != null:
		_flask.visible = lift > 0.08

## Rocked off his feet: his head snaps away, the guard flies open and one boot
## catches him. No control until it is over, and it looks that way.
func _pose_hit(p: Dictionary, t: float, length: float) -> void:
	var e := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.45, 1.0, t / length))
	var snap := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.1, 0.32, t))
	var back := -_action_dir.y
	var side := _action_dir.x
	_mix(p, &"Torso", Vector3(0.62 * back, -0.55 * side - 0.25, -0.50 * side), e)
	_mix(p, &"Head", Vector3(0.30 * back + 0.35 * back * snap, 0.5 * side, -0.35 * side), e)
	_mix(p, &"ArmL", Vector3(0.55, 0.0, -1.35), e)
	_mix(p, &"ForearmL", Vector3(0.75, 0, 0), e)
	_mix(p, &"ArmR", Vector3(0.10, 0.35, 0.95), e)
	_mix(p, &"ForearmR", Vector3(0.35, 0, 0), e)
	_mix(p, &"LegL", Vector3(0.75 * back, 0.0, -0.22), e)
	_mix(p, &"ShinL", Vector3(-0.85, 0, 0), e)
	_mix(p, &"LegR", Vector3(-0.35 * back, 0.0, 0.22), e)
	_mix(p, &"ShinR", Vector3(-0.60, 0, 0), e)
	p[&"CoatTails"] += Vector3(-0.8 * back, 0.0, 0.5 * side) * e

## The gun is swung up in both hands and snapped down: the paper flies out of
## the bell, or slams back into it.
func _pose_fold(p: Dictionary) -> void:
	var t := 1.0 - fold
	var e := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.80, 1.0, t))
	var snap := smoothstep(0.38, 0.62, t)
	_mix(p, &"ArmR", Vector3(lerpf(2.15, 0.70, snap), lerpf(-0.10, -0.75, snap), 0.25), e)
	_mix(p, &"ForearmR", Vector3(lerpf(1.35, 0.25, snap), 0, 0), e)
	_mix(p, &"ArmL", Vector3(lerpf(1.75, 0.60, snap), lerpf(0.65, 0.20, snap), lerpf(0.10, -0.65, snap)), e)
	_mix(p, &"ForearmL", Vector3(lerpf(1.10, 0.55, snap), 0, 0), e)
	p[&"Torso"] += Vector3(lerpf(0.16, -0.34, snap), lerpf(0.38, -0.30, snap), 0.0) * e
	p[&"Head"] += Vector3(lerpf(-0.10, 0.18, snap), lerpf(-0.25, 0.20, snap), 0.0) * e
	var still := e * (1.0 - clampf(_w_move, 0.0, 1.0))
	_mix(p, &"LegL", Vector3(lerpf(0.30, 0.80, snap), 0.0, -0.14), still)
	_mix(p, &"ShinL", Vector3(lerpf(-0.45, -1.05, snap), 0, 0), still)
	_mix(p, &"FootL", Vector3(lerpf(0.15, 0.25, snap), 0, 0), still)
	_mix(p, &"LegR", Vector3(-0.32, 0.0, 0.14), still)
	_mix(p, &"ShinR", Vector3(lerpf(-0.45, -0.95, snap), 0, 0), still)
	_mix(p, &"FootR", Vector3(lerpf(0.65, 1.0, snap), 0, 0), still)
	p[&"CoatTails"] += Vector3(lerpf(-0.25, 0.45, snap), 0.0, 0.0) * e

## Both boots dug in, sliding back from the bell's own blast.
func _pose_shoved(p: Dictionary) -> void:
	var e := smoothstep(0.0, 0.35, shoved)
	_mix(p, &"LegL", Vector3(0.80, 0.0, -0.14), e)
	_mix(p, &"ShinL", Vector3(-0.55, 0, 0), e)
	_mix(p, &"FootL", Vector3(-0.15, 0, 0), e)
	_mix(p, &"LegR", Vector3(-0.35, 0.0, 0.16), e)
	_mix(p, &"ShinR", Vector3(-0.85, 0, 0), e)
	_mix(p, &"FootR", Vector3(0.75, 0, 0), e)
	p[&"Torso"] += Vector3(-0.30, 0.0, 0.0) * e
	_mix(p, &"ArmL", Vector3(0.35, 0.0, -1.05), e)
	p[&"CoatTails"] += Vector3(0.55, 0.0, 0.0) * e

## One swing: draw the blade back, cut hard, then let its weight settle.
## Arm angles are [ArmR, ForearmR, torso twist, torso lean] at each end.
const SWINGS := {
	&"slash": [[Vector3(1.3, -1.45, 0.1), 0.85, -0.85, 0.02], [Vector3(1.3, 1.05, 0.0), 0.08, 0.75, -0.22]],
	&"backslash": [[Vector3(1.45, 1.15, 0.0), 1.0, 0.85, 0.0], [Vector3(1.4, -1.35, 0.0), 0.05, -0.75, -0.18]],
	&"overhead": [[Vector3(3.05, 0.1, 0.15), 0.8, -0.3, 0.26], [Vector3(0.72, 0.18, 0.0), 0.05, 0.3, -0.62]],
	&"heavy": [[Vector3(3.2, -0.3, 0.2), 1.0, -0.6, 0.34], [Vector3(0.68, 0.3, 0.0), 0.05, 0.5, -0.74]],
	&"thrust": [[Vector3(0.5, -0.5, 0.1), 1.75, -0.7, 0.05], [Vector3(1.52, 0.1, 0.0), 0.0, 0.6, -0.36]],
	&"rising": [[Vector3(0.35, -0.95, 0.2), 0.5, -0.7, -0.35], [Vector3(2.05, 0.6, 0.0), 0.1, 0.6, 0.08]],
	&"riposte": [[Vector3(0.55, -0.75, 0.15), 1.85, -0.95, 0.04], [Vector3(1.62, 0.12, 0.0), 0.0, 0.7, -0.34]],
	&"cast": [[Vector3(3.15, 0.1, 0.1), 0.35, -0.1, 0.30], [Vector3(0.62, 0.10, 0.0), 0.05, 0.15, -0.70]],
	&"plunge": [[Vector3(3.2, 0.1, 0.1), 0.9, -0.2, 0.3], [Vector3(0.6, 0.15, 0.0), 0.05, 0.2, -0.8]],
}

func _pose_swing(p: Dictionary) -> void:
	var ends: Array = SWINGS[swing]
	var draw := smoothstep(0.0, 1.0, swing_progress.x)
	# The blade starts late and arrives hard. The hips leave before it does.
	var u := swing_progress.y
	var cut := u * u * (3.0 - 2.0 * u) if u < 1.0 else 1.0
	var hips := maxf(smoothstep(0.80, 1.0, swing_progress.x) * 0.4, minf(1.0, cut * 1.5))
	# Its weight then pulls him on past the target before he gathers himself.
	var over := sin(PI * smoothstep(0.0, 0.55, swing_progress.z))
	var stay := 1.0 - smoothstep(0.42, 1.0, swing_progress.z)
	var weight := draw * stay
	var from: Vector3 = ends[0][0]
	var to: Vector3 = ends[1][0]
	var bend: float = ends[0][1]
	var wound: float = ends[0][2]
	var rear: float = ends[0][3]
	if swing == &"heavy" and swing_raise < 1.0:
		# One long lift out of the slash, not a jump into another pose.
		var low: Array = SWINGS[&"slash"][0]
		var lift := smoothstep(0.0, 1.0, swing_raise)
		from = (low[0] as Vector3).lerp(from, lift)
		bend = lerpf(low[1], bend, lift)
		wound = lerpf(low[2], wound, lift)
		rear = lerpf(low[3], rear, lift)
	var arm := from.lerp(to, cut + 0.16 * over)
	var twist := lerpf(wound, ends[1][2], cut + 0.14 * over)
	var turn := lerpf(wound, ends[1][2], hips)
	var lean := lerpf(rear, ends[1][3], cut + 0.12 * over)
	# A held blow keeps winding: shoulder back, weight over the rear leg, and
	# a last squeeze as it is full.
	var wind := swing_charge * (1.0 - cut)
	var squeeze := smoothstep(0.84, 1.0, swing_charge) * (1.0 - cut)
	# The strong attack never stands still: he sinks into his knees and drags
	# the point down behind him until it is full.
	var coil := wind if swing == &"heavy" else 0.0
	twist -= 0.30 * wind + 0.70 * coil
	lean += 0.16 * coil
	lean += 0.10 * wind - 0.14 * squeeze
	turn -= 0.22 * wind
	arm += Vector3(0.14, -0.22, 0.0) * wind + Vector3(0.74, -0.22, 0.10) * coil
	var tremble := 0.0 if reduced_motion else sin(_time * 60.0) * 0.03 * swing_charge * (1.0 - cut)
	_mix(p, &"ArmR", arm + Vector3(tremble, 0, 0), weight)
	_mix(p, &"ForearmR", Vector3(lerpf(bend, ends[1][1], cut), 0, 0), weight)
	_mix(p, &"Torso", Vector3(lean, twist * 0.75, -0.10 * twist), weight)
	_mix(p, &"Head", Vector3(-lean * 0.6, -twist * 0.75 - turn * 0.2, 0.0), weight)
	p[&"Pelvis"] += Vector3(0.0, turn * 0.42, 0.0) * weight
	p[&"Pelvis"].x -= 0.12 * squeeze * weight
	# The off hand counterbalances the blade.
	_mix(p, &"ArmL", Vector3(0.6 - 0.9 * cut, -0.2, -0.75 - 0.35 * cut), weight)
	_mix(p, &"ForearmL", Vector3(0.8, 0, 0), weight)
	# Loaded over the back leg, then planted deep on the front one.
	_mix(p, &"LegR", Vector3(lerpf(-0.30, 0.95, hips), 0.0, 0.12), weight)
	_mix(p, &"ShinR", Vector3(lerpf(-0.80, -1.05, hips), 0, 0), weight)
	_mix(p, &"FootR", Vector3(lerpf(0.55, 0.10, hips), 0, 0), weight)
	_mix(p, &"LegL", Vector3(lerpf(0.55, -0.72, hips), 0.0, -0.12), weight)
	_mix(p, &"ShinL", Vector3(lerpf(-1.00, -0.38, hips), 0, 0), weight)
	_mix(p, &"FootL", Vector3(lerpf(0.42, 0.65, hips), 0, 0), weight)
	if coil > 0.0:
		p[&"LegR"].x += 0.46 * coil
		p[&"ShinR"].x -= 0.88 * coil
		p[&"FootR"].x += 0.42 * coil
		p[&"LegL"].x += 0.54 * coil
		p[&"ShinL"].x -= 0.88 * coil
		p[&"FootL"].x += 0.34 * coil
		p[&"Pelvis"].y -= 0.28 * coil
	p[&"CoatTails"] += Vector3(-0.5 * cut, 0.0, -0.45 * (twist - turn) - 0.25 * twist) * weight

## Between cuts the long blade stays out of the way: it trails flat behind his
## shoulder through a roll, and its point never sinks into the floor.
func _lay_blade() -> void:
	if swing != &"" or (_blade_size < 0.05 and _action != ROLL) or not is_inside_tree():
		return
	var mount := weapon_mount()
	var hand := mount.global_position
	var points := -mount.global_basis.z.normalized()
	var aim := points
	if _action == ROLL:
		var w := smoothstep(0.0, 0.07, _action_time) * (1.0 - smoothstep(_release * 0.9, _action_length, _action_time))
		# Its weight follows the shoulder round: out ahead, then trailing.
		var late := smoothstep(0.05, _release, _action_time)
		var course := global_basis.orthonormalized() * Vector3(_action_dir.x, 0, -_action_dir.y)
		if course.length_squared() > 0.01:
			course = course.normalized()
			var trail := course.cross(Vector3.UP) * (0.68 if not _roll_back else -0.68) - course * lerpf(0.60, 1.0, late)
			var carry := Basis.looking_at((trail + Vector3.UP * 0.18).normalized(), Vector3.UP)
			mount.global_basis = mount.global_basis.orthonormalized().slerp(carry, w)
			points = -mount.global_basis.z
			aim = points
	var length := (blade_tip() - hand).length()
	var lowest := clampf((global_position.y - airborne + 0.24 - hand.y) / maxf(length, 0.1), -0.95, 0.6)
	# Keep the long blade below eye level when the wrist uncoils.
	var highest := clampf((global_position.y + 1.35 - hand.y) / maxf(length, 0.1), lowest, 1.0) if _action == ROLL else 1.0
	if aim.y < lowest or aim.y > highest:
		var pitch := clampf(aim.y, lowest, highest)
		var flat := Vector2(aim.x, aim.z)
		if flat.length() < 0.05:
			flat = Vector2(global_basis.x.x, global_basis.x.z)
		flat = flat.normalized() * sqrt(1.0 - pitch * pitch)
		aim = Vector3(flat.x, pitch, flat.y)
	if aim.dot(points) > 0.9999:
		return
	mount.global_basis = Basis(Quaternion(points, aim.normalized())) * mount.global_basis

## The arm straightens along the line to the works, and the blade with it, so
## the point really goes in where the light comes out.
func _drive_home() -> void:
	var k := smoothstep(0.0, 0.7, swing_progress.y) * (1.0 - smoothstep(0.15, 0.55, swing_progress.z))
	var mount := weapon_mount()
	mount.transform = _rest[&"WeaponMount"]
	if k <= 0.0:
		return
	var arm := _nodes[&"ArmR"] as Node3D
	_point(arm, mount.global_position, k)
	for i in 3:
		_point(mount, _blade.global_transform * Vector3(0, 0, -0.1), k if i == 0 else k * k, _blade.global_basis * Vector3.FORWARD)

## Turn `node` so that what runs from it to `via` (or along `axis`) points at
## the target.
func _point(node: Node3D, via: Vector3, k: float, axis := Vector3.ZERO) -> void:
	var from := (via - node.global_position if axis == Vector3.ZERO else axis).normalized()
	var to := (stab_target - (node.global_position if axis == Vector3.ZERO else via)).normalized()
	if from.dot(to) < -0.999 or from.is_equal_approx(to):
		return
	var turn := Quaternion.IDENTITY.slerp(Quaternion(from, to), k)
	node.global_basis = Basis(turn) * node.global_basis

## A quick hop back with the guard kept up.
func _pose_backstep(p: Dictionary, t: float, length: float) -> void:
	var u := clampf(t / _release, 0.0, 1.0)
	var hop := sin(PI * u)
	var land := smoothstep(0.8, 1.0, u) * (1.0 - smoothstep(_release, length, t))
	p[&"Torso"] += Vector3(-0.42 * hop - 0.26 * land, 0, 0)
	p[&"LegL"] += Vector3(0.95 * hop + 0.35 * land, 0, 0)
	p[&"LegR"] += Vector3(0.2 * hop + 0.35 * land, 0, 0)
	p[&"ShinL"] += Vector3(-1.25 * hop - 0.75 * land, 0, 0)
	p[&"ShinR"] += Vector3(-1.0 * hop - 0.75 * land, 0, 0)
	p[&"ArmL"] += Vector3(0.2, 0, -0.5) * hop
	p[&"CoatTails"] += Vector3(0.5 * hop, 0, 0)
	_auto_ground = false
	_explicit_drop = 0.22 * land - 0.30 * hop

## Thrown onto his back by a heavy blow, then up again on one knee.
func _pose_knockdown(p: Dictionary, t: float, length: float) -> void:
	var u := t / length
	var down := smoothstep(0.0, 0.24, u) * (1.0 - smoothstep(0.56, 0.86, u))
	var knee := smoothstep(0.5, 0.74, u) * (1.0 - smoothstep(0.82, 1.0, u))
	p[&"LegL"] = Vector3(0.7 * down + 1.2 * knee, 0.0, -0.18)
	p[&"LegR"] = Vector3(0.35 * down + 0.5 * knee, 0.0, 0.2)
	p[&"ShinL"] = Vector3(-0.9 * down - 1.5 * knee, 0, 0)
	p[&"ShinR"] = Vector3(-0.5 * down - 1.6 * knee, 0, 0)
	p[&"Torso"] = Vector3(-0.2 * down - 0.5 * knee, 0, 0)
	p[&"Head"] = Vector3(-0.35 * down, 0, 0)
	p[&"ArmL"] = Vector3(0.4, 0.0, -0.9 * down - 0.2)
	p[&"ArmR"] = Vector3(0.5, 0.0, 0.8 * down + 0.2)
	p[&"CoatTails"] = Vector3(0.3 * down, 0, 0)
	_auto_ground = false
	_explicit_drop = 0.36 * knee
	if not reduced_motion:
		_body_angle = 1.38 * down
		_body_axis = Vector3.RIGHT
		_body_pivot = Vector3(0.0, 0.16, 0.1)
		_body_shift = Vector3(0.0, 0.5 * sin(PI * clampf(u / 0.26, 0.0, 1.0)) * 0.5, 0.0)

## Knees buckle, then Nick topples onto his side among the paper.
func _pose_death(p: Dictionary, t: float) -> void:
	var k := smoothstep(0.0, 0.45, t)
	var fall := smoothstep(0.38, 1.15, t)
	p[&"LegL"] = Vector3(1.2 * k, 0.0, -0.12)
	p[&"LegR"] = Vector3(0.85 * k + 0.4 * fall, 0.0, 0.14)
	p[&"ShinL"] = Vector3(-2.1 * k, 0, 0)
	p[&"ShinR"] = Vector3(-1.85 * k + 0.9 * fall, 0, 0)
	p[&"FootL"] = Vector3(-0.3 * k, 0, 0)
	p[&"FootR"] = Vector3(-0.3 * k, 0, 0)
	p[&"Torso"] = Vector3(-0.55 * k + 0.25 * fall, 0.0, 0.0)
	p[&"Head"] = Vector3(-0.4 * k + 0.15 * fall, 0.2 * fall, 0.0)
	p[&"ArmL"] = Vector3(0.2 + 0.4 * fall, 0.0, -0.35 - 0.5 * fall)
	p[&"ForearmL"] = Vector3(0.3, 0, 0)
	p[&"ArmR"] = Vector3(0.45 + 0.8 * fall, 0.0, 0.45)
	p[&"ForearmR"] = Vector3(0.6, 0, 0)
	p[&"CoatTails"] = Vector3(-0.2 * fall, 0, 0)
	_auto_ground = false
	_explicit_drop = 0.46 * k
	if not reduced_motion:
		_body_angle = -1.42 * fall
		_body_axis = Vector3(0.0, 0.0, 1.0)
		_body_pivot = Vector3(0.18, 0.05, 0.0)
		_body_shift = Vector3(0.0, -0.02 * fall, 0.0)

## Victory: Curtain Call held high, a gloved salute at the cap brim.
func _pose_victory(p: Dictionary, t: float) -> void:
	var s := smoothstep(0.0, 0.55, t)
	var sway := 0.0 if reduced_motion else sin(_time * 2.2) * 0.04
	p[&"ArmR"] = p[&"ArmR"].lerp(Vector3(2.6 + sway, 0.15, 0.28), s)
	p[&"ForearmR"] = p[&"ForearmR"].lerp(Vector3(0.3, 0, 0), s)
	p[&"ArmL"] = p[&"ArmL"].lerp(Vector3(1.35, -0.62, -0.45), s)
	p[&"ForearmL"] = p[&"ForearmL"].lerp(Vector3(2.3, 0, 0), s)
	p[&"Torso"] += Vector3(0.12, -0.08, 0.0) * s
	p[&"Head"] += Vector3(0.14, 0.12, 0.0) * s
	p[&"LegL"] = p[&"LegL"].lerp(Vector3(0.0, 0.0, -0.02), s)
	p[&"LegR"] = p[&"LegR"].lerp(Vector3(0.0, 0.0, 0.02), s)

## Four-beat mechanical reload, in step with the arena's audio beats:
## latch pop (Curtain Call cants up-left), spent canister eject, the left
## hand fetches a fresh canister from the belt and slams it home, then racks
## the brass wind-up key and snaps back into the firing stance.
func _pose_reload(p: Dictionary, t: float, length: float) -> void:
	var u := t * RELOAD_REFERENCE / maxf(length, 0.01)
	var w := _envelope(t, length, 0.05, 0.12)
	var cant := smoothstep(0.0, 0.07, u) * (1.0 - smoothstep(0.9, 1.0, u))
	var eject := smoothstep(0.2, 0.3, u) * (1.0 - smoothstep(0.38, 0.48, u))
	var fetch := smoothstep(0.34, 0.45, u) * (1.0 - smoothstep(0.52, 0.6, u))
	var seat := smoothstep(0.5, 0.61, u) * (1.0 - smoothstep(0.74, 0.82, u))
	var rack := smoothstep(0.76, 0.87, u) * (1.0 - smoothstep(0.94, 1.08, u))
	var jolt := _beat_jolt(u, RELOAD_BEATS[0]) * 0.4 + _beat_jolt(u, RELOAD_BEATS[1]) * 0.5 \
		+ _beat_jolt(u, RELOAD_BEATS[2]) + _beat_jolt(u, RELOAD_BEATS[3]) * 0.7
	if reduced_motion:
		jolt *= 0.4
	# Right arm: the weapon canted up and inboard for the work.
	_mix(p, &"ArmR", Vector3(0.62 + 0.22 * cant, 0.25 + 0.2 * cant, 0.1 - 0.12 * cant), w)
	_mix(p, &"ForearmR", Vector3(1.45, 0.0, 0.38 * cant), w)
	# Left hand: drum (eject) -> belt (fetch) -> drum (slam) -> key (rack).
	var arm_l := Vector3(0.9, -0.5, 0.0)
	arm_l = arm_l.lerp(Vector3(1.05, -0.66, -0.05), eject)
	arm_l = arm_l.lerp(Vector3(-0.12, -0.2, -0.28), fetch)
	arm_l = arm_l.lerp(Vector3(1.12, -0.7, 0.0), seat)
	arm_l = arm_l.lerp(Vector3(0.7, -0.28, -0.2), rack)
	var fore_l := lerpf(1.25, 0.95, eject)
	fore_l = lerpf(fore_l, 0.35, fetch)
	fore_l = lerpf(fore_l, 1.35, seat)
	fore_l = lerpf(fore_l, 1.65, rack)
	_mix(p, &"ArmL", arm_l, w)
	_mix(p, &"ForearmL", Vector3(fore_l, 0, 0), w)
	p[&"ArmR"] += Vector3(0.14 * jolt, 0.0, 0.0) * w
	p[&"ForearmR"] += Vector3(0.1 * jolt, 0.0, 0.0) * w
	p[&"Torso"] += Vector3(0.05 * jolt - 0.05 * fetch, 0.12 * cant - 0.1 * fetch, 0.0) * w
	p[&"Head"] += Vector3(-0.22 - 0.12 * fetch, 0.15, 0.0) * w
	p[&"BackpackTank"] += Vector3(0.03 * jolt, 0, 0) * w
	_gauge_speed += 0.4 + jolt * 2.0

## A sharp decaying pulse at a reload beat (0 before it).
func _beat_jolt(u: float, at: float) -> float:
	var d := u - at
	return 0.0 if d < 0.0 else exp(-d * 28.0)

func _mix(p: Dictionary, joint: StringName, value: Vector3, w: float) -> void:
	p[joint] = (p[joint] as Vector3).lerp(value, clampf(w, 0.0, 1.0))

func _apply_pose(p: Dictionary, delta: float) -> void:
	var snappy := _action in [ROLL, BACKSTEP, KNOCKDOWN] or _action == HIT or _action == RELOAD or fold > 0.0 or _kick > 0.2 or airborne > 0.02 or _land > 0.2
	var rate := 34.0 if snappy else 16.0
	if swing != &"":
		rate = 70.0 if swing_progress.y > 0.0 and swing_progress.z < 0.3 else 30.0
	# The roll already blends both ends. Delaying the tuck by another
	# frame here would bring the head down before the shoulder at low FPS.
	var k := 1.0 if delta <= 0.0 or _action == ROLL else 1.0 - exp(-rate * delta)
	for joint: StringName in POSED:
		if not _nodes.has(joint):
			continue
		var target: Vector3 = p[joint]
		var cur: Vector3 = (_cur[joint] as Vector3).lerp(target, k)
		_cur[joint] = cur
		var rest: Transform3D = _rest[joint]
		(_nodes[joint] as Node3D).transform = Transform3D(rest.basis * Basis.from_euler(cur), rest.origin)
	# Keep the lower foot on the cobbles from the leg angles themselves.
	var grounded := is_inside_tree() and swing == &"" and (_action == ROLL or (_auto_ground and airborne <= 0.0))
	var drop := _explicit_drop
	if _auto_ground and not grounded:
		drop += (THIGH + SHIN) - maxf(_leg_extent(&"LegL", &"ShinL"), _leg_extent(&"LegR", &"ShinR"))
	var pelvis := _nodes[&"Pelvis"] as Node3D
	pelvis.position = _pelvis_rest + _pelvis_off + Vector3(0.0, -drop + airborne, 0.0)
	var b := Basis()
	if absf(_body_angle) > 0.0001:
		b = Basis(_body_axis.normalized(), _body_angle)
	if absf(_body_yaw) > 0.0001:
		b = Basis(Vector3.UP, _body_yaw) * b
	if b != Basis():
		_body.transform = Transform3D(b, _body_pivot - b * _body_pivot + _body_shift)
	else:
		_body.transform = Transform3D(Basis(), _body_shift)
	if grounded:
		_ground_pose()

## Support points in the joint frames of cleaner_avatar.py. Project them
## after posing, moving only the rendered body, never the gameplay root.
func _sole(foot: Node3D) -> float:
	var tr := foot.global_transform
	var across := absf(tr.basis.x.y) * 0.05
	var heel := tr.basis.z.y * 0.05
	var toe := -tr.basis.z.y * 0.18
	return tr.origin.y - tr.basis.y.y * 0.09 - across + minf(heel, minf(toe, -tr.basis.z.y * 0.218 + 0.012))

func _ground_pose() -> void:
	var low := minf(_sole(part(&"FootL")), _sole(part(&"FootR")))
	var lift := _stride_lift
	if _action == ROLL:
		lift = 0.0
		# Keep the brim off the cobbles while the shoulder, the rounded
		# tank and then the opposite hip pass over the point of support.
		var head := part(&"Head").global_transform
		var tank := part(&"BackpackTank").global_transform
		low = minf(low, (head * Vector3(0, 0.21, -0.012)).y - 0.16)
		low = minf(low, (tank * Vector3(0, 0.105, 0.126)).y - 0.13)
		low = minf(low, (tank * Vector3(0, -0.194, 0.126)).y - 0.18)
		low = minf(low, (tank * Vector3(-0.155, -0.020, 0.16)).y - 0.105)
		low = minf(low, (part(&"ForearmL").global_transform * Vector3(0, -0.33, 0)).y - 0.088)
		low = minf(low, weapon_mount().global_position.y - 0.15)
		low = minf(low, (part(&"CoatTailL").global_transform * Vector3(0.03, -0.515, 0.095)).y - 0.030)
		low = minf(low, (part(&"CoatTailR").global_transform * Vector3(-0.03, -0.515, 0.095)).y - 0.030)
	_body.position.y += global_position.y + lift - low

func _leg_extent(leg: StringName, shin: StringName) -> float:
	var l: Vector3 = _cur[leg]
	var s: Vector3 = _cur[shin]
	return cos(clampf(l.z, -1.5, 1.5)) * (THIGH * cos(l.x) + SHIN * cos(l.x + s.x))

# --- props: hose, tank, flask, splash -------------------------------------------------

func _restyle() -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.82, 0.95, 1.0, 0.16)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.04
	glass.metallic_specular = 0.9
	glass.rim_enabled = true
	glass.rim = 0.8
	glass.rim_tint = 0.2
	glass.cull_mode = BaseMaterial3D.CULL_BACK
	_tank_mat = StandardMaterial3D.new()
	_tank_mat.albedo_color = Color(1.0, 0.9, 0.96)
	_tank_mat.emission_enabled = true
	_tank_mat.emission = Color(1.0, 0.6, 0.85)
	_tank_mat.emission_energy_multiplier = 1.2
	_tank_mat.roughness = 0.5
	for node in _all_meshes(_body):
		var mi := node as MeshInstance3D
		if low_graphics:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var key := src.resource_name.get_slice(".", 0) if src != null else ""
			if key == "NK_Glass" or mi.name == &"TankGlass":
				mi.set_surface_override_material(i, glass)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif key == "NK_TankGlow":
				mi.set_surface_override_material(i, _tank_mat)

func _all_meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for child in root.get_children():
		if child is MeshInstance3D:
			out.append(child as MeshInstance3D)
		out.append_array(_all_meshes(child))
	return out

func _build_hose() -> void:
	_hose_root = Node3D.new()
	_hose_root.name = "Hose"
	add_child(_hose_root)
	var rubber := Meshes.paper(Color(0.07, 0.05, 0.06), 0.42)
	rubber.rim_enabled = true
	rubber.rim = 0.4
	var brass := Meshes.paper(Color(0.86, 0.6, 0.26), 0.3, 0.8)
	var tube := CylinderMesh.new()
	tube.top_radius = 0.021
	tube.bottom_radius = 0.021
	tube.height = 1.0
	tube.radial_segments = 8
	tube.rings = 1
	tube.material = rubber
	var rib := TorusMesh.new()
	rib.inner_radius = 0.019
	rib.outer_radius = 0.031
	rib.rings = 10
	rib.ring_segments = 5
	rib.material = brass
	for i in HOSE_SEGMENTS:
		var seg := MeshInstance3D.new()
		seg.mesh = tube
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hose_root.add_child(seg)
		_hose_segments.append(seg)
		var ring := MeshInstance3D.new()
		ring.mesh = rib
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hose_root.add_child(ring)
		_hose_ribs.append(ring)

func _step_hose() -> void:
	if _hose_segments.is_empty() or not is_inside_tree():
		return
	var outlet := _nodes[&"HoseOutlet"] as Node3D
	var inlet := _nodes[&"HoseInlet"] as Node3D
	var a := to_local(outlet.global_position)
	var d := to_local(inlet.global_position)
	var tank_basis := global_transform.basis.inverse() * outlet.global_transform.basis
	var arm_basis := global_transform.basis.inverse() * inlet.global_transform.basis
	var b := a + tank_basis * Vector3(0.12, -0.18, -0.05)
	var c := d + arm_basis * Vector3(0.05, 0.22, 0.08)
	var prev := a
	for i in HOSE_SEGMENTS:
		var t := float(i + 1) / float(HOSE_SEGMENTS)
		var u := 1.0 - t
		var p := a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t
		var span := p - prev
		var length := maxf(span.length(), 0.001)
		var y := span / length
		var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
		var x := ref.cross(y).normalized()
		var z := x.cross(y).normalized()
		_hose_segments[i].transform = Transform3D(Basis(x, y * length, z), (prev + p) * 0.5)
		_hose_ribs[i].transform = Transform3D(Basis(x, y, z), prev)
		prev = p

func _build_flask() -> void:
	var forearm := _nodes[&"ForearmL"] as Node3D
	_flask = Node3D.new()
	_flask.name = "SunTonic"
	_flask.position = Vector3(-0.005, -0.335, -0.035)
	_flask.scale = Vector3.ONE * 1.9
	forearm.add_child(_flask)
	var glass := Meshes.glow(Color(1.0, 0.72, 0.25), 1.6)
	var body := Meshes.mesh_node(Meshes.sphere(0.03, 12), glass, _flask)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var neck := Meshes.mesh_node(Meshes.cylinder(0.01, 0.012, 0.05, 8), Meshes.paper(Color(0.9, 0.66, 0.28), 0.3, 0.8), _flask, Vector3(0, 0.045, 0))
	neck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flask.visible = false

## A blade of pressed confetti that folds out of Curtain Call's bell.
const BLADE_LENGTH := 1.75
const BLADE = preload("res://game/factory/boss/assets/confetti_blade.glb")

func _build_blade() -> void:
	_blade = BLADE.instantiate() as Node3D
	_blade.name = "PaperBlade"
	_blade.position = (CURTAIN_BELL - CURTAIN_GRIP) * CURTAIN_SCALE + Vector3(0, 0, 0.12)
	weapon_mount().add_child(_blade)
	_blade_mat = ShaderMaterial.new()
	_blade_mat.shader = Shader.new()
	_blade_mat.shader.code = """
shader_type spatial;
uniform float heat = 0.32;

void fragment() {
	ALBEDO = COLOR.rgb * 0.72;
	ROUGHNESS = 0.65;
	// The pale cut edges catch the most light. Keep the dyed faces saturated.
	float edge = smoothstep(0.35, 0.7, min(COLOR.r, COLOR.g));
	EMISSION = COLOR.rgb * (0.16 + heat * (0.75 + edge * 0.65));
}
"""
	_collar = _blade.get_node("Collar") as MeshInstance3D
	var brass := ShaderMaterial.new()
	brass.shader = Shader.new()
	brass.shader.code = """
shader_type spatial;
void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = 0.68;
	ROUGHNESS = 0.26;
	EMISSION = COLOR.rgb * (0.22 + 0.46 * COLOR.b);
}
"""
	_collar.material_override = brass
	_fan = _blade.get_node("Fan") as Node3D
	(_fan.get_node("Slide") as MeshInstance3D).material_override = brass
	for i in 9:
		var leaf := _fan.get_node("Leaf%02d" % i) as MeshInstance3D
		leaf.material_override = _blade_mat
		_leaves.append(leaf)
	_fold_blade()
	var ribbon := MeshInstance3D.new()
	ribbon.name = "BladeTrail"
	ribbon.mesh = _trail_mesh
	ribbon.top_level = true
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.vertex_color_use_as_albedo = true
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	ribbon.material_override = glow
	add_child(ribbon)

func _arc(from: Vector3, to: Vector3, k: float) -> Vector3:
	return from.lerp(to, k).normalized() * lerpf(from.length(), to.length(), k)

## The edge in the world, from just past the bell to the point.
func blade_segment() -> Array:
	return [_blade.global_transform * Vector3(0, 0, -0.1), blade_tip()]

func blade_tip() -> Vector3:
	return _blade.global_transform * Vector3(0, 0, -BLADE_LENGTH)

## The collar seats on the lip first. Cancel the root stretch on the round
## pivot, then extend the slide from its seat to the exact gameplay tip.
func _fold_blade() -> void:
	_blade.visible = _blade_size > 0.02
	_blade.scale = Vector3(1.0, lerpf(0.4, 1.0, _blade_size), maxf(_blade_size, 0.02))
	var seat := minf(_blade_size / 0.39, 1.0)
	_collar.scale = Vector3.ONE * maxf(seat, 0.02) / _blade.scale
	var base := 0.16 * seat / _blade.scale.z
	_fan.scale.z = (BLADE_LENGTH - base) / (BLADE_LENGTH - 0.16)
	_fan.position.z = -BLADE_LENGTH * (1.0 - _fan.scale.z)
	for i in _leaves.size():
		var start := 0.055 * i
		_leaves[i].scale.y = lerpf(0.18, 1.0, smoothstep(start, start + 0.56, _blade_size))

func _step_blade(delta: float) -> void:
	var previous_size := _blade_size
	var want := 1.0 if blade_out or swing != &"" else 0.0
	if _action == ROLL and swing == &"" and want > 0.0:
		# The paper closes against him as he tucks, and springs open as he rises.
		want = lerpf(0.42, 1.0, smoothstep(_release * 0.72, _release * 1.05, _action_time))
	_blade_size = move_toward(_blade_size, want, delta * (9.0 if swing != &"" or _action == ROLL else 4.2))
	_gun_size = move_toward(_gun_size, 1.0 if gun_out else 0.0, delta * 5.5)
	if previous_size != _blade_size:
		_fold_blade()
	var hot := 1.0 if swing_progress.y > 0.0 and swing_progress.z <= 0.0 and swing != &"" else 0.0
	_blade_mat.set_shader_parameter(&"heat", 0.32 + 1.3 * hot + 1.8 * swing_charge + 1.6 * smoothstep(0.93, 1.0, swing_charge) * float(swing == &"heavy" and swing_progress.y <= 0.0))
	if not is_inside_tree():
		return
	for edge in _trail:
		edge[2] += delta
	while not _trail.is_empty() and _trail[0][2] > 0.16:
		_trail.pop_front()
	if swing != &"" and swing_progress.y > 0.0 and swing_progress.z < 0.12:
		var root := _blade.global_transform * Vector3(0, 0, -0.35)
		var tip := blade_tip()
		if not _trail.is_empty():
			# A cut crosses the view in two or three frames. Fill in its arc.
			var hub := global_position + Vector3(0, 1.35, 0)
			var last: Array = _trail.back()
			for i in range(1, 6):
				var k := i / 6.0
				_trail.append([_arc(last[0] - hub, root - hub, k) + hub, _arc(last[1] - hub, tip - hub, k) + hub, delta * (1.0 - k)])
		_trail.append([root, tip, 0.0])
	_trail_mesh.clear_surfaces()
	if _trail.size() < 2 or reduced_motion:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for edge in _trail:
		var fade := 1.0 - float(edge[2]) / 0.16
		_trail_mesh.surface_set_color(Color(1.0, 0.72, 0.3, 0.0))
		_trail_mesh.surface_add_vertex(edge[0])
		_trail_mesh.surface_set_color(Color(1.0, 0.86, 0.56, 0.75 * fade * fade))
		_trail_mesh.surface_add_vertex(edge[1])
	_trail_mesh.surface_end()

func _build_splash() -> void:
	var dot := Meshes.additive(Color(0.82, 0.78, 1.0), true)
	dot.albedo_texture = Meshes.soft_dot()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	quad.material = dot
	for burst: bool in [false, true]:
		var p := CPUParticles3D.new()
		p.name = "SplashBurst" if burst else "Splash"
		p.amount = (14 if burst else 10) if low_graphics else (40 if burst else 28)
		p.one_shot = burst
		p.emitting = false
		p.explosiveness = 0.9 if burst else 0.0
		p.lifetime = 0.5 if burst else 0.4
		p.local_coords = false
		p.direction = Vector3.UP
		p.spread = 62.0
		p.initial_velocity_min = 1.6
		p.initial_velocity_max = 4.4 if burst else 3.2
		p.gravity = Vector3(0, -14, 0)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.22
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.4
		p.scale_amount_curve = Meshes.fade_curve()
		p.color = Color(0.86, 0.82, 1.0, 0.9)
		p.mesh = quad
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		if burst:
			_splash_burst = p
		else:
			_splash = p

func _burst_splash() -> void:
	if _splash_burst == null or not is_inside_tree():
		return
	_splash_burst.global_position = global_transform * Vector3(0, 0.05, 0)
	_splash_burst.restart()

func _step_splash() -> void:
	if _splash == null or not is_inside_tree():
		return
	var rolling := _action == ROLL and _action_time < _release
	# A short spray follows each planted boot, including during strafing and
	# shots. Reserve the larger splash burst for takeoff, rolls and landings.
	var planted := speed > 2.0 and airborne <= 0.0 and absf(cos(_phase)) < 0.52
	_splash.emitting = rolling or (planted and not low_graphics and not reduced_motion)
	if rolling:
		_splash.global_position = global_transform * Vector3(0, 0.04, 0.1)
	elif _splash.emitting:
		var foot := part(&"FootL" if sin(_phase) > 0.0 else &"FootR")
		var at := foot.global_position
		at.y = global_position.y + 0.04
		_splash.global_position = at

func _build_tank_light() -> void:
	var tank := _nodes[&"BackpackTank"] as Node3D
	_tank_light = OmniLight3D.new()
	_tank_light.name = "TankGlow"
	_tank_light.light_color = Color(1.0, 0.62, 0.86)
	_tank_light.light_energy = 0.0 if low_graphics else 0.55
	_tank_light.omni_range = 1.6
	_tank_light.omni_attenuation = 1.2
	_tank_light.shadow_enabled = false
	_tank_light.position = Vector3(0.0, 0.0, 0.28)
	_tank_light.visible = not low_graphics
	tank.add_child(_tank_light)

func _step_props(delta: float) -> void:
	_gauge_speed = lerpf(_gauge_speed, 1.0, 1.0 - exp(-2.5 * delta))
	var gauge := _nodes.get(&"TankGauge") as Node3D
	if gauge != null and not reduced_motion:
		gauge.rotate_object_local(Vector3.RIGHT, -_gauge_speed * delta * 2.2)
	_needle = lerpf(_needle, lerpf(2.1, -2.1, clampf(tank_level, 0.0, 1.0)), 1.0 - exp(-6.0 * delta))
	var needle := _nodes.get(&"TankNeedle") as Node3D
	if needle != null and _rest.has(&"TankNeedle"):
		var rest: Transform3D = _rest[&"TankNeedle"]
		needle.transform = Transform3D(rest.basis * Basis(Vector3.RIGHT, _needle), rest.origin)
	var hue := fmod(_time * 0.12, 1.0)
	var pulse := 0.0 if reduced_motion else sin(_time * 3.1) * 0.15
	var level := clampf(tank_level, 0.0, 1.0)
	if _tank_mat != null:
		_tank_mat.emission = Color.from_hsv(hue, 0.45, 1.0)
		_tank_mat.emission_energy_multiplier = (0.35 + 1.1 * level) * (1.0 + pulse) + _kick * 0.8
	if _tank_light != null and _tank_light.visible:
		_tank_light.light_color = Color.from_hsv(hue, 0.4, 1.0)
		_tank_light.light_energy = (0.2 + 0.4 * level) + _kick * 0.6

# --- primitive fallback -----------------------------------------------------------------

## Without the imported GLB the cleaner is assembled from primitives on the same
## pivots, so the fight, its tests and the hose all keep working.
func _build_fallback() -> void:
	if _avatar != null:
		_avatar.queue_free()
	_avatar = Node3D.new()
	_avatar.name = "CleanerAvatar"
	_body.add_child(_avatar)
	_nodes.clear()
	_from_glb = false
	for joint: StringName in JOINTS:
		var spec: Array = JOINTS[joint]
		var parent_name: StringName = spec[0]
		var at: Vector3 = spec[1]
		var parent := _avatar if parent_name == &"" else _nodes[parent_name] as Node3D
		var parent_at := Vector3.ZERO if parent_name == &"" else (JOINTS[parent_name] as Array)[1] as Vector3
		var node := Node3D.new()
		node.name = String(joint)
		node.position = at - parent_at
		parent.add_child(node)
		_nodes[joint] = node
	var mount := _nodes[&"WeaponMount"] as Node3D
	mount.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	var coat := Meshes.paper(TEAL, 0.55)
	var dark := Meshes.paper(Color(0.1, 0.13, 0.19), 0.7)
	var boot := Meshes.paper(Color(0.42, 0.24, 0.13), 0.4)
	var glove := Meshes.paper(Color(0.94, 0.92, 0.88), 0.55)
	var gold := Meshes.paper(GOLD, 0.3, 0.8)
	var skin := Meshes.paper(Color(0.85, 0.62, 0.48), 0.5)
	Meshes.mesh_node(Meshes.capsule(0.17, 0.5), coat, _nodes[&"Torso"], Vector3(0, 0.22, 0))
	Meshes.mesh_node(Meshes.capsule(0.15, 0.3), dark, _nodes[&"Pelvis"], Vector3(0, -0.02, 0))
	Meshes.mesh_node(Meshes.sphere(0.1, 16), skin, _nodes[&"Head"], Vector3(0, 0.13, -0.01))
	Meshes.mesh_node(Meshes.cylinder(0.1, 0.105, 0.1, 16), coat, _nodes[&"Head"], Vector3(0, 0.25, -0.01))
	Meshes.mesh_node(Meshes.cylinder(0.13, 0.13, 0.34, 16), Meshes.glow(Color(1.0, 0.6, 0.85), 1.0), _nodes[&"BackpackTank"], Vector3(0, 0, 0.16))
	Meshes.mesh_node(Meshes.torus(0.06, 0.08, 16, 6), gold, _nodes[&"TankGauge"]).rotation = Vector3(0, 0, PI * 0.5)
	for s: String in ["L", "R"]:
		Meshes.mesh_node(Meshes.capsule(0.06, 0.32), coat, _nodes[StringName("Arm" + s)], Vector3(0, -0.14, 0))
		Meshes.mesh_node(Meshes.capsule(0.05, 0.3), coat, _nodes[StringName("Forearm" + s)], Vector3(0, -0.12, 0))
		Meshes.mesh_node(Meshes.sphere(0.045, 10), glove, _nodes[StringName("Forearm" + s)], Vector3(0, -0.3, 0))
		Meshes.mesh_node(Meshes.capsule(0.08, 0.44), dark, _nodes[StringName("Leg" + s)], Vector3(0, -0.2, 0))
		Meshes.mesh_node(Meshes.capsule(0.06, 0.42), boot, _nodes[StringName("Shin" + s)], Vector3(0, -0.2, 0))
		Meshes.mesh_node(Meshes.box(Vector3(0.1, 0.07, 0.24)), boot, _nodes[StringName("Foot" + s)], Vector3(0, -0.04, -0.05))
		Meshes.mesh_node(Meshes.box(Vector3(0.14, 0.38, 0.012)), coat, _nodes[StringName("CoatTail" + s)], Vector3(0, -0.19, 0.01))
