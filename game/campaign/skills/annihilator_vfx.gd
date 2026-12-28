class_name AnnihilatorVfx
extends Node3D

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")

const RELICS := "res://assets/props/skills/skill_annihilator_relics.glb"
const DURATIONS := [1.45, 1.75, 2.05, 2.40, 2.75, 3.20]
const HEIGHTS := [0.0, 0.0, 4.2, 8.5, 13.0, 19.0]
const SPARKS := [48, 75, 110, 155, 210, 280]
const BOLTS := [0, 2, 5, 9, 14, 20]
const SEALS := [[], [], [1.5], [2.3, 4.6], [3.1, 6.2], [2.2, 5.2, 8.4]]
const PRIMARY := ["ffb632", "168aff", "9951ff", "ff28bc", "ff244b", "ffb221"]
const SECONDARY := ["23edff", "ffbb32", "19eeff", "16edff", "ff35ca", "ff26ba"]
const CORE := ["fff7cd", "ccfcff", "ffebff", "ffcc48", "ffbf36", "23efff"]

var tier: int = 1
var radius: float = 2.6
var duration: float = 1.45
var elapsed: float = 0.0
var reduced_motion: bool = false
var auto_free: bool = true
var _impact: Impact

static var _circle: Shader
var _sheath: ShaderMaterial
var _pool: ShaderMaterial
var _rim: OmniLight3D
static var _wave: Shader
static var _ink: Shader
var _rings: Array[ShaderMaterial] = []
var _waves: Array[MeshInstance3D] = []
var _arcs: Array[MeshInstance3D] = []
var _pillar: MeshInstance3D
var _light: OmniLight3D
var _shards: MultiMesh
var _stones: MultiMesh
var _astrolabe: MeshInstance3D
var _stone_mat: ShaderMaterial
static var _stone_shader: Shader
var _bag := Vector3.INF
var _spark_mat: ShaderMaterial
var _bolt_mat: ShaderMaterial


static func prepare_shaders() -> void:
	_circle_shader().get_rid()
	_wave_shader().get_rid()
	_ink_shader().get_rid()


static func _circle_shader() -> Shader:
	if _circle != null:
		return _circle
	_circle = Shader.new()
	_circle.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float u_time;
uniform float u_alpha;
uniform float u_tier;
uniform float u_spin;
uniform float u_style;
uniform float u_draw;
uniform float u_collapse;
uniform float u_snap;
uniform vec3 u_primary : source_color;
uniform vec3 u_secondary : source_color;
uniform vec3 u_core : source_color;
const float TAU_F = 6.2831853;

