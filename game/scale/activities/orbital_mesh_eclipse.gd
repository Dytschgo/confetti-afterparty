extends RefCounted
## Timing marks are drawn in the scope, above the approaching moon. Their
## projection uses the same radii and focal depths as the two imported dials.
const Trials = preload("res://game/scale/orrery_trials.gd")
const ART = preload("res://assets/props/minigames/orbital_eclipse.glb")
const RADII := Vector2(2.86, 2.48)
const DEPTHS := Vector2(8.485, 8.5)

var _rings: Array[Node3D] = []
var _locks: Array[Node3D] = []
var _enamel: Array[StandardMaterial3D] = []
var _lights: Array[ShaderMaterial] = []
var _corona: Node3D


func setup(view, trial: Trials) -> void:
	var rig := ART.instantiate() as Node3D
	view.add_child(rig)
	for part in rig.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_corona = rig.get_node("SunDisc/SolarCorona")
	_replace_globe(view._sun, rig.get_node("SunDisc"))
	_replace_globe(view._moon, rig.get_node("MoonDisc"))
	rig.get_node("SolarFlare").free()
	for i in 2:
		var label := "Outer" if i == 0 else "Inner"
		var ring := rig.get_node(label + "Ring") as MeshInstance3D
		var target := rig.get_node(label + "Lock") as Node3D
		# Hide the original tiny engraved hand underneath the sweeping needle.
		ring.get_node(label + "Pointer").hide()
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.vertex_color_use_as_albedo = true
		ring.material_override = paint
		_enamel.append(paint)
		_rings.append(ring)
		_locks.append(target)
		var at := Vector3(RADII[i] + 0.13, 0, 0.012)
		_lights.append(view.glow(target, at, 0.86, Color("63fff3"), 0.22, 0.0))
	present(trial)


func _replace_globe(carrier: Node3D, disc: Node3D) -> void:
	for child in carrier.get_children():
		if child is MeshInstance3D and child.mesh is SphereMesh:
			child.hide()
	disc.reparent(carrier, false)
	disc.position = Vector3.ZERO


func present(trial: Trials) -> void:
	var targets := trial.ring_targets()
	if not trial._slow:
		_corona.rotation.z = trial.age * 0.046
		_corona.scale = Vector3.ONE * (1.0 + trial.lock_pulse * 0.052)
	for i in 2:
		var ring := _rings[i]
		var target := _locks[i]
		var latched := trial.ring_aligned(i) or trial.won
		var active := trial.active_ring == i and not trial.won
		ring.position = Vector3(trial.sun.x, trial.sun.y, -DEPTHS[i])
		target.position = Vector3(trial.sun.x, trial.sun.y, target.position.z)
		ring.rotation.z = trial.ring_angles[i]
		target.rotation.z = targets[i]
		target.visible = latched or active
		_enamel[i].albedo_color = Color.WHITE if active or latched else Color("857c94")
		var gain := 1.36 if latched else (1.0 if active and trial.in_window() else 0.24)
		_lights[i].set_shader_parameter(&"gain", gain)
