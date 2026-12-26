extends "res://game/scale/maps/neon/fabrication.gd"
## The roof is an open lattice. The skyline, elevated railway and seating
## are real parallax layers seen between the ribs, including on the returns.
const GLASS = preload("res://game/scale/maps/neon/rail_glass.gdshader")
const Pour = preload("res://game/scale/maps/pour.gd")
const TOWERS := preload("res://assets/props/rebuild/neon_skyline_kit.glb")
const SEATS := preload("res://assets/props/rebuild/neon_seats.glb")
const Track = preload("res://game/scale/activities/neon/circuit_track.gd")
const CROWN := Vector3(1.0,0,-2.5)

var _glass := SurfaceTool.new()

func assemble(parent: Node3D,simple: bool,rim: PackedVector2Array,box_seats: PackedVector2Array) -> void:
	low = simple
	_viaduct()
	var skyline := bake(parent,"MidnightSkyline")
	_city(skyline)
	_roof()
	_railings(rim)
	_inlays()
	_glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lounges(box_seats)
	_south()
	_stands(parent)
	var hall := bake(parent,"NeonHall",true)
	var glazing := ShaderMaterial.new()
	glazing.shader = GLASS
	_glass.set_material(glazing)
	_glass.index()
	_glass.commit(hall.mesh as ArrayMesh)
	if not low:
		glow(parent,Vector3(0,3.3,-15.6),Color("ffb586"),7.8,2.15)
		glow(parent,Vector3(14,3.8,-8.4),Color("71dcff"),6.4,1.45)

func _city(skyline: MeshInstance3D) -> void:
	var kit := TOWERS.instantiate()
	# Show the sources to melt_models. At play time keep their distance levels.
	if skyline.get_parent().has_meta(Pour.PLAIN_BUILD):
		skyline.add_child(kit)
		return
	Pour.over(kit)
	var count := 24 if low else 36
	var track := Track.shared()
	for tower in 7:
		var poses: Array[Transform3D] = []
		for i in range(tower,count,7):
			var a := TAU*i/count
			var distance := 41.0+5.6*sin(3.15+i*5.42)
			# The kart circuit runs between the towers: step back from its road.
			while not track.clear_of(Vector2(sin(a),cos(a))*distance,4.6):
				distance += 1.5
			var at := Vector3(sin(a)*distance,-8.4,cos(a)*distance)
			var size := 1.04+0.18*sin(i*7.5)+0.12*cos(i*2.44)
			poses.append(Transform3D(Basis(Y,a+PI).scaled(Vector3.ONE*size),at))
		var part := kit.find_child("Tower%d" % tower,true,false) as MeshInstance3D
		# Opposite towers in one box would always draw at full detail.
		for start in range(0,poses.size(),2):
			var row := MultiMesh.new()
			row.transform_format = MultiMesh.TRANSFORM_3D
			row.mesh = part.mesh
			row.instance_count = mini(2,poses.size()-start)
			for j in row.instance_count:
				row.set_instance_transform(j,poses[start+j]*kit.transform*part.transform)
			var buildings := MultiMeshInstance3D.new()
			buildings.multimesh = row
			buildings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			skyline.add_child(buildings)
	kit.free()

func _viaduct() -> void:
	var count := 36
	var reach := 33.2
	var half := reach*tan(PI/count)
	for i in count:
		var a := TAU*i/count
		frame = Transform3D(Basis(Y,a+PI),Vector3(sin(a)*reach,0,cos(a)*reach))
		block(Y*5.44,Vector3(2*half+0.03,0.63,1.14),SLATE)
		block(Y*5.82,Vector3(2*half,0.108,1.27),GOLD)
		panel(Vector3(0,5.39,0.579),X*half,Y*0.043,PEACH)
		block(Vector3(-half,-1.35,0),Vector3(0.55,13.2,1.19),NAVY)
		if not low:
			arc(Y*3.18,X*half,Y*1.96,0,PI,0.31,0.85,SLATE,12)
			arc(Vector3(0,3.18,0.44),X*half,Y*1.96,0,PI,0.052,0.055,PEACH,12)
			block(Vector3(-half,4.53,0.625),Vector3(0.12,1.07,0.064),BULB)
		beam(Vector3(-half,5.9,0),Vector3(-half,7.35,0),0.07,BRONZE)
		bulb(Vector3(-half,7.35,0),0.136,PEACH)
	frame = Transform3D.IDENTITY

