extends Node3D
## A harbour game won for the first time clears a stretch of the floor: the
## baggage belt draws in the drift round the clock, the crane lifts all
## that lies in its yard, the tide flushes the island and the pier. All of it goes straight aboard
## and is paid like a sale. Leaving halfway just leaves the rest on the floor.
signal loaded(pieces: int, paid: int)
const Layout = preload("res://game/scale/maps/ocean/layout.gd")
const SECONDS := [5.4,6.0,6.6]
const LINES := ["The baggage belt clears the clock hall","The crane clears the yard","The tide flushes the pier"]
const DONE := ["Baggage belt","Crane","Tide"]
const BELT_REACH := 8.0
## The crane's yard, and the pier with the whole lighthouse island.
const YARD := Rect2(-16.5,-23.4,20.3,8.8)
const HOOK := Vector2(-5.0,-19.2)
const PIER := Rect2(1.6,-38.8,14.6,20.15)
const SKIFF := Vector3(17.6,0.35,-31.0)
const TICK := 0.09
const DYES := ["ff9db2","ffd98a","8fe3d6","b3bbff","fff0dc","ffab80","9cd6ff"]

const FLECKS := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// x: start in seconds, y: seed. The instance stands where the scrap lay.
uniform float now = -1.0;
uniform float ride = 1.1;
uniform float arch = 1.4;
uniform vec3 sinks[3];
varying vec3 dye;
varying vec3 facing;
void vertex() {
	float u = (now-INSTANCE_CUSTOM.x)/ride;
	float s = INSTANCE_CUSTOM.y;
	if (u <= 0.0 || u >= 1.0) {
		VERTEX = vec3(0.0);
	} else {
		float e = u*u*(3.0-2.0*u);
		vec3 from = MODEL_MATRIX[3].xyz;
		vec3 to = sinks[int(s*2.999)];
		vec3 p = mix(from,to,e*e);
		p.y += arch*sin(3.14159*u)*(0.6+0.8*fract(s*7.0));
		float a = s*40.0+now*5.0;
		p.xz += vec2(cos(a),sin(a))*0.55*sin(3.14159*u)*(0.3+fract(s*13.0));
		float b = now*(4.0+3.0*fract(s*3.0))+s*20.0;
		mat3 turn = mat3(vec3(cos(a),0.0,-sin(a)),vec3(0.0,1.0,0.0),vec3(sin(a),0.0,cos(a)))
			*mat3(vec3(1.0,0.0,0.0),vec3(0.0,cos(b),sin(b)),vec3(0.0,-sin(b),cos(b)));
		float size = (0.085+0.06*fract(s*11.0))*smoothstep(0.0,0.1,u)*(1.0-0.55*smoothstep(0.8,1.0,u));
		size *= smoothstep(0.7,4.0,distance(p,CAMERA_POSITION_WORLD));
		VERTEX = p-from+turn*(VERTEX*vec3(size,1.0,size*0.72));
		facing = turn*vec3(0.0,1.0,0.0);
	}
	dye = COLOR.rgb;
}
void fragment() {
	vec3 c = dye*(0.74+0.32*abs(facing.y));
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
"""
const TIDE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// COLOR.r: when the crest arrives here (0 to 1). COLOR.g: 0 at the kerb.
uniform float front = -1.0;
uniform float clock = 0.0;
varying float behind;
varying float kerb;
varying vec3 at;
void vertex() {
	behind = front-COLOR.r;
	kerb = COLOR.g;
	at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	float crest = exp(-pow((behind-0.03)*17.0,2.0));
	float sheet = smoothstep(-0.02,0.03,behind)*(1.0-smoothstep(0.10,0.42,behind));
	VERTEX.y += (0.78*crest+0.20*sheet)*mix(0.45,1.0,kerb)+0.03*sin(at.x*3.1+at.z*2.3-clock*5.0)*sheet;
}
void fragment() {
	float wet = smoothstep(-0.03,0.0,behind)*(1.0-smoothstep(0.12,0.44,behind));
	if (wet < 0.01) discard;
	float ripple = sin(at.x*5.3+2.0*sin(at.z*2.1+clock*2.0))*sin(at.z*4.7-clock*4.4+sin(at.x*1.7));
	float foam = exp(-pow((behind-0.012)*30.0,2.0));
	foam = max(foam,smoothstep(0.52,0.86,ripple)*0.85*(1.0-smoothstep(0.05,0.34,behind)));
	vec3 sea = mix(vec3(0.07,0.55,0.70),vec3(0.30,0.86,0.84),0.5+0.5*ripple);
	vec3 c = mix(sea,vec3(0.94,1.0,0.99),clamp(foam,0.0,1.0));
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
	ALPHA = wet*mix(0.62,0.95,clamp(foam,0.0,1.0));
}
"""

var site := -1
var _host
var _low := false
var _calm := false
var _clock := 0.0
var _wait := 0.0
var _cells := PackedInt32Array()
var _times := PackedFloat32Array()
var _at := 0
var _pieces := 0
var _paid := 0
var _paper: MultiMeshInstance3D
var _paint: ShaderMaterial
var _sea: MeshInstance3D
var _water: ShaderMaterial


func setup(host, low: bool, calm: bool) -> void:
	name = "HarbourGift"
	_host = host
	_low = low
	_calm = calm


func active() -> bool:
	return site >= 0


## Which column goes when, 0 to 1. Columns outside this stretch give -1.
static func turn(index: int, p: Vector2) -> float:
	match index:
		0:
			var d := p.distance_to(Layout.CLOCK)
			return (d-2.6)/(BELT_REACH-2.6) if d < BELT_REACH else -1.0
		1:
			return p.distance_to(HOOK)/11.8 if YARD.has_point(p) else -1.0
		_:
			return clampf(1.0-p.distance_to(Layout.HELM)/17.5,0.0,1.0) if PIER.has_point(p) and (p.x > 3.9 or p.y < -27.0) else -1.0


static func _bounds(index: int) -> Rect2:
	return [Rect2(Layout.CLOCK-Vector2.ONE*BELT_REACH,Vector2.ONE*2.0*BELT_REACH),YARD,PIER][index]


## Whether this game still finds paper in its part of the hall.
func finds_paper(index: int) -> bool:
	var field = _host.field
	if not field.live_count:
		return false
	var now := Time.get_ticks_msec()
	if now < _looked[index]:
		return _found[index]
	_looked[index] = now+500
	_found[index] = false
	var stretch := _bounds(index)
	for row in field.rows:
		var z: float = field.centers[row*field.cols].y
		if z < stretch.position.y or z > stretch.end.y:
			continue
		for c in range(row*field.cols,(row+1)*field.cols):
			if field.remaining[c] and turn(index,field.centers[c]) >= 0.0:
				_found[index] = true
				return true
	return false

var _looked := [0,0,0]
var _found := [false,false,false]

func begin(index: int) -> bool:
	if site >= 0 or not _host.field.live_count:
		return false
	var field = _host.field
	var order: Array[Vector2] = []
	var stretch := _bounds(index)
	for row in field.rows:
		var z: float = field.centers[row*field.cols].y
		if z < stretch.position.y or z > stretch.end.y:
			continue
		for c in range(row*field.cols,(row+1)*field.cols):
			if field.remaining[c]:
				var t := turn(index,field.centers[c])
				if t >= 0.0:
					order.append(Vector2(clampf(t,0.0,1.0),c))
	if order.is_empty():
		return false
	order.sort()
	_cells.resize(order.size())
	_times.resize(order.size())
	for i in order.size():
		_times[i] = order[i].x
		_cells[i] = int(order[i].y)
	site = index
	_clock = 0.0
	_wait = 0.0
	_at = 0
	_pieces = 0
	_paid = 0
	if not _calm:
		_scatter()
		if index == 2:
			_flood()
	return true


func _scatter() -> void:
	var sheet := QuadMesh.new()
	sheet.orientation = PlaneMesh.FACE_Y
	sheet.size = Vector2.ONE
	_paint = ShaderMaterial.new()
	_paint.shader = Shader.new()
	_paint.shader.code = FLECKS
	_paint.set_shader_parameter("arch",[0.9,0.7,1.0][site])
	_paint.set_shader_parameter("ride",[1.0,1.5,1.5][site])
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = sheet
	batch.instance_count = mini(_cells.size(),500 if _low else 2200)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4400+site
	var field = _host.field
	for i in batch.instance_count:
		var k := i*_cells.size()/batch.instance_count
		var c := _cells[k]
		var p: Vector2 = field.centers[c]
		batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,
			Vector3(p.x,field.remaining[c]*field.rise*rng.randf_range(0.5,1.0)+0.03,p.y)))
		batch.set_instance_color(i,Color(DYES[rng.randi()%DYES.size()]))
		batch.set_instance_custom_data(i,Color(_times[k]*SECONDS[site]+rng.randf_range(-0.12,0.16),rng.randf(),0,0))
	_paper = MultiMeshInstance3D.new()
	_paper.multimesh = batch
	_paper.material_override = _paint
	_paper.custom_aabb = AABB(Vector3(-20,-3,-45),Vector3(45,20,60))
	_paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_paper)
	point(Vector3.INF)


