extends Node3D
## A constellation over the live columns. The clock's latch is derived from
## the same counters as the paper, so even old or partial clears are exact.
const Field = preload("res://game/scale/field.gd")
const Dial = preload("res://game/scale/orbital_dial.gd")
const SITE := Vector2(0,5.65)
const RADIUS := 0.52
const STARS := 24
const SPARK := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
void vertex() {
	vec3 center = (VIEW_MATRIX*MODEL_MATRIX)[3].xyz;
	POSITION = PROJECTION_MATRIX*vec4(center+VERTEX,1.0);
}
void fragment() {
	vec2 p = abs(UV*2.0-1.0);
	// Four rays of light that thin out, round a small bright heart.
	float reach = max(0.0,1.0-length(p));
	float rays = exp(-30.0*min(p.x,p.y))*reach*reach;
	float heart = exp(-26.0*dot(p,p));
	vec3 gilt = mix(vec3(1.0,0.38,0.02),vec3(1.0,0.86,0.42),clamp(heart*1.4+rays*0.3,0.0,1.0));
	float shine = clamp(1.7*rays+0.30*reach*reach*reach+heart,0.0,1.0);
	// A night-blue shade behind it, so that the gold shows on pale paper too.
	float night = 0.68*smoothstep(0.1,0.6,reach);
	ALPHA = shine+night*(1.0-shine);
	ALBEDO = mix(vec3(0.03,0.05,0.16),gilt,shine/max(ALPHA,0.001));
}
"""
const SEAL := """
shader_type spatial;
render_mode unshaded;
uniform float sweep;
void fragment() {
	vec2 p = UV*2.0-1.0;
	float radius = length(p);
	float phase = atan(p.y,p.x+0.000001);
	float rays = abs(cos(phase*6.0));
	float ticks = step(0.97,abs(cos(phase*12.0)));
	float outer = abs(radius-0.91);
	float inner = abs(radius-0.62);
	float spark = radius-0.24-0.26*pow(rays,5.0);
	float mark = min(spark,min(outer-0.026,inner-0.016));
	if (ticks>0.5) mark=min(mark,abs(radius-0.825)-0.086);
	if (mark>0.016) discard;
	vec3 brass = mix(vec3(1.0,0.66,0.18),vec3(0.15,0.9,1.0),step(0.9,radius));
	ALBEDO = mix(brass,vec3(0.072,0.11,0.18),smoothstep(-0.005,0.012,mark));
	ALBEDO += (1.0-smoothstep(0.0,0.17,abs(radius-sweep)))*vec3(0.75,0.6,0.42);
}
"""
# Coordinates in the plane's local XZ frame keep the arrow facing the
# destination regardless of camera heading or texture orientation.
const NEEDLE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec2 p;
void vertex() {
	p = VERTEX.xz / 0.16;
}
void fragment() {
	float wing = max(abs(p.y - 0.30 + abs(p.x)*0.72) - 0.21,abs(p.x)-0.88);
	float star = abs(p.x)+abs(p.y+0.48)*0.72-0.15;
	float mark = min(wing,star);
	if (mark > 0.085) discard;
	vec3 enamel = mix(vec3(0.0,0.76,0.97),vec3(1.0,0.72,0.20),step(-0.02,p.y));
	ALBEDO = mix(enamel,vec3(0.014,0.026,0.075),smoothstep(-0.02,0.05,mark));
}
"""
var bearing := 0
var trail := MultiMeshInstance3D.new()
var cells := PackedInt32Array()
var awake := false
var progress := 0.0
var sun: Node3D
var inner_orbit: Node3D
var outer_orbit: Node3D
var sparks := MultiMeshInstance3D.new()
var seal := MeshInstance3D.new()
var gold := ShaderMaterial.new()
var _initial := 0
var _remaining := 0
var _startup := 0.0
var _low := false
var dial := Dial.new()
var _beckon := MeshInstance3D.new()
var _beckon_shine := ShaderMaterial.new()
var _untouched := -1 # Paper under the stars when the player came in.
var _field: Field

func setup(field: Field, low: bool) -> void:
	name = "OrbitalClock"
	_low = low
	var scene := load("res://assets/props/orbital-clock.glb") as PackedScene
	var model := scene.instantiate() as Node3D
	add_child(model)
	model.position = Vector3(0,5.65,-9.75)
	sun = model.find_child("Sun",true,false) as Node3D
	inner_orbit = model.find_child("InnerOrbit",true,false) as Node3D
	outer_orbit = model.find_child("OuterOrbit",true,false) as Node3D
	var tile := PlaneMesh.new()
	tile.size = Vector2.ONE*0.88
	gold.shader = Shader.new()
	gold.shader.code = SEAL
	tile.material = gold
	seal.mesh = tile
	seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seal.position = Vector3(SITE.x,0.012,SITE.y)
	add_child(seal)
	var needle := PlaneMesh.new()
	needle.size = Vector2.ONE*0.32
	var enamel := ShaderMaterial.new()
	enamel.shader = Shader.new()
	enamel.shader.code = NEEDLE
	needle.material = enamel
	trail.multimesh = MultiMesh.new()
	trail.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	trail.multimesh.mesh = needle
	trail.multimesh.instance_count = 4
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.hide()
	add_child(trail)
	seal.hide()
	var star := QuadMesh.new()
	star.size = Vector2.ONE*0.36
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SPARK
	star.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = star
	batch.instance_count = STARS
	sparks.multimesh = batch
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sparks)
	var big := QuadMesh.new()
	big.size = Vector2.ONE*0.75
	_beckon_shine.shader = Shader.new()
	_beckon_shine.shader.code = SPARK.replace("depth_draw_never;","depth_draw_never, depth_test_disabled;\nuniform float size = 1.0;").replace("center+VERTEX","center+VERTEX*size")
	big.material = _beckon_shine
	_beckon.mesh = big
	_beckon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beckon.hide()
	add_child(_beckon)
	var middle := field.grid_at(SITE.x,SITE.y)
	var extent := ceili(RADIUS/Field.PITCH)
	for dz in range(-extent,extent+1):
		for dx in range(-extent,extent+1):
			var c := middle+dz*field.cols+dx
			if field.centers[c].distance_squared_to(SITE) <= RADIUS*RADIUS:
				cells.append(c)
				_initial += field.first[c+1]-field.first[c]
	_remaining = -1
	if refresh(field):
		_startup = 1.0
		gold.set_shader_parameter("sweep",1.25)
	_field = field
	dial.setup(1.0-float(field.live_count)/field.total,awake,low)
	add_child(dial)

