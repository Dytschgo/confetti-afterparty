extends Node3D

const INK := Color("#17363c")
const TEAL := Color("#296467")
const CREAM := Color("#e2c29b")
const BRASS := Color("#ad7a3a")
const CORAL := Color("#b64f42")
const CYAN := Color("#68efe7")
const PINK := Color("#ff639e")
const DARK := Color("#172730")
const ITEMS = preload("res://assets/art/party-items.png")
const Field = preload("res://game/paper_field.gd")

var room := 0
var fan_rotor: Node3D
var relic_display: Node3D
var remote_display: Node3D
var gate_sign: Label3D
var station_light: MeshInstance3D
var lane_lights: Node3D
var gate_panel: MeshInstance3D
var stage_status: Label3D
var disco: Node3D
var accent_lights: Node3D

func station() -> Vector2:
	return Vector2(-5.7, 6.0) if room == 0 else Vector2(-8.6, 6.4)

func door() -> Vector2:
	return Vector2(0, -9.1) if room == 0 else Vector2(0, 8.7)

func build(index: int, stress_room := false) -> void:
	room = index
	var dance := index == 1
	var width := Field.STRESS_WIDTH if stress_room else (25.0 if dance else 18.0)
	var depth := Field.STRESS_DEPTH if stress_room else (22.0 if dance else 20.0)
	var wall := DARK if dance else CREAM.darkened(0.22)
	box(Vector3(0, -0.17, 0), Vector3(width, 0.33, depth), CREAM).material_override = floor_material(dance)
	box(Vector3(0, 5.4, 0), Vector3(width, 0.25, depth), INK if dance else CREAM)
	for sign_value in [-1, 1]:
		var side: float = sign_value
		box(Vector3(side * width / 2, 2.65, 0), Vector3(0.32, 5.35, depth), wall)
		box(Vector3(0, 2.65, side * depth / 2), Vector3(width, 5.35, 0.32), wall)
		box(Vector3(side * (width / 2 - 0.17), 0.44, 0), Vector3(0.16, 0.85, depth), INK if dance else TEAL)
		box(Vector3(side * (width / 2 - 0.36), 1.0, 0), Vector3(0.07, 0.075, depth), CYAN if dance else BRASS, dance)
		for z in [-8, -4, 0, 4, 8]:
			box(Vector3(side * (width / 2 - 0.20), 2.65, z), Vector3(0.48, 5.35, 0.32), INK if dance else BRASS.darkened(0.30))
			box(Vector3(side * (width / 2 - 0.48), 2.92, z), Vector3(0.14, 0.73, 0.38), PINK if dance else Color("#ffdbab"), true)
		for x in [-5, 5]:
			var c := Vector3(x, 0, side * 5.2)
			ceiling_fixture(c, dance)
		box(Vector3(0, 4.7, side * (depth / 2 - 0.24)), Vector3(width - 0.5, 0.12, 0.1), PINK if dance else BRASS, dance)
	setup_station()
	setup_gate(dance)
	if dance:
		setup_dance()
	else:
		setup_lobby()

func box(at: Vector3, size: Vector3, color: Color, glow := false, parent: Node3D = self) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = material(color, glow)
	parent.add_child(node)
	node.position = at
	return node

func cylinder(at: Vector3, radius: float, height: float, color: Color, parent: Node3D = self) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	shape.radial_segments = 16
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = material(color)
	parent.add_child(node)
	node.position = at
	return node

func material(color: Color, glow := false) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.84
	if glow:
		result.emission_enabled = true
		result.emission = color
		result.emission_energy_multiplier = 0.50
	return result

func sign_text(value: String, at: Vector3, color: Color, size: float, turn := 0.0) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.pixel_size = size
	label.font_size = 64
	label.outline_size = 6
	label.outline_modulate = Color("#152529")
	label.modulate = color
	label.no_depth_test = false
	add_child(label)
	label.position = at
	label.rotation.y = turn
	return label

