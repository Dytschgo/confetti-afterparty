extends "res://game/scale/maps/neon/fabrication.gd"
## The racing line and the track mesh share a closed, distance-sampled
## spline. No physics body, game input or idle clock lives in the scenery.
const GANTRY = preload("res://assets/props/rebuild/neon_track_gantry.glb")
const KART = preload("res://assets/props/rebuild/neon_kart.glb")
const CHARGER = preload("res://assets/props/rebuild/neon_charger.glb")
const View = preload("res://game/scale/activities/neon/circuit_view.gd")
const GARAGE := Vector3(-15.55,0.64,-7.40)
const CENTRE := Vector3(-15.82,0,-0.5)
const TOWER := Vector3(-19.22,0.16,-0.5)
const PIT_BAY := Vector3(-17.855,0.662,-0.62)
const HALF_WIDTH := 1.18
var _line: Array[Transform3D] = []
var _distance := PackedFloat32Array()
var _runner: MeshInstance3D

func assemble(parent: Node3D,simple: bool,pit: PackedVector2Array,still: bool) -> void:
	low = simple
	_road()
	_supports()
	_tower()
	_pit_stop(pit)
	var garage_pose := Transform3D(Basis(Y,0.67),GARAGE)
	_garage(parent,garage_pose)
	if still:
		frame = _kart_pose(0.0)
		_pace_kart()
	var exhibit := bake(parent,"RooftopCircuit")
	mount(exhibit,GANTRY,Transform3D(Basis(Y,PI*0.5),Vector3(-12.81,0,-0.50)),"StartingGate")
	var upper_gate := _line[0]*Transform3D(Basis.from_scale(Vector3(0.35,0.40,0.42)),Vector3.ZERO)
	mount(exhibit,GANTRY,upper_gate,"StartingGate")
	_parapet_stanchions(exhibit)
	_grand_circuit(exhibit)
	mount(exhibit,KART,garage_pose*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*1.45),Z*0.25))
	mount(exhibit,CHARGER,garage_pose*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*1.36),Vector3(0.23,0,-0.78)))
	if not still:
		_pace_kart()
		_runner = bake(parent,"PaceKart")
	glow(parent,Vector3(-15.9,3.14,-0.28),Color("ffd18a"),7.6,2.45)
	glow(parent,GARAGE+Vector3(0,2.86,0.64),Color("64e2ff"),5.1,2.35)
	if not low:
		glow(parent,Vector3(-20.9,4.27,0.52),Color("68dcff"),6.7,1.94)

## The road of the kart race, round and over the arena where the race runs.
## It belongs to the exhibit, which the race hides behind its own copy.
func _grand_circuit(exhibit: MeshInstance3D) -> void:
	var mesh := exhibit.mesh as ArrayMesh
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
			View.rails(View.Track.shared(),View.Track.SCALE,6 if low else 3,true))
	mesh.surface_set_material(mesh.get_surface_count()-1,View.shader(View.RAILS))

func _course(a: float) -> Vector3:
	# Even the inside of the bank clears a 3.10 m crest plus the eye
	# height. The nearest bend crosses the shoulder of the paper field.
	return CENTRE+Vector3(7.34*cos(a)+0.87*cos(2*a),
			7.23-1.15*cos(a)+0.56*sin(a)+0.285*sin(2*a),
			sin(a)*(5.24+1.04*cos(a))-0.71*cos(2*a))

func _road() -> void:
	var count := 80 if low else 128
	var metres := 0.0
	for i in range(count+1):
		var a := TAU*i/count
		var p := _course(a)
		var forward := _course(a-0.001).direction_to(_course(a+0.001))
		var right := Y.cross(forward).normalized()
		var axes := Basis(right,forward.cross(right),forward)*Basis(Z,0.069+0.047*cos(a*3))
		var node := Transform3D(axes,p)
		if i>0:
			var previous := _line[i-1]
			metres += p.distance_to(previous.origin)
			_segment(previous,node,i)
		_line.append(node)
		_distance.append(metres)

