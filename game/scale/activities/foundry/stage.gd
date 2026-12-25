extends Node3D
## Playable Ember Foundry views in a volcanic harbour. Everything is built in this
## node's local space so the host can park the activity anywhere. The rim light
## is restricted to the machinery. Live-room finishes last only for this view.
const Trials = preload("res://game/scale/activities/foundry/trials.gd")
const Props = preload("res://game/scale/activities/room_props.gd")
const GlassworksMesh = preload("res://game/scale/activities/foundry/mesh_glassworks.gd")
const SunPressMesh = preload("res://game/scale/activities/foundry/mesh_sunpress.gd")
const CraneMesh = preload("res://game/scale/activities/foundry/mesh_crane.gd")
const KILN = preload("res://assets/props/rebuild/foundry_kiln.glb")
const BEACON = preload("res://assets/props/rebuild/foundry_beacon.glb")
const CASTING = preload("res://assets/props/rebuild/foundry_casting_table.glb")

const BASALT := Color("231b19")
const BASALT_LIGHT := Color("3b2e29")
const IRON := Color("332b29")
const IRON_DARK := Color("1a1514")
const OXIDE := Color("7a3322")
const GOLD := Color("ffcf6e")
const EMBER := Color("ff6a2b")
const MOLTEN := Color("ffae45")
const IVORY := Color("f8e8d2")
const MAGNET := Color("6fe3d6")
const AMBER_GLASS := Color("ff9a3c")

