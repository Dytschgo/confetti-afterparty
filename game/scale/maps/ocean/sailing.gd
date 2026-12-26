extends Node3D
## The liner outside the east windows is the hall's clock. What you clear
## rides over to her as pressed bales, she settles deeper with every one, her
## horn answers each quarter, and a clean floor sends her out to sea.
## Everything shown follows the floor, so there is nothing to save.
const Fittings = preload("res://game/scale/maps/ocean/fittings.gd")
const Roadstead = preload("res://game/scale/maps/ocean/roadstead.gd")
const Gift = preload("res://game/scale/maps/ocean/harbour_gift.gd")
const OneTask = preload("res://game/campaign/one_task.gd")
const Foley = preload("res://game/scale/maps/ocean/sailing_foley.gd")
const ROPEWAY := preload("res://assets/props/rebuild/ocean_ropeway.glb")
const BALES := 36
const HANGING := 10
const RIDE := 6.2
const LOWER := 1.5
const PYLON := Vector3(12.45,9.84,-9.75)
const CABLE := Vector3(12.95,13.36,-9.75)
## In the ship's own metres. Her bow points along -X.
const HEEL := Vector3(13.55,7.63,0)
const HEAD := Vector3(15.55,13.23,0)
const FUNNELS := [Vector3(-3.2,16.2,0),Vector3(3.95,16.2,0)]
const DECK := 7.63
const HIGH := 0.60
const DEEP := -0.30
const SAG := 1.7
const REPORT := 4.5
const QUARTERS := ["The liner is a quarter full","The liner is half full","The liner is nearly full"]

# Seconds after the last scrap.
const CALL := 1.6
const CAST_OFF := 5.4
## The stairs turn about their top step. RISE and REACH: from there to the foot.
const HINGE := Vector3(-6.07,3.18,4.78)
const RISE := -2.67
const REACH := 8.45
const STOWED := 0.34
## She drifts off the pontoon before she moves ahead.
const DRIFT := 1.6
const HAUL := Vector2(2.6,5.2)
const CRUISE := 5.0
## She waits for the player to look her way, but not longer than PATIENCE.
const HOLD := CAST_OFF-0.5
const PATIENCE := 6.0
const VIEW := 0.82
const HORNS := [CALL,CAST_OFF-0.4,CAST_OFF+9.0,CAST_OFF+20.0]
const SALUTE := 12
const FADE := Vector2(86.0,112.0)

const SMOKE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float clock = 0.0;
uniform float strength = 0.3;
uniform vec3 wind = vec3(1.0,0.0,0.4);
uniform float fade = 1.0;
varying float age;
varying float seed;
void vertex() {
	seed = INSTANCE_CUSTOM.y;
	age = fract(clock*0.16+INSTANCE_CUSTOM.x);
	float size = mix(0.9,4.6,sqrt(age))*mix(0.55,1.0,strength);
	vec3 at = MODEL_MATRIX[3].xyz+vec3(0.0,mix(3.2,8.5,strength)*age,0.0)+wind*(age*age*5.0)
		+vec3(sin(seed*40.0+age*3.0),0.0,cos(seed*31.0+age*2.6))*0.5*age;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(at+(right*VERTEX.x+up*VERTEX.y)*size,1.0);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float a = atan(p.y,p.x);
	float edge = 0.80+0.10*sin(a*3.0+seed*20.0)+0.07*sin(a*5.0-seed*31.0);
	float body = 1.0-smoothstep(edge-0.42,edge,length(p));
	vec3 c = mix(vec3(0.73,0.76,0.82),vec3(1.0,0.985,0.95),clamp(0.55-p.y*0.5-p.x*0.25,0.0,1.0));
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
	ALPHA = body*smoothstep(0.0,0.10,age)*(1.0-smoothstep(0.35,1.0,age))*(0.25+0.6*strength)*fade;
}
"""
const PAPER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// x: start in seconds, y: seed. The instance stands at the burst.
uniform float now = -1.0;
varying vec3 dye;
varying vec3 facing;
void vertex() {
	float t = now-INSTANCE_CUSTOM.x;
	float s = INSTANCE_CUSTOM.y;
	if (t <= 0.0 || t >= 5.2) {
		VERTEX = vec3(0.0);
	} else {
		float a = s*571.0;
		float y = fract(s*77.7)*2.0-0.75;
		vec3 way = normalize(vec3(cos(a)*sqrt(max(0.05,1.0-y*y)),y+0.35,sin(a)*sqrt(max(0.05,1.0-y*y))));
		float reach = (4.0+5.4*fract(s*19.3))*(1.0-exp(-2.6*t));
		float b = t*(3.0+4.0*fract(s*5.0))+s*30.0;
		mat3 turn = mat3(vec3(cos(b),0.0,-sin(b)),vec3(0.0,1.0,0.0),vec3(sin(b),0.0,cos(b)))
			*mat3(vec3(1.0,0.0,0.0),vec3(0.0,cos(b*1.3),sin(b*1.3)),vec3(0.0,-sin(b*1.3),cos(b*1.3)));
		float size = (0.42+0.30*fract(s*11.0))*smoothstep(0.0,0.10,t)*(1.0-smoothstep(4.2,5.2,t));
		VERTEX = way*reach+vec3(0.5*sin(t*1.7+s*30.0),-0.75*t-0.24*t*t,0.0)+turn*(VERTEX*vec3(size,1.0,size*0.66));
		facing = turn*vec3(0.0,1.0,0.0);
	}
	dye = COLOR.rgb;
}
void fragment() {
	vec3 c = dye*(0.76+0.32*abs(facing.y));
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
"""
const DYES := ["ff5f7f","ffc247","35d0bb","7f8dff","fff3dd","ff8a4a","56b6ff"]

