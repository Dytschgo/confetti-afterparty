extends "res://game/scale/maps/ocean/fittings.gd"
## The roof lantern and the three waterfront portals have real openings.
## No sky cards, blind windows, or trim across a pedestrian connection.
const ROOF := 9.40
const CLOCK_Y := 5.26
const EAST_POSTS := [-10.52,-3.70,0.15,6.43,10.79]
const PORTERS_SCALE := preload("res://assets/props/rebuild/ocean_trolley_scale.glb")
const CREST := preload("res://assets/props/rebuild/ocean_clock_crest.glb")
const BELL_DESK := preload("res://assets/props/rebuild/ocean_luggage_counter.glb")
# Blender sculpts: riveted brass-and-teal gatehouse cladding with an open
# maritime arch, and the Art-Deco baggage carousel for the west wing bay.
const GATE := preload("res://assets/props/rebuild/ocean_harbour_gate.glb")
const CAROUSEL := preload("res://assets/props/rebuild/ocean_baggage_carousel.glb")
const LUGGAGE := preload("res://assets/props/rebuild/ocean_luggage.glb")
const BAGS := ["Case","Trunk","Case","HatBox","Trunk","Case","Case"]
var _carousel: MeshInstance3D
var _second: MeshInstance3D


func build(host: Node3D, clock: Vector2, scales: Vector2, sorter: Vector2, backs: Array) -> void:
	_lantern_roof()
	commit(host,"EllipticalSkylight")
	_gallery(host)
	commit(host,"DeparturesBalcony")
	for back: Vector2 in backs:
		# The luggage wing gets the sculpted bell desk and cart inside the
		# same solid 0.92 x 2.44 m footprint. The east pair stay upholstered.
		if back.x<0.0:
			_bell_desk(host,back)
		else:
			_booth_back(back)
	_quayside(host)
	commit(host,"HarbourArches")
	art_instance(host,PORTERS_SCALE,"PortersScale",Transform3D(Basis.IDENTITY,xyz(scales)))
	_clock_desk(host,clock,sorter)
	if not low:
		# Warm bounce from the elliptical skylight onto the hall floor, and a
		# golden wash that frames the harbour sightline through both arches.
		_glow(host,"SkylightBounce",Vector3(0,7.85,0.2),Color("ffd59a"),13.5,1.30)
		_glow(host,"HarbourSightline",Vector3(0,6.55,-8.35),Color("ffc77e"),8.6,1.05)


