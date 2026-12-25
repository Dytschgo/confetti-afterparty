extends RefCounted
## The diagonal west front is built in hotel-local metres. At z=0 the
## frost garden meets the road. All balconies and stairs recede behind it.
const W = preload("res://game/scale/maps/aurora/atelier.gd")
const TRIM = preload("res://assets/props/rebuild/aurora_palace_trim.glb")
const Y := Vector3.UP
const X := Vector3(0.70710678,0,-0.70710678)
const Z := Vector3(0.70710678,0,0.70710678)
const FRONT := Basis(X,Y,Z)
const BLUE_ROOF := Color("15315b22")
const SAND := Color("ad816922")
const CHAMPAGNE := Color("ffcc6c99")
var _at: Vector3
var _w: W
var _boxes: Array[Transform3D] = []

func build(parent: Node3D,works: W,hotel: Vector2) -> void:
	_w = works
	_at = W.ground(hotel)
	_block(0,-0.24,-4.18,29,0.46,8.39,W.SLATE)
	_block(0,1.91,-7.04,28.8,4.1,5.94,SAND)
	for side: int in [-1,1]:
		_block(10.2*side,1.86,-3.18,8.4,4.08,5.18,W.STONE)
		_block(10.2*side,3.85,-3.09,8.65,0.36,5.71,W.PLASTER)
		_block(10.2*side,4.072,-3.09,8.69,0.097,5.79,W.SNOW)
		for j in 4:
			var x := (7.04+j*2.04)*side
			_window(x,0.17,-0.56,0.79,3.19,true)
			_column(x-side*1.02,0,-0.39,3.76,0.14)
			_railing(x,4.14,-0.38,2.04,j%2==0)
		_column(side*14.18,0,-0.36,3.78,0.155)
		for j in 3:
			_window(side*(1+2*j),0.21,-4.048,0.85,3.29,false)
		_stair(side)
		# Stepped, fluted side wings. A separate mansard and twin lantern
		# turrets break up the roof line seen from the eastern pass.
		_block(side*9.08,5.99,-5.98,9.86,3.99,7.14,W.PLASTER)
		_block(side*9.08,7.92,-5.70,10.18,0.29,7.19,W.INK)
		_block(side*9.08,8.105,-5.66,10.27,0.10,7.28,W.SNOW)
		_block(side*8.1,9.32,-6.72,7.78,2.69,5.77,SAND)
		for j in 5:
			var x := side*(5.1+1.98*j)
			_window(x,4.39,-2.39,0.668,3.04,j%2==0)
			_column(x-side*0.97,4.08,-2.24,3.64,0.108)
			if j<3:
				_window(x,8.21,-3.817,0.604,2.03,false)
				_railing(x,8.14,-2.32,1.98,false)
		for y: float in [3.64,3.90,4.25,7.66,8.0]:
			_block(side*9.09,y,-2.167,10.03,0.066,0.34,W.GOLD)
		_mansard(side*7.76,10.61,-6.6,7.36,5.79,1.58)
		_turret(side*11.45,8.07,-4.93,1.69,2.73)
		_turret(side*5.42,11.47,-6.75,1.16,1.49)
		_w.pool(parent,_p(side*8.12,2.67,0.36),Color("ffad58"),7.15,2.2)
	_w.flush(parent,&"HotelArcades")
	_rotunda()
	_w.pool(parent,_p(0,4.77,-1.33),Color("ffb253"),8.44,2.95)
	_w.flush(parent,&"GrandObservatory")
	_w.lanterns(parent,"HotelLamps")
	_w.repeat(parent,"FlowerBoxes","FlowerBox",_boxes)
	_relief(parent)

# Cast pilasters, dentil cornices, dormers and the two stair balustrades
# give the painted front its depth.
func _relief(parent: Node3D) -> void:
	var places := {"BrassPilaster": [], "CorniceRun": [], "MansardDormer": []}
	var put := func(title: String,x: float,y: float,z: float,size: Vector3) -> void:
		places[title].append(Transform3D(FRONT*Basis.from_scale(size),_p(x,y,z)))
	for x: float in [-4.0,-2.0,0.0,2.0,4.0]:
		put.call("BrassPilaster",x,0.0,-4.07,Vector3.ONE)
	for side: int in [-1,1]:
		for j in 8:
			put.call("CorniceRun",side*(6.53+1.05*j),3.62,-0.6,Vector3(1.05,1,1))
		for j in 10:
			put.call("CorniceRun",side*(4.62+0.99*j),7.73,-2.4,Vector3(0.99,1,1))
		for x: float in [4.11,6.09,8.07,10.05]:
			put.call("BrassPilaster",side*x,8.15,-3.84,Vector3(0.9,0.64,0.9))
		for k in [-1,0,1]:
			put.call("MansardDormer",side*(7.76+2.2*k),10.66,-3.94,Vector3.ONE)
	var kit := W.meshes(TRIM)
	for title: String in places:
		_w.repeat(parent,"Palace"+title,kit[title],places[title])
	# The mirrored flight needs its own node so its faces stay the right way out.
	for side: int in [-1,1]:
		var rail := MeshInstance3D.new()
		rail.name = "GrandStairEast" if side>0 else "GrandStairWest"
		rail.mesh = kit["GrandStairRail"]
		rail.transform = Transform3D(FRONT*Basis.from_scale(Vector3(side,1,1)),_at)
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(rail)

