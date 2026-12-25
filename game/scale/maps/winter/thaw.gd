extends Node3D
## Winter goes, spring comes. Bare paving melts the frost beside it, a spring
## under the paper warms its own corner, and once all four run and the floor is
## nearly clear the cherry blooms and the valley outside turns green.
## Works drives it. A garden without works (benches, old saves) is in spring.
const Layout = preload("res://game/scale/maps/winter/layout.gd")
const Pour = preload("res://game/scale/maps/pour.gd")
const FROST := preload("res://game/scale/maps/winter/frost.gdshader")
const BLOSSOM := preload("res://game/scale/maps/winter/blossom.gdshader")
const MEADOW := preload("res://game/scale/maps/winter/meadow.gdshader")
const FROM := Vector2(-25.5,-19.5)
const SIZE := Vector2(51.0,31.5)
const COLS := 34
const ROWS := 21
const SKIP := 3
## Snow coats made in one go behind the room card.
const COATS := 6
const FRONT := 3.0
const REACH := [11.5,15.0,15.0,14.0]
const WAVE_SECONDS := 5.0
const BLOOM_SECONDS := 6.0
const COLD_AIR := Color("c4d8ff")
const WARM_AIR := Color("f3d3ea")
const COLD_SUN := Color("ffe0cf")
const WARM_SUN := Color("ffc78f")
const COLD_SKY := Color("6a74a8")
const WARM_SKY := Color("6f5c9e")
const ICICLE := """
shader_type spatial;
#include "res://game/scale/maps/winter/thaw.gdshaderinc"
// Hangs from an edge. It thins from the tip up as the warm front passes.
varying float tip;
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float own = fract(sin(dot(root.xz,vec2(41.3,289.1)))*4375.85);
	float melt = smoothstep(0.35+0.4*own,0.60+0.4*own,thaw_at(root.xz));
	tip = 0.5-VERTEX.y;
	VERTEX.y = -tip*(1.0-melt);
	VERTEX.xz *= 1.0-0.7*melt;
	VERTEX *= step(melt,0.99);
}
void fragment() {
	float rim = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),2.0);
	ALBEDO = mix(vec3(0.80,0.91,1.0),vec3(0.42,0.66,0.86),tip);
	EMISSION = vec3(0.45,0.72,0.95)*(0.10+0.35*rim);
	ROUGHNESS = 0.12;
	SPECULAR = 0.8;
}
"""
const MOTES := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
#include "res://game/scale/maps/winter/thaw.gdshaderinc"
// Loose snow under the glass. Each juice turns more of it into blossom, and a
// third of the pieces lie on tiles that are swept, moving a little in the air.
uniform float now = 0.0;
uniform float petals = 0.0;
uniform float amount = 1.0;
varying float own;
varying float petal;
varying float turn_light;
void vertex() {
	float s = INSTANCE_CUSTOM.x;
	own = fract(s*7.31);
	petal = step(fract(s*13.7),petals);
	float a = s*61.0;
	vec3 at;
	float size;
	vec3 q = VERTEX;
	if (fract(s*17.9) < 0.36) {
		// A gust every now and then carries it a hand further.
		vec2 spot = SWEPT_FROM+SWEPT_SIZE*fract(vec2(s*37.17,s*91.73));
		float gust = now*0.16+s*19.0;
		float hop = smoothstep(0.86,1.0,fract(gust));
		spot += vec2(1.0,0.45)*(floor(gust)+hop)*0.37;
		spot = SWEPT_FROM+mod(spot-SWEPT_FROM,SWEPT_SIZE);
		vec2 seen = textureLod(swept,(spot-SWEPT_FROM)/SWEPT_SIZE,0.0).rg;
		float bare = smoothstep(0.80,0.97,seen.r/max(seen.g,0.6));
		at = vec3(spot.x,0.016+0.10*sin(hop*3.14159),spot.y);
		size = 0.052*bare*petal;
		float t = a+hop*3.0;
		q = vec3(cos(t)*q.x-sin(t)*q.z*0.72,0.0,sin(t)*q.x+cos(t)*q.z*0.72)*size;
		q.y = size*0.35*VERTEX.x*VERTEX.x+0.3*size*hop*VERTEX.z;
		turn_light = 0.96;
	} else {
		float life = fract(now*mix(0.045,0.075,fract(s*3.7))+s*9.1);
		float r = mix(12.5,mix(7.0,13.0,fract(s*2.9)),petal)*sqrt(fract(s*5.3));
		at = vec3(-2.83*petal+cos(a)*r,mix(6.8,5.2,petal)*(1.0-life)+0.04,-5.3*petal+sin(a)*r*0.8);
		at.xz += vec2(sin(now*0.7+s*31.0),cos(now*0.5+s*23.0))*(0.35+0.5*petal);
		float t = now*(1.1+own)+s*37.0;
		mat3 turn = mat3(vec3(cos(t),0.0,-sin(t)),vec3(0.0,1.0,0.0),vec3(sin(t),0.0,cos(t)))
			* mat3(vec3(1.0,0.0,0.0),vec3(0.0,cos(t*0.7),sin(t*0.7)),vec3(0.0,-sin(t*0.7),cos(t*0.7)));
		size = mix(0.014,0.044,petal)*step(own,amount)*smoothstep(0.0,0.08,life)*(1.0-smoothstep(0.94,1.0,life));
		q *= vec3(size,size,size*0.72);
		q.y += petal*size*0.5*(VERTEX.x*VERTEX.x);
		q = turn*q;
		turn_light = 0.78+0.30*abs(turn[1].y);
	}
	VERTEX = at+q;
}
void fragment() {
	vec3 blossom = mix(vec3(1.0,0.56,0.70),vec3(1.0,0.86,0.88),own);
	vec3 c = mix(vec3(0.92,0.96,1.0),blossom,petal)*turn_light;
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
"""

## Seconds each piece of water has been running since it thawed.
var lake_clock := 0.0
var falls_clock := 0.0
var open := 0
## Juices drunk. Each one spreads spring to the rest of its wing, turns a part
## of the crown pink and sends petals over the bare floor.
var drunk := 0
var bud := 0.0
var blooming := false
var crown := 1.0
var falls := 1.0
var season := 1.0
var winter := false
var _low := false
var _still := false
var _paints: Array[ShaderMaterial] = []
var _valley: Array[ShaderMaterial] = []
var _crown: Array[ShaderMaterial] = []
var _cascade: ShaderMaterial
var _jets: Node3D
var _overlay: ShaderMaterial
var _snowy: Array[GeometryInstance3D] = []
var _front := PackedFloat32Array([0,0,0,0])
var _map := ImageTexture.new()
var _sum := PackedFloat32Array()
var _have := PackedFloat32Array()
var _row := 0
var _seen := -1
var _bare := 0.0
var _world: Environment
var _sun: DirectionalLight3D
var _motes: MultiMeshInstance3D
var _coats: Array[MeshInstance3D] = []
var _icicles: MultiMeshInstance3D
var _edges := PackedVector3Array()
var _drip: ShaderMaterial
var _drift: ShaderMaterial
var _clock := 0.0
var _storm := 0.0
var _petals := 0.0

func setup(low: bool, still: bool, paints: Array, cascade: ShaderMaterial) -> void:
	name = "Thaw"
	_low = low
	_still = still
	for paint: ShaderMaterial in paints:
		_paints.append(paint)
	_cascade = cascade
	_sum.resize(COLS*ROWS)
	_have.resize(COLS*ROWS)
	_map.set_image(_blank())

static func _blank() -> Image:
	return Image.create_empty(COLS,ROWS,false,Image.FORMAT_RGF)

## The crown keeps its lanterns and bark; only the blossom wears snow.
func adopt_tree(tree: Node3D) -> void:
	var shared := {}
	for part: MeshInstance3D in tree.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var own := part.mesh.surface_get_material(i) as BaseMaterial3D
			if not own or not (own.resource_name.begins_with("Sakura") or own.resource_name=="BlossomHeart"):
				continue
			if not shared.has(own.resource_name):
				var paint := ShaderMaterial.new()
				paint.shader = BLOSSOM
				paint.set_shader_parameter(&"tint",own.albedo_color)
				paint.set_shader_parameter(&"rough",own.roughness)
				paint.set_shader_parameter(&"shine",own.emission_energy_multiplier*own.emission.get_luminance() if own.emission_enabled else 0.0)
				shared[own.resource_name] = paint
				_crown.append(paint)
			part.set_surface_override_material(i,shared[own.resource_name])

## Firs share one mesh per height. A copy keeps the imported one untouched.
func adopt_firs(grove: Node3D) -> void:
	var shared := {}
	for trees: MultiMeshInstance3D in grove.get_children():
		var mesh := trees.multimesh.mesh.duplicate() as Mesh
		for i in mesh.get_surface_count():
			var own := mesh.surface_get_material(i) as BaseMaterial3D
			if not own or not own.resource_name in ["Fresh snow highlights","Blue shadow snow"]:
				continue
			if not shared.has(own.resource_name):
				var paint := ShaderMaterial.new()
				paint.shader = MEADOW
				paint.set_shader_parameter(&"snow",own.albedo_color)
				paint.set_shader_parameter(&"green",Color("3f7a4e") if own.resource_name.begins_with("Fresh") else Color("28594a"))
				shared[own.resource_name] = paint
				_valley.append(paint)
			mesh.surface_set_material(i,shared[own.resource_name])
		trees.multimesh.mesh = mesh

## Models with their own materials get the snow as a second coat.
func adopt(parts: Array) -> void:
	for node: Node in parts:
		for mesh in ([node] if node is GeometryInstance3D else [])+node.find_children("*","GeometryInstance3D",true,false):
			if not mesh is Label3D:
				_snowy.append(mesh)

func jets(node: Node3D) -> void:
	_jets = node

func light(world: Environment, sun: DirectionalLight3D) -> void:
	_world = world
	_sun = sun
	_air()

## Works calls this once, with what a save already woke.
## With `steps` the snow, icicles and motes are left to the calls it returns.
func begin(awake: int, sipped: int, bloomed: bool, bare: float, steps := false) -> Array[Callable]:
	winter = true
	_bare = bare
	_overlay = ShaderMaterial.new()
	_overlay.shader = FROST
	_overlay.set_shader_parameter(&"frozen",true)
	_overlay.set_shader_parameter(&"swept",_map)
	for paint in _paints:
		paint.set_shader_parameter(&"frozen",true)
		paint.set_shader_parameter(&"swept",_map)
	for i in 4:
		if awake & (1 << i):
			open |= 1 << i
			_front[i] = _far(i,sipped)
	drunk = sipped
	bud = _budding()
	blooming = bloomed
	crown = 1.0 if bloomed else 0.0
	falls = 1.0 if awake & 8 else 0.0
	season = _season()
	_petals = _share()
	var rest: Array[Callable] = []
	for at in range(0,_snowy.size(),COATS):
		rest.append(_coat.bind(at,at+COATS))
	rest.append(_hang)
	rest.append(_build_motes)
	rest.append(_write)
	if not steps:
		for part in rest:
			part.call()
		rest.clear()
	else:
		_write()
	return rest

func wake(i: int) -> void:
	open |= 1 << i

func sip(i: int) -> void:
	drunk |= 1 << i
	_storm = maxf(_storm,0.55)

# An open spring thaws the middle of its wing, its juice the rest.
static func _far(i: int, sipped: int) -> float:
	return 1.0 if sipped & (1 << i) else 0.40

func _sips() -> int:
	return (drunk & 1)+(drunk >> 1 & 1)+(drunk >> 2 & 1)+(drunk >> 3 & 1)

func _budding() -> float:
	return 0.17*_sips()+0.10*float(drunk != 0)

func _share() -> float:
	return 1.0 if blooming else 0.18*_sips()

func bloom() -> void:
	blooming = true
	_storm = 1.0

func _season() -> float:
	if blooming:
		return 1.0
	var n := 0
	for i in 4:
		n += (open >> i) & 1
	return 0.05*n+0.09*_sips()+0.22*_bare

func step(delta: float) -> void:
	if not winter:
		return
	var moved := false
	for i in 4:
		var goal := 1.0 if blooming else (_far(i,drunk) if open & (1 << i) else 0.0)
		if _front[i] != goal:
			_front[i] = move_toward(_front[i],goal,delta/WAVE_SECONDS)
			moved = true
	if blooming and crown < 1.0:
		crown = minf(1.0,crown+delta/BLOOM_SECONDS)
		moved = true
	if bud < _budding():
		bud = minf(_budding(),bud+delta*0.07)
		moved = true
	if open & 8 and falls < 1.0:
		falls = minf(1.0,falls+delta/3.5)
		moved = true
	var goal := _season()
	if absf(season-goal) > 0.002:
		season = move_toward(season,goal,delta*0.09)
		moved = true
	if moved:
		_write()
	_clock = fmod(_clock+delta,3600.0)
	_petals = move_toward(_petals,_share(),delta*0.4)
	_storm = maxf(0.0,_storm-delta/14.0)
	if _drift and _still:
		# Nothing falls or drifts. The petals simply lie there.
		_drift.set_shader_parameter(&"petals",_petals)
		_drift.set_shader_parameter(&"amount",0.0)
	elif _drift:
		# Snow stops as the hall warms; a storm of blossom then thins out.
		var share := maxf(lerpf(clampf(1.0-_bare*1.3,0.0,1.0),0.16,_petals),smoothstep(0.0,0.7,_storm))
		_drift.set_shader_parameter(&"now",_clock)
		_drift.set_shader_parameter(&"petals",_petals)
		_drift.set_shader_parameter(&"amount",share)

func _write() -> void:
	var fronts: Array[Vector4] = []
	for i in 4:
		var s := Layout.SPRINGS[i] as Vector2
		var reach: float = 62.0 if blooming else REACH[i]
		# The front leaves quickly and slows down as it spreads.
		var t := 1.0-pow(1.0-_front[i],2.0)
		if blooming:
			t = maxf(t*REACH[i]/62.0,crown)
		fronts.append(Vector4(s.x,s.y,t*(reach+FRONT)+0.001,FRONT))
	for paint in _paints+[_overlay,_drip,_drift]:
		if not paint:
			continue
		paint.set_shader_parameter(&"warm",fronts)
		paint.set_shader_parameter(&"season",season)
	for paint in _valley:
		paint.set_shader_parameter(&"season",season)
	for paint in _crown:
		paint.set_shader_parameter(&"bloom",maxf(crown,bud))
	if _cascade:
		_cascade.set_shader_parameter(&"ice",1.0-falls)
	if _jets:
		_jets.visible = warm_at(Layout.TREE) > 0.9
	for coat in _coats:
		coat.visible = crown < 1.0 and warm_at(Vector2(coat.position.x,coat.position.z)) < 1.0
	if _icicles:
		_icicles.visible = crown < 1.0
	_air()

# One draw for the snow on a whole model, instead of one for each of its parts.
func _coat(from: int, to: int) -> void:
	for part in _snowy.slice(from,to):
		var whole := part as MeshInstance3D
		if not whole or not whole.mesh:
			continue
		var tool := SurfaceTool.new()
		var model: Mesh = whole.get_meta(Pour.FROM,whole.mesh)
		for i in model.get_surface_count():
			tool.append_from(model,i,Transform3D.IDENTITY)
		var coat := MeshInstance3D.new()
		coat.name = "Snow"
		coat.mesh = tool.commit()
		coat.material_override = _overlay
		coat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(coat)
		coat.transform = _place(whole)
		_coats.append(coat)

# Works may build before the garden stands in the tree.
func _place(node: Node3D) -> Transform3D:
	var at := node.transform
	var up := node.get_parent()
	while up is Node3D and up != get_parent():
		at = (up as Node3D).transform*at
		up = up.get_parent()
	return at

## Edges that carry icicles until warm air reaches them: pairs of points.
func eaves(edges: PackedVector3Array) -> void:
	_edges = edges

func _hang() -> void:
	if _edges.is_empty() or crown >= 1.0:
		return
	var spots: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 1204
	for k in range(0,_edges.size(),2):
		var a := _edges[k]
		var b := _edges[k+1]
		var along := rng.randf_range(0.0,0.2)
		while along < a.distance_to(b):
			var size := 0.12+0.42*pow(rng.randf(),2.2)
			var thick := 0.65+size*1.3
			spots.append(Transform3D(Basis.from_scale(Vector3(thick,size,thick)),a+a.direction_to(b)*along))
			along += rng.randf_range(0.07,0.30)*(2.0 if _low else 1.0)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.028
	cone.bottom_radius = 0.0
	cone.height = 1.0
	cone.radial_segments = 5
	cone.rings = 0
	cone.cap_bottom = false
	_drip = ShaderMaterial.new()
	_drip.shader = Shader.new()
	_drip.shader.code = ICICLE
	_drip.set_shader_parameter(&"frozen",true)
	_drip.set_shader_parameter(&"swept",_map)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = cone
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i,spots[i])
	_icicles = MultiMeshInstance3D.new()
	_icicles.name = "Icicles"
	_icicles.multimesh = many
	_icicles.material_override = _drip
	_icicles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_icicles)

## The same front the shaders draw, for things that open or start to run.
func warm_at(p: Vector2) -> float:
	if not winter or crown >= 1.0:
		return 1.0
	var best := 0.0
	for i in 4:
		var reach: float = (1.0-pow(1.0-_front[i],2.0))*(REACH[i]+FRONT)
		best = maxf(best,1.0-smoothstep(reach-FRONT,reach,p.distance_to(Layout.SPRINGS[i])))
	return best

func _air() -> void:
	var t := smoothstep(0.05,0.95,season)
	if _world:
		_world.ambient_light_color = COLD_AIR.lerp(WARM_AIR,t)
		_world.background_color = COLD_SKY.lerp(WARM_SKY,t)
	if is_instance_valid(_sun):
		_sun.light_color = COLD_SUN.lerp(WARM_SUN,t)

## Read a few rows of the floor per call, so no frame carries the whole hall.
func sweep(field, all := false) -> void:
	if not winter or crown >= 1.0 or (_row == 0 and field.pulse == _seen and not all):
		return
	if _row == 0:
		_seen = field.pulse
	var remaining: PackedInt32Array = field.remaining
	var first: PackedInt32Array = field.first
	var cols: int = field.cols
	var rows: int = field.rows
	var pitch: float = field.PITCH
	var stop := rows if all else mini(rows,_row+SKIP*2)
	while _row < stop:
		var z := floori((field.min_z+(_row+0.5)*pitch-FROM.y)*ROWS/SIZE.y)*COLS
		var base := _row*cols
		for x in range(1,cols,SKIP):
			var c := base+x
			var full := first[c+1]-first[c]
			if full:
				var k := z+floori((field.min_x+(x+0.5)*pitch-FROM.x)*COLS/SIZE.x)
				_have[k] += 1.0
				# The last flakes on a tile do not hold the frost.
				_sum[k] += 1.0-minf(1.0,maxf(0.0,float(remaining[c])/full-0.03)*1.6)
		_row += SKIP
	if _row < rows:
		return
	_row = 0
	var raw := PackedFloat32Array()
	raw.resize(COLS*ROWS*2)
	var had := 0.0
	var bare := 0.0
	for k in COLS*ROWS:
		raw[k*2] = _sum[k]
		raw[k*2+1] = _have[k]
		had += _have[k]
		bare += _sum[k]
	_sum.fill(0.0)
	_have.fill(0.0)
	_bare = bare/maxf(1.0,had)
	_map.update(Image.create_from_data(COLS,ROWS,false,Image.FORMAT_RGF,raw.to_byte_array()))

func _build_motes() -> void:
	if _low or _motes:
		return
	_drift = ShaderMaterial.new()
	_drift.shader = Shader.new()
	_drift.shader.code = MOTES
	_drift.set_shader_parameter(&"frozen",true)
	_drift.set_shader_parameter(&"swept",_map)
	var face := PlaneMesh.new()
	face.size = Vector2.ONE*2.0
	face.subdivide_width = 1
	face.material = _drift
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = face
	many.instance_count = 1000
	many.custom_aabb = AABB(Vector3(-26,-0.5,-20),Vector3(52,9,33))
	for i in many.instance_count:
		many.set_instance_transform(i,Transform3D.IDENTITY)
		many.set_instance_custom_data(i,Color(fposmod(i*0.61803,1.0),0,0,0))
	_motes = MultiMeshInstance3D.new()
	_motes.name = "SnowAndPetals"
	_motes.multimesh = many
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_motes)
