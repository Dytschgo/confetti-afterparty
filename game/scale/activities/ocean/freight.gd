extends "res://game/scale/activities/ocean/stage.gd"
## The crane travels along Z. Its trolley runs along local X. The spreader
## and its four wires stay in yard space so the cargo can swing freely.
const YARD := preload("res://assets/props/minigames/ocean_freight.glb")
const DESK := preload("res://assets/props/rebuild/ocean_console_shell.glb")
const MouseKeys = preload("res://game/scale/activities/mouse_keys.gd")
const LEADS := [Vector3(-1.24, 0, -0.52), Vector3(-1.24, 0, 0.52),
	Vector3(1.24, 0, -0.52), Vector3(1.24, 0, 0.52)]
const VAN_START := -10.07
const VAN_RADIUS := 0.218
const DRUM_RADIUS := 0.248
const TROLLEY_RADIUS := 0.155
const BOGIE_RADIUS := 0.21
var _boxes: Array[Node3D] = []
var _lines: Array[Node3D] = []
var _bogies: Array[Node3D] = []
var _wheels: Array[Node3D] = []
var _axles: Array[Node3D] = []
var _bridge: Node3D
var _carriage: Node3D
var _spreader: Node3D
var _drum: Node3D
var _target: MeshInstance3D
var _plumb: MeshInstance3D
var _aligned: MeshInstance3D
var _crossing: MeshInstance3D
var _truck: Node3D
var _finish := 0.0

func build() -> void:
	# The terminal's attract crane, apron and stack occupy the basin in
	# mapped play. Isolate this camera without modifying the live room.
	camera.cull_mask = LAYER
	frame(Vector3(0, 15, 14.5), Vector3(0, 1.9, -0.38), 14.6 * scale.x, true)
	sea(-0.43)
	var yard := YARD.instantiate() as Node3D
	add_child(yard)
	for piece: MeshInstance3D in yard.find_children("*", "MeshInstance3D", true, false):
		piece.layers = LAYER
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bridge = yard.get_node("TravellingGantry")
	_carriage = _bridge.get_node("Trolley")
	_drum = _carriage.get_node("WinchDrum")
	_spreader = yard.get_node("Spreader")
	_truck = yard.get_node("HarbourVan")
	for i in 2:
		_bogies.append(_bridge.get_node("Bogie%d" % i))
		_wheels.append(_carriage.get_node("TrolleyAxle%d" % i))
		_axles.append(_truck.get_node("VanAxle%d" % i))
	for i in LEADS.size():
		_lines.append(yard.get_node("Cable%d" % i))
	for i in Trials.RACK.size():
		_boxes.append(yard.get_node("Container%d" % i))
	sculpt(DESK, "FreightOperatorDesk", Transform3D(Basis.IDENTITY,
		Vector3(10.39, Trials.HEIGHT, 3.64)), "ActivityDesk")
	_marks()

func _marks() -> void:
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			box(Vector3(x * 1.14, 0, z * 0.93), Vector3(0.86, 0.02, 0.106), GOLD)
			box(Vector3(x * 1.51, 0, z * 0.64), Vector3(0.12, 0.02, 0.48), GOLD)
	for z: int in [-1, 1]:
		box(Vector3(0, 0, Trials.FIT.y * z), Vector3(Trials.FIT.x * 2, 0.02, 0.053), GOLD)
		box(Vector3(Trials.FIT.x * z, 0, 0), Vector3(0.053, 0.02, Trials.FIT.y * 2), GOLD)
	_target = bake("LandingPad", true)
	for side: int in [-1, 1]:
		box(Vector3(0, 0, side * 0.81), Vector3(2.76, 0.014, 0.061), FOAM)
		box(Vector3(side * 1.38, 0, 0), Vector3(0.061, 0.014, 1.56), FOAM)
	rod(Vector3.ZERO, Vector3.UP * 0.014, 0.115, MILK)
	_plumb = bake("Footprint", true)
	# Keep the plumb visible over racked and placed cargo. Its centre
	# always projects to the same plane as the yellow fit rectangle.
	var guide := _glass.duplicate() as StandardMaterial3D
	guide.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	guide.no_depth_test = true
	guide.render_priority = 1
	_plumb.material_override = guide
	box(Vector3(0, 0, 0.92), Vector3(3.07, 0.04, 0.18), GREEN)
	_aligned = bake("ReadyToLower", true)
	# Steel joints meet the roof tracks flush, including the half gaps
	# at the two abutments. Direction paint stays between the tyre paths.
	for side: int in [-1, 1]:
		box(Vector3(side * 4.78, Trials.HEIGHT - 0.025, 0), Vector3(0.04, 0.05, 1.3), IRON)
		box(Vector3(side * 1.6, Trials.HEIGHT - 0.025, 0), Vector3(0.08, 0.05, 1.3), IRON)
	for i in 10:
		var p := Vector3(i - 4.5, Trials.HEIGHT + 0.039, 0)
		for side: int in [-1, 1]:
			beam(p + Vector3(-0.22, 0, side * 0.255), p + Vector3.RIGHT * 0.16, 0.07, GREEN)
	_crossing = bake("Shortcut", true)

