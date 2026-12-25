class_name ChronoSingularityVfx
extends Node3D

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const Impact = preload("res://game/campaign/skills/annihilator_vfx.gd").Impact

const MODEL := "res://assets/props/skills/skill_chrono_singularity.glb"
const DURATIONS := [1.75, 2.00, 2.30, 2.65, 3.00, 3.40]
const SIZES := [0.55, 0.72, 0.90, 1.10, 1.32, 1.58]
const HEIGHTS := [1.5, 1.78, 2.08, 2.43, 2.81, 3.2]
const SHARDS := [60, 95, 135, 180, 230, 280]
const BOLTS := [0, 2, 5, 9, 13, 18]
const PYLONS := [0, 0, 3, 6, 6, 6]
const PARTS := ["EventHorizonCore", "ClockworkCageA", "ClockworkCageB",
	"AccretionRingInner", "PendulumNeedles", "ClockworkCageC", "AccretionRingOuter"]
const PART_COUNT := [2, 5, 6, 7, 7, 7]
const COLORS := ["35edff", "a456ff", "ffbb42", "6b75ff", "ffc86a", "34caff"]

var tier: int = 1
var radius: float = 3.0
var duration: float = 1.80
var elapsed: float = 0.0
var reduced_motion: bool = false
var auto_free: bool = true
var _impact: Impact

var _finishes := {}
var _bag := Vector3.INF
var _parts: Array[MeshInstance3D] = []
var _pylons: Array[MeshInstance3D] = []
var _arcs: Array[MeshInstance3D] = []
var _waves: Array[MeshInstance3D] = []
var _dial: MeshInstance3D
var _lens: MeshInstance3D
var _spire: MeshInstance3D
var _star: MeshInstance3D
var _light: OmniLight3D
var _shards: MultiMesh
var _bolt_mat: ShaderMaterial
var _shard_mat: ShaderMaterial

const DIAL := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float clock_s;
uniform float opacity;
uniform float draw;
uniform float snap;

float line_mask(float d, float w, float aa) {
	return 1.0-smoothstep(w-aa,w+aa,abs(d));
}
// Distance to a group of I strokes, or a V/X flanked by I strokes.
float roman(vec2 q, float hour, float aa) {
	float tens = step(8.5,hour);
	float has_symbol = step(3.5,hour);
	float ones = hour - 5.0*(has_symbol+tens);
	float side = sign(ones);
	float n = abs(ones);
	float x = q.x + side*n*0.155;
	float d = 4.0;
	if (has_symbol > 0.5) {
		d = abs(abs(x)-mix(0.21*(q.y+0.5),abs(q.y)*0.45,tens));
		x -= side*(0.21+0.155*(n+1.0));
	} else {
		x = q.x;
	}
	if (n > 0.5) {
		float k = clamp(floor(x/0.31+0.5*n),0.0,n-1.0);
		d = min(d,abs(x-(k-0.5*(n-1.0))*0.31));
	}
	return line_mask(d,0.054,aa)*line_mask(q.y,0.48,aa);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float r = length(p);
	float aa = max(fwidth(r)*0.62,0.0005);
	float a = atan(p.x,p.y+0.000001);
	float hour = a*1.90985932;
	float tick = floor(clock_s*6.0)+smoothstep(0.78,1.0,fract(clock_s*6.0));
	float hand = cos(a-tick*0.10471976);
	float border = line_mask(r-0.98,0.004,aa)+line_mask(r-0.918,0.002,aa)
		+line_mask(r-0.778,0.005,aa)+line_mask(r-0.75,0.002,aa);
	float index = abs(fract(hour+0.5)-0.5);
	float marks = line_mask(fract(hour*5.0+0.5)-0.5,0.055,aa*10.0)
		*line_mask(r-0.948,0.012+0.013*step(index,0.06),aa);
	float numbers = 0.0;
	if (r>0.78 && r<0.92) {
		numbers = roman(vec2((fract(hour+0.5)-0.5)*4.44,(r-0.85)*10.0),
			mod(floor(hour+0.5)+11.0,12.0)+1.0,aa*10.0);
	}
	float spiral = a*6.0+log(max(0.04,r))*9.0+clock_s*8.0;
	float flow = pow(max(0.0,cos(spiral)),24.0);
	float well = smoothstep(0.04,0.24,r)*(1.0-smoothstep(0.65,0.75,r));
	vec3 gold = vec3(1.0,0.52,0.092);
	vec3 blue = vec3(0.015,0.79,1.0);
	vec3 violet = vec3(0.39,0.035,1.0);
	vec3 col = gold*(border+numbers*1.86)+blue*marks;
	col += well*(violet*(flow*0.35+0.015)+blue*pow(flow,6.0)*0.47);
	col += blue*smoothstep(0.998,1.0,hand)*smoothstep(0.1,0.7,r)*step(r,0.98);
	col = col*(1.02+0.55*snap)+snap*blue*line_mask(r-0.72,0.012,aa);
	ALBEDO = col/(1.0+0.24*max(col.r,max(col.g,col.b)));
	ALPHA = opacity*(1.0-smoothstep(draw,draw+0.03,r));
}
"""

const INK := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float opacity;
void fragment() {
	ALBEDO = COLOR.rgb*(1.2+0.9*(1.0-smoothstep(0.0,0.29,abs(UV.x-0.5))));
	ALPHA = opacity;
}
"""