const MACHINE_LAYER := 1 << 17
const SKY := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform float age;
uniform float glow;
uniform float volcano_x = 0.7;
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
	vec2 a = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(a),hash(a+vec2(1.,0.)),f.x),mix(hash(a+vec2(0.,1.)),hash(a+1.),f.x),f.y);
}
float fbm(vec2 p) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i=0; i<OCTAVES; i++) {
		sum += noise(p)*amp;
		amp *= 0.5;
		p = mat2(vec2(1.6,1.2),vec2(-1.2,1.6))*p+vec2(4.1,9.7);
	}
	return sum;
}
void fragment() {
	float x = UV.x;
	float y = 1.0-UV.y;
	float horizon = 0.34;
	vec3 deep = vec3(.019,.014,.080);
	vec3 plum = vec3(.185,.038,.135);
	vec3 ember = vec3(1.0,.34,.074);
	vec3 col = mix(ember,plum,smoothstep(horizon+.02,horizon+.35,y));
	col = mix(col,deep,smoothstep(horizon+.20,.92,y));
	float ash = fbm(vec2(x*3.2+age*.006,y*8.5));
	float haze = smoothstep(.39,.74,ash)*smoothstep(horizon+.02,.65,y);
	col = mix(col,col*.48+vec3(.054,.016,.047),haze);
	col += vec3(.28,.076,.023)*exp(-abs(ash-.45)*24.)*smoothstep(.38,.61,y)*(1.-smoothstep(.61,.84,y));
	float dv = x-volcano_x;
	float crater = horizon+.26;
	float cone = min(crater,horizon+.31-abs(dv)*1.05)+.018*(fbm(vec2(x*22.,2.))-.5);
	float hills = horizon+.045+.05*fbm(vec2(x*6.,7.));
	float land = max(cone,hills);
	float rise = max(0.,y-crater);
	float lean = dv-rise*.35;
	float width = .025+rise*.32;
	float plume = exp(-lean*lean/(width*width))*smoothstep(0.,.04,rise)*(1.-smoothstep(.2,.6,rise));
	float billow = fbm(vec2(lean*9.,rise*7.-age*.02));
	col = mix(col,mix(vec3(.55,.2,.08),vec3(.12,.08,.09),smoothstep(0.,.25,rise)),plume*(.45+.5*billow));
	if (y < land && y >= horizon) {
		float depth = land-y;
		col = mix(vec3(.05,.03,.035),vec3(.11,.05,.04),smoothstep(0.,.08,depth)*(1.-smoothstep(0.,.3,abs(dv))));
		float vein = abs(sin(dv*70.+fbm(vec2(x*14.,y*9.))*5.));
		float lava = pow(1.-vein,14.)*(1.-smoothstep(.05,.22,abs(dv)))*smoothstep(0.,.03,depth)*step(0.,cone-hills);
		col += vec3(1.,.36,.06)*lava*(.8+.4*glow);
		col += vec3(1.,.45,.1)*exp(-depth*60.)*(1.-smoothstep(0.,.06,abs(dv)))*.9;
	}
	if (y < horizon) {
		float below = (horizon-y)/horizon;
		vec3 water = mix(vec3(.10,.05,.05),vec3(.012,.035,.045),smoothstep(0.,.35,below));
		float streak = noise(vec2(x*90.,y*420.+age*.5));
		water += vec3(1.,.42,.12)*exp(-dv*dv*55.)*smoothstep(.55,.95,streak)*(1.-smoothstep(0.,.8,below))*.85;
		col = water;
	}
	float slot = floor(x*130.);
	float lamp = step(.58,hash(vec2(slot,3.)))*step(x,.52)*step(.04,x);
	float dx = fract(x*130.)-.5;
	float quay = horizon+.009;
	float up = (y-quay)*700.;
	float down = (quay-y)*90.;
	col += vec3(1.,.72,.4)*lamp*exp(-dx*dx*40.)*exp(-up*up)*1.4;
	col += vec3(1.,.6,.3)*lamp*exp(-dx*dx*60.)*exp(-down*down)*step(y,horizon)*.35;
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(col,vec3(0.)),vec3(.4545)) : col;
}
"""

const DECK := """
shader_type spatial;
render_mode fog_disabled;
uniform float heat = 0.35;
uniform float scale = 0.8;
varying vec2 p;
vec2 hash2(vec2 q) {
	q = vec2(dot(q,vec2(127.1,311.7)),dot(q,vec2(269.5,183.3)));
	return fract(sin(q)*43758.5453);
}
void vertex() {
	p = VERTEX.xz*scale;
}
void fragment() {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	vec2 stone = vec2(0.0);
	for (int j=-1; j<=1; j++) {
		for (int i=-1; i<=1; i++) {
			vec2 o = vec2(float(i),float(j));
			vec2 r = o+hash2(cell+o)*.8+.1-f;
			float d = dot(r,r);
			if (d < d1) { d2 = d1; d1 = d; stone = cell+o; }
			else if (d < d2) { d2 = d; }
		}
	}
	float edge = sqrt(d2)-sqrt(d1);
	float seam = 1.0-smoothstep(.015,.07,edge);
	float tone = hash2(stone).x;
	float grain = sin(p.x * 21.0 + 1.4 * sin(p.y * 4.0)) * sin(p.y * 27.0 + p.x * 2.0);
	float bevel = 1.0 - smoothstep(0.018, 0.112, edge);
	vec2 slope = vec2(dFdx(bevel), dFdy(bevel));
	NORMAL = normalize(NORMAL + vec3(slope * 0.58, 0.0));
	ALBEDO = mix(vec3(.038,.028,.054),vec3(.134,.078,.064),tone)*(1.0-.77*seam)*(1.0+.06*grain);
	ROUGHNESS = mix(.53,.29,tone) + 0.17 * bevel + 0.03 * grain;
	METALLIC = 0.32;
	float cracks = seam * smoothstep(.55,.96,hash2(stone+3.1).y);
	EMISSION = vec3(1.,.23,.035) * heat * (0.64 * cracks + 0.032 * bevel);
}
"""

const MOLTEN_SHADER := GlassworksMesh.MOLTEN_SHADER

# Tint the live harbour's cloud layer without covering its silhouette or
# duplicating the standalone volcano behind it.
const DUSK := """
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, depth_draw_never;
void fragment() {
	vec3 ray = (INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz;
	float h = max(ray.y, 0.0);
	vec3 col = mix(vec3(1.0, 0.47, 0.16), vec3(0.49, 0.16, 0.36), smoothstep(0.01, 0.29, h));
	col = mix(col, vec3(0.12, 0.085, 0.29), smoothstep(0.18, 0.54, h));
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col, vec3(2.2));
	ALPHA = 0.51 + 0.23 * smoothstep(0.13, 0.48, h);
}
"""

# The same broad highlights in both rooms, projected in activity space.
const REFLECTIONS := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
uniform mat4 to_stage;
uniform vec3 hearth;
uniform float age;
varying vec3 pos;
void vertex() {
	pos = (to_stage * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = pos.xz - hearth.xz;
	float ripple = sin(7.3 * pos.z + sin(pos.x * 2.7) + age * 0.34) * sin(4.0 * pos.x - pos.z);
	float trail = abs(p.x + p.y * sign(hearth.x) * 0.32 + ripple * 0.082);
	float fire = exp(-trail * trail * 0.72 - p.y * p.y * 0.035);
	float line = exp(-trail * trail * 5.0 - p.y * p.y * 0.045);
	float cool = exp(-0.35 * pow(abs(pos.x + hearth.x), 2.0) - p.y * p.y * 0.075);
	vec3 col = vec3(1.0, 0.37, 0.072) * (fire * 0.18 + line * 0.14) + vec3(0.02, 0.17, 0.18) * cool;
	ALBEDO = col;
	ALPHA = 0.68 + 0.19 * ripple;
}
"""

