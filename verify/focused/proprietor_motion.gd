extends SceneTree
## Rehearse the duelist's footwork. Pass --out=<dir> on a renderer to inspect
## the mask, the recovery and the first few steps from the side.
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("proprietor-motion")
var b: Rig
var lens: Camera3D
var out := ""

func _initialize() -> void:
	_run.call_deferred()

func _shot(label: String, eye: Vector3, at: Vector3, fov := 42.0) -> void:
	if out.is_empty():
		return
	lens.fov = fov
	lens.look_at_from_position(b.global_position + eye, b.global_position + at)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))

func _run() -> void:
	out = Fixture.arg("out")
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
		lens = Camera3D.new()
		root.add_child(lens)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-42, 35, 0)
		sun.light_energy = 1.6
		root.add_child(sun)
		var floor_plane := MeshInstance3D.new()
		floor_plane.mesh = PlaneMesh.new()
		floor_plane.scale = Vector3(12, 1, 12)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.11, 0.08, 0.18)
		floor_plane.material_override = material
		root.add_child(floor_plane)
	for fps: int in [30, 60, 120]:
		b = Rig.new()
		b.look_target = Vector3(0, 1.6, 9.0)
		root.add_child(b)
		for i in fps:
			b.step(1.0 / fps)
		if fps == 60:
			var p := b.head_position()
			var case_bounds := (b._face_mesh as MeshInstance3D).get_aabb()
			t.check(case_bounds.position.z < -1.5 and case_bounds.end.z > 0.8, "the clock case and mask retain their depth")
			await _shot("front", p + Vector3(0, -1.8, 4.8), p)
			await _shot("side", p + Vector3(4.6, -0.25, 0.25), p)
			await _shot("back", p + Vector3(3, 0.35, -4.1), p)
			await _shot("idle", Vector3(-2.5, 1.7, 9), Vector3(0, 3.1, 0))
		await _walk(fps)
		_turn(fps)
		for kind: StringName in Rig.MOVES:
			await _sword(fps, kind)
		await _sword(fps, &"overhead", true)
		b.free()
	t.finish(self)


func _walk(fps: int) -> void:
	var dt := 1.0 / fps
	var steps := [0, 0]
	var sole := INF
	var both := 0
	var slide := 0.0
	var pitch := 0.0
	var sway := 0.0
	for i in 4 * fps:
		var was := [b._legs[0].foot_at, b._legs[1].foot_at]
		var k := [b._legs[0].k, b._legs[1].k]
		b.glide_velocity = Vector3(0, 0, 2.3)
		b.position.z += 2.3 * dt
		b.look_target = b.position + Vector3(0, 1.6, 9)
		b.step(dt)
		sway = maxf(sway, absf(b._body.position.x * Rig.SIZE))
		if b._legs[0].k >= 1.0 and b._legs[1].k >= 1.0:
			both += 1
		for side in 2:
			var leg := b._legs[side]
			var boot: Node3D = leg.boot
			pitch = maxf(pitch, absf(boot.rotation.x))
			# Toe and heel corners of the brass boot in polish_boss.py.
			sole = minf(sole, minf(boot.to_global(Vector3(0, -0.37, -0.5)).y, boot.to_global(Vector3(0, -0.35, 1.29)).y))
			if k[side] < 1.0 and leg.k >= 1.0:
				steps[side] += 1
			elif k[side] >= 1.0 and leg.k >= 1.0:
				slide = maxf(slide, was[side].distance_to(leg.foot_at))
		if fps == 60 and i in [30, 37, 44, 51, 58, 65]:
			await _shot("walk%d" % i, Vector3(-7.5, 1.6, 2.5), Vector3(0, 3.0, 0), 55)
	var planted := both / (4.0 * fps)
	t.check(steps[0] >= 5 and absi(steps[0] - steps[1]) <= 1 and planted > 0.1 and planted < 0.3,
		"%d Hz steps %s, %.1f%% on both feet" % [fps, steps, planted * 100.0])
	t.check(sole >= -0.002 and sole < 0.01 and slide < 0.001, "%d Hz sole clearance %.4f, plant drift %.5f m" % [fps, sole, slide])
	t.check(pitch > 0.15 and sway > 0.05, "%d Hz toe-off and weight transfer" % fps)
	b.glide_velocity = Vector3.ZERO


func _turn(fps: int) -> void:
	b.glide_velocity = Vector3.ZERO
	b.look_target = b._torso.to_global(b._head.position + Vector3(12, -6, -18))
	for i in fps:
		b.step(1.0 / fps)
	# The torso stands turned into guard. Cross the neck's centre line.
	b.look_target = b._torso.to_global(b._head.position + Vector3(-0.1, -6, -18))
	for i in fps / 2:
		b.step(1.0 / fps)
	t.check(b._head_yaw > 0.4, "%d Hz holds a shoulder through the blind spot" % fps)
	b.look_target = b._torso.to_global(b._head.position + Vector3(-12, -6, -18))
	for i in fps / 2:
		b.step(1.0 / fps)
	t.check(b._head_yaw < -0.4, "%d Hz tracks again once clear of the blind spot" % fps)


func _sword(fps: int, kind: StringName, close := false) -> void:
	var dt := 1.0 / fps
	b.look_target = Vector3(0, 1.6, 2.6 if close else 9.0)
	b.position = Vector3.ZERO
	b.rotation = Vector3.ZERO
	for i in 2 * fps:
		b.step(dt)
	b.tuck = 1.1 if close else 0.0
	b.start_move(kind, 0.42 if close else 0.0)
	var min_gap := INF
	var turn := 0.0
	while b.move_clock() < float(Rig.MOVES[kind].end):
		var last := b._hands[Rig.LEFT].quaternion
		var went := b.step_move(dt)
		b.position += b.global_basis.z.normalized() * float(went.advance)
		b.rotation.y += float(went.turn)
		b.step(dt)
		turn = maxf(turn, rad_to_deg(b._hands[Rig.LEFT].quaternion.angle_to(last)))
		var edge := b.blade_segment()
		var point := Geometry3D.get_closest_point_to_segment(b.head_position(), edge[0], edge[1])
		min_gap = minf(min_gap, point.distance_to(b.head_position()))
		var frame := roundi(b.move_time * 60)
		if fps == 60 and kind == &"leap" and frame in [48, 60, 65, 68]:
			await _shot("leap%d" % frame, Vector3(-5.2, 5, 3.3), Vector3(0, 4.2 + b._now.up, 0))
		if fps == 60 and close and frame in [11, 72, 92, 98]:
			await _shot("held%d" % frame, Vector3(-1.4, 2.6, 7.4), Vector3(0, 3.7, 0), 52.0)
	var name := "held overhead" if close else String(kind)
	t.check(min_gap >= 1.1, "%d Hz %s blade to mask centre %.2f m" % [fps, name, min_gap])
	if kind == &"overhead":
		t.check(turn * fps < 2100, "%d Hz %s grip change %.2f degrees at most in a frame" % [fps, name, turn])
	b.stop_move()
