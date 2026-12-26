extends "res://game/scale/activities/ocean/stage.gd"
## From the operator's side of the turntable, A/W/D point straight
## down the three belts. The die on each tag is also cast into its portal.
const Controls = preload("res://game/controls.gd")
const Props = preload("res://game/scale/activities/room_props.gd")
const MouseKeys = preload("res://game/scale/activities/mouse_keys.gd")
const SORTER := preload("res://assets/props/minigames/ocean_departures.glb")
const CLOCK := preload("res://assets/props/rebuild/ocean_clock_crest.glb")
const YAW := [0.9, 0.0, -0.9]
const PAINT := [RED, TEAL, BLUE]
const KEYS := ["A", "W", "D"]
## Keys the mouse replays for the left, centre and right levers.
const MOUSE_LEVERS := [KEY_A, KEY_W, KEY_D]
const HANDLE := Vector3(3.25, 1.08, 3.62)
const CROWN := 0.92
const FEED_LENGTH := 4.45
const RUN_LENGTH := 5.92
const ROLLER_RADIUS := 0.104
const TURN_END := 0.22
const BLIND_TOP := 2.61
var _cases: Array[MeshInstance3D] = []
var _next: Array[MeshInstance3D] = []
var _lamps: Array[MeshInstance3D] = []
var _blinds: Array[MeshInstance3D] = []
var _hems: Array[MeshInstance3D] = []
var _lever: MeshInstance3D
var _table: MeshInstance3D
var _rollers: Array[MultiMesh] = []
var _axles: Array[Array] = []
var _opening := -1
var _drive := [0.0, 0.0, 0.0, 0.0]


func build() -> void:
	if mapped:
		frame(Vector3(0.0,9.2,14.2),Vector3(0.0,1.5,-0.5),46.0)
		_clear_display()
	else:
		frame(Vector3(0,8.85,13.8),Vector3(0,1.45,-0.15),42.3)
		_concourse()
		sculpt(CLOCK,"TerminalClockCrest",Transform3D(Basis.IDENTITY,Vector3(0,-1.1,-8.3)))
	bake("BaggageHall")
	var model := SORTER.instantiate() as Node3D
	model.name = "GrandDepartures"
	add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = LAYER
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_table = model.get_node("SwitchRail") as MeshInstance3D
	_lever = model.get_node("RoutingLever") as MeshInstance3D
	_lever.position = HANDLE + Vector3.UP * 0.23
	for i in 3:
		var tag: String = Trials.TAGS[i]
		_lamps.append(model.get_node("LaneLight" + tag) as MeshInstance3D)
		_blinds.append(model.get_node("Blind" + tag) as MeshInstance3D)
		_hems.append(model.get_node("Hem" + tag) as MeshInstance3D)
		var item := model.get_node("Case" + tag) as MeshInstance3D
		item.name = "Case%d" % i
		_cases.append(item)
		var preview := MeshInstance3D.new()
		preview.name = "Waiting%d" % i
		preview.mesh = item.mesh
		preview.layers = LAYER
		preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		preview.position = Vector3(-3.32, 0.54, 3.45)
		preview.scale = Vector3.ONE * 0.81
		_next.append(preview)
		add_child(preview)
		var axes := Basis(Vector3.UP, YAW[i])
		var sign_axes := Basis(Vector3.UP, YAW[i] * 0.29) * Basis(Vector3.RIGHT, -0.23)
		var at := -axes.z * 5.64 + Vector3.UP * 3.48 + sign_axes * Vector3(0.51, 0, 0.284)
		Controls.sign_key(_sign("", at, sign_axes, 0.0053), KEYS[i], "%s  " + tag.to_upper())
		_batch_rollers(model, tag)
	_batch_rollers(model, "Feed")
	_sign("NEXT", Vector3(-3.32, 0.411, 4.377), Basis.IDENTITY, 0.004)