func ceiling_fixture(at: Vector3, dance: bool) -> void:
	if dance:
		box(at + Vector3(0, 5.18, 0), Vector3(4.9, 0.15, 0.24), DARK)
		box(at + Vector3(0, 5.07, 0), Vector3(4.4, 0.09, 0.07), CYAN if at.x < 0 else PINK, true)
	else:
		cylinder(at + Vector3(0, 4.90, 0), 0.9, 0.17, BRASS)
		var shade := cylinder(at + Vector3(0, 4.70, 0), 0.72, 0.32, CREAM)
		shade.material_override = material(Color("#ffe6ab"), true)
		cylinder(at + Vector3(0, 4.49, 0), 0.48, 0.13, BRASS)
	var light := OmniLight3D.new()
	light.light_color = Color("#c0fbff") if dance else Color("#fff2d6")
	light.light_energy = 1.12 if dance else 0.8
	light.omni_range = 11.0
	add_child(light)
	light.position = at + Vector3(0, 4.15, 0)

func setup_station() -> void:
	var p := station()
	var base := Vector3(p.x, 0, p.y)
	box(base + Vector3(0, 0.04, 0), Vector3(3.3, 0.08, 2.3), INK)
	box(base + Vector3(0, 0.68, 0.22), Vector3(2.2, 1.25, 0.76), TEAL).material_override = painted(TEAL)
	box(base + Vector3(0, 1.36, 0.22), Vector3(2.3, 0.16, 0.92), BRASS)
	box(base + Vector3(-0.57, 1.45, 0.2), Vector3(0.73, 0.045, 0.51), DARK)
	billboard(base + Vector3(-0.62, 1.75, 0.28), Rect2(0, 0, 657, 584), 0.00102)
	station_light = box(base + Vector3(0, 1.04, -0.19), Vector3(1.85, 0.07, 0.045), CYAN, true)
	var title := sign_text("CLEANUP STATION", base + Vector3(0, 2.73, 0.1), CREAM, 0.0041)
	title.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	var desc := sign_text("UNLOAD   /   SUPPLIES", base + Vector3(0, 2.48, 0.1), CYAN, 0.0027)
	desc.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	relic_display = Node3D.new()
	add_child(relic_display)
	relic_display.position = base + Vector3(0.68, 1.47, 0.15)
	box(Vector3(0, 0.06, 0), Vector3(0.60, 0.11, 0.56), DARK, false, relic_display)
	for x in [-0.15, 0.15]:
		for z in [-0.14, 0.14]:
			cylinder(Vector3(x, 0.17, z), 0.096, 0.073, CORAL, relic_display).rotation.z = PI / 2.0
	box(Vector3(0, 0.25, 0), Vector3(0.36, 0.13, 0.36), BRASS, false, relic_display)
	box(Vector3(-0.02, 0.36, 0.015), Vector3(0.28, 0.17, 0.36), CREAM, false, relic_display).material_override = painted(CREAM)
	box(Vector3(-0.02, 0.52, 0.092), Vector3(0.267, 0.232, 0.21), CREAM, false, relic_display).material_override = painted(CREAM)
	box(Vector3(-0.02, 0.655, 0.092), Vector3(0.275, 0.084, 0.217), TEAL, false, relic_display)
	for i in 4:
		box(Vector3(-0.02, 0.47 + i * 0.047, -0.02), Vector3(0.13, 0.014, 0.018), BRASS, false, relic_display)
	billboard(Vector3(-0.42, 0.40, 0.13), Rect2(739, 0, 573, 592), 0.00052, relic_display)
	relic_display.hide()