func _rig(trolley: Vector2, hook: Vector2, height: float) -> void:
	_bridge.position.z = trolley.y
	_carriage.position.x = trolley.x
	_spreader.position = Vector3(hook.x, height, hook.y)
	for i in 2:
		_bogies[i].rotation.x = trolley.y / BOGIE_RADIUS
		_wheels[i].rotation.z = -trolley.x / TROLLEY_RADIUS
	# Parallel one-metre wires, centred on local Z. Apply length only
	# along the wire, from fairlead underside to the ferrule top.
	var top := Vector3(trolley.x, Trials.GANTRY, trolley.y)
	var bottom := _spreader.position + Vector3.UP * 0.18
	var span := bottom - top
	var axes := Basis.looking_at(span, Vector3.RIGHT)
	axes.z = -span
	for i in LEADS.size():
		_lines[i].transform = Transform3D(axes, (top + bottom) * 0.5 + LEADS[i])
	_drum.rotation.x = (Trials.GANTRY - Trials.HEIGHT - 0.18 - span.length()) / DRUM_RADIUS

## Mouse: left click lowers the container, exactly like Space.
func _input(event: InputEvent) -> void:
	MouseKeys.forward(self, event, {MOUSE_BUTTON_LEFT: KEY_SPACE})


func animate(dt: float) -> void:
	var pad := game.pad()
	var trolley := game.trolley
	var hook := game.cargo
	var lift := game.cargo_height()
	var height := lift + Trials.HEIGHT
	if game.won:
		_finish = 4.0 if game.reduced else minf(4.0, _finish + dt)
		height += 2.28 * smoothstep(0.0, 0.48, _finish)
		trolley.y = Trials.RACK[0].y * smoothstep(0.48, 1.24, _finish)
		hook = trolley
	elif game.crane == Trials.Crane.LOWER:
		# FIT permits 46 cm of lateral error, but the end clearance is
		# only 4 cm. Finish centring while still above the adjacent roof.
		var centring := smoothstep(0.0, 0.35, game.stroke)
		trolley = trolley.lerp(pad, centring)
		hook = hook.lerp(pad, centring)
	elif game.crane == Trials.Crane.FETCH and game.stroke < 0.75:
		# The next load stays on its rack until the empty rig reaches it.
		hook = trolley
		height += 2.28 * (smoothstep(0.0, 0.16, game.stroke) - smoothstep(0.58, 0.75, game.stroke))
	for i in _boxes.size():
		var p: Vector2 = Trials.PADS[i] if i < game.score else Trials.RACK[i]
		var y := 0.0
		if i == game.score:
			if game.crane != Trials.Crane.FETCH:
				p = hook
			y = lift
		_boxes[i].position = Vector3(p.x, y, p.y)
	_rig(trolley, hook, height)
	_target.visible = not game.won and (game.crane != Trials.Crane.LOWER or lift > 0.06)
	_target.position = Vector3(pad.x, 0.035, pad.y)
	_plumb.visible = game.crane == Trials.Crane.CARRY and not game.won
	_plumb.position = Vector3(game.cargo.x, 0.035, game.cargo.y)
	_aligned.visible = _plumb.visible and game.fitted() and game.steady()
	_aligned.position = _target.position + Vector3.UP * 0.055
	_crossing.visible = game.won
	# Wait for both leg bogies to clear the road, then roll without slip.
	var travel := -2.0 * VAN_START * smoothstep(1.24, 4.0, _finish)
	_truck.position = Vector3(VAN_START + travel, Trials.HEIGHT, 0)
	for axle in _axles:
		axle.rotation.z = -travel / VAN_RADIUS
