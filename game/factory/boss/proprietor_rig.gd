extends Node3D
## THE PROPRIETOR: a twelve-metre showman of gilt and folded paper.
## The sculpted parts are Blender assets (scripts/blender/proprietor.py writes
## assets/*.glb): the cracked sun mask and its crown, the coat and furnace
## torso, the articulated gauntlets, the origami wings and cranes. This script
## assembles them, swaps the PR_* materials for the fight's animated ones and
## animates everything in step(). The rig faces +Z; the arena controller turns
## the root toward the player. The hands are children of the root, not the
## arms, so they float and gesture independently; the sleeves stretch only so
## far before the hand drifts free.

const Meshes = preload("res://game/factory/boss/boss_meshes.gd")
const HEAD_SCENE := preload("res://game/factory/boss/assets/proprietor_head.glb")
const BODY_SCENE := preload("res://game/factory/boss/assets/proprietor_body.glb")
const HAND_R_SCENE := preload("res://game/factory/boss/assets/proprietor_hand_r.glb")
const HAND_L_SCENE := preload("res://game/factory/boss/assets/proprietor_hand_l.glb")
const WING_SCENE := preload("res://game/factory/boss/assets/proprietor_wing.glb")
const CRANE_SCENE := preload("res://game/factory/boss/assets/origami_crane.glb")

const RIGHT := 0
const LEFT := 1
## Hit volumes. The core sphere pokes out in front of the body capsule so
## a shot at the chest finds it first.
const BODY_RADIUS := 2.0
const CORE_RADIUS := 1.35
const HEAD_RADIUS := 1.55
const HAND_RADIUS := 1.05
const SLEEVE_REACH := 6.5
const HAND_SCALE := 1.35
const CONDUCTOR_SCALE := 1.08
const TRANSITION_TIME := 2.0
## Resting self-illumination on the gilt, so the sun mask and hands gleam
## even where the storm backlight leaves them in shadow.
const GOLD_GLOW := 0.16
const GOLD_DARK_GLOW := 0.1
## Theatrical key: a footlight spot from the player's side, a warm lamp on the
## sun mask and (Normal only) a small gleam on each floating hand.
const KEY_COLOR := Color(1.0, 0.82, 0.55)
const KEY_ENERGY := 2.4
const MASK_ENERGY := 1.6
const HAND_ENERGY := 0.5
## A floating palm never comes closer than this to the player's eye, so a slam
## or sweep can loom large without the gauntlet and sleeve clipping the lens.
const CAMERA_CLEARANCE := 5.8
const SLAM_CLEARANCE := 7.2
## Furnace gears (node name -> spin in rad/s); neighbours turn opposite ways.
const GEAR_SPIN := {"Gear_Ring": 0.45, "Gear_A": -1.25, "Gear_B": 1.55, "Gear_C": -1.35, "Gear_D": 1.75}
## Ambient crane flock: [radius, height, tilt, angular speed] per band. Each
## orbit rises in front of the mask and dips behind it, so it never crosses
## the player's view of the face.
const FLOCK_BANDS := [[8.6, 13.8, 2.6, 0.3], [10.8, 16.0, 3.0, -0.22], [13.0, 18.4, 2.2, 0.17]]

var low_graphics := false
var reduced_motion := false
## World point the mask tracks (the player's eye).
var look_target := Vector3(0, 1.6, 18)
## 0..1 telegraph glow in the eyes.
var eye_flare := 0.0
## 0..1 wings held wide (phase two only).
var wing_flare := 0.0
## Exposed chest during a punish window.
var core_pulse := false
## How close a floating palm may come to look_target. The first-person fight
## kept them clear of the lens; the third-person arena tracks Nick's head and
## lets slams land right on him.
var camera_clearance := CAMERA_CLEARANCE
var slam_clearance := SLAM_CLEARANCE
## Glide velocity in the rig's own frame (m/s); the body banks into it.
var glide_velocity := Vector3.ZERO
## 0..1 golden lightning crackling on the raised claw of `claw_side` while a
## Palm Slam or Eclipse Sweep winds up and hangs in its delayed hold. Full
## charge means the strike is about to fall: jump the slam's shockwave, roll
## through the sweep.
var claw_charge := 0.0
var claw_side := RIGHT

var _built := false
var _pose: StringName = &"idle"
var _time := 0.0
var _flash := 0.0
var _crit_flash := 0.0
var _wobble := 0.0
var _flinch := 0.0
var _phase_two := false
var _wing_open := 0.0
var _transition := 0.0
var _shattered := false
var _shatter_time := 0.0
var _pieces: Array[Dictionary] = []

var _body: Node3D
var _torso: Node3D
var _head: Node3D
var _mask: Node3D
var _core: MeshInstance3D
var _core_light: OmniLight3D
var _key_light: SpotLight3D
var _mask_light: OmniLight3D
var _hand_lights: Array[OmniLight3D] = []
var _core_sparks: CPUParticles3D
var _finale_burst: CPUParticles3D
var _flecks: MultiMeshInstance3D
var _flecks_placed := false
var _wings: Node3D
var _wing_nodes: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _finger_joints: Array = [[], []]
var _sleeve_art: MeshInstance3D
var _cuff_art: MeshInstance3D
var _sleeves: Array[MeshInstance3D] = []
var _cuffs: Array[Node3D] = []
var _shoulders: Array[Vector3] = [Vector3(-2.15, 3.4, 0.1), Vector3(2.15, 3.4, 0.1)]

var _hand_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hand_rot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hand_curl: Array[float] = [0.0, 0.0]
var _rake: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _goal_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _goal_weight: Array[float] = [0.0, 0.0]
var _goal_palm_down: Array[bool] = [false, false]
var _goal_rate: Array[float] = [6.0, 6.0]

var _body_drop := 0.0
var _torso_pitch := 0.0
var _head_pitch_extra := 0.0
var _head_yaw := 0.0
var _head_pitch := 0.0
var _lean := Vector2.ZERO

var _mat_mask: StandardMaterial3D
var _mat_gold: StandardMaterial3D
var _mat_gold_dark: StandardMaterial3D
var _mat_coat: StandardMaterial3D
var _mat_black: StandardMaterial3D
var _mat_crimson: StandardMaterial3D
var _mat_shirt: StandardMaterial3D
var _mat_eye: StandardMaterial3D
var _mat_core: StandardMaterial3D
var _mat_crack: StandardMaterial3D
var _mat_wing: StandardMaterial3D
var _mat_shadow: StandardMaterial3D
var _mat_lace: StandardMaterial3D
var _mat_iron: StandardMaterial3D
var _mat_brass: StandardMaterial3D
var _mat_knot: StandardMaterial3D
var _mat_signet: StandardMaterial3D
## Blender material name (PR_*) -> the fight material that replaces it.
var _glb_mats := {}

var _face_mesh: Node3D
var _crown: Node3D
var _bow: Node3D
var _epaulettes: Array[Node3D] = []
var _gears: Array[Dictionary] = []
var _flock: MultiMeshInstance3D
var _skimmer_weight := 1.0
var _arcs: Array[Dictionary] = []
var _arc_meshes: Array[Mesh] = []
var _arc_mat: StandardMaterial3D
var _claw_roots: Array[Node3D] = []
var _claw_bolts: Array = [[], []]
var _claw_lights: Array[OmniLight3D] = []
var _claw_mat: StandardMaterial3D
var _claw_timer := 0.0
var _shards: Node3D
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	if not _built:
		build()

