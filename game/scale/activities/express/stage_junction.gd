extends Node3D
## Clocktower Junction. The train, points and station clock all use local-space
## pivots from the same model in the live terminal and the standalone fixture.

const Controls = preload("res://game/controls.gd")
const JUNCTION = preload("res://assets/props/minigames/express_junction.glb")
const Trials = preload("res://game/scale/activities/express/trials.gd")

# Right-hand cubic spans in tabletop X/Z. The Blender exporter reads these
# control points too. Mirror for west, and build each common rail only once.
const FORK := [Vector2(0, -1.70), Vector2(0, -0.87), Vector2(0.96, -0.67), Vector2(1.40, -0.12)]
const INNER := [Vector2(1.40, -0.12), Vector2(2.04, 0.68), Vector2(1.15, 1.14), Vector2(1.15, 2.05)]
const OUTER := [Vector2(1.40, -0.12), Vector2(1.96, 0.58), Vector2(3.55, 0.59), Vector2(3.55, 2.05)]
const SAMPLES := 96
const STAGED_Z := -2.70
const STOP_MARGIN := 0.20
const RAIL_TOP := 1.0
const WHEEL_RADIUS := 0.065
const AXLES := [0.0, 0.42, 0.98, 1.34, 1.88, 2.24]
const CAR_NAMES := ["MidnightExpress", "PullmanRuby", "PullmanJade"]
const DEPOTS := Trials.DEPOT_NAMES

var _stage
var _low := false
var _quiet := false
var _model: Node3D
var _aurora_mat: ShaderMaterial
var _clock_minute: Node3D
var _clock_hour: Node3D
var _clock_gears: Array[Node3D] = []
var _levers: Array[Node3D] = []
var _lever_plate_mats: Array[StandardMaterial3D] = []
var _switch_blades: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _signals: Array[StandardMaterial3D] = []
var _route_gems: Array[StandardMaterial3D] = []
var _depot_lantern_mats: Array[StandardMaterial3D] = []
var _station_tags: Array[Label3D] = []
var _depot_beacons: Array[Node3D] = []
var _depot_parcels: Array[Node3D] = []
var _cars: Array[Node3D] = []
var _bogies: Array[Node3D] = []
var _wheels: Array[Node3D] = []
var _links: Array[Node3D] = []
var _train_parcel: Node3D
var _steam_puffs: Array[MeshInstance3D] = []
var _paths: Array[PackedVector2Array] = []
var _distances: Array[PackedFloat32Array] = []
var _tangents: Array[PackedVector2Array] = []


## Pick the moving knob, its stem and the numbered plate beneath it.
func lever_at(point: Vector2) -> int:
	var camera: Camera3D = _stage.camera
	var radius := camera.get_viewport().get_visible_rect().size.y * 0.041
	var closest := -1
	for i in _levers.size():
		var knob := camera.unproject_position(_levers[i].to_global(Vector3.UP * 0.52))
		var plate := camera.unproject_position(_part("KeyPlate%d" % i).global_position)
		var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, knob, plate))
		if distance < radius:
			closest = i
			radius = distance
	return closest


func setup(stage, trial: Trials, low: bool, reduced: bool) -> void:
	_stage = stage
	_low = low
	_quiet = reduced
	# The existing room exhibit reaches 1.884 m. Set the base just above
	# it in the shared stage's 0.36-scale frame, without mutating that room.
	if stage.mapped:
		position.y = 2.85
	else:
		_build_grand_terminal()
	stage.aim_camera(position + Vector3(0, 8.30, 7.70), position + Vector3(0, 1, -0.42))
	_model = JUNCTION.instantiate() as Node3D
	add_child(_model)
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_part("AlpineDetail").visible = not low
	_clock_hour = _part("HourHand")
	_clock_minute = _part("MinuteHand")
	for i in 2:
		_clock_gears.append(_part("Escapement%d" % i))
	_build_paths()
	_bind_controls()
	_bind_train()
	present(trial, 0.0, 0.0)


func _part(title: String) -> Node3D:
	return _model.find_child(title, true, false) as Node3D


func _light(title: String) -> StandardMaterial3D:
	var mesh := _part(title) as MeshInstance3D
	var mat: StandardMaterial3D = _stage.unique_paint(Color("243949"), true)
	mesh.material_override = mat
	return mat