## Where the paper goes in. The crane's box moves, so it is asked every frame.
func point(crane: Vector3) -> void:
	if not _paint:
		return
	var to := PackedVector3Array()
	for i in 3:
		if site == 0:
			to.append(Vector3(Layout.CLOCK.x,1.62,Layout.CLOCK.y)+Vector3(0,0,1.45).rotated(Vector3.UP,(i-1)*0.79))
		elif site == 1:
			to.append(crane+Vector3((i-1)*1.1,0,0) if crane.is_finite() else Vector3(HOOK.x,5.0,HOOK.y))
		else:
			to.append(SKIFF+Vector3(0,0,(i-1)*0.7))
	_paint.set_shader_parameter("sinks",to)


# One sheet cut to the pier, so no water hangs over the sea or in a wall.
func _flood() -> void:
	const STEP := 0.4
	var area = _host.field.floor_area
	var nx := ceili(PIER.size.x/STEP)
	var nz := ceili(PIER.size.y/STEP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var tints := PackedColorArray()
	var open := PackedByteArray()
	for z in nz+1:
		for x in nx+1:
			var p := PIER.position+Vector2(x,z)*STEP
			var inside: bool = (p.x > 3.9 or p.y < -27.0) and area.open_floor(p)
			open.append(int(inside))
			points.append(Vector3(p.x,0.03,p.y))
			tints.append(Color(clampf(1.0-p.distance_to(Layout.HELM)/17.5,0.0,1.0),
				clampf(area.clearance(p)/0.7,0.0,1.0) if inside else 0.0,0))
	var faces := PackedInt32Array()
	for z in nz:
		for x in nx:
			var a := z*(nx+1)+x
			if open[a]+open[a+1]+open[a+nx+1]+open[a+nx+2] == 4:
				faces.append_array([a,a+1,a+nx+1,a+1,a+nx+2,a+nx+1])
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_water = ShaderMaterial.new()
	_water.shader = Shader.new()
	_water.shader.code = TIDE
	_sea = MeshInstance3D.new()
	_sea.mesh = mesh
	_sea.material_override = _water
	_sea.extra_cull_margin = 1.0
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sea)


