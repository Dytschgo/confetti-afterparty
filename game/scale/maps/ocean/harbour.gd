extends "res://game/scale/maps/ocean/fittings.gd"
## One continuous deck. Split it at the real waterline and every foundation,
## then fit different finishes without putting a rectangular floor below it.
const DECK := preload("res://game/scale/deck.gdshader")
const GLAZE := preload("res://game/scale/maps/ocean/terminal_glaze.gdshader")
const HALL := 0
const YARD := 1
const PIER := 2
const ISLAND := 3
# The departures hall is dark slate-navy terrazzo; its champagne chips,
# brass strips and mirrored skylight live in terminal_glaze.gdshader.
const STONE := [Color("2f405a"),Color("728899"),Color("c28453"),Color("e7c792")]
const PARTS := ["DeparturesTerrazzo","FreightApron","CedarCauseway","LimestoneLanding"]


func build(host: Node3D, rim: PackedVector2Array, bases: Array[PackedVector2Array],
		clock: Vector2, east_posts: Array, still: bool) -> void:
	var paths: Array[PackedVector2Array] = [rim]
	paths.append_array(bases)
	var rows := PackedFloat32Array()
	for path in paths:
		for p in path:
			if not rows.has(p.y):
				rows.append(p.y)
	rows.sort()
	for finish in 4:
		_pave(paths,rows,finish)
		commit(host,PARTS[finish],_material(finish,still))
	_inlay(clock)
	commit(host,"CompassAndFlushRails")
	if not low:
		_window_light(host,bases,east_posts)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i+1)%rim.size()]
		# West and south are backed by the luggage gallery and lobby wall.
		if i==0 or i==rim.size()-1:
			continue
		_edge(a,b,i)
	frame = Transform3D.IDENTITY
	commit(host,"QuayWallsAndMoorings")


func _material(zone: int, still: bool) -> Material:
	if low:
		var matte := StandardMaterial3D.new()
		matte.albedo_color = STONE[zone]
		matte.roughness = 0.59
		matte.metallic = 0.08
		return matte
	# The host discovers the standard shader by identity to bind the live
	# height grid, intake, wave front and sweep ring on every deck section.
	var finish := ShaderMaterial.new()
	finish.shader = DECK
	finish.set_shader_parameter(&"venue",2)
	finish.set_shader_parameter(&"stone",STONE[zone])
	finish.set_shader_parameter(&"rim",Color("ffca79"))
	finish.set_shader_parameter(&"quiet_light",still)
	finish.set_shader_parameter(&"polished",zone==HALL)
	finish.set_shader_parameter(&"base_roughness",0.20 if zone==HALL else 0.56)
	finish.set_shader_parameter(&"base_metallic",0.22 if zone==HALL else 0.05)
	if zone==HALL:
		var glaze := ShaderMaterial.new()
		glaze.shader = GLAZE
		glaze.set_shader_parameter(&"still",still)
		finish.next_pass = glaze
	return finish


# Between any two adjacent vertex Zs the crossing order is constant.
# Even/odd spans leave every pedestal and cargo wall out of the paper deck.
func _pave(paths: Array[PackedVector2Array], rows: PackedFloat32Array, finish: int) -> void:
	for row in range(1,rows.size()):
		var z0 := rows[row-1]
		var z1 := rows[row]
		if z1-z0<0.000001:
			continue
		var cuts: Array[Vector3] = []
		for loop in paths:
			for i in loop.size():
				var a := loop[i-1]
				var b := loop[i]
				if minf(a.y,b.y)>z0 or maxf(a.y,b.y)<z1:
					continue
				var x0 := remap(z0,a.y,b.y,a.x,b.x)
				var x1 := remap(z1,a.y,b.y,a.x,b.x)
				cuts.append(Vector3((x0+x1)*0.5,x0,x1))
		cuts.sort()
		for j in range(0,cuts.size(),2):
			var left := cuts[j]
			var right := cuts[j+1]
			var mid := (z0+z1)*0.5
			var zone := HALL
			if mid < -27.8:
				zone = ISLAND
			elif mid < -18.65 and left.x>4.0:
				zone = PIER
			elif mid < -10.28:
				zone = YARD
			if zone!=finish:
				continue
			var a := Vector3(left.y,0,z0)
			var b := Vector3(left.z,0,z1)
			var c := Vector3(right.z,0,z1)
			var d := Vector3(right.y,0,z0)
			tri(a,b,c,WHITE)
			tri(a,c,d,WHITE)