## Build once. Runs from _ready; set low_graphics/reduced_motion before add_child.
func build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = 5150
	_make_materials()
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0, 5.2, 0)
	_body.add_child(_torso)
	_build_body()
	_build_head()
	_build_wings()
	_build_core()
	for side in 2:
		_build_hand(side)
		_build_sleeve(side)
	_build_flock()
	_build_arcs()
	_build_claw_lightning()
	if not low_graphics:
		_merge_shadows()
	_finale_burst = _make_burst(180 if low_graphics else 700)
	add_child(_finale_burst)
	_build_key_lights()
	if is_inside_tree():
		_apply_pose_now()

## The origami crane from origami_crane.glb, re-skinned with the fight's black
## paper and gilt edge. Shared by the ambient flock and the Crane Spiral attack;
## cached until BossMeshes.clear_cache().
static func crane_mesh() -> Mesh:
	var hit: Variant = Meshes.cache_get(&"origami_crane")
	if hit is Mesh:
		return hit as Mesh
	var scene := CRANE_SCENE.instantiate()
	var src := _first_mesh(scene)
	var mesh: ArrayMesh = (src.mesh as ArrayMesh).duplicate() as ArrayMesh if src != null and src.mesh is ArrayMesh else Meshes.crane()
	scene.free()
	var paper := Meshes.paper(Color(0.06, 0.045, 0.08), 0.38)
	paper.emission_enabled = true
	paper.emission = Color(0.45, 0.25, 0.8)
	paper.emission_energy_multiplier = 0.13
	paper.rim_enabled = true
	paper.rim = 0.6
	paper.rim_tint = 0.8
	var gilt := Meshes.paper(Color(1.0, 0.74, 0.3), 0.32, 0.55)
	gilt.emission_enabled = true
	gilt.emission = Color(1.0, 0.7, 0.3)
	gilt.emission_energy_multiplier = 1.0
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		if m != null and m.resource_name.begins_with("PR_CraneFold"):
			continue
		var is_gold := m != null and m.resource_name.begins_with("PR_CraneGold")
		mesh.surface_set_material(i, gilt if is_gold else paper)
	Meshes.cache_put(&"origami_crane", mesh)
	return mesh

static func _first_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _first_mesh(child)
		if found != null:
			return found
	return null

# --- public API ---------------------------------------------------------

func set_pose(pose: StringName) -> void:
	if _shattered:
		return
	_pose = pose

## Pin a hand to a world point. weight 0 releases it to the pose.
func set_hand_goal(side: int, world_pos: Vector3, weight: float, palm_down := false, rate := 6.0) -> void:
	_goal_pos[side] = to_local(world_pos)
	_goal_weight[side] = clampf(weight, 0.0, 1.0)
	_goal_palm_down[side] = palm_down
	_goal_rate[side] = rate

## Rake with a pinned hand: fingers run on along the arm, palm leads `travel`.
func rake_hand(side: int, travel: Vector3) -> void:
	_rake[side] = (global_basis.inverse() * travel).normalized()

func clear_hand_goals() -> void:
	_rake = [Vector3.ZERO, Vector3.ZERO]
	_goal_weight[RIGHT] = 0.0
	_goal_weight[LEFT] = 0.0

func core_position() -> Vector3:
	return _core.global_position

func head_position() -> Vector3:
	return _mask.global_position

func hand_position(side: int) -> Vector3:
	return _hands[side].global_position

## Collision capsule along the body: [bottom, top] in world space.
func body_axis() -> PackedVector3Array:
	return PackedVector3Array([_body.to_global(Vector3(0, 1.4, 0)), _body.to_global(Vector3(0, 10.2, 0))])

func flash_hit(amount: float, crit: bool) -> void:
	# A glint, not a white-out: his next move has to stay readable.
	_flash = minf(0.3, _flash + 0.08 + amount * 0.002)
	_wobble = minf(1.0, _wobble + 0.18 + amount * 0.01)
	if amount >= 20.0:
		_flinch = 1.0
	if crit:
		core_hit()

## Sparkle the confetti core: called on every critical hit.
func core_hit() -> void:
	_crit_flash = 1.0
	if _core_sparks != null:
		_core_sparks.restart()

func is_phase_two() -> bool:
	return _phase_two

func wings_open() -> float:
	return _wing_open

func is_shattered() -> bool:
	return _shattered

func in_transition() -> bool:
	return _transition > 0.0

## Two-second stagger and roar while the origami wings unfurl.
func begin_transition() -> void:
	if _shattered:
		return
	_phase_two = true
	_transition = TRANSITION_TIME
	clear_hand_goals()
	_pose = &"arch"

## Defeat: the paper body flies apart into a rainbow confetti sunrise.
func shatter() -> void:
	if _shattered:
		return
	_shattered = true
	_shatter_time = 0.0
	_pose = &"defeat"
	clear_hand_goals()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6061
	var center := core_position()
	_pieces.clear()
	var nodes: Array[Node3D] = []
	var fans: Array[Node3D] = []
	for node in _collect_meshes(self):
		if node == _core_sparks or node == _finale_burst or node == _flock:
			continue
		if node.name == &"OrigamiWing":
			fans.append(node)
		nodes.append(node)
	# Lift every sculpted part out of its parent first, so fingers, gears and
	# crown each fly free instead of riding along with the hand or torso.
	if is_inside_tree():
		_shards = Node3D.new()
		_shards.name = "Shards"
		add_child(_shards)
		for node in nodes:
			node.reparent(_shards, true)
	for node in nodes:
		var away := to_local(node.global_position) - to_local(center)
		if away.length() < 0.01:
			away = Vector3.UP
		# Burst sideways, upward and slightly back so shattered limbs never fly into the player's lens.
		var dir := Vector3(away.x, maxf(away.y, 0.25), minf(away.z, -0.35)).normalized()
		var vel := dir * rng.randf_range(4.0, 10.5) + Vector3(0, rng.randf_range(3.5, 9.0), 0)
		var axis := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		if axis.length() < 0.01:
			axis = Vector3.UP
		var spin := rng.randf_range(2.0, 7.0)
		var delay := rng.randf_range(0.0, 0.5)
		if node == _face_mesh:
			# The cracked sun rises slowly, blazing, as everything else bursts.
			vel = Vector3(0, 6.0, -1.5)
			axis = Vector3.FORWARD
			spin = 0.6
			delay = 0.25
		elif node == _crown:
			vel = Vector3(0, 4.5, -0.9)
			axis = Vector3.FORWARD
			spin = 5.5
			delay = 0.1
		elif node in fans:
			# Stay broadside as each fan peels away from the rising sun.
			vel = Vector3(signf(away.x) * 9.0, 5.0, -5.0)
			axis = Vector3.FORWARD
			spin = -signf(away.x) * 0.65
			delay = 0.0
		_pieces.append({"node": node, "vel": vel, "axis": axis.normalized(), "spin": spin, "delay": delay})
	_finale_burst.global_position = center
	_finale_burst.restart()
	if _core_sparks != null:
		_core_sparks.restart()

func shatter_progress() -> float:
	return clampf(_shatter_time / 3.0, 0.0, 1.0) if _shattered else 0.0

# --- animation ----------------------------------------------------------