float stroke(float d, float w, float aa) {
	return 1.0 - smoothstep(max(0.0,w-aa),w+aa,abs(d));
}
float segment(vec2 p, vec2 a, vec2 b) {
	vec2 v = b-a;
	return length(p-a-v*clamp(dot(p-a,v)/dot(v,v),0.0,1.0));
}
float glyph(vec2 p, float id, float aa) {
	float bits = mod(id*id*17.0 + id*43.0 + 11.0, 127.0);
	p.x *= mix(-1.0,1.0,mod(bits,2.0));
	float d = segment(p,vec2(-0.19,-0.39),vec2(-0.19,0.39));
	float tip = mix(-0.34,0.34,mod(floor(bits/2.0),2.0));
	d = min(d,segment(p,vec2(-0.19,0.0),vec2(0.23,tip)));
	if (mod(floor(bits/4.0),2.0)>0.5) {
		d = min(d,segment(p,vec2(-0.19,-tip),vec2(0.23,0.0)));
	} else {
		d = min(d,segment(p,vec2(0.23,tip),vec2(0.23,-0.12*sign(tip))));
	}
	if (mod(floor(bits/8.0),2.0)>0.5) {
		d = min(d,segment(p,vec2(-0.31,0.28),vec2(0.12,0.28)));
	}
	if (bits>63.0) {
		d = min(d,segment(p,vec2(-0.32,-0.21),vec2(0.10,-0.21)));
	}
	float nib = 0.021+0.014*smoothstep(-0.4,0.36,p.y*sign(tip));
	d = min(d,segment(p,vec2(-0.29,0.32),vec2(-0.12,0.41)));
	return stroke(d,nib,aa)*min(1.0,0.092/aa);
}
// Fold each sector onto one edge of a regular star.
float star(float r, float a, float n, float outer, float inner) {
	float h = TAU_F/(2.0*n);
	float f = abs(mod(a+h,2.0*h)-h);
	return segment(r*vec2(cos(f),sin(f)),vec2(outer,0.0),inner*vec2(cos(h),sin(h)));
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float scale_factor = 1.0-0.12*u_snap-0.79*u_collapse;
	p /= scale_factor;
	float r = length(p);
	float aa = max(0.00045,0.65*fwidth(r));
	float a = atan(p.y,p.x+0.000001)+u_spin*u_time;
	float turn = a/TAU_F;
	float count = 12.0+4.0*u_tier;
	float cell = fract(turn)*count;
	float frame = stroke(r-0.976,0.006,aa)+stroke(r-0.949,0.0025,aa)
		+stroke(r-0.794,0.004,aa)+stroke(r-0.771,0.002,aa);
	float tooth = abs(fract(cell*4.0+0.5)-0.5);
	frame += stroke(tooth,0.064,aa*count*0.68)*stroke(r-0.960,0.013,aa);
	float letters = 0.0;
	if (r>0.79 && r<0.95) {
		float band = step(0.858,r);
		float script = mix(fract(-turn+u_time*0.038)*count*1.5,cell,band);
		float height = mix(0.056,0.089,band);
		float y = (r-mix(0.827,0.903,band))/height;
		letters = glyph(vec2(fract(script)-0.5+0.09*y,y),floor(script)+band*7.0,aa/height);
		letters *= (0.66+0.34*band)*(0.92+0.08*cos(4.0*a-3.0*u_time));
		frame += stroke(r-0.858,0.0016,aa);
	}
	float n = max(6.0,2.0*u_tier);
	float line = 0.005;
	float lace = 0.0;
	float jewels = 0.0;
	if (u_style<1.5) {
		float sides = u_style>0.5 ? 3.0 : n;
		lace = stroke(star(r,a,sides,0.765,0.44),line,aa);
		lace += stroke(star(r,a,sides,0.722,0.414),0.002,aa);
		lace += stroke(r-0.373,0.004,aa)+stroke(r-0.347,0.002,aa);
		lace += stroke(star(r,-a+0.4*u_time,6.0,0.34,0.196),0.005,aa);
		jewels = stroke(r-0.112,0.007,aa)+stroke(r-0.074,0.003,aa);
		if (u_tier>=3.0) {
			lace += stroke(star(r,a+TAU_F/(2.0*n),n,0.64,0.48),0.003,aa);
		}
	} else {
		lace = stroke(r-0.721,0.003,aa)+stroke(star(r,a,n,0.77,0.65),0.004,aa);
	}
	float points = u_style>0.5 && u_style<1.5 ? 3.0 : n;
	float f = (fract(turn*points+0.5)-0.5)*TAU_F/points;
	vec2 q = r*vec2(cos(f),sin(f))-vec2(0.735,0.0);
	float cut = abs(q.x)+1.48*abs(q.y);
	float facet = 0.42+0.46*step(0.0,q.x*q.y)+0.12*cos(5.0*a-u_time*4.0);
	jewels += stroke(cut-0.047,0.003,aa)+facet*stroke(cut,0.031,aa);
	lace *= smoothstep(0.032,0.043,cut);
	float sweep = fract(turn);
	float reveal = 1.0-smoothstep(u_draw,u_draw+0.012,sweep);
	float head = fract(u_draw-sweep+0.5)-0.5;
	float lead = exp(-length(vec2(head*105.0,(r-0.901)*29.0)))
		+exp(-max(0.0,head)*29.0)*step(0.0,head)*stroke(r-0.901,0.006,aa);
	lead *= 1.0-smoothstep(0.91,1.0,u_draw);
	vec3 gold = mix(u_primary,u_secondary,0.5+0.5*cos(3.0*a+u_time));
	vec3 color = frame*gold + letters*mix(u_core,u_primary,0.28)
		+lace*mix(u_secondary,u_primary,0.5+0.5*cos(8.0*r+u_time))+jewels*u_core;
	color += 0.085*gold*exp(-32.0*abs(r-0.87));
	float boost = 1.45 + 0.12 * u_tier;
	if (u_style > 1.5) {
		boost *= 0.72;
	}
	float edge = 1.07-u_collapse*1.13+0.028*sin(17.0*a+32.0*r);
	float flash = stroke(r-edge,0.016,aa)*smoothstep(0.0,0.21,u_collapse);
	color *= reveal*(1.0-smoothstep(edge,edge+0.09,r));
	color += lead*vec3(1.6,0.66,0.034)+flash*u_primary;
	// Compress along the dominant channel to retain hue at line crossings.
	color *= boost;
	ALBEDO = color/(1.0+0.41*max(color.r,max(color.g,color.b)));
	ALPHA = u_alpha;
}
"""
	return _circle

static func _wave_shader() -> Shader:
	if _wave != null:
		return _wave
	_wave = Shader.new()
	_wave.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform vec3 u_primary : source_color;
uniform vec3 u_core : source_color;
uniform float u_alpha;
varying float altitude;
void vertex() {
	altitude = VERTEX.y;
}
void fragment() {
	float rim = pow(1.0-clamp(abs(dot(normalize(NORMAL),VIEW)),0.0,1.0),5.0);
	float base = 1.0-smoothstep(0.0,0.085,abs(altitude));
	ALBEDO = u_primary*(rim*0.75+0.03)+u_core*base*1.1;
	ALPHA = u_alpha*0.58;
}
"""
	return _wave


