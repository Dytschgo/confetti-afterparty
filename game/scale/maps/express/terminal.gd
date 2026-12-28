extends "res://game/scale/maps/express/ironwork.gd"
## Open-sided iron and glass hall with a transverse arcade in each direction.
## Walls are built outside the walking contour. Local +Z faces the traveller.
const KIOSK = preload("res://assets/props/rebuild/express_kiosk.glb")
const MOTORCAR = preload("res://assets/props/rebuild/express_motorcar.glb")
const FITTINGS = preload("res://assets/props/rebuild/express_concourse_kit.glb")
const FREIGHT = preload("res://assets/props/rebuild/express_freight.glb")
const Plan = preload("res://game/campaign/hall_plan.gd")
## Platform signals: beside the north track, and on each side deck.
const SIGNALS := [Vector3(-11.75,-0.05,-12.35),Vector3(7.62,-0.05,-12.75)]
const MIDNIGHT := 1439.0
const ROOF := 7.2
const SPAN := 12.4
const RISE := 5.75
const DUSK := Color("253150")
const FROST := Color("75afe2")
const BRONZE := Color("9e592e")
var _panels: Array = []
var _swags: Array = []
var _benches: Array = []
var _baskets: Array = []
var _pendants: Array = []
## Read by the deliveries: side tracks (west, east), clock hands, board, lamps.
var sidings: Array[Transform3D] = []
var minute_hand: Node3D
var hour_hand: Node3D
var board: Label3D
var stops: Array[Node3D] = []
var clears: Array[Node3D] = []

func build(root: Node3D, linework: PackedVector2Array) -> void:
	_paving()
	bake(root,"RoseOfTheWinds")
	# Work in short visible sections. The east tail has no enclosing roof.
	for i in linework.size():
		var a := linework[i]
		var b := linework[(i+1)%linework.size()]
		if a.y == b.y and absf(a.y) > 10.0:
			continue
		var direction := Vector3(b.x-a.x,0,b.y-a.y)
		var x := direction.normalized()
		frame = Transform3D(Basis(x,Vector3.UP,x.cross(Vector3.UP)),Vector3(a.x,0,a.y))
		_fence(0.0,direction.length(),i >= 7 and i <= 15)
		if i == 1 or i == 17 or i == 19 or i == 29:
			_banquette_window(direction.length())
		if i == 6 or i == 24:
			_siding(root,direction.length(),i == 6)
		if i == 6:
			bake(root,"HeadHouse")
		if i == 16:
			bake(root,"SummitViaduct")
	bake(root,"ClockGarden")
	_ends(root)
	_motorcar_apron(root)
	bake(root,"Concourses")
	_tracks()
	bake(root,"PermanentWay")
	_roof()
	bake(root,"GlassBarrel")
	_crossing(root)
	bake(root,"Transept")
	_gallery()
	bake(root,"WinterSalon")
	_clock(root)
	bake(root,"MidnightClock")
	_pass(root)
	bake(root,"SnowArch")
	var kit := meshes(FITTINGS)
	repeat(root,"BrassBalustrades",kit["BalustradePanel"],_panels)
	repeat(root,"AlpineGarlands",kit["FlowerGarland"],_swags)
	repeat(root,"StationBenches",kit["DecoBench"],_benches)
	repeat(root,"FlowerBaskets",kit["FlowerBasket"],_baskets)
	repeat(root,"PorterLamps",fused(meshes(KIT)["PorterPendant"]),_pendants)
	light_lanterns(root)

func _paving() -> void:
	var rosette := Vector3(0,-0.004,-0.5)
	for radius: float in [1.04,1.23,3.04,3.2,3.72]:
		ring(rosette,radius,radius,0.059 if radius == 3.2 else 0.027,HONEY,METAL,72)
	for i in 32:
		var a := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/32.0)
		var b := a.cross(Vector3.UP)
		var r := 2.94 if i%4 == 0 else 2.11
		if i%2 == 0:
			tri(rosette+a*0.16,rosette+a*1.13+b*0.17,rosette+a*r,HONEY,METAL)
			tri(rosette+a*0.16,rosette+a*r,rosette+a*1.13-b*0.17,BRONZE,METAL)
		line(rosette+a*3.31,rosette+a*(3.64 if i%2 == 0 else 3.48),0.051,BRASS)
	for x: float in [-18.45,18.5]:
		var at := Vector3(x,-0.003,-0.5)
		ring(at,3.15,3.78,0.078,BRASS)
		ring(at,3.29,3.92,0.031,HONEY)
	for k: float in [-1.0,1.0]:
		for z: float in [-2.22,-2.07,1.07,1.22]:
			line(Vector3(k*3.42,-0.004,z),Vector3(k*14.9,-0.004,z),0.036,BRASS)
		for x: float in [4.4,4.55]:
			line(Vector3(k*x,-0.004,-9.85),Vector3(k*x,-0.004,9.86),0.039,BRASS)
		# A continuous collector bay beside the station, out of the first view.
		var center := Vector3(Plan.EXPRESS_PARK.x,-0.001,Plan.EXPRESS_PARK.y)
		line(center+Vector3(k*0.86,0,-1.34),center+Vector3(k*0.86,0,1.34),0.049,MINT,GLOW)
		line(center+Vector3(-0.86,0,k*1.34),center+Vector3(0.86,0,k*1.34),0.049,MINT,GLOW)
	for ahead: float in [1.62,2.05]:
		for k: float in [-1.0,1.0]:
			var tip := Vector3(Plan.EXPRESS_PARK.x,-0.002,Plan.EXPRESS_PARK.y-ahead)
			line(tip+Vector3(0,0,-0.18),tip+Vector3(k*0.48,0,0.13),0.105,LAMP,GLOW)
	# The brass curves lead to the launch pad even in reduced motion.
	var route := PackedVector3Array([Vector3(13.1,0,0.35),Vector3(15,0,1.97),Vector3(18.5,0,3.64),
		Vector3(21.6,0,5.72),Vector3(24.58,0,8.52),Vector3(27,0,10.06)])
	for i in range(1,route.size()):
		var a := route[i-1]
		var b := route[i]
		var x := (b-a).normalized()
		var z := x.cross(Vector3.UP)
		for side: float in [-1.0,1.0]:
			var edge := z*side
			line(a+edge*0.94,b+edge*0.94,0.062,BRASS)
			var spot := a.lerp(b,0.47)+edge*0.82
			drum(spot-Vector3.UP*0.016,0.083,0.031,AMBER,GLOW,8)
			line(a.lerp(b,0.6)+edge*0.3,a.lerp(b,0.6)+x*0.26,0.087,HONEY)

