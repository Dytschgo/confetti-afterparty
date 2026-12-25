extends "res://game/scale/maps/neon/fabrication.gd"
## The two risers flank the doorway. The suspended microphone and equalizer
## clear the streak marquee at (0,5.72,-10.39), even from the rear aisle.

const Pour = preload("res://game/scale/maps/pour.gd")
const MICROPHONE = preload("res://assets/props/rebuild/neon_stage_mic.glb")
const DRUMS = preload("res://assets/props/rebuild/neon_drums.glb")
const GUITARS = preload("res://assets/props/rebuild/neon_guitars.glb")
const LOOKING_GLASS = preload("res://game/scale/maps/neon/looking_glass.gdshader")
const BEAM = preload("res://game/scale/maps/neon/spotlight.gdshader")
const LACQUER := Color("202143cf")
const RIG := Vector3(0,11.93,-8.72)
const RIG_RADIUS := 4.71
const FIXTURES := 28

func assemble(parent: Node3D,simple: bool,dock: PackedVector2Array,still: bool) -> void:
	low = simple
	_backdrop(dock)
	_headliner()
	_rig()
	for s: float in [-1.0,1.0]:
		_riser(s)
		_stairs(s)
		_line_array(s)
		_drapes(s)
	_band()
	_green_room()
	var stage := bake(parent,"TheBandstand")
	mount(stage,MICROPHONE,Transform3D(Basis.IDENTITY,Vector3(0,7.0,-9.69)))
	glow(parent,Vector3(-1.6,9.4,-6.6),Color("ffd68b"),7.3,2.6)
	var before := stage.mesh.get_surface_count()
	mount(stage,DRUMS,Transform3D(Basis.IDENTITY,Vector3(-4.55,1.052,-9.39)))
	# The drum solo hides this set behind its own.
	var drums: Array[Material] = []
	for i in range(before,stage.mesh.get_surface_count()):
		drums.append(stage.mesh.surface_get_material(i))
	stage.set_meta(Pour.LEAVE,drums)
	var glass := ShaderMaterial.new()
	glass.shader = LOOKING_GLASS
	var mirrors: Array[Transform3D] = []
	for j in 3:
		mirrors.append(_dressing_pose(j))
	mount_batch(stage,KIT,mirrors,"DressingMirror",glass)
	mount(stage,GUITARS,Transform3D(Basis.IDENTITY,Vector3(4.43,1.052,-9.37)))
	if not low:
		_spotlights(stage,still)
		glow(parent,Vector3(4.4,3.84,-8.1),Color("ff4094"),5.1,1.6)
		glow(parent,Vector3(-4.7,3.27,-8.3),Color("3cefff"),4.9,1.7)

func _backdrop(dock: PackedVector2Array) -> void:
	# Leave a real recess behind the door casing and the show display.
	var wall := dock.duplicate()
	wall[0].y = -11.04
	wall[1].y = -11.04
	plinth(dock,-0.19,-0.009,NAVY)
	plinth(wall,-0.03,6.98,INK)
	for y: float in [6.99,9.82]:
		beam(Vector3(-6.37,y,-11.42),Vector3(6.37,y,-11.42),0.118,BRONZE)
	for side: float in [-1.0,1.0]:
		for i in 3:
			var at := Vector3(side*(6.48-0.171*i),0,-10.99)
			var h := 9.62+0.243*i
			block(at+Y*h*0.5,Vector3(0.151,h,0.21),BRONZE)
			block(at+Y*h*0.5+Z*0.114,Vector3(0.042,h,0.041),GILT)
		for i in 12:
			var x := side*(1.245+0.406*i)
			var bottom := 6.67 if i<6 else 1.32
			var top := 9.89-1.51*absf(sin(i*0.872))-0.038*i
			var height := top-bottom
			var segments := maxi(3,floori(height/0.34))
			var setback := 0.155 + 0.14 * (i%3)
			beam(Vector3(x,bottom,-10.89-setback),Vector3(x,top,-10.89-setback),0.072,GOLD)
			for j in segments:
				var y := bottom+height*(j+0.5)/segments
				var tint := CYAN.lerp(LILAC,smoothstep(2.0,6.7,y)).lerp(PINK,smoothstep(6.5,9.2,y))
				tint = tint.darkened(0.09 if j+1<segments else 0.0)
				var bar := Vector3(x,y,-10.96-setback)
				block(bar,Vector3(0.295,0.815*height/segments,0.192),NAVY)
				panel(bar+Z*0.098,X*0.134,Y*(0.366*height/segments),tint)
		# The central leaf has its own title and frame. Brass side fins
		# continue upwards to carry the live marquee without covering it.
		for j in 3:
			var x := side*(2.149+0.11*j)
			block(Vector3(x,2.27,-10.791),Vector3(0.082,4.54,0.152),GOLD if j!=1 else PEACH)
	block(Vector3(0,4.442,-10.72),Vector3(7.85,0.152,0.53),BRONZE)
	block(Vector3(0,4.481,-10.432),Vector3(7.72,0.036,0.048),PEACH)

