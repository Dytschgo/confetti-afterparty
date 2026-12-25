extends RefCounted
## The host owns the camera, stage clock,
## the beacon and the water. All moving meshes here use trial-space metres.
const Trials = preload("res://game/scale/activities/foundry/trials.gd")
const Props = preload("res://game/scale/activities/room_props.gd")
const MODEL = preload("res://assets/props/minigames/foundry_crane.glb")
const WHEEL_RADIUS := 0.135
const DRUM_RADIUS := 0.182

var _game: Trials
var _quiet := false
var _trolley: Node3D
var _west: Node3D
var _east: Node3D
var _winch: Node3D
var _wire: Node3D
var _bell: Node3D
var _disc: Node3D
var _polarity: StandardMaterial3D
var _glass: StandardMaterial3D
var _seat: StandardMaterial3D
var _guide: MeshInstance3D
var _ink := StandardMaterial3D.new()
var _fall_speed := 0.0
var _settle := 0.0


func build(
	host: Node3D, trial: Trials, quiet: bool, room: Node3D = null, crane_z := -9.0
) -> void:
	_game = trial
	_quiet = quiet
	if is_instance_valid(room):
		Props.mute_attract(host, room, ["OverheadCrane"])
	var model := Props.place(host, MODEL, Vector3(0, 0, crane_z))
	_trolley = model.find_child("Trolley", true, false) as Node3D
	_west = _trolley.get_node("WestWheel") as Node3D
	_east = _trolley.get_node("EastWheel") as Node3D
	_winch = _trolley.get_node("Winch") as Node3D
	_wire = model.find_child("Cable", true, false) as Node3D
	_bell = model.find_child("MagnetBell", true, false) as Node3D
	_disc = model.find_child("SunDisc", true, false) as Node3D
	_disc.position = Vector3(trial.disc.x, trial.disc.y, 0)
	_polarity = _local_glow(model, "PolarityRing")
	_glass = _local_glow(model, "SunGlass")
	_seat = _local_glow(model, "SeatGuide")

	var line := BoxMesh.new()
	line.size = Vector3(0.025, 1.0, 0.025)
	_guide = MeshInstance3D.new()
	_guide.mesh = line
	_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_guide.material_override = _ink
	model.add_child(_guide)
	present(0.0)


# Imported materials are shared between instances and replays.
func _local_glow(model: Node3D, title: String) -> StandardMaterial3D:
	var part := model.find_child(title, true, false) as MeshInstance3D
	var paint := part.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
	paint.emission_enabled = true
	part.material_override = paint
	return paint


# A released disc can slide across the edge of a bay before dropping to the
# deck. Trials.surface() already includes its *destination* when unlatched.
func _support(x: float, radius: float) -> float:
	var top := Trials.FLOOR
	for bay: Vector3 in [Trials.RACK, Trials.SEAT]:
		if absf(x - bay.x) < bay.y + radius - 0.00001:
			top = maxf(top, bay.z)
	return top


func _release(delta: float) -> void:
	var target := _game.disc
	var x := move_toward(_disc.position.x, target.x, delta * 3.8)
	var floor_y := maxf(_support(x, Trials.DISC_R), target.y)
	var fall := (_fall_speed + 0.5 * Trials.GRAVITY * delta) * delta
	var y := maxf(floor_y, _disc.position.y - fall)
	_fall_speed = 0.0 if y <= floor_y else _fall_speed + Trials.GRAVITY * delta
	_disc.position = Vector3(x, y, 0)


func present(delta: float) -> void:
	var g := _game
	var hook := g.hook()
	var pivot := Vector2(g.trolley, Trials.RAIL)
	_trolley.position = Vector3(pivot.x, pivot.y, 0)
	_west.rotation.z = -pivot.x / WHEEL_RADIUS
	_east.rotation.z = _west.rotation.z

	# The trial's damped pendulum drives the rope. A swivel keeps the lifting
	# shoe and the disc horizontal, including when an edge first touches a bay.
	var contact := hook.y - Trials.MAGNET_H
	if g.carrying:
		_fall_speed = 0.0
		var bottom := maxf(contact - Trials.DISC_H, g.surface(hook.x, Trials.DISC_R))
		_disc.position = Vector3(hook.x, bottom, 0)
		contact = bottom + Trials.DISC_H
	else:
		_release(delta)
		contact = maxf(contact, _support(hook.x, Trials.MAGNET_R))
		if absf(hook.x - _disc.position.x) < Trials.DISC_R + Trials.MAGNET_R:
			contact = maxf(contact, _disc.position.y + Trials.DISC_H)

	hook.y = contact + Trials.MAGNET_H
	_bell.position = Vector3(hook.x, hook.y, 0)
	var span := hook - pivot
	_wire.position = _trolley.position
	_wire.rotation.z = atan2(span.x, -span.y)
	_wire.scale = Vector3(1, span.length(), 1)
	_winch.rotation.z = span.length() / DRUM_RADIUS
	if g.won:
		_settle = minf(1.0, _settle + delta / 2.5)
	_indicators(delta)


func _indicators(delta: float) -> void:
	var g := _game
	var ready := g.carrying and g.aligned() and g.tip_speed() <= Trials.SETTLED
	var pulse := 0.0 if _quiet else 0.16 * sin(g.age * TAU * 0.4)
	var heat := 2.0 if g.seated else (1.6 if ready else 0.55 + pulse)
	var ease := 1.0 - exp(-delta * 12.0)
	_seat.emission_energy_multiplier = lerpf(_seat.emission_energy_multiplier, heat, ease)
	_polarity.emission_energy_multiplier = lerpf(
		_polarity.emission_energy_multiplier, 2.4 if g.carrying else 0.42, ease
	)
	_glass.emission_energy_multiplier = 1.1 + 1.3 * _settle
	_guide.visible = false
	if g.carrying:
		var bottom := _disc.position
		var gap := bottom.y - _support(bottom.x, Trials.DISC_R)
		if gap > 0.002:
			_guide.visible = true
			_guide.position = bottom - Vector3.UP * gap * 0.5
			_guide.scale.y = gap
			var good := ready and g.drop_height() <= Trials.RELEASE_HEIGHT
			_ink.albedo_color = Color("ffcb48") if good else Color("f8e8d2")
