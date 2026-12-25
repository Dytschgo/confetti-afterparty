extends RefCounted
## The road and balustrades share the same survey, including the open
## glacial well. The southern footplate belongs to the host's door casings.
const Surface = preload("res://game/campaign/room_surface.gd")
const W = preload("res://game/scale/maps/aurora/atelier.gd")
const DECK = preload("res://game/scale/deck.gdshader")
const REFLECTIONS = preload("res://game/scale/maps/aurora/reflections.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
var _w: W
var _rails := {}

func build(parent: Node3D,works: W,area: Surface,dial: Vector2,well: Vector2,still: bool) -> void:
	_w = works
	_pave(parent,area,still)
	_inlay(dial,well)
	_w.flush(parent,&"GoldAndMalachite")
	_edge(area.outline,false)
	_w.flush(parent,&"ValleyViaduct")
	_edge(area.islands[1],true)
	_balustrades(parent)
	_cut(well,area.islands[1])
	_w.flush(parent,&"GlacierWindow")
	_arrivals(parent)

# Split into horizontal bands at every corner. In each band, sorted pairs
# of boundary crossings delimit exactly the walkable trapezoids. No bridge
# triangles across cut-outs, no duplicate coplanar tiles at junctions.
func _pave(parent: Node3D,area: Surface,still: bool) -> void:
	var contours: Array[PackedVector2Array] = [area.outline]
	contours.append_array(area.islands)
	var levels := PackedFloat32Array()
	for loop in contours:
		for p in loop:
			if not levels.has(p.y):
				levels.append(p.y)
	levels.sort()
	for row in range(1,levels.size()):
		var a := levels[row-1]
		var b := levels[row]
		var spans: Array[Vector3] = []
		for loop in contours:
			for i in loop.size():
				var p := loop[i-1]
				var q := loop[i]
				if minf(p.y,q.y)>a or maxf(p.y,q.y)<b:
					continue
				var x0 := remap(a,p.y,q.y,p.x,q.x)
				var x1 := remap(b,p.y,q.y,p.x,q.x)
				spans.append(Vector3(x0+x1,x0,x1))
		spans.sort()
		for i in range(1,spans.size(),2):
			var left := spans[i-1]
			var right := spans[i]
			var p := Vector3(left.y,0,a)
			var q := Vector3(right.z,0,b)
			if right.z-left.z>0.00001:
				_w.tri(p,Vector3(left.z,0,b),q,Color.WHITE)
			if right.y-left.y>0.00001:
				_w.tri(p,q,Vector3(right.y,0,a),Color.WHITE)
	_w.panel(Vector3(0,0,10.62),Z*0.62,X*10.25,Color.WHITE)
	_w.panel(Vector3(0,0,-10.6),Z*0.6,X*2.2,Color.WHITE)
	var polish := ShaderMaterial.new()
	polish.shader = DECK
	polish.set_shader_parameter(&"venue",5)
	polish.set_shader_parameter(&"stone",Color("18375d"))
	polish.set_shader_parameter(&"rim",Color("77e6ff"))
	polish.set_shader_parameter(&"polished",true)
	# The shared deck adds up to .0892 of frost at full magnification.
	polish.set_shader_parameter(&"base_roughness",0.03)
	polish.set_shader_parameter(&"base_metallic",0.53)
	polish.set_shader_parameter(&"quiet_light",still)
	if not _w.low:
		var glaze := ShaderMaterial.new()
		glaze.shader = REFLECTIONS
		glaze.set_shader_parameter(&"still",still)
		polish.next_pass = glaze
	_w.flush(parent,&"LapisPaving",polish)

func _inlay(dial: Vector2,well: Vector2) -> void:
	# Fine paired bands fork toward the hotel, the pass and the low bridge.
	# They lie below the shared 9 mm sweep echo.
	var drive := PackedVector2Array([
		Vector2(-2.25,3.4),Vector2(-6.2,1.95),Vector2(-11.7,-0.35),Vector2(-19.7,0.9),
		Vector2(-24.6,-0.85),Vector2(-25.6,-5.75),Vector2(-21,-10.4),Vector2(-16.4,-14.4),
		Vector2(-8.15,-20.85),Vector2(-2,-23.65),Vector2(4,-24.25),Vector2(12,-24.8),
		Vector2(19,-24.4),Vector2(24,-21.5),Vector2(28.9,-15.6),Vector2(29.45,-9),
		Vector2(26.4,-4.3),Vector2(23.3,-2.55),Vector2(14.75,-0.55),
		Vector2(10.65,-0.6),Vector2(6,1.6),Vector2(2.25,3.4)])
	_route(drive,W.GOLD)
	_route(PackedVector2Array([Vector2(4.9,2.18),Vector2(6.8,-2.35),
		Vector2(7.75,-7.4),Vector2(11.6,-8.55),Vector2(14.6,-10.3),
		Vector2(21.8,-15.7),Vector2(25.35,-18.9)]),W.AQUA)
	_route(PackedVector2Array([Vector2(-4.9,2.49),Vector2(-6.6,-2.9),
		Vector2(-7.8,-9.4),Vector2(-7.91,-15.1),Vector2(-8.15,-20.85)]),W.GOLD)
	# Two short returns behind the south lounges come back to the dock
	# without requiring a three-point turn between a table and a rail.
	for side: int in [-1,1]:
		_route(PackedVector2Array([Vector2(side*1.99,7.65),Vector2(side*6.7,7.86),
			Vector2(side*11.94,7.78),Vector2(side*15.2,4.9),Vector2(side*15.47,1.78),
			Vector2(side*14.11,-0.39)]),W.GOLD)
	# The compass and the two smaller turning roses align with the clock.
	_compass(Vector3(0,0.003,3.4),2.32)
	_compass(Vector3(0,0.003,-3.84),1.84)
	# Two mirrored ogees join the medallions along the central approach.
	# The glowing centre thread remains below the brush echo.
	for side: int in [-1,1]:
		var start := Vector3(side*2.32,.004,3.4)
		var end := Vector3(side*1.84,.004,-3.84)
		var p := start
		var steps := 12 if _w.low else 32
		for j in steps:
			var q := start.bezier_interpolate(Vector3(side*5.58,.004,-.37),
				Vector3(side*.33,.004,-.56),end,(j+1.0)/steps)
			_w.line(p,q,.038,W.LIGHT)
			_w.line(p+X*side*.103,q+X*side*.103,.023,W.GOLD)
			if j*4==steps or j*4==steps*3:
				_w.rose(p+Y*.001,X,-Z,.191,W.LIGHT,W.GOLD)
			p = q
	_compass(Vector3(1,0.003,-24.2),1.47)
	_compass(Vector3(28.9,0.003,-15.6),1.43)
	for i in 2:
		_w.arc(W.ground(dial,0.003),X,-Z,5.55+i*0.12,0.035,W.GOLD,0,TAU,96)
		_w.arc(W.ground(well,0.003),X,-Z*0.87,3.15+i*0.1,0.035,W.GOLD,0,TAU,64)
	# Short lozenges pick out the two constant-radius driving lines.
	_circuit(dial,7.5,48)
	_circuit(well,5.2,32)
	for k in 48:
		var a := k*TAU/48.0
		var center := W.ground(dial,0.0036)+(X*cos(a)+Z*sin(a))*5.95
		if k%4==0:
			_w.rose(center,X,-Z,0.19)
		else:
			_w.line(center,center+(X*cos(a)+Z*sin(a))*0.11,0.035,W.EDGE)
	# A brass docking outline clears the real wheels, with an open nose.
	for side: int in [-1,1]:
		var back := Vector3(1.16+side*0.784,0.003,8.00)
		_w.line(back,back-Z*2.62,0.033,W.EDGE)
		_w.line(back,back-X*side*0.78,0.033,W.GOLD)
		_w.line(back-Z*2.62,back-Z*2.62-X*side*0.28,0.045,W.LIGHT)

func _circuit(center: Vector2,radius: float,count: int) -> void:
	var pivot := W.ground(center,0.0042)
	for i in count:
		var dir := X.rotated(Y,TAU*i/count)
		var axis := Y.cross(dir)
		var foot := pivot+dir*radius
		var size := 0.192 if i%4==0 else 0.103
		_w.tri(foot-axis*size,foot+dir*0.046,foot+axis*size,W.GOLD)
		_w.tri(foot-axis*size,foot+axis*size,foot-dir*0.046,W.EDGE)

func _route(points: PackedVector2Array,accent: Color) -> void:
	for i in range(1,points.size()):
		var a := points[i-1]
		var b := points[i]
		var before := points[maxi(i-2,0)]
		var after := points[mini(i+1,points.size()-1)]
		var p := W.ground(a,0.0019)
		var n := 5 if _w.low else 10
		for j in n:
			var q := W.ground(a.cubic_interpolate(b,before,after,(j+1.0)/n),0.0019)
			var right := p.direction_to(q).cross(Y)
			_w.line(p,q,0.039,accent)
			_w.line(p+right*0.126,q+right*0.126,0.018,W.GOLD)
			p = q
		_w.rose(p+Y*0.0006,X,-Z,0.164)

func _compass(at: Vector3,r: float) -> void:
	_w.arc(at,X,-Z,0.83*r,0.16*r,W.TEAL,0,TAU,80)
	for f: float in [0.23,0.54,0.75,0.91,1.0]:
		_w.arc(at+Y*0.001,X,-Z,r*f,0.016*r,W.GOLD,0,TAU,80)
	for j in 48:
		var axis := X.rotated(Y,j*TAU/48.0)
		var p := at+Y*0.001+axis*r*0.83
		if j%6==0:
			_w.rose(p+axis*0.204*r,axis,axis.rotated(Y,PI*0.5),0.115*r,W.EDGE,W.GOLD)
		else:
			_w.line(p-axis*0.037*r,p+axis*0.037*r,0.014*r,W.EDGE)
	_w.arc(at+Y*.0014,X,-Z,.941*r,.009*r,W.LIGHT,0,TAU,80)
	_w.rose(at+Y*0.002,X,-Z,r*0.965,W.LIGHT,W.GOLD)
	_w.rose(at+Y*0.003,X,-Z,r*0.218,W.LIGHT,W.GOLD)

func _edge(loop: PackedVector2Array,hole: bool) -> void:
	for i in loop.size():
		var a := W.ground(loop[i-1])
		var b := W.ground(loop[i])
		var dir := a.direction_to(b)
		var inside := dir.cross(Y)*(-1.0 if hole else 1.0)
		var run := a.distance_to(b)
		_w.beam(a-Y*0.38,b-Y*0.38,0.23,W.SLATE,0.75)
		_w.beam(a-Y*0.16,b-Y*0.16,0.27,W.GOLD,0.072)
		_w.beam(a-Y*0.65,b-Y*0.65,0.27,W.BLUE,0.098)
		for off: float in [0.22,0.34]:
			_w.line(a+inside*off+Y*0.003,b+inside*off+Y*0.003,0.037,W.GOLD)
		# The hotel has its own foundation and the south wall seats all
		# three working bays. No bars or uprights across an interaction.
		if (a.z==10.0 and b.z==10.0) or (a.x+a.z==-37.0 and b.x+b.z==-37.0):
			continue
		var offset := inside*0.024
		var frame := Basis(dir,Y,dir.cross(Y))
		var count := ceili(run/1.61)
		var width := run/count
		var wing := "Well" if hole else ("West" if a.x+b.x<0 else "East")
		_stand(wing,"RailSection",Transform3D(frame*Basis.from_scale(Vector3(run,1,1)),(a+b)*0.5+offset))
		for k in count:
			var p := a+dir*k*width+offset
			_post(wing,p,frame,(i+k)%3==0)
			var center := p+dir*width*0.5
			_stand(wing,"RailMedallion",Transform3D(frame,center))
			if _w.low:
				continue
			# Struts reach from the ring of the medallion to either post.
			for side: int in [-1,1]:
				var turned := Basis(dir*side,Y,frame.z*side)
				_stand(wing,"RailBrace",Transform3D(turned*Basis.from_scale(Vector3(width*0.5-0.281,1,1)),
						center+dir*side*0.23))
		# The run that ends at the hotel wall closes with a newel of its own.
		if b.x+b.z==-37.0 and b.x<-29.0:
			_post(wing,b+offset,frame,true)
		if not hole:
			_viaduct(a,b)

func _stand(wing: String,part: String,at: Transform3D) -> void:
	if not _rails.has(wing):
		_rails[wing] = {}
	if not _rails[wing].has(part):
		_rails[wing][part] = []
	_rails[wing][part].append(at)

func _post(wing: String,at: Vector3,frame: Basis,lit: bool) -> void:
	_stand(wing,"RailPost",Transform3D(frame,at))
	var top := at+Y*0.966
	if lit:
		_stand(wing,"TerraceLamp",Transform3D(Basis.from_scale(Vector3.ONE*1.06),top))
		_w.glow(top+Y*0.246,0.81,Color("ff9c34"))
	else:
		_stand(wing,"RailKnob",Transform3D(frame,top))

# Cast parts repeat per wing, so a view skips the wings behind the player.
func _balustrades(parent: Node3D) -> void:
	for wing: String in _rails:
		for part: String in _rails[wing]:
			_w.repeat(parent,wing+part,part,_rails[wing][part])

# An open stone arcade underneath the bridge, visible from the returns.
func _viaduct(a: Vector3,b: Vector3) -> void:
	var d := a.direction_to(b)
	var n := ceili(a.distance_to(b)/6.8)
	var pitch := a.distance_to(b)/n
	for i in n:
		var base := a+d*pitch*i
		_w.beam(base-Y*0.69,base-Y*18.0,0.58,W.SLATE)
		_w.beam(base-Y*3.75,base-Y*4.14,0.81,W.STONE)
		var center := base+d*pitch*0.5-Y*3.77
		var prev := center+d*pitch*0.5
		for k in 10:
			var theta := (k+1)*PI/10.0
			var q := center+d*pitch*0.5*cos(theta)+Y*2.95*sin(theta)
			_w.quad(prev,q,Vector3(q.x,-0.69,q.z),Vector3(prev.x,-0.69,prev.z),W.SLATE)
			_w.beam(prev,q,0.25,W.STONE)
			prev = q

func _cut(well: Vector2,loop: PackedVector2Array) -> void:
	# The footbridge looks down into a real shaft of split turquoise ice.
	for i in loop.size():
		var a := W.ground(loop[i-1],-0.59)
		var b := W.ground(loop[i],-0.59)
		var c := W.ground(well,-9.3)
		_w.quad(a,b,b.lerp(c,0.64),a.lerp(c,0.64),W.AZURE if i%3==0 else W.ICE)
		_w.tri(a.lerp(c,0.64),b.lerp(c,0.64),c,W.MINT)
		var foot := W.ground(well,-6.4)+(a-b).normalized()*1.23
		_w.turn(foot,[Vector2(0.47,0),Vector2(0.275,3.5+sin(i)),
				Vector2(0,4.25+sin(i))],[W.ICE,W.FROST],6)

func _arrivals(parent: Node3D) -> void:
	# A burgundy sleeper-style vestibule behind the host's own station,
	# rear door, Polar arch and lobby door. All relief stays behind z=10.6,
	# except the short returns at both ends.
	_w.place(parent,"SouthWall")
	for x: float in [-10.14,-9.32,-5.61,-1.92,1.70,5.67,9.32,10.14]:
		_w.lamp(Vector3(x,4.585,10.968),1.23)
	_w.lanterns(parent,"SouthLamps")
	for x: float in [-4.55,-2.98]:
		_w.glow(Vector3(x,1.85,11.019),1.63,Color("ff902e"))
