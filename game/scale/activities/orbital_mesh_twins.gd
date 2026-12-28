extends RefCounted
## Keep the player's flight, launch tube and two receivers on independent
## camera-facing planes so bright trails never paint over the comet.
const Trials = preload("res://game/scale/orrery_trials.gd")
const ART = preload("res://assets/props/minigames/orbital_twins.glb")
const HONEY := Color("ffbc60")
const TURQUOISE := Color("63fff3")
const CHIME := 0.72
# These curtains only extend outside the flight limits. The base of the
# moving light stays pinned to the engraved boundary on the scope.
const STREAM := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform float clock;
uniform float danger;
void fragment() {
	float x = UV.x * 21.0;
	float y = 1.0 - UV.y;
	float wave = sin(x * 2.0 + clock) * 0.045 + sin(x * 0.8 - clock * 0.4) * 0.086;
	float curtain = 0.49 + 0.34 * sin(4.0 * x + sin(12.0 * x) + clock);
	float silk = 0.5 + 0.5 * cos(60.0 * x + 1.7 * y + clock * 1.6);
	float edge = exp(-14.0 * abs(y - 0.23 - wave));
	float light = exp(-y * 5.0) * (0.42 + 0.61 * curtain + 0.18 * silk) + edge * 0.32;
	vec3 hue = mix(vec3(0.42, 0.14, 1.0), vec3(0.08, 0.89, 1.0), curtain);
	hue = mix(hue, vec3(1.0, 0.11, 0.03), danger);
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(hue) : hue;
	ALPHA = light * smoothstep(0.0, 0.09, min(UV.x, 1.0 - UV.x)) * (0.52 + danger * 0.39);
}
"""

var _ribbons: Array[ShaderMaterial] = []
var _cores: Array[Node3D] = []
var _inner: Array[Node3D] = []
var _outer: Array[Node3D] = []
var _turret: Node3D
var _comet: Node3D
var _plume: ShaderMaterial
var _flash: ShaderMaterial
var _launch_time := -INF
var _airborne := false
var _frames: Array[Node3D] = []
var _dials: Array[Node3D] = []
var _pulses: Array[MeshInstance3D] = []
var _halos: Array[ShaderMaterial] = []
var _struck := Vector2(-INF, -INF)
var _score := 0
var _quiet := false
var _path: MultiMeshInstance3D


func setup(view, trial: Trials) -> void:
	_quiet = view._quiet
	var rig := ART.instantiate() as Node3D
	view.add_child(rig)
	for part in rig.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# The camera is at the stage origin. Scaling all three coordinates together
	# preserves the shot's projection. Dots sit behind Flight and ahead of Aim,
	# Gates and both tilted orbits, even on a grazing or returning trajectory.
	_path = view.get_node("Trajectory")
	_path.scale = Vector3.ONE * 0.825
	_turret = rig.get_node("Aim/LauncherTurret")
	_comet = rig.get_node("Flight/Comet")
	_turret.position = _at(Trials.LAUNCH)
	(rig.get_node("Mount/LauncherPedestal") as Node3D).position = _turret.position
	_plume = view.glow(_comet, Vector3(-0.08, 0, 0), 1.28, TURQUOISE, 0.15, 0.82)
	_flash = view.glow(_turret, Vector3(0.20, 0, 0.03), 1.56, TURQUOISE, 0.45, 0.0)

	if not view._low:
		var shader := Shader.new()
		shader.code = STREAM
		var light := QuadMesh.new()
		light.size = Vector2(12.9, 0.91)
		for side: float in [-1.0, 1.0]:
			var silk := ShaderMaterial.new()
			silk.shader = shader
			_ribbons.append(silk)
			var y := (Trials.FLIGHT_LIMIT + light.size.y * 0.5) * side
			var veil: MeshInstance3D = view.solid(rig, light, Vector3(0, y, -11.0), silk)
			veil.rotation.z = PI if side < 0.0 else 0.0

	for i in 2:
		var star := "Blue" if i == 0 else "Amber"
		_cores.append(rig.get_node(star + "Star"))
		_inner.append(rig.get_node(star + "Equator"))
		_outer.append(rig.get_node(star + "Meridian"))
		var at := _at(Trials.STARS[i])
		_cores[i].position = at
		_inner[i].position = at
		_outer[i].position = at
		var dye := Color("68c5ff") if i == 0 else HONEY
		view.glow(rig, at, 6.9 * Trials.RADII[i], dye, 0.32, 0.7)

		var gate := "Gates/Upper" if i == 0 else "Gates/Lower"
		_frames.append(rig.get_node(gate + "Beacon"))
		_dials.append(rig.get_node(gate + "Dial"))
		_pulses.append(rig.get_node(gate + "Pulse"))
		var flash := StandardMaterial3D.new()
		flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_pulses[i].material_override = flash
		_halos.append(view.glow(_frames[i], Vector3.ZERO, 2.4, HONEY, 0.0, 0.38))
		# The imported aperture is 0.52 m. Keep the bright inner lip at
		# the simulation's capture radius after resizing both receivers.
		var aperture := Trials.GATE_RADIUS / 0.52
		for part: Node3D in [_frames[i], _dials[i]]:
			part.scale = Vector3(aperture, aperture, 1.0)
	_score = trial.score
	present(trial, view._watch)


func _at(point: Vector2) -> Vector3:
	return Vector3(point.x, point.y, -11.0)


func present(trial: Trials, clock: float) -> void:
	var flying := trial.flight >= 0.0
	if flying and not _airborne:
		_launch_time = clock
	_airborne = flying
	var kick := 0.0 if _quiet else 1.0 - smoothstep(0.0, 0.28, clock - _launch_time)
	var angle := atan2(0.9, Trials.FORWARD)
	_turret.rotation.z = angle
	_turret.position = _at(Trials.LAUNCH - Vector2.from_angle(angle) * 0.15 * kick)
	_flash.set_shader_parameter(&"gain", 1.32 * kick)
	_comet.position = _at(trial.comet)
	_comet.rotation.z = deg_to_rad(trial.degrees) if flying or trial.won else angle
	var strike := trial.retry_left > 0.0 and not trial.hit
	var tint := TURQUOISE if trial.thrust or not flying else HONEY
	_plume.set_shader_parameter(&"tint", Color("ff5241") if strike else tint)
	_plume.set_shader_parameter(&"gain", 1.56 if strike else (1.05 if trial.thrust else 0.74))
	_path.visible = not trial.won
	for i in _ribbons.size():
		var altitude := trial.comet.y * (-1 if i == 0 else 1)
		var danger := smoothstep(Trials.FLIGHT_LIMIT - 0.72, Trials.FLIGHT_LIMIT, altitude)
		_ribbons[i].set_shader_parameter(&"clock", clock)
		_ribbons[i].set_shader_parameter(&"danger", danger)
	while _score < trial.score:
		_struck[_score] = clock
		_score += 1
	for i in 2:
		_orbit(i, clock)
		_beacon(i, trial, clock)


func _orbit(i: int, clock: float) -> void:
	var t := clock if i == 0 else -clock * 1.13
	var roll := 0.32 if i == 0 else -0.45
	var axis := Basis(Vector3.BACK, roll)
	_cores[i].basis = axis * Basis(Vector3.UP, t * 0.09)
	# Precess the two concentric shells independently. Spin in local XY last
	# so the engraved divisions travel around the rims without sweeping the core.
	var inner := axis * Basis(Vector3.RIGHT, 1.25 + 0.065 * sin(t * 0.53))
	var outer := axis * Basis(Vector3.RIGHT, 1.12 - 0.08 * sin(t * 0.39))
	_inner[i].basis = inner * Basis(Vector3.BACK, t * 0.27)
	_outer[i].basis = outer * Basis(Vector3.BACK, -t * 0.18)


func _beacon(i: int, trial: Trials, clock: float) -> void:
	var age := clock - _struck[i]
	var active := i == trial.score
	var ringing := not _quiet and age < CHIME
	var lit := i < trial.score
	var shown := active or ringing or (lit and trial.won and i == 1)
	_frames[i].visible = shown
	_dials[i].visible = shown
	_pulses[i].visible = ringing
	if not shown:
		return
	if active:
		var at := _at(trial.target)
		_frames[i].position = at
		_dials[i].position = at
		_pulses[i].position = at
	var strength := 0.0
	var swing := 0.0
	if ringing:
		var progress := age / CHIME
		strength = (1.0 - progress) * (1.0 - progress)
		swing = 0.32 * sin(TAU * progress) * strength
		var size := Trials.GATE_RADIUS / 0.52 + 0.48 * (1.0 - strength)
		_pulses[i].scale = Vector3(size, size, 1.0)
		var flash := _pulses[i].material_override as StandardMaterial3D
		flash.albedo_color = Color(TURQUOISE, strength)
	_dials[i].rotation.z = clock * 0.47 + swing
	_halos[i].set_shader_parameter(&"tint", TURQUOISE if lit else HONEY)
	_halos[i].set_shader_parameter(&"gain", (0.64 if lit else 0.38) + 1.15 * strength)