const HALO := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 tint : source_color;
uniform float gain;
void fragment() {
	vec2 p = (UV-.5)*2.;
	float r = length(p);
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint,vec3(.4545)) : tint;
	ALPHA = clamp(gain*exp(-r*r*4.)*(1.-smoothstep(.8,1.,r)),0.,1.);
}
"""

const FLAME := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float gain;
uniform float age;
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
	vec2 a = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(a),hash(a+vec2(1.,0.)),f.x),mix(hash(a+vec2(0.,1.)),hash(a+1.),f.x),f.y);
}
void fragment() {
	vec2 p = UV*2.-1.;
	float h = 1.-UV.y;
	float wob = (noise(vec2(p.x*3.,h*4.-age*1.4))-.5)*.35*h;
	float w = mix(.55,.06,h);
	float body = 1.-smoothstep(w*.55,w,abs(p.x+wob));
	float tongues = noise(vec2(p.x*6.,h*6.-age*2.0));
	float a = body*(1.-smoothstep(.45,1.,h+tongues*.25))*smoothstep(0.,.08,h);
	vec3 c = mix(vec3(1.,.86,.5),vec3(1.,.32,.05),smoothstep(.1,.7,h));
	ALBEDO = OUTPUT_IS_SRGB ? pow(c,vec3(.4545)) : c;
	ALPHA = clamp(a*gain,0.,1.);
}
"""