func tick(delta: float) -> void:
	if site < 0:
		return
	_clock += delta
	_wait -= delta
	var length: float = SECONDS[site]
	if _paint:
		_paint.set_shader_parameter("now",_clock)
	if _water:
		_water.set_shader_parameter("front",_clock/length)
		_water.set_shader_parameter("clock",_clock)
	if _at < _cells.size():
		if _wait <= 0.0 or _clock >= length:
			_wait = TICK
			_take(_clock/length)
	elif _clock > length*(1.45 if _water else 1.0)+(1.6 if _paint else 0.0):
		_clear()


func _take(t: float) -> void:
	var from := _at
	while _at < _cells.size() and (_times[_at] <= t or t >= 1.0):
		_at += 1
	if _at == from:
		return
	var columns := _cells.slice(from,_at)
	var taken: int = _host.field.lift(columns)
	_host.view.arrive(columns)
	if _host.updraft:
		_host.updraft.refresh()
	if taken:
		_pieces += taken
		var paid: int = _host.tour.load_aboard(taken)
		_paid += paid
		_host.journey.pace().record_sale(paid)
		_host.journey.commit_main_pickup()
		_host.dirty = true
	if _at == _cells.size():
		loaded.emit(_pieces,_paid)


func _clear() -> void:
	for part in [_paper,_sea]:
		if part:
			part.queue_free()
	_paper = null
	_sea = null
	_paint = null
	_water = null
	site = -1