func _glow(host: Node3D, title: String, at: Vector3, tint: Color, reach: float, power: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.name = title
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = power
	lamp.light_specular = 0.45
	lamp.omni_range = reach
	lamp.omni_attenuation = 0.95
	host.add_child(lamp)


static func _mount(host: Node3D, art: PackedScene, title: String, pose: Transform3D) -> void:
	var prop := art.instantiate() as Node3D
	prop.name = title
	prop.transform = pose
	host.add_child(prop)
	for mesh in prop.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _bell_desk(host: Node3D, at: Vector2) -> void:
	# Front (+Z in Blender) turns to face the hall (+X). Footprint along Z.
	_mount(host,BELL_DESK,"BellhopDesk%s" % ("North" if at.y<0.0 else "South"),
		Transform3D(Basis(Y,PI/2.0),xyz(at)))


func advance(seconds: float) -> void:
	_carousel.rotation.y = seconds*0.127
	_second.rotation.z = -seconds*TAU/60.0


func _booth_back(at: Vector2) -> void:
	var p := xyz(at)
	box(p+Y*0.63,Vector3(0.92,1.26,2.44),NAVY)
	box(p+Y*1.275,Vector3(0.924,0.061,2.441),GOLD)
	box(p+Y*1.318,Vector3(0.87,0.025,2.398),OAK)
	for s: int in SIDES:
		var end := p+Z*1.222*s
		panel(end+Y*0.64,X*0.358,Y*0.493,TEAL)
		arc(end+Y*0.679+Z*0.008*s,X*0.252,Y*0.252,0.028,BRASS,16)
		anchor(end+Y*0.661+Z*0.021*s,0.196,EDGE)


func _lantern_roof() -> void:
	var origin := Y*ROOF
	var corners := [Vector3(-13.40,0,-10.70),Vector3(13.32,0,-10.70),
		Vector3(13.32,0,11.14),Vector3(-13.40,0,11.14)]
	var rx := 8.65
	var rz := 6.12
	var count := 12 if low else 22
	for edge in 4:
		var a: Vector3 = corners[edge]
		var b: Vector3 = corners[(edge+1)%4]
		var rim := a/Vector3(rx,1,rz)
		var inner := origin+rim.normalized()*Vector3(rx,1,rz)
		var outer := origin+a
		for j in range(1,count+1):
			var p := a.lerp(b,float(j)/count)
			var q := origin+(p/Vector3(rx,1,rz)).normalized()*Vector3(rx,1,rz)
			quad(inner,outer,origin+p,q,SAND)
			quad(inner+Y*0.36,q+Y*0.36,origin+p+Y*0.36,outer+Y*0.36,IVORY)
			quad(inner,q,q+Y*0.36,inner+Y*0.36,IVORY)
			inner = q
			outer = origin+p
		beam(a+origin,b+origin,0.48,NAVY,0.88)
		beam(a+origin-Y*0.37,b+origin-Y*0.37,0.55,GOLD,0.075)
		beam(a+origin-Y*0.48,b+origin-Y*0.48,0.36,LAMP,0.064)
	for offset: float in [0.0,0.52,1.02]:
		arc(origin-Y*0.09,X*(rx+offset),Z*(rz+offset),0.165,IVORY,80)
		arc(origin-Y*0.18,X*(rx+offset+0.14),Z*(rz+offset+0.14),0.052,
			GLOW if offset==0.52 else GOLD,80)
	arc(origin+Y*0.34,X*rx,Z*rz,0.14,NAVY,80)
	# A shallow bowed steel lattice with a continuous ridge.
	for i in range(-5,6):
		var f := float(i)/6.0
		var length := sqrt(1.0-f*f)
		var o := origin+Vector3(f*rx,0.34,0)
		arc(o,Z*rz*length,Y*1.86*length,0.072 if i%2==0 else 0.044,INK,22,0.0,PI)
	for i in range(-3,4):
		var f := float(i)/4.0
		var length := sqrt(1.0-f*f)
		arc(origin+Vector3(0,0.34,f*rz),X*rx*length,Y*1.86*length,
			0.068 if i==0 else 0.036,BRASS,26,0.0,PI)
	for i in 10:
		var a := TAU*(i+0.5)/10.0
		var p := Vector3(10.12*cos(a),ROOF,7.66*sin(a))
		_pendant(p,2.38 if i%2 else 2.02)
	bunting(Vector3(-12.90,8.27,4.25),Vector3(0,9.03,7.66),1.17,14,0.65)
	bunting(Vector3(-12.85,8.16,-9.45),Vector3(-1.98,8.70,-10.16),1.24,13,0.59)
	bunting(Vector3(2.03,8.74,-10.16),Vector3(13.05,8.30,-9.48),1.06,14,0.56)


func _pendant(top: Vector3, drop: float) -> void:
	var p := top-Y*drop
	rod(top,p,0.043,BRASS)
	drum(top-Y*0.105,0.156,0.14,GOLD,14,0.22)
	drum(p-Y*0.035,0.19,0.23,BRASS,16,0.089)
	drum(p-Y*0.18,0.59,0.17,GOLD,24,0.30)
	ball(p-Y*0.17,Vector3(0.525,0.24,0.525),LAMP,20)
	drum(p-Y*0.44,0.072,0.08,GOLD,12,0.13)
	arc(p-Y*0.17,X*0.58,Z*0.58,0.045,BRASS,30)


# All arch dimensions describe the clear opening. The soffit turns through
# the full reveal and terminates on a built-up iron column at either end.
func _arch(at: Vector3, radius: float, rise: float, depth: float, cap: float) -> void:
	var n := 18 if low else 32
	var prev := at+X*radius
	for i in range(1,n+1):
		var a := PI*i/n
		var p := at+X*(cos(a)*radius)+Y*(sin(a)*rise)
		quad(prev,p,p-Z*depth,prev-Z*depth,IVORY)
		quad(prev,Vector3(prev.x,cap,prev.z),Vector3(p.x,cap,p.z),p,NAVY)
		quad(prev-Z*depth,p-Z*depth,Vector3(p.x,cap,p.z-depth),
			Vector3(prev.x,cap,prev.z-depth),TEAL)
		prev = p
	for lip: float in [0.0,-depth]:
		arc(at+Z*lip,X*radius,Y*rise,0.083,GOLD,n,0.0,PI)
		arc(at+Z*lip,X*(radius+0.03),Y*(rise+0.17),0.032,EDGE,n,0.0,PI)
	arc(at-Z*depth*0.48,X*radius,Y*rise,0.035,LAMP,n,0.0,PI)


func _column(at: Vector3, h: float, r: float) -> void:
	drum(at,r,h,NAVY,14,r*0.87)
	for y: float in [0.0,h*0.46,h-0.54]:
		drum(at+Y*y,r*1.29,0.22,INK,14)
		drum(at+Y*(y+0.19),r*1.35,0.059,GOLD,14)
	drum(at+Y*(h-0.34),r*1.1,0.34,BRASS,14,r*1.78)
	if not low:
		for i in 8:
			var d := X.rotated(Y,TAU*i/8.0)
			rod(at+d*r+Y*0.2,at+d*r*0.87+Y*(h-0.3),0.019,GOLD,-1,6,false)


func _gallery(host: Node3D) -> void:
	# Deep west luggage recesses. The face of the nearest pilaster
	# remains behind the line of the booths and both Port Mail chutes.
	frame = Transform3D(Basis(Y,PI/2.0),Vector3(-13.26,0,0))
	box(Vector3(0,4.79,-1.03),Vector3(22.36,9.58,0.36),NAVY)
	# Recess the shelf slab below the flush floor where the quay flares.
	box(Vector3(0,-0.152,-0.26),Vector3(22.18,0.28,1.38),SAND)
	for i in 4:
		var x := -7.86+i*5.24
		_arch(Vector3(x,2.38,0),2.62,1.72,0.63,4.72)
		box(Vector3(x,1.47,-0.775),Vector3(4.82,2.94,0.12),OAK)
		# The southern bay holds the sculpted baggage carousel and its
		# signboard instead of shelves and a low pendant.
		if i>0:
			for row in 3:
				var h := 0.27+row*0.84
				box(Vector3(x,h,-0.45),Vector3(4.67,0.11,0.70),BRASS)
				for j in 5:
					var p := Vector3(x+(j-2)*0.88,h+0.055,-0.39)
					_case(p,[RED,TEAL,IVORY,OAK,YELLOW][(row*3+j+i)%5],0.87,row*5+j+i*3)
			_pendant(Vector3(x,4.26,-0.31),0.93)
		_upper_window(Vector3(x,5.42,-0.635),4.80)
	for i in 5:
		var x := -10.48+5.24*i
		_column(Vector3(x,0,0),4.56,0.235)
		_column(Vector3(x,4.75,-0.05),4.65,0.232)
		lantern(Vector3(x,2.23,0.31),1.21)
	_balcony(-10.62,10.65)
	label(host,"BAGGAGE CLAIM",Vector3(-8.0,2.62,-0.143),1.40,EDGE,Basis.IDENTITY,0.20)
	_mount(host,CAROUSEL,"BaggageCarousel",Transform3D(Basis.IDENTITY,Vector3(-13.50,0,8.00)))
	commit(host,"LuggageGallery")
	# The return and hotel doors are mounted at z=10.60. Leave the full
	# casing and both fanlights bare in front of this continuous back wall.
	frame = Transform3D(Basis(Y,PI),Vector3(0,0,11.01))
	box(Vector3(0,4.74,-0.18),Vector3(28.90,9.50,0.36),NAVY)
	box(Vector3(0,-0.15,0.33),Vector3(26.88,0.30,0.80),SAND)
	for x: float in [-12.87,-9.58,-5.29,-2.21,2.21,5.29,9.58,12.87]:
		_column(Vector3(x,0,0.095),4.54,0.19)
		_column(Vector3(x,4.72,0.09),4.69,0.20)
		lantern(Vector3(x,2.28,0.38),1.05)
	for x: float in [-11.225,-3.75,3.75,11.225]:
		_fan(Vector3(x,0.36,0.045),1.23,3.70)
	for i in 7:
		_upper_window(Vector3((i-3)*3.71,5.46,0.081),3.34)
	_balcony(-13.02,13.02)
	_deco_bay(Vector3(0,0,0.0))
	_return_bay(host,7.43)
	for x: float in [-11.225,-3.75,3.75,11.225]:
		# A warm sconce crowns each enamel fan above its gilt rays.
		lantern(Vector3(x,3.64,0.16),0.92)
		box(Vector3(x,3.60,0.10),Vector3(0.52,0.05,0.12),GOLD)
	# Rope frieze under the balcony. It stops short of both door bays.
	for span: Vector2 in [Vector2(-12.87,-9.58),Vector2(-5.29,5.29),Vector2(9.58,12.87)]:
		rod(Vector3(span.x,4.36,0.05),Vector3(span.y,4.36,0.05),0.045,GOLD)
		rod(Vector3(span.x,4.25,0.03),Vector3(span.y,4.25,0.03),0.022,BRASS)
		if not low:
			var beads := ceili((span.y-span.x)/0.16)
			for i in beads:
				ball(Vector3(lerpf(span.x,span.y,(i+0.5)/beads),4.36,0.085),
					Vector3(0.07,0.04,0.035),CORD,6)
	frame = Transform3D.IDENTITY


func _upper_window(at: Vector3, width: float) -> void:
	var r := width*0.45
	box(at+Y*1.16,Vector3(width,2.32,0.19),TEAL)
	for i in 7:
		var x := r*(i-3)/3.0
		var h := 2.32+1.08*sqrt(maxf(0.0,1.0-x*x/(r*r)))
		box(at+Vector3(x,h*0.5,0.10),Vector3(0.05,h,0.08),GOLD)
		if i<6:
			panel(at+Vector3(x+r/6.0,1.32,0.096),X*(r/6.0-0.043),Y*0.78,
				BRASS if i%2==0 else SAND)
	arc(at+Y*2.32+Z*0.12,X*r,Y*1.08,0.071,GOLD,20,0.0,PI)
	beam(at-X*r+Y*2.32+Z*0.13,at+X*r+Y*2.32+Z*0.13,0.06,EDGE)
	_pendant(at+Y*3.72+Z*0.54,0.96)


func _balcony(left: float, right: float) -> void:
	var p := Vector3((left+right)/2.0,4.74,0.46)
	var w := right-left
	box(p,Vector3(w,0.48,2.18),IVORY)
	box(p+Vector3(0,0,1.10),Vector3(w,0.32,0.095),SAND)
	box(p+Vector3(0,-0.09,1.16),Vector3(w,0.059,0.045),LAMP)
	box(p+Vector3(0,0.23,1.11),Vector3(w,0.082,0.12),GOLD)
	var n := ceili(w/0.88)
	for i in n+1:
		var at := Vector3(lerpf(left,right,float(i)/n),4.98,1.52)
		drum(at,0.049,0.925,NAVY,7)
		if i%4==0:
			drum(at+Y*0.92,0.075,0.085,GOLD,10)
			ball(at+Y*1.09,Vector3.ONE*0.105,LAMP)
	for h: float in [5.24,5.53,5.88]:
		rod(Vector3(left,h,1.52),Vector3(right,h,1.52),0.055 if h>5.8 else 0.032,NAVY)
	rod(Vector3(left,5.95,1.52),Vector3(right,5.95,1.52),0.039,GOLD)


func _fan(at: Vector3, r: float, height: float) -> void:
	box(at+Y*height*0.5,Vector3(2*r,height,0.072),TEAL)
	for side: int in SIDES:
		rod(at+X*r*side,at+X*r*side+Y*height,0.042,GOLD)
	for i in 4:
		var p := at+Z*0.068+Y*i*0.75
		arc(p,X*r,Y*r*0.80,0.033,GOLD,18,0.0,PI)
		arc(p+Y*0.11,X*r,Y*r*0.80,0.014,EDGE,18,0.0,PI)


func _quayside(host: Node3D) -> void:
	# The great seaward bays are open below the clerestory, including
	# the return from the packet boat lookout between -3.70 and +0.15.
	frame = Transform3D(Basis(Y,-PI*0.5),Vector3(13.10,0,0))
	# The first arch shares its end column with the north facade below.
	for i in range(1,EAST_POSTS.size()):
		var x: float = EAST_POSTS[i]
		_column(Vector3(x,0,0),ROOF,0.193)
		var left: float = EAST_POSTS[i-1]
		var w := x-left
		var mid := (x+left)*0.5
		_arch(Vector3(mid,7.10,0.16),w*0.50,1.63,0.42,ROOF)
		for y: float in [4.66,6.90]:
			rod(Vector3(left,y,0),Vector3(x,y,0),0.061,INK)
		for j in range(1,4):
			var pos := lerpf(left,x,j*0.25)
			var top := 7.1+1.63*sqrt(1.0-pow((pos-mid)/(w*0.5),2))
			beam(Vector3(pos,4.66,0),Vector3(pos,top,0),0.045,IRON)
	frame = Transform3D.IDENTITY
	# Four jambs carry the departure shed. The two middle ones are planted
	# on the gatehouse. No cross-beam or glass pane cuts either opening.
	for x: float in [-12.85,-1.97,1.97,13.10]:
		_column(Vector3(x,0,-10.52),ROOF,0.22)
		for y: float in [5.14,5.46,5.78]:
			drum(Vector3(x,y,-10.52),0.24,0.061,EDGE,16)
	_arch(Vector3(-7.41,5.51,-10.24),5.44,3.42,0.62,ROOF)
	_arch(Vector3(7.535,5.51,-10.24),5.565,3.42,0.62,ROOF)
	box(Vector3(0,-0.13,-11.02),Vector3(4.38,0.26,1.53),SAND)
	box(Vector3(0,2.08,-11.31),Vector3(4.29,4.16,0.88),NAVY)
	box(Vector3(0,4.18,-11.02),Vector3(4.36,0.19,1.52),GOLD)
	box(Vector3(0,4.37,-11.02),Vector3(4.45,0.23,1.62),IVORY)
	box(Vector3(0,4.51,-11.02),Vector3(4.31,0.092,1.48),BRASS)
	for s: int in SIDES:
		box(Vector3(s*1.89,2,-10.83),Vector3(0.49,4.0,1.03),NAVY)
		# The hall face of each pier carries the sculpted porthole lamp.
		lantern(Vector3(s*1.90,2.2,-11.81),1.13)
		beam(Vector3(s*1.95,4.40,-11.02),Vector3(s*1.95,ROOF,-11.02),0.185,TEAL)
	# Riveted brass-and-teal cladding, a glowing sunrise transom and an open
	# attic arch with a porthole medallion. The door bay stays clear and the
	# arch frames the crane and lighthouse instead of a navy beam and rods.
	_mount(host,GATE,"HarbourGate",Transform3D(Basis.IDENTITY,Vector3(0,0,-11.02)))
	# Reverse of the onward door. A framed tide board faces the quay.
	frame = Transform3D(Basis(Y,PI),Vector3(0,0,-11.76))
	box(Y*2.04,Vector3(3.10,2.77,0.06),BRASS)
	box(Y*2.04+Z*0.05,Vector3(2.98,2.65,0.06),INK)
	var board := Node3D.new()
	board.name = "TideBoard"
	host.add_child(board)
	label(board,"OCEAN TERMINAL",Vector3(0,3.00,0.099),2.62,WHITE)
	for i in 4:
		var h := 2.52-i*0.47
		box(Vector3(0,h-0.21,0.09),Vector3(2.76,0.013,0.02),BRASS)
		label(board,["PORT MAIL","BAGGAGE","EXPRESS","ISLAND"][i],
			Vector3(-0.48,h,0.10),1.39,IVORY,Basis.IDENTITY,0.164)
		label(board,["10.15","10.25","10.40","11.05"][i],
			Vector3(0.86,h,0.10),0.64,LAMP,Basis.IDENTITY,0.164)
	frame = Transform3D.IDENTITY


# Unit luggage is 0.68 wide, 0.44 tall and 0.36 deep, standing on its base.
func _case(at: Vector3, shell: Color, size: float, kind: int) -> void:
	cast(LUGGAGE,BAGS[kind%BAGS.size()],
		Transform3D(Basis(Y,0.055*sin(kind*2.3)).scaled(Vector3.ONE*size),at),shell)


func _clock_desk(host: Node3D, clock: Vector2, sorter: Vector2) -> void:
	var center := xyz(clock)
	frame = Transform3D(Basis.IDENTITY,center)
	# Oversail the 24-sided deck cut even with the coarser Low profile.
	drum(-Y*0.12,2.70,0.42,NAVY,56,2.68)
	drum(Y*0.052,2.696,0.071,BRASS,56)
	drum(Y*0.28,2.69,0.068,GOLD,56)
	drum(Y*0.34,2.63,0.035,TYRE,56)
	arc(Y*0.387,X*2.647,Z*2.647,0.045,EDGE,56)
	drum(Y*0.34,1.74,0.72,NAVY,46)
	drum(Y*0.46,1.772,0.043,GOLD,46)
	drum(Y*1.04,1.85,0.083,GOLD,46)
	drum(Y*1.123,1.84,0.059,IVORY,46)
	for i in 12:
		var d := Basis(Y,i*TAU/12.0)
		var p := d*Vector3(0,0.53,1.746)
		for r: float in [0.17,0.28,0.39]:
			arc(p,d.x*r,Y*r,0.013,GOLD,13,0,PI)
	drum(Y*1.18,1.135,1.023,OAK,36)
	drum(Y*1.197,1.143,0.96,INK,36)
	drum(Y*2.16,1.24,0.14,GOLD,38,1.1)
	for i in 32:
		var ray := Z.rotated(Y,TAU*i/32.0)
		rod(ray*1.149+Y*1.181,ray*1.149+Y*2.16,0.018,GOLD,-1,6,false)
	for i in 5:
		arc(Y*(1.24+i*0.218),X*1.15,Z*1.15,0.015,GOLD,36)
	for i in 3:
		frame = Transform3D(Basis(Y,(i-1)*0.79),center)
		_sorting_bay(i)
	for i in 5:
		var a := PI+(i-2)*0.78
		frame = Transform3D(Basis(Y,a),center)
		var p := Vector3(0,1.18,1.503)
		if i%2==0:
			drum(p,0.121,0.044,GOLD,12)
			drum(p+Y*0.04,0.028,0.29,BRASS,10)
			ball(p+Y*0.338,Vector3(0.19,0.122,0.19),LAMP)
			drum(p+Y*0.33,0.21,0.15,GOLD,16,0.046)
		else:
			_case(p,RED if i==1 else TEAL,0.81,i)
	frame = Transform3D.IDENTITY
	console(host,sorter,0)
	commit(host,"WingedClockAndSorter")
	# Sculpted winged departure clock. Both dials stay behind z=0.31 so the
	# sweep hand below (z=0.362) turns freely in front of the hall face.
	_mount(host,CREST,"WingedClockCrest",Transform3D(Basis.IDENTITY,center))
	# Slats and luggage ride a single circular belt. Only the turntable
	# rotates. All three chute mouths and their cast badges stay fixed.
	var slats := 44 if low else 76
	for i in slats:
		var a := i*TAU/slats
		var b := (i+0.948)*TAU/slats
		var d := Z.rotated(Y,a)
		var e := Z.rotated(Y,b)
		var y := Y*0.388
		quad(y+d*1.78,y+d*2.60,y+e*2.60,y+e*1.78,IRON if i%2 else Color("40566a"))
	for i in 8:
		frame = Transform3D(Basis(Y,(i+0.45)*TAU/8.0),Vector3.ZERO)
		_case(Vector3(0,0.39,2.20),[RED,YELLOW,TEAL,IVORY,NAVY][i%5],1.04,i)
	frame = Transform3D.IDENTITY
	_carousel = commit(host,"CircularBaggageBelt")
	_carousel.position = center
	beam(-Y*0.214,Y*1.066,0.025,RED)
	ball(Vector3.ZERO,Vector3.ONE*0.072,GOLD)
	_second = commit(host,"ClockSweep")
	_second.position = center+Vector3(0,CLOCK_Y,0.362)


func _sorting_bay(index: int) -> void:
	var p := Vector3(0,1.66,1.36)
	var tint: Color = [RED,TEAL,BLUE][index]
	# Deep return with a ribbed roller bed. The luggage stays on the
	# rotating outer ring below, free of these fixed guides.
	box(p+Vector3(0,-0.134,-0.24),Vector3(0.803,0.65,0.12),TYRE)
	box(p+Vector3(0,-0.427,0.109),Vector3(0.85,0.087,0.68),INK)
	for i in 6:
		var roller := p+Vector3(0,-0.36,i*0.093-0.10)
		rod(roller-X*0.37,roller+X*0.37,0.041,STEEL,-1,8)
	for s: int in SIDES:
		box(p+Vector3(0.411*s,-0.217,-0.006),Vector3(0.106,0.482,0.505),tint)
		rod(p+Vector3(0.413*s,-0.407,0.234),p+Vector3(0.413*s,0.023,0.234),0.035,GOLD)
		rod(p+Vector3(0.398*s,-0.326,0.469),p+Vector3(0.398*s,-0.326,0.027),0.037,EDGE)
	for i in 12:
		var a := X*cos(PI*i/12.0)+Y*sin(PI*i/12.0)
		var b := X*cos(PI*(i+1)/12.0)+Y*sin(PI*(i+1)/12.0)
		quad(p+a*0.419-Z*0.26,p+b*0.419-Z*0.26,p+b*0.419+Z*0.24,p+a*0.419+Z*0.24,tint)
		tri(p-Z*0.24,p+a*0.42-Z*0.24,p+b*0.42-Z*0.24,TYRE)
	arc(p+Z*0.24,X*0.415,Y*0.415,0.052,GOLD,16,0,PI)
	arc(p+Z*0.18,X*0.36,Y*0.36,0.019,GLOW,16,0,PI)
	var sign_at := p+Vector3(0,0.398,0.291)
	rod(sign_at-Z*0.071,sign_at,0.205,GOLD,-1,18)
	rod(sign_at,sign_at+Z*0.018,0.176,tint,-1,18)
	sign_at += Z*0.026
	if index==0:
		for i in 8:
			var ray := X.rotated(Z,TAU*i/8.0)
			beam(sign_at+ray*0.089,sign_at+ray*0.143,0.018,IVORY)
		rod(sign_at,sign_at+Z*0.012,0.071,LAMP,-1,12)
	elif index==1:
		tri(sign_at+Vector3(-0.124,-0.06,0),sign_at+Y*0.142,sign_at-Y*0.06,IVORY)
		tri(sign_at+Vector3(0.028,-0.06,0),sign_at+Vector3(0.028,0.098,0),
			sign_at+Vector3(0.119,-0.06,0),IVORY)
		beam(sign_at+Vector3(-0.13,-0.09,0),sign_at+Vector3(0.13,-0.09,0),0.019,WHITE)
	else:
		anchor(sign_at,0.155,IVORY)


# The return door bay of the south wall (local x = -world x). The door's
# black backing covers |dx| < 1.63 below 3.28 m and its shoes reach 1.81 at
# 0.82-1.04 and 3.70-3.92 m. Behind it, a teal Deco fan matches the other
# bays and gilt sunrise rays show through the open fanlight. The narrow
# strips beside the reveal carry slim lit departure boards and niches.
func _return_bay(host: Node3D, door: float) -> void:
	_fan(Vector3(door,0.36,0.045),1.84,3.98)
	var sun := Vector3(door,3.39,0.125)
	for i in 11:
		var a := PI*(i+0.5)/11.0
		var d := X*cos(a)+Y*sin(a)
		beam(sun+d*0.30,sun+d*1.58,0.034 if i%2 else 0.020,GOLD if i%2 else BRASS,0.012)
	var heads := ["DEP","ARR"]
	var times := [["09.40","10.15","10.40","11.05","11.30","11.55","12.20"],
		["09.25","09.50","10.20","10.45","11.10","11.35","12.00"]]
	for side in 2:
		var x := door+(1.755 if side==0 else -1.755)
		box(Vector3(x,2.37,0.10),Vector3(0.24,2.50,0.04),BRASS)
		box(Vector3(x,2.33,0.125),Vector3(0.19,2.30,0.01),INK)
		box(Vector3(x,3.53,0.13),Vector3(0.19,0.06,0.02),LAMP)
		box(Vector3(x,1.17,0.13),Vector3(0.19,0.04,0.02),LAMP)
		box(Vector3(x,3.60,0.11),Vector3(0.26,0.035,0.06),GOLD)
		label(host,heads[side],Vector3(x,3.40,0.132),0.16,LAMP,Basis.IDENTITY,0.07)
		var column: Array = times[side]
		for row in column.size():
			var h := 3.20-row*0.29
			label(host,column[row],Vector3(x,h,0.132),0.16,IVORY if row%2==0 else EDGE,Basis.IDENTITY,0.05)
			box(Vector3(x,h-0.13,0.131),Vector3(0.17,0.006,0.003),BRASS)
		# A brass luggage niche below the lower shoe.
		box(Vector3(x,0.44,0.09),Vector3(0.24,0.68,0.04),BRASS)
		box(Vector3(x,0.44,0.112),Vector3(0.19,0.60,0.01),OAK)
		box(Vector3(x,0.40,0.15),Vector3(0.21,0.025,0.08),GOLD)
		_case(Vector3(x,0.10,0.15),RED if side==0 else TEAL,0.28,1)
		_case(Vector3(x,0.415,0.15),YELLOW if side==0 else IVORY,0.26,0)


# Art Deco centrepiece for the blank middle bay of the south wall. The
# cleanup station and its marquee stand in front below 2.6 m, so the arch,
# porthole and helm sit above them between fluted brass pilasters.
func _deco_bay(at: Vector3) -> void:
	var r := 1.30
	var spring := at+Vector3(0,2.75,0.02)
	panel(at+Vector3(0,1.62,0.012),X*r,Y*1.13,TEAL)
	var steps := 10 if low else 18
	for i in steps:
		var a := PI*i/steps
		var b := PI*(i+1)/steps
		tri(spring,spring+(X*cos(a)+Y*sin(a))*r,spring+(X*cos(b)+Y*sin(b))*r,TEAL)
	arc(spring+Z*0.03,X*(r+0.05),Y*(r+0.05),0.07,GOLD,28,0.0,PI)
	arc(spring+Z*0.05,X*(r+0.16),Y*(r+0.16),0.03,EDGE,28,0.0,PI)
	if not low:
		for i in 23:
			var a := PI*(i+0.5)/23
			ball(spring+(X*cos(a)+Y*sin(a))*(r+0.105)+Z*0.06,Vector3.ONE*0.045,CORD,6)
	# Porthole: gilt rim, glowing glass and a brass helm across it.
	var port := at+Vector3(0,3.30,0.06)
	rod(port,port+Z*0.03,0.45,LAMP,-1,28)
	arc(port+Z*0.04,X*0.49,Y*0.49,0.07,GOLD,32)
	arc(port+Z*0.07,X*0.55,Y*0.55,0.024,BRASS,32)
	wheel(port+Z*0.10,0.40,BRASS)
	for side: int in SIDES:
		var x := side*1.62
		box(at+Vector3(x,0.17,0.06),Vector3(0.44,0.34,0.12),NAVY)
		box(at+Vector3(x,0.355,0.06),Vector3(0.46,0.04,0.13),GOLD)
		box(at+Vector3(x,2.25,0.05),Vector3(0.30,3.80,0.10),BRASS)
		for dx: float in [-0.08,0.0,0.08]:
			box(at+Vector3(x+dx,2.25,0.105),Vector3(0.025,3.42,0.02),GOLD)
		box(at+Vector3(x,4.17,0.07),Vector3(0.40,0.08,0.14),GOLD)
		box(at+Vector3(x,4.26,0.08),Vector3(0.50,0.10,0.16),EDGE)
		box(at+Vector3(x,4.36,0.07),Vector3(0.36,0.08,0.12),BRASS)
		lantern(at+Vector3(x,3.02,0.26),1.0)
		box(at+Vector3(x,3.00,0.17),Vector3(0.10,0.06,0.18),GOLD)