func _fence(left: float, right: float, viaduct := false) -> void:
	var span := right-left
	var n := maxi(1,ceili(span/2.12))
	var step := span/float(n)
	var center := (left+right)*0.5
	box(Vector3(center,-0.38,-0.04),Vector3(span+0.045,0.73,0.39),DUSK)
	box(Vector3(center,0.057,-0.045),Vector3(span+0.035,0.145,0.29),JADE,METAL)
	box(Vector3(center,1.04,0),Vector3(span+0.024,0.055,0.081),BRASS,METAL)
	line(Vector3(left,-0.003,0.31),Vector3(right,-0.003,0.31),0.05,HONEY)
	for j in n:
		var x := left+j*step
		box(Vector3(x,0.56,0),Vector3(0.14,1.14,0.14),PINE,METAL)
		box(Vector3(x,1.1,0),Vector3(0.19,0.08,0.19),HONEY,METAL)
		if viaduct or j%2 == 0:
			lantern(Vector3(x,1.14,0),0.92)
		# Two cast panels fill the clear span between neighbouring posts.
		var width := (step-0.14)*0.5
		for k in 2:
			_panels.append(frame*Transform3D(Basis.from_scale(Vector3(width,1,1)),
					Vector3(x+0.07+width*(k+0.5),0,0)))
		if j%2 == 1:
			_swags.append(frame*Transform3D(Basis.from_scale(Vector3(step*0.5,1,1)),
					Vector3(x+step*0.5,1.02,0.105)))
		if viaduct:
			box(Vector3(x,-5,-0.06),Vector3(0.5,10,0.53),DUSK)
			arc(Vector3(x+step*0.5,-3.6,-0.07),Vector3.RIGHT*step*0.5,Vector3.UP*2.8,0,PI,8,0.28,0.36,BLUE)
			box(Vector3(x+step*0.47,0.145,-0.108),Vector3(step*0.72,0.087,0.10),ICE)

# A scrolled bracket holds one trailing alpine basket clear of its column.
func _basket(pillar_at: Vector3, reach: float) -> void:
	var hook := pillar_at+Vector3.BACK*reach
	beam(pillar_at,hook,0.045,0.045,BRASS)
	beam(pillar_at-Vector3.UP*0.32,pillar_at.lerp(hook,0.72),0.033,0.033,BRASS)
	_baskets.append(frame*Transform3D(Basis.IDENTITY,hook))

func _banquette_window(length: float) -> void:
	# The central portals remain open to the two side halls between these bays.
	var count := 3
	var w := length/float(count)
	for j in count:
		var x := w*(j+0.5)
		var a := Vector3(x,4.7,-0.11)
		panel(a,Vector3.RIGHT*w*0.5,Vector3.UP*3.38,FROST,GLASS)
		box(Vector3(w*j,3.54,-0.12),Vector3(0.108,7.1,0.12),PINE,METAL)
		arc(a,Vector3.RIGHT*(w*0.5-0.06),Vector3.UP*1.82,0,PI,9,0.096,0.11,BRASS)
		box(a-Vector3.UP*1.61,Vector3(0.052,3.22,0.07),BRASS,METAL)
		if not low:
			for i in range(1,4):
				var theta := PI*i*0.25
				beam(a,a+Vector3(cos(theta)*(w*0.5-0.06),sin(theta)*1.82,0),0.046,0.048,BRASS)
	for h: float in [1.22,4.7,6.74]:
		box(Vector3(length*0.5,h,-0.11),Vector3(length,0.13,0.15),PINE,METAL)

func _siding(root: Node3D, length: float, east: bool) -> void:
	# A short elevated railway beyond each headhouse rail, seen broadside
	# down the transept. The east end stops short of the Summit Run turn.
	var track := Vector3(length*0.5+(-1.80 if east else 1.25),2.03,-4.44)
	var k := 0.76
	var half_pitch := 5.15*k
	var title := "Velvet" if east else "Junction"
	sidings.append(frame*Transform3D(Basis.IDENTITY,track))
	var offset := Vector3.RIGHT*half_pitch if east else Vector3.LEFT*half_pitch
	var engine := mount(root,ENGINE,title+"Engine",track+offset,k)
	if east:
		engine.rotate_object_local(Vector3.UP,PI)
	mount(root,COACH,title+"Pullman",track-offset,k)
	box(track-Vector3.UP*0.493,Vector3(16.42,0.647,2.68),DUSK)
	box(track-Vector3.UP*0.194,Vector3(16.56,0.124,2.85),JADE,METAL)
	box(track+Vector3(0,-0.204,1.439),Vector3(16.56,0.064,0.059),HONEY,METAL)
	for s: float in [-1.0,1.0]:
		box(track+Vector3(0,-0.071,s*0.76),Vector3(16.4,0.138,0.107),BRASS,METAL)
	for i in range(-2,3):
		var foot := track+Vector3(i*4.0,-6.19,0)
		box(foot,Vector3(0.772,11.0,2.11),DUSK)
		if i < 2:
			arc(foot+Vector3(2,3.52,0),Vector3.RIGHT*1.74,Vector3.UP*1.79,0,PI,9,0.42,2.01,BLUE)
		if i%2 == 0:
			lantern(foot+Vector3(0,6.03,1.182),1.38)
	# The line runs north into its own tunnel, where the trains come from.
	var mouth := -1.0 if east else 1.0
	var reach := 9.5 if east else 10.35
	var middle := track+Vector3(mouth*(8.15+reach)*0.5,0,0)
	var gap := reach-8.15
	box(middle-Vector3.UP*0.493,Vector3(gap,0.647,2.68),DUSK)
	box(middle-Vector3.UP*0.194,Vector3(gap,0.124,2.85),JADE,METAL)
	box(middle+Vector3(0,-0.204,1.439),Vector3(gap,0.064,0.059),HONEY,METAL)
	for s: float in [-1.0,1.0]:
		box(middle+Vector3(0,-0.071,s*0.76),Vector3(gap,0.138,0.107),BRASS,METAL)
	_siding_ends(track,mouth)
	_signal(root,frame*Transform3D(Basis.from_scale(Vector3.ONE*0.62),track+Vector3(mouth*8.45,-0.1,1.72)))
	if not low:
		_pool(root,track+Vector3(1.2,3.5,3.28),7.5,2.45)