func step(delta: float) -> void:
	if not _built or not is_inside_tree():
		return
	_time += delta
	_flash = maxf(0.0, _flash - delta * 4.0)
	_crit_flash = maxf(0.0, _crit_flash - delta * 2.5)
	_wobble = maxf(0.0, _wobble - delta * 2.2)
	_flinch = maxf(0.0, _flinch - delta * 2.6)
	if _shattered:
		_step_shatter(delta)
		_step_flock(delta)
		_step_arcs(delta)
		_step_claw_lightning(delta)
		_step_materials(delta)
		_step_lights()
		return
	if _transition > 0.0:
		_transition = maxf(0.0, _transition - delta)
		var elapsed := TRANSITION_TIME - _transition
		_pose = &"arch" if elapsed < 0.7 else &"roar"
		_wing_open = clampf((elapsed - 0.7) / 1.1, 0.0, 1.0)
		if _transition <= 0.0:
			_pose = &"idle"
			_wing_open = 1.0
	_step_body(delta)
	_step_head(delta)
	_step_hands(delta)
	_step_wings(delta)
	_step_flecks(delta)
	_step_clockwork(delta)
	_step_flock(delta)
	_step_arcs(delta)
	_step_claw_lightning(delta)
	_step_materials(delta)
	_step_lights()

func _apply_pose_now() -> void:
	for side in 2:
		var p := _pose_target(side)
		_hand_pos[side] = p["pos"]
		_hand_rot[side] = p["rot"]
		_hand_curl[side] = p["curl"]
	_step_body(0.0)
	_step_head(0.0)
	_step_hands(0.0)
	_step_wings(0.0)
	_step_flock(0.0)

func _smooth(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)

func _step_body(delta: float) -> void:
	var hover := 0.0 if reduced_motion else sin(_time * 1.1) * 0.25
	var drop := 0.0
	var pitch := 0.0
	var head_extra := 0.0
	match _pose:
		&"stagger":
			drop = -2.2
			pitch = 0.32
			head_extra = 0.35
		&"exhausted":
			drop = -1.0
			pitch = 0.22
			head_extra = 0.3
		&"roar":
			pitch = -0.14
			head_extra = -0.45
		&"conduct":
			head_extra = -0.18
		&"slam_down":
			pitch = 0.2
		&"wings_flare":
			pitch = -0.08
			head_extra = -0.1
	var k := 1.0 if delta <= 0.0 else _smooth(4.0, delta)
	_body_drop = lerpf(_body_drop, drop, k)
	_torso_pitch = lerpf(_torso_pitch, pitch, k)
	_head_pitch_extra = lerpf(_head_pitch_extra, head_extra, k)
	_body.position = Vector3(0, 0.6 + hover + _body_drop, 0)
	# Bank into a glide: lean along the travel, roll toward lateral drift.
	var want := Vector2(clampf(glide_velocity.z * 0.018, -0.12, 0.12), clampf(-glide_velocity.x * 0.02, -0.14, 0.14))
	if reduced_motion:
		want *= 0.4
	_lean = _lean.lerp(want, 1.0 if delta <= 0.0 else _smooth(3.0, delta))
	_body.rotation = Vector3(_lean.x, 0.0, _lean.y)
	var shake := 0.0
	if not reduced_motion:
		shake = sin(_time * 31.0) * _wobble * 0.05
		if _transition > 0.0 and _pose == &"roar":
			shake += sin(_time * 47.0) * 0.025
	var kick := 0.0 if reduced_motion else sin(_flinch * PI) * _flinch * 0.31
	_torso.rotation = Vector3(_torso_pitch - kick, 0.0, shake)

func _step_head(delta: float) -> void:
	var head_parent := _head.get_parent() as Node3D
	var local_target := head_parent.to_local(look_target) - _head.position
	var horizontal := Vector2(local_target.x, local_target.z).length()
	var yaw := clampf(atan2(local_target.x, local_target.z), -0.6, 0.6)
	var pitch := clampf(atan2(-local_target.y, maxf(horizontal, 0.01)), -0.35, 0.55)
	var k := 1.0 if delta <= 0.0 else _smooth(3.5, delta)
	_head_yaw = lerpf(_head_yaw, yaw, k)
	_head_pitch = lerpf(_head_pitch, pitch, k)
	var tilt := 0.0 if reduced_motion else sin(_time * 0.7) * 0.09
	if _pose == &"roar" and not reduced_motion:
		tilt += sin(_time * 9.0) * 0.05
	_head.rotation = Vector3(_head_pitch + _head_pitch_extra, _head_yaw, tilt)

func _pose_target(side: int) -> Dictionary:
	var s := -1.0 if side == RIGHT else 1.0
	var bob := 0.0 if reduced_motion else sin(_time * 1.3 + float(side) * 1.7) * 0.35
	# The right wrist rolls over the reach to present the signet to the
	# low camera. The other hand draws a slow circle above the shoulder.
	var beat := 0.0 if reduced_motion else sin(_time * 1.65)
	var pos := Vector3(-5.1, 6.8 + bob, 6.35 + beat * 0.45)
	var rot := Vector3(2.56 + beat * 0.05, -0.02, 0.24)
	var curl := 0.035 + beat * 0.035
	if side == LEFT:
		pos = Vector3(6.8 + beat * 0.35, 11.7 + bob, 1.1)
		rot = Vector3(0.18, -0.83, -1.14 + beat * 0.13)
		curl = 0.04
	match _pose:
		&"conduct":
			if side == LEFT:
				var sweep := 0.0 if reduced_motion else _time * 3.0
				pos = Vector3(5.9 + sin(sweep) * 0.85, 13.0 + bob, 1.2 + cos(sweep) * 0.8)
				rot = Vector3(0.12, -0.72, -0.65 + beat * 0.25)
				curl = 0.08
		&"slam_raise", &"slam_down":
			if side == LEFT:
				pos = Vector3(6.5, 11.0 + bob, 2.0)
				rot = Vector3(0.3, -0.75, -1.2)
		&"sweep":
			pos = Vector3(7.0 * s, 8.2, 2.6)
			rot = Vector3(0.4, 0.0, -1.1 * s)
			curl = 0.05
		&"wings_flare", &"roar":
			pos = Vector3(5.6 * s, 11.2 + bob * 0.4, 1.5)
			rot = Vector3(-0.2, 0.0, -0.9 * s)
			curl = 0.0
		&"exhausted":
			pos = Vector3(3.3 * s, 2.4, 2.9)
			rot = Vector3(1.0, 0.0, -0.2 * s)
			curl = 0.55
		&"stagger":
			pos = Vector3(3.1 * s, 0.9, 3.3)
			rot = Vector3(PI * 0.5, 0.0, 0.0)
			curl = 0.2
	return {"pos": pos, "rot": rot, "curl": curl}

func _step_hands(delta: float) -> void:
	for side in 2:
		var target := _pose_target(side)
		var pos: Vector3 = target["pos"]
		var rot: Vector3 = target["rot"]
		var curl: float = target["curl"]
		var rate := 5.0
		if _goal_weight[side] > 0.0:
			var w := _goal_weight[side]
			pos = pos.lerp(_goal_pos[side], w)
			rate = _goal_rate[side]
			if _goal_palm_down[side]:
				var flat := Vector2(_goal_pos[side].x, _goal_pos[side].z)
				var yaw := atan2(flat.x, flat.y) if flat.length() > 0.1 else 0.0
				rot = Vector3(1.43, yaw - 0.09, 0.0)
				curl = -0.075
			elif _rake[side] != Vector3.ZERO:
				var arm := (_hand_pos[side] - (_body.transform * _torso.transform) * _shoulders[side]).normalized()
				var palm := (_rake[side] + Vector3(0, 0, 0.35)).slide(arm)
				if palm.length() > 0.05:
					palm = palm.normalized()
					rot = Basis(arm.cross(palm), arm, palm).get_euler()
				curl = 0.35
		var k := 1.0 if delta <= 0.0 else _smooth(rate, delta)
		# Also clear the interpolated position as the hand drops past eye level.
		var clearance := slam_clearance if _goal_weight[side] > 0 and _goal_palm_down[side] else camera_clearance
		_hand_pos[side] = _clear_of_camera(_hand_pos[side].lerp(pos, k), clearance)
		var turn := 1.0 if delta <= 0.0 else _smooth(16.0 if _rake[side] != Vector3.ZERO else 7.0, delta)
		_hand_rot[side] = Basis(Quaternion.from_euler(_hand_rot[side]).slerp(Quaternion.from_euler(rot), turn)).get_euler()
		_hand_curl[side] = lerpf(_hand_curl[side], curl, 1.0 if delta <= 0.0 else _smooth(8.0, delta))
		var hand := _hands[side]
		hand.position = _hand_pos[side]
		var hand_scale := HAND_SCALE if side == RIGHT else CONDUCTOR_SCALE
		hand.basis = Basis.from_euler(_hand_rot[side]).scaled(Vector3.ONE * hand_scale)
		# Each sculpted knuckle keeps its expressive rest bend and curls about
		# its own hinge on top of it.
		var joints: Array = _finger_joints[side]
		for joint: Dictionary in joints:
			var node := joint["node"] as Node3D
			node.basis = (joint["rest"] as Basis) * Basis(Vector3.RIGHT, _hand_curl[side] * float(joint["k"]))
		_update_sleeve(side)