func _roof_point(a: float,pitch: float) -> Vector3:
	return CROWN + Vector3(30.7*cos(a)*cos(pitch),8.5+8.2*sin(pitch),23.4*sin(a)*cos(pitch))

func _roof() -> void:
	var ribs := 20
	var steps := 9 if low else 15
	for i in ribs:
		var a := TAU*i/ribs
		var foot := _roof_point(a,0)
		var radial := Vector3(cos(a),0,sin(a))
		beam(foot-Y*15.0,foot,0.53,NAVY)
		beam(foot-Y*10.0-radial*0.28,foot-radial*0.28,0.082,GOLD)
		for j in steps:
			var p := _roof_point(a,1.34*j/steps)
			var q := _roof_point(a,1.34*(j+1)/steps)
			beam(p,q,0.29,NAVY,0.37)
			var edge := -Y*0.19-radial*0.115
			beam(p+edge,q+edge,0.085,GOLD,0.084)
			if i%2 == 0 and j<steps*0.63:
				ribbon(LENS if i%4 == 0 else ACCENT)
				beam(p+edge-Y*0.052,q+edge-Y*0.052,0.048,CYAN)
				ribbon()
		for k in 5:
			var pitch := k*0.334
			beam(_roof_point(a,pitch),_roof_point(a+TAU/ribs,pitch),
					0.112 if k in [1,2,3] else 0.28,SLATE)
	ring(CROWN+Y*16.52,5.45,0.40,0.31,BRONZE,64)
	ring(CROWN+Y*16.347,5.44,0.092,0.049,PEACH,64)
	for i in 12:
		var a := TAU*i/12
		beam(CROWN+Y*16.5,CROWN+Y*16.5+Vector3(cos(a),0,sin(a))*5.6,0.084,NAVY)

func _railings(path: PackedVector2Array) -> void:
	for i in path.size():
		var a := on_floor(path[i-1])
		var b := on_floor(path[i])
		var centre := (a+b)*0.5
		beam(a-Y*0.32,b-Y*0.32,0.21,NAVY,0.65)
		# There is a deeper apron behind the doors and behind the booth
		# backs. Never put a rail across the counter or any door leaf.
		if centre.z>9.95 or (absf(absf(centre.x)-12.5)<0.01 and absf(centre.z)>3.0):
			continue
		beam(a+Y*0.086,b+Y*0.086,0.18,BRONZE,0.17)
		beam(a+Y*0.21,b+Y*0.21,0.104,GILT)
		beam(a+Y*0.62,b+Y*0.62,0.042,GOLD)
		beam(a+Y*0.97,b+Y*0.97,0.074,GILT)
		var count := maxi(1,ceili(a.distance_to(b)/1.78))
		for j in count:
			var p := a.lerp(b,float(j)/count)
			post(p,1.02,(j+i)%2 == 0)
			if not low:
				var q := p+(b-a)*0.5/count
				beam(q+Y*0.22,q+Y*0.96,0.035,BRONZE)
				drum(q+Y*0.61,0.064,0.094,GOLD,8)

func _inlays() -> void:
	var centre := Vector3(0,0.005,-0.5)
	for r: float in [3.02,3.16,3.53]:
		arc(centre,X*r,-Z*r,0,TAU,0.056 if r>3.2 else 0.026,0.003,GOLD,80)
	for i in 16:
		var a := i*PI/8
		var unit := Vector3(cos(a),0,sin(a))
		var cross := unit.cross(Y)
		var root := centre+unit*3.33
		face(root+unit*0.109,root-cross*0.072,root-unit*0.109,root+cross*0.072,GILT)
		if i%2 == 0:
			tri(centre+unit*0.67-cross*0.075,centre+unit*0.67+cross*0.075,centre+unit*2.76,GOLD)
	star(centre+Y*0.001,0.59,0.005,GOLD,Basis(X,-PI*0.5))
	for z: float in [1.85,-2.85]:
		stripe(Vector3(-21.29,0.006,z),Vector3(-14.98,0.006,z),0.038,GILT)
	for s: float in [-1.0,1.0]:
		for z: float in [-0.69,0.69]:
			var p := centre+Vector3(s*3.50,0,z)
			var q := centre+Vector3(s*12.44,0,z)
			stripe(p,q,0.036,GOLD)
			stripe(p+Z*z*0.19,q+Z*z*0.19,0.018,GOLD)
		for j in 3:
			var tip := centre+X*s*(10.71+0.37*j)
			for side: float in [-1.0,1.0]:
				stripe(tip,tip+Vector3(-s*0.17,0,side*0.19),0.058,GILT)
		for x: float in [1.46,1.56]:
			stripe(Vector3(x*s,0.005,-3.8),Vector3(x*s,0.005,-9.78),0.032,GOLD)
			stripe(Vector3(x*s,0.005,2.86),Vector3(x*s,0.005,8.95),0.032,GOLD)
		for j in 3:
			var z := -15.97+j*0.12
			stripe(Vector3(0,0.005,z),Vector3(s*5.33,0.005,z),0.034,GOLD)
			var turn := Vector3(s*(8.81-0.115*j),0.005,-12.36+j*0.12)
			stripe(Vector3(s*5.33,0.005,z),turn,0.034,GOLD)
			stripe(turn,Vector3(turn.x,0.005,-7.76),0.034,GOLD)