func _siding_ends(track: Vector3, mouth: float) -> void:
	# Masonry abutments, buffer stops and the same cast-iron valance as the
	# chalet bargeboards, all inside the deck so the Summit Run stays clear.
	var top := 0.40
	var drop := Vector3.DOWN*0.42
	for s: float in [-1.0,1.0]:
		var end := track+Vector3(s*7.995,0,0)
		box(end+Vector3.DOWN*6.19,Vector3(0.80,11.0,2.86),DUSK)
		for h: float in [-9.2,-6.4,-3.6]:
			box(end+Vector3.UP*h,Vector3(0.81,0.14,2.92),PINE,METAL)
		box(end+Vector3.DOWN*0.95,Vector3(0.81,0.18,2.96),BRASS,METAL)
		crest(end+Vector3(0,-2.1,1.44),0.14)
		if s == mouth:
			continue
		var stop := track+Vector3(s*8.2,0,0)
		box(stop+Vector3.UP*0.36,Vector3(0.14,0.3,1.8),RUBY,METAL)
		box(stop+Vector3.UP*0.515,Vector3(0.16,0.03,1.86),HONEY,METAL)
		for z: float in [-0.62,0.62]:
			box(stop+Vector3(0,0.07,z),Vector3(0.12,0.42,0.12),PINE,METAL)
			var buffer := track+Vector3(s*8.02,0.38,z)
			drum(buffer,0.075,0.22,BRASS,METAL,8,-1.0,Basis(Vector3.BACK,PI*0.5))
			drum(buffer-Vector3.RIGHT*s*0.1,0.13,0.04,INK,METAL,10,-1.0,Basis(Vector3.BACK,PI*0.5))
		drum(stop+Vector3.UP*0.6,0.075,0.13,RUBY,GLOW,8,0.06)
		drum(stop+Vector3.UP*0.69,0.085,0.05,BRASS,METAL,8,0.03)
		var rail := track+Vector3(s*8.33,top,0)
		filigree(rail+Vector3.FORWARD*1.33,rail+Vector3.BACK*1.33,drop,3)
	var spans := [Vector2(-7.62,-0.38),Vector2(0.38,7.62),Vector2(-8.33,8.33)]
	for j in spans.size():
		var span: Vector2 = spans[j]
		var z := 1.33 if j < 2 else -1.33
		if j == 2 and low:
			continue
		var a := track+Vector3(span.x,top,z)
		var b := track+Vector3(span.y,top,z)
		var bays := maxi(2,roundi((span.y-span.x)/1.02))
		filigree(a,b,drop,bays)
		for i in bays+1:
			if low and i%2 == 1 and i != bays:
				continue
			var post := a.lerp(b,float(i)/float(bays))
			box(post+Vector3.DOWN*0.26,Vector3(0.07,0.55,0.07),PINE,METAL)
			drum(post+Vector3.UP*0.06,0.045,0.07,HONEY,METAL,6,0.02)
	for s: float in [-1.0,1.0]:
		if s == mouth:
			continue
		for z: float in [-1.33,1.33]:
			var corner := track+Vector3(s*8.33,top,z)
			box(corner+Vector3.DOWN*0.26,Vector3(0.09,0.55,0.09),PINE,METAL)
			drum(corner+Vector3.UP*0.07,0.055,0.09,HONEY,METAL,6,0.02)

func _pool(root: Node3D, at: Vector3, reach: float, power: float) -> void:
	var light := OmniLight3D.new()
	light.position = frame*at
	light.light_color = Color("ffb452")
	light.omni_range = reach
	light.light_energy = power
	light.omni_attenuation = 1.32
	light.shadow_enabled = false
	root.add_child(light)

