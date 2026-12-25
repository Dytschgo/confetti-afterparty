extends RefCounted
## The continuous quay, entrance lodge, high iron roof and north machine
## court. All rails sit on the water side of the surveyed edges.
const C = preload("res://game/scale/maps/foundry/cast.gd")
const MURANO = preload("res://assets/props/rebuild/foundry_murano_window.glb")
const COURT = preload("res://assets/props/rebuild/foundry_court_kit.glb")
const FLOWERS = preload("res://assets/props/rebuild/foundry_flower_boxes.glb")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const PALETTES := [C.GLASS,C.ROSE,C.HONEY,C.INDIGO,C.HONEY,C.GLASS]
# Balcony posts with a flower box, along each side of the casting court.
const PLANTED := [[-1.896,-.136,1.624],[-.78,.8],[-.825,.791],[-1.33,.142,1.615]]
var _court := C.meshes(COURT)
var _boxes := C.meshes(FLOWERS)

func build(parent: Node3D, m: C, boundary: PackedVector2Array,
		holes: Array[PackedVector2Array], press: Vector2, crane: Vector2) -> void:
	for i in boundary.size():
		var a := Vector3(boundary[i-1].x,0,boundary[i-1].y)
		var b := Vector3(boundary[i].x,0,boundary[i].y)
		if a.z==10 and b.z==10:
			# Reserve the whole south apron for the two doors and desk, and
			# the central north arch for the real forward door and Night Key.
			_edge(m,a,Vector3(9.66,0,10))
			_edge(m,Vector3(-9.66,0,10),b)
		elif a.z!=-10 or b.z!=-10:
			_edge(m,a,b)
		if i==16 or i==33 or i==boundary.size()-1:
			m.install(parent,["CraterRail","HarbourRail","WestRail"][0 if i==16 else (1 if i==33 else 2)])
	_intarsia(m,holes,press,crane)
	m.install(parent,"SunAndMeanderInlay")
	_lodge(m)
	m.install(parent,"PortersLoggia")
	_storefronts(parent)
	_trusses(m)
	m.install(parent,"CopperRoof")
	_wheel_house(m)
	_founders_court(m)
	m.install(parent,"CastingCourt")