func _clear_display() -> void:
	# The hall's display console, bags and clock pedestal occupy the playable
	# fork, and the clock above it would cut into the middle sign from this seat.
	# Cover the pedestal cut in the terrazzo.
	Props.mute_attract(self, live_room, ["WingedClockAndSorter", "WingedClockCrest", "ClockSweep", "CircularBaggageBelt", "SorterShell"])
	for label: Label3D in live_room.find_children("*", "Label3D", true, false):
		if label.visible and label.text in ["GRAND DEPARTURES", "BAGGAGE SORTER"]:
			label.hide()
			tree_exiting.connect(label.show, CONNECT_ONE_SHOT)
	var center := Vector3(0, -0.012, -2.85 / 0.48)
	rod(center - Vector3.UP * 0.41, center, 5.64, INK, -1, 64)
	rod(Vector3.DOWN * 0.4, Vector3.ZERO, 7.18, IRON, -1, 72)


# Preserve authored axle positions but submit only one draw per roller bed.
func _batch_rollers(model: Node3D, tag: String) -> void:
	var source := model.find_children("Roller" + tag + "*", "MeshInstance3D", true, false)
	var bed := MultiMesh.new()
	bed.transform_format = MultiMesh.TRANSFORM_3D
	bed.mesh = (source[0] as MeshInstance3D).mesh
	bed.instance_count = source.size()
	var pivots: Array[Transform3D] = []
	for j in source.size():
		var drum := source[j] as MeshInstance3D
		pivots.append(drum.transform)
		bed.set_instance_transform(j, drum.transform)
		drum.free()
	_axles.append(pivots)
	_rollers.append(bed)
	var group := MultiMeshInstance3D.new()
	group.name = "BeltTreads" + tag
	group.multimesh = bed
	group.layers = LAYER
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(group)


func _roll(index: int, distance: float) -> void:
	if game.reduced or is_equal_approx(distance, _drive[index]):
		return
	_drive[index] = distance
	var spin := Transform3D(Basis(Vector3.RIGHT, distance / ROLLER_RADIUS), Vector3.ZERO)
	for j in _axles[index].size():
		var axle: Transform3D = _axles[index][j]
		_rollers[index].set_instance_transform(j, axle * spin)


func _concourse() -> void:
	box(Vector3(0, -0.15, 0), Vector3(36, 0.3, 24), Color("b1c8c5"))
	for i in range(-7, 8):
		box(Vector3(i * 1.7, 0.003, 0), Vector3(0.025, 0.006, 20), DECK)
		box(Vector3(0, 0.004, i * 1.7), Vector3(28, 0.006, 0.025), DECK)
	for side: int in [-1, 1]:
		box(Vector3(side * 6.46, 0.012, 0), Vector3(0.18, 0.018, 19), TEAL)
		for i in 4:
			var at := Vector3(side * 6.46, 0, i * 2.15 - 1.22)
			rod(at, at + Vector3.UP * 0.95, 0.073, GOLD)
			rod(at, at + Vector3.UP * 0.14, 0.24, INK, 0.17)
			if i < 3:
				beam(at + Vector3.UP * 0.85, at + Vector3(0, 0.85, 2.15), 0.09, RED)
	# Tall transoms look out onto the liner and its striped funnels.
	box(Vector3(0, 0.69, -8.48), Vector3(40, 1.4, 0.42), TEAL)
	box(Vector3(0, 1.43, -8.48), Vector3(40, 0.12, 0.5), GOLD)
	box(Vector3(0, 5.78, -8.48), Vector3(40, 0.34, 0.42), INK)
	for i in range(-6, 7):
		box(Vector3(i * 3.35, 3.72, -8.48), Vector3(0.16, 4.75, 0.24), IRON)
	box(Vector3(-3, 0.5, -17), Vector3(32, 2.2, 4.6), BLUE)
	box(Vector3(-3, 2.05, -17), Vector3(30, 1.15, 4.5), MILK)
	box(Vector3(-3, 2.74, -17), Vector3(27, 0.24, 4.3), RED)
	for i in 2:
		var base := Vector3(-4 + i * 8, 2.75, -17)
		rod(base, base + Vector3.UP * 2.18, 0.88, RED)
		rod(base + Vector3.UP, base + Vector3.UP * 1.47, 0.89, MILK)
		rod(base + Vector3.UP * 2.18, base + Vector3.UP * 2.54, 0.93, INK)
	if not low:
		for i in 34:
			box(Vector3(i * 0.79 - 16, 2.06, -14.72), Vector3(0.53, 0.38, 0.08), INK)


