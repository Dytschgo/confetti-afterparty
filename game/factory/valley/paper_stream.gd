extends MultiMeshInstance3D

const PAPER := preload("res://game/factory/valley/paper.gdshader")
const PLUME = preload("res://game/factory/valley/plume.gdshader")
static var _noise: ImageTexture
const SPECTRUM := [Color("ff285b"), Color("ffc21b"), Color("39eaf2"),
	Color("ce31ff"), Color("c9fb35"), Color("ff702c"), Color("ff5ebc")]
enum { CASCADE, BURST, SMOKE, BILLOW, SPARKS }
var material := ShaderMaterial.new()
var _ribbons: MeshInstance3D
var _calm := false
var _rays: MeshInstance3D


func setup(mode: int, shade: Color, count: int, height: float, reduced: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = count + int(height * 67)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		var color: Color = SPECTRUM[i % SPECTRUM.size()] if mode == BURST else shade
		if mode == BILLOW:
			color = [Color("ff9941"), Color("ec5083"), Color("b73980"), Color("713c94")][i % 4]
		if mode == SPARKS:
			color = Color("fff9bc") if i % 3 else Color("ffad46")
		if mode == CASCADE and i % 6 == 0:
			color = shade.darkened(0.26)
		mm.set_instance_color(i, color.lightened(rng.randf_range(0, 0.36)))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	multimesh = mm
	if mode in [SMOKE, BILLOW]:
		if not _noise:
			var cloud := FastNoiseLite.new()
			cloud.seed = 633
			cloud.frequency = 0.038
			cloud.fractal_octaves = 5
			cloud.fractal_gain = 0.58
			var grain := cloud.get_seamless_image(192, 192)
			grain.generate_mipmaps()
			_noise = ImageTexture.create_from_image(grain)
		material.shader = PLUME
		material.set_shader_parameter("grain", _noise)
	else:
		material.shader = PAPER
	material.set_shader_parameter("mode", mode)
	material.set_shader_parameter("height", height)
	material.set_shader_parameter("motion", 0.16 if reduced else 1.0)
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-6, -height - 2, -3), Vector3(14, height * 2 + 5, 13))
	if mode == SMOKE:
		custom_aabb = AABB(Vector3(-5, -3, -5), Vector3(17, height + 8, 10))
	if mode == BURST:
		_calm = reduced
		_streamers(9 if count < 1000 else 19)
		_sunburst(21 if count < 1000 else 43)
	if mode in [BURST, BILLOW, SPARKS]:
		custom_aabb = AABB(Vector3(-52, -53, -52), Vector3(104, 96, 104))


func _sunburst(count: int) -> void:
	# Each tapered spoke sits at a different depth behind the flying machinery.
	var fan := SurfaceTool.new()
	fan.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var a := 0.055 + (PI - 0.11) * (i + 0.22 * sin(i * 7.1)) / count
		var ray := Vector3(cos(a), sin(a), -0.34 + 0.24 * cos(i * 1.7))
		var tip := ray * (27 + 12 * sin(i * 4.23))
		var width := Vector3(-ray.y, ray.x, 0) * (0.48 + 0.44 * sin(i * 3.61))
		for side: int in [-1, 1]:
			fan.set_color(Color(1.0, 0.58, 0.12, 0.82))
			fan.add_vertex(Vector3.ZERO)
			fan.set_color(Color(1.0, 0.29, 0.08, 0.0))
			fan.add_vertex(tip + width * side * 2.2)
			fan.set_color(Color(1.0, 0.82, 0.45, 0.16))
			fan.add_vertex(tip)
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.cull_mode = BaseMaterial3D.CULL_DISABLED
	light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	light.vertex_color_use_as_albedo = true
	_rays = MeshInstance3D.new()
	_rays.mesh = fan.commit()
	_rays.material_override = light
	_rays.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rays.position = Vector3(0, -2, -1.6)
	add_child(_rays)
	_rays.hide()


func _streamers(count: int) -> void:
	# Double-sided curled strips with highlights along each turn.
	var strips := SurfaceTool.new()
	strips.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in count:
		var az := TAU * j / count
		var outward := Vector3(cos(az), 0, sin(az))
		var tangent := Vector3(-sin(az), 0, cos(az))
		var shade: Color = SPECTRUM[j % SPECTRUM.size()]
		var prev_a := Vector3.ZERO
		var prev_b := Vector3.ZERO
		for k in 37:
			var t := k / 36.0
			var roll := az + (11 + j % 6) * t
			var p := outward * (1.0 + t * (16 + j % 7)) + tangent * (2.8 * sin(roll))
			p.y = t * (31 + (j % 4) * 4) - 22 * t * t + 1.6 * cos(roll)
			var edge := (tangent * cos(roll) + Vector3.UP * sin(roll)) * (0.74 - 0.54 * t)
			if k:
				strips.set_color(shade.lightened(0.21 + 0.2 * cos(roll)))
				for v: Vector3 in [prev_a, prev_b, p + edge, prev_a, p + edge, p - edge]:
					strips.add_vertex(v)
			prev_a = p - edge
			prev_b = p + edge
	var satin := StandardMaterial3D.new()
	satin.vertex_color_use_as_albedo = true
	satin.cull_mode = BaseMaterial3D.CULL_DISABLED
	satin.roughness = 0.33
	strips.generate_normals()
	_ribbons = MeshInstance3D.new()
	_ribbons.mesh = strips.commit()
	_ribbons.material_override = satin
	_ribbons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ribbons)
	_ribbons.hide()


## The machine behind it has stopped.
func run_dry(at: float) -> void:
	material.set_shader_parameter("stopped", at)


func advance(age: float) -> void:
	if _ribbons:
		var extent := smoothstep(0, 0.68, age) * (1.0 - smoothstep(1.25, 2.05, age))
		var bloom := smoothstep(0.0, 0.49, age) * (1.0 - smoothstep(1.08, 1.83, age))
		_rays.visible = bloom > 0.01
		_rays.scale = Vector3.ONE * maxf(0.001, bloom * (0.78 if _calm else 1.0))
		_ribbons.visible = extent > 0.01
		_ribbons.scale = Vector3.ONE * maxf(0.001, extent * (0.61 if _calm else 1.0))
		_ribbons.rotation.y = age * (0.06 if _calm else 0.52)
		_ribbons.position.y = age * (9.0 - 6.0 * age) * (0.25 if _calm else 1.0)
	material.set_shader_parameter("age", age)