static func _ink_shader() -> Shader:
	if _ink != null:
		return _ink
	_ink = Shader.new()
	# Godot folds MultiMesh instance_color into the vertex COLOR attribute.
	_ink.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float u_alpha;
void fragment() {
	float hot = 1.0-smoothstep(0.0,0.22,abs(UV.x-0.5));
	ALBEDO = COLOR.rgb*(1.12+0.69*hot);
	ALPHA = COLOR.a*u_alpha;
}
"""
	return _ink


static func stage_duration(p_tier: int) -> float:
	return DURATIONS[clampi(p_tier, 1, 6)-1]


static func spawn(parent: Node3D, world_pos: Vector3, p_tier: int, p_radius: float,
		p_bag_origin: Vector3 = Vector3.INF, p_reduced_motion := false) -> AnnihilatorVfx:
	var fx := AnnihilatorVfx.new()
	parent.add_child(fx)
	fx.global_position = world_pos
	fx.setup(p_tier, p_radius, p_bag_origin, p_reduced_motion)
	return fx


func setup(p_tier: int, p_radius: float, p_bag_origin: Vector3 = Vector3.INF,
		p_reduced_motion := false) -> void:
	for child in get_children():
		child.free()
	_rings.clear()
	_waves.clear()
	_arcs.clear()
	_pillar = null
	_stones = null
	_stone_mat = null
	_astrolabe = null
	tier = clampi(p_tier, 1, 6)
	radius = p_radius
	duration = stage_duration(tier)
	reduced_motion = p_reduced_motion
	_bag = p_bag_origin
	var index := tier-1
	_pool = Vfx.make_ground_light_pool_material(Color("fff39a"), Color(SECONDARY[index]), 1.28, 3.2)
	Vfx.pool(self, _pool, radius)
	_ring(radius, 0.047, 0, 0.48)
	if tier >= 2:
		_ring(radius*0.563, 0.061, 1, -0.86)
	if tier >= 3:
		_ring(radius*0.752, 0.074, 2, -0.34)
		_pillar = _make_beam()
		_rim = Vfx.key(self, Color("ffc066"), radius * 1.85)
		_rim.position = Vector3(-0.41, 0.78, -0.36) * radius
		_make_stones()
	for i in SEALS[index].size():
		_ring(radius*(0.58+0.105*i), SEALS[index][i], 2, (-1.0 if i%2 else 1.0)*(0.42+i*0.23))
	if tier >= 5:
		for side in [-1.0, 1.0]:
			_ring(radius*0.91, radius*0.48, 2, side*0.78, side*0.50)
	if tier >= 4:
		for i in (2 if tier == 6 else 1):
			var shell := SphereMesh.new()
			shell.radius = 1.0
			shell.height = 1.0
			shell.is_hemisphere = true
			shell.radial_segments = 64
			shell.rings = 20
			var wave := _mesh(shell, _palette(_wave_shader()))
			wave.position.y = 0.055
			_waves.append(wave)
	_bolt_mat = _material(_ink_shader())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337+tier
	for i in BOLTS[index]:
		var arc := _mesh(_bolt(rng), _bolt_mat)
		_arcs.append(arc)
	_make_sparks()
	_light = OmniLight3D.new()
	_light.position.y = radius*0.36
	_light.omni_range = radius*1.52
	_light.light_color = Color(PRIMARY[index]).lerp(Color(SECONDARY[index]), 0.27)
	add_child(_light)
	_impact = Impact.new(self, tier, radius, Color(CORE[index]), Color(SECONDARY[index]), reduced_motion)
	step_visual(0.0)


func _material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


func _palette(shader: Shader) -> ShaderMaterial:
	var mat := _material(shader)
	mat.set_shader_parameter("u_primary", Color(PRIMARY[tier-1]))
	mat.set_shader_parameter("u_core", Color(CORE[tier-1]))
	if shader != _wave:
		mat.set_shader_parameter("u_secondary", Color(SECONDARY[tier-1]))
		mat.set_shader_parameter("u_tier", float(tier))
	return mat


func _mesh(shape: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func _ring(size: float, elevation: float, style: int, spin: float, tilt := 0.0) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE*size*2.0
	var mat := _palette(_circle_shader())
	mat.set_shader_parameter("u_spin", spin)
	mat.set_shader_parameter("u_style", float(style))
	var ring := _mesh(plane, mat)
	ring.position.y = elevation
	ring.rotation.z = tilt
	_rings.append(mat)


func _make_stones() -> void:
	_stones = MultiMesh.new()
	_stones.transform_format = MultiMesh.TRANSFORM_3D
	var group := MultiMeshInstance3D.new()
	group.name = "ArcaneMonoliths"
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(group)
	if ResourceLoader.exists(RELICS):
		var scene := ResourceLoader.load(RELICS) as PackedScene
		if scene:
			var source := scene.instantiate()
			var obelisk := source.find_child("ArcaneMonolith", true, false) as MeshInstance3D
			var catalyst := source.find_child("CelestialAstrolabe", true, false) as MeshInstance3D
			if obelisk and obelisk.mesh and catalyst and catalyst.mesh:
				_stones.mesh = obelisk.mesh
				_astrolabe = MeshInstance3D.new()
				_astrolabe.name = "CelestialAstrolabe"
				_astrolabe.mesh = catalyst.mesh
				_astrolabe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(_astrolabe)
			source.free()
	if not _astrolabe:
		_fallback_stones(group)
	_stones.instance_count = 2*tier
	group.multimesh = _stones


func _fallback_stones(group: MultiMeshInstance3D) -> void:
	if not _stone_shader:
		_stone_shader = Shader.new()
		_stone_shader.code = """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;