func _sign(text: String, at: Vector3, axes: Basis, pitch: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 58
	label.pixel_size = pitch
	label.outline_size = 7
	label.outline_modulate = INK
	label.modulate = MILK
	label.layers = LAYER
	label.position = at
	label.basis = axes
	add_child(label)
	return label


## Mouse: left / middle / right click throw the left, centre and right
## levers (the A / W / D belts); the wheel turns the lever one detent.
func _input(event: InputEvent) -> void:
	if game == null or not event is InputEventMouseButton:
		return
	var map := {MOUSE_BUTTON_LEFT: KEY_A, MOUSE_BUTTON_MIDDLE: KEY_W, MOUSE_BUTTON_RIGHT: KEY_D}
	var button := (event as InputEventMouseButton).button_index
	if button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var target := 1 if game.lever < 0 else clampi(game.lever + (-1 if button == MOUSE_BUTTON_WHEEL_UP else 1), 0, 2)
		if target != game.lever:
			map[button] = MOUSE_LEVERS[target]
	MouseKeys.forward(self, event, map)


func animate(dt: float) -> void:
	var detent := game.lever
	var active := game.tag()
	var sending := game.belt == Trials.Belt.SEND
	var completed := game.score - int(sending)
	var upcoming := completed + 1
	var turn := 1.0 if game.reduced or dt == 0.0 else 1.0 - exp(-17.0 * dt)
	var lean := Vector3(0.32, 0, 0)
	if detent >= 0:
		lean = Vector3(-0.68 if detent == 1 else 0.0, 0, (1 - detent) * 0.79)
	# Slerp inside the joint's cone, with the origin at the ball centre.
	_lever.quaternion = _lever.quaternion.slerp(Quaternion.from_euler(lean), turn)

	# Selection lights respond during feed. Keep the deck facing the infeed
	# until the bag is centred, then rotate both rigidly before translating.
	var feed := smoothstep(0.0, 1.0, game.approach)
	var travel := game.travel
	var yaw: float = YAW[active] * smoothstep(0.0, TURN_END, travel)
	var run := smoothstep(TURN_END, 0.9, travel)
	var distance := RUN_LENGTH * run
	if sending:
		_opening = active
		_table.rotation.y = yaw
	else:
		if game.approach >= 0.15:
			_opening = -1
		_table.rotation.y = lerpf(_table.rotation.y, 0.0, turn)
	_roll(3, FEED_LENGTH * (completed + feed))
	for i in 3:
		_lamps[i].visible = detent == i and game.belt != Trials.Belt.RETURN
		_cases[i].visible = i == active and travel < 0.985
		_next[i].visible = upcoming < game.goal() and i == game.manifest[upcoming]
		var sent := 0
		for j in completed:
			if game.manifest[j] == i:
				sent += 1
		_roll(i, -RUN_LENGTH * sent - (distance if active == i else 0.0))
		# At 0.8 the trailing badge has cleared the blind. Reopen on the
		# next feed, so the handoff at the end of SEND is fully masked.
		var close := 0.0
		if sending and i == active:
			close = smoothstep(0.8, 0.98, travel)
		elif not sending and i == _opening:
			close = 1.0 - smoothstep(0.0, 0.15, game.approach)
		_blinds[i].scale.y = lerpf(0.012, 1.59, close)
		_hems[i].position.y = BLIND_TOP - _blinds[i].scale.y

	var item := _cases[active]
	var pitch := 0.0
	if not game.reduced:
		# Acceleration rocks the case back, braking settles it onto both
		# runners. Lift about the low end of the 0.58 m sole, never its centre.
		pitch = 0.042 * sin(TAU * run) if sending else 0.024 * sin(TAU * feed)
	item.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	item.position = Vector3(0, CROWN + 0.29 * absf(sin(pitch)), FEED_LENGTH * (1.0 - feed))
	item.position += Vector3.FORWARD.rotated(Vector3.UP, yaw) * distance