func _edge(m: C, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	var along := a.direction_to(b)
	var inside := along.cross(Y)
	var outer := -inside*.064
	var mid := (a+b)*.5
	var west := mid.x < -12.46 and mid.z>6.1
	var east := mid.x>12.48
	var glow := C.MINT if east else C.PEARL
	var rail := C.BRONZE if west else C.GREEN
	m.beam(a-Y*.572,b-Y*.572,.233,C.ROCK,1.137)
	m.beam(a-Y*.11,b-Y*.11,.262,C.BRONZE,.118)
	m.beam(a-Y*.816,b-Y*.816,.246,C.GOLD,.047)
	m.strip(a+inside*.169+Y*.001,b+inside*.169+Y*.001,.049,C.GOLD)
	m.strip(a+inside*.252+Y*.001,b+inside*.252+Y*.001,.018,C.BRONZE)
	a += outer
	b += outer
	_rails(m,a,b,rail)
	var count := maxi(1,ceili(length/1.54))
	for j in count:
		var foot := a.lerp(b,float(j)/count)
		var lamp := j%3==0 and length>.96
		if absf(absf(foot.x)-12.0)<.27 and minf(absf(foot.z),absf(foot.z+4.0))<.4:
			lamp = false
		_post(m,foot,C.IVORY if west else rail,lamp,glow,along,inside)
		if length/count>.92 and not m.low:
			for k in range(1,3):
				var p := foot+along*(length*k/(3.0*count))
				m.rod(p+Y*.149,p+Y*.779,.018,C.BRONZE,6,-1,false)
				m.disc(p+Y*.365,.035,.073,C.GOLD,6)
		if j%2==0:
			m.rod(foot-Y*4.15,foot-Y*.89,.178,C.ROCK,8,.313)
			m.disc(foot-Y*1.14,.379,.144,C.BRONZE,8)

# Curb, middle rail and capped handrail between two feet.
func _rails(m: C, a: Vector3, b: Vector3, rail: Color) -> void:
	m.beam(a+Y*.066,b+Y*.066,.192,rail,.133)
	m.beam(a+Y*.137,b+Y*.137,.197,C.GOLD,.027)
	m.beam(a+Y*.791,b+Y*.791,.079,C.BRONZE,.059)
	m.beam(a+Y*.842,b+Y*.842,.107,C.GOLD,.059)
	m.beam(a+Y*.875,b+Y*.875,.066,C.EDGE,.016)
	m.beam(a+Y*.324,b+Y*.324,.038,rail)

func _post(m: C, foot: Vector3, tint: Color, lamp: bool, glow := C.PEARL,
		along := X, inside := Z) -> void:
	m.rod(foot+Y*.127,foot+Y*.902,.068 if lamp else .041,tint,12 if lamp else 8)
	for h: float in [.195,.766]:
		m.disc(foot+Y*h,.095 if lamp else .066,.089,C.GOLD,14 if lamp else 8)
	if lamp:
		m.turn(foot,[Vector2(.106,.862),Vector2(.111,.936),Vector2(.071,.982),
			Vector2(.081,1.042),Vector2(.115,1.073),Vector2(0,1.073)],
			[C.BRONZE,C.GOLD,C.GREEN,C.EDGE,C.GOLD],18)
		m.ball(foot+Y*1.178,Vector3.ONE*.134,glow,18,9)
		m.glow(foot+Y*1.173+inside*.155,along*.513,Y*.531,glow,.24)

func _intarsia(m: C, holes: Array[PackedVector2Array], press: Vector2, crane: Vector2) -> void:
	# Flush metal ribbon, well below the live seals and paper. The fine
	# second line follows the circumference of the machines into the wings.
	for path in holes:
		for i in path.size():
			var a := Vector3(path[i-1].x,.0014,path[i-1].y)
			var b := Vector3(path[i].x,.0014,path[i].y)
			var outside := Y.cross(a.direction_to(b))
			m.strip(a+outside*.169,b+outside*.169,.088,C.GOLD)
			m.strip(a+outside*.267,b+outside*.267,.019,C.BRONZE)
	var mint := Vector3(press.x,.0011,press.y)
	m.arc(mint,X*3.174,-Z*3.174,.041,C.GOLD,0,TAU,72)
	for j in 48:
		var ray := X.rotated(Y,TAU*j/48)
		m.strip(mint+ray*3.29,mint+ray*(3.534 if j%4==0 else 3.41),.034,C.EDGE)
	var star := Vector3(0,.0014,4.788)
	_sun_floor(m,star,1.42)
	_sun_floor(m,Vector3(10.52,.0014,-11.58),1.899)
	_sun_floor(m,Vector3(-18.557,.0014,14.63),.829)
	for side: int in [-1,1]:
		var x := float(side)
		_ribbon(m,Vector2(x*1.321,5.367),Vector2(x*5.44,6.755),
			Vector2(x*5.982,8.132),Vector2(x*12.039,8.132))
		for j in 9:
			var p := Vector3(12.17*x,.0017,6.674+j*.338)
			m.panel(p,X*.077,Z*.051,C.EDGE)
		# Flush flowering corners at the foot of the shared lounge booths.
		for z: float in [-5.6,4.6]:
			var p := Vector3(11.0*x,.0014,z)
			m.arc(p,-X*x*1.317,Z*1.296,.056,C.BRONZE,-1.62,3.24,26)
			m.arc(p,-X*x*1.417,Z*1.396,.022,C.GOLD,-1.62,3.24,26)
	_ribbon(m,Vector2(-12.039,8.132),Vector2(-15.50,8.132),
		Vector2(-14.947,10.626),Vector2(-16.954,10.65))
	_ribbon(m,Vector2(12.039,8.132),Vector2(15.2,8.132),
		Vector2(16.87,10.79),Vector2(crane.x-1.03,7.891))
	_ribbon(m,Vector2(-.734,3.51),Vector2(-1.243,.262),
		Vector2(-9.97,-4.672),Vector2(press.x-.85,-11.352))
	_ribbon(m,Vector2(.731,3.51),Vector2(4.783,-1.58),
		Vector2(3.04,-8.53),Vector2(8.758,-10.89))

func _ribbon(m: C, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	var prev := a
	var count := 18 if m.low else 32
	for j in count:
		var next := a.bezier_interpolate(b,c,d,float(j+1)/count)
		var p := Vector3(prev.x,.00176,prev.y)
		var q := Vector3(next.x,.00176,next.y)
		var edge := Y.cross(p.direction_to(q))*.081
		m.strip(p,q,.069,C.GOLD)
		m.strip(p+edge,q+edge,.016,C.EDGE)
		prev = next

func _sun_floor(m: C, at: Vector3, r: float) -> void:
	m.arc(at,X*r,-Z*r,.036,C.GOLD,0,TAU,52)
	m.arc(at,X*r*.89,-Z*r*.89,.016,C.BRONZE,0,TAU,52)
	m.arc(at,X*r*.258,-Z*r*.258,.042,C.EDGE,0,TAU,32)
	for j in 16:
		var ray := X.rotated(Y,TAU*j/16)
		var p := at+ray*r*.267
		var tip := at+ray*r*(.85 if j%2==0 else .59)
		var edge := Y.cross(ray)*.056*r
		m.tri(p+edge,p,tip,C.EDGE)
		m.tri(p,p-edge,tip,C.BRONZE)
		m.tri(at,at+ray*.233*r,at+ray.rotated(Y,TAU/16)*.233*r,C.GOLD)

func _pillar(m: C, foot: Vector3, h: float) -> void:
	m.turn(foot,[Vector2(.243,-.573),Vector2(.243,.133),Vector2(.213,.203),
		Vector2(.208,.756),Vector2(.24,.818),Vector2(.178,.871),Vector2(.153,h-.422),
		Vector2(.226,h-.294),Vector2(.248,h-.174),Vector2(.304,h-.112),
		Vector2(.304,h),Vector2(0,h)],
		[C.ROCK,C.GOLD,C.GREEN,C.BRONZE,C.EDGE,C.GREEN,C.GOLD,C.COPPER,C.EDGE,C.BRONZE,C.GOLD],14)
	if not m.low:
		for j in 8:
			var ray := X.rotated(Y,j*TAU/8)
			m.rod(foot+ray*.174+Y*.892,foot+ray*.153+Y*(h-.443),.016,C.TEAL,6)

func _window(m: C, at: Vector3, half: float, h: float, tint: Color) -> void:
	m.panel(at+Y*h*.5,X*half,Y*h*.5,tint)
	var top := at+Y*h
	for i in 14:
		var a := X.rotated(Z,i*PI/14)*half
		var b := X.rotated(Z,(i+1)*PI/14)*half
		m.tri(top,top+a,top+b,C.AMBER if i%2 else tint)
		if i%2==0:
			m.strip(top+Z*.014,top+a+Z*.014,.037,C.BRONZE,Z)
	m.hoop(top,X*half,Y*half,.108,C.ROCK,0,PI,18)
	m.hoop(top+Z*.111,X*half,Y*half,.031,C.GOLD,0,PI,18)
	for side: int in [-1,1]:
		m.box(at+Y*h*.5+X*side*half,Vector3(.173,h,.22),C.BRONZE)
		m.box(at+Y*h*.5+X*side*half*.37+Z*.023,Vector3(.061,h,.069),C.INK)
	m.box(top+Z*.028,Vector3(half*2,.077,.084),C.GREEN)
	m.box(at,Vector3(half*2+.28,.117,.403),C.GOLD)

func _lodge(m: C) -> void:
	# Work in facade coordinates. All guest-facing fronts point along +Z.
	m.frame = Transform3D(Basis(Y,PI),Vector3(0,0,11.291))
	m.box(Vector3(0,3.927,-.254),Vector3(19.429,8.582,.505),C.ROCK)
	for side: int in [-1,1]:
		_alcove(m,X*side*7.43)
		var center := X*side*3.715
		m.box(center+Y*1.928+Z*.031,Vector3(3.362,3.884,.092),C.BRICK)
		m.box(center+Y*1.882+Z*.113,Vector3(2.966,3.55,.091),Color("4a1f2a22"))
		m.glow(center+Y*1.79+Z*.19,X*1.55,Y*1.75,C.WARM,.25)
		m.hoop(center+Y*2.454+Z*.226,X*1.47,Y*1.396,.13,C.OXIDE,0,PI,22)
		m.hoop(center+Y*2.454+Z*.32,X*1.389,Y*1.316,.036,C.GOLD,0,PI,22)
		for shelf in 3:
			var base := center+Z*.373+Y*(.445+.764*shelf)
			m.box(base,Vector3(2.87,.104,.429),C.BRONZE)
			m.box(base+Z*.204,Vector3(2.86,.042,.056),C.EDGE)
			for j in 5:
				var pos := base+X*(j-2)*.51+Y*.052
				var ink: Color = PALETTES[(j+2*shelf+(2 if side>0 else 0))%PALETTES.size()]
				_vase(m,pos,ink,.73+.159*((j+shelf)%3))
		m.sun(center+Y*3.211+Z*.192,.524)
		for x: float in [1.857,5.572,9.287]:
			var foot := X*x*side+Z*.343
			_pillar(m,foot,4.62)
			m.rod(foot+Y*2.638,foot+Y*2.638+Z*.316,.049,C.GOLD,8)
			var light := foot+Z*.343+Y*2.531
			m.disc(light,.109,.538,C.PEARL,8)
			for h: float in [-.307,.307]:
				m.disc(light+Y*h,.166,.116,C.GOLD,8)
			m.glow(light+Z*.129,X*.44,Y*.671,C.AMBER,.31)
		# The quay rail turns at a post and runs home to the lodge wall.
		var turn := X*side*9.66+Z*1.227
		_rails(m,X*side*9.66,turn,C.GREEN)
		if side<0:
			_post(m,turn,C.GREEN,true)
	for i in 5:
		var p := Vector3((i-2)*3.715,4.822,.019)
		m.cast(_court["LodgeWindow"],Transform3D(Basis.IDENTITY,p))
		for side: int in [-1,1]:
			m.box(p+X*side*1.722+Y*1.644,Vector3(.213,3.329,.36),C.OXIDE)
	for h: float in [4.558,7.961]:
		m.box(Vector3(0,h,.328),Vector3(19.52,.304,1.46),C.STONE)
		m.box(Vector3(0,h+.14,.347),Vector3(19.59,.077,1.501),C.GOLD)
		m.box(Vector3(0,h-.139,.347),Vector3(19.59,.057,1.49),C.BRONZE)
		m.box(Vector3(0,h,.347),Vector3(19.579,.041,1.512),C.COPPER)
	m.rod(Vector3(-9.56,5.566,1.041),Vector3(9.56,5.566,1.041),.051,C.GOLD,10)
	for i in 49:
		var foot := Vector3((i-24)*.398,4.724,1.041)
		m.rod(foot,foot+Y*.863,.032 if i%4 else .056,C.GREEN,7)
		if i%4==0:
			m.disc(foot+Y*.863,.089,.107,C.GOLD,8)
			m.ball(foot+Y*1.026,Vector3.ONE*.137,C.PEARL,16,9)
			_flowers(m,foot,i>>2)
	m.frame = Transform3D.IDENTITY

# Recesses in the two outer bays stay behind the host door surrounds.
func _alcove(m: C, at: Vector3) -> void:
	var spring := at+Y*2.42
	m.box(at+Y*2.07+Z*.034,Vector3(3.52,4.14,.062),C.OXIDE)
	for row in 11:
		for column in 6:
			var dx := (column-2.5)*.548
			var p := at+Vector3(dx,.218+.369*row,.087)
			var tint := C.BRICK if (column+row*3)%5 else C.COPPER
			m.box(p,Vector3(.532,.348,.055),tint)
	m.panel(at+Y*1.32+Z*.121,X*1.208,Y*1.104,Color("5a262422"))
	m.glow(at+Y*1.5+Z*.36,X*1.5,Y*1.35,C.AMBER,.17)
	for j in 16:
		var a := X.rotated(Z,PI*j/16)
		var b := X.rotated(Z,PI*(j+1)/16)
		var center := spring+Z*.122
		m.tri(center,center+a*1.23,center+b*1.23,C.GREEN if j%2 else C.TEAL)
		var brick := spring+Z*.199
		m.quad(brick+a*1.21,brick+a*1.53,brick+b*1.53,brick+b*1.21,
			C.IVORY if j%2 else C.BRICK)
	m.hoop(spring+Z*.207,X*1.227,Y*1.227,.062,C.GOLD,0,PI,22)
	m.hoop(spring+Z*.203,X*1.526,Y*1.526,.043,C.BRONZE,0,PI,22)
	m.sun(spring+Z*.161,.81)
	m.box(at+Y*.35+Z*.192,Vector3(3.1,.358,.231),C.GREEN)
	m.box(at+Y*.542+Z*.209,Vector3(3.12,.083,.243),C.GOLD)
	for side: int in [-1,1]:
		var foot := at+X*side*1.38+Z*.175
		for row in 6:
			m.box(foot+Y*(.71+row*.312),Vector3(.291,.299,.184),C.BRICK if row%2 else C.OXIDE)
		var light := foot+Y*2.16+Z*.238
		m.rod(light-Z*.25,light,.073,C.GOLD,8)
		m.disc(light,.148,.48,C.PEARL,8)
		for h: float in [-.269,.269]:
			m.disc(light+Y*h,.191,.092,C.BRONZE,8)
		m.ball(light+Y*.361,Vector3.ONE*.079,C.GOLD,8,5)
		m.glow(light+Z*.162,X*.491,Y*.823,C.WARM,.4)

# The lit glass displays sit in the outer recesses, behind the door surrounds.
func _storefronts(parent: Node3D) -> void:
	for side: int in [-1,1]:
		var window := MURANO.instantiate() as Node3D
		window.position = Vector3(-7.43*side,0,11.161)
		window.rotation.y = PI
		parent.add_child(window)
		for part in window.find_children("*","MeshInstance3D",true,false):
			(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _vase(m: C, at: Vector3, dye: Color, size: float) -> void:
	var neck := .091*size
	m.turn(at,[Vector2(.118,0),Vector2(.114,.048),Vector2(.072,.087),
		Vector2(.162,.196*size),Vector2(.155,.293*size),Vector2(neck,.407*size),
		Vector2(neck*.76,.547*size),Vector2(.101,.588*size),Vector2(.071,.595*size)],
		[C.GOLD,C.BRONZE,dye,Color(dye.lightened(.152),.78),dye,dye,C.GOLD,C.EDGE],10)
	if not m.low:
		m.hoop(at+Y*.254*size,X*.161,Z*.161,.011,C.EDGE,0,TAU,13,4)
		m.ball(at+Y*.272*size+Z*.151,Vector3(.021,.056,.012),C.PEARL,6,4)

# Hung outside the rail, clamped to the post whose foot is given.
func _flowers(m: C, post: Vector3, index: int) -> void:
	m.cast(_boxes["FlowerBox%d" % (index%3)],Transform3D(Basis.IDENTITY,post))

func _trusses(m: C) -> void:
	# The glass stops at the ridge lantern. The eastern half of each
	# truss is open against the crater sky. The two shutters hang below.
	var bays := [-8.17,-4.0,0.0,4.75,10.534]
	var u := X*12.63
	var v := Y*5.588
	for i in bays.size():
		var at := Vector3(0,6.432,bays[i])
		m.hoop(at,u,v,.166,C.BRONZE,0,PI,40)
		m.hoop(at,u*.971,v*.916,.072,C.GOLD,0,PI,40)
		for j in 32:
			var t := PI*j/32
			var delta := u*cos(t)+v*sin(t)
			var angle := t+PI/32
			var end := u*.971*cos(angle)+v*.916*sin(angle)
			m.beam(at+delta,at+end,.071,C.GREEN)
		if i==bays.size()-1:
			continue
		var dz: float = bays[i+1]-bays[i]
		var n := 10 if m.low else 16
		for j in n:
			var a := PI*.521+PI*.479*j/n
			var b := PI*.521+PI*.479*(j+1)/n
			var p := at+u*cos(a)+v*sin(a)
			var q := at+u*cos(b)+v*sin(b)
			var dye: Color = PALETTES[(i+j)%PALETTES.size()]
			var center := (p+q+Z*dz)*.5
			var tint := Color(dye.darkened(.182),.742)
			m.tri(p,q,center,tint)
			m.tri(p,p+Z*dz,center,dye)
			m.tri(q,q+Z*dz,center,dye)
			m.tri(p+Z*dz,q+Z*dz,center,tint)
			m.beam(p,p+Z*dz,.083,C.INK)
			m.beam(p+Z*dz*.5,q+Z*dz*.5,.062,C.BRONZE)
			if not m.low:
				m.beam(p,q+Z*dz,.039,C.BRONZE)
				m.beam(q,p+Z*dz,.039,C.BRONZE)
		for x: float in [-12.63,12.63]:
			var p := at+X*x
			m.beam(p,p+Z*dz,.346,C.GREEN,.356)
			m.beam(p-Y*.169,p-Y*.169+Z*dz,.36,C.EDGE,.051)
			m.beam(p+Y*.154,p+Y*.154+Z*dz,.36,C.GOLD,.051)
	for x: float in [-12.63,12.63]:
		for z: float in [-5.726,-4.04,.04]:
			# The northern pair stands a step out, clear of the rail beside it.
			_pillar(m,Vector3(x+signf(x)*(.18 if z<-5.0 else 0.0),0,z),6.39)
		var end := Vector3(x,6.319,10.534)
		m.beam(Vector3(signf(x)*9.287,4.734,10.931),end,.32,C.BRONZE)
		m.beam(Vector3(signf(x)*9.287,6.32,10.931),end,.32,C.GREEN)
		m.rod(Vector3(x,6.327,-8.17),Vector3(x,6.327,10.534),.132,C.COPPER,12)
		for j in 7:
			var p := Vector3(x,6.327,-7.54+j*2.863)
			m.disc(p,.209,.122,C.GOLD,12,Z)
		# Two recessed vault heaters under the eaves, above climb height.
		for z: float in [-1.98,2.342,7.52]:
			var p := Vector3(x*.653,9.975,z)
			m.rod(p-Y*2.974,p+Y*.782,.032,C.BRONZE,7)
			m.disc(p-Y*2.975,.355,.155,C.GREEN,12)
			m.disc(p-Y*3.065,.384,.062,C.GOLD,12)
			m.ball(p-Y*3.114,Vector3(.299,.191,.299),C.PEARL,10,6)
			m.glow(p-Y*3.236,X*.833,Y*.775,C.AMBER,.182)
	# East-side pendant cables attach to a light stringer across open air.
	m.rod(Vector3(8.247,10.658,-8.17),Vector3(8.247,10.658,10.534),.074,C.BRONZE,9)

func _wheel_house(m: C) -> void:
	# The wheel supplied by the host turns in XY at (0,4,-14). The entire
	# 4.1 m sweep stays open. The bearing and props sit behind its rear face.
	var hub := Vector3(0,4,-14)
	m.rod(hub-Z*3.166,hub+Z*.427,.639,C.BLUE,24)
	m.disc(hub-Z*.621,.997,.141,C.COPPER,28,Z)
	m.disc(hub-Z*.727,1.106,.089,C.GOLD,28,Z)
	for side: int in [-1,1]:
		var foot := Vector3(3.161*side,-2.64,-15.365)
		m.rod(foot,hub-Z*1.365,.401,C.GREEN,12)
		m.rod(foot+X*.188*side,hub-Z*1.365+X*.188*side,.105,C.BRONZE,9)
		m.rod(foot,Vector3(3.827*side,2.62,-14.927),.228,C.COPPER,10)
		var pillar := Vector3(3.139*side,0,-10.644)
		_pier(m,pillar,4.736,side)
		m.disc(pillar+Y*4.742,.353,.24,C.GOLD,14)
		m.disc(pillar+Y*4.914,.241,.149,C.BRONZE,12)
		# Hot oil lines link the outboard pedestals to the press court.
		m.rod(pillar-Y*.365,pillar-Y*.365-Z*2.02,.158,C.COPPER,10)
	var center := Vector3(0,4.791,-10.748)
	m.hoop(center,X*3.156,Y*2.863,.239,C.GREEN,0,PI,32)
	m.hoop(center+Z*.224,X*3.067,Y*2.784,.045,C.GOLD,0,PI,32)
	m.hoop(center+Z*.207,X*3.261,Y*2.939,.037,C.EDGE,0,PI,32)
	for j in 15:
		var a := PI*(j+.5)/15
		var p := center+Vector3(3.158*cos(a),2.868*sin(a),.238)
		m.disc(p,.061,.06,C.GOLD,8,Z)
	m.box(Vector3(0,-.517,-10.573),Vector3(6.718,1.026,1.153),C.ROCK)
	m.box(Vector3(0,-.164,-11.154),Vector3(6.821,.177,.125),C.BRONZE)

# One arch pier beside the forward door. The column stands clear on its own
# square pedestal. A lower panelled wall, set back, fills the bay between the
# pedestal and the door casing. The quay rail turns at
# a lamp post and ends square on the pedestal's front.
func _pier(m: C, at: Vector3, h: float, side: int) -> void:
	var top := .96
	m.box(at-Y*.42,Vector3(.70,.86,.70),C.ROCK)
	m.box(at+Y*.07,Vector3(.74,.14,.74),C.GREEN)
	m.box(at+Y*.158,Vector3(.71,.036,.71),C.GOLD)
	m.box(at+Y*.53,Vector3(.64,.71,.64),C.GREEN)
	m.box(at+Y*.895,Vector3(.70,.045,.70),C.BRONZE)
	m.box(at+Y*.939,Vector3(.76,.045,.76),C.GOLD)
	# A raised frame with a small sun on each face the visitor can see.
	for face: Vector3 in [Z,X,-X]:
		var u := Y.cross(face)
		var p := at+face*.322+Y*.53
		for s: int in [-1,1]:
			m.box(p+Y*s*.255,(u.abs()*.46+Y*.026+face.abs()*.022),C.GOLD)
			m.box(p+u*s*.217,(u.abs()*.026+Y*.51+face.abs()*.022),C.GOLD)
		m.disc(p,.105,.03,C.BRONZE,18,face)
		m.disc(p,.078,.044,C.EDGE,18,face)
	var foot := at+Y*top
	var rise := h-top
	m.turn(foot,[Vector2(.27,0),Vector2(.27,.05),Vector2(.235,.075),Vector2(.215,.125),
		Vector2(.235,.15),Vector2(.20,.19),Vector2(.178,.215),Vector2(.153,rise-.422),
		Vector2(.226,rise-.294),Vector2(.248,rise-.174),Vector2(.304,rise-.112),
		Vector2(.304,rise),Vector2(0,rise)],
		[C.GOLD,C.EDGE,C.BRONZE,C.GOLD,C.EDGE,C.BRONZE,C.GREEN,C.GOLD,C.COPPER,C.EDGE,C.BRONZE,C.GOLD],18)
	if not m.low:
		for j in 8:
			var ray := X.rotated(Y,j*TAU/8)
			m.rod(foot+ray*.172+Y*.23,foot+ray*.153+Y*(rise-.443),.016,C.TEAL,6)
	# The bay: from just inside the pedestal to behind the casing's stepped side.
	var near := 1.60
	var far := at.x*side-.31
	var wall := Vector3((near+far)*.5*side,0,at.z-.10)
	var wide := far-near
	m.box(wall+Y*.06,Vector3(wide,.12,.44),C.INK)
	m.box(wall+Y*.40,Vector3(wide,.62,.34),C.GREEN)
	m.box(wall+Y*.725,Vector3(wide,.04,.40),C.BRONZE)
	m.box(wall+Y*.765,Vector3(wide,.045,.46),C.GOLD)
	for s: int in [-1,1]:
		m.box(wall+Z*.176+Y*(.415+s*.225),Vector3(wide-.16,.024,.022),C.GOLD)
	for j in 5:
		var x := wall+X*((j-2)*(wide-.30)/4.0)+Z*.178
		m.rod(x+Y*.215,x+Y*.615,.020,C.BRONZE,8)
	# The rail's last turn, from the corner of the paving to the pedestal.
	var corner := Vector3(3.313*side,0,-10.043)
	_rails(m,corner,Vector3(corner.x,0,at.z+.33),C.GREEN)
	if side<0:
		# To the east the quay rail starts with a lamp post of its own.
		_post(m,corner,C.GREEN,true)

func _founders_court(m: C) -> void:
	# The west service arcade follows the outside of the two clipped
	# corners. Its rail and furnace windows face the return behind the ram.
	var path := [Vector3(-17.63,0,-11.46),Vector3(-17.63,0,-16.99),
		Vector3(-15.78,0,-20.15),Vector3(-12.611,0,-22.15),Vector3(-7.93,0,-22.15)]
	for i in range(1,path.size()):
		var a: Vector3 = path[i-1]
		var b: Vector3 = path[i]
		var u := a.direction_to(b)
		var width := a.distance_to(b)
		m.frame = Transform3D(Basis(u,Y,u.cross(Y)),(a+b)*.5)
		# The structural core steps back above the deck, behind deep windows.
		m.box(Vector3(0,-1.49,-.487),Vector3(width+.142,2.91,.966),C.ROCK)
		m.box(Vector3(0,4.185,-.64),Vector3(width+.142,8.44,.66),C.ROCK)
		m.cast(_court["CourtBay%d" % (i-1)])
		_pillar(m,Vector3(width*.5,0,.143),7.32)
		for k in PLANTED[i-1].size():
			_flowers(m,Vector3(PLANTED[i-1][k],3.81,.74),i+k)
		m.glow(Vector3(0,1.773,.386),X*1.717,Y*1.941,C.HOT,.153)
		_canal_face(m,width,i==1,i==path.size()-1)
	m.frame = Transform3D.IDENTITY

# The canal side of the arcade wall was 11 m of bare rock. It now reads as
# a warm brick palazzo: rusticated plinth, ivory pilasters, two tiers of
# arched lit and stained-glass windows, string courses and a modillion
# cornice with a band of glass roundels, all under a pitched terracotta
# roof that also caps the room side. Quoined return piers close the two
# open ends. Everything stays outside the paving (local z <= 0).
func _canal_face(m: C, width: float, first: bool, last: bool) -> void:
	var front := m.frame
	var half := width*.5+.071
	const TOP := 8.405
	const BACK := -.97
	m.frame = front*Transform3D(Basis(Y,PI),Vector3(0,0,BACK))
	m.box(Vector3(0,-.5,.065),Vector3(half*2,2.8,.13),C.STONE)
	for j in 4:
		m.box(Vector3(0,-1.55+j*.62,.135),Vector3(half*2,.045,.014),C.INK)
	m.box(Vector3(0,4.4,.035),Vector3(half*2,7.0,.07),C.BRICK)
	var bays := maxi(1,roundi(width/2.6))
	var bay := half*2/bays
	for k in bays+1:
		var x := -half+k*bay
		m.box(Vector3(x,4.4,.09),Vector3(.38,7.0,.18),C.IVORY)
		m.box(Vector3(x,1.0,.11),Vector3(.5,.16,.22),C.GOLD)
		m.box(Vector3(x,7.76,.12),Vector3(.52,.18,.24),C.GOLD)
	for k in bays:
		var x := -half+(k+.5)*bay
		var span := minf(.88,bay*.5-.36)
		_window(m,Vector3(x,1.25,.08),span,1.45,C.WARM)
		_window(m,Vector3(x,4.62,.08),span*.92,1.38,[C.ROSE,C.INDIGO,C.HONEY][k%3])
	for y: float in [.9,4.2,7.92]:
		m.box(Vector3(0,y,.13),Vector3(half*2+.04,.3,.26),C.OXIDE)
		m.box(Vector3(0,y+.165,.15),Vector3(half*2+.06,.05,.3),C.GOLD)
	# Modillion cornice with stained-glass roundels in the frieze.
	var corbels := maxi(2,roundi(half*2/.42))
	for k in corbels+1:
		var x := -half+k*(half*2/corbels)
		m.box(Vector3(x,8.2,.2),Vector3(.1,.13,.4),C.GOLD)
		if k<corbels and k%2==0:
			m.disc(Vector3(x+half/corbels,8.17,.075),.07,.03,[C.ROSE,C.HONEY,C.INDIGO][(k>>1)%3],10,Z)
	m.box(Vector3(0,TOP-.08,.28),Vector3(half*2+.12,.16,.56),C.IVORY)
	# Pitched terracotta roof over the full wall, in the wall's own frame.
	m.frame = front
	var ridge := TOP+.95
	var eave_in := .42
	var eave_out := BACK-.62
	var mid := BACK*.5
	m.quad(Vector3(-half,TOP,eave_in),Vector3(half,TOP,eave_in),Vector3(half,ridge,mid),Vector3(-half,ridge,mid),C.BRICK)
	m.quad(Vector3(half,TOP,eave_out),Vector3(-half,TOP,eave_out),Vector3(-half,ridge,mid),Vector3(half,ridge,mid),C.BRICK)
	m.quad(Vector3(-half,TOP,0),Vector3(half,TOP,0),Vector3(half,TOP,eave_in),Vector3(-half,TOP,eave_in),C.ROCK)
	m.quad(Vector3(half,TOP,BACK),Vector3(-half,TOP,BACK),Vector3(-half,TOP,eave_out),Vector3(half,TOP,eave_out),C.ROCK)
	var ribs := maxi(3,roundi(half*2/.36))
	for k in ribs+1:
		var x := -half+k*(half*2/ribs)
		m.rod(Vector3(x,TOP+.02,eave_in),Vector3(x,ridge+.02,mid),.05,C.COPPER,6)
		m.rod(Vector3(x,TOP+.02,eave_out),Vector3(x,ridge+.02,mid),.05,C.COPPER,6)
	m.rod(Vector3(-half,ridge+.03,mid),Vector3(half,ridge+.03,mid),.085,C.OXIDE,8)
	for z: float in [eave_in,eave_out]:
		m.rod(Vector3(-half,TOP-.03,z),Vector3(half,TOP-.03,z),.06,C.BRONZE,8)
	# Gables and quoined return piers at the two free ends.
	for end: int in ([-1] if first else [])+([1] if last else []):
		var x := end*half
		var low_in := Vector3(x,TOP,eave_in)
		var low_out := Vector3(x,TOP,eave_out)
		var peak := Vector3(x,ridge,mid)
		m.tri(low_in,low_out,peak,C.BRICK)
		m.tri(low_out,low_in,peak,C.BRICK)
		m.box(Vector3(x+end*.24,3.3,-.547),Vector3(.62,10.4,1.09),C.STONE)
		for j in 13:
			var y := -1.7+j*.8
			var long := j%2==0
			m.box(Vector3(x+end*(.36 if long else .26),y,-.588),
				Vector3(.44 if long else .24,.3,1.17),C.IVORY)
		m.box(Vector3(x+end*.24,TOP+.08,-.618),Vector3(.74,.16,1.23),C.GOLD)
		m.rod(Vector3(x+end*.24,TOP+.16,-.618),Vector3(x+end*.24,TOP+.9,-.618),.07,C.BRONZE,8,.03)
		m.ball(Vector3(x+end*.24,TOP+1.0,-.618),Vector3.ONE*.14,C.GOLD,10,6)