func _build_grand_terminal() -> void:
	var teal_m: StandardMaterial3D = _stage.paint(_stage.TEAL, false, 0.36, 0.34)
	var gold_m: StandardMaterial3D = _stage.paint(_stage.GOLD, false, 0.82, 0.22)
	var brass_m: StandardMaterial3D = _stage.paint(_stage.BRASS, false, 0.76, 0.26)
	var lamp_m: StandardMaterial3D = _stage.paint(_stage.WARM_LAMP, true)
	# Sweeping aurora curtain and snow-capped alpine peaks visible through the vaulted glass arch.
	_aurora_mat = _stage.build_aurora_ribbon(self, Vector3(0.0, 9.5, -24.0), 48.0, 11.5)
	var peak_specs := [
		[Vector3(-14.0, 1.0, -28.0), 9.0, 12.0],
		[Vector3(-5.0, 1.5, -31.0), 10.5, 14.5],
		[Vector3(6.0, 1.2, -30.0), 11.0, 13.8],
		[Vector3(16.0, 0.8, -27.0), 8.5, 11.2],
	]
	var mtn_mat: StandardMaterial3D = _stage.paint(Color("1c2f54"), false, 0.12, 0.78)
	var snow_m: StandardMaterial3D = _stage.paint(_stage.SNOW, false, 0.06, 0.55)
	for p in peak_specs:
		var pos: Vector3 = p[0]
		var r: float = float(p[1])
		var h: float = float(p[2])
		_stage.cyl(self, 0.15, r, h, pos + Vector3(0.0, h * 0.5, 0.0), mtn_mat, 7)
		_stage.cyl(self, 0.12, r * 0.44, h * 0.42, pos + Vector3(0.0, h * 0.79, 0.0), snow_m, 7)
	# Grand Art Deco fluted emerald-teal terminal columns with gilded capitals & vaulted brass ribs.
	for sx: float in [-8.2, -4.8, 4.8, 8.2]:
		var z := -7.8 if absf(sx) > 6.0 else -9.4
		_stage.cyl(self, 0.54, 0.62, 10.2, Vector3(sx, 5.1, z), teal_m, 14)
		_stage.cyl(self, 0.78, 0.58, 0.55, Vector3(sx, 10.1, z), gold_m, 14)
		_stage.cyl(self, 0.74, 0.74, 0.36, Vector3(sx, 0.18, z), brass_m, 14)
		# Hanging Art Deco amber station lantern.
		var lx := sx * 0.76
		_stage.cyl(self, 0.03, 0.03, 1.8, Vector3(lx, 9.2, z + 1.4), brass_m, 8)
		_stage.sphere(self, 0.36, Vector3(lx, 8.15, z + 1.4), lamp_m, 12)
		_stage.ring(self, 0.40, 0.06, Vector3(lx, 8.15, z + 1.4), gold_m, 16).rotation.x = PI * 0.5
	# Ornate vaulted arch rib above the clocktower.
	for seg in 11:
		var a := lerpf(-0.95, 0.95, float(seg) / 10.0)
		var ax := sin(a) * 9.8
		var ay := 5.6 + cos(a) * 5.8
		var rib: MeshInstance3D = _stage.box(self, Vector3(1.95, 0.32, 0.44), Vector3(ax, ay, -9.2), gold_m)
		rib.rotation.z = -a
	_stage.box(self, Vector3(26, 0.2, 22), Vector3(0, -0.1, -3.5), _stage.paint(Color("162138"), false, 0.35, 0.32))
	_stage.ring(self, 5.4, 0.08, Vector3(0, 0.02, -3), gold_m, 32)


func _build_paths() -> void:
	for route in 4:
		var points := PackedVector2Array([Vector2(0, STAGED_Z), FORK[0]])
		var lengths := PackedFloat32Array([0.0, FORK[0].y - STAGED_Z])
		var side := -1.0 if route < 2 else 1.0
		for span: Array in [FORK, OUTER if route == 0 or route == 3 else INNER]:
			var start: Vector2 = span[0]
			for sample in range(1, SAMPLES + 1):
				var p := start.bezier_interpolate(span[1], span[2], span[3], float(sample) / SAMPLES)
				p.x *= side
				lengths.append(lengths[-1] + points[-1].distance_to(p))
				points.append(p)
		# Match the exporter's cross-sections, including the common tangent
		# at each fork. Interpolate bearings between samples to avoid yaw steps.
		var tangents := PackedVector2Array([Vector2.DOWN, Vector2.DOWN])
		for i in range(2, points.size() - 1):
			if i == 1 + SAMPLES:
				tangents.append(Vector2(side * 0.8, 1.0).normalized())
			else:
				tangents.append((points[i + 1] - points[i - 1]).normalized())
		tangents.append(Vector2.DOWN)
		_paths.append(points)
		_distances.append(lengths)
		_tangents.append(tangents)


