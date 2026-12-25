extends "res://game/scale/maps/express/ironwork.gd"
## A real valley under the viaduct. Sloping ridges sit in front of the
## aurora, so the skyline has parallax from the outer bend of Summit Run.
const RANGE = preload("res://assets/props/rebuild/express_alps.glb")
const BLUFF := Color("1c3056")
const GLACIER := Color("577cbd")
const MOONLIT := Color("c1dafe")
const RIDGE := Color("263e68")
const WATER := Color("1a3251")

func surround(root: Node3D) -> void:
	panel(Vector3(0,-11.7,0),Vector3.RIGHT*66,Vector3.FORWARD*66,WATER,FAR)
	bake(root,"ValleyLake")
	mount(root,RANGE,"AiguilleRange",Vector3.ZERO)
	_viaduct()
	bake(root,"AlpineCrossing")
	var homes := _village()
	bake(root,"StarlitValley")
	_settle(root,homes)
	frame = Transform3D(Basis(Vector3.UP,PI),Vector3(27.09,-0.51,19.55))
	_chalet()
	bake(root,"MountainStation",true)
	light_lanterns(root)
	_conifers(root)
	bake(root,"PineCrags")

func _viaduct() -> void:
	# Twelve masonry bays rise beyond the train, with deep arch openings.
	# A course of smaller voussoirs picks out each span under the deck.
	for i in range(-6,6):
		var west := Vector3(i*6.14,9.73+0.13*i,-34.8+0.42*i*i)
		var east := Vector3((i+1)*6.14,9.73+0.13*(i+1),-34.8+0.42*(i+1)*(i+1))
		var x := east-west
		x.y = 0
		var w := x.length()
		x = x.normalized()
		frame = Transform3D(Basis(x,Vector3.UP,x.cross(Vector3.UP)),west)
		box(Vector3(0,-12.05,0),Vector3(1.84,22.5,2.19),Color("374158"),FAR)
		for y: float in [-0.98,-4.92,-8.37]:
			box(Vector3(0,y,0),Vector3(2.05,0.27,2.35),Color("61596d"),FAR)
		beam(Vector3(-0.025,-0.28,0),Vector3(w+0.025,-0.15,0),0.57,2.31,Color("3d435a"),FAR)
		for side: float in [-1.0,1.0]:
			beam(Vector3(-0.015,0.111,side*1.073),Vector3(w+0.015,0.241,side*1.073),
					0.17,0.23,Color("64738d"),FAR)
			beam(Vector3(-0.021,0.239,side*1.089),Vector3(w+0.021,0.369,side*1.089),
					0.08,0.26,Color("8b98ae"),FAR)
		var spring := Vector3(w*0.5,-5.67,0)
		var radius := w*0.5-0.69
		arc(spring,Vector3.RIGHT*radius,Vector3.UP*4.68,0,PI,18,0.64,2.11,Color("4d4c64"),FAR)
		var stone := [Color("776275"),Color("876e7a"),Color("62566c")]
		for j in 15:
			var a := PI*(j+0.025)/15.0
			var b := PI*(j+0.975)/15.0
			arc(spring+Vector3.BACK*1.12,Vector3.RIGHT*radius,Vector3.UP*4.68,a,b,
					2,0.47,0.137,stone[(j+i+18)%stone.size()],FAR)
			for side: float in [-1.0,1.0]:
				var p := spring+Vector3(radius*cos(a),4.68*sin(a),side*1.035)
				var q := spring+Vector3(radius*cos(b),4.68*sin(b),side*1.035)
				var left := Vector3(p.x,-0.384+0.13*p.x/w,p.z)
				var right := Vector3(q.x,-0.384+0.13*q.x/w,q.z)
				face(p,left,right,q,Color("41475c") if j%3 else Color("3c4359"),FAR)
		var lamp := Vector3(w*0.18,0.3,1.09)
		box(lamp+Vector3.UP*0.62,Vector3(0.11,1.24,0.11),INK,FAR)
		drum(lamp+Vector3.UP*1.38,0.17,0.32,LAMP,GLOW,8,0.115)
	frame = Transform3D.IDENTITY

# Trees and houses go out in sectors, so a view draws only what it faces.
static func _sectors(places: Array) -> Array:
	var sectors := [[],[],[],[]]
	for at: Transform3D in places:
		sectors[wrapi(floori(atan2(at.origin.z,at.origin.x)/(PI*0.5)+0.5),0,4)].append(at)
	return sectors