func _headliner() -> void:
	# A three-tier drum suspended above the live 24-pull display and doors.
	# The dark recess carries a lit acoustic grille when the show is absent.
	for tier in 3:
		var at := Vector3(0,6.762+0.091*tier,-10.34)
		var radius := 4.19-0.273*tier
		var axes := Basis.IDENTITY.scaled(Vector3(1.0,1.0,0.48))
		drum(at,radius,0.091,LACQUER,52,axes)
		ring(at,radius,0.077,0.063,CYAN if tier != 1 else PINK,52,axes)
	for i in range(-9,10):
		var x := i*0.399
		var h := 0.42+1.14*absf(cos(i*0.72))
		block(Vector3(x,5.615,-10.723),Vector3(0.36,2.077,0.15),NAVY)
		for j in 6:
			var tint := CYAN.lerp(PINK,j/5.0)
			panel(Vector3(x,5.55+(j-2.5)*h/6.0,-10.641),X*0.139,Y*h*0.06,tint)
	# The outer gold arch and inset bars sit behind the actual door leaf.
	for i in 3:
		var centre := Vector3(0,2.67,-10.613-0.06*i)
		var width := 1.61+0.213*i
		var hue := CYAN if i == 0 else (PINK if i == 2 else GOLD)
		arc(centre,X*width,Y*(1.176+0.21*i),0,PI,0.082,0.078,hue,28)
		for s: float in [-1.0,1.0]:
			block(centre+Vector3(s*width,-1.304,0),Vector3(0.077,2.641,0.079),hue)
	for i in range(-7,8):
		var x := i*0.194
		var h := 2.65+0.84*cos(x)
		block(Vector3(x,h*0.5,-10.946),Vector3(0.147,h,0.124),PLUM if i%2 == 0 else PETROL)
		for j in 4:
			var y := 0.191+j*0.226+0.369*absf(sin(i*0.709))
			block(Vector3(x,y,-10.871),Vector3(0.118,0.114,0.032),CYAN.lerp(LILAC,j*0.33))
	star(Vector3(0,2.457,-10.772),0.782,0.108,GOLD)
	star(Vector3(0,2.457,-10.704),0.659,0.057,PINK)
	star(Vector3(0,2.457,-10.664),0.467,0.042,PLUM)
	for side: float in [-1.0,1.0]:
		# The VIP boxes flank the stage behind the two sets of instruments.
		var arch_top := Vector3(side*4.59,3.16,-10.524)
		arc(arch_top,X*1.659,Y*1.46,0,PI,0.302,0.157,LACQUER)
		arc(arch_top+Z*0.09,X*1.661,Y*1.46,0,PI,0.087,0.061,PINK if side>0 else CYAN)
		for k: float in [-1.0,1.0]:
			var at := arch_top+X*k*1.66
			beam(at,at-Y*2.12,0.142,GOLD)
			beam(at+Z*0.08,at+Z*0.08-Y*2.12,0.058,PINK if side>0 else CYAN)

func _fixture_offset(i: int) -> Vector3:
	var a := TAU*i/FIXTURES
	return Vector3(cos(a),0,sin(a))*RIG_RADIUS

func _spotlights(stage: MeshInstance3D,still: bool) -> void:
	var haze := SurfaceTool.new()
	haze.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := ShaderMaterial.new()
	material.shader = BEAM
	material.set_shader_parameter(&"still",still)
	var targets := [Vector3(-4.51,1.17,-8.86),Vector3(-0.57,7.08,-9.05),
			Vector3(1.17,7.14,-9.13),Vector3(4.58,1.19,-8.89)]
	var colors := [Color("70dcff"),Color("ffca86"),Color("ffc6a8"),Color("ff82bb")]
	var fixtures := [12,10,4,2]
	for i in fixtures.size():
		var mouth := RIG+_fixture_offset(fixtures[i])-Y*0.68
		var focus: Vector3 = targets[i]
		var direction := mouth.direction_to(focus)
		var right := direction.cross(Y).normalized()
		var up := right.cross(direction)
		for j in 20:
			var a := TAU*j/20.0
			var b := TAU*(j+1)/20.0
			var first := right*cos(a)+up*sin(a)
			var next := right*cos(b)+up*sin(b)
			for k: int in [0,1,2,1,3,2]:
				var tail := k >= 2
				var radial := first if k%2 == 0 else next
				haze.set_color(colors[i])
				haze.set_uv(Vector2(float(tail),float(i)))
				haze.set_normal(radial)
				haze.add_vertex(focus+radial*1.12 if tail else mouth+radial*0.19)
		var spot := SpotLight3D.new()
		spot.position = mouth
		spot.basis = Basis.looking_at(direction,Y)
		spot.light_color = colors[i]
		spot.light_energy = 3.15
		spot.spot_range = mouth.distance_to(focus)+2.6
		spot.spot_angle = 18.0
		spot.spot_attenuation = 1.25
		stage.add_child(spot)
	haze.index()
	Mould.pour(haze,stage.mesh as ArrayMesh,material)