func _ends(root: Node3D) -> void:
	frame = Transform3D(Basis.IDENTITY,Vector3(0,0,-10.32))
	_fence(-SPAN,-9.27)
	_fence(-5.59,SPAN)
	_gate(-7.43)
	for x: float in [-4.0,-1.2,1.6,4.4]:
		_benches.append(frame*Transform3D(Basis.IDENTITY,Vector3(x,-0.06,-1.12)))
	# Stand on the platform apron between the balustrade and the train.
	mount(root,KIOSK,"GoldenHourTickets",Vector3(11.5,0,-1.66),0.968)
	_pool(root,Vector3(0,4.12,-1.33),8.6,3.2)
	if not low:
		_pool(root,Vector3(10.6,3.24,0.58),6.3,2.55)
	# High departure board. The deliveries write the lower line.
	box(Vector3(2.85,5.93,-0.62),Vector3(8.1,1.53,0.21),BRASS,METAL)
	box(Vector3(2.85,5.93,-0.47),Vector3(7.93,1.36,0.13),PINE)
	signboard(root,"MIDNIGHT EXPRESS",Vector3(2.85,6.19,-0.38),0.0092)
	board = signboard(root,"PLATFORM 1",Vector3(2.85,5.56,-0.38),0.0066,MINT)
	board.name = "DepartureLine"
	line3(Vector3(-0.35,5.83,-0.395),Vector3(6.05,5.83,-0.395))
	for at: Vector3 in SIGNALS:
		_signal(root,Transform3D(Basis.IDENTITY,at))
	for x: float in [-0.72,6.42]:
		# The rods reach the end arch of the roof and hold on to it from outside.
		var top := ROOF+RISE*sqrt(1.0-x*x/(SPAN*SPAN))-0.1
		box(Vector3(x,(6.53+top)*0.5,-0.6),Vector3(0.064,top-6.53,0.075),BRASS,METAL)
		box(Vector3(x,top,-0.3),Vector3(0.1,0.1,0.68),BRASS,METAL)
		lantern(Vector3(x,4.65,-0.61),1.27)
		crest(Vector3(x,5.91,-0.30),0.16)
	frame = Transform3D(Basis(Vector3.UP,PI),Vector3(0,0,10.32))
	for range_x: Vector2 in [Vector2(-SPAN,-9.27),Vector2(-5.59,-1.73),Vector2(1.73,5.59),Vector2(9.27,SPAN)]:
		_fence(range_x.x,range_x.y)
	_gate(-7.43)
	_gate(7.43)
	for x: float in [-10.8,-3.66,3.66,10.8]:
		box(Vector3(x,-0.08,-0.48),Vector3(2.2,0.14,0.8),DUSK)
		_benches.append(frame*Transform3D(Basis.from_scale(Vector3(.95,.95,.9)),Vector3(x,0,-0.5)))
	box(Vector3(0,3.58,-1.07),Vector3(24.98,7.25,0.35),PINE)
	for x: float in [-10.73,-3.69,0,3.69,10.73]:
		var o := Vector3(x,4.52,-0.8)
		panel(o-Vector3.UP*0.84,Vector3.RIGHT*1.31,Vector3.UP*1.27,AMBER,GLOW)
		arc(o,Vector3.RIGHT*1.37,Vector3.UP*1.38,0,PI,10,0.157,0.17,BRASS)
		for dx: float in [-1.34,-0.44,0.44,1.34]:
			box(o+Vector3(dx,-1.06,0.06),Vector3(0.10,2.22,0.111),PINE,METAL)
		for h: float in [-1.05,0]:
			box(o+Vector3(0,h,0.12),Vector3(2.72,0.096,0.10),PINE,METAL)
		crest(o+Vector3(0,0.55,0.06),0.23)
	for y: float in [6.26,6.96]:
		box(Vector3(0,y,-0.73),Vector3(24.85,0.127,0.19),BRASS,METAL)
	frame = Transform3D.IDENTITY

func _gate(x: float) -> void:
	for side: float in [-1.0,1.0]:
		pillar(Vector3(x+side*1.9,0,-0.14),3.94,0.141)
		lantern(Vector3(x+side*1.9,3.94,-0.14),1.6)
		_basket(Vector3(x+side*1.9,3.05,-0.02),0.46)
	arc(Vector3(x,3.84,-0.19),Vector3.RIGHT*1.91,Vector3.UP*1.5,0,PI,14,0.23,0.19,JADE)
	arc(Vector3(x,3.84,-0.066),Vector3.RIGHT*1.91,Vector3.UP*1.5,0,PI,14,0.062,0.05,HONEY)
	crest(Vector3(x,5.37,0.04),0.31)
	# Stone extends under the already placed door frame.
	box(Vector3(x,-0.08,-0.37),Vector3(3.78,0.14,0.76),DUSK)
	for i in 5:
		line(Vector3(x-1.35,-0.003,0.16+i*0.087),Vector3(x+1.35,-0.003,0.16+i*0.087),0.031,BRASS)

func _motorcar_apron(root: Node3D) -> void:
	# The sweep car occupies an exterior display, past the east balustrade.
	frame = Transform3D(Basis(Vector3.UP,-0.49),Vector3(14.85,0.55,-7.28))
	box(Vector3(0,-0.463,0),Vector3(2.64,0.852,3.75),DUSK)
	box(Vector3(0,-0.074,0),Vector3(2.64,0.103,3.75),BRASS,METAL)
	box(Vector3(0,-0.027,0),Vector3(2.53,0.062,3.68),PINE)
	for side: float in [-1.0,1.0]:
		var edge := side*1.208
		line(Vector3(edge,0.012,-1.79),Vector3(edge,0.012,1.79),0.047,MINT,GLOW)
		line(Vector3(-1.21,0.012,side*1.79),Vector3(1.21,0.012,side*1.79),0.047,MINT,GLOW)
		beam(Vector3(edge,-0.874,-1.18),Vector3(edge,-2.85,-1.55),0.11,0.11,BRASS)
		lantern(Vector3(edge,0.017,1.435),0.71)
	mount(root,MOTORCAR,"StationSweeper",Vector3(0,0.008,-0.076))
	_pool(root,Vector3(-1.13,2.64,1.55),5.0,2.35)
	frame = Transform3D.IDENTITY

