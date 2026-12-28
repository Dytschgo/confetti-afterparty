extends "res://game/scale/activities/ocean/stage.gd"
## The launch, channel marks and lantern all use the trial's local sea level.
const ISLAND := preload("res://assets/props/minigames/ocean_island.glb")
const EYE := Vector3(0, 4.65, 9.6)
const HALF_KEEL := 0.72
const MARK_CLEARANCE := 1.08 # Hull, buoy collar and allowance for trim.
const RIVAL_INKS := [Color("36dfcb"), Color("ff577c"), Color("ffba42")]
const CURRENT_RING := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float clock;
void fragment() {
	vec2 p = (UV - 0.5) * 2.6;
	float radius = length(p);
	float edge = abs(radius - 1.0);
	float aa = max(0.012, fwidth(radius));
	float rim = 1.0 - smoothstep(0.048, 0.048 + aa, edge);
	float light = 0.5 + 0.5 * cos(atan(p.y, p.x) * 6.0 - clock * 3.6);
	float brass = smoothstep(0.76, 0.87, light);
	float arrow = abs(abs(p.y - 0.46 * abs(p.x) + 0.12) - 0.14);
	float chevrons = (1.0 - smoothstep(0.055, 0.055 + aa, arrow))
			* (1.0 - smoothstep(0.38, 0.38 + aa, abs(p.x)));
	vec3 ink = mix(vec3(0.03, 1.0, 0.88), vec3(1.0, 0.70, 0.12), max(brass, chevrons));
	ink += vec3(0.5) * (1.0 - smoothstep(0.0, 0.035, edge));
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink, vec3(2.2));
	ALPHA = max(chevrons, max(rim, 0.68 * exp(-edge * 12.0)));
}
"""
const WAKE_FOAM := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float boost;
uniform float clock;
varying vec2 patch_origin;
""" + SEA_NOISE + """
void vertex() {
	patch_origin = MODEL_MATRIX[3].xz;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	vec2 p = patch_origin * 3.2 + q * vec2(1.45, 2.4 + boost) + vec2(0.0, clock * 0.86);
	float froth = noise_gradient(p).x;
	float spray = noise_gradient(p * 3.4 + 4.1).x;
	float rim = length(q) + (froth - 0.5) * 0.36;
	float feather = 1.0 - smoothstep(0.24, 0.99, rim);
	vec3 tint = mix(vec3(0.43, 0.89, 0.88), vec3(0.02, 1.12, 1.05), boost);
	vec3 ink = mix(tint, vec3(1.0, 1.0, 0.96),
			smoothstep(0.29, 0.89, froth * 0.61 + spray * 0.39 + boost * 0.12));
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink, vec3(2.2));
	ALPHA = feather * (0.28 + 0.69 * smoothstep(0.21, 0.68, spray + boost * 0.18));
}
"""
const SHAFT := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, fog_disabled;
varying float reach;
void vertex() {
	reach = smoothstep(1.06, 17.5, VERTEX.z);
}
void fragment() {
	float rim = smoothstep(0.0, 0.35, abs(dot(NORMAL, VIEW)));
	ALBEDO = vec3(1.0, 0.77, 0.34);
	ALPHA = (1.0 - reach) * (0.08 + 0.24 * rim);
}
"""
const GUIDE_CHEVRON := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float clock;
uniform float pulse;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Forward-pointing chevron (-Z is UV.y = 0 -> p.y = -1).
	float v = abs(p.y - 0.55 * abs(p.x) + 0.18);
	float aa = max(0.02, fwidth(v));
	float bar = (1.0 - smoothstep(0.14, 0.14 + aa, v)) * (1.0 - smoothstep(0.76, 0.88, abs(p.x)));
	float outer = exp(-v * 6.5) * (1.0 - smoothstep(0.70, 0.96, abs(p.x)));
	vec3 ink = mix(vec3(0.32, 1.0, 0.88), vec3(1.0, 0.82, 0.34), pulse);
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink, vec3(2.2));
	ALPHA = clamp(bar * 0.88 + outer * 0.32, 0.0, 0.92) * (0.65 + 0.35 * pulse);
}
"""
const GATE_BEAM := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
void fragment() {
	float edge = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	float fade_y = (1.0 - smoothstep(0.05, 1.0, UV.y)) * smoothstep(0.0, 0.18, UV.y);
	vec3 ink = mix(vec3(0.25, 0.96, 0.88), vec3(1.0, 0.84, 0.36), clamp(UV.y, 0.0, 1.0));
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink, vec3(2.2));
	ALPHA = edge * edge * fade_y * 0.38;
}
"""
const BOOST_RIBBON := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform float power;
uniform float clock;
void fragment() {
	float u = abs(UV.x * 2.0 - 1.0);
	float v = clamp(UV.y, 0.0, 1.0);
	// Taper width smoothly toward the rear tail and feather edges so it reads as mist/slipstream.
	float taper = smoothstep(0.0, 0.16, v) * (1.0 - smoothstep(0.32, 1.0, v));
	float core = clamp(1.0 - u / max(0.18, taper + 0.12), 0.0, 1.0);
	float streak = 0.72 + 0.28 * sin(v * 24.0 - clock * 18.0);
	vec3 ink = mix(vec3(0.18, 0.95, 1.0), vec3(1.0, 0.88, 0.42), smoothstep(0.4, 1.0, 1.0 - v));
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink, vec3(2.2));
	ALPHA = core * core * taper * streak * power * 0.72;
}
"""
var _boat := Node3D.new()
var _buoys: Array[MeshInstance3D] = []
var _pennants: Array[MeshInstance3D] = []
var _features: Array[MeshInstance3D] = []
var _guides: Array[MeshInstance3D] = []
var _guide_paint := ShaderMaterial.new()
var _gate_beams: Array[MeshInstance3D] = []
var _boost_streaks: Array[MeshInstance3D] = []
var _boost_ribbon_mat := ShaderMaterial.new()
var _ring_paint := ShaderMaterial.new()
var _ramp_sea := Shader.new()
var _wake: Array[MeshInstance3D] = []
var _track: Array[Vector2] = []
var _skyline: MeshInstance3D
var _clouds: MeshInstance3D
var _optic: MeshInstance3D
var _arrival: MeshInstance3D
var _hoist := 0.0
var _last_log := 0.0
var _headland := Node3D.new()
var _water_plane: MeshInstance3D
var _rivals: Array[MeshInstance3D] = []
var _pass_side := PackedFloat32Array([0.0, 0.0, 0.0])
var _rival_flags: Array[MeshInstance3D] = []
var _spray: Array[MeshInstance3D] = []
var _foam := ShaderMaterial.new()
var _rival_foam: ShaderMaterial
var _burst: MultiMeshInstance3D
var _water_step := 1.0