func _parapet_stanchions(exhibit: MeshInstance3D) -> void:
	var poses: Array[Transform3D] = []
	var stride := 5 if low else 6
	for i in range(0,_line.size()-1,stride):
		for s: float in [-1.0,1.0]:
			poses.append(_line[i]*Transform3D(Basis.IDENTITY,X*(s*HALF_WIDTH)))
	mount_batch(exhibit,GANTRY,poses,"Stanchion")


func _segment(a: Transform3D,b: Transform3D,i: int) -> void:
	var p := a.origin
	var q := b.origin
	var u := a.basis.x
	var v := b.basis.x
	var m := a.basis.y
	var n := b.basis.y
	var w := HALF_WIDTH
	face(p-u*w,q-v*w,q+v*w,p+u*w,NAVY)
	face(p+u*w-m*0.44,q+v*w-n*0.44,q-v*w-n*0.44,p-u*w-m*0.44,SLATE)
	if i%6 < 3:
		face(p-u*0.029+m*0.007,q-v*0.029+n*0.007,q+v*0.029+n*0.007,p+u*0.029+m*0.007,CREAM)
	if i%4 == 0:
		beam(p-u*0.82-m*0.456,p+u*0.82-m*0.456,0.063,PEACH,0.052)
	for s: float in [-1.0,1.0]:
		var edge := p+u*w*s
		var tip := q+v*w*s
		var paint := CREAM if i%4 < 2 else RED
		var kerb := edge+m*0.013
		var next := tip+n*0.013
		if s>0:
			face(edge-m*0.44,edge,tip,tip-n*0.44,SLATE)
			face(kerb-u*0.203,next-v*0.203,next,kerb,paint)
		else:
			face(tip-n*0.44,tip,edge,edge-m*0.44,SLATE)
			face(kerb,next,next+v*0.203,kerb+u*0.203,paint)
		beam(edge-m*0.354,tip-n*0.354,0.067,CYAN,0.069)
		beam(edge+m*0.06,tip+n*0.06,0.093,paint,0.147)
		beam(edge+m*0.522,tip+n*0.522,0.051,GILT)
		if not low:
			beam(edge+m*0.294,tip+n*0.294,0.04,GOLD)

func advance(seconds: float) -> void:
	_runner.transform = _kart_pose(seconds)

func _kart_pose(seconds: float) -> Transform3D:
	# Sample by travelled distance, so the kart retains its speed through
	# the short end bends and always rejoins the start without a jump.
	var length := _distance[-1]
	var station := fposmod(seconds*4.05+length*0.772,length)
	var next := clampi(_distance.bsearch(station),1,_line.size()-1)
	var t := inverse_lerp(_distance[next-1],_distance[next],station)
	var pose := _line[next-1].interpolate_with(_line[next],t)
	pose.origin += pose.basis.y*0.026
	pose.basis = pose.basis.scaled(Vector3.ONE*0.776)
	return pose

func _supports() -> void:
	# Piers stay on the outboard side of the two railings. The forks over
	# the audience and the ends of the paddock never enter the walkway.
	for z_side: float in [-1.0,1.0]:
		for x: float in [-18.84,-13.77]:
			var foot := Vector3(x,0,-0.5+z_side*3.82)
			var deck := _nearest_road(foot)
			var top := foot+Y*(deck.y-1.44)
			beam(foot-Y*2.47,top,0.49,SLATE)
			beam(foot-Y*0.23,foot+Y*0.27,0.728,BRONZE)
			beam(foot+Y*0.87-Z*0.253*z_side,top-Z*0.253*z_side,0.054,PEACH)
			for s: float in [-1.0,1.0]:
				beam(top-Y*0.52,deck+X*s*1.06-Y*0.429,0.34,SLATE)
				beam(top-Y*0.53-Z*0.173*z_side,deck+X*s*1.06-Y*0.54-Z*0.176*z_side,0.055,GILT)
		var post_top := Vector3(-12.81,3.627,-0.50+z_side*3.53)
		var support := _nearest_road(Vector3(-10.4,0,-0.5+z_side*4.9))
		beam(post_top,support-Y*0.45,0.211,GOLD)
	for side: float in [-1.0,1.0]:
		beam(TOWER+Vector3(-0.841,3.768,side*0.426),_course(PI+side*0.38)-Y*0.448,0.215,SLATE)