func _inlay(clock: Vector2) -> void:
	var center := xyz(clock,0.002)
	band(center,X*2.83,-Z*2.83,0.60,NAVY,64)
	for r: float in [2.79,3.00,3.45,3.55]:
		band(center+Y*0.001,X*r,-Z*r,0.035,GOLD,64)
	for i in 24:
		var ray := X.rotated(Y,TAU*(i+0.5)/24.0)
		var p := center+ray*3.243+Y*0.002
		panel(p,ray*0.085,Y.cross(ray)*0.085,EDGE)
	# A compass rose embedded in the low central approach.
	var dial := Vector3(0.43,0.002,3.82)
	for r: float in [0.27,1.28,1.36,1.73]:
		band(dial,X*r,-Z*r,0.046,GOLD,52)
	for i in 16:
		var ray := X.rotated(Y,TAU*i/16.0)
		var side := Y.cross(ray)
		var tip := dial+ray*(1.705 if i%4==0 else (1.255 if i%2==0 else 0.802))
		var p := dial+ray*0.27
		tri(p,tip,p+side*0.108,NAVY)
		tri(p,p-side*0.108,tip,GOLD)
	# Long paired brass guide lines carry the eye to each open bay.
	for x: float in [-7.15,7.70]:
		for s: int in SIDES:
			var p := Vector3(x+1.03*s,0.002,-8.10)
			panel(p,Z*2.18,X*0.051,BRASS)
			panel(p+X*0.123*s,Z*2.18,X*0.021,GOLD)
	for x: float in [-10.95,0.65]:
		for s: int in SIDES:
			var p := Vector3(x+0.346*s,0.002,-19.23)
			panel(p,Z*3.32,X*0.093,IRON)
			panel(p+Y*0.001,Z*3.32,X*0.035,STEEL)
	# Painted landing target under the spreader, open at the corners.
	for s: int in SIDES:
		for f: int in SIDES:
			var corner := Vector3(-4.10+2.56*s,0.003,-19.05+1.34*f)
			panel(corner-X*0.55*s,Z*0.05,X*0.55,YELLOW)
			panel(corner-Z*0.42*f,Z*0.42,X*0.05,YELLOW)
	for section in 2:
		var a := Vector2(5.70,-18.65) if section==0 else Vector2(6.45,-22.80)
		var b := Vector2(6.45,-22.80) if section==0 else Vector2(5.20,-27.80)
		var w0 := 4.55 if section==0 else 4.60
		var w1 := 4.60 if section==0 else 4.80
		var n := 15 if section==0 else 18
		for i in n:
			var t := float(i)/n
			var start := xyz(a.lerp(b,t),0.003)
			var width := lerpf(w0,w1,t)
			panel(start+X*width*0.5,Z*0.009,X*width*0.50,OAK)
			if not low:
				for inset: float in [0.295,width-0.295]:
					var plug := start+Vector3(inset,0,-0.127)
					panel(plug,Z*0.022,X*0.022,BRASS)