const WAVE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float opacity;
uniform vec3 hue : source_color;
void fragment() {
	float r = length(UV*2.0-1.0);
	float d = abs(r-0.96);
	float aa = max(0.001,fwidth(r));
	float rim = 1.0-smoothstep(0.006-aa,0.006+aa,d);
	ALBEDO = hue*(1.75*rim+0.46*exp(-34.0*d)) + vec3(1.0,0.52,0.07)*exp(-210.0*abs(r-0.909));
	ALPHA = opacity;
}
"""

const PHOTON_RING := """
shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never;
uniform float clock_s;
uniform float opacity;
void fragment() {
	// Project onto the view plane so the photon ring follows the core at any pitch.
	float facing = clamp(dot(normalize(NORMAL),VIEW),0.0,1.0);
	float r = sqrt(max(0.0,1.0-facing*facing));
	float aa = max(0.002,fwidth(r)*0.55);
	float d = r-0.663;
	float edge = 1.0-smoothstep(0.78,1.0,r);
	vec2 axis = NORMAL.xy-VIEW.xy*facing;
	float photon = 1.0-smoothstep(0.009-aa,0.009+aa,abs(d));
	float arc = 0.5+0.5*sin(atan(axis.y,axis.x+0.00001)*2.0+clock_s*3.0);
	vec3 hue = mix(vec3(0.53,0.045,1.0),vec3(0.015,0.76,1.0),arc);
	ALBEDO = hue*(photon*1.45+0.19*exp(-25.0*abs(d)))
		+vec3(1.0,0.42,0.07)*exp(-85.0*abs(d-0.071))*arc;
	ALPHA = opacity*edge*smoothstep(0.36,0.56,r);
}
"""

var _photon: ShaderMaterial
var _pool: ShaderMaterial
var _halo: MeshInstance3D


static func stage_duration(p_tier: int) -> float:
	return DURATIONS[clampi(p_tier, 1, 6)-1]


static func spawn(parent: Node3D, world_pos: Vector3, p_tier: int, p_radius: float,
		p_bag_origin: Vector3 = Vector3.INF, p_reduced_motion := false) -> ChronoSingularityVfx:
	var fx := ChronoSingularityVfx.new()
	parent.add_child(fx)
	fx.global_position = world_pos
	fx.setup(p_tier, p_radius, p_bag_origin, p_reduced_motion)
	return fx


static func prepare_shaders() -> void:
	for code: String in [DIAL, INK, WAVE, PHOTON_RING]:
		Vfx.program(code).get_rid()


func _mesh(shape: Mesh, mat: Material = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func _fallback(id: String) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("e9a13f")
	mat.metallic = 0.65
	mat.roughness = 0.26
	if id == "EventHorizonCore":
		var ball := SphereMesh.new()
		ball.radius = 0.72
		ball.height = 1.44
		mat.albedo_color = Color("080313")
		return _mesh(ball, mat)
	if id.begins_with("Gravity") or id == "PendulumNeedles":
		var jewel := PrismMesh.new()
		jewel.size = Vector3(0.36, 1.4, 0.36)
		if id == "PendulumNeedles":
			jewel.size = Vector3(0.13, 1.6, 0.07)
		else:
			mat.albedo_color = Color("994dff")
		return _mesh(jewel, mat)
	var hoop := TorusMesh.new()
	var r: float = [0.0, 1.55, 2.05, 1.35, 0.0, 2.65, 2.35][PARTS.find(id)]
	hoop.inner_radius = r-0.055
	hoop.outer_radius = r+0.055
	mat.emission_enabled = true
	mat.emission = Color("16cfff") if id.begins_with("Accretion") else Color("915209")
	return _mesh(hoop, mat)


func _part(scene: Node, id: String) -> MeshInstance3D:
	var source: MeshInstance3D
	if scene:
		source = scene.find_child(id, true, false) as MeshInstance3D
	var part := _mesh(source.mesh) if source and source.mesh else _fallback(id)
	part.name = id
	if source and source.mesh:
		_polish_part(part, _finishes)
	return part


static func polish_model(root: Node3D, finishes: Dictionary) -> void:
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if part.mesh:
			_polish_part(part, finishes)


static func _polish_part(part: MeshInstance3D, finishes: Dictionary) -> void:
	for i in part.mesh.get_surface_count():
		var base := part.mesh.surface_get_material(i) as StandardMaterial3D
		if not base:
			continue
		if not finishes.has(base):
			var finish := base.duplicate() as StandardMaterial3D
			finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			finish.rim_enabled = true
			finish.rim = 0.32 if base.emission_texture else 0.14
			finish.rim_tint = 0.66
			finishes[base] = finish
		part.set_surface_override_material(i, finishes[base])


func setup(p_tier: int, p_radius: float, p_bag_origin: Vector3 = Vector3.INF,
		p_reduced_motion := false) -> void:
	for child in get_children():
		child.free()
	_parts.clear()
	_pylons.clear()
	_arcs.clear()
	_waves.clear()
	_spire = null
	_lens = null
	tier = clampi(p_tier, 1, 6)
	radius = p_radius
	duration = stage_duration(tier)
	reduced_motion = p_reduced_motion
	_bag = p_bag_origin
	var scene: Node
	if ResourceLoader.exists(MODEL, "PackedScene"):
		var packed := ResourceLoader.load(MODEL, "PackedScene") as PackedScene
		if packed:
			_finishes = Vfx.model_finishes(packed)
			scene = packed.instantiate()
	for i in PART_COUNT[tier-1]:
		_parts.append(_part(scene, PARTS[i]))
	# Keep the centre black even under the clock's own key light.
	var core := StandardMaterial3D.new()
	core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.albedo_color = Color("08051a")
	_parts[0].material_override = core
	for i in PYLONS[tier-1]:
		_pylons.append(_part(scene, "GravityPylon%d" % i))
	if scene:
		scene.free()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE*2.0
	_dial = _mesh(plane, Vfx.make_material(DIAL))
	_dial.position.y = 0.054
	_dial.scale = Vector3.ONE*radius
	for i in (2 if tier >= 5 else 1):
		var mat := Vfx.make_material(WAVE)
		mat.set_shader_parameter("hue", Color("31eaff" if i == 0 else "ad56ff"))
		_waves.append(_mesh(plane, mat))
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	if not reduced_motion:
		var gravity := Vfx.make_refraction_shockwave_material(Color("6be9ff"), 0.085, 2.6, 0.028, reduced_motion)
		gravity.render_priority = -8
		_lens = _mesh(sphere, gravity)
		# Draw the fine caustic over the refracted background without a second screen read.
		_photon = Vfx.make_material(PHOTON_RING)
		_lens.material_overlay = _photon
	_halo = _mesh(sphere, Vfx.make_aura_shell_material(Color("4812bb"), Color("42efff"), 1.9, 2.35, -2.8))
	_pool = Vfx.make_ground_light_pool_material(Color("589fff"), Color("8123f8"), 1.26, -2.4)
	Vfx.pool(self, _pool, radius * 0.92)
	if tier >= 5:
		var tube := CylinderMesh.new()
		tube.cap_bottom = false
		tube.cap_top = false
		tube.bottom_radius = 0.83
		tube.top_radius = 0.04
		tube.height = 1.0
		var funnel := Vfx.make_beam_material(Color("74efff"), Color("831aff"), 1.67, -3.8, 1.28, 1.0)
		funnel.set_shader_parameter(&"twist", 3.6)
		_spire = _mesh(tube, funnel)
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color("ffda87")
	hot.emission_enabled = true
	hot.emission = Color("6afaff")
	hot.emission_energy_multiplier = 1.35
	_star = _mesh(sphere, hot)
	_bolt_mat = Vfx.make_material(INK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7351+tier
	for i in BOLTS[tier-1]:
		_arcs.append(_mesh(_bolt(rng, i), _bolt_mat))
	_make_shards()
	_light = OmniLight3D.new()
	_light.omni_range = radius*1.16
	_light.light_specular = 1.22
	add_child(_light)
	_impact = Impact.new(self, tier, radius, Color("82faff"), Color("7933ff"), reduced_motion)
	step_visual(0.0)

# Unit-length crossed strips. Rotating around local X changes the fork pattern
# without moving either endpoint away from its crystal.
func _bolt(rng: RandomNumberGenerator, index: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_color(Color(COLORS[index%6]))
	var a := Vector3.ZERO
	for j in range(1, 17):
		var offset := Vector3(0, rng.randf_range(-0.049, 0.049), rng.randf_range(-0.049, 0.049))
		var b: Vector3 = Vector3.RIGHT*j/16.0 + (offset if j < 16 else Vector3.ZERO)
		_segment(tool, a, b, 0.004)
		if j%5 == 0:
			_segment(tool, b, b+offset*2.0+Vector3.RIGHT*0.073, 0.0019)
		a = b
	return tool.commit()


func _segment(tool: SurfaceTool, a: Vector3, b: Vector3, width: float) -> void:
	for side: Vector3 in [Vector3.UP, Vector3.BACK]:
		for corner in [0, 1, 2, 2, 1, 3]:
			var x := float(corner%2)
			tool.set_uv(Vector2(x, 0.0 if corner < 2 else 1.0))
			tool.add_vertex((a if corner < 2 else b)+side*(x*2.0-1.0)*width)


func _make_shards() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tips := [Vector3.UP, Vector3.LEFT*0.42, Vector3.DOWN, Vector3.RIGHT*0.42]
	for j in 4:
		for v: Vector3 in [tips[j], tips[(j+1)%4], Vector3.FORWARD*0.34]:
			tool.set_uv(Vector2(v.x+0.5, v.y*0.5+0.5))
			tool.add_vertex(v)
	_shards = MultiMesh.new()
	_shards.transform_format = MultiMesh.TRANSFORM_3D
	_shards.use_colors = true
	_shards.mesh = tool.commit()
	_shards.instance_count = SHARDS[tier-1]
	for i in _shards.instance_count:
		_shards.set_instance_color(i, Color(COLORS[i%6]))
	var swarm := MultiMeshInstance3D.new()
	swarm.multimesh = _shards
	_shard_mat = Vfx.make_material(INK)
	swarm.material_override = _shard_mat
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(swarm)


func _stream(p: float, center: Vector3, motion: float) -> void:
	var target := Vector3.UP*0.18
	if _bag.is_finite():
		target = to_local(_bag) if is_inside_tree() else transform.affine_inverse()*_bag
	var direction := (target-center).normalized()
	var side := direction.cross(Vector3.UP if absf(direction.y)<0.95 else Vector3.RIGHT).normalized()
	var normal := direction.cross(side)
	for i in _shards.instance_count:
		var seed_angle := i*2.39996323
		var delay := fposmod(i*0.61803399, 1.0)
		var spread := sqrt(fposmod(0.5+i*0.75487767, 1.0))
		var pull := smoothstep(0.38+delay*0.102, 0.645+delay*0.075, p)
		var angle := seed_angle+motion*(pull*12.0+minf(p, 0.30)*1.9)
		var distance := radius*(0.19+spread*0.8)*exp(-2.95*pull)*(1.0-pow(pull, 6.0))
		var radial := Vector3(cos(angle), 0, sin(angle))
		var pos := radial*distance+Vector3.UP*lerpf(0.09, center.y, pull)
		var fly := clampf((p-0.75-delay*0.104)/0.146, 0.0, 1.0)
		if fly > 0.0:
			var phase := seed_angle+fly*motion*11.0
			var ribbon := side*cos(phase)+normal*sin(phase)
			pos = center.lerp(target, fly)
			pos += (Vector3.UP*0.17+ribbon*0.032*spread)*radius*sin(PI*fly)*motion
		var size := (1.0-0.94*pull*(1.0-smoothstep(0.0,0.14,fly)))*(0.041+radius*0.005)*(0.67+spread)*(1.0-smoothstep(0.84, 1.0, fly))
		var spin := Basis(Vector3.UP, angle)*Basis(Vector3.FORWARD, angle+fly*motion*6.0)
		if fly > 0.0 and not direction.is_zero_approx():
			spin = Basis(side*0.65, direction*2.9, -normal*0.65)
		_shards.set_instance_transform(i, Transform3D(spin.scaled(Vector3.ONE*size), pos))


func _orrery(p: float, center: Vector3, size: float, motion: float) -> void:
	var unfold := smoothstep(0.0, 0.30, p)
	var vortex := clampf((p-0.38)/0.36, 0.0, 1.0)
	var spin := vortex*vortex*0.36
	var clock := (unfold-1.0+spin*5.6)*motion
	var precession := sin(spin*8.0)*motion
	var tick := minf(6.0, p*20.0)
	var ratchet := floorf(tick)+smoothstep(0.64,0.94,fposmod(tick,1.0))
	var kick := smoothstep(0.279,0.293,p)*(1.0-smoothstep(0.293,0.30,p))
	var tilt := lerpf(0.25, 1.0, unfold)
	var whip := (6.0-ratchet)*PI/6.0-0.087*kick-spin*22.0
	if reduced_motion:
		whip = (1.0-unfold)*PI-spin*12.0
	var dial := Basis(Vector3.RIGHT, 0.88*tilt)
	for i in _parts.size():
		var deploy := smoothstep(i*0.021, 0.19+i*0.018, p)
		var orientation := Basis.IDENTITY
		match i:
			0: orientation = Basis(Vector3.UP, -clock*1.4)
			1: orientation = dial*Basis(Vector3.UP, clock*3.2)
			2: orientation = Basis(Vector3.BACK, 1.51*tilt+clock*0.65+precession*0.31)*Basis(Vector3.UP, -clock*4.6)
			3: orientation = Basis(Vector3.RIGHT, 0.28*tilt)*Basis(Vector3.UP, clock*9.5)
			4: orientation = dial*Basis(Vector3.UP, whip*motion)
			5: orientation = Basis(Vector3.UP, clock*1.1)*Basis(Vector3.RIGHT, 0.71*tilt-precession*0.48)*Basis(Vector3.UP, clock*3.6)
			6: orientation = Basis(Vector3.BACK, -0.26*tilt)*Basis(Vector3.UP, -clock*6.4)
		_parts[i].transform = Transform3D(orientation.scaled(Vector3.ONE*maxf(0.001, size*deploy)), center)
		if i == 4 and _parts[i].mesh is PrismMesh:
			_parts[i].position += _parts[i].basis*Vector3(0, 0.82, -0.7)
		_parts[i].visible = size*deploy > 0.003
	for i in _pylons.size():
		var a := i*TAU/_pylons.size()+clock*2.3
		var axis := Vector3(cos(a), 0, sin(a))
		var lean := sin(clock*3.0+i)*motion*(1.0-unfold+smoothstep(0.38, 0.51, p))
		var pos := center+size*(axis*3.55+Vector3.UP*lean*0.59)*unfold
		var frame := Basis(Vector3.UP, -a)*Basis(Vector3.BACK, lean*0.5)
		_pylons[i].transform = Transform3D(frame.scaled(Vector3.ONE*maxf(0.001, size*unfold)), pos)
		_pylons[i].visible = size*unfold > 0.003


func _lightning(p: float, center: Vector3, motion: float) -> void:
	var beat := 0 if reduced_motion else floori(maxf(0.0, p-0.38)*duration*24.0)
	var alpha := smoothstep(0.275, 0.30, p)*(1.0-smoothstep(0.71, 0.79, p))
	_bolt_mat.set_shader_parameter("opacity", alpha*(0.24 if reduced_motion else 0.82))
	for i in _arcs.size():
		var arc: MeshInstance3D = _arcs[i]
		var a := i*TAU/_arcs.size()+maxf(0.0,p-0.38)*motion*5.2
		var end := Vector3(cos(a)*radius*0.84, 0.09, sin(a)*radius*0.84)
		if not _pylons.is_empty():
			end = _pylons[i%_pylons.size()].position
		var delta_pos := end-center
		arc.visible = alpha > 0.0 and delta_pos.length_squared() > 0.0001
		if arc.visible:
			var roll := i*1.72+sin(i*17.3+beat*2.07)*2.1
			var frame := Basis(Quaternion(Vector3.RIGHT, delta_pos.normalized()))*Basis(Vector3.RIGHT, roll)
			arc.transform = Transform3D(frame.scaled(Vector3.ONE*delta_pos.length()), center)
		else:
			arc.transform = Transform3D.IDENTITY


func _process(delta: float) -> void:
	if _light == null:
		return
	step_visual(elapsed+delta)
	if auto_free and elapsed >= duration:
		queue_free()


func impact_time() -> float:
	return duration * 0.74


func step_visual(t: float) -> void:
	elapsed = clampf(t, 0.0, duration)
	if not _light:
		return
	var p := elapsed/duration
	var motion := 0.14 if reduced_motion else 1.0
	var clock := (minf(p, 0.30)+maxf(0.0, p-0.38))*duration*motion
	var opening := smoothstep(0.0, 0.19 if reduced_motion else 0.065, p)
	var alpha := opening*(1.0-smoothstep(0.74, 1.0, p))
	var snap := smoothstep(0.266, 0.30, p)*(1.0-smoothstep(0.30, 0.38, p))*motion
	var burst := smoothstep(0.72, 0.74, p)*(1.0-smoothstep(0.74, 0.83, p))*motion
	var pinch := 1.0-smoothstep(0.68 if reduced_motion else 0.702, 0.74, p)
	var stop := smoothstep(0.278,0.294,p)*(1.0-smoothstep(0.294,0.30,p))
	pinch *= 1.0+motion*(0.061*stop+0.082*smoothstep(0.64,0.701,p))
	var size: float = SIZES[tier-1]*pinch
	var center := Vector3.UP*float(HEIGHTS[tier-1])*lerpf(0.54, 1.0, smoothstep(0.0, 0.26, p))
	# The widest cage reaches 3.13 units from the core and the orbiting
	# pylons reach 4.4. Leave the floor dial at full collection radius.
	var eye := Vfx.local_viewer(self)
	if eye.is_finite():
		size = minf(size, maxf(0.0, (eye.distance_to(center) - 0.4) / 4.6))
	visible = p > 0.0 and p < 1.0
	_orrery(p, center, size, motion)
	_lightning(p, center, motion)
	var dial_mat := _dial.material_override as ShaderMaterial
	dial_mat.set_shader_parameter("clock_s", clock)
	dial_mat.set_shader_parameter("draw", smoothstep(0.0, 0.299, p))
	dial_mat.set_shader_parameter("opacity", alpha*0.86)
	dial_mat.set_shader_parameter("snap", snap)
	var lens_size := size * smoothstep(0.0, 0.19, p)
	_halo.position = center
	_halo.scale = Vector3.ONE * maxf(0.001, lens_size * 1.14)
	if _lens:
		_lens.position = center
		_lens.scale = Vector3.ONE * maxf(0.001, lens_size * 1.48)
		_lens.visible = lens_size > 0.001 and not reduced_motion
		var gravity := _lens.material_override as ShaderMaterial
		gravity.set_shader_parameter(&"u_strength", 0.085 * opening * minf(pinch, 1.0))
		Vfx.animate(gravity, clock, alpha * minf(pinch, 1.0), reduced_motion)
		_photon.set_shader_parameter(&"clock_s", clock)
		_photon.set_shader_parameter(&"opacity", alpha * 0.86)
	_halo.visible = size * opening > 0.001
	Vfx.animate(_halo.material_override as ShaderMaterial, clock, alpha * 0.36, reduced_motion)
	Vfx.animate(_pool, clock, alpha * pinch * 0.33, reduced_motion)
	if _spire:
		var height := radius*(1.88 if tier == 6 else 1.38)*smoothstep(0.15, 0.30, p)
		_spire.position.y = height*0.5
		_spire.scale = Vector3(maxf(0.001,size), maxf(0.001,height), maxf(0.001,size))
		var mat := _spire.material_override as ShaderMaterial
		Vfx.animate(mat, clock, alpha * pinch * (0.14 if reduced_motion else 0.32), reduced_motion)
	for i in _waves.size():
		var phase := clampf((p-0.74-i*0.055)/(0.26-i*0.055), 0.0, 1.0)
		var wave: MeshInstance3D = _waves[i]
		var inward := (1.0-smoothstep(0.695,0.74,p)) if i == 0 else 0.0
		wave.visible = (phase > 0.0 or (inward > 0.0 and inward < 1.0)) and phase < 1.0
		wave.position.y = center.y if i == 0 else 0.084
		wave.scale = Vector3.ONE*radius*(0.015+0.81*inward+(1.0-pow(1.0-phase, 2.0))*(0.54+motion*0.52))
		var wave_mat := wave.material_override as ShaderMaterial
		wave_mat.set_shader_parameter("opacity", (smoothstep(0.0,0.034,phase)*(1.0-phase)+sin(PI*inward))*motion)
	_star.position = center
	_star.visible = burst > 0.001
	_star.scale = Vector3.ONE*(0.002+burst*0.031*radius)
	# Rake the dial from above the opal so the engraved normals catch the key.
	_light.position = center+Vector3(-0.91,1.24,0.73)*maxf(size, 0.22)
	_light.light_color = Color("52ceff").lerp(Color("ffbd53"), snap)
	_light.light_energy = alpha*(0.78+0.16*tier+snap*2.1+burst*3.2)
	_shard_mat.set_shader_parameter("opacity", opening*(0.56 if reduced_motion else 0.91))
	_stream(p, center, motion)
	_impact.step(elapsed, impact_time(), duration, center, reduced_motion)


func active_node_count() -> int:
	return (_impact.node_count() if _impact else 0) + _parts.size()+_pylons.size()+_arcs.size()+_waves.size()+int(_lens != null)+int(_spire != null)+int(_dial != null)


func camera_shake_intensity() -> float:
	if reduced_motion or tier < 4:
		return 0.0
	var p := elapsed/duration
	var lock := smoothstep(0.27, 0.30, p)*(1.0-smoothstep(0.30, 0.39, p))
	var burst := smoothstep(0.718, 0.74, p)*(1.0-smoothstep(0.74, 0.86, p))
	return (tier-3)/3.0*(0.056*lock+0.09*burst)