func _nearest_road(at: Vector3) -> Vector3:
	var best := INF
	var point := Vector3.ZERO
	for sample in _line:
		var d := Vector2(sample.origin.x-at.x,sample.origin.z-at.z).length_squared()
		if d < best:
			best = d
			point = sample.origin
	return point

func _checks(at: Vector3,size: float,columns: int,rows: int,axes := Basis.IDENTITY) -> void:
	for row in rows:
		for col in columns:
			var square := at+axes.x*(col-(columns-1)*0.5)*size+axes.y*(row-(rows-1)*0.5)*size
			panel(square,axes.x*size*0.502,axes.y*size*0.502,CREAM if (col+row)%2 == 0 else BLACK)

func _flag(at: Vector3) -> void:
	beam(at,at+Y*1.412,0.042,GILT)
	bulb(at+Y*1.426,0.061,GILT)
	for j in 6:
		var a := at+Vector3(j*0.147,1.342-0.019*j,0.114*sin(1.22*j))
		var b := at+Vector3((j+1)*0.147,1.342-0.019*(j+1),0.114*sin(1.22*(j+1)))
		for k in 3:
			var p := a-Y*(k*0.148)
			var q := b-Y*(k*0.148)
			var dye := RED if (k+j)%2 else CREAM
			face(p,p-Y*0.148,q-Y*0.148,q,dye)
			face(q,q-Y*0.148,p-Y*0.148,p,dye)

func _tower() -> void:
	turn(TOWER,[Vector2(1.182,0),Vector2(1.182,0.24),Vector2(1.11,0.34),
			Vector2(0.95,3.38),Vector2(1.143,3.59),Vector2(1.147,3.732),
			Vector2(1.026,3.782),Vector2(1.026,5.31),Vector2(1.262,5.41),
			Vector2(1.262,5.576),Vector2(1.602,5.91),Vector2(1.602,6.029),
			Vector2(1.433,6.128),Vector2(1.532,7.131),Vector2(1.684,7.205),
			Vector2(1.684,7.379),Vector2(1.419,7.542),Vector2(0,7.542)],
			[BRONZE,GOLD,NAVY,SLATE,CYAN,BRONZE,INK,GOLD,CYAN,SLATE,GOLD,BLACK,
			PEACH,GILT,TEAL,STEEL,NAVY],32)
	var count := 24
	for i in count:
		var a := TAU*i/count
		var unit := Vector3(cos(a),0,sin(a))
		var b := TAU*(i+1)/count
		var next := Vector3(cos(b),0,sin(b))
		for j in 4:
			var p := TOWER+Y*(3.82+j*0.356)
			face(p+unit*1.046,p+unit*1.046+Y*0.356,p+next*1.046+Y*0.356,p+next*1.046,
					CREAM if (i+j)%2 == 0 else BLACK)
		if i%2:
			continue
		beam(TOWER+Y*6.076+unit*1.461,TOWER+Y*7.187+unit*1.573,0.076,INK)
		beam(TOWER+Y*0.34+unit*1.107,TOWER+Y*3.32+unit*0.958,0.057,BRONZE)
		if not low:
			beam(TOWER+Y*6.118+unit*1.38,TOWER+Y*6.73+unit*1.503,0.027,CREAM)
	ring(TOWER+Y*6.066,1.51,0.22,0.094,BRONZE,36)
	ring(TOWER+Y*7.405,1.66,0.097,0.066,CYAN,36)
	for i in 3:
		frame = Transform3D(Basis(Y,i*TAU/3),TOWER+Y*7.49)
		_flag(X*0.89)
	frame = Transform3D.IDENTITY