func _tracks() -> void:
	box(Vector3(0,-0.43,-13.74),Vector3(41,0.74,7.15),INK)
	box(Vector3(11.5,-0.041,-11.98),Vector3(3.36,0.082,3.28),DUSK)
	# Match the 1.98 m wheel gauge. The polished crown still meets the
	# moving stock at y=0.186, with the web and foot below that datum.
	for z: float in [-14.01,-15.99]:
		box(Vector3(0,0.062,z),Vector3(36.8,0.024,0.185),BRONZE,METAL)
		box(Vector3(0,0.112,z),Vector3(36.8,0.076,0.074),PINE,METAL)
		box(Vector3(0,0.168,z),Vector3(36.8,0.036,0.142),BRASS,METAL)
		panel(Vector3(0,0.187,z),Vector3.RIGHT*18.4,Vector3.FORWARD*0.055,HONEY,METAL)
	for i in range(-21,22):
		var x := i*0.73
		var oak := Color("634939") if i%3 else Color("775242")
		box(Vector3(x,-0.006,-15.0),Vector3(0.23,0.112,3.1),oak)
		if not low and absf(x) < 13.0:
			for z: float in [-14.01,-15.99]:
				# Folded clips are open underneath where they meet the sleeper.
				for side: float in [-1.0,1.0]:
					var u := Vector3.RIGHT*side*0.082
					var a := Vector3(x,0.086,z+side*0.044)
					var b := Vector3(x,0.086,z+side*0.121)
					var c := Vector3(x,0.05,z+side*0.20)
					face(a-u,b-u,b+u,a+u,BRASS,METAL)
					face(b-u,c-u,c+u,b+u,BLUE,METAL)
	# The moving five-car set wraps on a 10.3 m pitch behind these tunnel mouths.
	for side: float in [-1.0,1.0]:
		var x := side*13.29
		box(Vector3(x,2.35,-14.83),Vector3(0.6,5,5.05),INK)
		box(Vector3(side*26,2.58,-12.45),Vector3(26.05,5.58,0.75),DUSK)
		box(Vector3(side*26,5.35,-15.02),Vector3(26.12,0.51,6),BLUE)
		box(Vector3(side*26,5.66,-15.02),Vector3(26.2,0.20,6.1),ICE)
		var portal_x := 27.84 if side > 0.0 else -27.44
		_mouth(portal_x)
		# Carry the arcade down into the valley, including the tunnel jambs.
		box(Vector3(side*21.6,-0.31,-12.05),Vector3(17.7,0.44,1.24),BLUE)
		box(Vector3(side*21.6,-0.13,-11.42),Vector3(17.7,0.076,0.09),BRASS,METAL)
		# Stop the cornice short of the bore so it can't cut across a train.
		var span := absf(portal_x)-1.66-12.75
		var mid := side*(12.75+span*0.5)
		box(Vector3(mid,5.33,-11.94),Vector3(span,0.28,0.66),PINE,METAL)
		box(Vector3(mid,5.47,-11.61),Vector3(span,0.075,0.10),BRASS,METAL)
		for j in 4:
			var px := x+side*float(j)*3.74
			box(Vector3(px,-5.72,-12.06),Vector3(1.18,10.8,1.12),DUSK)
			box(Vector3(px,-0.69,-12.06),Vector3(1.38,0.38,1.29),PINE,METAL)
			pillar(Vector3(px,-0.09,-11.91),5.55,0.28)
			if j < 3:
				_fanlight(Vector3(px+side*1.87,2.04,-12.04))
				lantern(Vector3(px,3.64,-11.54),1.77)

# The waiting room across the tracks. Flat panes and radial leadwork share
# the permanent way's existing batches. The sill projects towards the hall.
func _fanlight(at: Vector3) -> void:
	var u := Vector3.RIGHT
	var v := Vector3.UP
	var z := Vector3.BACK
	var n := 8 if low else 12
	var pane := Color("234260")
	var amber := Color("bc6536")
	for i in n:
		var a := PI*i/float(n)
		var b := PI*(i+1)/float(n)
		var p := u*1.74*cos(a)+v*2.11*sin(a)
		var q := u*1.74*cos(b)+v*2.11*sin(b)
		tri(at,at+p,at+q,pane if i%2 else BLUE)
		tri(at+z*0.03,at+p*0.56+z*0.03,at+q*0.56+z*0.03,amber if i%2 else BRONZE)
		face(at+p*0.55+z*0.04,at+p*0.58+z*0.04,at+q*0.58+z*0.04,at+q*0.55+z*0.04,HONEY,METAL)
		var edge := at+z*0.205
		face(edge+p*0.988,edge+p*1.012,edge+q*1.012,edge+q*0.988,BRASS,METAL)
		if i > 0:
			panel(at+p*0.5+z*0.064,p*0.5,z.cross(p).normalized()*0.021,BRASS,METAL)
	arc(at+z*0.10,u*1.74,v*2.11,0,PI,n,0.17,0.20,PINE)
	box(at+z*0.11,Vector3(3.48,0.15,0.18),PINE,METAL)
	box(at+z*0.21,Vector3(3.44,0.04,0.05),BRASS,METAL)
	crest(at+z*0.26,0.305)
	panel(at-v*0.77,u*1.68,v*0.75,pane)
	for i in range(-2,3):
		var mid := at+u*i*0.64-v*0.76
		panel(mid+z*0.03,u*0.292,v*0.68,INK)
		panel(mid+v*0.48+z*0.05,u*0.26,v*0.15,AMBER)
		if not low:
			panel(mid-v*0.18+z*0.05,u*0.255,v*0.445,pane)
			panel(mid-v*0.18+z*0.06,u*0.023,v*0.445,PINE,METAL)
	box(at-v*1.55+z*0.12,Vector3(3.42,0.17,0.38),JADE,METAL)
	box(at-v*1.47+z*0.27,Vector3(3.43,0.055,0.13),BRASS,METAL)

