extends Node3D
## The instruments look into open space. Keep the explorer's camera and all
## geometry in their original transforms, well beyond this camera's far clip.
const Worlds = preload("res://game/scale/orrery_worlds.gd")
const Trials = preload("res://game/scale/orrery_trials.gd")
const Glider = preload("res://game/scale/activities/orbital_mesh_ice.gd")
const TwinsMesh = preload("res://game/scale/activities/orbital_mesh_twins.gd")
const TURQUOISE := Color("63fff3")
const HONEY := Color("ffbc60")
const IVORY := Color("fff4df")
const SLATE := Color("253c60")
const SKY := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec3 haze : source_color;
uniform float eclipse;
uniform float watch;
uniform bool detailed;
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float cloud(vec2 p) {
	vec2 a = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(a),hash(a+vec2(1.,0.)),f.x),
		mix(hash(a+vec2(0.,1.)),hash(a+1.),f.x),f.y);
}
float dust(vec2 p) {
	float sum = 0.0;
	for (int i=0; i<OCTAVES; i++) {
		sum += cloud(p)*exp2(-1.0-float(i));
		p = mat2(vec2(1.63,1.24),vec2(-1.24,1.63))*p+vec2(3.9,13.2);
	}
	return sum;
}
vec3 stars(vec2 p, float scale, float density) {
	vec2 field = p*scale;
	vec2 cell = floor(field);
	float seed = hash(cell);
	vec2 pos = fract(field)-0.17-0.66*vec2(hash(cell+12.0),hash(cell-9.0));
	float width = min(0.12,0.65*length(fwidth(field)));
	float radius = mix(0.018,0.054,seed*seed);
	float core = 1.0-smoothstep(0.0,radius+width,length(pos));
	float twinkle = 0.86 + 0.14*sin(seed*97.0 + watch*(0.71+1.42*hash(cell+4.0)));
	float spikes = max(0.0,1.0-length(pos*vec2(1.0,7.0))/0.17)
		+ max(0.0,1.0-length(pos*vec2(6.0,1.0))/0.19);
	vec3 tint = mix(vec3(0.45,0.68,1.0),vec3(1.0,0.81,0.52),hash(cell-4.0));
	float glare = step(0.989,seed)*(0.46*spikes+0.19*exp(-length(pos)*15.0));
	return tint * twinkle * step(density,seed) * (core*seed + glare);
}
void fragment() {
	vec2 p = (UV-0.5)*vec2(2.9,1.3);
	float warp = cloud(p*3.8)-0.5;
	float folds = dust(p*5.7+vec2(warp*0.84,warp*0.56));
	float band = p.y+0.38*p.x+0.125*sin(p.x*4.1+1.0) + 0.31*warp;
	float veil = band + 0.43*(folds-0.5);
	float body = exp(-abs(veil)*7.6);
	float ribbon = exp(-abs(veil+0.037+0.046*sin(9.0*p.x))*39.0);
	float fringe = exp(-abs(veil-0.108+0.05*warp)*31.0);
	float knots = smoothstep(0.32,0.75,folds);
	vec3 violet = vec3(0.24,0.052,0.52);
	vec3 emerald = vec3(0.015,0.36,0.28);
	vec3 gas = mix(violet,emerald,smoothstep(-0.17,0.20,p.x+warp));
	vec3 nebula = vec3(0.003,0.004,0.023) + vec3(0.016,0.015,0.084)*folds;
	nebula += gas * (body*(0.085+0.46*knots)+ribbon*0.37*knots);
	nebula += vec3(0.63,0.29,0.05)*fringe*knots*knots*0.57;
	nebula += haze * (0.068*body+0.14*ribbon)*folds;
	vec3 sparkle = stars(p+1.64,29.0,0.82) + 0.68*stars(p,68.0,0.74);
	if (detailed) {
		sparkle += 0.29*stars(p-5.2,127.0,0.79);
	}
	vec3 col = nebula*(1.0-0.88*eclipse) + sparkle*(1.08+0.72*eclipse);
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(col,vec3(0.0)),vec3(0.4545)) : col;
}
"""
const GLOW := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float rays;
uniform float gain;
uniform float age;
void fragment(){
	vec2 p=(UV-.5)*2.;
	float r=length(p);
	float a=atan(p.y,p.x+.00001);
	float ripple=sin(19.*a+.62*sin(41.*a+age)+age*.19)*.5+.5;
	float stream=pow(abs(cos(3.*a+.28*sin(7.*a+age*.35))),6.);
	float plume=1.2+stream+ripple*.5+.18*cos(73.*a-age*.27);
	float halo=exp(-r*4.)+rays*plume*exp(-max(0.,r-.27)*8.);
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint,vec3(.4545)) : tint;
	ALPHA = clamp(gain*halo*(1.-smoothstep(.73,1.,r)),0.,1.);
}
"""