func refresh(field: Field) -> bool:
	if awake:
		return false
	var left := 0
	var live := 0
	for c in cells:
		left += field.remaining[c]
		live += int(field.remaining[c]>0)
	if left == _remaining:
		return false
	_remaining = left
	progress = 1.0-float(left)/maxi(1,_initial)
	if left == 0:
		awake = true
		sparks.multimesh.visible_instance_count = 0
		sparks.hide()
		seal.show()
		return true
	# Spread the markers across the occupied footprint. Near the end every
	# last column gets its own glint, even if the middle has been emptied.
	var shown := mini(live,STARS)
	var sample := 0
	var index := 0
	for c in cells:
		if not field.remaining[c]:
			continue
		if index == floori(float(sample*live)/shown):
			var p := field.centers[c]
			var pos := Vector3(p.x,field.remaining[c]*field.rise+0.16,p.y)
			sparks.multimesh.set_instance_transform(sample,Transform3D(Basis.IDENTITY,pos))
			sample += 1
		index += 1
	sparks.multimesh.visible_instance_count = shown
	return false

# The two existing save records are authoritative, including legacy clears.
# The dock lies south (+Z) of the disc. Re-seat each compass needle on the
# remaining paper after a pull, even if the pull missed the clock itself.
func link(field: Field, claimed: bool) -> void:
	bearing = int(awake)-int(claimed)
	trail.visible = bearing != 0
	if not bearing:
		return
	trail.position.z = 6.89
	trail.rotation.y = PI if bearing < 0 else 0.0
	for i in 4:
		var local_z := (i-1.5)*0.34
		var z := trail.position.z + local_z*bearing
		var height := 0.0
		for dx in [-0.14,0.0,0.14]:
			for dz in [-0.11,0.0,0.11]:
				height = maxf(height,field.height(Vector2(dx,z+dz)))
		trail.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(0,height+0.085,local_z)))

func live_star(field: Field, eye: Vector3) -> Vector3:
	var target := Vector3.INF
	var distance := INF
	for c in cells:
		if not field.remaining[c]:
			continue
		var p := field.centers[c]
		var tip := Vector3(p.x,(field.remaining[c]-0.25)*field.rise,p.y)
		var d := eye.distance_squared_to(tip)
		if d < distance:
			distance = d
			target = tip
	return target

## A gold star over the nearest pile that hides the seal. The bright sun above
## is gold too, so the floor target needs a mark of its own.
func point_out(eye: Camera3D, wanted: bool) -> void:
	var target := live_star(_field,eye.global_position) if wanted and not awake else Vector3.INF
	if target.is_finite():
		var near := Vector2(target.x,target.z).distance_to(Vector2(eye.global_position.x,eye.global_position.z))
		# Close by it is smaller, and gone with the first pull: until then the
		# stars on the pale paper need its night-blue ground.
		var left := 0
		for c in cells:
			left += _field.remaining[c]
		if _untouched < 0:
			_untouched = left
		var whole := left >= _untouched
		var size := (lerpf(0.55,1.0,smoothstep(1.4,2.8,near)) if whole else smoothstep(1.4,2.8,near))*clampf(near*0.12,0.75,1.7)
		_beckon_shine.set_shader_parameter("size",size)
		if size < 0.02:
			target = Vector3.INF
		var bob := 0.0 if _low else 0.05*sin(Time.get_ticks_msec()*0.003)
		var aim := target+Vector3.UP*(0.85+bob)
		_beckon.global_position = aim if not _beckon.visible else _beckon.global_position.lerp(aim,0.2)
	_beckon.visible = target.is_finite()

func tick(delta: float) -> void:
	# The first strike starts the clock too, if nobody found the stars.
	dial.running = awake or _field.released > 0
	dial.progress = 1.0-float(_field.live_count)/_field.total
	dial.tick(delta)
	if not awake:
		return
	if _startup < 1.0:
		_startup = minf(1.0,_startup+delta*0.65)
		gold.set_shader_parameter("sweep",1.25*_startup)
	var dt := delta*(0.8 if _low else 1.0)*smoothstep(0.0,0.45,_startup)
	inner_orbit.rotate_z(dt*0.83)
	outer_orbit.rotate_z(-dt*0.37)
	sun.rotate_z(-dt*0.15)
