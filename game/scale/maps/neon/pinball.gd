extends "res://game/scale/maps/neon/fabrication.gd"
## The large table runs a mechanical attract sequence in the hall. The
## signed controls at its toe are the entrance to the playable Star Pinball.
const CABINET = preload("res://assets/props/rebuild/neon_pinball.glb")
const PARTS = preload("res://assets/props/rebuild/neon_star_table.glb")
const SLOPE := 0.182
const MID := Vector3(19.94,1.60,-0.50)
const RADIUS := 0.324
const POPPERS := [Vector2(-1.30,-1.69),Vector2(1.30,-1.69),Vector2(0,-0.44)]
const HALF_CYCLE := 3.52
const HIT := Vector2(-0.847,2.565)
const BANK := Vector2(-2.23,0.675)
const BAT_X := 1.72
const BAT_Z := 3.03
var _table := Transform3D(Basis(Y,-PI*0.5)*Basis(X,SLOPE),MID)
var _ball: MeshInstance3D
var _bats: Array[MeshInstance3D] = []
var _caps: Array[MeshInstance3D] = []
var _ball_pose := Transform3D.IDENTITY
var _bat_poses: Array[Transform3D] = [Transform3D.IDENTITY,Transform3D.IDENTITY]
var _cap_poses: Array[Transform3D] = [Transform3D.IDENTITY,Transform3D.IDENTITY,Transform3D.IDENTITY]

func assemble(parent: Node3D,simple: bool,still: bool) -> void:
	low = simple
	place(PARTS,"Cabinet")
	frame = _table
	place(PARTS,"Playfield")
	_lanes()
	_marquee(parent)
	_threshold()
	# Park the ball and both paddles in the same opaque batch on Low and
	# reduced motion. Both presets use the exact opening pose of the show.
	if still:
		_sample(0.0)
		for pose in _bat_poses:
			frame = pose
			place(PARTS,"Flipper")
		for pose in _cap_poses:
			frame = pose
			place(PARTS,"Cap")
		frame = _ball_pose
		sphere(Vector3.ZERO,RADIUS,CHROME,36)
	# The east apron faces the entry. A matching west cabinet is visible
	# from the drum wing, whose camera looks away from the live playfield.
	var east := Transform3D(Basis(Y,-0.96),Vector3(17.3,0.78,-10.85))
	var west := Transform3D(Basis(Y,0.86),Vector3(-15.15,0.64,-12.35))
	_showcase(parent,east,2.65,PINK,true)
	_showcase(parent,west,1.94,CYAN,false)
	var exhibit := bake(parent,"StarPinball")
	mount(exhibit,CABINET,east*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*2.65),Vector3.ZERO))
	mount(exhibit,CABINET,west*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*1.94),Vector3.ZERO))
	glow(parent,east.origin+Y*4.6,Color("ff82b6"),7.8,2.8)
	glow(parent,west.origin+Y*3.7,Color("72dfff"),6.4,1.9)
	glow(parent,Vector3(17.25,3.48,-1.28),Color("ffcf9a"),7.8,2.14)
	if not low:
		glow(parent,Vector3(23.28,4.59,0.84),Color("ff73aa"),7.1,2.27)
	if still:
		return
	# Only moving assemblies get separate draws. Everything is in table
	# coordinates until advance() places it on the inclined plane.
	for i in 2:
		place(PARTS,"Flipper")
		_bats.append(bake(parent,"PortFlipper" if i == 0 else "StarboardFlipper"))
	for i in 3:
		place(PARTS,"Cap")
		_caps.append(bake(parent,"Mushroom%d" % i))
	sphere(Vector3.ZERO,RADIUS,CHROME,36)
	_ball = bake(parent,"SilverBall")

func _lanes() -> void:
	# Pinstriped sunburst, five stars and a line of ascending chevrons.
	var at := Vector3(0,0.007,2.77)
	for r: float in [1.337,1.408,1.797]:
		arc(at,X*r,-Z*r,0,TAU,0.028,0.008,GOLD,48)
	for i in 22:
		var angle := i*TAU/22
		var ray := Vector3(cos(angle),0,sin(angle))
		var edge := Y.cross(ray)*0.085
		tri(at+ray*0.368,at+ray*1.293-edge,at+ray*1.293+edge,GOLD if i%2 else BRONZE)
	for i in 3:
		var peak := Vector3(0,0.017,1.28-0.408*i)
		tri(peak,peak-X*0.279+Z*0.254,peak+X*0.279+Z*0.254,CYAN)
	for i in 5:
		var f := (i-2)*0.604
		var mark := Vector3(f,0.016,1.782-0.354*f*f)
		star(mark,0.173,0.013,GILT,Basis(X,-PI*0.5))
	for s: float in [-1.0,1.0]:
		for dx: float in [0.0,0.096]:
			stripe(Vector3(s*(0.923+dx),0.011,1.105),Vector3(s*(2.393+dx),0.011,-2.618),0.026,GOLD)

func _marquee(parent: Node3D) -> void:
	frame = Transform3D(Basis(Y,-PI*0.5),Vector3(24.76,2.414,-0.50))
	# The open crown above the targets leaves the skyline visible through it.
	place(PARTS,"Crown")
	lettering(parent,"PINBALL ARENA",Vector3(0,2.38,0.169),0.278,ICE)