## Push a palm target back toward the Proprietor until it sits at least
## the requested distance from the player's eye (look_target).
func _clear_of_camera(pos: Vector3, clearance: float) -> Vector3:
	if not is_inside_tree():
		return pos
	var eye := to_local(look_target)
	var w := pos - eye
	if w.length_squared() >= clearance * clearance:
		return pos
	var toward := Vector3(-eye.x, 0.0, -eye.z)
	toward = toward.normalized() if toward.length() > 0.01 else Vector3.BACK
	var b := w.dot(toward)
	var t := -b + sqrt(maxf(0.0, b * b - w.length_squared() + clearance * clearance))
	return pos + toward * t

## The sleeve runs from the shoulder toward the hand, at most SLEEVE_REACH.
func _update_sleeve(side: int) -> void:
	var sleeve := _sleeves[side]
	var shoulder := (_body.transform * _torso.transform) * _shoulders[side]
	# The sleeve ends inside the gauntlet's brass band, under the lace flare.
	var wrist := _hand_pos[side] - _hands[side].basis.y * 0.93
	var span := wrist - shoulder
	var length := clampf(span.length(), 0.8, SLEEVE_REACH)
	var dir := span.normalized() if span.length() > 0.01 else Vector3.DOWN
	var end := shoulder + dir * length
	var mid := (shoulder + end) * 0.5
	var up := dir
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(up).normalized()
	var z := x.cross(up).normalized()
	sleeve.transform = Transform3D(Basis(x, up * length, z), mid)
	var cuff := _cuffs[side]
	cuff.transform = Transform3D(Basis(x, up, z), end)

func _step_wings(_delta: float) -> void:
	var visible_now := _wing_open > 0.01
	_wings.visible = visible_now
	if not visible_now:
		return
	var flap := 0.0 if reduced_motion else sin(_time * 1.6) * 0.038
	var flare := wing_flare
	# Eased unfurl: the folded wings swing out from behind the shoulders, then
	# sweep up and wide with a slight overshoot as the last blades open.
	var t := _wing_open
	var open := 1.0 - pow(1.0 - t, 3.0)
	var lift := sin(t * PI) * 0.18 if t < 1.0 else 0.0
	for i in _wing_nodes.size():
		var wing := _wing_nodes[i]
		var s := 1.0 if i == 0 else -1.0
		var span := lerpf(0.12, 1.0, open) * (1.0 + flare * 0.07)
		var sweep := lerpf(-0.38, 0.0, open) + lift
		var yaw := lerpf(1.45, 0.11, open) - flare * 0.055
		# Compose reflection and rotation together. Decomposing a negative
		# X scale into Euler angles can turn the mirrored wing inside out.
		var turn := Basis.from_euler(Vector3(0, s * yaw, s * (flap + flare * 0.11 + sweep)))
		wing.basis = turn * Basis.from_scale(Vector3(s * span, span, span))

func _step_flecks(_delta: float) -> void:
	# Reduced motion keeps one scattered cloud instead of the unplaced column.
	if _flecks == null or (reduced_motion and _flecks_placed):
		return
	_flecks_placed = true
	var mm := _flecks.multimesh
	var count := mm.instance_count
	for i in count:
		var seed_f := float(i) * 12.9898
		var t := fmod(_time * (0.18 + fmod(seed_f, 0.13)) + fmod(seed_f * 0.37, 1.0), 1.0)
		var sx := sin(seed_f * 3.1) * (0.3 + t * 1.6)
		var pos := Vector3(sx, -t * 3.4 + 0.3, 0.35 + t * 0.9 + cos(seed_f) * 0.2)
		var b := Basis(Vector3(sin(seed_f), cos(seed_f), 0.3).normalized(), _time * 3.0 + seed_f)
		mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * (1.0 - t * 0.5)), pos))

func _step_materials(_delta: float) -> void:
	var phase_tint := 1.0 if _phase_two else 0.0
	_mat_mask.emission_energy_multiplier = 0.095 + _flash * 0.29
	_mat_gold.emission_energy_multiplier = GOLD_GLOW + _flash * 1.6
	_mat_coat.emission_energy_multiplier = _flash * 0.28
	var eye_color := Color(1.0, 0.62, 0.18).lerp(Color(0.85, 0.5, 1.0), phase_tint * 0.6).lerp(Color(1, 1, 0.95), eye_flare * 0.5)
	_mat_eye.emission = eye_color
	_mat_eye.emission_energy_multiplier = 2.6 + eye_flare * 6.0 + (4.0 if _shattered else 0.0)
	var crack_glow := (2.8 + (0.0 if reduced_motion else sin(_time * 5.0) * 0.8)) * phase_tint
	if _shattered:
		crack_glow = 5.0
	_mat_crack.emission_energy_multiplier = crack_glow
	# The furnace heart glows in saturated, shifting confetti colours, kept low
	# enough that the gears and paper in front of it never bloom to white.
	var hue := fmod(_time * 0.18, 1.0)
	var core_color := Color.from_hsv(hue, 0.85, 1.0)
	var core_energy := 1.15 + _crit_flash * 2.2
	if core_pulse:
		var pulse := 0.5 + 0.5 * sin(_time * (2.0 if reduced_motion else 9.0))
		core_color = core_color.lerp(Color(1.0, 0.78, 0.3), 0.55)
		core_energy += 1.0 + pulse * 1.6
	_mat_core.emission = core_color
	_mat_core.emission_energy_multiplier = core_energy
	if _core_light != null:
		_core_light.light_color = core_color
		_core_light.light_energy = 0.55 + _crit_flash * 1.2 + (1.0 if core_pulse else 0.0)

func _step_shatter(delta: float) -> void:
	_shatter_time += delta
	for piece in _pieces:
		var held: Variant = piece["node"]
		if not is_instance_valid(held):
			continue
		var node := held as Node3D
		if _shatter_time < float(piece["delay"]):
			continue
		var vel: Vector3 = piece["vel"]
		vel.y -= 4.0 * delta
		piece["vel"] = vel
		node.position += vel * delta
		node.rotate(piece["axis"], float(piece["spin"]) * delta)
		var shrink := clampf(1.0 - delta * 0.45, 0.0, 1.0)
		node.scale *= shrink
		if _shatter_time > 3.2:
			node.visible = false
	_flash = maxf(_flash, clampf(1.0 - _shatter_time, 0.0, 1.0))
	eye_flare = 1.0 if _shatter_time < 3.0 else 0.0