func _roof() -> void:
	var segments := 16 if low else 28
	var depth := 10.48
	for i in segments:
		var a := PI*float(i)/float(segments)
		var b := PI*float(i+1)/float(segments)
		var p := Vector3(SPAN*cos(a),ROOF+RISE*sin(a),0)
		var q := Vector3(SPAN*cos(b),ROOF+RISE*sin(b),0)
		var dz := Vector3.BACK*depth
		if not low:
			face(p-dz,q-dz,q+dz,p+dz,Color("3262ad"),GLASS)
		box(p,Vector3(0.072,0.08,depth*2.0),JADE,METAL)
		if i%2 == 1 and not low:
			for j in range(-2,3):
				var center := Vector3(0,0,j*4.16)
				beam(p+center-Vector3.BACK*2.08,q+center+Vector3.BACK*2.08,0.026,0.035,BRONZE)
	for side: float in [-1.0,1.0]:
		box(Vector3(side*SPAN,ROOF,0),Vector3(0.47,0.53,21.2),PINE,METAL)
		box(Vector3(side*(SPAN-0.24),ROOF-0.19,0),Vector3(0.056,0.083,21.24),HONEY,METAL)
		for z: float in [-10.31,-7.22,-4.0,3.0,6.64,10.31]:
			pillar(Vector3(side*SPAN,0,z),ROOF,0.217)
	for z: float in [-10.31,-7.22,-4.0,3.0,6.64,10.31]:
		var base := Vector3(0,ROOF,z)
		arc(base,Vector3.RIGHT*SPAN,Vector3.UP*RISE,0,PI,segments,0.34,0.36,PINE)
		arc(base,Vector3.RIGHT*(SPAN-0.19),Vector3.UP*(RISE-0.19),0,PI,segments,0.099,0.33,BRASS)
		arc(base,Vector3.RIGHT*(SPAN-0.32),Vector3.UP*(RISE-0.31),0,PI,segments,0.042,0.08,HONEY)
		for side: float in [-1.0,1.0]:
			for i in 3:
				var foot := Vector3(side*(SPAN-0.03),ROOF-i*0.38,z)
				var axis := Vector3.LEFT*side*(2.18+i*0.91)
				arc(foot+axis,axis,Vector3.UP*(2.72+i*0.54),PI,PI*0.5,8,0.072,0.075,BRASS)
		# Hanging porter lamps have over 6.8 m clearance above the deepest drift.
		for x: float in [-7.7,0,7.7]:
			if x < 0.0 and z < 0.0:
				continue # Nothing hangs between the traveller and the clock.
			var top := ROOF+RISE*sqrt(1.0-pow(x/SPAN,2.0))-0.14
			_pendants.append(Transform3D(Basis.IDENTITY,Vector3(x,top,z)))

func _crossing(root: Node3D) -> void:
	for side: float in [-1.0,1.0]:
		# The banks can continue through both arches. The whole overhead
		# assembly is raised to clear a player on the 4.5 m crest.
		frame = Transform3D(Basis(Vector3.UP,-side*PI*0.5),Vector3(side*12.4,3.10,-0.5))
		# Entry signs span 5.6 m, well inside the 7 m throat.
		box(Vector3(0,4.51,0.31),Vector3(5.63,0.87,0.21),BRASS,METAL)
		box(Vector3(0,4.51,0.405),Vector3(5.47,0.745,0.092),WINE)
		signboard(root,"CLOCKTOWER JUNCTION" if side < 0 else "THE VELVET LIMITED",Vector3(0,4.54,0.473),0.00688)
		for x: float in [-2.63,2.63]:
			box(Vector3(x,5.61,0.31),Vector3(0.086,1.62,0.092),BRASS,METAL)
			box(Vector3(x,6.41,0.157),Vector3(0.093,0.111,0.37),BRASS,METAL)
			lantern(Vector3(x,3.39,0.31),1.26)
		for j in 4:
			var z := -float(j)*3.5
			var span := 3.48 if j == 0 else 4.82
			arc(Vector3(0,4.92,z),Vector3.RIGHT*span,Vector3.UP*2.46,0,PI,14,0.24,0.24,PINE)
			arc(Vector3(0,4.92,z+0.128),Vector3.RIGHT*span,Vector3.UP*2.46,0,PI,14,0.069,0.05,HONEY)
		for k in 11:
			var a := PI*float(k)/10.0
			beam(Vector3(3.48*cos(a),4.92+2.46*sin(a),0),Vector3(4.82*cos(a),4.92+2.46*sin(a),-3.5),0.09,0.08,BRASS)
			box(Vector3(4.82*cos(a),4.92+2.46*sin(a),-7.0),Vector3(0.078,0.095,7.07),PINE,METAL)
		# Tie the arcade to the long walls, free of the return paths.
		for x: float in [-3.48,3.48]:
			pillar(Vector3(x,-3.10,-1.76),8.16,0.147)
			_basket(Vector3(x,2.62,-1.76),0.62)
			beam(Vector3(x,4.92,-1.76),Vector3(x,4.92,0),0.19,0.21,PINE)
			beam(Vector3(x,4.92,-1.76),Vector3(signf(x)*4.82,4.92,-3.5),0.19,0.21,PINE)
		# Exterior flying braces carry the wider roof above the two loops.
		for k: float in [-1.0,1.0]:
			var near := Vector3(k*4.82,4.92,-7.0)
			var far := Vector3(k*4.82,4.92,-10.5)
			beam(near,far,0.32,0.34,PINE)
			beam(far,Vector3(k*2.96,2.19,-10.5),0.215,0.19,BRASS)
			beam(Vector3(k*2.96,2.19,-10.5),near,0.173,0.18,PINE)
	frame = Transform3D.IDENTITY

