extends Node3D
## Summit Run presentation. Trials owns the continuous steering, drift contacts,
## four aurora checkpoints and delivery rules. All distances are stage metres.

const Props = preload("res://game/scale/activities/room_props.gd")
const ENGINE = preload("res://assets/props/rebuild/express_locomotive.glb")
const PULLMAN = preload("res://assets/props/rebuild/express_pullman.glb")
const SUMMIT = preload("res://assets/props/minigames/express_summit.glb")
const STOP = preload("res://assets/props/rebuild/express_summit_stop.glb")
const JUNCTION = preload("res://assets/props/minigames/express_junction.glb")
const Trials = preload("res://game/scale/activities/express/trials.gd")
const MouseKeys = preload("res://game/scale/activities/mouse_keys.gd")

const TREAD_RADIUS := 0.37
const CRANK_THROW := 0.195
const PARAPET_X := 6.294
const TRAY := Vector3(0.669, 1.526, -0.148)
const EYE := Vector3(0.0, 2.17, 1.63)

var _stage
var _low := false
var _quiet := false
var _aurora_mat: ShaderMaterial
var _kit: Node3D
var _stop: Node3D
var _collector := Node3D.new()
var _cab_body := Node3D.new()
var _drivers: Array[Node3D] = []
var _rods: Array[Node3D] = []
var _phase := 0.0
var _last_s := 0.0
var _wheel: Node3D
var _brake_lever: Node3D
var _pressure: Node3D
var _speed: Node3D
var _brake_lamp_mat: StandardMaterial3D
var _dash_bars: Array[StandardMaterial3D] = []
var _suitcase: Node3D
var _trolley_top: Vector3
var _arch_mats: Array[StandardMaterial3D] = []
var _drift_nodes: Array[Node3D] = []
var _mail: Array[Node3D] = []
var _ice_blocks: Dictionary[int, Node3D] = {}
var _fall_time := PackedFloat32Array()
var _bay_mat: StandardMaterial3D
var _bay_sign: Label3D
var _distant_train: Node3D
var _station_minute: Node3D
var _station_hour: Node3D


## Mouse: hold left click for the air brake, exactly like holding Space.
func _input(event: InputEvent) -> void:
	MouseKeys.forward(self, event, {MOUSE_BUTTON_LEFT: KEY_SPACE})


func setup(stage, trial: Trials, low: bool, reduced: bool) -> void:
	_stage = stage
	_low = low
	_quiet = reduced
	if stage.mapped:
		# Clear the room's full-size fence lanterns (1.70 m) beneath the
		# miniature deck. Retain the corridor between the two parked trains.
		position.y = 2.4
	_kit = SUMMIT.instantiate() as Node3D
	_stop = STOP.instantiate() as Node3D
	_build_viaduct_mesh()
	_build_aurora_arches()
	_build_drifts()
	_build_mail()
	_build_mountain_station()
	if not stage.mapped:
		_build_alpine_scenery()
	_build_train(-25.0 if stage.mapped else -36.0, 0.1 if stage.mapped else 3.9)
	_build_collector_cab()
	_kit.free()
	_stop.free()
	_stage.camera.fov = 61.0
	# Camera3D clip planes are physical distances even at the 0.105 room scale.
	_stage.camera.near = 0.022 if stage.mapped else 0.075
	present(trial, 0.0, 0.0)


# Instantiate the library once. Share mesh resources and keep Blender's pivots.
func _part(host: Node3D, title: String) -> MeshInstance3D:
	var source := _kit.get_node_or_null(NodePath(title)) as MeshInstance3D
	if not source:
		source = _stop.get_node(NodePath(title)) as MeshInstance3D
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = source.mesh
	part.transform = source.transform
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
	return part