var _low: bool
var _quiet: bool
var _trial: Trials
var _watch := 0.0
var _worlds := Worlds.new()
var _sky := ShaderMaterial.new()
var _glow_shader := Shader.new()
var _halos: Array[ShaderMaterial] = []
var _paints := {}
var _ship: Glider
var _twins := TwinsMesh.new()
var _sun: Node3D
var _moon: Node3D
var _route: MultiMesh
var _camera := Camera3D.new()
var _lock_marks: Array[Node3D] = []
var _lock_glows: Array[ShaderMaterial] = []

# KEEL is the common crystal plane. The camera's FoV never pulses during
# a shot, keeping both the cursor and the brass sight over their target.
func sight(pixel: Vector2) -> Vector2:
	var rect := get_viewport().get_visible_rect()
	var units := -2.0 * Glider.KEEL.z * tan(deg_to_rad(_camera.fov * 0.5)) / maxf(1.0, rect.size.y)
	return (pixel - rect.get_center()) * Vector2(units, -units)

func setup(trial: Trials, low: bool, reduced: bool) -> void:
	_trial = trial
	_low = low
	_quiet = reduced
	position = Vector3(0,384,0)
	_camera.fov = 45.0
	_camera.near = 0.12
	_camera.far = 112.0
	add_child(_camera)
	_camera.make_current()
	_glow_shader.code = GLOW
	_sky.shader = Shader.new()
	_sky.shader.code = SKY.replace("OCTAVES","3" if low else "5")
	_sky.set_shader_parameter(&"detailed", not low)
	_sky.set_shader_parameter("haze",[Color("64cee9"),Color("f08b53"),Color("ac88ff")][trial.site])
	var backdrop := QuadMesh.new()
	backdrop.size = Vector2(261,117)
	solid(self,backdrop,Vector3(0,0,-90),_sky)
	match trial.site:
		Trials.Lab.ICE: _belt()
		Trials.Lab.ECLIPSE: _totality()
		Trials.Lab.TWINS: _binary()
	present(0.0)

func paint(ink: Color, lit := false) -> StandardMaterial3D:
	var id := ink.to_html()+"+" if lit else ink.to_html()
	if not _paints.has(id):
		var m := StandardMaterial3D.new()
		m.albedo_color = ink
		if lit:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			m.metallic = 0.37
			m.roughness = 0.27
		_paints[id] = m
	return _paints[id]

