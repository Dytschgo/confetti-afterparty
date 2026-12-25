extends Node3D
## Golden Star Pinball. The GLB and Trials share table-local XZ coordinates.
## Only the common table parent tilts. All moving parts use authored pivots.

const Props = preload("res://game/scale/activities/room_props.gd")
const CABINET = preload("res://assets/props/minigames/neon_pinball.glb")
const Trials = preload("res://game/scale/activities/neon/trials.gd")
const MouseKeys = preload("res://game/scale/activities/mouse_keys.gd")
const Controls = preload("res://game/controls.gd")

# Both the room and standalone stage have colour-only environment lighting.
# Reflect a pair of gallery strips in the ball, with a faint rotating seam.
const BALL_SHADER := """
shader_type spatial;
varying vec3 sphere;
void vertex() {
	sphere = normalize(VERTEX);
}
void fragment() {
	vec3 r = reflect(-VIEW, NORMAL);
	float h = r.y + 0.15 * r.x;
	float strip = 1.0 - smoothstep(0.035, 0.12, abs(h - 0.16));
	vec3 side = mix(vec3(0.14, 0.8, 1.0), vec3(1.0, 0.21, 0.52), r.x * 0.5 + 0.5);
	vec3 sky = mix(vec3(0.06, 0.105, 0.19), vec3(0.76, 0.92, 1.0), smoothstep(0.24, 0.6, h));
	sky += side * (1.0 - smoothstep(0.04, 0.22, abs(h + 0.42)));
	sky += vec3(1.0, 0.91, 0.78) * strip;
	sky += vec3(0.68, 0.94, 1.0) * pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0);
	float polish = 0.8 + 0.2 * smoothstep(0.0, 0.05, abs(sphere.y));
	ALBEDO = vec3(0.91, 0.96, 1.0);
	METALLIC = 0.94;
	ROUGHNESS = 0.11;
	EMISSION = sky * polish;
}
"""

var _stage
var _quiet := false
var _table := Node3D.new()
var _model: Node3D
var _ball: MeshInstance3D
var _trail_mm: MultiMesh
var _left_flip: Node3D
var _right_flip: Node3D
var _plunger_head: Node3D
var _plunger_spring: Node3D
var _seat_z: float
var _head_depth: float
var _bumper_caps: Array[Node3D] = []
var _bumper_mats: Array[StandardMaterial3D] = []
var _target_nodes: Array[Node3D] = []
var _target_mats: Array[StandardMaterial3D] = []
var _sling_mats: Array[StandardMaterial3D] = []
var _inlay_mats: Array[StandardMaterial3D] = []
var _cup_ring_mat: StandardMaterial3D
var _cup_shield: Node3D
var _cup_trophy: Node3D
var _one_way_gate: Node3D
var _cap_height: float
var _target_height: float


func _enter_tree() -> void:
	Controls.cross_triggers(true)


func _exit_tree() -> void:
	Controls.cross_triggers(false)


## Mouse: left / right click work the left / right flippers (held, like A / D);
## middle click is the plunger (hold and release, like Space).
func _input(event: InputEvent) -> void:
	MouseKeys.forward(self, event, {MOUSE_BUTTON_LEFT: KEY_A, MOUSE_BUTTON_RIGHT: KEY_D,
		MOUSE_BUTTON_MIDDLE: KEY_SPACE})


func setup(stage, trial: Trials, low: bool, reduced: bool) -> void:
	_stage = stage
	_quiet = reduced
	_table.rotation.x = 0.182 if stage.mapped else 0.14
	add_child(_table)
	# Leave the HUD clear above the crown and below the drain in both rooms.
	stage.camera.near = 0.85
	stage.aim_camera(_table.transform * Vector3(0.43, 17.0, 9.55),
		_table.transform * Vector3(0.43, 0.17, -0.15))
	if stage.mapped:
		_replace_attract(stage.live_room)
	_model = Props.place(_table, CABINET)
	_left_flip = _part("LeftFlipper")
	_right_flip = _part("RightFlipper")
	_plunger_head = _part("PlungerHead")
	_plunger_spring = _part("PlungerSpring")
	_seat_z = _part("PlungerSeat").position.z
	_head_depth = _plunger_spring.position.z - _plunger_head.position.z
	_one_way_gate = _part("ShooterGate")
	for i in 3:
		_bumper_caps.append(_part("BumperCap%d" % i))
		_bumper_mats.append(_lamp("BumperStar%d" % i))
	for i in 2:
		_target_nodes.append(_part("DropTarget%d" % i))
		_target_mats.append(_lamp("TargetStar%d" % i))
		_sling_mats.append(_lamp("SlingLight%d" % i))
	_cap_height = _bumper_caps[0].position.y
	_target_height = _target_nodes[0].position.y
	for i in 5:
		var lamp := _lamp("StarInlay%d" % i)
		_part("BackLamp%d" % i).material_override = lamp
		_inlay_mats.append(lamp)
	_cup_shield = _part("CupSeal")
	_cup_trophy = _part("GoldenStar")
	_cup_ring_mat = _lamp("CupLight")
	_ball = _part("ChromeBall")
	var silver := ShaderMaterial.new()
	silver.shader = Shader.new()
	silver.shader.code = BALL_SHADER
	_ball.material_override = silver
	if not reduced:
		_build_trail(7 if low else 14)
	present(trial, 0.0, 0.0)