func build() -> void:
	frame(EYE, Vector3(0, 2.08, 0), 55.0)
	if mapped:
		position.y = Art.WATER
		game.use_harbour()
	# This camera sees only the marine layer, including its own horizon.
	_horizon()
	sea(0.0, true)
	if low:
		# Limit interpolation error between the shader vertices and swell().
		var plane := (get_node("Water") as MeshInstance3D).mesh as PlaneMesh
		plane.subdivide_width = 139
		plane.subdivide_depth = 147
	_water_plane = get_node("Water") as MeshInstance3D
	var sea_mesh := _water_plane.mesh as PlaneMesh
	_water_step = sea_mesh.size.y / (sea_mesh.subdivide_depth + 1)
	var model := ISLAND.instantiate() as Node3D
	_island(model)
	_channel(model)
	_currents()
	_build_guidance()
	_boat.name = "MailBoat"
	add_child(_boat)
	_mount(model, "PilotCutter", "Cutter", Vector3.ZERO, _boat)
	# Sleek tapered hydro-boost slipstream ribbons flanking the stern.
	var streak_mesh := PlaneMesh.new()
	streak_mesh.size = Vector2(0.38, 2.6)
	_boost_ribbon_mat.shader = Shader.new()
	_boost_ribbon_mat.shader.code = BOOST_RIBBON
	for side: float in [-1.0, 1.0]:
		var ribbon := part("BoostStreak%d" % int(side), streak_mesh, true, _boat)
		ribbon.material_override = _boost_ribbon_mat
		ribbon.position = Vector3(side * 0.74, 0.22, 1.35)
		ribbon.rotation = Vector3(0.06, side * 0.12, side * 0.32)
		ribbon.visible = false
		_boost_streaks.append(ribbon)
	for i in RIVAL_INKS.size():
		var rival := _mount(model, "PilotCutter", "Racer%d" % i, Vector3.ZERO)
		if rival.mesh and rival.mesh.get_surface_count() > 0:
			var base_mat := rival.mesh.surface_get_material(0)
			var paint := (base_mat.duplicate() as StandardMaterial3D) if base_mat is StandardMaterial3D else StandardMaterial3D.new()
			paint.albedo_color = Color.WHITE.lerp(RIVAL_INKS[i], 0.42)
			rival.set_surface_override_material(0, paint)
		# Crisp colored racing pennant on top of each rival mast for instant readability
		var q := BoxMesh.new()
		q.size = Vector3(0.06, 0.24, 0.56)
		var flag := part("RacingFlag%d" % i, q, true, rival)
		var fm := StandardMaterial3D.new()
		fm.albedo_color = RIVAL_INKS[i]
		fm.emission_enabled = true
		fm.emission = RIVAL_INKS[i]
		fm.emission_energy_multiplier = 0.55
		flag.material_override = fm
		flag.position = Vector3(0.0, 1.82, 0.28)
		flag.rotation.y = 0.6
		_rival_flags.append(flag)
		_rivals.append(rival)
	model.free()
	# The wake is a driving lane, including with motion effects disabled.
	var fleck := PlaneMesh.new()
	fleck.size = Vector2(0.46, 0.98)
	_foam.shader = Shader.new()
	_foam.shader.code = WAKE_FOAM
	_rival_foam = _foam.duplicate() as ShaderMaterial
	for i in 3 * 12:
		var fleck_piece := part("Spray%d" % i, fleck, true)
		fleck_piece.material_override = _rival_foam
		_spray.append(fleck_piece)
	if not game.reduced:
		for i in (20 if low else 40):
			var piece := part("Wake%d" % i, fleck, true)
			piece.material_override = _foam
			_wake.append(piece)
		# Pool the droplets in one draw, in hull space so the fan banks
		# with the cutter. No particles or independent animation clocks.
		var drop := SphereMesh.new()
		drop.radius = 0.032
		drop.height = 0.11
		drop.radial_segments = 6
		drop.rings = 3
		var mist := MultiMesh.new()
		mist.transform_format = MultiMesh.TRANSFORM_3D
		mist.mesh = drop
		mist.use_colors = true
		mist.instance_count = 30 if low else 72
		_burst = MultiMeshInstance3D.new()
		_burst.name = "BoostSpray"
		_burst.multimesh = mist
		_burst.layers = LAYER
		_burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_burst.material_override = _glass
		_boat.add_child(_burst)