## Spin the furnace gears (faster while the core is exposed), let the
## epaulettes and bow tie bounce with hits, and rock the sunbeam crown.
func _step_clockwork(delta: float) -> void:
	if reduced_motion:
		return
	var drive := (2.6 if core_pulse else 1.0) + _crit_flash * 3.0
	for g in _gears:
		var node := g["node"] as Node3D
		node.rotation.z += float(g["rate"]) * drive * delta
	for i in _epaulettes.size():
		var e := _epaulettes[i]
		var s := 1.0 if i == 0 else -1.0
		e.rotation = Vector3(sin(_time * 2.1 + float(i)) * 0.02 + _wobble * 0.08, 0.0, s * (sin(_time * 1.7) * 0.025 + _wobble * 0.12))
	if _bow != null:
		_bow.rotation.z = sin(_time * 13.0) * _wobble * 0.18 + sin(_time * 1.3) * 0.03
	if _crown != null:
		# The crown rocks rather than spins: its lower rays are cut short to
		# clear the bow tie and must stay at the bottom.
		if _phase_two:
			_crown.rotation.z = sin(_time * 0.9) * (0.07 + wing_flare * 0.08)
		else:
			_crown.rotation.z = sin(_time * 0.45) * 0.035

func _collect_meshes(root: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for child in root.get_children():
		if child is MeshInstance3D or child is MultiMeshInstance3D:
			out.append(child as Node3D)
		out.append_array(_collect_meshes(child))
	return out

# --- construction ---------------------------------------------------------

func _make_materials() -> void:
	# Warm, only partly metallic gilt: a fully metallic surface would mirror
	# the dark storm sky and read brown, so keep some diffuse body for the key.
	# The mask gets its own satin finish so a hit never floods the relief.
	_mat_mask = Meshes.paper(Color(0.86, 0.555, 0.19), 0.46, 0.58)
	_mat_mask.metallic_specular = 0.33
	_mat_mask.emission_enabled = true
	_mat_mask.emission = Color(1.0, 0.53, 0.18)
	_mat_mask.emission_energy_multiplier = 0.095
	_mat_gold = Meshes.paper(Color(1.0, 0.74, 0.26), 0.36, 0.62)
	_mat_gold.emission_enabled = true
	_mat_gold.emission = Color(1.0, 0.78, 0.36)
	_mat_gold.emission_energy_multiplier = GOLD_GLOW
	_mat_gold.rim_enabled = true
	_mat_gold.rim = 0.45
	_mat_gold.rim_tint = 0.3
	_mat_gold.next_pass = Meshes.rim_pass(Color(1.0, 0.9, 0.6), 4.0, 0.55)
	_mat_gold_dark = Meshes.paper(Color(0.78, 0.5, 0.15), 0.36, 0.6)
	_mat_gold_dark.emission_enabled = true
	_mat_gold_dark.emission = Color(0.9, 0.55, 0.18)
	_mat_gold_dark.emission_energy_multiplier = GOLD_DARK_GLOW
	_mat_gold_dark.next_pass = Meshes.rim_pass(Color(1.0, 0.76, 0.38), 4.0, 0.4)
	# Recesses of the mask (grin, slits, crack floor): deep bronze, no glow.
	_mat_shadow = Meshes.paper(Color(0.2, 0.1, 0.035), 0.55, 0.45)
	_mat_coat = Meshes.paper(Color(0.15, 0.095, 0.22), 0.38)
	_mat_coat.emission_enabled = true
	_mat_coat.emission = Color(1.0, 0.9, 1.0)
	_mat_coat.emission_energy_multiplier = 0.0
	_mat_coat.rim_enabled = true
	_mat_coat.rim = 0.5
	_mat_coat.rim_tint = 0.2
	# Crisp gold edge on every pleat and silhouette of the coat.
	_mat_coat.next_pass = Meshes.rim_pass(Color(1.0, 0.72, 0.32), 3.2, 0.5)
	_mat_black = Meshes.paper(Color(0.05, 0.04, 0.07), 0.32)
	_mat_black.next_pass = Meshes.rim_pass(Color(1.0, 0.7, 0.32), 3.5, 0.35)
	_mat_crimson = Meshes.paper(Color(0.82, 0.08, 0.16), 0.4)
	_mat_crimson.emission_enabled = true
	_mat_crimson.emission = Color(0.9, 0.06, 0.16)
	_mat_crimson.emission_energy_multiplier = 0.22
	_mat_crimson.next_pass = Meshes.rim_pass(Color(1.0, 0.5, 0.4), 3.0, 0.45)
	_mat_knot = Meshes.paper(Color(0.43, 0.016, 0.068), 0.42)
	_mat_knot.emission_enabled = true
	_mat_knot.emission = Color(0.8, 0.05, 0.14)
	_mat_knot.emission_energy_multiplier = 0.075
	_mat_knot.next_pass = Meshes.rim_pass(Color(1.0, 0.62, 0.4), 3.0, 0.45)
	_mat_shirt = Meshes.paper(Color(0.57, 0.035, 0.12), 0.42)
	_mat_shirt.next_pass = Meshes.rim_pass(Color(1.0, 0.55, 0.5), 3.5, 0.25)
	_mat_lace = Meshes.paper(Color(0.86, 0.79, 0.66), 0.7)
	_mat_lace.next_pass = Meshes.rim_pass(Color(1.0, 0.88, 0.66), 3.0, 0.35)
	_mat_iron = Meshes.paper(Color(0.08, 0.06, 0.06), 0.6, 0.5)
	_mat_brass = Meshes.paper(Color(0.86, 0.6, 0.24), 0.32, 0.62)
	_mat_brass.emission_enabled = true
	_mat_brass.emission = Color(0.95, 0.62, 0.25)
	_mat_brass.emission_energy_multiplier = GOLD_DARK_GLOW
	_mat_brass.next_pass = Meshes.rim_pass(Color(1.0, 0.8, 0.45), 4.0, 0.45)
	_mat_signet = Meshes.paper(Color(0.71, 0.008, 0.052), 0.14, 0.29)
	_mat_signet.emission_enabled = true
	_mat_signet.emission = Color(1.0, 0.008, 0.04)
	_mat_signet.emission_energy_multiplier = 0.46
	_mat_signet.clearcoat_enabled = true
	_mat_signet.clearcoat = 0.95
	_mat_eye = Meshes.glow(Color(1.0, 0.62, 0.18), 2.6)
	_mat_core = Meshes.glow(Color(1.0, 0.5, 0.8), 1.15)
	_mat_crack = Meshes.glow(Color(1.0, 0.72, 0.3), 0.0)
	_mat_wing = Meshes.paper(Color(0.05, 0.035, 0.07), 0.4)
	_mat_wing.emission_enabled = true
	_mat_wing.emission = Color(0.35, 0.18, 0.6)
	_mat_wing.emission_energy_multiplier = 0.25
	# Keep broad folds cool, with gold restricted to the knife edges.
	var fold := Meshes.paper(Color(0.24, 0.16, 0.34), 0.36, 0.18)
	fold.emission_enabled = true
	fold.emission = Color(0.43, 0.23, 0.69)
	fold.emission_energy_multiplier = 0.17
	var edge := Meshes.glow(Color(1.0, 0.64, 0.18), 0.72)
	edge.metallic = 0.57
	edge.roughness = 0.24
	_glb_mats = {
		"PR_Mask": _mat_mask, "PR_Gold": _mat_gold, "PR_Bronze": _mat_gold_dark, "PR_Shadow": _mat_shadow, "PR_Eye": _mat_eye,
		"PR_Crack": _mat_crack, "PR_Coat": _mat_coat, "PR_Black": _mat_black, "PR_Crimson": _mat_crimson,
		"PR_Knot": _mat_knot, "PR_Shirt": _mat_shirt, "PR_Lace": _mat_lace, "PR_Iron": _mat_iron,
		"PR_Fold": fold, "PR_Selvedge": edge,
		"PR_Brass": _mat_brass, "PR_Signet": _mat_signet, "PR_Wing": _mat_wing,
	}
	if low_graphics:
		# The lit edge draws a surface a second time. Low keeps it on the coat.
		for paint: Material in _glb_mats.values():
			if paint != _mat_coat:
				paint.next_pass = null
	# Paper caught in the furnace: festival colours that glow just enough to
	# read against the dark grate.
	for i in Meshes.FESTIVAL.size():
		_glb_mats["PR_Confetti%d" % i] = Meshes.glow(Meshes.FESTIVAL[i], 0.9)

## Instance a sculpted asset under `parent` and re-skin every surface whose
## Blender material has a fight counterpart.
func _adopt(scene: PackedScene, parent: Node3D, node_name: String) -> Node3D:
	var root := scene.instantiate() as Node3D
	root.name = node_name
	parent.add_child(root)
	_skin(root)
	return root

func _skin(node: Node) -> void:
	for child in node.get_children():
		_skin(child)
	var mi := node as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	for i in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(i)
		var key := src.resource_name.get_slice(".", 0) if src != null else ""
		if _glb_mats.has(key):
			mi.set_surface_override_material(i, _glb_mats[key])
	if low_graphics:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## A finger joint has five materials and was drawn five times for its shadow.
## Its shadow now comes from one plain shape. The shape is an internal child, so
## it moves, hides and shatters with its part and no search finds it.
func _merge_shadows() -> void:
	var shapes := {}
	for node in _collect_meshes(self):
		var part := node as MeshInstance3D
		if part == null or part.mesh == null or part.mesh.get_surface_count() < 2 \
				or part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			continue
		if not shapes.has(part.mesh):
			shapes[part.mesh] = _shadow_shape(part)
		var shade := MeshInstance3D.new()
		shade.name = "Shade"
		shade.mesh = shapes[part.mesh]
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		part.add_child(shade, false, Node.INTERNAL_MODE_BACK)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _shadow_shape(part: MeshInstance3D) -> ArrayMesh:
	var points := PackedVector3Array()
	var order := PackedInt32Array()
	var thin := false
	for i in part.mesh.get_surface_count():
		var surface := part.mesh.surface_get_arrays(i)
		var corners: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
		var first := points.size()
		points.append_array(corners)
		if surface[Mesh.ARRAY_INDEX] == null:
			for k in corners.size():
				order.append(first + k)
		else:
			for k: int in surface[Mesh.ARRAY_INDEX]:
				order.append(first + k)
		var paint := part.get_active_material(i) as BaseMaterial3D
		thin = thin or (paint != null and paint.cull_mode == BaseMaterial3D.CULL_DISABLED)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = order
	var shape := ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var paint := StandardMaterial3D.new()
	if thin:
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	shape.surface_set_material(0, paint)
	return shape

func _part(root: Node, part: String) -> Node3D:
	return root.find_child(part, true, false) as Node3D

## Coat skirt on the body (it stays put when the torso pitches); the torso, its
## furnace gears, bow tie and epaulettes on the pivoting torso.
func _build_body() -> void:
	var art := _adopt(BODY_SCENE, _body, "BodyArt")
	_sleeve_art = _part(art, "VelvetSleeve") as MeshInstance3D
	_cuff_art = _part(art, "SleeveCuff") as MeshInstance3D
	var torso_art := _part(art, "Torso")
	if torso_art != null:
		# Authored at the waist pivot, which is exactly where _torso sits.
		torso_art.reparent(_torso, false)
		torso_art.transform = Transform3D.IDENTITY
		for gear_name: String in GEAR_SPIN:
			var g := _part(torso_art, gear_name)
			if g != null:
				_gears.append({"node": g, "rate": float(GEAR_SPIN[gear_name])})
		_bow = _part(torso_art, "BowTie")
		for e in ["Epaulette_L", "Epaulette_R"]:
			var node := _part(torso_art, e)
			if node != null:
				_epaulettes.append(node)

func _build_head() -> void:
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0, 4.7, 0.25)
	_torso.add_child(_head)
	_mask = Node3D.new()
	_mask.name = "SunMask"
	_mask.position = Vector3(0, 1.55, 0)
	_head.add_child(_mask)
	var art := _adopt(HEAD_SCENE, _mask, "SunMaskArt")
	_face_mesh = _part(art, "SunFace")
	_crown = _part(art, "SunCrown")

