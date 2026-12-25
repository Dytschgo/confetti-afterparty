extends Node3D
## Standalone art study. No ledger, save directory, audio or campaign.
const Drift = preload("res://game/buried/drift.gd")
const View = preload("res://game/buried/drift_view.gd")
const Venue = preload("res://game/venue.gd")
const ToolAnimation = preload("res://game/tool_animation.gd")
var drift := Drift.new()
var view := View.new()
var eye := Camera3D.new()
var animation: ToolAnimation
var low := false
var counter := Label.new()
var cooldown := 0.0

func _ready() -> void:
	var run_seed := 4819
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			run_seed = int(arg.trim_prefix("--seed="))
	var dense_edge := OS.get_cmdline_user_args().has("--dense-edge")
	var spacing := Drift.EDGE_PITCH if dense_edge else Drift.PITCH_15X
	if not drift.setup(run_seed, spacing):
		push_error("Invalid drift recipe")
		get_tree().quit(1)
		return
	var room := Venue.new()
	add_child(room)
	room.build(1)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-1.1, -0.6, 0)
	add_child(light)
	eye.position = Vector3(0, 1.64, 6)
	eye.rotation.x = -0.14
	eye.fov = 77
	add_child(eye)
	var vacuum := Node3D.new()
	eye.add_child(vacuum)
	var tool := preload("res://assets/props/lobby-vac-equipped.glb").instantiate() as Node3D
	vacuum.add_child(tool)
	tool.position = Vector3(0.45, -0.64, -1.04)
	tool.rotation = Vector3(-0.13, 0.35, -0.10)
	tool.scale = Vector3.ONE * 0.74
	tool.add_child(preload("res://assets/props/vacuum-grip.glb").instantiate())
	var nozzle := tool.get_node("Nozzle") as Node3D
	var hand_anchor := Node3D.new()
	eye.add_child(hand_anchor)
	animation = ToolAnimation.new(hand_anchor, vacuum, tool.transform * nozzle.position, tool)
	low = OS.get_cmdline_user_args().has("--low")
	view.setup(drift, get_world_3d().scenario, low)
	var hud := CanvasLayer.new()
	add_child(hud)
	hud.add_child(counter)
	counter.position = Vector2(20, 16)
	var dot := ColorRect.new()
	hud.add_child(dot)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.offset_left = -2
	dot.offset_top = -2
	dot.offset_right = 2
	dot.offset_bottom = 2
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("Natural drift ready: ", drift.initial_count, " pieces, seed ", run_seed,
		", pitch mm ", roundi(drift.pitch.x * 1000))

func _exit_tree() -> void:
	view.release()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if event.keycode == KEY_R:
			get_tree().reload_current_scene()
	if event is InputEventMouseButton and event.pressed and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		eye.rotation.y -= event.relative.x * 0.002
		eye.rotation.x = clampf(eye.rotation.x - event.relative.y * 0.002, -1.5, 1.1)

func _physics_process(delta: float) -> void:
	var suction := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var strafe := 0.0
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var wish := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
		var step := wish.normalized().rotated(-eye.rotation.y) * delta * 2.7
		strafe = wish.normalized().x
		var p := Vector2(eye.position.x, eye.position.z)
		for part in [Vector2(step.x, 0), Vector2(0, step.y)]:
			var next: Vector2 = p + part
			if absf(next.x) < 6 and absf(next.y - 2) < 5 and drift.can_walk_axis(p, next, 0.28):
				p = next
		eye.position = Vector3(p.x, 1.64, p.y)
		cooldown = maxf(0, cooldown - delta)
		if cooldown <= 0 and suction:
			var ids := drift.pull(eye.position, -eye.basis.z)
			view.apply_pull(ids)
			cooldown = 0.05
	animation.set_suction_active(suction)
	animation.animate_sweep(delta, eye.rotation.y, strafe, low)
	animation.animate_airflow(delta, eye.global_position, low)
	view.animate(delta, animation.intake.global_position)
	counter.text = "%d / %d collected    ·    WASD move    Hold LMB vacuum    R reset    Esc release" % [
		drift.initial_count - drift.live_count - view.flying, drift.initial_count]