# Copy only the mesh reference. Repeated skerries, arches and marks share the
# imported surfaces. No material override or world-space baking of moving parts.
func _mount(model: Node3D, source: String, title: String, at: Vector3,
		parent: Node3D = null) -> MeshInstance3D:
	var original := model.find_child(source, true, false) as MeshInstance3D
	var piece := part(title, original.mesh, false, parent)
	piece.material_override = null
	piece.position = at
	return piece

func _horizon() -> void:
	# Separate, overlapping promontories leave a stretch of open sea around
	# the lighthouse and a lower saddle under the sun to port.
	var rng := RandomNumberGenerator.new()
	rng.seed = 6317
	for side: int in [-1, 1]:
		for i in 17:
			var angle := side * (0.17 + i * 0.067)
			var height := 7.5 + 4.2 * sin(5.2 * angle + 0.3) + rng.randf_range(0.0, 3.6)
			_crag(rng, angle, 131.0, rng.randf_range(8.0, 15.0), height, 0.68)
		for i in 12:
			var angle := side * ((0.46 if side < 0 else 0.29) + i * 0.071)
			var height := 6.5 + 7.8 * sin(i * 0.46) + rng.randf_range(0.0, 4.0)
			var radius := 97.0 + 7.0 * cos(i * 0.74)
			_crag(rng, angle, radius, rng.randf_range(5.5, 10.5), maxf(3.0, height), 0.32)
			_crag(rng, angle - side * 0.036, radius - 7.0, 4.6, maxf(1.5, height * 0.46), 0.24)
	_skyline = bake("Skyline", true)
	# A single moving mesh with overlapping, softly shaded cumulus lobes.
	for bank: Vector3 in [Vector3(-91, 19, -89), Vector3(-65, 12, -105),
			Vector3(-20, 16, -121), Vector3(18, 10, -118), Vector3(53, 21, -110),
			Vector3(85, 14, -90), Vector3(109, 24, -59)]:
		var size := rng.randf_range(0.76, 1.17)
		for i in 7:
			var h := (1.3 + 3.9 * sin(PI * i / 6.0)) * rng.randf_range(0.59, 1.15)
			var offset := Vector3((i - 3) * 3.45, h * 0.56, rng.randf_range(-2.0, 2.0))
			_cloud_puff(bank + offset * size, Vector3(5.5, h, 3.9) * size)
	_clouds = bake("CloudBanks", true, _skyline)

func _crag(rng: RandomNumberGenerator, angle: float, radius: float, width: float,
		height: float, haze: float) -> void:
	var axes := Basis(Vector3.UP, -angle)
	var centre := axes * Vector3.FORWARD * radius
	var crown := centre + Vector3.UP * height
	var mist := Color("c0d4dd")
	var rim := PackedVector3Array()
	var count := 7 if low else 11
	for i in count:
		var a := TAU * i / count
		var ledge := Vector3(width * cos(a), 0, width * 0.61 * sin(a))
		var point := axes * ledge * rng.randf_range(0.76, 1.16)
		rim.append(crown + point - Vector3.UP * height * rng.randf_range(0.09, 0.36))
	for i in count:
		var a := rim[i]
		var b := rim[(i + 1) % count]
		var foot_a := centre + (a - crown) * Vector3(1.34, 0, 1.34) - Vector3.UP * 2.0
		var foot_b := centre + (b - crown) * Vector3(1.34, 0, 1.34) - Vector3.UP * 2.0
		var normal := Vector3.UP.cross(b - a).normalized()
		var bounce := 0.18 - 0.14 * normal.x
		var sun := clampf(bounce + normal.dot(SUN_BEARING.normalized()) * 0.88, bounce, 1.0)
		var rock := Color("486581").lerp(Color("edb677"), sun).lerp(mist, haze)
		var grass := Color("538b74").lerp(Color("b4c772"), sun).lerp(mist, haze)
		var shelf_a := a.lerp(crown, 0.23) + Vector3.UP * height * 0.052
		var shelf_b := b.lerp(crown, 0.23) + Vector3.UP * height * 0.052
		face(foot_a, foot_b, b, a, rock)
		face(a, b, shelf_b, shelf_a, rock.lerp(grass, 0.44))
		triangle(shelf_a, shelf_b, crown, grass)