func _build_wings() -> void:
	_wings = Node3D.new()
	_wings.name = "OrigamiWings"
	_wings.position = Vector3(0, 3.4, -1.1)
	_torso.add_child(_wings)
	for i in 2:
		var wing := Node3D.new()
		wing.name = "WingL" if i == 0 else "WingR"
		wing.position = Vector3(1.8 if i == 0 else -1.8, 0, 0)
		_wings.add_child(wing)
		_adopt(WING_SCENE, wing, "WingArt")
		_wing_nodes.append(wing)
	_wings.visible = false

## Phase-two violet lightning that crackles along the wing arms.
func _build_arcs() -> void:
	_arc_mat = Meshes.additive(Color(0.86, 0.66, 1.0))
	for k in 5:
		_arc_meshes.append(Meshes.bolt(_rng.randf_range(2.4, 4.2), 0.1, 700 + k))
	var spots := [Vector3(3.1, 1.3, 0.55), Vector3(7.4, 3.6, 0.55), Vector3(11.2, 5.1, 0.25)]
	var per_wing := 2 if low_graphics else 3
	for wing in _wing_nodes:
		for k in per_wing:
			var arc := MeshInstance3D.new()
			arc.name = "Arc%d" % k
			arc.mesh = _arc_meshes[k]
			arc.material_override = _arc_mat
			arc.position = spots[k]
			arc.visible = false
			arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wing.add_child(arc)
			_arcs.append({"node": arc, "timer": _rng.randf_range(0.1, 0.8), "on": false})

func _step_arcs(delta: float) -> void:
	var live := _phase_two and _wing_open > 0.3 and not reduced_motion and not _shattered
	for arc in _arcs:
		var node := arc["node"] as MeshInstance3D
		if not live:
			node.visible = false
			arc["on"] = false
			continue
		arc["timer"] = float(arc["timer"]) - delta
		if float(arc["timer"]) > 0.0:
			continue
		if bool(arc["on"]):
			arc["on"] = false
			node.visible = false
			arc["timer"] = _rng.randf_range(0.18, 1.1) / (1.0 + wing_flare * 1.5 + (1.5 if _transition > 0.0 else 0.0))
		else:
			arc["on"] = true
			node.visible = true
			arc["timer"] = _rng.randf_range(0.05, 0.13)
			node.mesh = _arc_meshes[_rng.randi() % _arc_meshes.size()]
			node.rotation = Vector3(0.0, 0.0, _rng.randf_range(0.6, 2.4))
	if _arc_mat != null:
		_arc_mat.albedo_color = Color(0.86, 0.66, 1.0, 0.7 + 0.3 * absf(sin(_time * 37.0)))