var load_shown := 0.0
var away := false
var gift := Gift.new()
var _host
var _low := false
var _calm := false
var _map
var _ship: MeshInstance3D
var _foley := Foley.new()
var _parts: Array[GeometryInstance3D] = []
var _stack: MultiMesh
var _hung: MultiMesh
var _cable: MeshInstance3D
var _stairs: MeshInstance3D
var _flags: MeshInstance3D
var _smoke: ShaderMaterial
var _paper: MultiMeshInstance3D
var _paper_paint: ShaderMaterial
var _wake: MultiMesh
var _wake_part: MultiMeshInstance3D
var _route := Curve3D.new()
var _landed := 0
var _sent := 0
var _rides := PackedFloat32Array()
var _pause := 0.0
var _clock := 0.0
var _puff := 0.0
var _quarter := 0
var _report := REPORT
var _told := 0
var _done := 0
var _dress := 0.0
var _after := -1.0
var _run := 0.0
var _speed := 0.0
var _horn := 0
var _seen := false
var _waited := 0.0
## Off for the checks: nobody is there to look.
var attended := true


func setup(host, low: bool, calm: bool) -> void:
	name = "Sailing"
	_host = host
	attended = not host.automated
	_low = low
	_calm = calm
	_ship = host.room.find_child("OceanLiner",true,false) as MeshInstance3D
	_map = _ship.get_parent()
	_parts.append(_ship)
	_stairs = _ship.get_node("Gangway")
	_parts.append(_stairs)
	_rig()
	add_child(_foley)
	_foley.setup(host)
	add_child(gift)
	gift.setup(host,low,calm)
	gift.loaded.connect(_gift_aboard)
	_route.bake_interval = 0.5
	var ahead := -Roadstead.BERTH.basis.x
	# Straight on until her stern is past the pontoon, or it would swing in.
	_route.add_point(Vector3.ZERO,Vector3.ZERO,ahead*5.0)
	_route.add_point(ahead*14.0,-ahead*5.0,ahead*7.0)
	_route.add_point(Vector3(23.6,0,-45)-Vector3(36.5,0,-16.35),Vector3(1.2,0,11),Vector3(-1.2,0,-11))
	_route.add_point(Vector3(20.4,0,-84)-Vector3(36.5,0,-16.35),Vector3(0.2,0,14),Vector3(0,0,-14))
	_route.add_point(Vector3(20.4,0,-122)-Vector3(36.5,0,-16.35),Vector3(0,0,12))
	_done = host.arcade._mask if host.arcade else 0
	load_shown = fraction()
	_quarter = mini(3,int(load_shown*4.0))
	_told = int(load_shown*4.0)
	_landed = floori(load_shown*BALES)
	_sent = _landed
	_dress = 1.0 if load_shown >= 0.5 else 0.0
	away = host.field.live_count == 0
	_settle()
	tick(0.0)


func fraction() -> float:
	return 1.0-float(_host.field.live_count)/maxi(1,_host.field.total)