func _cloud_puff(at: Vector3, radii: Vector3) -> void:
	var slices := 8 if low else 14
	var rings := 5 if low else 8
	var previous := PackedVector3Array()
	for j in rings + 1:
		var lat := PI * (float(j) / rings - 0.5)
		var row := PackedVector3Array()
		for i in slices:
			var lon := TAU * i / slices
			row.append(Vector3(cos(lon) * cos(lat), sin(lat), sin(lon) * cos(lat)))
		if j > 0:
			for i in slices:
				var k := (i + 1) % slices
				for point: Vector3 in [previous[i], row[i], row[k], previous[i], row[k], previous[k]]:
					var light := smoothstep(-0.87, 0.53, point.y - point.x * 0.29)
					_surface.set_color(Color("b6d1e6").lerp(Color("fff7df"), light))
					_surface.set_normal(point)
					_surface.add_vertex(at + point * radii)
		previous = row

func _island(model: Node3D) -> void:
	add_child(_headland)
	# Keep the assembled offsets of the cliff, buildings, gallery and pier.
	for title: String in ["SeaCliffs", "KeepersHouse", "LandingPier", "Lighthouse",
			"IronGallery", "LanternRoom", "FresnelLens"]:
		var offset := (model.find_child(title, true, false) as Node3D).position
		var piece := _mount(model, title, "Arrival" + title, offset, _headland)
		if title == "FresnelLens":
			_optic = piece
	# Local +Z clears the glazing before the beam starts. A shared pivot
	# keeps its axis locked to the bull's-eye throughout each revolution.
	var shaft := _mount(model, "BeaconBeam", "LightRoom", Vector3.ZERO, _optic)
	var glow := ShaderMaterial.new()
	glow.shader = Shader.new()
	glow.shader.code = SHAFT
	shaft.material_override = glow
	var shore := PackedVector4Array()
	shore.resize(64)
	shore.fill(Vector4(1000, 1000, 1000, 1000))
	for index: int in game.arches:
		var gate: Vector2 = game.course[index]
		_mount(model, "SeaArch", "Arch%d" % index, Vector3(gate.x, 0, -gate.y))
	# Their maximum radius is 3.6 m. Keep out of the full +/-8.6 m
	# channel even at full rudder and leave the arch foundations clear.
	for i in ceili(game.course[-1].y / 15.0):
		var side := 1.0 if i % 2 else -1.0
		var at := Vector3(side * (16.4 + 1.5 * sin(i * 1.9)), 0, -6.0 - 15.0 * i)
		var arch := Vector2(1000, 1000)
		for index: int in game.arches:
			var gate: Vector2 = game.course[index]
			if absf(at.z + gate.y) < 5.0:
				at.x += side * 5.0
			if absf(at.z + gate.y) < 15.0:
				arch = gate
		shore[i] = Vector4(at.x, -at.z, arch.x, arch.y)
		var rock := _mount(model, "Skerries", "Reef%d" % i, at)
		rock.rotation.y = i * 2.18
		rock.scale.y = 1.0 + 0.63 * absf(cos(i * 1.94))

	_water.set_shader_parameter("shore_rows", shore)
	_water.set_shader_parameter("island_centre", Vector2(3.6, game.course[-1].y + 19.0))

func _channel(model: Node3D) -> void:
	# Raise the cutter's sealed-envelope badge on the receiving pier.
	box(Vector3(0.82, 0, 0), Vector3(1.64, 1.07, 0.059), BLUE)
	box(Vector3(0.82, 0, 0.04), Vector3(1.32, 0.76, 0.04), MILK)
	for x: float in [0.16, 1.48]:
		beam(Vector3(x, 0.34, 0.075), Vector3(0.82, -0.09, 0.075), 0.064, BLUE)
	rod(Vector3(0.82, -0.09, 0.11), Vector3(0.82, -0.09, 0.15), 0.14, RED)
	_arrival = bake("ArrivalFlag", true)
	for side: int in [-1, 1]:
		var source := "PortCan" if side < 0 else "StarboardCone"
		# The lit flags on the current pair point inwards.
		rod(Vector3.UP * 1.56, Vector3.UP * 2.51, 0.041, GOLD)
		var tip := Vector3(-side * 0.94, 2.22, 0)
		triangle(Vector3.UP * 1.94, tip, Vector3.UP * 2.5, GOLD)
		triangle(Vector3(-side * 0.13, 2.11, 0.01), tip + Vector3.BACK * 0.01,
			Vector3(-side * 0.13, 2.34, 0.01), MILK)
		rod(Vector3.UP * 1.71, Vector3.UP * 1.81, 0.151, GREEN)
		var flag := bake("Signal%d" % side, true)
		for i in game.goal():
			var title := "Buoy%d" % side if i == 0 else "Mark%d_%d" % [i, side]
			_buoys.append(_mount(model, source, title, Vector3.ZERO))
			var pennant := flag if i == 0 else part("Pennant%d_%d" % [i, side], flag.mesh, true)
			_pennants.append(pennant)

func _currents() -> void:
	var hoop := QuadMesh.new()
	hoop.size = Vector2.ONE * Trials.RING_RADIUS * 2.6
	_ring_paint.shader = Shader.new()
	_ring_paint.shader.code = CURRENT_RING
	var crest := _wave_mesh()
	for leg in range(1, game.goal()):
		var mark := game.feature_at(leg)
		var ring := leg % 2 == 1
		var piece := part(("CurrentRing%d" if ring else "WakeRoller%d") % leg, hoop if ring else crest, true)
		if ring:
			piece.material_override = _ring_paint
		else:
			# The sea's own shader lifts each ramp on the swell around it.
			var paint := _water.duplicate() as ShaderMaterial
			paint.shader = _ramp_sea
			paint.set_shader_parameter("ramp_at", mark)
			piece.material_override = paint
			piece.extra_cull_margin = 0.5
			if game.reduced:
				piece.scale.y = 0.35
		piece.position = Vector3(mark.x, 0, -mark.y)
		_features.append(piece)