func setup_gate(dance: bool) -> void:
	var p := door()
	var back := 0.52 if dance else -0.52
	var surface := Vector3(p.x, 0, p.y + back)
	box(surface + Vector3(0, 1.52, 0.02), Vector3(3.32, 3.02, 0.2), BRASS)
	box(surface + Vector3(0, 1.50, 0.13 * signf(-back)), Vector3(3.1, 2.85, 0.25), INK)
	gate_panel = box(surface + Vector3(0, 1.5, 0.30 * signf(-back)), Vector3(0.06, 2.8, 0.03), CORAL, true)
	var rotation := PI if dance else 0.0
	sign_text("HOTEL LOBBY" if dance else "THE AFTER HOURS", surface + Vector3(0, 3.33, 0.28 * signf(-back)), CREAM, 0.006, rotation)
	gate_sign = sign_text("RETURN" if dance else "DANCE FLOOR", surface + Vector3(0, 2.50, 0.36 * signf(-back)), CYAN, 0.0037, rotation)

func setup_lobby() -> void:
	sign_text("LATE CHECKOUT", Vector3(-4.5, 3.55, -9.64), CREAM, 0.008)
	sign_text("HOTEL  /  RECEPTION", Vector3(-4.5, 2.98, -9.64), Color("#f4dfb5"), 0.0037)
	box(Vector3(-4.65, 0.65, -8.75), Vector3(4.0, 1.27, 1.24), CORAL.darkened(0.36)).material_override = painted(CORAL.darkened(0.36))
	box(Vector3(-4.65, 1.32, -8.75), Vector3(4.12, 0.14, 1.41), BRASS)
	for i in 17:
		box(Vector3(-6.49 + i * 0.23, 0.65, -8.105), Vector3(0.047, 1.15, 0.06), BRASS.darkened(0.36))
	for y in 3:
		for x in 8:
			box(Vector3(-6.35 + x * 0.48, 1.6 + y * 0.34, -9.81), Vector3(0.40, 0.26, 0.08), INK)
	cylinder(Vector3(-4.2, 1.71, -8.6), 0.038, 0.65, BRASS)
	cylinder(Vector3(-4.2, 2.0, -8.6), 0.33, 0.22, TEAL)
	for z in [-6.2, 3.3]:
		booth(Vector3(7.1, 0, z))
		plant(Vector3(8.0, 0, z + 1.75))
	for z in [-3.2, 0.2, 3.6]:
		box(Vector3(-8.77, 2.55, z), Vector3(0.08, 3.03, 2.45), INK)
		box(Vector3(-8.70, 2.55, z), Vector3(0.08, 2.80, 2.27), Color("#86b7b1"), true)
		box(Vector3(-8.65, 2.55, z), Vector3(0.08, 2.88, 0.06), BRASS)
		box(Vector3(-8.64, 2.7, z), Vector3(0.08, 0.065, 2.32), BRASS)
	plant(Vector3(6.8, 0, -8.75))
	billboard(Vector3(7.0, 0.2, 3.5), Rect2(570, 630, 742, 562), 0.0012)

func booth(at: Vector3) -> void:
	box(at + Vector3(0, 0.32, 0), Vector3(1.03, 0.53, 2.7), INK)
	box(at + Vector3(-0.13, 0.63, 0), Vector3(0.87, 0.17, 2.58), CORAL).material_override = painted(CORAL)
	for i in 7:
		box(at + Vector3(0.48, 0.93, -1.14 + i * 0.38), Vector3(0.19, 0.66, 0.35), CORAL)
	cylinder(at + Vector3(-1.27, 0.43, 0), 0.06, 0.86, BRASS)
	cylinder(at + Vector3(-1.27, 0.87, 0), 0.47, 0.08, BRASS)
	paper_cup(at + Vector3(-1.40, 0.98, 0.09), CORAL.lightened(0.22), 0.0)
	paper_cup(at + Vector3(-1.22, 0.96, -0.14), TEAL.lightened(0.16), 0.85)

func paper_cup(at: Vector3, color: Color, tilt: float) -> void:
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.position = at
	pivot.rotation.z = tilt
	var body := cylinder(Vector3.ZERO, 0.082, 0.15, color, pivot)
	(body.mesh as CylinderMesh).bottom_radius = 0.054
	cylinder(Vector3(0, 0.073, 0), 0.084, 0.019, CREAM, pivot)
	cylinder(Vector3(0, 0.086, 0), 0.069, 0.008, INK, pivot)