## One line for the hall, once its games are won.
func goal() -> String:
	if _leaving():
		return "Look out to sea: your liner sails"
	# The belt, the crane and the tide work somewhere behind the player.
	if gift.active():
		return "Look: "+Gift.LINES[gift.site].left(1).to_lower()+Gift.LINES[gift.site].substr(1)
	return "" if away or _after >= 0.0 else "Clean up: the liner sails when full"


## On arrival and at each quarter aboard she tells what the cleaning is for,
## before the games have the goal line again.
func reporting() -> bool:
	return _report > 0.0


## Her departure has the word until she is out of sight. Then the exit has it.
func rank() -> int:
	# A gift on its way delays her by a moment. She has the word from the last piece.
	return OneTask.Rank.EVENT if not away and (_host.field.live_count == 0 or gift.active()) else OneTask.Rank.JOB


func _leaving() -> bool:
	return not away and _host.field.live_count == 0


func waypoint() -> Vector2:
	if rank() != OneTask.Rank.EVENT:
		return Vector2.INF
	var at := _ship.global_position if _leaving() else gift_place(gift.site)
	return Vector2.INF if _sees(at) else Vector2(at.x,at.z)


func _rig() -> void:
	var kit := Fittings.new(_low)
	kit.cast(ROPEWAY,"Pylon",Transform3D(Basis.IDENTITY,PYLON))
	kit.commit(self,"RopewayPylon")
	kit.cast(ROPEWAY,"Boom",Transform3D(Basis.IDENTITY,HEEL))
	_parts.append(kit.commit(_ship,"CargoBoom"))
	kit.cast(ROPEWAY,"Block",Transform3D.IDENTITY)
	_stack = _batch(_ship,"Bales",kit.commit(self,"Block"),BALES)
	kit.cast(ROPEWAY,"Bale",Transform3D.IDENTITY)
	_hung = _batch(self,"RidingBales",kit.commit(self,"Bale"),HANGING)
	for i in BALES:
		_stack.set_instance_transform(i,_slot(i))
	# A unit cable from the wheel to the boom head. Its transform stretches it.
	for i in 24:
		var a := i/24.0
		var b := (i+1)/24.0
		kit.rod(Vector3(a,-4.0*a*(1.0-a)*SAG,0),Vector3(b,-4.0*b*(1.0-b)*SAG,0),0.032,Fittings.INK,-1.0,5,false)
	_cable = kit.commit(self,"Ropeway")
	# Signal flags from mast to mast over both funnels.
	var tops := [Vector3(-13.0,14.7,0),FUNNELS[0]+Vector3.UP*0.5,FUNNELS[1]+Vector3.UP*0.5,Vector3(13.0,14.6,0)]
	for i in 3:
		kit.bunting(tops[i],tops[i+1],0.55,9 if i != 1 else 6,1.05)
	_flags = kit.commit(_ship,"DressFlags")
	_parts.append(_flags)
	_smoke = _shade(SMOKE)
	for funnel: Vector3 in FUNNELS:
		var puffs := _cloud(_ship,"FunnelSmoke",9 if _low else 16,_smoke)
		puffs.position = funnel
		puffs.custom_aabb = AABB(Vector3(-14,-2,-14),Vector3(28,20,28))
		for i in puffs.multimesh.instance_count:
			puffs.multimesh.set_instance_transform(i,Transform3D.IDENTITY)
			puffs.multimesh.set_instance_custom_data(i,Color(float(i)/puffs.multimesh.instance_count,fposmod(i*0.618,1.0),0,0))


func _shade(code: String) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = code
	return paint