func _repeat(title: String, placements: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = (_kit.get_node(NodePath(title)) as MeshInstance3D).mesh
	mm.instance_count = placements.size()
	for i in placements.size():
		mm.set_instance_transform(i, placements[i])
	var group := MultiMeshInstance3D.new()
	group.name = title
	group.multimesh = mm
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(group)


# Trials measures lateral offsets along X, even in bends. Shear each module
# between its two exact endpoints so adjacent rails and parapets share a seam.
func _span(s: float, length_m: float) -> Transform3D:
	var a := Trials.road_world_pos(s - length_m * 0.5, 0.0)
	var b := Trials.road_world_pos(s + length_m * 0.5, 0.0)
	return Transform3D(Basis(Vector3.RIGHT, Vector3.UP, (a - b) / length_m), (a + b) * 0.5)


func _build_viaduct_mesh() -> void:
	var rails: Array[Transform3D] = []
	var vaults: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	for start in range(-10, int(Trials.SUMMIT_LENGTH) + 14, 2):
		rails.append(_span(start + 1.0, 2.0))
		if (start + 10) % 8 == 0:
			vaults.append(_span(start + 4.0, 8.0))
		if (start + 10) % (16 if _low else 8) == 0:
			var s := float(start) + 1.0
			var clear := true
			for gate in Trials.ARCH_STATIONS:
				if absf(s - gate) < 2.0:
					clear = false
			if clear and s < Trials.BAY_S_MIN:
				for side: float in [-1.0, 1.0]:
					lamps.append(Transform3D(Basis.IDENTITY, Trials.road_world_pos(s, side * PARAPET_X)))
	_repeat("ViaductRails", rails)
	_repeat("StoneVault", vaults)
	_repeat("PlatformLantern", lamps)


func _build_aurora_arches() -> void:
	for i in Trials.ARCH_STATIONS.size():
		var arch := Node3D.new()
		arch.name = "AuroraArch%d" % (i + 1)
		arch.transform = _span(Trials.ARCH_STATIONS[i], 1.0)
		add_child(arch)
		_part(arch, "BrassSpeedGate")
		var glow: StandardMaterial3D = _stage.unique_paint(_stage.AURORA_GREEN, true)
		glow.emission_enabled = true
		_part(arch, "GateLights").material_override = glow
		_arch_mats.append(glow)
		_stage.tag(arch, "ARCH %d" % (i + 1), Vector3(0, 7.6, 0), 0.59, _stage.GOLD).double_sided = false


func _build_drifts() -> void:
	_fall_time.resize(Trials.DRIFT_SPECS.size())
	for i in Trials.DRIFT_SPECS.size():
		var spec: Array = Trials.DRIFT_SPECS[i]
		var host := Node3D.new()
		host.name = "Drift%d" % (i + 1)
		host.position = Trials.road_world_pos(float(spec[0]), float(spec[1]))
		add_child(host)
		_part(host, "ConfettiDrift")
		match i % 3:
			0:
				_part(host, "SnowPine")
			1:
				_part(host, "SnowBoulder")
			2:
				var block := _part(host, "AvalancheBlock")
				_part(block, "FallingIcicles")
				_ice_blocks[i] = block
		_drift_nodes.append(host)


func _build_mail() -> void:
	var kit := JUNCTION.instantiate() as Node3D
	var parcel := (kit.get_node("MailParcel") as MeshInstance3D).mesh
	kit.free()
	var tall := parcel.get_aabb().size.y
	for spec: Array in Trials.MAIL_SPECS:
		var host := Node3D.new()
		host.position = Trials.road_world_pos(float(spec[0]), float(spec[1]))
		add_child(host)
		var pouch := MeshInstance3D.new()
		pouch.mesh = parcel
		pouch.scale = Vector3.ONE * (0.8 / tall)
		pouch.position = Vector3(0.0, 1.0, 0.0) - parcel.get_aabb().get_center() * pouch.scale
		pouch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(pouch)
		_stage.tag(host, "MAIL", Vector3(0, 2.0, 0), 0.5, _stage.MINT).double_sided = false
		_mail.append(host)


func _build_mountain_station() -> void:
	var bay_s := (Trials.BAY_S_MIN + Trials.BAY_S_MAX) * 0.5
	var bay_x := Trials.road_center_x(bay_s)
	# Glowing mint-green chevron Delivery Bay directly on the summit road deck!
	var bay := Node3D.new()
	bay.position = Vector3(bay_x, 0.003, -bay_s)
	add_child(bay)
	_bay_mat = _stage.unique_paint(_stage.MINT, true)
	var bay_len := Trials.BAY_S_MAX - Trials.BAY_S_MIN
	var bay_w := Trials.BAY_MAX_LAT * 2.0
	_stage.box(bay, Vector3(bay_w, 0.004, 0.24), Vector3(0.0, 0.0, -bay_len * 0.5), _bay_mat)
	_stage.box(bay, Vector3(bay_w, 0.004, 0.24), Vector3(0.0, 0.0, bay_len * 0.5), _bay_mat)
	_stage.box(bay, Vector3(0.24, 0.004, bay_len - 0.24), Vector3(-bay_w * 0.5, 0.0, 0.0), _bay_mat)
	_stage.box(bay, Vector3(0.24, 0.004, bay_len - 0.24), Vector3(bay_w * 0.5, 0.0, 0.0), _bay_mat)
	# Painted double ivory chevron arrows inside the delivery bay pointing forward (-Z).
	for row: float in [-2.0, 0.5, 3.0]:
		for side: float in [-1.0, 1.0]:
			var bar: MeshInstance3D = _stage.box(bay, Vector3(1.55, 0.004, 0.30), Vector3(side * 0.63, side * 0.0005, row), _stage.paint(_stage.IVORY, true))
			bar.rotation.y = -side * 0.62
	# The viaduct's platform lanterns turn mint at the corners of the bay.
	for sz: float in [-bay_len * 0.45, bay_len * 0.45]:
		for sx: float in [-PARAPET_X, PARAPET_X]:
			var post := _part(bay, "PlatformLantern")
			post.position = Vector3(sx, 0.0, sz)
			for i in post.mesh.get_surface_count():
				if post.mesh.surface_get_material(i).resource_name == "Tungsten":
					post.set_surface_override_material(i, _stage.paint(_stage.MINT, true))
	_bay_sign = _stage.tag(bay, "DELIVERY BAY   ·   BRAKE TO STOP", Vector3(0.0, 5.4, -bay_len * 0.35), 0.72, _stage.MINT)
	# Sprung end stop beyond the bay, then the station on the right platform.
	var end_s := Trials.SUMMIT_LENGTH + 5.1
	_part(self, "BufferStop").position = Vector3(Trials.road_center_x(end_s), 0.0, -end_s)
	var st := Node3D.new()
	st.position = Vector3(bay_x + 11.65, 0.0, -bay_s)
	add_child(st)
	_part(st, "MountainStation")
	# Both hands turn on one shaft in front of the dial facing the train.
	_station_minute = _part(st, "ClockMinute")
	_station_hour = _part(st, "ClockHour")
	_station_minute.position = Vector3(0.0, 5.42, 5.92)
	_station_hour.position = _station_minute.position
	var trolley := _part(st, "BellhopTrolley")
	trolley.position = Vector3(-4.26, 0.0, 0.0)
	_trolley_top = st.position + trolley.position + Vector3.UP * 0.48


func _build_alpine_scenery() -> void:
	# Vast shimmering Aurora Borealis curtain over the alpine horizon.
	_aurora_mat = _stage.build_aurora_ribbon(self, Vector3(0.0, 34.0, -255.0), 190.0, 38.0)
	# Snow-capped alpine mountain range ringing the left & horizon skyline.
	var mtn_m: StandardMaterial3D = _stage.paint(Color("18294a"), false, 0.10, 0.82)
	var snow_m: StandardMaterial3D = _stage.paint(_stage.SNOW, false, 0.05, 0.55)
	var peaks := [
		[Vector3(-72.0, -16.0, -70.0), 28.0, 52.0],
		[Vector3(-82.0, -18.0, -145.0), 34.0, 66.0],
		[Vector3(-54.0, -16.0, -225.0), 38.0, 74.0],
		[Vector3(12.0, -16.0, -268.0), 42.0, 78.0],
		[Vector3(78.0, -16.0, -220.0), 34.0, 62.0],
		[Vector3(64.0, -14.0, -110.0), 26.0, 48.0],
	]
	var peak_limit := 4 if _low else peaks.size()
	for i in peak_limit:
		var pos: Vector3 = peaks[i][0]
		var r: float = float(peaks[i][1])
		var h: float = float(peaks[i][2])
		_stage.cyl(self, 0.25, r, h, pos + Vector3(0.0, h * 0.5, 0.0), mtn_m, 7)
		_stage.cyl(self, 0.20, r * 0.44, h * 0.42, pos + Vector3(0.0, h * 0.79, 0.0), snow_m, 7)
	# Anchor the firs to individual outcrops outside the parapet.
	var ts := 10.0
	while ts < Trials.BAY_S_MIN - 15.0:
		var base := Trials.road_world_pos(ts, 10.0)
		_stage.cyl(self, 1.65, 3.13, 16.0, base + Vector3.DOWN * 8.0, mtn_m, 8)
		var pine := _part(self, "SnowPine")
		pine.position = base
		pine.scale = Vector3.ONE * 2.6
		ts += 26.0 if _low else 15.0


func _build_train(x: float, y: float) -> void:
	# Keep the entire consist on its own viaduct, including in the model room.
	var stone_m: StandardMaterial3D = _stage.paint(Color("35425e"), false, 0.14, 0.74)
	_stage.box(self, Vector3(2.8, 1.4, 252.0), Vector3(x, y - 0.7, -115.0), stone_m)
	for p in (7 if _low else 13):
		var pz := 8.0 - float(p) * (40.0 if _low else 20.0)
		_stage.box(self, Vector3(2.4, 16.0, 2.2), Vector3(x, y - 9.4, pz), stone_m)
	_distant_train = Node3D.new()
	add_child(_distant_train)
	_distant_train.position = Vector3(x, y, -42)
	Props.place(_distant_train, ENGINE, Vector3.ZERO, 0.72, PI / 2)
	for coach in 3:
		Props.place(_distant_train, PULLMAN, Vector3(0, 0, 7.65 * (coach + 1)), 0.72, PI / 2)


func _build_collector_cab() -> void:
	_collector.name = "RailCollector"
	add_child(_collector)
	_collector.add_child(_cab_body)
	_part(_collector, "AxleFrame")
	for side: String in ["L", "R"]:
		for i in 3:
			_drivers.append(_part(_collector, "DriveWheel%s%d" % [side, i]))
		_rods.append(_part(_collector, "CouplingRod" + side))
	for title: String in ["ObservationCab", "BrassBoiler", "NorthStarNose", "Firebox",
			"Snowplow", "HeadlampL", "HeadlampR", "PressureGauges"]:
		_part(_cab_body, title)
	_pressure = _part(_cab_body, "PressureNeedle")
	_speed = _part(_cab_body, "SpeedNeedle")
	_wheel = _part(_cab_body, "Handwheel")
	_brake_lever = _part(_cab_body, "BrakeLever")
	_brake_lamp_mat = _stage.unique_paint(Color("481d24"), true)
	_stage.sphere(_cab_body, 0.036, Vector3(0, 1.383, 0.511), _brake_lamp_mat, 12)
	for i in 6:
		var mat: StandardMaterial3D = _stage.unique_paint(_stage.MINT, true)
		var h := 0.028 + float(i) * 0.016
		_stage.box(_cab_body, Vector3(0.038, h, 0.012), Vector3(0.431 + i * 0.055, 1.477 + h * 0.5, 0.509), mat)
		_dash_bars.append(mat)
	_suitcase = _part(self, "Suitcase101")


func _update_drive(trial: Trials, clock: float) -> void:
	# Use actual stage displacement, including curvature and lane changes.
	# The sign of ds also handles reverse and the end-stop rebound.
	var pos := Trials.road_world_pos(trial.cart_s, trial.cart_lat)
	var ds := trial.cart_s - _last_s
	if not trial.started:
		_phase = 0.0
	elif not is_zero_approx(ds):
		_phase = fposmod(_phase - signf(ds) * pos.distance_to(_collector.position) / TREAD_RADIUS, TAU)
	_last_s = trial.cart_s
	_collector.position = pos
	# Near the wall, align the long nose with the track. Do not lag the
	# simulation's lateral position or let the camera slide through pillars.
	var steering := 1.0 - smoothstep(3.0, Trials.DRIVE_MAX_LAT, absf(trial.cart_lat))
	var slope := Trials.road_slope_dx_ds(trial.cart_s)
	_collector.rotation.y = -atan(slope + tan(trial.cart_heading) * steering)
	for side in 2:
		var angle := _phase + float(side) * PI * 0.5
		for axle in 3:
			_drivers[side * 3 + axle].rotation.x = angle
		# Parallel rods follow the three quartered crankpins, never the cab.
		_rods[side].position.y = TREAD_RADIUS - CRANK_THROW * sin(angle)
		_rods[side].position.z = CRANK_THROW * cos(angle)
	var speed := clampf(absf(trial.cart_speed) / (15.8 if _quiet else 18.4), 0.0, 1.0)
	if not _quiet:
		_cab_body.position.y = speed * 0.005 * sin(clock * 34.0)
		_cab_body.rotation.x = -0.006 * trial.cart_brake_lever + 0.005 * trial.drift_hit_glow
		_cab_body.rotation.z = trial.cart_steer * speed * 0.008
	_wheel.rotation.z = -trial.cart_steer * 0.92
	_brake_lever.rotation.x = lerpf(-0.19, 0.56, trial.cart_brake_lever)
	_brake_lamp_mat.albedo_color = Color("ff4c43") if trial.cart_braking or trial.won else Color("481d24")
	_speed.rotation.z = lerpf(2.32, -2.32, speed)
	_pressure.rotation.z = 1.16 - 2.6 * speed + 0.54 * trial.cart_brake_lever
	for i in _dash_bars.size():
		var lit := speed >= float(i + 1) / 6.0 - 0.12
		_dash_bars[i].albedo_color = (_stage.GOLD if i >= 4 else _stage.MINT) if lit else Color("1c2e38")


func _update_drifts(trial: Trials, delta: float) -> void:
	var inverse := _collector.transform.inverse()
	for i in _drift_nodes.size():
		var host := _drift_nodes[i]
		var distance := -host.position.z - trial.cart_s
		if _ice_blocks.has(i):
			# One drop per attempt. Land well before the player can reach
			# the existing drift, even at full throttle. Never rewind on reverse.
			if not trial.started:
				_fall_time[i] = 0.0
			elif distance < 25.0:
				_fall_time[i] = minf(1.0, _fall_time[i] + delta * 1.28)
			var fall := 1.0 if _quiet else _fall_time[i]
			_ice_blocks[i].visible = fall > 0.0
			_ice_blocks[i].position.y = 0.16 + 6.0 * (1.0 - fall * fall)
		# A long plow reaches snow before the simulation's centre point.
		# Bound the remaining radius by distance to the oriented chassis,
		# including the rear when reversing. Keep hit banks packed down.
		var p := inverse * host.position
		var gap := Vector2(maxf(absf(p.x) - 1.05, 0.0), maxf(absf(p.z + 0.21) - 1.99, 0.0))
		var radius := float(Trials.DRIFT_SPECS[i][2])
		var remaining := minf(radius * (1.0 - trial.drift_squash[i]), gap.length() / 1.06)
		host.visible = remaining > 0.025
		host.scale = Vector3.ONE * maxf(0.025, remaining)


func _update_delivery(trial: Trials) -> void:
	_bay_sign.visible = not trial.won and trial.cart_s < Trials.BAY_S_MIN
	if trial.won:
		_bay_mat.albedo_color = _stage.GOLD
	elif trial.in_delivery_bay():
		_bay_mat.albedo_color = _stage.MINT.lightened(0.22)
	else:
		_bay_mat.albedo_color = _stage.MINT.darkened(0.18)
	# Move a single suitcase. Lift out of the rack before crossing the
	# handrail, then descend between the trolley uprights.
	var tray := _collector.transform * _cab_body.transform * TRAY
	var t := trial.suitcase_unload
	if _quiet and trial.won:
		t = 1.0
	var slide := smoothstep(0.22, 0.78, t)
	var lift := smoothstep(0.0, 0.31, t)
	var lower := smoothstep(0.74, 1.0, t)
	var outside := _collector.transform * Vector3(1.55, 2.3, TRAY.z)
	var at := tray.lerp(outside, smoothstep(0.09, 0.28, t)).lerp(_trolley_top, slide)
	at.y = lerpf(lerpf(tray.y, 3.72, lift), _trolley_top.y, lower)
	_suitcase.position = at
	_suitcase.rotation = (_collector.basis * _cab_body.basis).get_euler() * (1.0 - slide)
	_suitcase.scale = Vector3.ONE * (1.0 + slide)


func present(trial: Trials, clock: float, delta: float) -> void:
	var t_anim := 0.0 if _quiet else clock
	if _aurora_mat:
		_aurora_mat.set_shader_parameter("phase", t_anim)
		_aurora_mat.set_shader_parameter("boost", 1.0 if trial.won else float(trial.arch_passed) * 0.2)
	# One continuous crossing over the entire attempt, without a visible wrap.
	var elapsed := trial.cart_clock
	_distant_train.position.z = -40.0 if _quiet else -40.0 - elapsed * 4.2
	var minute := t_anim * (1.2 if trial.won else 0.15)
	_station_minute.rotation.z = -minute
	_station_hour.rotation.z = -minute / 12.0 - 0.9
	_update_drive(trial, t_anim)
	_update_drifts(trial, delta)
	_update_delivery(trial)
	for i in _mail.size():
		_mail[i].visible = not trial.mail_taken[i]
		_mail[i].rotation.y = 0.0 if _quiet else 0.35 * sin(clock * 1.7 + i)
	for i in _arch_mats.size():
		var mat := _arch_mats[i]
		var active := i == trial.arch_passed
		mat.albedo_color = _stage.MINT if i < trial.arch_passed else _stage.AURORA_GREEN
		if active:
			mat.albedo_color = _stage.GOLD
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = 0.4 if _quiet else 0.4 + trial.arch_glow[i] * 1.65
	if trial.won:
		# Cut outside on delivery instead of tracking through the cab roof.
		var end_eye := Vector3(-5.1, 4.3, -trial.cart_s - 9.3)
		var train_dir := end_eye.direction_to(_collector.position + Vector3.UP * 1.4)
		var focus := end_eye + train_dir + end_eye.direction_to(_trolley_top + Vector3.UP * 0.6)
		_stage.aim_camera(position + end_eye, position + focus)
	else:
		var eye := position + _collector.transform * EYE
		_stage.aim_camera(eye, eye + _collector.basis * Vector3(0, -2.62, -13))