func _rig() -> void:
	var centre := RIG
	var radius := RIG_RADIUS
	var count := FIXTURES
	ring(centre,radius,0.129,0.132,GILT,56)
	ring(centre+Y*0.48,radius,0.127,0.118,GOLD,56)
	ring(centre+Y*0.46,radius-0.13,0.048,0.055,PINK,56)
	ring(centre-Y*0.2,2.19,0.071,0.073,CYAN,48)
	for i in count:
		var a := TAU*i/count
		var b := TAU*(i+1)/count
		var unit := Vector3(cos(a),0,sin(a))
		var p := centre+unit*radius
		var q := centre+Vector3(cos(b),0,sin(b))*radius
		beam(p,q+Y*0.48,0.058,GOLD)
		beam(p+Y*0.48,q,0.034,STEEL)
		if i%4 == 0:
			beam(p+Y*0.48,p+Y*3.87,0.036,BRONZE)
			beam(p,centre+unit*2.19-Y*0.2,0.057,BRONZE)
		if i%2:
			continue
		var axes := Basis(Y,a*-1.0)*Basis(Z,-0.344)
		var head := p-Y*0.349
		drum(head,0.319,0.523,INK,16,axes)
		drum(head-axes.y*0.24,0.33,0.097,GOLD,18,axes)
		drum(head-axes.y*0.302,0.269,0.06,BULB,18,axes)
		if not low:
			ring(head-axes.y*0.335,0.188,0.012,0.011,PEACH,16,axes)
			for s: float in [-1.0,1.0]:
				beam(p+axes.z*s*0.34,head+axes.z*s*0.34,0.065,GOLD)

func _line_array(side: float) -> void:
	var top := Vector3(7.15*side,10.87,-8.28)
	for x: float in [-0.47,0.47]:
		beam(top+X*x,top+X*x+Y*4.44,0.029,GOLD)
	for j in 6:
		var angle := 0.099*j
		var at := top-Y*(0.63*j)-Z*(0.066*j*j*0.5)
		frame = Transform3D(Basis(Y,-side*0.27)*Basis(X,angle),at)
		block(Vector3.ZERO,Vector3(1.19,0.606,0.72),BLACK)
		block(Z*0.373,Vector3(1.103,0.525,0.037),NAVY)
		for s: float in [-1.0,1.0]:
			drum(Vector3(s*0.304,0,0.40),0.191,0.032,INK,12,FRONT)
			block(Vector3(s*0.586,0,0.351),Vector3(0.034,0.574,0.064),GOLD)
			if not low:
				for y: float in [-0.189,0.189]:
					drum(Vector3(s*0.597,y,0),0.057,0.034,GILT,8,SIDE)
		block(Vector3(0,-0.208,0.404),Vector3(0.108,0.032,0.022),PEACH)
	frame = Transform3D.IDENTITY

func _riser(side: float) -> void:
	var x := 4.55*side
	var path := PackedVector2Array([Vector2(x-2.11,-11.04),Vector2(x+2.11,-11.04),
			Vector2(x+2.11,-8.14),Vector2(x+1.59,-7.88),Vector2(x-1.59,-7.88),Vector2(x-2.11,-8.14)])
	plinth(path,-0.09,0.89,NAVY)
	plinth(path,0.89,1.00,BRONZE)
	plinth(path,1.00,1.043,LACQUER)
	for i in range(2,5):
		var a := on_floor(path[i])
		var b := on_floor(path[i+1])
		for h: float in [0.14,0.36,0.68,0.88,1.01]:
			var rim := CYAN if h == 0.68 else (PINK if h == 0.36 else GILT)
			beam(a+Y*h,b+Y*h,0.071,rim,0.093)
		for j in range(1,ceili(a.distance_to(b)/0.35)):
			var p := a.lerp(b,j/ceilf(a.distance_to(b)/0.35))
			beam(p+Y*0.19,p+Y*0.60,0.022,BRONZE)
	for edge: float in [-1.0,1.0]:
		var x_edge := x+2.11*edge
		beam(Vector3(x_edge,0.68,-10.99),Vector3(x_edge,0.68,-8.14),0.051,CYAN,0.067)
		post(Vector3(x+1.949*edge,1.044,-8.37),0.49)
	for radius: float in [1.17,1.23]:
		arc(Vector3(x,1.049,-9.37),X*radius,-Z*radius,0,TAU,0.034,0.006,
				PINK if side<0 else CYAN,42)