func plant(at: Vector3) -> void:
	cylinder(at + Vector3(0, 0.32, 0), 0.33, 0.64, BRASS)
	for i in 8:
		var angle := TAU * i / 8.0
		var leaf := box(at + Vector3(cos(angle) * 0.36, 0.88 + (i % 3) * 0.15, sin(angle) * 0.36), Vector3(0.17, 0.06, 0.72), TEAL.lightened((i % 3) * 0.08))
		leaf.rotation = Vector3(0.58 - i % 3 * 0.2, angle, 0.0)

func setup_dance() -> void:
	box(Vector3(0, 0.27, -9.91), Vector3(11.7, 0.53, 1.75), DARK)
	box(Vector3(0, 0.41, -9.0), Vector3(11.9, 0.06, 0.07), PINK, true)
	box(Vector3(0, 0.18, -8.79), Vector3(11.9, 0.055, 0.07), CYAN, true)
	for i in 37:
		var x := -5.38 + i * 0.30
		box(Vector3(x, 2.09, -10.80), Vector3(0.12, 3.13, 0.04), BRASS.lightened((i % 5) * 0.061))
	sign_text("THE AFTER HOURS", Vector3(0, 3.75, -10.50), Color("#ffedc5"), 0.009)
	for x in [-6.25, 6.08]:
		box(Vector3(x, 1.12, -9.80), Vector3(0.88, 1.83, 0.76), INK)
		for y in [0.72, 1.48]:
			var driver := cylinder(Vector3(x, y, -9.40), 0.29, 0.05, DARK)
			driver.rotation.x = PI / 2.0
	for z in [-5.7, 0.3, 5.0]:
		booth(Vector3(10.63, 0, z))
	disco = Node3D.new()
	add_child(disco)
	disco.position = Vector3(0, 4.65, -1.0)
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.48
	sphere.height = 0.96
	sphere.radial_segments = 12
	sphere.rings = 6
	ball.mesh = sphere
	ball.material_override = material(Color("#c7e1db"), true)
	disco.add_child(ball)
	for i in 24:
		var theta := i * TAU / 24.0
		var facet := box(Vector3(cos(theta) * 0.47, sin(i * 1.8) * 0.25, sin(theta) * 0.47), Vector3(0.105, 0.12, 0.045), PINK if i % 3 == 0 else CYAN, true, disco)
		facet.rotation.y = -theta + PI / 2
	accent_lights = Node3D.new()
	add_child(accent_lights)
	stage_spot(Vector3(-6.0, 4.7, -6.2), Vector3(-3.0, 0.2, -9.7), CYAN)
	stage_spot(Vector3(6.0, 4.7, -6.2), Vector3(4.8, 0.5, -9.5), PINK)
	setup_fan()
	remote_display = Node3D.new()
	add_child(remote_display)
	remote_display.position = Vector3(6.5, 0.04, -5.5)
	box(Vector3(0, 0.06, 0), Vector3(0.31, 0.13, 0.49), CORAL, false, remote_display).material_override = painted(CORAL)
	cylinder(Vector3(0, 0.15, -0.04), 0.075, 0.055, CYAN, remote_display)
	billboard(Vector3(0, 0.54, 0), Rect2(0, 585, 564, 614), 0.0009, remote_display)
	remote_display.hide()

func stage_spot(from: Vector3, toward: Vector3, color: Color) -> void:
	var light := SpotLight3D.new()
	light.light_color = color
	light.light_energy = 2.25
	light.spot_range = 10.6
	light.spot_angle = 34.0
	accent_lights.add_child(light)
	light.position = from
	light.look_at(toward)