func _pit_stop(path: PackedVector2Array) -> void:
	plinth(path,-0.13,0.103,BRONZE)
	plinth(path,0.103,0.163,INK)
	for i in path.size():
		beam(on_floor(path[i-1],0.119),on_floor(path[i],0.119),0.052,CYAN)
	# The pit controls sit beside the original maintenance lift.
	var lift := PackedVector2Array([Vector2(-17.88,-1.777),Vector2(-15.64,-1.777),
			Vector2(-15.095,-1.237),Vector2(-15.095,0.227),Vector2(-15.64,0.776),
			Vector2(-17.88,0.776)])
	plinth(lift,0.16,0.55,SLATE)
	plinth(lift,0.55,0.612,GOLD)
	plinth(lift,0.612,0.662,INK)
	for i in lift.size():
		beam(on_floor(lift[i-1],0.528),on_floor(lift[i],0.528),0.048,CYAN)
	# The pit wall has spare slicks on a shelf outside the public railing.
	block(Vector3(-16.22,-0.14,3.55),Vector3(2.77,0.329,1.08),SLATE)
	for pile in 3:
		for i in 4+pile%2:
			var tire := Vector3(-17.04+pile*0.82,0.141+i*0.235,3.529)
			ring(tire,0.269,0.20,0.224,BLACK,18)
			ring(tire+Y*0.063,0.373,0.018,0.017,SLATE,18)
	# The bay backs on to the timing tower and faces the kart's side of the lift.
	place(KIT,"PitBay",Transform3D(Basis(Y,PI*0.5),PIT_BAY))
	place(KIT,"ChargingPost",Transform3D(Basis(Y,PI*0.5),Vector3(-17.2,0.662,-1.53)))

func _garage(parent: Node3D,pose: Transform3D) -> void:
	# This display apron sits beyond the west pavement, under the open stand.
	frame = pose
	var apron := PackedVector2Array([Vector2(-2.03,-1.62),Vector2(2.03,-1.62),
			Vector2(2.03,1.34),Vector2(1.63,1.7),Vector2(-1.63,1.7),Vector2(-2.03,1.34)])
	plinth(apron,-0.72,-0.15,NAVY)
	plinth(apron,-0.15,0.0,INK)
	for i in apron.size():
		var p := on_floor(apron[i-1],-0.14)
		var q := on_floor(apron[i],-0.14)
		beam(p,q,0.084,GOLD,0.084)
		beam(p-Y*0.11,q-Y*0.11,0.055,CYAN,0.037)
	for s: float in [-1.0,1.0]:
		for j in 5:
			var p := Vector3(s*1.544,0.009,0.49-j*0.247)
			stripe(p,p+Z*0.153,0.049,PEACH)
		beam(Vector3(s*1.91,0,-1.41),Vector3(s*1.91,3.76,-1.41),0.107,BRONZE)
		beam(Vector3(s*1.91,3.38,-1.41),Vector3(s*1.72,3.65,-1.17),0.089,CYAN)
	block(Vector3(0,3.75,-1.455),Vector3(3.89,0.46,0.214),PETROL)
	beam(Vector3(-1.939,3.51,-1.332),Vector3(1.939,3.51,-1.332),0.057,CYAN)
	beam(Vector3(-1.939,3.99,-1.332),Vector3(1.939,3.99,-1.332),0.051,GILT)
	lettering(parent,"KART GARAGE",Vector3(0,3.77,-1.322),0.37,ICE)
	frame = Transform3D.IDENTITY