func _stairs(s: float) -> void:
	# Flight to the performers' side of the handrail. The public route
	# stays on level tile outside the brass newels and under the curtains.
	var front := Vector3(s*7.15,0,-7.97)
	var count := 7
	var rise := 1.043/count
	var run := 2.36/count
	for i in count:
		var height := rise*(i+1)
		var at := front-Z*run*(i+0.5)
		block(at+Y*height*0.5,Vector3(0.976,height,run),NAVY)
		block(at+Y*(height-0.018),Vector3(0.976,0.033,run),SLATE)
		block(at+Vector3(0,height-0.031,run*0.5),Vector3(0.905,0.047,0.023),CYAN)
		block(at+Vector3(0,height-0.102,run*0.5),Vector3(0.931,0.012,0.014),BRONZE)
		if i%2 == 0:
			post(at+X*s*0.422+Y*height,0.776,i == 0 or i == count-1)
	var start := front+Vector3(s*0.422,rise,-run*0.5)
	var end := start+Vector3(0,rise,-run)*(count-1)
	for h: float in [0.39,0.749]:
		beam(start+Y*h,end+Y*h,0.051,GILT)
		beam(end+Y*h,end+Y*h-X*s*0.913,0.052,GOLD)
	post(end-X*s*0.913,0.776)

func _drapes(s: float) -> void:
	# A high swag frames the through route. The gathered ends sit against
	# the scene dock, with the full width of the opening free at eye height.
	var centre := Vector3(s*9.48,3.18,-10.74)
	arc(centre,X*2.904,Y*1.59,0,PI,0.42,0.67,NAVY,28)
	arc(centre+Z*0.355,X*2.91,Y*1.63,0,PI,0.088,0.071,CYAN,28)
	arc(centre+Z*0.335,X*2.91,Y*1.42,0,PI,0.076,0.069,GOLD,28)
	for k in 14:
		var a := PI*(k+0.5)/14.0
		bulb(centre+Vector3(cos(a)*2.90,sin(a)*1.573,0.354),0.048)
	place(KIT,"CurtainRight" if s>0 else "CurtainLeft")

func _band() -> void:
	frame = Transform3D(Basis.IDENTITY,Vector3(-4.55,1.052,-9.39))
	for s: float in [-1.0,1.0]:
		place(KIT,"Monitor",Transform3D(Basis(Y,-s*0.298),Vector3(s*1.314,-0.008,0.945)))
	frame = Transform3D(Basis.IDENTITY,Vector3(4.55,1.044,-9.35))
	place(KIT,"Monitor",Transform3D(Basis(Y,0.24),Vector3(-1.313,0,0.925)))
	place(KIT,"Monitor",Transform3D(Basis(Y,-0.24),Vector3(1.223,0,0.91)))
	place(KIT,"Amplifier",Transform3D(Basis.IDENTITY,Vector3(1.35,0,-0.84)))
	place(KIT,"RoadCase",Transform3D(Basis.IDENTITY,Vector3(-1.105,0,-0.819)))
	# Vocal mic on a boom between the guitar stands.
	place(KIT,"MicStand",Transform3D(Basis.IDENTITY,Vector3(0.311,0,0.504)))
	frame = Transform3D.IDENTITY

func _dressing_pose(j: int) -> Transform3D:
	return Transform3D(Basis(Y,PI),Vector3(0,0,-13.85))*Transform3D(Basis.IDENTITY,X*(3.36*(j-1)))

func _green_room() -> void:
	for j in 3:
		frame = _dressing_pose(j)
		place(KIT,"DressingTable")
		place(KIT,["DressingRoses","DressingWig","DressingHat"][j])
	frame = _dressing_pose(1)
	block(Vector3(0,5.107,0.088),Vector3(10.54,0.187,0.203),GOLD)
	block(Vector3(0,5.111,0.196),Vector3(10.49,0.052,0.041),PINK)
	frame = Transform3D.IDENTITY