func _lead_distance(route: int, t: float) -> float:
	# The simulation allows last-moment switch changes. Keep the leading
	# wheelset on common rail until each lock. Match speed at both joins.
	var lengths := _distances[route]
	var fork := lengths[1]
	var branch := lengths[1 + SAMPLES]
	var stop := lengths[-1] - STOP_MARGIN
	if t < Trials.JUNCTION_FORK_T:
		var u := t / Trials.JUNCTION_FORK_T
		return bezier_interpolate(0.0, 0.0, fork - 5.0 * Trials.JUNCTION_FORK_T / 3.0, fork, u)
	if t < Trials.JUNCTION_BRANCH_T:
		var span := Trials.JUNCTION_BRANCH_T - Trials.JUNCTION_FORK_T
		var u := (t - Trials.JUNCTION_FORK_T) / span
		return bezier_interpolate(fork, fork + 5.0 * span / 3.0, branch - 7.0 * span / 3.0, branch, u)
	var remaining := 1.0 - Trials.JUNCTION_BRANCH_T
	var final_weight := (t - Trials.JUNCTION_BRANCH_T) / remaining
	return bezier_interpolate(branch, branch + 7.0 * remaining / 3.0, stop, stop, final_weight)


func _bind_controls() -> void:
	var colors: Array[Color] = [_stage.CRIMSON, _stage.JADE, _stage.AMBER]
	for i in 3:
		_levers.append(_part("Lever%d" % i))
		_lever_plate_mats.append(_light("KeyPlate%d" % i))
		var label: Label3D = _stage.tag(_model, Trials.LEVER_KEYS[i],
			_part("KeyPlate%d" % i).position + Vector3.UP * 0.018, 0.19, _stage.IVORY)
		label.rotation.x = -PI * 0.5
		Controls.sign_key(label, Trials.LEVER_KEYS[i])
		_switch_blades.append(_part("SwitchBlade%d" % i))
		_arms.append(_part("SemaphoreArm%d" % i))
		_signals.append(_light("SignalLens%d" % i))
		_stage.tag(_model, str(i + 1), _arms[i].position + Vector3(0, 0.33, 0.05), 0.23, colors[i])
	for i in 7:
		_route_gems.append(_light("RouteLights%d" % i))
	for i in 4:
		var depot: String = DEPOTS[i]
		_depot_lantern_mats.append(_light(depot + "Lamp"))
		_depot_beacons.append(_part(depot + "Beacon"))
		_depot_parcels.append(_part(depot + "Parcel"))
		var roof := _part(depot + "Depot").position
		# The two middle roofs are only 0.896 m apart. Leave space
		# for the full AURORA name next to the enlarged CLOCK tag.
		if absf(roof.x) < 1.0:
			roof.x += signf(roof.x) * 0.24
		roof.y = 2.42
		var label: Label3D = _stage.tag(_model, depot.to_upper(), roof, 0.27, _stage.IVORY)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.outline_size = 20
		label.no_depth_test = true
		_station_tags.append(label)


func _bind_train() -> void:
	for title: String in CAR_NAMES:
		_cars.append(_part(title))
	for i in 6:
		_bogies.append(_part("Bogie%d" % i))
		_wheels.append(_part("Wheelset%d" % i))
	for i in 2:
		_links.append(_part("Drawbar%d" % i))
	_train_parcel = _part("Luggage")
	var puff_m: StandardMaterial3D = _stage.paint(_stage.SNOW, true)
	for i in (2 if _low else 4):
		_steam_puffs.append(_stage.sphere(_cars[0], 0.08, Vector3.ZERO, puff_m, 8))


func _move_train(route: int, distance: float) -> void:
	var lengths := _distances[route]
	var points := _paths[route]
	var tangents := _tangents[route]
	for i in _bogies.size():
		# Extrapolate the first straight down the bore for the trailing stock.
		var s: float = distance - AXLES[i]
		var j := clampi(lengths.bsearch(s), 1, lengths.size() - 1)
		var weight := inverse_lerp(lengths[j - 1], lengths[j], s)
		var p := points[j - 1].lerp(points[j], weight)
		var tangent := tangents[j - 1].lerp(tangents[j], weight)
		_bogies[i].position = Vector3(p.x, RAIL_TOP, p.y)
		_bogies[i].rotation.y = atan2(tangent.x, tangent.y)
		_wheels[i].rotation.x = distance / WHEEL_RADIUS
	for i in _cars.size():
		var front := _bogies[2 * i].position
		var rear := _bogies[2 * i + 1].position
		var chord := front - rear
		_cars[i].position = (front + rear) * 0.5
		_cars[i].rotation.y = atan2(chord.x, chord.z)
		if i > 0:
			var a := _bogies[2 * i - 1].position
			var link := _links[i - 1]
			link.position = (a + front) * 0.5 + Vector3.UP * 0.145
			link.rotation.y = atan2(a.x - front.x, a.z - front.z)
			link.scale.z = a.distance_to(front)