func _batch(host: Node3D, title: String, pattern: MeshInstance3D, count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = pattern.mesh
	batch.instance_count = count
	batch.visible_instance_count = 0
	var part := MultiMeshInstance3D.new()
	part.name = title
	part.multimesh = batch
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
	if host == _ship:
		_parts.append(part)
	pattern.free()
	return batch


func _cloud(host: Node3D, title: String, count: int, paint: Material) -> MultiMeshInstance3D:
	var part := MultiMeshInstance3D.new()
	part.name = title
	part.multimesh = MultiMesh.new()
	part.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	part.multimesh.use_colors = true
	part.multimesh.use_custom_data = true
	part.multimesh.mesh = QuadMesh.new()
	part.multimesh.instance_count = count
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
	return part


# Two rows across her after deck, three bales high, inside the rail.
static func _slot(i: int) -> Transform3D:
	var layer := i/12
	var k := i%12
	var place := Vector3(14.76,DECK,(k-3)*1.055) if k < 7 else Vector3(16.06,DECK,(k-9)*1.055)
	place.y += layer*0.935
	return Transform3D(Basis(Vector3.UP,0.035*sin(i*5.0)),place)


func _along(t: float) -> Vector3:
	var head := _ship.transform*HEAD
	return CABLE.lerp(head,t)-Vector3.UP*4.0*t*(1.0-t)*SAG


## Everything as it stands without a ride under way.
func _settle() -> void:
	_rides.clear()
	_stack.visible_instance_count = _landed
	_hung.visible_instance_count = 0
	_ship.visible = not away
	_cable.visible = not away


func tick(delta: float) -> void:
	_games()
	gift.tick(delta)
	if _map._yard:
		var yard = _map._yard
		yard.grab = move_toward(yard.grab,1.0 if gift.site == 1 else 0.0,delta*0.9)
		if gift.site == 1:
			gift.point(yard.box_mouth())
	if away:
		return
	_clock += delta
	if _host.playing:
		_report = maxf(0.0,_report-delta)
	if int(fraction()*4.0) > _told:
		_told = int(fraction()*4.0)
		_report = REPORT
	_puff = maxf(0.0,_puff-delta*0.35)
	load_shown = move_toward(load_shown,fraction(),delta*0.05+absf(fraction()-load_shown)*delta*0.6)
	if _after < 0.0:
		_deliver(delta)
		_salutes(delta)
		if _host.field.live_count == 0 and not gift.active():
			_after = 0.0
	else:
		_depart(delta)
		if away:
			return
	_pose()
	_string()
	_smoke.set_shader_parameter("clock",_clock)
	_smoke.set_shader_parameter("strength",clampf(0.12+0.40*load_shown+_puff+(0.35 if _after >= CAST_OFF else 0.0),0.0,1.0))


# The half and three-quarter horns call the crane and tide. Winning a
# game sends that load early. Only the baggage game runs the belt.
static func calls(quarter: int) -> int:
	return 0b110 if quarter >= 3 else 0b010 if quarter >= 2 else 0


## True once this load is aboard, or its horn has called it. The game at that
## site has nothing left to clear.
func called(site: int) -> bool:
	return bool((_done | calls(_quarter)) & (1<<site))


# A game counts from the moment the player is back on the floor.
func _games() -> void:
	if not _host.arcade or _host.arcade.active() or gift.active():
		return
	var mask: int = _host.arcade._mask
	# Let the horn's report and any station sale finish before loading.
	if _host.playing and not reporting() and not _host._unloading():
		mask |= calls(_quarter)
	for site in 3:
		if mask & ~_done & (1<<site):
			_done |= 1<<site
			if gift.begin(site):
				_host._message(Gift.LINES[site])
				_foley.cue(["hoist","hoist","wave"][site],gift_place(site),[0.35,0.39,0.85][site],[1.25,0.8,0.8][site])
				if site != 1:
					_foley.cue("paper",gift_place(site),0.9)
			return


static func gift_place(site: int) -> Vector3:
	return [Vector3(-5.35,1.6,-1.45),Vector3(-5.0,5.0,-19.2),Vector3(10.0,0.5,-24.0)][site]


func _gift_aboard(pieces: int, paid: int) -> void:
	_host._message("%s: %s pieces aboard  +$%s" % [Gift.DONE[gift.site],_host.num(pieces),_host.num(paid)])
	_foley.cue("land",gift_place(gift.site),0.38,0.8)
	if _host.link:
		_host.link.refresh()
	if _host.updraft:
		_host.updraft.refresh()
	if _host.field.live_count == 0:
		if not _host.field.last_hit.is_finite():
			_host.field.last_hit = gift_place(gift.site)
		_host._after_skill_pickup()
	else:
		_host._save_during_play()


func _deliver(delta: float) -> void:
	var due := floori(fraction()*BALES+0.0001)
	_pause -= delta
	if _sent < due and _pause <= 0.0 and _rides.size() < HANGING:
		_sent += 1
		_rides.append(0.0)
		_pause = 0.55 if due-_sent > 2 else 1.0
	_ride(delta)


func _ride(delta: float) -> void:
	var k := 0
	while k < _rides.size():
		_rides[k] += delta
		if _rides[k] >= RIDE+LOWER:
			_rides.remove_at(k)
			_landed += 1
			_stack.visible_instance_count = _landed
			_foley.cue("land",_ship.transform*HEAD,0.36,0.72+0.03*(_landed%3))
		else:
			k += 1
	_hung.visible_instance_count = _rides.size()
	for i in _rides.size():
		var age := _rides[i]
		var t := clampf(age/RIDE,0.0,1.0)
		t = t*t*(3.0-2.0*t)*0.35+t*0.65
		var at := _along(t)
		var turn := Basis.IDENTITY
		if age <= RIDE:
			var way := CABLE.direction_to(_ship.transform*HEAD)
			turn = Basis(Vector3.UP,atan2(-way.z,way.x))
			if not _calm:
				turn *= Basis(Vector3.RIGHT,0.07*sin(age*2.6+i))
		else:
			var u := smoothstep(0.0,1.0,(age-RIDE)/LOWER)
			var spot := _ship.transform*_slot(mini(_landed+i,BALES-1))
			at = at.lerp(spot.origin+Vector3.UP*1.62,u)
			turn = _ship.transform.basis
		_hung.set_instance_transform(i,Transform3D(turn,at))


func _salutes(delta: float) -> void:
	_dress = move_toward(_dress,1.0 if load_shown >= 0.5 else 0.0,delta*0.5)
	if _quarter < 3 and load_shown*4.0 >= _quarter+1:
		# A whole stretch can come aboard at once: name what she holds now.
		_quarter = clampi(int(fraction()*4.0),_quarter+1,3)
		_blow(0.62)
		if _host.notice_time <= 0.0:
			_host._message(QUARTERS[_quarter-1])


func _blow(gain: float, departure := false) -> void:
	_puff = 1.0
	_foley.cue("departure" if departure else "horn",_ship.transform*FUNNELS[0],gain)


## The packet boat has reached her with a full donation.
func greet() -> void:
	if not away and _after < 0.0:
		_blow(0.7)


func _pose() -> void:
	var pose := Roadstead.BERTH
	if _run > 0.0:
		var tangent := _route.sample_baked(_run+0.6)-_route.sample_baked(maxf(0.0,_run-0.6))
		var bow := tangent.normalized()
		pose = Transform3D(Basis(-bow,Vector3.UP,(-bow).cross(Vector3.UP)),Roadstead.BERTH.origin+_route.sample_baked(_run))
	pose.origin -= Roadstead.BERTH.basis.z*DRIFT*smoothstep(HAUL.y-1.2,CAST_OFF+1.4,_after)
	pose.origin.y += lerpf(HIGH,DEEP,load_shown)
	if not _calm:
		pose.origin.y += 0.045*sin(_clock*0.9)
		pose.basis *= Basis(Vector3.RIGHT,0.006*sin(_clock*0.62))
	_ship.transform = pose
	# The foot rolls on the pontoon while she rises and sinks beside it.
	var lie := asin(RISE/REACH)
	var foot := asin((RISE-pose.origin.y+Roadstead.BERTH.origin.y)/REACH)-lie
	var turn := Basis(Vector3.BACK,lerpf(foot,STOWED,smoothstep(HAUL.x,HAUL.y,_after)))
	_stairs.transform = Transform3D(turn,HINGE-turn*HINGE)
	_flags.visible = _dress > 0.01
	_flags.scale = Vector3(1,maxf(0.01,_dress),1)
	_flags.position.y = 14.6*(1.0-maxf(0.01,_dress))


func _string() -> void:
	if not _cable.visible:
		return
	var span := _ship.transform*HEAD-CABLE
	var side := span.cross(Vector3.UP).normalized()
	_cable.transform = Transform3D(Basis(span,Vector3.UP,side),CABLE)


func _depart(delta: float) -> void:
	var before := _after
	_after += delta
	if not _seen and _after >= HOLD:
		_waited += delta
		_seen = not attended or _waited >= PATIENCE or _in_view()
		if not _seen:
			_after = HOLD
			# One more call halfway through the wait.
			if _waited >= PATIENCE*0.5 and _waited-delta < PATIENCE*0.5:
				_blow(0.7)
	if before == 0.0:
		_prepare_salute()
	# The last bales swing over at double speed.
	while _sent < BALES and _rides.size() < HANGING and (_rides.is_empty() or _rides[-1] > 0.5):
		_sent += 1
		_rides.append(0.0)
	_ride(delta*2.2)
	if _after >= CAST_OFF and _cable.visible:
		_landed = BALES
		_sent = BALES
		_settle()
		_cable.hide()
		_foley.cue("steam",_ship.transform*FUNNELS[1],0.25,0.8)
	while _horn < HORNS.size() and _after >= HORNS[_horn]:
		_blow([0.8,0.95,0.8,0.7][_horn],_horn == 1)
		_horn += 1
	if _after > CAST_OFF:
		_speed = move_toward(_speed,CRUISE,delta*0.62)
		_run += _speed*delta
		_foam()
	_paper_paint.set_shader_parameter("now",_after)
	var gone := smoothstep(FADE.x,FADE.y,_run)
	if gone > 0.0:
		for part in _parts:
			part.transparency = gone
		_smoke.set_shader_parameter("fade",1.0-gone)
	if _run >= FADE.y:
		away = true
		_ship.hide()
		for part in [_paper,_wake_part]:
			if part:
				part.queue_free()
		_paper = null
		_wake_part = null


func _in_view() -> bool:
	return _sees(_ship.global_position)


func _sees(place: Vector3) -> bool:
	var eye: Node3D = _host.eye
	var ahead := -eye.global_basis.z
	var way := place-eye.global_position
	return Vector2(ahead.x,ahead.z).normalized().dot(Vector2(way.x,way.z).normalized()) > VIEW


# Twelve paper salutes along her course, one every second and a half.
func _prepare_salute() -> void:
	_paper_paint = _shade(PAPER)
	var each := 60 if _low or _calm else 170
	_paper = _cloud(self,"PaperSalute",SALUTE*each,_paper_paint)
	(_paper.multimesh.mesh as QuadMesh).orientation = PlaneMesh.FACE_Y
	_paper.custom_aabb = AABB(Vector3(0,-3,-100),Vector3(60,50,110))
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for burst in SALUTE:
		var start := CAST_OFF-0.2+burst*1.55
		var s := maxf(0.0,start-CAST_OFF)
		var run := 0.31*s*s if s < CRUISE/0.62 else CRUISE*s-CRUISE*CRUISE/1.24
		var at := Roadstead.BERTH.origin+_route.sample_baked(run)
		at += Vector3(rng.randf_range(-9,3),rng.randf_range(19,25),rng.randf_range(-4,8))
		for i in each:
			var k := burst*each+i
			_paper.multimesh.set_instance_transform(k,Transform3D(Basis.IDENTITY,at))
			_paper.multimesh.set_instance_color(k,Color(DYES[(burst+rng.randi()%3)%DYES.size()]))
			_paper.multimesh.set_instance_custom_data(k,Color(start,rng.randf(),0,0))


func _foam() -> void:
	if not _wake_part:
		var white := StandardMaterial3D.new()
		white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		white.albedo_color = Color("f2fffd")
		_wake_part = _cloud(self,"LinerWake",45 if _low else 96,white)
		(_wake_part.multimesh.mesh as QuadMesh).orientation = PlaneMesh.FACE_Y
		_wake_part.custom_aabb = AABB(Vector3(0,-3,-130),Vector3(70,6,140))
		_wake = _wake_part.multimesh
	var steps := _wake.instance_count/3
	for i in steps:
		var trail := (i+fposmod(_clock*1.6,1.0))/steps
		var back := _run+15.0-46.0*trail
		var full := smoothstep(0.0,0.05,trail)*(1.0-trail)*smoothstep(0.4,3.0,_speed)*(1.0-smoothstep(FADE.x,FADE.y,_run))
		var here := _route.sample_baked(maxf(0.0,back))
		var way := (_route.sample_baked(maxf(0.0,back)+0.8)-here).normalized()
		if back < 0.0:
			here -= Roadstead.BERTH.basis.x*back
		var side := way.cross(Vector3.UP)
		for lane in 3:
			var arm := lane-1
			var p := Roadstead.BERTH.origin+here+side*arm*(1.6+9.0*trail)
			p.y = Fittings.WATER+0.10
			# The middle row only shows astern of the hull.
			var size := 0.0 if arm == 0 and trail < 0.62 else full
			var angle := atan2(way.x,way.z)-arm*0.30
			var shape := Basis(Vector3.UP,angle).scaled_local(Vector3(0.55+0.25*sin(i*2.3+lane),1,2.3)*maxf(0.001,size))
			_wake.set_instance_transform(i*3+lane,Transform3D(shape,p))