func setup_fan() -> void:
	var at := Vector3(8.60, 1.35, -8.92)
	var housing := Node3D.new()
	add_child(housing)
	housing.position = at
	housing.rotation.y = -0.95
	box(Vector3(0, -1.08, 0), Vector3(2.55, 0.22, 1.13), INK, false, housing)
	for x in [-1.1, 1.1]:
		box(Vector3(x, -0.69, 0), Vector3(0.14, 0.78, 0.18), BRASS, false, housing)
	for i in 32:
		var angle := TAU * i / 32.0
		var rail := box(Vector3(cos(angle) * 1.1, sin(angle) * 1.1, 0), Vector3(0.24, 0.12, 0.35), TEAL, false, housing)
		rail.rotation.z = angle + PI / 2.0
	fan_rotor = Node3D.new()
	housing.add_child(fan_rotor)
	for i in 5:
		var angle := TAU * i / 5.0
		var blade := box(Vector3(cos(angle) * 0.52, sin(angle) * 0.52, 0), Vector3(0.78, 0.31, 0.09), BRASS, false, fan_rotor)
		blade.rotation.z = angle + 0.22
	cylinder(Vector3.ZERO, 0.22, 0.30, INK, housing).rotation.x = PI / 2.0
	for i in range(-5, 6):
		var x := i * 0.18
		box(Vector3(x, 0, 0.24), Vector3(0.026, sqrt(1.03 - x * x) * 2.0, 0.033), INK, false, housing)
	stage_status = sign_text("STAGE FAN", at + Vector3(0, 1.45, 0), CREAM, 0.005)
	stage_status.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lane_lights = Node3D.new()
	add_child(lane_lights)
	for x in [-1.22, 1.22]:
		for i in 14:
			box(Vector3(x, 0.015, -7.6 + i * 0.72), Vector3(0.055, 0.020, 0.38), CYAN, true, lane_lights)
	lane_lights.hide()

func billboard(at: Vector3, region: Rect2, pixel: float, parent: Node3D = self) -> void:
	var sprite := Sprite3D.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = ITEMS
	atlas.region = region
	atlas.filter_clip = true
	sprite.texture = atlas
	sprite.pixel_size = pixel
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = true
	parent.add_child(sprite)
	sprite.position = at

func floor_material(dance: bool) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
	varying vec2 p;
	float hash(vec2 q) { return fract(sin(dot(q,vec2(127.1,311.7)))*43758.5453); }
	void vertex() { p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz; }
	void fragment() {
		vec2 grid = p / 1.42;
		vec2 cell = floor(grid);
		vec2 interior = fract(grid);
		float joint = smoothstep(0.007, 0.015, min(min(interior.x, interior.y), min(1.0-interior.x, 1.0-interior.y)));
		float grout = mix(0.50, 1.0, joint);
		float noise = hash(floor(p * 65.0));
		vec3 body = base_a;
		if (mod(cell.x + cell.y, 2.0) > 0.5) { body = base_b; }
		body *= mix(0.93, 1.06, hash(cell));
		if (noise < 0.06) { body *= 0.75; }
		if (noise > 0.96) { body *= 1.22; }
		ALBEDO = body * grout;
		ROUGHNESS = 0.71;
	}
	"""
	shader.code = shader.code.replace("varying vec2 p;", "uniform vec3 base_a : source_color; uniform vec3 base_b : source_color; varying vec2 p;")
	var result := ShaderMaterial.new()
	result.shader = shader
	result.set_shader_parameter("base_a", Color("#31545b") if dance else Color("#ad947a"))
	result.set_shader_parameter("base_b", Color("#264249") if dance else Color("#b7a38a"))
	return result

func painted(color: Color) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
	uniform vec3 tone : source_color;
	varying vec3 piece;
	void vertex() { piece = VERTEX; }
	void fragment() {
		vec3 p = floor(piece * 135.0);
		float grain = fract(sin(dot(p,vec3(12.9898,78.233,55.54)))*43758.5453);
		ALBEDO = tone * mix(0.84, 1.10, grain);
		ROUGHNESS = 0.75;
	}
	"""
	var result := ShaderMaterial.new()
	result.shader = shader
	result.set_shader_parameter("tone", color)
	return result