# One depth-tested layer on bare tile. The bright bands follow the four
# panes per bay. The shadow strips use the deck's own foundation cuts.
func _window_light(host: Node3D, bases: Array[PackedVector2Array], posts: Array) -> void:
	var warm := Color(1.0,0.868,0.563,0.19)
	var faded := Color(warm,0.12)
	for bay in range(1,posts.size()-1):
		var start: float = posts[bay-1]
		var end: float = posts[bay]
		var width := (end-start)*0.25
		var ray := Vector3(-1,0,0.92)*minf(6.62,(10.02-end)/0.92)
		for pane in 4:
			var a := Vector3(12.94,0.005,start+width*pane+0.038)
			var b := a+Z*(width-0.076)
			_fade(a,b,a+ray*0.78,b+ray*0.78,warm,faded)
			_fade(a+ray*0.78,b+ray*0.78,a+ray,b+ray,faded,Color(warm,0.0))
	var shade := Color(0.041,0.077,0.145,0.47)
	for loop in bases:
		var a := Vector3.ZERO
		var b := Vector3.ZERO
		for i in loop.size()+1:
			var p := xyz(loop[i%loop.size()],0.006)
			var left := Y.cross(p-xyz(loop[i-1],0.006)).normalized()
			var right := Y.cross(xyz(loop[(i+1)%loop.size()],0.006)-p).normalized()
			var foot := p+(left+right)*(0.51/(1.0+left.dot(right)))+Vector3(-0.13,0,0.14)
			if i>0:
				_fade(a,p,b,foot,shade,Color(shade,0.0))
			a = p
			b = foot
	var glaze := StandardMaterial3D.new()
	glaze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glaze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glaze.cull_mode = BaseMaterial3D.CULL_DISABLED
	glaze.vertex_color_use_as_albedo = true
	glaze.vertex_color_is_srgb = true
	commit(host,"WindowLightAndFootShadows",glaze)


func _fade(a: Vector3, b: Vector3, c: Vector3, d: Vector3, start: Color, end: Color) -> void:
	var first := _vertices.size()
	_point(a,Y,start)
	_point(b,Y,start)
	_point(d,Y,end)
	_point(c,Y,end)
	_face(first,first+1,first+2,first+3)


func _edge(a: Vector2, b: Vector2, index: int) -> void:
	var along := xyz(a.direction_to(b))
	frame = Transform3D(Basis(along,Y,along.cross(Y)),xyz(a))
	var length := a.distance_to(b)
	var mid := (a+b)*0.5
	var pier := mid.y< -18.65 and mid.y> -27.8 and mid.x>4.0
	var island := mid.y< -27.8
	var indoor := mid.y> -10.28 and mid.x<13.2
	var skiff := is_equal_approx(mid.x,16.1)
	var color := OAK if pier else (SAND if island else STEEL)
	var c := X*length*0.5
	# A deep fascia, piles and cross braces are visible through the bend.
	var depth := 0.38 if pier else 1.96
	box(c-Y*depth*0.5-Z*0.093,Vector3(length+0.014,depth,0.186),color)
	box(c+Vector3(0,-0.17,-0.186),Vector3(length,0.09,0.102),BRASS if pier else IRON)
	box(c+Vector3(0,0.059,-0.026),Vector3(length,0.119,0.221),IVORY if island else color)
	var n := 1 if skiff else maxi(1,ceili(length/(2.25 if pier else 2.83)))
	for i in n:
		var p := X*(length*i/n)
		var q := X*(length*(i+1)/n)
		var post := p-Z*0.078
		var next := q-Z*0.078
		if pier:
			beam(post-Y*1.36,next-Y*0.33,0.14,OAK)
			beam(post-Y*0.33,next-Y*1.36,0.14,OAK)
		if not indoor:
			cast(MOORINGS,"Bollard",Transform3D(Basis(Y,1.7*i+index),post),OAK if pier else IRON)
			if (pier and i==0) or (index+i)%3==0:
				lantern(post+Y*1.00,0.93)
		else:
			drum(post,0.072,1.018,NAVY,10)
			drum(post+Y*0.91,0.104,0.093,GOLD,10)
		# Don't draw ropes through the helm or the stowed western stack.
		if skiff or (index==2 and i>0):
			continue
		if pier or island:
			cable(post+Y*0.781,next+Y*0.781,0.221,0.041,CORD)
		else:
			for h: float in [0.46,0.934]:
				rod(post+Y*h,next+Y*h,0.035 if h<0.8 else 0.049,GOLD if indoor else CORD,-1,8,false)
			if not low and not indoor:
				var fender := (post+next)*0.5+Vector3(0,-0.46,-0.184)
				arc(fender,X*0.302,Y*0.302,0.114,TYRE,20)
				for s: int in SIDES:
					rod(fender+X*0.20*s,fender+Vector3(s*0.241,0.47,0.124),0.028,IRON)
		if (i+index)%5==1 and length/n>1.6:
			life_ring((post+next)*0.5+Vector3(0,0.705,0.092),0.301)