func _settle(root: Node3D, homes: Dictionary) -> void:
	var kit := meshes(KIT)
	var split := {}
	for home: String in homes:
		split[home] = _sectors(homes[home])
	for i in 4:
		for home: String in split:
			for at: Transform3D in split[home][i]:
				stamp(kit[home],at)
		bake(root,"Village%d" % i,true).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _village() -> Dictionary:
	var homes := {"ValleyLodge":[],"ValleyCabin":[],"ValleyChapel":[]}
	var clusters := 26 if low else 48
	for i in clusters:
		var a := TAU*float(i)/float(clusters)+0.173
		var p := Vector3(cos(a),0,sin(a))*(43.0+4.11*cos(11*a))
		var height := -3.7+6.2*sin(6*a)+3.12*cos(11*a)
		frame = Transform3D(Basis(Vector3.UP,-a-PI*0.5),p+Vector3.UP*height)
		var w := 1.6+0.46*sin(13*a)
		# Dark terraces descend to the lake rather than floating above it.
		box(Vector3(0,-7.5,-2.1),Vector3(w*3.74,14.22,6.3),BLUFF,FAR)
		box(Vector3(0,-0.43,-2.1),Vector3(w*3.76,0.19,6.44),GLACIER,FAR)
		var home := "ValleyChapel" if i%5 == 1 else ("ValleyLodge" if i%2 == 0 else "ValleyCabin")
		var size: float = w*{"ValleyLodge":0.68,"ValleyCabin":0.8,"ValleyChapel":0.72}[home]
		homes[home].append(frame*Transform3D(Basis.from_scale(Vector3.ONE*size),Vector3(0,-0.36,-1.0)))
		for k in 4:
			var reflection := Vector3(sin(float(k))*0.31,-11.671-height,2.52+k*1.164)
			line(reflection,reflection+Vector3.RIGHT*(1.34-k*0.199),0.35,Color("8c6354"),FAR)
	frame = Transform3D.IDENTITY
	return homes

func _chalet() -> void:
	# Warm clapboard station beyond the last balustrade. The summit launch
	# remains on the open approach, with sightlines around both sides.
	box(Vector3(0,-5,0),Vector3(10.46,9.91,5.91),RIDGE)
	box(Vector3(0,-0.053,0),Vector3(10.51,0.278,6.23),MOONLIT)
	stamp(meshes(KIT)["SummitHalt"])
	for x: float in [-3.2,-0.95,0.95,3.2]:
		lantern(Vector3(x,2.37,2.55))
	for x: float in [-2.36,0.0,2.36]:
		bouquet(Vector3(x,3.24,3.02),x)
	_gable_ironwork()

func _gable_ironwork() -> void:
	# The siding parapets' valance continues under both bargeboards, so the
	# bridge and the gable match.
	for k: float in [-1.0,1.0]:
		var down := Vector3(-k*0.5672,-0.8235,0)
		var up := Vector3(-k*0.8235,0.5672,0)
		var edge := Vector3(k*4.922,4.15,2.62)+down*0.235
		filigree(edge+up*0.6,edge+up*5.815,Vector3.DOWN*0.32,9,HONEY,true)
	var apex := Vector3(0,7.255-0.32,2.62)
	drum(apex+Vector3.DOWN*0.12,0.06,0.24,HONEY,METAL,8,0.0,Basis(Vector3.RIGHT,PI))
	drum(Vector3(0,8.14,2.62),0.06,0.42,HONEY,METAL,8,0.0)
	drum(Vector3(0,7.95,2.62),0.09,0.06,BRASS,METAL,8)
	crest(Vector3(0,6.62,1.9),0.18)

func _conifers(root: Node3D) -> void:
	var places := []
	var count := 38 if low else 81
	for j in count:
		var a := TAU*j/float(count)+0.08
		var r := 32.0+4.2*sin(a*17.0)
		var p := Vector3(cos(a)*r,-5.764+3.072*cos(a*8.0),sin(a)*r)
		if p.x > 15 and p.z > -13:
			continue
		places.append(_fir(p,4.847+1.743*sin(23*a),j))
	for k: float in [-1.0,1.0]:
		for j in 6:
			var p := Vector3(27.09+k*(5.3+j*1.1),-1.62,19.15+3.24*cos(j*2.0))
			places.append(_fir(p,5.7+1.32*sin(5.0*j),j))
	for j in 11:
		places.append(_fir(Vector3(35.8+sin(j*3.4),-3.5,j*2.19-8.31),6.87+2.41*cos(float(j)),j))
	var spruce := fused(meshes(KIT)["ValleyPine"])
	var sectors := _sectors(places)
	for i in 4:
		repeat(root,"ValleyPines%d" % i,spruce,sectors[i])

# A 4 m spruce scaled to the given height on its own dark crag.
func _fir(at: Vector3, h: float, turn: int) -> Transform3D:
	drum(at-Vector3.UP*5.6,h*0.213,11.46,BLUFF,FAR,6,h*0.154)
	return Transform3D(Basis(Vector3.UP,turn*2.4).scaled(Vector3.ONE*(h/4.0)),at)