uniform float opacity;
uniform vec3 hue : source_color;
uniform vec3 edge_color : source_color;
void vertex() {
	VERTEX.xz *= 1.0-0.89*smoothstep(0.29,0.5,abs(VERTEX.y));
}
void fragment() {
	vec2 p = vec2(fract(UV.x*5.0)-0.5,UV.y-0.5);
	float d = abs(abs(p.x)*0.54+abs(p.y)-0.136);
	float aa = max(0.008,fwidth(d)*0.52);
	float sigil = min(d,max(abs(p.x)*0.6,abs(p.y)-0.244));
	float rune = 1.0-smoothstep(0.012-aa,0.012+aa,sigil);
	float bevel = smoothstep(0.422,0.5,abs(p.x))+smoothstep(0.29,0.47,abs(p.y));
	ALBEDO = vec3(0.012,0.006,0.036)+hue*(0.13+0.51*bevel)+edge_color*rune*1.46;
	ALPHA = opacity;
}
"""
	var prism := CylinderMesh.new()
	prism.radial_segments = 5
	prism.rings = 13
	prism.height = 1.0
	prism.top_radius = 0.161
	prism.bottom_radius = 0.161
	_stones.mesh = prism
	_stone_mat = _material(_stone_shader)
	_stone_mat.set_shader_parameter("hue",Color(PRIMARY[tier-1]))
	_stone_mat.set_shader_parameter("edge_color",Color(SECONDARY[tier-1]))
	group.material_override = _stone_mat


func _step_relics(p: float, clock: float) -> void:
	# The plinth pivot stays planted. A single MultiMesh shares all PBR surfaces.
	var release := 1.0 - smoothstep(0.72, 0.99, p)
	var spin := 0.0 if reduced_motion else clock
	var rise := smoothstep(0.065, 0.34, p)
	var unit := radius / _stones.mesh.get_aabb().size.y
	# Leave a gap between the two nearest obelisks along the sight line.
	var sight := 0.0
	if _bag.is_finite() and is_inside_tree():
		var viewer := to_local(_bag)
		sight = atan2(viewer.z, viewer.x) + PI / _stones.instance_count
	for i in _stones.instance_count:
		var angle := sight + TAU * i / _stones.instance_count
		var start := 0.065 if reduced_motion else 0.065 + 0.014 * (i % 4)
		var reveal := smoothstep(start, start + 0.24, p) * release
		var scale_factor := unit * (0.38 + 0.085 * (i % 2)) * reveal
		var base := Vector3(cos(angle), 0, sin(angle)) * radius * 0.925
		var frame := Basis(Vector3.UP, -angle).scaled(Vector3.ONE * maxf(0.0001, scale_factor))
		_stones.set_instance_transform(i, Transform3D(frame, base))
	var level := minf(HEIGHTS[tier-1] * 0.64, radius * 0.73)
	var hover := 0.0 if reduced_motion else sin(spin * 3.1) * radius * 0.024
	var size := radius * 0.233 * rise * release
	_astrolabe.visible = size > 0.001
	_astrolabe.position.y = level * (1.0 if reduced_motion else 0.67 + 0.33 * rise) + hover
	_astrolabe.basis = Basis(Vector3.UP, spin * 1.52).scaled(Vector3.ONE * maxf(size, 0.001))


func _make_beam() -> MeshInstance3D:
	var tube := CylinderMesh.new()
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 48
	tube.height = HEIGHTS[tier-1]
	tube.bottom_radius = radius*(0.52 if tier == 3 else 0.23)
	tube.top_radius = radius*(0.06 if tier == 3 else 0.17)
	var beam := Vfx.make_beam_material(Color("fff6c4"), Color("ff19ac"), 3.1, 4.5, 1.85, 0.72)
	beam.set_shader_parameter(&"twist", 1.8)
	var pillar := _mesh(tube, beam)
	_sheath = Vfx.make_aura_shell_material(Color("ff3bbb"), Color("23eaff"), 1.86, 1.35, -4.0)
	_sheath.set_shader_parameter(&"open_wall", true)
	var shell := _mesh(tube, _sheath)
	shell.reparent(pillar, false)
	shell.scale = Vector3(1.44, 1.0, 1.44)
	return pillar


# Two intersecting strips keep the discharge visible even when viewed end-on.
func _strip(tool: SurfaceTool, a: Vector3, b: Vector3, side: Vector3) -> void:
	for corner in [0, 1, 2, 2, 1, 3]:
		var x := float(corner%2)
		tool.set_uv(Vector2(x, 0.0 if corner < 2 else 1.0))
		tool.add_vertex((a if corner < 2 else b)+side*(x*2.0-1.0))


func _discharge(tool: SurfaceTool, rng: RandomNumberGenerator, start: Vector3,
		end: Vector3, width: float, steps: int, branches: int) -> void:
	var a := start
	for i in range(1, steps+1):
		var f := float(i)/steps
		var b := start.lerp(end, f)
		if i < steps:
			b += Vector3(rng.randf_range(-1,1), rng.randf_range(-1,1),
					rng.randf_range(-1,1))*radius*0.057
		var axis := (b-a).normalized()
		var side := axis.cross(Vector3.UP if absf(axis.y)<0.95 else Vector3.RIGHT).normalized()
		_strip(tool, a, b, side*width)
		_strip(tool, a, b, axis.cross(side)*width)
		if branches > 0 and i%5 == 0 and i < steps:
			var tip := b+radius*Vector3(-0.16, rng.randf_range(-0.13,0.22), rng.randf_range(-0.26,0.26))
			_discharge(tool, rng, b, tip, width*0.48, 5, 0)
			branches -= 1
		a = b


func _bolt(rng: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_color(Color(SECONDARY[tier-1]).lerp(Color(CORE[tier-1]), rng.randf()))
	var start := Vector3(radius*0.875, 0.08, 0.0)
	var end := Vector3(0.12*radius, 1.1, 0.0)
	var seals: Array = SEALS[tier-1]
	if not seals.is_empty():
		end.y = seals[rng.randi_range(0, seals.size()-1)]
		if rng.randf() < 0.45:
			end.x = radius*0.52
	_discharge(tool, rng, start, end, radius*0.0038, 16, 3 if tier == 6 else 1)
	return tool.commit()


func _make_sparks() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tips := [Vector3.UP, Vector3.RIGHT*0.36, Vector3.DOWN, Vector3.LEFT*0.36]
	for i in 4:
		for point: Vector3 in [tips[i], tips[(i+1)%4], Vector3.FORWARD*0.28]:
			tool.set_uv(Vector2(0.5+point.x, 0.5+point.y*0.5))
			tool.add_vertex(point)
	_shards = MultiMesh.new()
	_shards.transform_format = MultiMesh.TRANSFORM_3D
	_shards.use_colors = true
	_shards.mesh = tool.commit()
	_shards.instance_count = SPARKS[tier-1]
	var colors := [Color(PRIMARY[tier-1]), Color(SECONDARY[tier-1]), Color(CORE[tier-1]),
			Color("ffcb45"), Color("2decff"), Color("ff399b")]
	for i in _shards.instance_count:
		_shards.set_instance_color(i, colors[i%colors.size()])
	var swarm := MultiMeshInstance3D.new()
	swarm.multimesh = _shards
	_spark_mat = _material(_ink_shader())
	swarm.material_override = _spark_mat
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(swarm)


func _stream(p: float, motion: float) -> void:
	var homing := _bag.is_finite() and not _bag.is_zero_approx()
	var target := Vector3.ZERO
	if homing:
		target = to_local(_bag) if is_inside_tree() else transform.affine_inverse()*_bag
	for i in _shards.instance_count:
		var seed_angle := i*2.39996323
		var seed_height := fposmod(i*0.61803399, 1.0)
		var spread := sqrt(fposmod(0.5+i*0.75487767, 1.0))
		var rise := minf(p/0.4, 1.0)
		var angle := seed_angle+motion*rise*(3.0+seed_height*5.0)
		var radial := Vector3(cos(angle), 0, sin(angle))
		var height := radius*(0.12+seed_height*(0.28+0.09*tier))
		var pos := radial*radius*spread*(0.96-0.51*rise)+Vector3.UP*(0.07+height*rise)
		if tier == 6:
			var burst := sin(PI*clampf((p-0.28)/0.24, 0.0, 1.0))
			pos += radial*radius*0.34*burst*motion
		var fly := clampf((p-0.4-seed_height*0.17)/0.33, 0.0, 1.0)
		var size := (0.038+radius*0.006)*(0.65+spread)
		if homing:
			var control := pos+Vector3.UP*radius*0.35+radial*radius*0.55*motion
			var f := fly*fly
			pos = pos.lerp(control, f).lerp(control.lerp(target, f), f)
			size *= 1.0-smoothstep(0.79,1.0,fly)
		else:
			pos += (radial.rotated(Vector3.UP, fly*motion*2.5)*radius*0.38+Vector3.UP*height)*fly
		var orientation := Basis(Vector3.UP, angle)*Basis(Vector3.FORWARD, seed_angle+p*motion*8.0)
		_shards.set_instance_transform(i, Transform3D(orientation.scaled(Vector3.ONE*size), pos))


func _process(delta: float) -> void:
	if _light == null:
		return
	step_visual(elapsed+delta)
	if auto_free and elapsed >= duration:
		queue_free()


func impact_time() -> float:
	return duration * 0.28


func step_visual(t: float) -> void:
	elapsed = clampf(t, 0.0, duration)
	var p := elapsed/duration
	var motion := 0.18 if reduced_motion else 1.0
	var clock := elapsed*motion
	var alpha := smoothstep(0.0, 0.19 if reduced_motion else 0.055, p)*(1.0-smoothstep(0.73,1.0,p))
	# Avoid stacking the light pool, pillar and impact fan at eye level.
	# A distant cast keeps its authored intensity and full sweep radius.
	var proximity := lerpf(0.26, 1.0, smoothstep(0.55, 5.6, Vfx.floor_distance(self)))
	alpha *= proximity
	var climax := exp(-pow(absf(p-0.28)/0.075, 2.0))
	var draw := 1.0 if reduced_motion else smoothstep(0.0,0.18,p)
	var snap := smoothstep(0.0,0.115,p)*(1.0-smoothstep(0.115,0.18,p))*motion
	var breath := sin((p-0.22)*TAU*4.0)*smoothstep(0.18,0.22,p)*(1.0-smoothstep(0.67,0.72,p))*motion
	var collapse := smoothstep(0.72,1.0,p)*motion
	var flash := smoothstep(0.78,0.86,p)*(1.0-smoothstep(0.86,0.93,p))*motion
	if _astrolabe:
		_step_relics(p, clock)
	elif _stones:
		var rise := smoothstep(0.1,0.46,p)
		_stone_mat.set_shader_parameter("opacity",alpha*rise)
		for i in _stones.instance_count:
			var angle := TAU*i/_stones.instance_count+clock*0.31
			var lift := 0.19+motion*(0.15*rise+0.038*sin(clock*3.1+i))
			var pos := Vector3(cos(angle)*0.94,lift,sin(angle)*0.94)*radius*(1.0-collapse)
			var frame := Basis(Vector3.UP,-angle+clock)*Basis(Vector3.BACK,0.12*motion)
			var height := radius*(0.19+0.056*(i%2))*(1.0-collapse)
			_stones.set_instance_transform(i,Transform3D(frame.scaled(Vector3.ONE*height),pos))
	visible = alpha > 0.0
	for mat in _rings:
		mat.set_shader_parameter("u_time", clock)
		mat.set_shader_parameter("u_draw", draw)
		mat.set_shader_parameter("u_snap", snap)
		mat.set_shader_parameter("u_collapse", collapse)
		mat.set_shader_parameter("u_alpha", alpha*(0.64+0.13*climax*motion+0.088*breath+0.28*flash))
	Vfx.animate(_pool, elapsed, alpha * (0.30 + 0.29 * climax * motion), reduced_motion)
	if _pillar:
		var rise := maxf(0.001, smoothstep(0.09, 0.39, p))
		_pillar.scale = Vector3(1.0+0.08*breath,rise,1.0+0.08*breath)*maxf(0.001,1.0-collapse)
		_pillar.position.y = HEIGHTS[tier-1]*_pillar.scale.y*0.5
		var beam_mat := _pillar.material_override as ShaderMaterial
		var power := alpha * rise * (0.52 + 0.20 * climax * motion)
		Vfx.animate(beam_mat, elapsed, power, reduced_motion)
		Vfx.animate(_sheath, elapsed, power * 0.78, reduced_motion)
		_rim.light_energy = 1.8 * alpha * rise
	for i in _waves.size():
		var wave := _waves[i]
		var phase := clampf((p-0.28-i*0.13)/(0.53 if reduced_motion else 0.39), 0.0, 1.0)
		wave.visible = phase > 0.0 and phase < 1.0
		var reach := radius*(0.08+1.13*(1.0-pow(1.0-phase, 2.0)))
		wave.scale = Vector3(reach, reach*(0.035 if tier == 4 else 0.65), reach)
		var wave_mat := wave.material_override as ShaderMaterial
		wave_mat.set_shader_parameter("u_alpha", smoothstep(0.0,0.12,phase)*(1.0-phase)*alpha)
	var tick := 0 if reduced_motion else floori(elapsed*22.0)
	for i in _arcs.size():
		var arc := _arcs[i]
		var phase := sin((i+1)*73.7+tick*31.3)
		arc.visible = reduced_motion or phase > -0.84 or i == 0
		arc.rotation.y = TAU*i/_arcs.size()+phase*0.094
		arc.scale = Vector3(1.0,1.0+phase*0.065,1.0)*maxf(0.001,1.0-collapse)
	_bolt_mat.set_shader_parameter("u_alpha", alpha*(0.22 if reduced_motion else 0.73)*draw)
	_spark_mat.set_shader_parameter("u_alpha", alpha*(1.0-smoothstep(0.9,1.0,p)))
	_stream(p, motion)
	_light.light_energy = alpha*(1.2+0.36*tier+climax*motion*2.4+0.36*breath+flash*3.1)
	_impact.step(elapsed, impact_time(), duration, Vector3.UP * 0.3, reduced_motion, proximity * 0.82)


func camera_shake_intensity() -> float:
	if reduced_motion or tier < 4:
		return 0.0
	var p := elapsed/duration
	return 0.08*(tier-3)/3.0*smoothstep(0.22,0.28,p)*(1.0-smoothstep(0.28,0.44,p))


func active_node_count() -> int:
	return (_impact.node_count() if _impact else 0) + _rings.size()+_waves.size()+_arcs.size()+(1 if _pillar else 0)+int(_stones != null)+int(_astrolabe != null)


# Shared by the six skill casts and their arena variants. Each cast owns its
# uniforms. A seek before impact must hide even the last frame of the burn.
class Impact:
	# Arena casts share one prewarmed set of meshes across equipment changes.
	var detail := 6
	var _crater: MeshInstance3D
	var _cracks: ShaderMaterial
	var _wave: MeshInstance3D
	var _glass: ShaderMaterial
	var _fan: Node3D
	var _rays: ShaderMaterial
	var _reach: float
	var _arena: bool

	func _init(root: Node3D, stage: int, extent: float, hot: Color, edge: Color,
			calm: bool, arena := false) -> void:
		if stage < 3:
			return
		_arena = arena
		_reach = extent if arena else clampf(extent, 4.0, 11.0)
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * 2.0
		_cracks = Vfx.make_crater_scorch_material(hot, edge, 3.6 if arena else 2.7,
				9.0 if arena else 6.5, calm)
		_crater = _surface(root, plane, _cracks)
		_crater.scale = Vector3.ONE * _reach
		if stage >= 4 and not calm:
			var sphere := SphereMesh.new()
			sphere.radius = 1.0
			sphere.height = 2.0
			_glass = Vfx.make_refraction_shockwave_material(edge, 0.065 if arena else 0.045,
					2.8, 0.021 if arena else 0.014, calm)
			# Refract the opaque scene before drawing the emissive decals and shafts.
			_glass.render_priority = -8
			_wave = _surface(root, sphere, _glass)
		if stage >= 5:
			_rays = Vfx.make_godray_fan_material(hot, edge, 2.65 if arena else 1.9,
					18.0 if arena else 12.0, calm)
			_fan = Node3D.new()
			root.add_child(_fan)
			_surface(_fan, plane, _rays).rotation.x = PI * 0.5
			_surface(_fan, plane, _rays).rotation = Vector3(PI * 0.36, PI * 0.5, 0.0)

	func _surface(root: Node3D, shape: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
		var node := MeshInstance3D.new()
		node.mesh = shape
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
		return node

	func node_count() -> int:
		return int(_crater != null) + int(_wave != null) + (2 if _fan else 0)

	func step(t: float, hit: float, end: float, origin: Vector3, calm: bool, intensity := 1.0) -> void:
		if not _crater:
			return
		var age := t - hit
		var span := maxf(end - hit, 0.001)
		var life := clampf(age / span, 0.0, 1.0)
		var active := age >= 0.0 and t < end
		_crater.visible = active and detail >= 3
		var attack := smoothstep(0.0, 0.26 if calm else 0.095, age)
		var cooling := 1.0 - 0.58 * smoothstep(0.05, 0.68, life)
		var fade := (1.0 - smoothstep(0.63, 1.0, life)) * intensity
		_crater.position = Vector3(origin.x, 0.079, origin.z)
		_cracks.set_shader_parameter(&"u_crack_open", attack)
		Vfx.animate(_cracks, t, cooling * fade * attack * (0.42 if calm else 0.95), calm)
		var front := clampf(age / minf(span, 1.18 if _arena else 0.78), 0.0, 1.0)
		if _wave:
			_wave.visible = active and detail >= 4 and not calm and front < 1.0
			var r := _reach * (0.055 + 1.16 * front * (2.0 - front))
			_wave.position = origin
			_wave.scale = Vector3(r, r * 0.76, r)
			var pressure := smoothstep(0.0, 0.052, front) * (1.0 - smoothstep(0.24, 1.0, front)) * intensity
			_glass.set_shader_parameter(&"u_strength", pressure * (0.065 if _arena else 0.045))
			Vfx.animate(_glass, t, pressure, calm)
		if _fan:
			var glow := attack * (1.0 - smoothstep(0.16, 1.0, front)) * intensity
			_fan.visible = active and detail >= 5 and glow > 0.001
			_fan.position = origin
			_fan.rotation.y = 0.37 + (0.0 if calm else 0.38 * front)
			_fan.scale = Vector3.ONE * _reach * (1.0 if calm else 0.55 + 0.72 * attack + 0.18 * front)
			Vfx.animate(_rays, t, glow * (0.17 if calm else 0.68), calm)