# Height of a ramp over the sea, t along the climb (1 = lip) and u across.
# It is the curve _float_boat() climbs, let down gently at both shoulders.
func _ramp_height(t: float, u: float) -> float:
	var shoulder := (1.0 - smoothstep(0.55, 1.18, absf(u))) * (1.0 - 0.05 * (0.5 + 0.5 * sin(u * 7.0 + 0.8)))
	if t <= 1.0:
		return Trials.ROLLER_HEIGHT * maxf(0.0, t) ** 2 * shoulder
	return Trials.ROLLER_HEIGHT * (1.0 - smoothstep(0.0, 1.0, (t - 1.0) / 0.32)) * shoulder

# What a mark floating over the course has to clear.
func _ramp_lift(x: float, metres: float) -> float:
	var leg := game.score if game.score % 2 == 0 else game.score + 1
	if leg == 0 or leg >= game.goal():
		return 0.0
	var lip := game.feature_at(leg)
	var t := 1.0 - (lip.y - metres) / Trials.ROLLER_LENGTH
	return _ramp_height(t, (x - lip.x) / Trials.ROLLER_WIDTH) * (0.35 if game.reduced else 1.0)

func _wave_mesh() -> ArrayMesh:
	_ramp_sea.code = WATER.replace("shader_type spatial;", "shader_type spatial;\n#define RAMP")
	var columns := 24 if low else 44
	var climb := 14 if low else 26
	var fall := 6 if low else 12
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in climb + fall + 1:
		var t := float(row) / climb if row <= climb else 1.0 + 0.36 * (row - climb) / fall
		for j in columns + 1:
			var u := (2.0 * j / columns - 1.0) * 1.24
			var height := _ramp_height(t, u)
			# The border dips under the surface so that no edge shows. Its
			# normals ignore the dip and keep the slope of open water.
			var border := maxf(maxf(1.0 - t / 0.10, (t - 1.28) / 0.08), (absf(u) - 1.14) / 0.10)
			var across := (_ramp_height(t, u + 0.01) - _ramp_height(t, u - 0.01)) / (0.02 * Trials.ROLLER_WIDTH)
			var ahead := (_ramp_height(t + 0.01, u) - _ramp_height(t - 0.01, u)) / (0.02 * Trials.ROLLER_LENGTH)
			tool.set_normal(Vector3(-across, 1.0, ahead).normalized())
			tool.set_uv(Vector2(0.8 * t if t <= 1.0 else 0.8 + 0.2 * (t - 1.0) / 0.36, height / Trials.ROLLER_HEIGHT))
			tool.add_vertex(Vector3(u * Trials.ROLLER_WIDTH, height + 0.012 - 0.09 * clampf(border, 0.0, 1.0),
				(1.0 - t) * Trials.ROLLER_LENGTH))
			if row > 0 and j > 0:
				var here := row * (columns + 1) + j
				var last := here - columns - 1
				for k: int in [last - 1, here - 1, here, last - 1, here, last]:
					tool.add_index(k)
	return tool.commit()

func _build_guidance() -> void:
	_guide_paint.shader = Shader.new()
	_guide_paint.shader.code = GUIDE_CHEVRON
	var chevron := PlaneMesh.new()
	chevron.size = Vector2(1.85, 1.45)
	for i in 4:
		var g := part("GateGuide%d" % i, chevron, true)
		g.material_override = _guide_paint
		_guides.append(g)
	var beam_mat := ShaderMaterial.new()
	beam_mat.shader = Shader.new()
	beam_mat.shader.code = GATE_BEAM
	var shaft := QuadMesh.new()
	shaft.size = Vector2(0.46, 5.2)
	for side in 2:
		var b := part("GateBeam%d" % side, shaft, true)
		b.material_override = beam_mat
		_gate_beams.append(b)

func _update_guidance(at: Vector2) -> void:
	if game.won:
		for g in _guides:
			g.visible = false
		for b in _gate_beams:
			b.visible = false
		return
	var target := game.next_pair()
	var span := target.y - at.y
	var pulse := 0.5 if game.reduced else 0.5 + 0.5 * sin(clock * 4.5)
	_guide_paint.set_shader_parameter("clock", clock)
	_guide_paint.set_shader_parameter("pulse", pulse)
	for i in _guides.size():
		var g := _guides[i]
		var frac := (float(i) + 1.0) / float(_guides.size() + 1)
		var y := at.y + maxf(5.5 + i * 4.2, span * frac)
		g.visible = y < target.y - 1.8 and span > 4.0
		if not g.visible:
			continue
		var u := clampf((y - at.y) / maxf(1.0, span), 0.0, 1.0)
		var x := lerpf(at.x, target.x, smoothstep(0.0, 1.0, u))
		var next_u := clampf(u + 0.08, 0.0, 1.0)
		var next_x := lerpf(at.x, target.x, smoothstep(0.0, 1.0, next_u))
		var next_y := at.y + span * next_u
		var rise := _ramp_lift(x, y + 0.7) - _ramp_lift(x, y - 0.7)
		g.position = Vector3(x, swell(x, y) + 0.14 + maxf(_ramp_lift(x, y), _ramp_lift(x, y + 0.7) - rise * 0.5), -y)
		g.rotation = Vector3(atan2(rise, 1.4), -atan2(next_x - x, maxf(0.5, next_y - y)), 0.0)
		var s := 0.85 + 0.25 * (1.0 - frac)
		g.scale = Vector3(s, 1.0, s)
	for s_idx in 2:
		var side := -1.0 if s_idx == 0 else 1.0
		var bx := target.x + side * Trials.BUOY_X
		var b := _gate_beams[s_idx]
		b.visible = true
		b.position = Vector3(bx, swell(bx, target.y) + 3.4, -target.y)