func _showcase(parent: Node3D,pose: Transform3D,scale_factor: float,tint: Color,show_sign: bool) -> void:
	frame = pose*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale_factor),Vector3.ZERO)
	var apron := PackedVector2Array([Vector2(-0.79,-1.23),Vector2(0.79,-1.23),
			Vector2(0.79,1.13),Vector2(0.61,1.31),Vector2(-0.61,1.31),Vector2(-0.79,1.13)])
	plinth(apron,-0.31,-0.05,PLUM)
	plinth(apron,-0.05,0.0,INK)
	for i in apron.size():
		var p := on_floor(apron[i-1],-0.06)
		var q := on_floor(apron[i],-0.06)
		beam(p,q,0.044,GILT,0.034)
		beam(p-Y*0.055,q-Y*0.055,0.029,tint,0.026)
	for s: float in [-1.0,1.0]:
		for z: float in [-1.08,-0.41,0.33,1.02]:
			post(Vector3(s*0.735,0,z),0.27,z>0.5)
		beam(Vector3(s*0.735,0.249,-1.08),Vector3(s*0.735,0.249,1.02),0.029,GOLD)
	if show_sign:
		# A label uses world metres for type size and an unscaled transform.
		frame = pose
		lettering(parent,"STAR PINBALL",Vector3(0,0.13,1.321*scale_factor),0.23,ICE)
	frame = Transform3D.IDENTITY

func _threshold() -> void:
	frame = Transform3D(Basis(Y,-PI*0.5),Vector3(12.63,0,-0.50))
	var spring := Y*2.608
	arc(spring,X*3.61,Y*2.794,0,PI,0.295,0.503,PETROL,38)
	arc(spring+Z*0.243,X*3.614,Y*2.794,0,PI,0.119,0.071,GOLD,38)
	arc(spring-Z*0.243,X*3.614,Y*2.794,0,PI,0.107,0.072,GILT,38)
	arc(spring,X*3.429,Y*2.602,0,PI,0.051,0.458,PINK,38)
	for i in 17:
		var a := PI*(i+0.5)/17
		bulb(spring+Vector3(cos(a)*3.607,sin(a)*2.789,0.295),0.088)
	for s: float in [-1.0,1.0]:
		var at := X*3.61*s
		drum(at+Y*1.318,0.183,2.682,PETROL,14)
		drum(at+Y*0.182,0.226,0.352,GOLD,14)
		drum(at+Y*2.532,0.238,0.207,GILT,14)
		block(at+Vector3(0,1.39,0.181),Vector3(0.066,1.711,0.03),PEACH)
		var p := Vector3(0,5.55,0.303*s)
		star(p,0.832,0.25,GOLD)
		star(p+Z*0.169*s,0.71,0.122,BULB)
		star(p+Z*0.257*s,0.485,0.107,VELVET)
	frame = Transform3D.IDENTITY

# A half-cycle starts with a stroke to the outer popper, banks off the side
# target, then fires the ball at the centre mushroom for a cross-table pass.
# The endpoints are contact points. The down-table component accelerates
# between them under gravity, with a new velocity at each impact. Evaluating
# from absolute time also supports a paused hall, seeking and reduced motion.
func _roll(a: Vector2,b: Vector2,t: float,duration: float) -> Vector2:
	return a.lerp(b,t/duration)+Vector2.DOWN*(4.905*sin(SLOPE)*t*(t-duration))

func _stroke(t: float) -> float:
	return smoothstep(-0.125,0.125,t)*(1.0-smoothstep(0.172,0.445,t))

func advance(seconds: float) -> void:
	_sample(seconds)
	_ball.transform = _ball_pose
	for i in 2:
		_bats[i].transform = _bat_poses[i]
	for i in 3:
		_caps[i].transform = _cap_poses[i]

func _sample(seconds: float) -> void:
	var clock := fposmod(seconds+3.346,HALF_CYCLE*2.0)
	var left := clock < HALF_CYCLE
	var time := fposmod(clock,HALF_CYCLE)
	var hit_outer: Vector2 = POPPERS[0]+Vector2(-0.12,0.795)
	var hit_middle: Vector2 = POPPERS[2]+Vector2(0,0.804)
	var point: Vector2
	if time<0.88:
		point = _roll(HIT,hit_outer,time,0.88)
	elif time<1.39:
		point = _roll(hit_outer,BANK,time-0.88,0.51)
	elif time<2.0:
		point = _roll(BANK,HIT,time-1.39,0.61)
	elif time<2.72:
		point = _roll(HIT,hit_middle,time-2.0,0.72)
	else:
		point = _roll(hit_middle,Vector2(-HIT.x,HIT.y),time-2.72,HALF_CYCLE-2.72)
	if not left:
		point.x *= -1.0
	_ball_pose = _table*Transform3D(Basis.IDENTITY,on_floor(point,RADIUS+0.011))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var active := left == (i == 0)
		var kick := _stroke(time)+_stroke(time-2.0) if active else _stroke(time-HALF_CYCLE)
		var angle := lerpf(0.32,-0.30,kick)
		var axis := Basis(Y,-angle if i == 0 else angle-PI)
		_bat_poses[i] = _table*Transform3D(axis,Vector3(side*BAT_X,0,BAT_Z))
	for i in 3:
		var hit := 2.72 if i == 2 else 0.88
		var amount := 0.0
		if i == 2 or left == (i == 0):
			amount = smoothstep(hit,hit+0.065,time)*(1.0-smoothstep(hit+0.065,hit+0.213,time))
		_cap_poses[i] = _table*Transform3D(Basis.IDENTITY,on_floor(POPPERS[i],0.381-0.117*amount))