func _lounges(box_seats: PackedVector2Array) -> void:
	plinth(box_seats,-0.08,0.31,PETROL)
	plinth(box_seats,2.49,2.92,PETROL)
	for point: Vector2 in box_seats:
		var p := on_floor(point.lerp(Vector2(13.5,-5.7),0.13))
		beam(p+Y*.27,p+Y*2.52,.18,BRONZE)
	for i in box_seats.size():
		var a := on_floor(box_seats[i-1])
		var b := on_floor(box_seats[i])
		for h: float in [0.16,2.53,2.82]:
			beam(a+Y*h,b+Y*h,0.14,GOLD,0.107)
		beam(a+Y*2.66,b+Y*2.66,0.12,CYAN,0.062)
		beam(a+Y*3.86,b+Y*3.86,0.078,GILT)
		post(a+Y*2.91,0.99)
	_box_balcony()
	# Low glass balustrades run under the arches, opening both exhibit views.
	for side: float in [-1.0,1.0]:
		for end: float in [-1.0,1.0]:
			var north := end < 0
			var start := -10.90 if north else 3.02
			var stop := -4.02 if north else 8.08
			if side>0 and north:
				start = -8.05
			var width := stop-start
			frame = Transform3D(Basis(Y,-side*PI*0.5),Vector3(side*12.52,0,(start+stop)*0.5))
			var tint := CYAN if side<0 else PINK
			_vip_arch(width,0.16,tint)
			block(Vector3(0,0.108,-0.189),Vector3(width,0.22,0.32),NAVY)
			block(Vector3(0,0.223,-0.065),Vector3(width,0.042,0.082),tint)
			var spacing := width/4.0
			for j in 4:
				var x := -width*0.5+j*spacing
				post(Vector3(x,0.21,-0.113),0.66,false)
				var p := Vector3(x+0.07,0.24,-0.113)
				var q := Vector3(x+spacing-0.07,0.24,-0.113)
				_glass_panel(p,q)
			post(Vector3(width*0.5,0.21,-0.113),0.66,false)
			beam(Vector3(-width*0.5,0.834,-0.111),Vector3(width*0.5,0.834,-0.111),0.044,GILT)
	frame = Transform3D.IDENTITY

func _glass_panel(p: Vector3,q: Vector3) -> void:
	for point: Vector3 in [p,q,p+Y*0.57,q,q+Y*0.57,p+Y*0.57]:
		_glass.set_normal(frame.basis.z)
		_glass.add_vertex(frame*point)


func _vip_arch(width: float, sill: float, tint: Color) -> void:
	var half := width*0.435
	var spring := Vector3(0,3.977,-0.23)
	arc(spring,X*half,Y*1.31,0,PI,0.342,0.38,NAVY)
	arc(spring+Z*0.193,X*half,Y*1.31,0,PI,0.086,0.062,tint)
	arc(spring+Z*0.201,X*(half-0.134),Y*1.159,0,PI,0.054,0.058,GILT)
	for s: float in [-1.0,1.0]:
		var foot := Vector3(s*half,sill,-0.23)
		var top := spring+X*s*half
		beam(foot,top,0.344,NAVY)
		beam(foot+Z*0.18,top+Z*0.18,0.071,tint)
		for j in 4:
			var a := PI*(j+0.46)/8.1
			bulb(spring+Vector3(s*cos(a)*half,sin(a)*1.31,0.231),0.059)
	star(spring+Vector3(0,1.332,0.288),0.374,0.118,GOLD)
	star(spring+Vector3(0,1.332,0.368),0.259,0.068,BULB)