func _float_currents() -> void:
	_ring_paint.set_shader_parameter("clock", clock)
	for i in _features.size():
		var piece := _features[i]
		var ring := i % 2 == 0
		var d := -piece.position.z
		var gap := d - game.distance
		piece.visible = gap < 76.0 and gap > (0.0 if ring else -7.0)
		if piece.visible:
			if ring:
				piece.position.y = swell(piece.position.x, d) + 1.06
			else:
				(piece.material_override as ShaderMaterial).set_shader_parameter("clock", clock)

func _boost_spray() -> void:
	var splash := smoothstep(0.0, 0.38, game.splash_left)
	var gold := smoothstep(0.0, 0.32, game.ring_flash)
	var power := maxf(game.surge, maxf(splash, gold))
	_burst.visible = power > 0.04 and game.speed > 0.1 and game.boat_air <= 0.0
	if not _burst.visible:
		return
	var mist := _burst.multimesh
	for i in mist.instance_count:
		var side := -1.0 if i % 2 else 1.0
		var phase := fposmod(clock * (2.5 + 0.37 * (i % 4)) + i * 0.618, 1.0)
		var height := 0.48 + 0.28 * sin(i * 2.71) + splash * 0.84 + gold * 0.54
		var arc := 4.0 * height * phase * (1.0 - phase)
		var pos := Vector3(side * (0.42 + phase * (1.05 + 0.35 * cos(i) + splash)),
				0.11 + arc * power, -0.78 + phase * (2.8 + 0.65 * cos(3.1 * i)))
		var tilt := Basis(Vector3.RIGHT, 0.61 + phase * 1.83)
		var size := power * (1.45 + splash * 0.65 - phase * 0.86)
		var tint := FOAM if i % 3 == 0 else Color.WHITE
		mist.set_instance_color(i, tint.lerp(GOLD, gold))
		mist.set_instance_transform(i, Transform3D(tilt.scaled(Vector3.ONE * size), pos))

func _trail() -> void:
	_foam.set_shader_parameter("boost", game.surge)
	_foam.set_shader_parameter("clock", clock)
	_rival_foam.set_shader_parameter("clock", clock)
	_boost_spray()
	var at := Vector2(game.boat_x, game.distance)
	if game.distance < _last_log or game.speed < 0.1:
		_track.clear()
	_last_log = game.distance
	var spacing := (0.44 if low else 0.24) * (1.0 + game.surge * 0.66)
	if game.speed >= 0.1 and game.boat_air <= 0.0 and (_track.is_empty() or _track[0].distance_to(at) >= spacing):
		_track.push_front(at)
		if _track.size() > (_wake.size() >> 1) + 1:
			_track.pop_back()
	for i in _wake.size():
		var j := floori(i * 0.5)
		var piece := _wake[i]
		piece.visible = j + 1 < _track.size()
		if not piece.visible:
			continue
		var tangent := (_track[j] - _track[j + 1]).normalized()
		var side := 1.0 if i % 2 else -1.0
		var fan := (0.61 + j * (0.135 if low else 0.075) * (1.0 + game.surge * 0.66)) * side
		var p := _track[j] - tangent * 0.99 + Vector2(tangent.y, -tangent.x) * fan
		# Only the pair just cleared can intersect the wake.
		for side_index in 2:
			var mark_index := maxi(0, game.score - 1) + side_index * game.goal()
			if mark_index >= _buoys.size():
				continue
			var anchor := _buoys[mark_index].position
			if p.distance_squared_to(Vector2(anchor.x, -anchor.z)) < 0.38:
				piece.hide()
				break
		piece.position = Vector3(p.x, swell(p.x, p.y) + 0.047, -p.y)
		var yaw := -atan2(tangent.x, tangent.y) + side * 0.28
		var offset := Vector2(-sin(yaw), cos(yaw)) * 0.16
		var rise := swell(p.x + offset.x, p.y + offset.y) - swell(p.x - offset.x, p.y - offset.y)
		piece.rotation = Vector3(atan2(rise, 0.32), yaw, 0)
		var tail := 1.0 - smoothstep(0.46, 1.03, float(i) / _wake.size())
		piece.scale.x = (0.36 + minf(0.68, game.speed / 12.0) + game.surge * 1.25) * tail
		piece.scale.z = 1.0 + game.surge * 1.08

