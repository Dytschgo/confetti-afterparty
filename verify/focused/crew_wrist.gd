extends SceneTree

const Tool = preload("res://game/tool_animation.gd")
var failed := false

func _initialize() -> void:
	var hand := preload("res://assets/props/crew-pickup.glb").instantiate() as Node3D
	var anchor := Node3D.new()
	var model := preload("res://assets/props/lobby-vac-equipped.glb").instantiate() as Node3D
	anchor.add_child(model)
	model.add_child(preload("res://assets/props/vacuum-grip.glb").instantiate())
	var tool := Tool.new(hand, anchor, model.get_node("Nozzle").position, model)
	check(tool.fingers != null and tool.sleeve != null, "Both authored hand morphs loaded")
	if not failed:
		check(tool.fingers.mesh.get_blend_shape_name(1) == &"Pinch", "Pinch channel")
		var cap := PackedVector3Array()
		for surface in range(tool.fingers.mesh.get_surface_count()):
			for v: Vector3 in tool.fingers.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				if v.z > -0.34:
					cap.append(v)
		check(cap.size() >= 24, "Sleeve end located")
		for reduced in [false, true]:
			for aim in [Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(-1, -1, -1), Vector3(1, -1, -1)]:
				tool.pickup(aim)
				for i in range(60):
					tool.animate_pickup(1.0 / 120, 0, reduced)
					for vertex in cap:
						var eye := hand.transform * vertex
						check(eye.y < eye.z * tan(deg_to_rad(77.0 / 2)), "Sleeve ends below camera")
		for low in [false, true]:
			tool.reset(0)
			tool.pickup(Vector3(0, 0, -1))
			var contact := Vector2.ZERO
			var previous := Vector2.ZERO
			for i in range(60):
				if low:
					tool.show_low_graphics(0, 0.03, 0.7, 1.0 / 60)
				else:
					tool.animate_pickup(1.0 / 60, 0)
				var spread := tool.fingers.get_blend_shape_value(0)
				var pinch := tool.fingers.get_blend_shape_value(1)
				check(spread + pinch <= 1.00001, "No overdriven finger pose")
				var tip: Vector3 = hand.transform * Tool.PICKUP_FINGERTIPS
				var screen := Vector2(tip.x, -tip.y) * (360.0 / (-tip.z * tan(deg_to_rad(38.5))))
				if i > 0:
					check(screen.distance_to(previous) < 26.0, "Continuous hand path at 60 Hz")
				previous = screen
				if i == 9:
					contact = screen
					check(screen.x > 40 and screen.x < 70, "Beside reticle during catch")
				if i == 17:
					check(screen.x - contact.x > (65.0 if low else 95.0), "Draw inward toward player")
					check(contact.y - screen.y > (9.0 if low else 25.0), "Lift clears reach path")
				if i >= 12 and i <= 19:
					check(pinch > 0.99, "Hold through intake")
				if i == 5:
					check(spread > 0.9, "Reach opens fingers")
				if i == 12:
					check(pinch > 0.99, "Grasp holds at lift")
				if i > 27:
					check(hand.transform == tool.hand_rest and is_equal_approx(spread, 0.46) and pinch == 0.0, "Release settles")
		tool.set_suction_active(true)
		for i in range(20):
			tool.animate_sweep(1.0 / 60, 0, 1)
		check(tool.sleeve.get_blend_shape_value(0) > 0.5, "Sleeve follows load")
		tool.set_suction_active(false)
		for i in range(95):
			tool.animate_sweep(1.0 / 60, 0, 0)
		check(tool.sleeve.get_blend_shape_value(0) == 0 and anchor.transform == tool.vacuum_rest, "Grip settles")
		for mesh in [tool.fingers, tool.sleeve]:
			for weight in range(mesh.get_blend_shape_count()):
				var moved := 0
				for surface in range(mesh.mesh.get_surface_count()):
					var original: PackedVector3Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
					var offsets: PackedVector3Array = mesh.mesh.surface_get_blend_shape_arrays(surface)[weight][Mesh.ARRAY_VERTEX]
					for v in range(original.size()):
						var offset := offsets[v]
						if mesh.mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
							offset -= original[v]
						if offset.length() > 0.0001:
							moved += 1
							check(original[v].z > 0.299 if mesh == tool.sleeve else original[v].z < -0.74, "Contact points stay seated")
				check(moved > 40, "Authored pose deforms real vertices")
	hand.free()
	anchor.free()
	if not failed:
		print("CREW WRIST PASS")
	quit(1 if failed else 0)

func check(ok: bool, detail: String) -> void:
	if not ok and not failed:
		failed = true
		push_error(detail)