## Golden wind-up lightning: short forked bolts that crackle around the raised
## claw, plus a warm gleam that floods the cobbles beneath it. Visible from
## anywhere in the arena so the delayed hold reads at a glance.
func _build_claw_lightning() -> void:
	_claw_mat = Meshes.additive(Color(1.0, 0.84, 0.42))
	var shapes: Array[Mesh] = []
	for k in 4:
		shapes.append(Meshes.bolt(_rng.randf_range(1.6, 2.8), 0.07, 900 + k))
	var per_hand := 3 if low_graphics else 5
	for side in 2:
		var root := Node3D.new()
		root.name = "ClawLightning%d" % side
		root.visible = false
		add_child(root)
		_claw_roots.append(root)
		for k in per_hand:
			var bolt := MeshInstance3D.new()
			bolt.name = "Bolt%d" % k
			bolt.mesh = shapes[k % shapes.size()]
			bolt.material_override = _claw_mat
			bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bolt.visible = false
			root.add_child(bolt)
			(_claw_bolts[side] as Array).append(bolt)
		if not low_graphics:
			var glow := OmniLight3D.new()
			glow.name = "ClawGlow"
			glow.light_color = Color(1.0, 0.8, 0.4)
			glow.light_energy = 0.0
			glow.omni_range = 9.0
			glow.omni_attenuation = 0.9
			glow.shadow_enabled = false
			root.add_child(glow)
			_claw_lights.append(glow)

func _step_claw_lightning(delta: float) -> void:
	if _claw_roots.is_empty():
		return
	var charge := 0.0 if _shattered else clampf(claw_charge, 0.0, 1.0)
	_claw_timer -= delta
	var reshuffle := _claw_timer <= 0.0
	if reshuffle:
		_claw_timer = 0.12 if reduced_motion else lerpf(0.09, 0.035, charge)
	for side in 2:
		var root := _claw_roots[side]
		var live := charge > 0.02 and side == claw_side
		root.visible = live
		if not live:
			continue
		root.position = _hand_pos[side] + Vector3(0, 0.6, 0)
		var bolts: Array = _claw_bolts[side]
		var lit := maxi(1, int(ceil(charge * float(bolts.size()))))
		for k in bolts.size():
			var bolt := bolts[k] as MeshInstance3D
			if k >= lit:
				bolt.visible = false
				continue
			if reshuffle or not bolt.visible:
				bolt.visible = reduced_motion or _rng.randf() < 0.55 + 0.45 * charge
				var a := TAU * (float(k) + _rng.randf() * 0.6) / float(bolts.size())
				bolt.rotation = Vector3(_rng.randf_range(-0.7, 0.7), a, PI + _rng.randf_range(-1.1, 1.1))
				bolt.scale = Vector3.ONE * lerpf(0.55, 1.15, charge)
		if side < _claw_lights.size():
			var flicker := 1.0 if reduced_motion else 0.75 + 0.25 * absf(sin(_time * 41.0))
			_claw_lights[side].light_energy = charge * 3.2 * flicker
	_claw_mat.albedo_color = Color(1.0, 0.84, 0.42, 0.45 + 0.55 * charge)

## The furnace heart: a saturated confetti glow set between the ring gear and
## the front gears of the sculpted chest furnace. Its position is the crit
## target, so it stays where the gameplay expects it.
func _build_core() -> void:
	_core = Meshes.mesh_node(Meshes.sphere(0.38, 24), _mat_core, _torso, Vector3(0, 2.15, 1.02))
	_core.name = "ConfettiCore"
	_core.scale = Vector3(1.0, 1.0, 0.42)
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core_light = OmniLight3D.new()
	_core_light.position = Vector3(0, 2.15, 1.9)
	_core_light.omni_range = 5.0
	_core_light.light_energy = 0.55
	_core_light.shadow_enabled = false
	_torso.add_child(_core_light)
	_core_sparks = _make_burst(30 if low_graphics else 64)
	_core_sparks.position = Vector3(0, 2.15, 1.6)
	_core_sparks.lifetime = 0.7
	_core_sparks.spread = 70.0
	_core_sparks.direction = Vector3(0, 0.2, 1)
	_core_sparks.initial_velocity_min = 3.0
	_core_sparks.initial_velocity_max = 9.0
	_torso.add_child(_core_sparks)
	if low_graphics:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.11)
	mm.mesh = quad
	mm.instance_count = 70
	for i in mm.instance_count:
		mm.set_instance_color(i, Meshes.RAINBOW[i % Meshes.RAINBOW.size()])
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -float(i) * 0.04, 0.5)))
	_flecks = MultiMeshInstance3D.new()
	_flecks.multimesh = mm
	_flecks.material_override = Meshes.flake()
	_flecks.position = Vector3(0, 2.0, 1.1)
	_flecks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_torso.add_child(_flecks)

## An orbiting flock of origami cranes spiralling around the Proprietor.
func _build_flock() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = crane_mesh()
	mm.instance_count = 38 + 38 + 4 * 30  # sky bands, conductor helix, skimmers
	mm.visible_instance_count = 0
	_flock = MultiMeshInstance3D.new()
	_flock.name = "CraneFlock"
	_flock.multimesh = mm
	_flock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flock)