func _box_balcony() -> void:
	# A velvet box overlooking the star table. The entire loge, including
	# its canopy supports, stands on the closed north-east island.
	frame = Transform3D(Basis(Y,PI*0.5),Vector3(13.39,2.924,-5.63))
	var roof := Vector3(0,2.925,0.251)
	turn(roof,[Vector2(0,-0.115),Vector2(1.616,-0.115),Vector2(1.746,-0.053),
			Vector2(1.746,0.031),Vector2(1.661,0.132),Vector2(1.615,0.26),Vector2(0,0.297)],
			[MERLOT,GOLD,GILT,NAVY,BRONZE,PETROL],36)
	ring(roof-Y*0.125,1.322,0.051,0.046,PEACH,36)
	drum(roof-Y*0.142,0.482,0.089,GOLD,24)
	drum(roof-Y*0.211,0.359,0.063,BULB,24)
	for i in 14:
		var a := TAU*i/14
		bulb(roof+Vector3(cos(a)*1.54,-0.136,sin(a)*1.54),0.059)
	for s: float in [-1.0,1.0]:
		var foot := Vector3(s*1.22,0,-0.458)
		drum(foot+Y*1.383,0.104,2.801,GOLD,12)
		for j in 5:
			var offset := X*s*(0.092*j-0.204)
			var tie := foot+Y*1.01+offset*0.51+Z*0.177
			var top := foot+Y*2.812+offset*1.41+Z*0.079
			beam(foot+offset,tie,0.138,MERLOT)
			beam(tie,top,0.157,VELVET if j%2 else MERLOT)
		block(foot+Vector3(0,1.037,0.232),Vector3(0.356,0.099,0.103),GOLD)
	block(Vector3(0,0.243,-0.224),Vector3(1.991,0.417,0.663),MERLOT)
	for j in 5:
		var x := (j-2)*0.389
		block(Vector3(x,0.434,-0.196),Vector3(0.377,0.165,0.624),VELVET)
		block(Vector3(x,0.887,-0.534),Vector3(0.377,0.996,0.185),VELVET,Basis(X,-0.109))
		bulb(Vector3(x,0.945,-0.442),0.039,GOLD)
		bulb(Vector3(x,1.163,-0.469),0.039,GOLD)
	var table := Z*0.638
	drum(table+Y*0.441,0.047,0.882,BRONZE)
	drum(table+Y*0.897,0.36,0.057,GILT,20)
	for s: float in [-1.0,1.0]:
		var goblet := table+Vector3(s*0.139,0.928,0)
		turn(goblet,[Vector2(0.079,0),Vector2(0.018,0.026),Vector2(0.014,0.129),
				Vector2(0.089,0.205),Vector2(0.077,0.324),Vector2(0,0.324)],
				[GILT,STEEL,GILT,RED,MERLOT],10)
	frame = Transform3D.IDENTITY

func _south() -> void:
	frame = Transform3D(Basis(Y,PI),Z*11.31)
	block(-Y*0.094,Vector3(24.12,0.174,2.74),NAVY)
	block(Vector3(0,1.94,-0.27),Vector3(24.5,3.92,0.52),PETROL)
	for x: float in [-11.35,-4.00,4.00,11.35]:
		for u: float in [-0.34,0.0,0.34]:
			var height := 3.85-absf(u)*1.96
			block(Vector3(x+u,height*0.5,0.33),Vector3(0.323,height,0.66),NAVY)
			block(Vector3(x+u,height*0.5,0.68),Vector3(0.044,height,0.032),GOLD)
		# Opal bulkhead lamp in a stepped brass bezel.
		turn(Vector3(x,2.67,0.69),[Vector2(0.27,0),Vector2(0.27,0.05),Vector2(0.235,0.08),
				Vector2(0.235,0.12),Vector2(0.2,0.14),Vector2(0.175,0.11)],
				[GOLD,GILT,BRONZE,GILT,GOLD],28,FRONT)
		var opal := Color(BULB,GLOBE)
		turn(Vector3(x,2.67,0.69),[Vector2(0.178,0.11),Vector2(0.158,0.165),Vector2(0.112,0.205),
				Vector2(0.056,0.226),Vector2(0,0.232)],[opal,opal,opal,opal],28,FRONT)
	# The arches stand clear of the lit battens under the seating, on a dado
	# that runs between the four piers.
	for x: float in [-7.43,0.0,7.43]:
		place(KIT,"SouthArch",Transform3D(Basis.IDENTITY,Vector3(x,0,0.30)))
	for span: Vector2 in [Vector2(-7.675,6.36),Vector2(0,7.01),Vector2(7.675,6.36)]:
		var bays := roundi(span.y)
		var width := span.y/bays
		for i in bays:
			place(KIT,"Wainscot",Transform3D(Basis.from_scale(Vector3(width,1,1)),
					Vector3(span.x+(i-(bays-1)*0.5)*width,0,0.30)))
		block(Vector3(span.x,0.58,0.15),Vector3(span.y,1.12,0.31),INK)
	block(Vector3(0,3.94,0.14),Vector3(24.52,0.36,0.92),NAVY)
	ribbon(ACCENT)
	block(Vector3(0,3.94,0.628),Vector3(24.48,0.069,0.065),PINK)
	ribbon()
	frame = Transform3D.IDENTITY