func _update_signals(trial: Trials, route: int, distance: float, time: float) -> void:
	var colors: Array[Color] = [_stage.CRIMSON, _stage.JADE, _stage.AMBER]
	var lengths := _distances[route]
	for i in 3:
		var anim := trial.lever_anim[i]
		_levers[i].rotation.z = lerpf(0.50, -0.50, anim)
		_lever_plate_mats[i].albedo_color = Color("2b354a") if trial.lever_locked(i) else colors[i].darkened(0.4)
		# During reversal the player can queue the next route. Keep the points
		# aligned with the returning consist until the leading axle clears them.
		var returning := trial.train_phase == Trials.TrainPhase.REVERSING or trial.train_phase == Trials.TrainPhase.DELIVERED
		var on_line := i == 0 or i == 1 + (route >> 1)
		var joint := lengths[1 if i == 0 else 1 + SAMPLES]
		if returning and on_line:
			var held := float((route >> 1) if i == 0 else (route % 2))
			anim = lerpf(anim, held, smoothstep(joint - 0.35, joint - 0.08, distance))
		var home := 0.0 if i == 0 else (-1.0 if i == 1 else 1.0) * atan2(0.8, 1.0)
		_switch_blades[i].rotation.y = home + lerpf(-0.24, 0.24, anim)
		_arms[i].rotation.z = (-1.0 if i == 1 else 1.0) * anim * 0.93
		_signals[i].albedo_color = Color("ff394a").lerp(_stage.MINT, anim)
	var active := route if trial.train_phase != Trials.TrainPhase.STAGED else trial.active_route()
	for i in _route_gems.size():
		var lit := i == 0 or i == 1 + (active >> 1) or i == 3 + active
		var pulse := 0.5 + 0.25 * sin(time * 4.0 - float(i))
		var tint: Color = _stage.GOLD.lerp(_stage.MINT, pulse) if lit else Color("34475a")
		_route_gems[i].albedo_color = _stage.MINT if trial.won else tint


func _update_depots(trial: Trials, time: float) -> void:
	for i in 4:
		var delivered := trial.delivered_depots[i] == 1
		var target := not trial.won and i == trial.target_depot()
		_depot_parcels[i].visible = delivered
		var lamp := _depot_lantern_mats[i]
		if trial.wrong_depot == i and trial.wrong_glow > 0.05:
			lamp.albedo_color = _stage.AMBER
		elif delivered:
			lamp.albedo_color = _stage.MINT
		else:
			lamp.albedo_color = _stage.GOLD if target else Color("2c3852")
		var beacon := _depot_beacons[i]
		var tag := _station_tags[i]
		tag.pixel_size = (0.37 if target else 0.25) / 72.0
		tag.modulate = Color(2.2, 1.72, 0.39) if target else (_stage.MINT if delivered else _stage.IVORY)
		tag.position.y = 2.90 if target else 2.42
		beacon.visible = target
		beacon.scale = Vector3.ONE * (1.45 + 0.08 * sin(time * 3.0))
		beacon.rotation.y = time * 1.8
		beacon.position.y = 2.24 + 0.055 * sin(time * 3.0)


func present(trial: Trials, clock: float, _delta: float) -> void:
	var time := 0.0 if _quiet else clock
	if _aurora_mat:
		_aurora_mat.set_shader_parameter("phase", time)
		_aurora_mat.set_shader_parameter("boost", 1.0 if trial.won else float(trial.score) * 0.22)
	_clock_minute.rotation.z = -time * 0.22
	_clock_hour.rotation.z = 0.78 - time * (0.22 / 12.0)
	for i in _clock_gears.size():
		_clock_gears[i].rotation.z = time * (0.35 if i == 0 else -0.35)
	var delivered := trial.train_phase == Trials.TrainPhase.DELIVERED
	# Switch throws during the pause can already change train_route.
	var route := trial.target_depot() if delivered else trial.train_route
	var distance := _lead_distance(route, trial.train_t)
	# Return empty stock along its own rails during the simulation's pause.
	if delivered and not trial.won and not _quiet:
		distance *= smoothstep(0.0, 0.49, trial.train_pause)
	_move_train(route, distance)
	_train_parcel.visible = not delivered
	_update_signals(trial, route, distance, time)
	_update_depots(trial, time)
	var rolling := trial.train_phase == Trials.TrainPhase.ROLLING or trial.train_phase == Trials.TrainPhase.REVERSING
	for i in _steam_puffs.size():
		var puff := _steam_puffs[i]
		var phase := fposmod(time * 1.2 + float(i) / _steam_puffs.size(), 1.0)
		puff.visible = not _quiet or i < 2
		puff.position = Vector3(sin(phase * 5.0) * 0.035, 0.66 + phase * 0.45, 0.20 - phase * (0.25 if rolling else 0.10))
		puff.scale = Vector3.ONE * (0.42 + phase * 0.75) * (1.0 - smoothstep(0.72, 1.0, phase))