func _p(x: float,y: float,z: float) -> Vector3:
	return _at+X*x+Y*y+Z*z

func _block(x: float,y: float,z: float,w: float,h: float,d: float,dye: Color) -> void:
	_w.box(_p(x,y,z),Vector3(w,h,d),dye,FRONT)

func _window(x: float,y: float,z: float,r: float,h: float,fancy: bool) -> void:
	var stem := h-r
	var center := _p(x,y+stem,z)
	# Each window has a real sill, deep splayed jambs, a fanlight and
	# individual sash bars. The light falls off towards the upper arch.
	_block(x,y+stem*0.5,z+0.032,2*r+0.19,stem,0.12,W.INK)
	_w.panel(center-Y*stem*0.5+Z*0.097,X*r,Y*stem*0.5,CHAMPAGNE)
	_w.arc(center+Z*0.102,X,Y,r*0.5,r,W.GLASS,0,PI,28)
	_w.arc(center+Z*0.104,X,Y,r+0.055,0.15,W.INK,0,PI,28)
	_w.arc(center+Z*0.117,X,Y,r+0.096,0.043,W.GOLD,0,PI,28)
	_w.arc(center+Z*0.118,X,Y,r-0.021,0.041,W.BRONZE,0,PI,28)
	for sign_x: int in [-1,1]:
		_block(x+sign_x*r,y+stem*0.5,z+0.132,0.08,stem,0.18,W.BRONZE)
		_block(x+sign_x*(r+0.039),y+stem*0.5,z+0.222,0.028,stem,0.037,W.EDGE)
		if fancy:
			_block(x+sign_x*r*0.49,y+stem*0.5,z+0.143,0.037,stem,0.065,W.BRONZE)
	_block(x,y+stem*0.5,z+0.15,0.058,stem,0.089,W.BRONZE)
	_block(x,y+0.022,z+0.122,2*r+0.292,0.135,0.298,W.PLASTER)
	_block(x,y+stem,z+0.151,2*r+0.132,0.065,0.102,W.INK)
	_block(x,y+stem*0.55,z+0.154,2*r,0.045,0.071,W.BRONZE)
	for i in range(1,6 if fancy else 4):
		var t := i*PI/(6.0 if fancy else 4.0)
		var radial := X*cos(t)+Y*sin(t)
		var pivot := center+Z*0.132
		_w.line(pivot,pivot+radial*r,0.037,W.BRONZE,Z)
	if fancy:
		_w.arc(center+Z*0.141,X,Y,r*0.49,0.05,W.GOLD,0,PI,24)
		_w.box(center+Y*(r+0.071)+Z*0.165,Vector3(0.181,0.175,0.113),W.EDGE,FRONT*Basis(Vector3.BACK,PI*0.25))
	if not _w.low:
		# Leaded lozenges and a frosted gem inside each amber fanlight.
		var inset := center+Z*.173
		for j in 3:
			var dir := X*cos((j+1)*PI/4)+Y*sin((j+1)*PI/4)
			_w.rose(inset+dir*r*.712,X,Y,r*.135,W.FROST,W.GOLD)
		for side: int in [-1,1]:
			var pane := inset+X*r*side*.481-Y*stem*.622
			var a := pane+Y*stem*.237
			var b := pane+X*r*.243
			var c := pane-Y*stem*.237
			var d := pane-X*r*.243
			_w.quad(a,d,c,b,W.GLASS)
			for corner: Vector3 in [a,c]:
				_w.line(corner,b,.021,W.EDGE,Z)
				_w.line(corner,d,.021,W.EDGE,Z)
			_w.rose(pane+Z*.011,X,Y,r*.173,W.BULB,W.EDGE)
		_w.arc(center+Z*.181,X,Y,r+.139,.042,W.SNOW,.25,PI-.50,30)
	_w.glow(center-Y*stem*0.32+Z*0.254,r*2.47,Color("ff9737"))