func _stands(parent: Node3D) -> void:
	# Raked blocks are separated by stair aisles with illuminated nosings.
	for i in 4:
		frame = Transform3D(Basis(Y,PI),Vector3((i-1.5)*5.92,4.12,11.27))
		_seats(parent,7,5,"Velvet" if i%2 == 0 else "Teal")
	for side: float in [-1.0,1.0]:
		for i in 2:
			frame = Transform3D(Basis(Y,PI if side>0 else 0.0),
					Vector3(18.39+i*5.48,1.48,-0.5+side*6.86))
			_seats(parent,6,5,"Teal" if i%2 == 0 else "Petrol")
		for i in 2:
			frame = Transform3D(Basis(Y,PI if side>0 else 0.0),
					Vector3(-20.20+i*5.50,3.02,-0.5+side*7.93))
			_seats(parent,6,6,"Merlot" if i%2 == 0 else "Slate")
	frame = Transform3D.IDENTITY

func _seats(parent: Node3D,across: int,rows: int,dye: String) -> void:
	var chairs: Array[Transform3D] = []
	var length := 0.69*across+0.90
	block(Vector3(0,-1.42,-0.045),Vector3(length,2.84,0.41),NAVY)
	# Alternating illuminated ribs break up the dark gallery backs.
	for j in (7 if low else 13):
		var u := float(j)/(6.0 if low else 12.0)
		var x := (u-0.5)*(length-0.28)
		var h := 0.39+1.86*absf(sin(PI*u*2.0))
		block(Vector3(x,-1.502,0.178),Vector3(0.226,2.404,0.076),PLUM)
		block(Vector3(x,-1.508,0.225),Vector3(0.061,h,0.045),PINK if j%2 else CYAN)
	block(Vector3(0,-0.25,0.17),Vector3(length,0.12,0.086),GOLD)
	block(Vector3(0,-0.07,0.18),Vector3(length,0.048,0.10),PEACH)
	for j in rows:
		var at := Vector3(0,j*0.48,-j*0.74-0.34)
		block(at-Y*0.29,Vector3(length,0.58,0.77),INK)
		for i in across:
			chairs.append(frame*Transform3D(Basis.IDENTITY,at+X*((i-across*0.5)*0.69)))
		place(KIT,"SeatEnd",Transform3D(Basis.IDENTITY,at-X*(across*0.345+0.345)))
		var aisle := at+X*(length*0.5-0.412)
		block(aisle+Vector3(0,0.112,-0.18),Vector3(0.722,0.221,0.38),SLATE)
		block(aisle+Vector3(0,0.222,0.018),Vector3(0.704,0.046,0.044),PEACH)
		block(aisle+Vector3(0,-0.026,0.389),Vector3(0.704,0.048,0.044),BULB)
		if j%2 == 0:
			post(aisle+Vector3(0.23,0,0.20),0.88)
	var top := Vector3(0,rows*0.48,-rows*0.74)
	block(top+Y*0.355,Vector3(length,1.33,0.243),NAVY)
	block(top+Y*1.043,Vector3(length,0.103,0.316),GOLD)
	ribbon(ACCENT if dye in ["Velvet","Merlot"] else LENS)
	block(top+Vector3(0,0.91,0.133),Vector3(length,0.048,0.069),CYAN)
	ribbon()
	_chairs(parent,"Seat"+dye,chairs)

# One batch per block keeps the culling and the distance detail of the chairs.
func _chairs(parent: Node3D,variant: String,poses: Array[Transform3D]) -> void:
	var model := SEATS.instantiate()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = (model.find_child(variant,true,false) as MeshInstance3D).mesh
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i,poses[i])
	model.free()
	var block_of_seats := MultiMeshInstance3D.new()
	block_of_seats.multimesh = batch
	block_of_seats.material_override = finish()
	block_of_seats.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(block_of_seats)
