extends SceneTree
## Check the rendered surfaces independently of the rig's contact points.
## Run headlessly after importing cleaner_avatar.glb.
const Fixture = preload("res://verify/focused/fixture.gd")
const Rig = preload("res://game/factory/boss/cleaner_rig.gd")
const Fight = preload("res://game/factory/boss/boss_scene.gd")
var t := Fixture.new("cleaner-motion")
var nick := Rig.new()
var surfaces := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	nick.low_graphics = true
	root.add_child(nick)
	nick.position = Vector3(3, 0.65, -4)
	nick.rotation.y = 0.65
	var weapon := Fight.CurtainCallScene.instantiate()
	nick.mount_weapon(weapon)
	weapon.set_process(false)
	t.check(nick._from_glb, "the Blender avatar is loaded")
	for part in nick._all_meshes(nick._avatar):
		var vertices := PackedVector3Array()
		for i in part.mesh.get_surface_count():
			vertices.append_array(part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX])
		surfaces[part] = vertices
	for fps in [30, 60, 120]:
		_measure(fps, "forward", Vector2.DOWN)
		_measure(fps, "back", Vector2.UP)
		_measure(fps, "gun right", Vector2.RIGHT)
		_measure(fps, "reduced", Vector2.LEFT)
		_measure(fps, "run", Vector2.DOWN, Fight.RUN_SPEED)
		_measure(fps, "strafe", Vector2.LEFT, Fight.STRAFE_SPEED)
		_measure(fps, "sprint", Vector2.DOWN, Fight.SPRINT_SPEED)
	nick.free()
	t.finish(self)


func _measure(fps: int, label: String, dir: Vector2, speed := 0.0) -> void:
	nick.reset_pose()
	nick.reduced_motion = label == "reduced"
	nick.gun_out = label == "gun right"
	nick.blade_out = not nick.gun_out
	nick.speed = speed
	nick.sprinting = label == "sprint"
	nick.move_local = dir
	var dt := 1.0 / fps
	for i in fps:
		nick.step(dt)
	if speed == 0.0:
		nick.play(Rig.ROLL, Fight.DODGE_TOTAL, dir, 0, Fight.DODGE_TIME)
	var low := INF
	var high := -INF
	var worst: StringName
	var inverted := false
	for i in ceili(fps * (Fight.DODGE_TOTAL if speed == 0.0 else 0.6)):
		nick.step(dt)
		inverted = inverted or nick._body.basis.y.y < -0.8
		var height := INF
		for part: MeshInstance3D in surfaces:
			if not part.is_visible_in_tree():
				continue
			var tr := part.global_transform
			var up := tr.basis.transposed().y
			var bottom := INF
			for point: Vector3 in surfaces[part]:
				bottom = minf(bottom, up.dot(point))
			height = minf(height, bottom + tr.origin.y - nick.global_position.y)
			if height < low:
				low = height
				worst = part.name
		high = maxf(high, height)
	t.check(low >= -0.005 and high < (0.08 if speed == 0.0 else 0.11),
		"%s at %d Hz, floor clearance %.3f to %.3f m, lowest %s" % [label, fps, low, high, worst])
	if speed == 0.0:
		t.check(inverted != nick.reduced_motion and nick._body.basis.is_equal_approx(Basis.IDENTITY),
			"%s at %d Hz respects reduced motion and finishes upright" % [label, fps])