func _pace_kart() -> void:
	var paint := RED
	var light := PEACH
	var front := Z*0.732
	var rear := -Z*0.734
	# Low tubular frame, bumpers, bolted wheel hubs and stepped tyre walls.
	block(Y*0.257,Vector3(0.921,0.165,1.931),INK)
	for z: float in [-0.734,0.732]:
		drum(Vector3(0,0.285,z),0.067,1.67,STEEL,10,SIDE)
		for s: float in [-1.0,1.0]:
			var at := Vector3(s*0.693,0.294,z)
			var axes := Basis(Y,PI if s<0 else 0.0)*SIDE
			turn(at,[Vector2(0,-0.167),Vector2(0.243,-0.167),Vector2(0.293,-0.131),
					Vector2(0.293,0.115),Vector2(0.254,0.168),Vector2(0.161,0.168),
					Vector2(0.132,0.147),Vector2(0.114,0.104),Vector2(0.088,0.158),Vector2(0,0.167)],
					[BLACK,INK,BLACK,INK,BLACK,GILT,STEEL,NAVY,GOLD],18,axes)
	for s: float in [-1.0,1.0]:
		var pod := X*(s*0.548)
		block(pod+Y*0.303,Vector3(0.225,0.277,0.953),paint)
		block(pod+Y*0.178,Vector3(0.262,0.063,1.01),light)
		_checks(pod+Y*0.331+X*s*0.116,0.098,5,2,Basis(Y,s*PI*0.5))
		beam(pod+Y*0.382+front*0.628,X*s*0.279+Y*0.326+front,0.088,BRONZE)
		beam(X*s*0.292+Y*0.25+rear,X*s*0.324+Y*0.838+rear,0.065,STEEL)
	block(rear+Y*0.876-Z*0.152,Vector3(1.283,0.093,0.266),paint,Basis(X,-0.14))
	block(rear+Y*0.409,Vector3(0.81,0.24,0.464),NAVY)
	for i in 5:
		block(rear+Vector3(0,0.337+i*0.045,-0.236),Vector3(0.696,0.017,0.021),STEEL)
	var bonnet := Basis(X,0.301)
	var nose := Vector3(0,0.426,0.632)
	block(nose,Vector3(0.632,0.227,0.867),paint,bonnet)
	_checks(nose+bonnet.y*0.117,0.106,3,5,Basis(X,0.301-PI*0.5))
	block(Vector3(0,0.202,1.067),Vector3(1.493,0.173,0.207),paint)
	block(Vector3(0,0.205,1.179),Vector3(1.324,0.053,0.031),light)
	for s: float in [-1.0,1.0]:
		beam(Vector3(s*0.669,0.197,1.084),Vector3(s*0.841,0.218,0.939),0.101,paint,0.157)
	# Bucket seat with piping and a three-spoke steering wheel.
	var back := Vector3(0,0.713,-0.467)
	var tilt := Basis(X,-0.245)
	block(Y*0.42-Z*0.167,Vector3(0.645,0.117,0.617),BLACK)
	block(back,Vector3(0.598,0.721,0.144),BLACK,tilt)
	block(back+tilt.y*0.422,Vector3(0.415,0.174,0.142),INK,tilt)
	for s: float in [-1.0,1.0]:
		block(back+X*s*0.294+tilt.z*0.05,Vector3(0.057,0.708,0.15),SLATE,tilt)
		block(back+X*s*0.297+tilt.z*0.132,Vector3(0.018,0.673,0.011),light,tilt)
	var wheel := Vector3(0,0.752,0.232)
	var rake := Basis(X,-0.58)
	beam(wheel,Vector3(0,0.409,0.454),0.058,STEEL)
	ring(wheel,0.207,0.045,0.054,BLACK,22,rake)
	for j in 3:
		var arm := rake*Basis(Y,TAU*j/3)
		block(wheel+arm.x*0.095,Vector3(0.198,0.026,0.033),STEEL,arm)
	drum(wheel,0.056,0.059,paint,12,rake)
	block(Vector3(0,0.754,-0.145),Vector3(0.441,0.497,0.364),TEAL)
	sphere(Vector3(0,1.122,-0.186),0.259,CREAM,14)
	block(Vector3(0,1.118,0.022),Vector3(0.405,0.137,0.125),INK)
	for s: float in [-1.0,1.0]:
		beam(Vector3(s*0.204,0.90,-0.134),wheel+X*s*0.206,0.121,TEAL)
		bulb(wheel+X*s*0.206,0.075,BLACK)