const WATER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform float age;
uniform float glow;
varying vec2 p;
float hash(vec2 q) {
	vec3 r = fract(vec3(q.xyx)*vec3(.1031,.1030,.0973));
	r += dot(r,r.yzx+33.33);
	return fract((r.x+r.y)*r.z);
}
float noise(vec2 q) {
	vec2 a = floor(q);
	vec2 f = fract(q);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(a),hash(a+vec2(1.,0.)),f.x),mix(hash(a+vec2(0.,1.)),hash(a+1.),f.x),f.y);
}
void vertex() {
	p = VERTEX.xz;
}
void fragment() {
	float far = clamp((-p.y+27.)/55.,0.,1.);
	vec3 c = mix(vec3(.015,.05,.06),vec3(.09,.04,.04),far);
	float ripple = noise(vec2(p.x*.9,p.y*4.+age*.45))*noise(vec2(p.x*2.3-age*.2,p.y*9.));
	c += vec3(1.,.45,.14)*smoothstep(.25,.6,ripple)*(.25+.75*far)*(.35+.65*glow);
	c += vec3(.25,.75,.72)*smoothstep(.5,.8,ripple)*(1.-far)*.12;
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(c,vec3(0.)),vec3(.4545)) : c;
}
"""

const TILE := 1.1
const BOARD_C := Vector3(-0.45,-0.35,-10.0)
const GLASS_Z := 0.24
const SIDES := [Trials.N,Trials.E,Trials.S,Trials.W]
const CRANE_Z := -9.0

var _trial: Trials
var _low := false
var _quiet := false
var _watch := 0.0
var _won_time := -1.0
var _camera := Camera3D.new()
var _sky := ShaderMaterial.new()
var _animated: Array[ShaderMaterial] = []
var _paints := {}
var _shaders := {}

# Glassworks
var _glass_view: GlassworksMesh

# Sun Press
var _press_mesh := SunPressMesh.new()
var _sparks: CPUParticles3D
var _dull: CPUParticles3D
var _anvil_light: OmniLight3D
var _surge := 0.0

# Crane Bay
var _crane_mesh := CraneMesh.new()
var _flame: ShaderMaterial
var _beacon_light: OmniLight3D
var _beacon_halo: ShaderMaterial
var _water: ShaderMaterial

var mapped := false
var live_room: Node3D

func setup(trial: Trials, low: bool, reduced: bool, room: Node3D = null) -> void:
	_trial = trial
	_low = low
	_quiet = reduced
	live_room = room
	mapped = is_instance_valid(room)
	if mapped:
		# Glassworks sits in the open bay east of the twin kilns (front at x = -19.66)
		# so the puzzle board (x = -19.28..-19.00) is fully unobstructed while keeping
		# the glasshouse arcade, Venetian canal, and kilns framed behind it.
		const ORIGINS := [Vector3(-15.0,2.35,13.5), Vector3(-9.25,1.25,-13.43), Vector3(0,3.78,0.74)]
		const ANGLES := [PI / 2, 0, 0]
		const SCALES := [0.4, 0.48, 0.86]
		transform = Transform3D(Basis(Vector3.UP,ANGLES[trial.site]).scaled(Vector3.ONE*SCALES[trial.site]),ORIGINS[trial.site])
	_camera.fov = 45.0
	_camera.near = 0.1
	_camera.far = 140.0
	add_child(_camera)
	_camera.make_current()
	_backdrop()
	match trial.site:
		Trials.Site.GLASS: _glassworks()
		Trials.Site.PRESS: _sun_press()
		Trials.Site.CRANE: _crane_bay()
	_finish_machinery()
	_light_studio()
	present(0.0)

# Building blocks --------------------------------------------------------------

func _sides(n: int) -> int:
	return maxi(8,n/2) if _low else n

func _shader(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = code
		_shaders[key] = s
	return _shaders[key]

func _paint(ink: Color, metal := 0.15, rough := 0.65, glow := 0.0) -> StandardMaterial3D:
	var id := "%s/%.2f/%.2f/%.2f" % [ink.to_html(),metal,rough,glow]
	if not _paints.has(id):
		_paints[id] = _material(ink,metal,rough,glow)
	return _paints[id]

func _material(ink: Color, metal := 0.15, rough := 0.65, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = ink
	m.metallic = metal
	m.roughness = rough
	m.emission_enabled = true
	m.emission = ink
	m.emission_energy_multiplier = glow
	return m

func _molten(energy := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("molten",MOLTEN_SHADER)
	m.set_shader_parameter("energy",energy)
	_animated.append(m)
	return m

func _part(host: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
	return part

func _box(host: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(host,mesh,at,material)

func _cylinder(host: Node3D, radius: float, height: float, at: Vector3, material: Material, sides := 28, bottom := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius if bottom < 0.0 else bottom
	mesh.height = height
	mesh.radial_segments = _sides(sides)
	mesh.rings = 1
	return _part(host,mesh,at,material)

func _node(host: Node3D, at := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = at
	host.add_child(n)
	return n

func _halo(host: Node3D, at: Vector3, width: float, tint: Color, gain: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("halo",HALO)
	m.set_shader_parameter("tint",tint)
	m.set_shader_parameter("gain",gain)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*width
	_part(host,quad,at,m)
	return m

func _light(at: Vector3, tint: Color, energy: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.4
	lamp.shadow_enabled = false
	add_child(lamp)
	return lamp

func _aim(from: Vector3, to: Vector3) -> void:
	_camera.transform = Transform3D(Basis.looking_at(to-from,Vector3.UP),from)

func _backdrop() -> void:
	_sky.shader = Shader.new()
	_sky.shader.code = SKY.replace("OCTAVES","3" if _low else "5")
	_sky.set_shader_parameter("glow",0.0)
	_sky.set_shader_parameter("volcano_x",[0.72,0.3,0.62][_trial.site])
	_animated.append(_sky)
	if mapped:
		return
	var far := 90.0
	var tall := 2.0*far*tan(deg_to_rad(_camera.fov*0.5))*1.25
	var quad := QuadMesh.new()
	quad.size = Vector2(tall*2.5,tall)
	_part(_camera,quad,Vector3(0,0,-far),_sky)

func _deck(y: float, centre: Vector3, size: Vector2, heat := 0.35) -> void:
	var m := ShaderMaterial.new()
	m.shader = _shader("deck",DECK)
	m.set_shader_parameter("heat",heat)
	var plane := PlaneMesh.new()
	plane.size = size
	var deck := _part(self,plane,Vector3(centre.x,y,centre.z),m)
	deck.material_overlay = _floor_sheen()

func _hearth_position() -> Vector3:
	match _trial.site:
		Trials.Site.GLASS:
			return Vector3(4.85, -2.26, -10.45)
		Trials.Site.PRESS:
			return Vector3(-4.6, 0.16, -8.1)
		_:
			return _at(4.1, -0.66, 0.0)


func _floor_sheen() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _shader("reflections", REFLECTIONS)
	mat.set_shader_parameter("to_stage", global_transform.affine_inverse())
	mat.set_shader_parameter("hearth", _hearth_position())
	_animated.append(mat)
	return mat


# Scope overrides to the active view. Never edit shared GLB resources or
# replace the live deck's contact-light shader.
func _room_overlay(title: String, mat: Material) -> void:
	var part := live_room.find_child(title, true, false) as MeshInstance3D
	if part == null:
		return
	var original := part.material_overlay
	part.material_overlay = mat
	tree_exiting.connect(func() -> void:
		if is_instance_valid(part) and part.material_overlay == mat:
			part.material_overlay = original
	, CONNECT_ONE_SHOT)


func _finish_machinery() -> void:
	var amber := _molten(0.69)
	var white := _molten(0.94)
	var polished := {}
	for item in find_children("*", "MeshInstance3D", true, false):
		var part := item as MeshInstance3D
		part.layers |= MACHINE_LAYER
		if part.material_override != null or part.mesh == null:
			continue
		# The press swaps these two meshes, including their surface order.
		if part.mesh.resource_name in ["HotBlank", "SunMedallion"]:
			continue
		_finish_surfaces(part, amber, white, polished)
	if mapped:
		for title in ["SculptedKilnEast", "SculptedKilnWest", "CastingForge"]:
			var part := live_room.find_child(title, true, false) as MeshInstance3D
			if part:
				_finish_surfaces(part, amber, white, polished, true)
		var dusk := ShaderMaterial.new()
		dusk.shader = _shader("dusk", DUSK)
		_room_overlay("LastLight", dusk)
		_room_overlay("ObsidianTerrazzo", _floor_sheen())


func _finish_surfaces(part: MeshInstance3D, amber: ShaderMaterial, white: ShaderMaterial,
		polished: Dictionary, borrowed := false) -> void:
	for i in part.mesh.get_surface_count():
		var source := part.mesh.surface_get_material(i) as StandardMaterial3D
		if source == null or part.get_surface_override_material(i) != null:
			continue
		var finish: Material
		match source.resource_name:
			"Molten gold", "Hot honey":
				finish = amber
			"Pouring gold", "White heat":
				finish = white
			"Rolled brass", "Spun copper", "Cast brass", "Console brass", "Burnished wire":
				if not polished.has(source):
					var metal := source.duplicate() as StandardMaterial3D
					metal.metallic = 0.78
					metal.roughness = 0.27
					metal.clearcoat_enabled = true
					metal.clearcoat = 0.32
					metal.clearcoat_roughness = 0.21
					polished[source] = metal
				finish = polished[source]
			_:
				continue
		part.set_surface_override_material(i, finish)
		if borrowed:
			tree_exiting.connect(func() -> void:
				if is_instance_valid(part) and part.get_surface_override_material(i) == finish:
					part.set_surface_override_material(i, null)
			, CONNECT_ONE_SHOT)


func _light_studio() -> void:
	var rim := DirectionalLight3D.new()
	rim.light_cull_mask = MACHINE_LAYER
	rim.rotation = Vector3(-0.51, 2.47, 0.0)
	rim.light_color = Color("ffad63")
	rim.light_energy = 0.84
	rim.light_specular = 1.1
	add_child(rim)
	var hearth := _hearth_position()
	var fill := _light(Vector3(-hearth.x, 1.15, hearth.z + 2.5), Color("3aabb8"), 0.83, 10.0 * scale.x)
	fill.light_cull_mask = MACHINE_LAYER
	if not _low:
		_light(hearth + Vector3(0, 0.85, 1.5), Color("ff7732"), 1.1, 6.6 * scale.x)
	if not _quiet and not _low:
		_embers(hearth)
		_embers(Vector3(-hearth.x, hearth.y + 0.42, hearth.z - 0.65))


func _embers(at: Vector3) -> void:
	var sparks := CPUParticles3D.new()
	sparks.position = at
	sparks.local_coords = true
	sparks.amount = 42
	sparks.lifetime = 6.0
	sparks.preprocess = 6.0
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(1.62, 0.45, 0.57)
	sparks.direction = Vector3.UP
	sparks.spread = 17.0
	sparks.gravity = Vector3(0.045, 0.12, 0.0)
	sparks.initial_velocity_min = 0.42
	sparks.initial_velocity_max = 0.91
	sparks.scale_amount_min = 0.36
	sparks.scale_amount_max = 1.1
	sparks.color_ramp = Gradient.new()
	sparks.color_ramp.offsets = PackedFloat32Array([0.0, 0.14, 0.55, 1.0])
	sparks.color_ramp.colors = PackedColorArray([Color.TRANSPARENT, Color("fff3a4"), Color("ff9c2c"), Color("ff4c0800")])
	var mote := QuadMesh.new()
	mote.size = Vector2(0.105, 0.146)
	var mat := ShaderMaterial.new()
	mat.shader = _shader("ember", """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = dot(p, p);
	ALBEDO = COLOR.rgb * (1.0 + 0.56 * exp(-r * 22.0));
	ALPHA = COLOR.a * (0.82 * exp(-r * 29.0) + 0.18 * exp(-r * 4.8));
}
""")
	mote.material = mat
	sparks.mesh = mote
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sparks)


func _sparks_at(at: Vector3, tint: Color, count: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	p.emitting = false
	p.one_shot = true
	p.amount = maxi(6,count/2) if _low else count
	p.lifetime = 0.9
	p.explosiveness = 0.92
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 3.4
	p.gravity = Vector3(0,-6.5,0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var dot := SphereMesh.new()
	dot.radius = 0.025
	dot.height = 0.05
	dot.radial_segments = 6
	dot.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = tint
	dot.material = m
	p.mesh = dot
	add_child(p)
	return p

## Soft, slow pulse between 0 and 1. Still in reduced motion.
func _pulse(rate: float, phase := 0.0) -> float:
	if _quiet:
		return 0.5
	return 0.5+0.5*sin(_watch*TAU*rate+phase)

func _furnace(at: Vector3, tall: float) -> void:
	var root := _node(self,at)
	_box(root,Vector3(1.7,tall,1.3),Vector3(0,tall*0.5,0),_paint(OXIDE,0.05,0.85))
	for k in int(tall/0.45):
		_box(root,Vector3(1.74,0.04,1.34),Vector3(0,0.45*(k+1),0),_paint(Color("4a1f17"),0.0,0.9))
	_box(root,Vector3(1.05,0.95,0.2),Vector3(0,1.0,0.6),_paint(IRON_DARK,0.3,0.6))
	_box(root,Vector3(0.8,0.7,0.05),Vector3(0,0.98,0.7),_molten(0.9))
	_box(root,Vector3(1.95,0.18,1.5),Vector3(0,tall,0),_paint(IRON,0.5,0.45))
	_cylinder(root,0.3,2.2,Vector3(0.3,tall+1.1,-0.2),_paint(IRON_DARK,0.4,0.6),16)
	_halo(root,Vector3(0,1.0,0.8),2.4,EMBER,0.45)

# Glassworks -------------------------------------------------------------------

func _glassworks() -> void:
	_aim(Vector3(0,0.15,0.2),Vector3(0,-0.05,-10))
	if not mapped:
		_deck(-2.35,Vector3(0,0,-9),Vector2(40,22))
	_glass_view = GlassworksMesh.new()
	add_child(_glass_view)
	_glass_view.setup(_trial,_low,_quiet)
	if mapped:
		Props.mute_attract(self,live_room,["GlassTable"])
	else:
		Props.place(self,KILN,Vector3(-5.15,-2.35,-11.1),1.34,0.18,"GlassKiln")
		Props.place(self,CASTING,Vector3(5.4,-2.35,-11.8),0.95,-0.24)
	_light(Vector3(-1.0,1.8,-6.5),Color("ffc38a"),1.6,13.0)
	_light(Vector3(4.5,3.0,-7.0),Color("8fe8e0"),0.5,11.0)

func _glass_present(delta: float) -> void:
	_sky.set_shader_parameter("glow",_glass_view.present(delta))

# Sun Press --------------------------------------------------------------------

func _sun_press() -> void:
	_aim(Vector3(0,3.55,2.3),Vector3(0,0.4,-4.0))
	if not mapped:
		_deck(-0.6,Vector3(0,0,-6),Vector2(30,24),0.5)
	_press_mesh.build(self,_trial,_quiet,live_room)
	var under := Vector3(0,0,-4.0+Trials.RING)
	_sparks = _sparks_at(Vector3(0,0.75,under.z),Color("ffd27a"),28)
	_dull = _sparks_at(Vector3(0,0.75,under.z),Color("b0643c"),8)
	_anvil_light = _light(Vector3(0,1.0,under.z+0.6),Color("ffb060"),0.4,5.0)
	_light(Vector3(2.8,4.2,-1.2),Color("ffd8a8"),1.5,14.0)
	_light(Vector3(-4.0,2.6,-6.5),Color("8fe8e0"),0.6,12.0)
	_furnace(Vector3(-4.6,-0.6,-8.5),3.6)
	_furnace(Vector3(4.8,-0.6,-8.8),3.2)

func _press_present(delta: float) -> void:
	_press_mesh.present(delta)
	var g := _trial
	var settle := clampf(_won_time/1.5,0.0,1.0) if _won_time >= 0.0 else 0.0
	for cue in g.cues:
		if cue == "strike":
			_sparks.restart()
			_surge = 0.45 if _quiet else 1.0
		elif cue == "miss":
			_dull.restart()
	_surge = maxf(0.0,_surge-delta*2.2)
	_anvil_light.light_energy = 0.4+1.6*_surge+1.0*settle
	_sky.set_shader_parameter("glow",settle)

# Crane Bay --------------------------------------------------------------------

func _at(x: float, y: float, dz := 0.0) -> Vector3:
	return Vector3(x,y,CRANE_Z+dz)

func _crane_bay() -> void:
	_aim(Vector3(0,1.25,3.2),Vector3(0,0.3,CRANE_Z))
	_water = ShaderMaterial.new()
	_water.shader = _shader("water",WATER)
	_animated.append(_water)
	var sea := PlaneMesh.new()
	sea.size = Vector2(140,56)
	if not mapped:
		_part(self,sea,_at(0,Trials.FLOOR-0.6,-2.9-28.0),_water)
		_ship(_at(-4.5,Trials.FLOOR-0.6,-11.0))
	_crane_mesh.build(self,_trial,_quiet,live_room,CRANE_Z)
	var rack: Vector3 = Trials.RACK
	var seat: Vector3 = Trials.SEAT
	_halo(self,_at(rack.x,rack.z-0.4,0.6),2.2,EMBER,0.25)
	# Sunfire beacon behind the plinth.
	var beacon := _at(seat.x,Trials.FLOOR,-1.4)
	Props.place(self,BEACON,beacon)
	_flame = ShaderMaterial.new()
	_flame.shader = _shader("flame",FLAME)
	_flame.set_shader_parameter("gain",0.0)
	_animated.append(_flame)
	var tongue := QuadMesh.new()
	tongue.size = Vector2(1.7,2.6)
	_part(self,tongue,beacon+Vector3(0,4.9,0.05),_flame)
	_beacon_halo = _halo(self,beacon+Vector3(0,4.4,0.0),5.5,MOLTEN,0.0)
	_beacon_light = _light(beacon+Vector3(0,4.2,1.2),Color("ffb060"),0.0,12.0)
	_light(_at(0,3.2,3.0),Color("ffd8b0"),1.4,18.0)
	_light(_at(-3.0,0.0,-6.0),Color("8fe8e0"),0.8,14.0)
	_light(_at(rack.x,rack.z+0.4,1.0),Color("ff8a4a"),0.6,4.0)

func _ship(at: Vector3) -> void:
	var hull := _node(self,at)
	_box(hull,Vector3(7.0,1.1,1.8),Vector3(0,0.3,0),_paint(Color("1d1416"),0.2,0.7))
	_box(hull,Vector3(2.6,1.0,1.4),Vector3(-1.2,1.3,0),_paint(Color("2a1c1c"),0.2,0.7))
	_cylinder(hull,0.18,1.6,Vector3(-0.6,2.4,0),_paint(OXIDE,0.3,0.6),12)
	for k in 6:
		_box(hull,Vector3(0.18,0.12,0.04),Vector3(-2.8+k*1.1,0.45,0.92),_paint(Color("ffc27a"),0.0,0.6,1.6))

func _crane_present(delta: float) -> void:
	_crane_mesh.present(delta)
	var settle := clampf(_won_time/2.5,0.0,1.0) if _won_time >= 0.0 else 0.0
	_flame.set_shader_parameter("gain",settle)
	_beacon_halo.set_shader_parameter("gain",settle*(0.55+0.1*_pulse(0.3)))
	_beacon_light.light_energy = settle*2.4
	_water.set_shader_parameter("glow",settle)
	_sky.set_shader_parameter("glow",settle)

# Presentation -----------------------------------------------------------------

func present(delta: float) -> void:
	if not _quiet:
		_watch += delta
		for m in _animated:
			m.set_shader_parameter("age",_watch)
	if _trial.won:
		_won_time = 0.0 if _won_time < 0.0 else _won_time+delta
	match _trial.site:
		Trials.Site.GLASS:
			_glass_present(delta)
		Trials.Site.PRESS:
			_press_present(delta)
		Trials.Site.CRANE:
			_crane_present(delta)
