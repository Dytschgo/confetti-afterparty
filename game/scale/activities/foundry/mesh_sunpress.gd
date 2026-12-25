extends RefCounted
## Sun Press presentation. The trial owns the clock, input window and four seams.
## The host still owns the camera, lights, impact particles and victory sky.
const Trials = preload("res://game/scale/activities/foundry/trials.gd")
const Props = preload("res://game/scale/activities/room_props.gd")
const PRESS = preload("res://assets/props/minigames/foundry_sunpress.glb")
const CENTRE := Vector3(0, 0, -4)
const REST := 1.55
const CONTACT := 0.73
const DWELL := 0.08
const FEED_START := Trials.IMPACT + DWELL + 0.08
const GOLD := Color("ffcf6e")
const MOLTEN := Color("ffae45")
const EMBER := Color("ff6a2b")
const SWEEP := 2.0 * PI / 3.0

var _game: Trials
var _quiet := false
var _ram: Node3D
var _wheel: Node3D
var _needle: Node3D
var _platen: Array[Node3D] = []
var _seams: Array[StandardMaterial3D] = []
var _lamps: Array[StandardMaterial3D] = []
var _pointer: StandardMaterial3D
var _rim: StandardMaterial3D
var _glass: StandardMaterial3D
var _stock: Array[MeshInstance3D] = []
var _blank_mesh: Mesh
var _coin_mesh: Mesh
var _pitch := 0.0
var _rpm := 0.0
var _settle := 0.0


func build(host: Node3D, game: Trials, quiet: bool, room: Node3D = null) -> void:
	_game = game
	_quiet = quiet
	if is_instance_valid(room):
		# Retire the walk-up press only for the lifetime of this view.
		Props.mute_attract(host, room, [
			"SunPress", "StampAndPiston", "AccumulatorAndSteamLines", "DieScreens",
			"PunchClock", "PressureNeedle",
		])
	var model := Props.place(host, PRESS, CENTRE)
	_ram = model.find_child("DieRam", true, false) as Node3D
	_wheel = model.find_child("Flywheel", true, false) as Node3D
	_needle = model.find_child("GaugeNeedle", true, false) as Node3D
	_pointer = _paint(model, "StrikeIndex", GOLD)
	_rim = _paint(model, "FrameAlloy", EMBER)
	_glass = _paint(model, "SunGlass", Color("ffa325"))
	for title in ["Turntable", "FrameAlloy", "SunGlass"]:
		_platen.append(model.find_child(title, true, false) as Node3D)
	for i in Trials.SEAMS:
		var title := "Seam%d" % i
		_platen.append(model.find_child(title, true, false) as Node3D)
		_seams.append(_paint(model, title, MOLTEN))
		_lamps.append(_paint(model, "Register%d" % i, GOLD))

	var blank := model.find_child("HotBlank", true, false) as MeshInstance3D
	var coin := model.find_child("SunMedallion", true, false) as MeshInstance3D
	_pitch = coin.position.x - blank.position.x
	_blank_mesh = blank.mesh
	_coin_mesh = coin.mesh
	# One slot at each end stays inside a hood as the line advances one pitch.
	for i in range(-4, 4):
		var piece := blank if i <= 0 else coin
		if i != 0 and i != 1:
			piece = piece.duplicate() as MeshInstance3D
			blank.get_parent().add_child(piece)
		_stock.append(piece)


# Only these single-finish meshes change colour. Keep overrides per attempt.
func _paint(model: Node3D, title: String, tint: Color) -> StandardMaterial3D:
	var part := model.find_child(title, true, false) as MeshInstance3D
	var paint := part.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
	paint.emission_enabled = true
	paint.emission = tint
	part.material_override = paint
	return paint


func present(delta: float) -> void:
	if _game.won:
		_settle = minf(1.0, _settle + delta / 1.5)
	for part in _platen:
		part.rotation.y = -_game.spin
	_indicators()
	var elapsed := clampf(Trials.STRIKE_TIME - _game.strike, 0.0, Trials.STRIKE_TIME)
	var down := minf(elapsed / Trials.IMPACT, 1.0)
	var lift := smoothstep(Trials.IMPACT + DWELL, Trials.STRIKE_TIME, elapsed)
	_ram.position.y = lerpf(REST, CONTACT, down * down * (1.0 - lift))

	# Never move a blank while clamped. A miss cycles the die on the same blank.
	var stamped := _game.struck_well and elapsed >= Trials.IMPACT and _game.strike > 0.0
	var travel := smoothstep(FEED_START, Trials.STRIKE_TIME, elapsed) if stamped else 0.0
	var face := _coin_mesh if stamped else _blank_mesh
	if _stock[4].mesh != face:
		_stock[4].mesh = face
	for i in _stock.size():
		_stock[i].position.x = (i - 4 + travel) * _pitch

	# The wheel takes up load on the downstroke and coasts after the final hit.
	if not _quiet:
		var target := 0.0 if _game.won else 9.0 * _game.speed()
		if elapsed <= Trials.IMPACT + DWELL:
			target += 37.0
		_rpm = lerpf(_rpm, target, 1.0 - exp(-delta * 3.5))
		_wheel.rotate_z(-_rpm * delta * TAU / 60.0)


func _indicators() -> void:
	var nearest := _game.nearest()
	var ready := _game.in_window()
	var close := _game.closeness()
	# The teal zone covers the last fifth of the 240-degree dial. Its leading
	# tick always corresponds to window(), including assist and reduced speed.
	var limit := _game.window()
	var gap := absf(nearest.y)
	var pressure := 0.8 * (1.0 - smoothstep(limit, 0.9, gap))
	if ready:
		pressure = 1.0 - 0.2 * gap / limit
	_needle.rotation.z = lerpf(SWEEP, -SWEEP, 1.0 if _game.won else pressure)
	_pointer.emission_energy_multiplier = 2.0 if ready else 0.3 + close
	for i in Trials.SEAMS:
		var m := _seams[i]
		var done := _game.is_forged(i)
		m.albedo_color = GOLD if done else MOLTEN
		m.emission = m.albedo_color
		m.metallic = 0.85 if done else 0.15
		m.emission_energy_multiplier = 0.36 if done else 1.4
		if i == int(nearest.x) and ready:
			m.emission_energy_multiplier = 2.1
		_lamps[i].emission_energy_multiplier = 1.65 if i < _game.score else 0.0
	var fraction := _game.progress()
	_rim.albedo_color = Color("913e21").lerp(GOLD, fraction)
	_rim.emission = EMBER.lerp(GOLD, fraction)
	_rim.emission_energy_multiplier = 0.25 + 0.2 * fraction + 0.4 * _settle
	_glass.emission_energy_multiplier = 0.45 + 0.6 * _settle