func _step_flock(delta: float) -> void:
	if _flock == null:
		return
	var mm := _flock.multimesh
	var burst := shatter_progress()
	if burst >= 1.0:
		mm.visible_instance_count = 0
		return
	var count := 14 if low_graphics else 38
	if not _phase_two:
		count = int(ceil(float(count) * 0.65))
	var spread := 1.15 if _phase_two else 1.0
	var cam_node := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam_l := to_local(cam_node.global_position) if cam_node != null else to_local(look_target) + Vector3(0.0, 1.5, 4.0)
	for i in count:
		var band: Array = FLOCK_BANDS[i % FLOCK_BANDS.size()]
		var speed := float(band[3]) * (1.4 if _phase_two else 1.0)
		var a := float(i) * 2.39996 + (0.0 if reduced_motion else _time * speed)
		var r := float(band[0]) * spread + burst * 20.0
		var tilt := float(band[2])
		var bob := 0.0 if reduced_motion else sin(_time * 1.7 + float(i)) * 0.35
		var pos := Vector3(cos(a) * r, float(band[1]) + sin(a) * tilt + bob + burst * 9.0, sin(a) * r)
		var dir := (Vector3(-sin(a), cos(a) * tilt / r, cos(a)) * signf(speed)).normalized()
		var flap := 1.0 if reduced_motion else 0.8 + 0.28 * sin(_time * 9.0 + float(i) * 1.3)
		var size := 0.92 * (1.0 - burst) * smoothstep(3.8, 6.4, pos.distance_to(cam_l))
		var b := Basis.looking_at(dir, Vector3.UP)
		mm.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(maxf(size, 0.0001), maxf(size * flap, 0.0001), maxf(size, 0.0001))), pos))
	# A helix unwinds from the conductor's fingertips. The radius grows
	# with height, so the silhouette of the hand stays clear.
	var clock := 0.0 if reduced_motion else _time
	var vortex_count := 10 if low_graphics else 38
	var focus := _hand_pos[LEFT] + _hands[LEFT].basis.y * 2.35
	for i in vortex_count:
		var t := float(i) / float(vortex_count)
		var a := t * TAU * 1.8 + clock * 1.12
		var radial := Vector3(cos(a), 0, sin(a))
		var p := focus + radial * (1.35 + t * 5.7 + burst * 14.0)
		p.y += 0.55 + t * 4.0 + burst * 9.0
		var size := (0.27 + t * 0.48) * (1.0 - burst) * smoothstep(3.5, 6.0, p.distance_to(cam_l))
		var b := Basis.looking_at(Vector3(-radial.z, 0.12, radial.x), Vector3.UP)
		mm.set_instance_transform(count, Transform3D(b.scaled(Vector3.ONE * maxf(size, 0.0001)), p))
		count += 1
	# Decorative skimmers bank away before Tidal Rush so the actual wave
	# and all three escape lanes remain unambiguous, and also clear any crane
	# near the active camera lens or camera-to-Nick sightline (P1 occlusion fix).
	var clear_lanes := _pose == &"wings_flare" or _pose == &"exhausted" or _shattered
	_skimmer_weight = move_toward(_skimmer_weight, 0.0 if clear_lanes else 1.0, delta * 3.0)
	if _skimmer_weight > 0.01:
		var eye := to_local(look_target)
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		var cam_local := to_local(cam.global_position) if cam != null else eye + Vector3(0.0, 1.5, 4.0)
		var sight := eye - cam_local
		var sight_len := sight.length()
		var sight_dir := sight / maxf(sight_len, 0.001)
		var rows := 2 if low_graphics else (4 if _phase_two else 3)
		var per_row := 10 if low_graphics else 30
		for row in rows:
			for i in per_row:
				var t := fposmod((float(i) + float(row) * 0.39) / float(per_row) + clock * 0.13, 1.0)
				var a := -2.64 + t * 5.13 + float(row) * 0.075
				var r := 4.1 + t * 7.8 + float(row) * 1.02
				var radial := Vector3(cos(a), 0, sin(a))
				var p := radial * r
				p.y = 0.29 + 0.14 * float(row) + 0.11 * sin(t * 34.0 + clock * 2.0)
				var size := (0.49 + 0.42 * t) * _skimmer_weight * smoothstep(0.0, 0.09, t)
				size *= (1.0 - smoothstep(0.9, 1.0, t)) * smoothstep(2.6, 5.4, p.distance_to(eye))
				# Camera lens & camera-to-Nick corridor exclusion so no decorative crane blocks the view.
				size *= smoothstep(4.2, 7.2, p.distance_to(cam_local))
				var rel := p - cam_local
				var proj := clampf(rel.dot(sight_dir), 0.0, sight_len + 1.5)
				var corridor_dist := (rel - sight_dir * proj).length()
				size *= smoothstep(1.8, 3.6, corridor_dist)
				var dir := Vector3(-radial.z, 0.02, radial.x) + radial * 0.18
				var b := Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.FORWARD, -0.23)
				mm.set_instance_transform(count, Transform3D(b.scaled(Vector3.ONE * maxf(size, 0.0001)), p))
				count += 1
	mm.visible_instance_count = count

func _build_key_lights() -> void:
	# Footlight from the player's side, aimed up at chest, bow tie and mask.
	# The rig root turns to face the player, so the key always lights his front.
	_key_light = SpotLight3D.new()
	_key_light.name = "TheatricalKey"
	_key_light.light_color = KEY_COLOR
	_key_light.light_energy = KEY_ENERGY
	_key_light.light_specular = 0.4
	_key_light.spot_range = 30.0
	_key_light.spot_angle = 34.0
	_key_light.spot_angle_attenuation = 0.7
	_key_light.spot_attenuation = 0.3
	_key_light.shadow_enabled = false
	var from := Vector3(0, 1.8, 14.5)
	_key_light.transform = Transform3D(Basis.looking_at(Vector3(0, 9.0, 1.0) - from, Vector3.UP), from)
	add_child(_key_light)
	_mask_light = OmniLight3D.new()
	_mask_light.name = "MaskKey"
	_mask_light.light_color = Color(1.0, 0.84, 0.56)
	_mask_light.light_energy = MASK_ENERGY
	_mask_light.light_specular = 0.8
	_mask_light.omni_range = 8.0
	_mask_light.omni_attenuation = 0.7
	_mask_light.shadow_enabled = false
	_mask_light.position = Vector3(0.6, 2.2, 4.6)
	_head.add_child(_mask_light)
	if low_graphics:
		return
	for side in 2:
		var gleam := OmniLight3D.new()
		gleam.name = "HandGleam%d" % side
		gleam.light_color = Color(1.0, 0.86, 0.6)
		gleam.light_energy = HAND_ENERGY
		gleam.light_specular = 0.9
		gleam.omni_range = 5.5
		gleam.omni_attenuation = 0.8
		gleam.shadow_enabled = false
		add_child(gleam)
		_hand_lights.append(gleam)

## Keep the hand gleams in front of the palms; fade every key light as the
## paper body flies apart so the confetti sunrise owns the victory.
func _step_lights() -> void:
	var k := 1.0 - shatter_progress()
	var phase_boost := 1.12 if _phase_two else 1.0
	if _key_light != null:
		_key_light.light_energy = KEY_ENERGY * phase_boost * k
	if _mask_light != null:
		_mask_light.light_energy = (MASK_ENERGY + eye_flare * 0.6) * k
	for side in _hand_lights.size():
		var gleam := _hand_lights[side]
		gleam.position = _hand_pos[side] + Vector3(0, 1.4, 3.4)
		var wind_up := claw_charge * 1.6 if side == claw_side else 0.0
		gleam.light_energy = (HAND_ENERGY + wind_up) * k
		gleam.visible = k > 0.01

func _make_burst(amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.92
	p.lifetime = 3.6
	p.local_coords = false
	# Small festival flakes that tumble and shrink away, so none of them
	# reaches the camera as an oversized square.
	var quad := QuadMesh.new()
	quad.size = Vector2(0.15, 0.1)
	quad.material = Meshes.flake(true)
	p.mesh = quad
	p.direction = Vector3(0, 0.45, -1).normalized()
	p.spread = 60.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 16.0
	p.gravity = Vector3(0, -3.0, 0)
	p.damping_min = 3.5
	p.damping_max = 5.5
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	p.scale_amount_curve = Meshes.fade_curve()
	p.color_initial_ramp = Meshes.festival_gradient()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## A sculpted gauntlet whose finger segments are hinged nodes: each keeps its
## authored rest bend and curls about its own X axis (toward the palm, +Z).
func _build_hand(side: int) -> void:
	var hand := Node3D.new()
	hand.name = "RightHand" if side == RIGHT else "LeftHand"
	add_child(hand)
	_hands.append(hand)
	var art := _adopt(HAND_R_SCENE if side == RIGHT else HAND_L_SCENE, hand, "Gauntlet")
	var joints: Array = []
	for finger in ["Index", "Middle", "Ring", "Pinky"]:
		for k in 3:
			var node := _part(art, "%s_%d" % [finger, k + 1])
			if node != null:
				joints.append({"node": node, "rest": node.basis, "k": 0.75 if k == 0 else 1.0})
	for k in 3:
		var thumb := _part(art, "Thumb_%d" % (k + 1))
		if thumb != null:
			joints.append({"node": thumb, "rest": thumb.basis, "k": 0.25 if k == 0 else 0.6})
	_finger_joints[side] = joints

## Both arms share the sculpted meshes and the rig's animated materials.
func _build_sleeve(side: int) -> void:
	var sleeve := _sleeve_art if side == RIGHT else _sleeve_art.duplicate() as MeshInstance3D
	var cuff := _cuff_art if side == RIGHT else _cuff_art.duplicate() as MeshInstance3D
	if side == RIGHT:
		sleeve.reparent(self, false)
		cuff.reparent(self, false)
	else:
		add_child(sleeve)
		add_child(cuff)
	sleeve.name = "Sleeve%d" % side
	cuff.name = "Cuff%d" % side
	_sleeves.append(sleeve)
	_cuffs.append(cuff)