func _gallery() -> void:
	# The elevated salon is entirely beyond the west garden rail. Its
	# exterior stair descends to a lower railway platform across the ravine.
	frame = Transform3D(Basis(Vector3.UP,PI),Vector3(-18.68,0,6.37))
	box(Vector3(0,2.12,-0.394),Vector3(9.85,8.62,0.41),PINE)
	box(Vector3(0,6.32,-0.914),Vector3(10.96,0.31,3.61),JADE,METAL)
	box(Vector3(0,6.304,0.884),Vector3(11.01,0.093,0.096),HONEY,METAL)
	for i in range(-2,3):
		var x := float(i)*1.932
		var stud := Vector3(x,3.48,-0.149)
		panel(stud-Vector3.UP*1.32,Vector3.RIGHT*0.77,Vector3.UP*1.34,AMBER,GLOW)
		arc(stud,Vector3.RIGHT*0.84,Vector3.UP*1.193,0,PI,10,0.132,0.14,BRASS)
		for j in 8:
			var a := PI*j/8.0
			var b := PI*(j+1)/8.0
			tri(stud,stud+Vector3(0.77*cos(a),1.14*sin(a),0),stud+Vector3(0.77*cos(b),1.14*sin(b),0),LAMP,GLOW)
		for dx: float in [-0.46,0,0.46]:
			box(stud+Vector3(dx,-1.29,0.07),Vector3(0.061,2.72,0.062),WINE)
		for y: float in [-1.51,-0.33,0]:
			box(stud+Vector3(0,y,0.08),Vector3(1.575,0.071,0.073),WINE)
		pillar(Vector3(x-0.966,-0.6,0.281),6.83,0.152)
		lantern(Vector3(x,5.44,0.26),1.316)
		bouquet(Vector3(x,6.466,1.042),float(i))
		arc(Vector3(x,6.514,0.805),Vector3.RIGHT*0.87,Vector3.UP*0.689,0,PI,8,0.043,0.054,BRASS)
		box(Vector3(x-0.966,6.88,0.805),Vector3(0.081,0.957,0.086),BRASS,METAL)
		lantern(Vector3(x-0.966,7.34,0.805),0.88)
	pillar(Vector3(4.83,-0.6,0.281),6.83,0.152)
	for h: float in [6.638,7.31]:
		box(Vector3(0,h,0.805),Vector3(10.94,0.064,0.082),HONEY,METAL)
	box(Vector3(0,0.06,-1.025),Vector3(10.47,0.218,3.19),BLUE)
	for x: float in [-4.82,-1.94,1.94,4.82]:
		box(Vector3(x,-5.72,-0.78),Vector3(0.764,11.798,1.33),DUSK)
	frame = Transform3D.IDENTITY
	var origin := Vector3(-18.31,0,8.54)
	var n := 36
	for i in n:
		var a := PI*i/float(n)
		var b := PI*(i+1)/float(n)
		var radial := Vector3(cos(a),0,sin(a))
		var next := Vector3(cos(b),0,sin(b))
		var base := origin+Vector3.UP*(6.44*i/float(n))
		var rise := Vector3.UP*(6.44/float(n))
		# Wedge treads meet the exact next riser even on the outside bend.
		var outer := base+radial*5.608
		var inside := base+radial*3.976
		face(inside,base+next*3.976,base+next*5.608,outer,Color("ead4b0"))
		face(inside-rise,inside,outer,outer-rise,Color("ac7761"))
		beam(inside+Vector3.UP*0.012,outer+Vector3.UP*0.012,0.04,0.061,BRASS)
		for radius: float in [3.976,5.608]:
			var p := base+radial*radius
			var q := base+rise+next*radius
			beam(p-Vector3.UP*0.17,q-Vector3.UP*0.17,0.56,0.109,PINE)
			beam(p+Vector3.UP*0.98,q+Vector3.UP*0.98,0.081,0.088,HONEY)
			if i%2 == 0:
				box(p+Vector3.UP*0.469,Vector3(0.068,1.04,0.069),BRASS,METAL)
			if i%8 == 0:
				lantern(p+Vector3.UP*0.978)
			if i%9 == 0:
				box(p-Vector3.UP*8.81,Vector3(0.376,17.21,0.393),DUSK)
	box(origin+Vector3(4.8,-0.179,0),Vector3(1.87,0.294,1.604),DUSK)
	box(origin+Vector3(4.8,-0.03,0),Vector3(1.82,0.099,1.613),ICE)

func _clock(root: Node3D) -> void:
	# Tower feet straddle the gate. The lit dial reads a minute before midnight.
	frame = Transform3D(Basis.IDENTITY,Vector3(-7.43,7.92,-10.61))
	var axle := Basis(Vector3.RIGHT,PI*0.5)
	var n := 32 if low else 64
	box(Vector3(0,0.25,-0.47),Vector3(5.09,5.93,0.44),PINE,METAL)
	for side: float in [-1.0,1.0]:
		pillar(Vector3(side*2.55,-2.74,-0.37),5.73,0.146)
		lantern(Vector3(side*2.55,3.0,-0.37),1.42)
		beam(Vector3(side*2.78,2.9,-0.41),Vector3(0,4.06,-0.41),0.21,0.33,BRASS)
		beam(Vector3(side*2.78,3.06,-0.41),Vector3(0,4.22,-0.41),0.10,0.43,ICE)
		for top: float in [-1.0,1.0]:
			var at := Vector3(side*1.97,top*1.86,0.19)
			arc(at,Vector3.RIGHT*0.48,Vector3.UP*0.48,0,TAU,14,0.065,0.089,HONEY)
			crest(at,0.145)
	drum(Vector3(0,0,-0.05),2.41,0.36,BRASS,METAL,n,-1.0,axle)
	drum(Vector3(0,0,0.154),2.28,0.11,INK,METAL,n,-1.0,axle)
	drum(Vector3(0,0,0.217),2.17,0.053,HONEY,METAL,n,-1.0,axle)
	drum(Vector3(0,0,0.25),2.09,0.052,LAMP,GLOW,n,-1.0,axle)
	for r: float in [1.11,1.18,1.91]:
		arc(Vector3(0,0,0.283),Vector3.RIGHT*r,Vector3.UP*r,0,TAU,n,0.027,0.022,BRONZE)
	for i in 60:
		var turn := Basis(Vector3.BACK,-TAU*i/60.0)
		var hour := i%5 == 0
		var length := 0.205 if hour else 0.089
		box(turn.y*1.987+Vector3.BACK*0.31,Vector3(0.053 if hour else 0.022,length,0.036),INK,METAL,turn)
		if hour:
			drum(turn.y*2.225+Vector3.BACK*0.24,0.049,0.065,AMBER,GLOW,8,-1.0,axle)
		if not low and i%2 == 0:
			beam(turn.y*0.39+Vector3.BACK*0.293,turn.y*1.075+Vector3.BACK*0.293,0.012,0.015,BRASS)
	var numerals := ["XII","I","II","III","IV","V","VI","VII","VIII","IX","X","XI"]
	for i in numerals.size():
		var a := -TAU*i/12.0
		var at := Vector3.UP.rotated(Vector3.BACK,a)*1.55+Vector3.BACK*0.33
		# Lettering stays upright across the lower half of the dial.
		var glyph := signboard(root,numerals[i],at,0.0084,INK)
		glyph.rotation.z = wrapf(a+PI*0.5,0.0,PI)-PI*0.5
	drum(Vector3.BACK*0.49,0.186,0.155,BRASS,METAL,16,-1.0,axle)
	drum(Vector3.BACK*0.584,0.073,0.059,INK,METAL,10,-1.0,axle)
	crest(Vector3(0,2.7,0.06),0.42)
	var face := frame
	bake(root,"MidnightClock")
	hour_hand = _hand(root,"HourHand",1.23,0.13,axle)
	minute_hand = _hand(root,"MinuteHand",1.82,0.094,axle)
	hour_hand.transform = face*Transform3D(Basis.IDENTITY,Vector3.BACK*0.352)
	minute_hand.transform = face*Transform3D(Basis.IDENTITY,Vector3.BACK*0.446)
	set_clock(hour_hand,minute_hand,MIDNIGHT)

