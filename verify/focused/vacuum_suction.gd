extends SceneTree

const ToolAnimation = preload("res://game/tool_animation.gd")
const PaperView = preload("res://game/paper_view.gd")
const Field = preload("res://game/paper_field.gd")
const Ledger = preload("res://game/ledger.gd")
const Bank = preload("res://game/buried/campaign_bank.gd")
const EQUIPPED = preload("res://assets/props/lobby-vac-equipped.glb")
const GRIP = preload("res://assets/props/vacuum-grip.glb")
const DISPLAY = preload("res://assets/props/lobby-vac.glb")
const DT := 1.0 / 60.0

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var camera := Camera3D.new()
	camera.fov = 77.0
	root.size = Vector2i(1280, 720)
	root.add_child(camera)
	var hand := Node3D.new()
	var vacuum := Node3D.new()
	camera.add_child(hand)
	camera.add_child(vacuum)
	var model := EQUIPPED.instantiate() as Node3D
	vacuum.add_child(model)
	model.position = Vector3(0.45, -0.64, -1.04)
	model.rotation = Vector3(-0.13, 0.35, -0.10)
	model.scale = Vector3.ONE * 0.74
	var grip := GRIP.instantiate() as Node3D
	model.add_child(grip)
	var head := model.get_node("Nozzle") as MeshInstance3D
	var body := model.get_node("Canister") as MeshInstance3D
	var hose := model.get_node("Hose") as MeshInstance3D
	var display := DISPLAY.instantiate()
	check(display.find_child("Hose") == null, "display has no animated hose")
	display.free()
	check(hose.get_blend_shape_count() == 2 and hose.mesh.get_blend_shape_name(0) == &"SuctionMid"
		and hose.mesh.get_blend_shape_name(1) == &"Suction", "imported hose has the midpoint and full suction shapes")
	var animation := ToolAnimation.new(hand, vacuum, model.transform * head.position, model)
	check_front_edge(head, animation.intake)
	var resting_head := head.transform
	var resting_screen := camera.unproject_position(head.global_position)
	var resting_grip := grip.global_transform
	var resting_body := body.global_transform
	check_socket(hose, model, head, Vector3(-0.085, 0.194, -0.302), true)
	check_socket(hose, model, body, Vector3(-0.128, 0.522, 0.149), false)
	# Run through a whole press and release with no collection callback.
	var weights: Array[float] = []
	var normal_vertices := 0
	for tick in range(108):
		animation.set_suction_active(tick >= 12 and tick < 54)
		animation.animate_sweep(DT, 0.0, 0.0)
		animation.animate_airflow(DT, camera.global_position, false)
		weights.append(hose.get_blend_shape_value(0) * 0.5 + hose.get_blend_shape_value(1))
		check(hose.get_blend_shape_value(0) + hose.get_blend_shape_value(1) <= 1.000001,
			"blend weights describe a position between authored shapes")
		var at := resting_head.origin + animation.nozzle_draw * weights[-1]
		check(head.position.is_equal_approx(at), "head and hose use the same pose at tick %d" % tick)
		if tick == 53:
			normal_vertices = airflow_vertices(animation)
			check(animation.airflow.visible and animation.airflow.strength == 1.0
				and normal_vertices > 0, "held suction draws wind over a clean floor")
			var held_screen := camera.unproject_position(head.global_position)
			check(head.global_position.y > (model.global_transform * resting_head.origin).y + 0.08, "held intake rises in camera space")
			check(held_screen.x < resting_screen.x - 20.0 and held_screen.y < resting_screen.y - 20.0,
				"held intake moves toward the centered aim ring")
			check(head.basis == resting_head.basis, "head moves without changing width or orientation")
			print("Intake projection at 1280 × 720: %s -> %s" % [resting_screen, held_screen])
		if tick == 59:
			check(animation.airflow.visible and animation.airflow.strength < 0.5,
				"wind trails its current motion and fades on release")
	check(weights[13] > 0.10 and weights[53] > 0.99, "holding on clean floor reaches full suction")
	check(weights[55] < weights[53] and weights[55] > 0.1, "release eases out")
	check(weights[-1] == 0.0 and head.transform == resting_head, "released head and hose settle exactly to rest")
	check(grip.global_transform == resting_grip and body.global_transform == resting_body, "stationary suction keeps the grip and canister seated")
	check(not animation.airflow.visible and animation.airflow.strength == 0.0, "released tool stops drawing wind")

	animation.set_suction_active(true)
	for tick in range(18):
		animation.show_low_graphics(0.0, 0.0, 0.0, DT)
		animation.animate_airflow(DT, camera.global_position, true)
	check(hose.get_blend_shape_value(1) > 0.9 and vacuum.transform == Transform3D.IDENTITY,
		"low graphics retains the nozzle and hose motion")
	var low_vertices := airflow_vertices(animation)
	check(low_vertices > 0 and low_vertices * 2 <= normal_vertices, "Low keeps wind with half the wisps")
	animation.set_suction_active(false)
	animation.show_low_graphics(0.0, 0.0, 0.0, 1.0 / 60.0)
	check(hose.get_blend_shape_value(1) < 1.0, "low graphics releases under a suction lock")
	animation.set_suction_active(true)
	animation.reset(0.0)
	animation.animate_sweep(1.0 / 60.0, 0.0, 0.0)
	check(hose.get_blend_shape_value(0) == 0.0 and hose.get_blend_shape_value(1) == 0.0
		and head.transform == resting_head and not animation.airflow.visible, "reset clears held suction and restores rest")
	check_intake_paper(animation)
	check_intake_cap(animation.intake)

	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--poses="):
			var trace := FileAccess.open(argument.trim_prefix("--poses="), FileAccess.WRITE)
			if trace != null:
				trace.store_string(JSON.stringify(weights))
				trace.close()
			else:
				check(false, "write motion trace")
	print("FOCUSED vacuum suction %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures else 0)

func airflow_vertices(animation: ToolAnimation) -> int:
	var mesh: Mesh = animation.airflow.mesh
	check(mesh.get_surface_count() == 1, "wind wisps share one surface")
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() if mesh.get_surface_count() == 1 else 0

func check_front_edge(head: MeshInstance3D, socket: Node3D) -> void:
	var left := 0.0
	var right := 0.0
	var corners := INF
	for surface in head.mesh.get_surface_count():
		var vertices: PackedVector3Array = head.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			if is_equal_approx(vertex.z, socket.position.z) and vertex.y > 0.012:
				left = minf(left, vertex.x)
				right = maxf(right, vertex.x)
			if absf(vertex.x) > 0.287:
				corners = minf(corners, vertex.z)
	check(socket.get_parent() == head and left < -0.269 and right > 0.269,
		"the intake is centered on the straight leading plane that spans the head")
	check(corners > socket.position.z + 0.003, "the outer corners roll away from the leading plane")

func check_intake_paper(animation: ToolAnimation) -> void:
	var ledger := Ledger.new()
	ledger.setup(4819, "")
	ledger.levels = {"vacuum": 1, "speed": 3, "width": 3}
	var view := PaperView.new()
	root.add_child(view)
	var field = ledger.fields[0]
	view.setup(field, false)
	var target := Vector2(2.5, 1.0)
	for low in [false, true]:
		view.low = low
		var ids := ledger.take(target)
		check(ids.size() == 15, "the upgraded vacuum fills its normal floor batch")
		view.picked(ids, target, {}, true)
		view.animate(DT, animation.intake)
		check(view.intake_flights == ids.size() and view.effects.visible_instance_count == ids.size(),
			"every confirmed floor ID has a flight in %s" % ("Low" if low else "Normal"))
		for fly in view.flies:
			var point: Vector2 = field.points[fly.id]
			var y: float = PaperView.FLOOR_HEIGHT + field.heights[fly.id] + (fly.id % 7) * 0.001
			check(fly.id in ids and fly.intake_origin.is_equal_approx(Vector3(point.x, y, point.y)),
				"the flight begins at its resting scrap")
		view.animate(0.45, animation.intake)
		check(view.intake_flights == 0 and view.effects.visible_instance_count == 0, "floor flights drain into the opening")
	check(ledger.take(Vector2(100.0, 100.0)).is_empty() and view.flies.is_empty(), "a missed sample contributes no paper")
	view.free()

	ledger.room = 1
	view = PaperView.new()
	root.add_child(view)
	field = ledger.fields[1]
	view.setup(field, false, ledger.loose_exclusion())
	var eye := Vector3(Bank.APPROACH.x, 1.64, Bank.APPROACH.y)
	var hit := ledger.bank.aim(eye, Vector3(0.0, tan(deg_to_rad(30.0)), -1.0), 3.8)
	var bank_ids := ledger.take_bank([hit])
	check(bank_ids == PackedInt32Array([hit.id]), "the bank confirms the exposed high hit")
	if bank_ids.is_empty():
		view.free()
		return
	var after := field.alive.duplicate() as PackedByteArray
	var wallet := Vector4i(ledger.bag, ledger.pending, ledger.cash, ledger.revision)
	view.picked(bank_ids, Vector2.ZERO, {hit.id: hit.position}, true)
	var fly := view.flies[0]
	var socket := animation.intake
	var launch := view.intake_pose(fly, socket.global_transform)
	check(launch.origin.is_equal_approx(hit.position), "bank flight launches at the exposed face impact")
	fly.time = float(fly.duration) - 0.003
	var first := view.intake_pose(fly, socket.global_transform)
	animation.vacuum.position += Vector3(0.50, 0.10, -0.20)
	var moved := view.intake_pose(fly, socket.global_transform)
	check(first.origin.distance_to(moved.origin) > 0.50 and moved.origin.distance_to(socket.global_position) < 0.14
		and moved.basis.x.length() < launch.basis.x.length() * 0.01,
		"the shrinking paper tracks the moved socket until it enters the slot")
	animation.vacuum.transform = animation.vacuum_rest
	view.animate(DT, socket)
	check(view.flies.is_empty() and after == field.alive and wallet == Vector4i(ledger.bag, ledger.pending, ledger.cash, ledger.revision),
		"finishing the effect has no further effect on the committed IDs or wallet")
	view.free()

func check_intake_cap(socket: Node3D) -> void:
	var field := Field.new()
	field.setup(0, 4819, 50_000)
	var view := PaperView.new()
	root.add_child(view)
	view.setup(field, true)
	var nodes := view.get_child_count()
	var count := PaperView.EFFECT_LIMIT + 64
	var ids := field.remove(PackedInt32Array(range(count)), count)
	view.picked(ids, Vector2.ZERO, {}, true)
	view.animate(DT, socket)
	check(ids.size() == count and view.intake_flights == PaperView.EFFECT_LIMIT
		and view.effects.visible_instance_count == PaperView.EFFECT_LIMIT,
		"a 50k field with overflowing pickup effects respects the 256-piece cap")
	check(view.get_child_count() == nodes and field.left == 50_000 - count and field.alive[count] == 1,
		"overflow uses the same mesh and only the confirmed IDs disappear")
	view.cancel_intake()
	check(view.flies.is_empty() and view.intake_flights == 0 and view.effects.visible_instance_count == 0,
		"hiding the equipped tool clears its flights without replay on resume")
	var next := field.remove(PackedInt32Array([count]), 1)
	view.picked(next, Vector2.ZERO, {}, true)
	view.animate(DT, socket)
	check(view.effects.visible_instance_count == 1, "the full batch releases its slots for the next pickup")
	view.free()

func check_socket(hose: MeshInstance3D, model: Node3D, socket_part: Node3D, center: Vector3, moves: bool) -> void:
	var base: PackedVector3Array = hose.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var shapes := (hose.mesh as ArrayMesh).surface_get_blend_shape_arrays(0)
	var mid: PackedVector3Array = shapes[0][Mesh.ARRAY_VERTEX]
	var drawn: PackedVector3Array = shapes[1][Mesh.ARRAY_VERTEX]
	var socket_in_part := socket_part.to_local(model.to_global(center))
	var draw := (socket_part.get_node("SuctionPose") as Node3D).position if moves else Vector3.ZERO
	var mid_center := model.to_local(socket_part.to_global(socket_in_part + draw * 0.5))
	var drawn_center := model.to_local(socket_part.to_global(socket_in_part + draw))
	var end_ring_vertices := 0
	for index in base.size():
		if absf(base[index].distance_to(center) - 0.056) > 0.00001:
			continue
		end_ring_vertices += 1
		var offset := base[index] - center
		check((mid[index] - offset).distance_to(mid_center) < 0.005
			and (drawn[index] - offset).distance_to(drawn_center) < 0.005, "end ring stays inside its rigid coupling")
	check(end_ring_vertices == 10, "find all ten vertices of the socket ring")

func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