# Latch a side until the stern clears. Sample this same curve for the
# hull and wake, without moving the race or its scoring checkpoints.
func _passing_x(i: int, metres: float) -> float:
	var line := game.rival_x(i, metres)
	var blend := 1.0 - smoothstep(2.4, 7.0, absf(metres - game.distance))
	var side: float = _pass_side[i]
	var lane := game.boat_x + side * 2.4
	return lerpf(line, side * maxf(side * line, side * lane), blend)

func _race_boats() -> void:
	for i in _rivals.size():
		var boat := _rivals[i]
		var d := game.rival_distance[i]
		var middle := game.course_x(d)
		if absf(d - game.distance) >= 7.0 or _pass_side[i] == 0.0:
			_pass_side[i] = 1.0 if game.rival_x(i, d) >= game.boat_x else -1.0
		var x := _passing_x(i, d)
		var slope := (_passing_x(i, d + 0.3) - _passing_x(i, d - 0.3)) / 0.6
		# Yield before the buoy collar rather than cutting through the player.
		var fade := 0.0
		if absf(x - middle) > Trials.BUOY_X - MARK_CLEARANCE:
			for gate: Vector2 in game.course:
				var gap := absf(d - gate.y)
				if gap < 5.0:
					fade = (1.0 - smoothstep(2.0, 5.0, gap)) * smoothstep(
						Trials.BUOY_X - MARK_CLEARANCE, Trials.BUOY_X - 0.40, absf(x - gate.x))
					break
		boat.transparency = fade
		boat.visible = fade < 1.0
		_rival_flags[i].transparency = fade
		var turn := atan(slope)
		var hop: float = game.rival_air[i] if i < game.rival_air.size() else 0.0
		var r_boost: float = game.rival_boost[i] if i < game.rival_boost.size() else 0.0
		var r_err: float = game.rival_mistake[i] if i < game.rival_mistake.size() else 0.0
		boat.position = Vector3(x, swell(x, d) + hop, -d)
		var r_pitch := 0.03 + r_boost * 0.08 + hop * 0.22
		var r_roll := (-turn * 0.26 + r_err * 0.16 * sin(clock * 7.0 + i)) if not game.reduced else 0.0
		boat.rotation = Vector3(r_pitch, -turn, r_roll)
		_racing_wake(i, x, d, fade)

func _racing_wake(i: int, x: float, d: float, fade: float) -> void:
	var visible_wake := game.rival_speed[i] > 4.0 and game.rival_air[i] <= 0.08 \
		and d > game.distance - 4.0 and d < game.distance + 45.0 and fade < 1.0
	var previous := Vector2(x, d)
	for j in 6:
		var left := _spray[i * 12 + j * 2]
		var right := _spray[i * 12 + j * 2 + 1]
		left.visible = visible_wake
		right.visible = visible_wake
		if not visible_wake:
			continue
		# Follow the same bend and width used by the charge check. Blend
		# out the cosmetic passing offset within the first three metres.
		var back := lerpf(1.3, Trials.WAKE_LENGTH, j / 5.0)
		var metres := d - back
		var line := game.rival_x(i, metres)
		var at := Vector2(lerpf(x, line, smoothstep(0.0, 3.0, back)), metres)
		var tangent := previous - at
		previous = at
		var fan := lerpf(0.55, Trials.WAKE_WIDTH, smoothstep(0.0, 3.0, back))
		for side in 2:
			var fleck := left if side == 0 else right
			var sx := at.x + (-fan if side == 0 else fan)
			fleck.transparency = fade
			fleck.position = Vector3(sx, swell(sx, metres) + 0.07, -metres)
			fleck.rotation.y = -atan2(tangent.x, tangent.y)
			fleck.scale = Vector3(1.5 if game.drafting == i else 1.0, 1.0, tangent.length() * 1.25)

func _float_boat(at: Vector2, forward: Vector2) -> void:
	var pitch := 0.0
	var roll := 0.0
	var level := swell(at.x, at.y)
	var lift := game.boat_air
	if not game.won and game.score > 0 and game.score % 2 == 0:
		var lip := game.feature_at(game.score)
		var ahead := lip.y - at.y
		if ahead > 0.0 and ahead < Trials.ROLLER_LENGTH:
			var t := 1.0 - ahead / Trials.ROLLER_LENGTH
			var edge := absf(lip.x - at.x) / Trials.ROLLER_WIDTH
			var face_height := Trials.ROLLER_HEIGHT * t * t * (1.0 - smoothstep(0.85, 1.13, edge))
			lift = face_height * (0.35 if game.reduced else 1.0)
			pitch = lift * 0.42
	if not game.reduced:
		# Sample along the rotated keel and abeam. Positive pitch lifts
		# the -Z bow and positive roll lifts the +X gunwale.
		var bow := at + forward * 0.85
		var stern := at - forward * 0.85
		var right := Vector2(forward.y, -forward.x) * 0.43
		var fore := swell(bow.x, bow.y)
		var aft := swell(stern.x, stern.y)
		level = level * 0.5 + (fore + aft) * 0.25
		pitch += (fore - aft) * 0.34 + 0.003 * game.speed + game.surge * 0.13
		roll = (swell(at.x + right.x, at.y + right.y) - swell(at.x - right.x, at.y - right.y)) * 0.60
		roll -= game.heading * game.speed * 0.014
	if game.boat_air > 0.0:
		pitch = clampf(game.boat_vy * 0.046, -0.16, 0.26) * (0.5 if game.reduced else 1.0)
		roll *= 0.42
	_boat.position = Vector3(at.x, level + lift, -at.y)
	_boat.rotation = Vector3(pitch, -game.heading, roll)
	var boost_vis := game.surge > 0.06 and not game.won and game.speed > 2.0 and game.boat_air <= 0.12
	_boost_ribbon_mat.set_shader_parameter("power", game.surge)
	_boost_ribbon_mat.set_shader_parameter("clock", 0.0 if game.reduced else clock)
	for i in _boost_streaks.size():
		var ribbon := _boost_streaks[i]
		ribbon.visible = boost_vis
		if boost_vis:
			var scale_z := 0.65 + game.surge * 1.05
			ribbon.scale = Vector3(0.75 + game.surge * 0.45, 1.0, scale_z)

