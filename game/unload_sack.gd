extends Node3D
## Cosmetic only. Original shift owns the cancellation and payout clocks.
const THROW := 0.68
# Draped cloth, rolled mouth, crimped collar, claim tag and braided drawstring,
# sculpted inside the envelope the flight path below was tuned to.
const MODEL := preload("res://assets/props/rebuild/campaign_unload_sack.glb")
var elapsed := -1.0
var launch := Vector3.ZERO
var slot := Vector3.ZERO
var lamp: StandardMaterial3D
var over_counter := false
var _observer: Camera3D

func setup(station: Node3D) -> void:
	var gauge := station.get_node("UnloadLamp") as MeshInstance3D
	lamp = gauge.get_active_material(0).duplicate()
	gauge.material_override = lamp
	slot = station.transform * Vector3(0,1.06,-0.18)
	_build_bag()

func _part(mesh: Mesh, tint: Color, at: Vector3, stretch: Vector3) -> void:
	var piece := MeshInstance3D.new()
	add_child(piece)
	piece.position = at
	piece.scale = stretch
	piece.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	if mesh is ArrayMesh:
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
	m.roughness = 0.58
	piece.material_override = m

func _build_bag() -> void:
	hide()
	var model := MODEL.instantiate()
	# Base, top, collar and ticket lead: they are the connected load bearers.
	for part: String in ["Base","Top","Collar","Ticket","Cord"]:
		var mesh := (model.find_child(part,true,false) as MeshInstance3D).mesh
		_part(mesh,Color.WHITE,Vector3.ZERO,Vector3.ONE)
	model.free()

func toss(camera: Camera3D) -> void:
	_release(camera,false)

func _release(camera: Camera3D, chute: bool) -> void:
	_observer = camera
	var frame := camera.global_transform
	if get_parent_node_3d():
		frame = get_parent_node_3d().global_transform.affine_inverse() * frame
	var toward := frame.origin.direction_to(slot)
	# Start in the left hand. If looking away, throw from the destination side
	# instead of crossing back through the eye on the way to the counter.
	if toward.dot(-frame.basis.z) >= 0.65:
		launch = frame * Vector3(-0.34,-0.31,-0.86)
	else:
		launch = frame.origin + toward * 0.84 + Vector3.DOWN * 0.24
	over_counter = not chute and frame.origin.z > slot.z-0.52
	if not over_counter:
		launch.z = minf(launch.z,slot.z-0.50)
	if over_counter:
		launch.y = maxf(launch.y,slot.y+0.64)
	elapsed = 0.0
	show()
	tick(0.0)

func tick(delta: float) -> bool:
	if elapsed < 0:
		return false
	elapsed += delta
	var t := clampf(elapsed/THROW,0,1)
	var squeeze := smoothstep(0.72,1,t)
	var lip := slot - Vector3(0,0,0.42)
	if over_counter:
		# Carry over the worktop from the sides or rear before feeding the slot.
		position = launch.lerp(lip+Vector3.UP*0.85,t/0.46) if t < 0.46 else (lip+Vector3.UP*0.85).lerp(lip,smoothstep(0.46,0.78,t))
	else:
		position = launch.lerp(lip,minf(t/0.78,1.0)) + Vector3.UP*0.16*sin(PI*minf(t/0.78,1.0))
	position = position.lerp(slot,squeeze)
	rotation = Vector3(-1.23*t,0.4*t,0.55*sin(TAU*t))
	# Close approaches and walking into a live throw must not fill the lens.
	var distance := _observer.global_position.distance_to(global_position) if is_instance_valid(_observer) else 1.0
	var clearance := smoothstep(0.20,0.84,distance)
	visible = clearance > 0.01
	scale = Vector3(1-0.36*squeeze,1-0.82*squeeze,1-0.74*squeeze) * (0.68 * maxf(0.01,clearance))
	lamp.emission_energy_multiplier = 0.75+3.0*sin(PI*squeeze)
	if t == 1:
		cancel()
		return true
	return false

func cancel() -> void:
	elapsed = -1
	lamp.emission_energy_multiplier = 0.75
	hide()