func solid(host: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
	return part

func ring(host: Node3D, radius: float, width: float, ink: Color, lit := true) -> MeshInstance3D:
	var loop := TorusMesh.new()
	loop.outer_radius = radius+width*0.5
	loop.inner_radius = radius-width*0.5
	loop.rings = 56 if _low else 104
	loop.ring_segments = 8
	var piece := solid(host,loop,Vector3.ZERO,paint(ink,lit))
	piece.rotation.x = PI/2
	return piece

func glow(host: Node3D, at: Vector3, width: float, color: Color, rays: float, gain: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _glow_shader
	m.set_shader_parameter("tint",color)
	m.set_shader_parameter("rays",rays)
	m.set_shader_parameter("gain",gain)
	_halos.append(m)
	var light := QuadMesh.new()
	light.size = Vector2.ONE*width
	solid(host,light,at,m)
	return m

func _world(kind: int, radius: float, at: Vector3) -> Node3D:
	var ball := _worlds.make(kind,radius,_low)
	ball.position = at
	add_child(ball)
	return ball

func _belt() -> void:
	var giant := _world(Worlds.ICE,16.1,Vector3(13.4,13.6,-51.0))
	giant.rotation.z = -0.26
	# A physical ring plane passes behind the far hemisphere and across the near limb.
	var rings := Node3D.new()
	giant.add_child(rings)
	rings.rotation.x = 0.22
	for band in 12:
		var r := 19.0+band*0.57+float(band>6)*1.4
		var line := ring(rings,r,0.14 if band%3==0 else 0.41,Color("6294b3").lerp(IVORY,0.2+0.16*(band%4)))
		line.rotation.x = 0.0
	_world(Worlds.MOON,2.1,Vector3(-18,9.4,-39))
	var fill := OmniLight3D.new()
	fill.position = Vector3(-2,1,-4.6)
	fill.omni_range = 12
	fill.light_color = Color("bbfaff")
	fill.light_energy = 5.0
	add_child(fill)
	_ship = Glider.new()
	add_child(_ship)
	_ship.setup(self,_low)

func _totality() -> void:
	_sun = _world(Worlds.SUN,2.38,Vector3(0,0,-12))
	_moon = _world(Worlds.MOON,1.55,Vector3(0,0,-7.2))
	glow(_sun,Vector3.ZERO,17.2,HONEY,0.55,0.61)
	glow(_sun,Vector3(0,0,0.1),15.7,Color("d9eeff"),0.92,0.0)
	for i in 2:
		var mark := Node3D.new()
		add_child(mark)
		_lock_marks.append(mark)
		_lock_glows.append(glow(mark, Vector3.ZERO, 1.12, HONEY, 0.32, 0.0))

func _present_locks() -> void:
	var targets := _trial.ring_targets()
	for i in 2:
		var at := _trial.sun + Vector2.from_angle(targets[i]) * (2.99 if i == 0 else 2.61)
		_lock_marks[i].position = Vector3(at.x, at.y, -8.42)
		var strength := 0.0
		if _trial.active_ring == i:
			strength = 1.20 if _trial.in_window() else 0.38
		if _trial.ring_aligned(i):
			strength = 0.72
			if i == _trial.last_lock and not _quiet:
				strength += _trial.lock_pulse * 1.85
		_lock_glows[i].set_shader_parameter("gain", strength)

func _binary() -> void:
	_route = MultiMesh.new()
	_route.transform_format = MultiMesh.TRANSFORM_3D
	_route.use_colors = true
	var dot := SphereMesh.new()
	dot.radius = 0.029
	dot.height = 0.058
	dot.rings = 4
	dot.radial_segments = 8
	_route.mesh = dot
	_route.instance_count = 50 # 42 exhaust samples and eight guidance dots
	var path := MultiMeshInstance3D.new()
	path.name = "Trajectory"
	path.multimesh = _route
	var trail := StandardMaterial3D.new()
	trail.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail.vertex_color_use_as_albedo = true
	trail.vertex_color_is_srgb = true
	path.material_override = trail
	path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(path)
	_twins.setup(self, _trial)

func _dot(index: int, p: Vector2, radius: float, tint: Color) -> void:
	_route.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * radius), Vector3(p.x, p.y, -11)))
	_route.set_instance_color(index, tint)

func _show_path() -> void:
	_twins.present(_trial, _watch)
	var count := 0
	var failing := _trial.retry_left > 0.0 and not _trial.hit
	if _trial.flight >= 0.0:
		var tint := TURQUOISE if _trial.thrust else HONEY
		if failing:
			tint = Color("ff635c")
		for i in mini(42, _trial.trajectory.size()):
			var intensity := 1.0 - float(i) / 42.0
			_dot(count, _trial.trajectory[-1 - i], 2.45 * intensity, tint.lerp(IVORY, intensity * 0.52))
			count += 1
	if not _trial.won and _trial.retry_left <= 0.0:
		for p in _trial.preview():
			_dot(count, p, 0.96, IVORY)
			count += 1
	_route.visible_instance_count = count

func present(delta: float) -> void:
	if not _quiet:
		_watch += delta
		_sky.set_shader_parameter(&"watch", _watch)
		_worlds.tick(delta)
		for halo in _halos:
			halo.set_shader_parameter("age",_watch)
	match _trial.site:
		Trials.Lab.ICE:
			_ship.present(_trial,_quiet)
		Trials.Lab.ECLIPSE:
			_present_locks()
			_sun.position = Vector3(_trial.sun.x/0.6,_trial.sun.y/0.6,-12.0)
			_moon.position = Vector3(_trial.moon.x,_trial.moon.y,-7.2)
			var shadow := 1.0-smoothstep(0.04,2.45,_trial.sun.distance_to(_trial.moon))
			_sky.set_shader_parameter("eclipse",shadow)
			_halos[0].set_shader_parameter("gain",0.58-0.44*shadow)
			_halos[1].set_shader_parameter("gain",shadow*shadow*0.64+0.36*_trial.exposure/Trials.EXPOSURE)
		Trials.Lab.TWINS:
			_show_path()