func _marks(at: Vector2, forward: Vector2) -> void:
	for i in _buoys.size():
		var index := i % game.goal()
		var side := -1.0 if i < game.goal() else 1.0
		var mark: Vector2 = game.course[index] + Vector2.RIGHT * side * Trials.BUOY_X
		# A miss resets at the gate line, after the bow reaches it. Let the
		# anchored float yield to the hull capsule without moving the scoring
		# line. Recompute from the anchor every tick so retries restore it.
		var delta := mark - at
		if delta.length_squared() < (HALF_KEEL + MARK_CLEARANCE) ** 2:
			# Intersect the ray to the anchor with a straight side or a round
			# end. A head-on approach stays on the bow, even over the keel.
			var ray := forward if delta.is_zero_approx() else delta.normalized()
			var along := absf(ray.dot(forward))
			var across := absf(ray.cross(forward))
			var reach := HALF_KEEL * along + sqrt(MARK_CLEARANCE ** 2 - (HALF_KEEL * across) ** 2)
			if MARK_CLEARANCE * along < HALF_KEEL * across:
				reach = MARK_CLEARANCE / across
			if delta.length() < reach:
				mark = at + ray * reach
		var buoy := _buoys[i]
		buoy.position = Vector3(mark.x, swell(mark.x, mark.y), -mark.y)
		buoy.rotation.z = 0.0 if game.reduced else 0.05 * sin(clock * 1.69 + i)
		var active_gate := index == game.score
		var next_gate := index == game.score + 1
		_pennants[i].visible = active_gate or next_gate
		_pennants[i].transform = buoy.transform
		if active_gate:
			_pennants[i].scale = Vector3.ONE * (1.26 if game.reduced else 1.24 + 0.07 * sin(clock * 6.0))
		elif next_gate:
			_pennants[i].scale = Vector3.ONE * 0.68

func present(delta: float) -> void:
	# Stage adds the other four degrees before applying its aspect correction.
	_lens = 55.0 if game.reduced else 55.0 + 4.5 * game.surge
	super.present(delta)

func _follow(at: Vector2) -> void:
	# Ease back and slightly lower on boost for clean speed feel without shake or roll.
	var approach := smoothstep(-20.0, 0.0, at.y - game.course[-1].y)
	var eye := EYE.lerp(Vector3(0, 4.35, 12.7), approach)
	if not game.reduced:
		eye.z += 1.35 * game.surge
		eye.y -= 0.24 * game.surge
	camera.position = eye + Vector3(at.x, 0, -at.y)
	for index: int in game.arches:
		var arch: Vector2 = game.course[index]
		if at.y < arch.y or at.y > arch.y + eye.z + 5.7:
			continue
		var centre := clampf(at.x, arch.x - 2.65, arch.x + 2.65)
		var cleared := at.y - arch.y - eye.z
		camera.position.x = lerpf(centre, at.x, smoothstep(1.95, 5.7, cleared))
	var focus := Vector3(at.x, lerpf(2.08, 3.48, approach), -at.y)
	camera.basis = Basis.looking_at(focus - camera.position)
	if _skyline:
		_skyline.position = Vector3(camera.position.x, 0, camera.position.z)
		_clouds.position.x = 3.8 * sin(clock * 0.047)

func animate(dt: float) -> void:
	var at := Vector2(game.boat_x, game.distance)
	var forward := Vector2(sin(game.heading), cos(game.heading))
	# Scroll by whole mesh rows, preserving wave phase and vertex locations.
	var origin := 42.0 + snappedf(at.y, _water_step)
	_water_plane.position.z = -origin
	_water.set_shader_parameter("sea_origin", origin)
	_float_boat(at, forward)
	_race_boats()
	_marks(at, forward)
	_float_currents()
	_update_guidance(at)
	if not game.reduced:
		_trail()
	_follow(at)
	# Compress only the distant headland into the camera's depth range.
	var summit := Vector3(3.6, 0, -game.course[-1].y - 19.0)
	var ratio := minf(1.0, 102.0 / (camera.position.z - summit.z))
	_headland.position = camera.position.lerp(summit, ratio)
	_headland.scale = Vector3.ONE * ratio
	_optic.rotation.y = clock * 0.59
	_arrival.visible = game.won
	if game.won:
		_hoist = 1.0 if game.reduced else minf(1.0, _hoist + dt)
		_arrival.position = Vector3(2.47, 1.61 + 1.84 * smoothstep(0.0, 1.0, _hoist), -game.course[-1].y - 4.6)