func _hand(root: Node3D, title: String, length: float, width: float, axle: Basis) -> Node3D:
	beam(Vector3.DOWN*0.37,Vector3.UP*length,width,0.058,INK)
	drum(Vector3.UP*(length-0.18),0.104,0.062,INK,PAINT,8,-1.0,axle)
	return bake(root,title)

## minutes since midnight or noon.
static func set_clock(hour: Node3D, minute: Node3D, minutes: float) -> void:
	hour.rotation.z = -TAU*fposmod(minutes,720.0)/720.0
	minute.rotation.z = -TAU*fposmod(minutes,60.0)/60.0

func line3(a: Vector3, b: Vector3) -> void:
	beam(a,b,0.022,0.02,HONEY)

func _signal(root: Node3D, at: Transform3D) -> void:
	var kit := meshes(FREIGHT)
	var post := MeshInstance3D.new()
	post.name = "PlatformSignal"
	post.mesh = kit["Signal"]
	post.transform = at
	post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(post)
	for part: String in ["Stop","Clear"]:
		var lens := MeshInstance3D.new()
		lens.name = part
		lens.mesh = kit[part]
		lens.position = Vector3(0,3.92 if part == "Stop" else 3.40,0.14)
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lens.visible = part == "Stop"
		post.add_child(lens)
		(stops if part == "Stop" else clears).append(lens)

# Where a side track leaves the north building: a lit arch over dark brick.
func _mouth(x: float) -> void:
	var at := Vector3(x,1.70,-11.90)
	box(at+Vector3(0,1.5,-0.25),Vector3(2.9,3.0,0.5),INK)
	var n := 14
	for i in n:
		var a := PI*i/float(n)
		var b := PI*(i+1)/float(n)
		tri(at+Vector3(0,3,0),at+Vector3(1.45*cos(a),3.0+1.45*sin(a),0),at+Vector3(1.45*cos(b),3.0+1.45*sin(b),0),INK)
	# Recess the masonry behind both bands. Previously the front face was
	# exactly coplanar with the brass and broke up at oblique angles.
	arc(at+Vector3(0,3,-0.9),Vector3.RIGHT*1.62,Vector3.UP*1.62,0,PI,n,0.34,2.11,DUSK)
	arc(at+Vector3(0,3,0.16),Vector3.RIGHT*1.50,Vector3.UP*1.50,0,PI,n,0.10,0.24,HONEY)
	arc(at+Vector3(0,3,0.10),Vector3.RIGHT*1.70,Vector3.UP*1.70,0,PI,n,0.16,0.30,BRASS)
	for k: float in [-1.0,1.0]:
		pillar(at+Vector3(k*1.66,-1.80,0.12),4.95,0.17)
		lantern(at+Vector3(k*1.66,3.12,0.30),1.2)
	box(at+Vector3(0,4.75,0.22),Vector3(0.50,0.60,0.22),PINE,METAL)
	crest(at+Vector3(0,4.82,0.36),0.26)

func _pass(root: Node3D) -> void:
	var north := Vector3(23.9,0,3.02)
	var south := Vector3(18.89,0,8.88)
	var x := (south-north).normalized()
	var half := north.distance_to(south)*0.5
	frame = Transform3D(Basis(x,Vector3.UP,x.cross(Vector3.UP)),(north+south)*0.5+Vector3.UP*3.6)
	for k: float in [-1.0,1.0]:
		pillar(Vector3(k*half,-3.6,0),6.65,0.20)
		lantern(Vector3(k*half,3.04,0),1.93)
		arc(Vector3(k*(half-1.02),3.25,0),Vector3.RIGHT*0.75,Vector3.UP*0.60,0,TAU,14,0.056,0.071,BRASS)
	arc(Vector3.UP*2.45,Vector3.RIGHT*half,Vector3.UP*2.54,0,PI,18,0.24,0.24,JADE)
	arc(Vector3.UP*2.45,Vector3.RIGHT*half,Vector3.UP*2.82,0,PI,18,0.112,0.31,HONEY)
	arc(Vector3.UP*2.45,Vector3.RIGHT*half,Vector3.UP*2.97,0,PI,18,0.082,0.39,ICE)
	crest(Vector3(0,5.02,0.19),0.54)
	for k: float in [-1.0,1.0]:
		box(Vector3(k*1.89,4.15,0),Vector3(0.056,0.88,0.081),BRASS,METAL)
	box(Vector3(0,3.82,0),Vector3(4.24,0.74,0.18),BRASS,METAL)
	box(Vector3(0,3.82,0.103),Vector3(4.12,0.616,0.081),PINE)
	signboard(root,"SUMMIT RUN",Vector3(0,3.84,0.17),0.0083)
	frame = Transform3D.IDENTITY