func _column(x: float,y: float,z: float,h: float,r: float) -> void:
	var at := _p(x,y,z)
	_w.turn(at,[Vector2(1.61*r,0),Vector2(1.61*r,0.25),Vector2(1.28*r,0.33),
			Vector2(1.28*r,0.55),Vector2(r,0.63),Vector2(r,h-0.43),
			Vector2(r*1.55,h-0.27),Vector2(r*1.61,h-0.15),Vector2(r*1.72,h)],
			[W.INK,W.GOLD,W.TEAL,W.EDGE,W.PLASTER,W.GOLD,W.BLUE,W.EDGE],10)
	if not _w.low:
		for i in range(-1,2):
			var dir := Z.rotated(Y,i*0.79)
			_w.beam(at+Y*0.6+dir*r,at+Y*(h-0.41)+dir*r,0.019,W.GOLD)

func _railing(x: float,y: float,z: float,width: float,lantern: bool) -> void:
	_block(x,y+0.676,z,width,0.063,0.083,W.GOLD)
	_block(x,y+0.13,z,width,0.13,0.103,W.INK)
	var at := _p(x,y,z)
	for j in 5:
		var post := at+X*(width*(j/5.0-0.5))
		_w.beam(post,post+Y*0.72,0.048,W.GOLD)
		if j%2==1 and not _w.low:
			_w.arc(post+X*0.2+Y*0.401,X,Y,0.166,0.021,W.GOLD,0,TAU,12)
	if lantern:
		_w.lamp(at+Y*0.707,1.35)
		# A window box of winter cyclamen hangs on the front of the rail.
		_boxes.append(Transform3D(FRONT*Basis.from_scale(Vector3(width*0.79/1.55,1,1)),at))

func _step(side: int,t: float,edge: float) -> Vector3:
	var theta := t*PI*0.5
	return _p(side*(1.24+(3.73+edge)*cos(theta)),t*4.09,-0.29-(2.655+edge)*sin(theta))

func _stair(side: int) -> void:
	# Swept stone treads in the raised winter garden. The street rail
	# continues across the garden so it reads as scenery at floor level.
	const STEPS := 24
	for i in STEPS:
		var t := i/float(STEPS)
		var end := (i+1.0)/STEPS
		var a := _step(side,t,-0.792)
		var b := _step(side,t,0.792)
		var c := _step(side,end,0.792)
		var d := _step(side,end,-0.792)
		var rise := Y*(4.09/STEPS)
		_w.quad(a,b,b+rise,a+rise,W.SLATE)
		_w.quad(a+rise,b+rise,c,d,W.STONE)
		_w.beam(a+rise,b+rise,0.035,W.EDGE)
		var mid := (a+b)*0.5+rise*0.573
		_w.beam(mid-X*0.076,mid+X*0.076,0.04,W.LIGHT)
		for s: int in [-1,1]:
			var p := _step(side,t,s*0.775)
			var q := _step(side,end,s*0.775)
			_w.quad(p+rise,q,q-Y*0.327,p+rise-Y*0.327,W.BLUE)
			# The cast newel at the foot is a lamp already and only needs its halo.
			var rail := _step(side,t,s*0.83)
			if i==0:
				_w.glow(rail+Y*1.42,0.95,Color("ff9c34"))
			elif i%8==0:
				_w.lamp(rail+Y*1.08,1.04)
	for j in 3:
		_railing(side*(j*1.966+0.983),0,-0.121,1.966,j==0)
	_block(side*2.95,0.061,-0.16,5.9,0.17,0.298,W.INK)

func _mansard(x: float,y: float,z: float,width: float,depth: float,h: float) -> void:
	var roof := _p(x,y,z)
	var a := X*width*0.5
	var b := Z*depth*0.5
	var peak := roof+Y*h
	for s: int in [-1,1]:
		_w.quad(roof-a+b*s,roof+a+b*s,peak+a*0.79+b*0.54*s,peak-a*0.79+b*0.54*s,BLUE_ROOF)
		_w.quad(roof+a*s-b,roof+a*s+b,peak+a*s*0.79+b*0.54,peak+a*s*0.79-b*0.54,BLUE_ROOF)
		for k in 11:
			var u := k*0.2-1
			_w.beam(roof+a*u+b*s,peak+a*u*0.79+b*s*0.54,0.038,W.BRONZE)
	_block(x,y+h,z,width*0.83,0.16,depth*0.576,W.SNOW)

