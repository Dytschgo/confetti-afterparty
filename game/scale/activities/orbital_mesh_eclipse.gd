extends RefCounted
## Eclipse-only presentation. Call setup(view, game) after Stage.setup(), then
## present(game) after Stage.present(). The stage still moves the two carriers
## and controls their eclipse halos, sky and reduced-motion clock.
const Trials = preload("res://game/scale/orrery_trials.gd")
const ART = preload("res://assets/props/minigames/orbital_eclipse.glb")
const RADII := Vector2(2.86, 2.48)
const LOCK_TOLERANCE := 0.14 # Match Trials.locked() for each individual jewel.

var _rings: Array[Node3D] = []
var _locks: Array[Node3D] = []
var _gems: Array[StandardMaterial3D] = []
var _lights: Array[ShaderMaterial] = []
var _flare: MeshInstance3D
var _pulse: StandardMaterial3D
var _flare_light: ShaderMaterial


func setup(view, trial: Trials) -> void:
	var rig := ART.instantiate() as Node3D
	view.add_child(rig)
	for part in rig.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_replace_globe(view._sun, rig.get_node("SunDisc"))
	_replace_globe(view._moon, rig.get_node("MoonDisc"))

	# Q/E operates x (outer), Z/X operates y (inner). Both pivots are at the
	# dial axis, with the pointer geometry already offset in mesh space.
	for i in 2:
		var label := "Outer" if i == 0 else "Inner"
		var ring := rig.get_node(label + "Ring") as Node3D
		var target := rig.get_node(label + "Lock") as Node3D
		var jewel := target.get_node(label + "Gem") as MeshInstance3D
		var paint := _tint(jewel)
		_rings.append(ring)
		_locks.append(target)
		_gems.append(paint)
		var at := Vector3(RADII[i] + 0.13, 0, 0.012)
		_lights.append(view.glow(target, at, 0.68, Color("63fff3"), 0.22, 0.0))

	_flare = rig.get_node("SolarFlare") as MeshInstance3D
	_pulse = _tint(_flare)
	_flare_light = view.glow(_flare, Vector3(0, 0, 0.05), 1.35, Color("ff723b"), 0.7, 0.9)
	present(trial)


func _tint(part: MeshInstance3D) -> StandardMaterial3D:
	# Each cue must be independently dimmable without editing a shared GLB material.
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	part.material_override = paint
	return paint


func _replace_globe(carrier: Node3D, disc: Node3D) -> void:
	# Keep the original glow quads. Other labs share the world's sphere meshes.
	for child in carrier.get_children():
		if child is MeshInstance3D and child.mesh is SphereMesh:
			child.hide()
	disc.reparent(carrier, false)
	disc.position = Vector3.ZERO


func present(trial: Trials) -> void:
	var targets := trial.ring_targets()
	for i in 2:
		var ring := _rings[i]
		var target := _locks[i]
		# Retain the GLB's separate Z planes, even at exact angular alignment.
		ring.position = Vector3(trial.sun.x, trial.sun.y, ring.position.z)
		target.position = Vector3(trial.sun.x, trial.sun.y, target.position.z)
		ring.rotation.z = trial.ring_angles[i]
		target.rotation.z = targets[i]
		var aligned := absf(angle_difference(trial.ring_angles[i], targets[i])) < LOCK_TOLERANCE
		_gems[i].albedo_color = Color.WHITE if aligned else Color("74e9d9")
		var gain := 1.25 + 0.65 * trial.exposure / Trials.EXPOSURE if aligned else 0.26
		_lights[i].set_shader_parameter(&"gain", gain)

	# A new score resets lock_time one tick before the trial recomputes its lane.
	_flare.visible = trial.flare_live and trial.lock_time > 0.0 and not trial.won
	if _flare.visible:
		_flare.position = Vector3(trial.flare.x, trial.flare.y, -7.1)
		# The bow always points down the lane, including at the zero crossing.
		_flare.rotation.z = Trials.FLARE_ANGLES[trial.score]
		var warning := trial.flare_phase < 0.0
		_pulse.albedo_color = Color("ffa464") if warning else Color.WHITE
		_flare_light.set_shader_parameter(&"gain", 0.45 if warning else 1.3)
