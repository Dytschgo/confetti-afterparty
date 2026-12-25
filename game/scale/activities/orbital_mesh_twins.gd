extends RefCounted
## Twins presentation for orrery_space.gd. Keep the stage's Trajectory MultiMesh.
## setup(view, trial) runs after add_child(path), present(trial, _watch) before
## the path cache check. The stage clock already respects reduced motion.
const Trials = preload("res://game/scale/orrery_trials.gd")
const ART = preload("res://assets/props/minigames/orbital_twins.glb")
const HONEY := Color("ffbc60")
const TURQUOISE := Color("63fff3")
const CHIME := 0.72

var _cores: Array[Node3D] = []
var _inner: Array[Node3D] = []
var _outer: Array[Node3D] = []
var _turret: Node3D
var _comet: Node3D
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
	view.glow(_comet, Vector3.ZERO, 1.34, TURQUOISE, 0.0, 0.82)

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
	_score = trial.score
	present(trial, view._watch)


func _at(point: Vector2) -> Vector3:
	return Vector3(point.x, point.y, -11.0)


func present(trial: Trials, clock: float) -> void:
	_turret.rotation.z = deg_to_rad(trial.degrees)
	_comet.position = _at(trial.comet)
	_comet.rotation.z = _heading(trial)
	_path.visible = not trial.won
	# A predicted hit can change while aiming. Only actual score edges ring
	# the old target, even when Trials has already traced the next shot.
	while _score < trial.score:
		_struck[_score] = clock
		_score += 1
	for i in 2:
		_orbit(i, clock)
		_beacon(i, trial, clock)


func _heading(trial: Trials) -> float:
	if trial.flight < 0.0 and not trial.won:
		return _turret.rotation.z
	var points := trial.trajectory
	var last := points.size() - 1
	# A win resets flight to -1, leaving the stone at the last sample.
	var index := last if trial.won else clampi(floori(trial.flight), 0, last - 1)
	var a := points[mini(index + 1, last)] - points[maxi(0, index - 1)]
	if index == last:
		return a.angle()
	var b := points[mini(index + 2, last)] - points[index]
	return lerp_angle(a.angle(), b.angle(), trial.flight - index)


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
		var size := 1.0 + 0.48 * (1.0 - strength)
		_pulses[i].scale = Vector3(size, size, 1.0)
		var flash := _pulses[i].material_override as StandardMaterial3D
		flash.albedo_color = Color(TURQUOISE, strength)
	_dials[i].rotation.z = clock * 0.47 + swing
	_halos[i].set_shader_parameter(&"tint", TURQUOISE if lit else HONEY)
	_halos[i].set_shader_parameter(&"gain", (0.64 if lit else 0.38) + 1.15 * strength)