func _turret(x: float,y: float,z: float,r: float,h: float) -> void:
	var foot := _p(x,y,z)
	_w.turn(foot,[Vector2(r,0),Vector2(r,h),Vector2(1.143*r,h+0.116),
			Vector2(1.143*r,h+0.251),Vector2(r,h+0.34)],
			[W.SLATE,W.GOLD,W.SNOW,W.GOLD],16)
	for i in 8:
		var normal := Z.rotated(Y,i*PI/4)
		var tang := Y.cross(normal)
		var at := foot+normal*r+Y*h*0.53
		_w.panel(at,tang*r*0.186,Y*h*0.31,W.LIGHT)
		_w.arc(at+Y*h*0.31,tang,Y,r*0.093,r*0.186,W.GLASS,0,PI,16)
		_w.beam(at-Y*h*0.33,at+Y*h*0.32,0.044,W.BRONZE)
		_w.beam(foot+normal*r+Y*0.27,foot+normal*r+Y*(h-0.13),0.018,W.GOLD)
	_dome(foot+Y*(h+0.313),r,1.27*r,12)
	_w.pennant(foot+Y*(h+0.313+1.27*r+0.891),X,1.22*r,Color("ce367422"))

func _dome(at: Vector3,r: float,h: float,ribs: int) -> void:
	var section := [Vector2(1.045*r,0),Vector2(1.045*r,h*0.076)]
	var colors := [W.GOLD]
	for i in range(1,9):
		var t := PI*i/16.0
		section.append(Vector2(r*cos(t),h*(0.076+0.924*sin(t))))
		colors.append(BLUE_ROOF if i<7 else W.SNOW)
	_w.turn(at,section,colors,ribs*2)
	for i in ribs:
		var ray := X.rotated(Y,TAU*i/ribs)
		for j in range(1,section.size()-1):
			var a: Vector2 = section[j]
			var b: Vector2 = section[j+1]
			_w.beam(at+ray*a.x+Y*a.y,at+ray*b.x+Y*b.y,0.052,W.GOLD)
	_w.drum(at+Y*h,0.21*r,0.154,W.GOLD,Basis.IDENTITY,16)
	_w.beam(at+Y*h,at+Y*(h+1.3),0.067,W.EDGE)
	_w.ball(at+Y*(h+0.54),0.171,W.GOLD)
	_w.ball(at+Y*(h+1.24),0.105,W.LIGHT)

func _rotunda() -> void:
	_block(0,3.965,-3.09,2.55,0.25,2.28,W.PLASTER)
	_block(0,7.94,-7.95,8.42,7.82,7.66,W.SLATE)
	_window(0,4.28,-4.085,2.64,6.67,true)
	for side: int in [-1,1]:
		for col in 3:
			_column(side*(3.02+0.443*col),4.02,-3.81,7.04-col*0.53,0.163)
			_w.lamp(_p(side*(3.02+0.443*col),11.06-col*0.53,-3.81),1.45)
		for band in 3:
			_block(side*2.2,4.12+band*0.107,-3.79,4.4,0.044,0.251,W.GOLD)
	_w.arc(_p(0,8.305,-3.775),X,Y,2.887,0.087,W.GOLD,0,PI,64)
	_w.rose(_p(0,8.31,-3.75),X,Y,0.831,W.INK,W.GOLD)
	for j in 5:
		_railing((j-2)*1.65,11.62,-3.86,1.65,j%2==0)
	var base := _p(0,11.113,-7.83)
	_w.turn(base,[Vector2(4.07,0),Vector2(4.24,0.313),Vector2(4.24,0.51),
			Vector2(3.79,0.606),Vector2(3.79,1.51),Vector2(4.04,1.586),
			Vector2(4.04,1.725),Vector2(3.87,1.821)],
			[W.INK,W.GOLD,W.SNOW,W.BLUE,W.EDGE,W.GOLD,W.SNOW],40)
	for i in 32:
		var n := Z.rotated(Y,TAU*i/32.0)
		_w.panel(base+n*3.794+Y*1.086,Y.cross(n)*0.205,Y*0.309,W.GLASS)
	_dome(base+Y*1.782,3.85,3.61,22)
	# Polished telescope with nested draw tubes, flared hood and blue lens.
	var aim := (X*0.7+Z+Y*0.51).normalized()
	var lateral := aim.cross(Y).normalized()
	var frame := Basis(lateral,aim,lateral.cross(aim))
	var pivot := base+Y*2.84
	_w.turn(pivot,[Vector2(0.804,2.53),Vector2(0.804,3.75),Vector2(0.58,3.84),
			Vector2(0.58,4.18),Vector2(0.486,4.24),Vector2(0.486,6.37),
			Vector2(0.568,6.45),Vector2(0.568,6.91),Vector2(0.471,6.91),
			Vector2(0.471,6.77),Vector2(0,6.77)],
			[W.INK,W.GOLD,W.BRONZE,W.EDGE,W.GOLD,W.BRONZE,W.GOLD,W.EDGE,W.NIGHT,W.BLUE],24,frame)
	for k: float in [4.46,5.93,6.55]:
		_w.drum(pivot+aim*k,0.612 if k>6.5 else 0.526,0.083,W.EDGE,frame)