func _replace_attract(room: Node3D) -> void:
	# The static batch includes the ramps and, on Low/reduced, the parked
	# mechanisms too. Hide its freestanding lettering for the same lifetime.
	var parts: Array[String] = ["StarPinball", "SilverBall", "PortFlipper",
		"StarboardFlipper", "Mushroom0", "Mushroom1", "Mushroom2"]
	for child in room.find_children("*", "Label3D", true, false):
		if (child as Label3D).text in ["PINBALL ARENA", "STAR PINBALL"]:
			parts.append(String(child.name))
	Props.mute_attract(self, room, parts)
	# The hall floor has a cut-out under the original, wider island.
	_stage.box(self, Vector3(8.86, 0.18, 14.05), Vector3(0, -2.35, 0),
		_stage.paint(_stage.DEEP))


func _part(title: String) -> MeshInstance3D:
	return _model.find_child(title, true, false) as MeshInstance3D


func _lamp(title: String) -> StandardMaterial3D:
	var mat: StandardMaterial3D = _stage.unique_paint(_stage.GOLD, true)
	_part(title).material_override = mat
	return mat


func _build_trail(count: int) -> void:
	_trail_mm = MultiMesh.new()
	_trail_mm.transform_format = MultiMesh.TRANSFORM_3D
	var dot := SphereMesh.new()
	dot.radius = Trials.BALL_R * 0.55
	dot.height = Trials.BALL_R * 1.10
	dot.radial_segments = 8
	dot.rings = 4
	_trail_mm.mesh = dot
	_trail_mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _trail_mm
	mmi.material_override = _stage.glow_mat(_stage.CYAN, 0.28)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_table.add_child(mmi)


func _roll_ball(trial: Trials) -> void:
	var next := Vector3(trial.ball_pos.x, Trials.BALL_R, trial.ball_pos.y)
	var travel := next - _ball.position
	if trial.ball_in_shooter and trial.ball_pos == Trials.SHOOTER_SPAWN:
		_ball.basis = Basis.IDENTITY
	elif not trial.failed and not trial.won and travel.length_squared() > 0.000001:
		# No-slip rolling in the parent frame, independent of frame rate or tilt.
		var axis := Vector3.UP.cross(travel).normalized()
		_ball.basis = _ball.basis.rotated(axis, travel.length() / Trials.BALL_R).orthonormalized()
	_ball.position = next
	_ball.visible = not trial.failed
	if not _trail_mm:
		return
	var count := 0
	if not (trial.ball_in_shooter or trial.failed or trial.won):
		# Sample zero is already occupied by the chrome ball.
		count = mini(_trail_mm.instance_count, maxi(0, trial.ball_trail.size() - 1))
		for i in count:
			var pt: Vector2 = trial.ball_trail[i + 1]
			var size := 0.9 * (1.0 - float(i) / _trail_mm.instance_count)
			_trail_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size),
				Vector3(pt.x, Trials.BALL_R, pt.y)))
	_trail_mm.visible_instance_count = count


func present(trial: Trials, clock: float, _delta: float) -> void:
	# Each paddle's local +X runs from axle centre to tip centre, including
	# the right paddle. The pins are stationary siblings of the rotating bats.
	_left_flip.rotation = Vector3(0, -trial.flipper_left, 0)
	_right_flip.rotation = Vector3(0, -trial.flipper_right, 0)
	# Follow actual shooter travel, including the first substep after release.
	# The spring mesh has unit axial length, with its origin on the striker.
	var face_z := Trials.SHOOTER_SPAWN.y + Trials.BALL_R
	if trial.ball_in_shooter:
		face_z = maxf(face_z, trial.ball_pos.y + Trials.BALL_R)
	_plunger_head.position.z = face_z
	_plunger_spring.position.z = face_z + _head_depth
	_plunger_spring.scale.z = _seat_z - _plunger_spring.position.z
	_one_way_gate.visible = not trial.ball_in_shooter
	_roll_ball(trial)

	for i in 3:
		var pulse := trial.bumper_bounce[i]
		var tint: Color = [_stage.CYAN, _stage.MAGENTA, _stage.GOLD][i]
		tint = _stage.GOLD if trial.stars_lit[i + 2] else tint.darkened(0.22)
		# Only the telescoping collar moves. The contact belt stays at ball height.
		_bumper_caps[i].position.y = _cap_height + (0.0 if _quiet else 0.078 * pulse)
		_bumper_mats[i].albedo_color = tint.lerp(_stage.IVORY, pulse * 0.82)
	for i in 2:
		var pulse := trial.target_bounce[i]
		var tint: Color = _stage.CYAN if i == 0 else _stage.MAGENTA
		tint = _stage.GOLD if trial.stars_lit[i] else tint.darkened(0.22)
		_target_nodes[i].position.y = _target_height - (0.0 if _quiet else 0.146 * pulse)
		_target_mats[i].albedo_color = tint.lerp(_stage.IVORY, pulse * 0.8)
		_sling_mats[i].albedo_color = _stage.MAGENTA.lerp(_stage.GOLD, trial.slingshot_glow[i])
	for i in 5:
		_inlay_mats[i].albedo_color = _stage.GOLD if trial.stars_lit[i] else Color("48597a")

	var cup_open := trial.pinball_cup_open()
	_cup_shield.visible = not cup_open
	_cup_trophy.visible = cup_open
	_cup_ring_mat.albedo_color = Color("755535").lerp(_stage.GOLD, trial.cup_glow)
	if cup_open:
		_cup_ring_mat.albedo_color = _stage.MINT if trial.won else _stage.GOLD
		# Bottom face stays above the captured ball's full diameter.
		_cup_trophy.position.y = 0.78 if trial.won else 0.59
		_cup_trophy.rotation.y = 0.0 if _quiet else clock * 1.35
