extends "res://game/scale/maps/ocean/fittings.gd"
## The ocean liner lies outside the packet boat's entire outbound curve.
## No props are placed between the east lookout and its departure channel.
const SKY := preload("sky.gdshader")
const WAVES := preload("water.gdshader")
const GLASS := Color("346387")
const LINER := preload("res://assets/props/rebuild/ocean_liner.glb")
const BERTH := Transform3D(Vector3(0.685868,0,0.727726),Vector3.UP,Vector3(-0.727726,0,0.685868),Vector3(36.5,WATER,-16.35))
## The two rocks left out of the ring are the harbour mouth.
const MOUTH := [9,10]
var _sea := ShaderMaterial.new()
var _birds: MeshInstance3D
var _buoys: MeshInstance3D


func build(host: Node3D) -> void:
	var sky := ShaderMaterial.new()
	sky.shader = SKY
	sky.set_shader_parameter(&"simple",low)
	var dome := SphereMesh.new()
	dome.radius = 136.0
	dome.height = 272.0
	dome.radial_segments = 40
	dome.rings = 20
	_install(host,"SummerSky",dome,sky)
	_sea.shader = WAVES
	_sea.set_shader_parameter(&"simple",low)
	var water := PlaneMesh.new()
	water.size = Vector2(288,288)
	water.subdivide_width = 52 if low else 126
	water.subdivide_depth = water.subdivide_width
	_install(host,"Roadstead",water,_sea).position = Vector3(0,WATER,-14)
	# sailing.gd loads her and takes her out through the harbour mouth.
	# Her stairs lift for that, and the pontoon stays on its piles.
	var ship := art_instance(host,LINER,"OceanLiner",Transform3D.IDENTITY,"Liner")
	ship.transform = BERTH
	art_instance(ship,LINER,"Gangway",Transform3D.IDENTITY,"Gangway")
	art_instance(host,LINER,"Pontoon",Transform3D.IDENTITY,"Pontoon").transform = BERTH
	_far_quay()
	commit(host,"DistantPort")
	_rocks()
	commit(host,"SeaRocks",_stone)
	_channel()
	_buoys = commit(host,"ChannelMarks")
	_gulls()
	_birds = commit(host,"HarbourGulls")


func advance(seconds: float) -> void:
	_sea.set_shader_parameter(&"clock",seconds)
	_buoys.position.y = 0.047*sin(seconds*1.26)
	_birds.rotation.y = seconds*0.033
	_birds.position.y = 0.34*sin(seconds*0.64)


func _install(host: Node3D, title: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
	return part


func _far_quay() -> void:
	# Silhouettes on the opposite bank, with open trussed jibs above the
	# warehouses. The near crane and the distant wharf share a paint scheme.
	frame = Transform3D(Basis(Y,1.05),Vector3(-42.64,WATER,-28.75))
	box(Vector3(0,-0.45,0),Vector3(59.0,2.82,7.0),IRON)
	for i in 9:
		var x := -25.0+i*6.2
		var h := 3.76+0.70*cos(i*2.023)
		var p := Vector3(x,0.957,-0.9)
		box(p+Y*h*0.50,Vector3(5.97,h,4.8),STEEL if i%2 else SAND)
		tri(p+Vector3(-3,h,2.40),p+Vector3(3,h,2.40),p+Vector3(0,h+1.5,2.40),IVORY)
		for s: int in SIDES:
			var ridge := p+Y*(h+1.52)
			var eave := p+Vector3(3.14*s,h,0)
			quad(ridge-Z*2.56,eave-Z*2.56,eave+Z*2.56,ridge+Z*2.56,RED)
			beam(eave+Z*2.58,ridge+Z*2.58,0.22,IVORY)
			beam(p+Vector3(2.93*s,0,2.42),p+Vector3(2.93*s,h,2.42),0.26,IVORY)
		beam(p+Vector3(-3,h,2.44),p+Vector3(3,h,2.44),0.17,IVORY)
		# A loading door with a canopy, and the hoist beam over it.
		panel(p+Vector3(0,h*0.24,2.415),X*0.92,Y*h*0.22,NAVY)
		for j in 4:
			panel(p+Vector3(0,h*(0.08+0.105*j),2.43),X*0.86,Y*0.028,STEEL if i%2==0 else SAND)
		box(p+Vector3(0,h*0.49,2.74),Vector3(2.5,0.11,0.74),RED)
		beam(p+Vector3(0,h+0.95,2.3),p+Vector3(0,h+0.95,3.5),0.17,INK)
		for j in 5:
			panel(p+Vector3(1.03*(j-2),h*0.68,2.413),X*0.386,Y*0.46,LAMP if j%3==0 else NAVY)
	for i in 3:
		var p := Vector3(-18+i*17,1.032,2.62)
		var h := 9.6+1.87*i
		for s: int in SIDES:
			beam(p+X*s*1.243,p+Y*h+X*s*0.58,0.407,ORANGE)
		var head := p+Y*h
		box(head,Vector3(2.847,1.35,1.606),ORANGE)
		box(head+Y*0.54+Z*0.848,Vector3(1.884,0.843,0.717),GLASS)
		var a := head+Vector3(-4.8,-0.701,-1.764)
		var b := head+Vector3(8.71,2.326,4.482)
		var tip := head+Y*4.469
		beam(head,tip,0.268,ORANGE)
		rod(a,tip,0.054,INK)
		rod(tip,b,0.054,INK)
		for h2: float in [0.0,0.814]:
			beam(a+Y*h2,b+Y*h2,0.166,ORANGE)
		for j in 14:
			var p0 := a.lerp(b,j/14.0)+Y*(j%2)*0.814
			var p1 := a.lerp(b,(j+1)/14.0)+Y*((j+1)%2)*0.814
			beam(p0,p1,0.103,YELLOW)
		for s: int in SIDES:
			rod(b+X*s*0.46,b+X*s*0.46-Y*4.67,0.042,INK)
		# A ribbed container in its spreader.
		var crate := b-Y*5.42
		var skin := RED if i%2 else YELLOW
		box(crate,Vector3(3.30,1.44,1.44),skin.darkened(0.16))
		for j in 11:
			for s: int in SIDES:
				box(crate+Vector3(-1.45+0.29*j,0,0.735*s),Vector3(0.15,1.32,0.06),skin)
		for u: int in SIDES:
			for s: int in SIDES:
				beam(crate+Vector3(-1.70,0.72*u,0.72*s),crate+Vector3(1.70,0.72*u,0.72*s),0.11,INK)
				beam(crate+Vector3(1.68*u,-0.72,0.72*s),crate+Vector3(1.68*u,0.72,0.72*s),0.11,INK)
		box(crate+Y*0.84,Vector3(2.4,0.13,0.5),INK)
	frame = Transform3D.IDENTITY


func _rocks() -> void:
	# Twin limestone abutments and a true sea arch with water visible
	# through its throat from the west side of the island and the pier.
	var stone := Color("8495a3")
	frame = Transform3D(Basis(Y,0.36),Vector3(-13.76,WATER-0.53,-49.75))
	cast(ROCKS,"SeaArch",Transform3D.IDENTITY,stone)
	for s: int in SIDES:
		rock("BoulderA",Vector3(s*13.6,0,2.5),Vector3(2.3,2.5,1.9),s*0.9,stone)
		rock("BoulderB",Vector3(s*9.2,0,4.0),Vector3(1.9,1.7,1.5),s*2.1,stone)
	rock("Stack",Vector3(18.4,0,0.6),Vector3(2.1,5.9,1.8),0.4,stone)
	frame = Transform3D.IDENTITY
	for i in 21:
		if i in MOUTH:
			continue
		var a := TAU*i/21.0
		var p := Vector3(sin(a)*70.0,-1.94,cos(a)*74.0-13.0)
		rock(["BoulderA","BoulderB"][i%2],p,Vector3(13.15,6.2+4.79*sin(i*1.71),10.46),i*2.49,Color("809ead"))
		if i%3==1:
			rock("BoulderB",p*Vector3(0.87,1,0.87),Vector3(7.615,3.425,4.962),i*1.457,stone)


func _channel() -> void:
	for i in 5:
		var pair := Vector3(-1.75-2.994*i,WATER,-27.15-i*4.741)
		for s: int in SIDES:
			var p := pair+Vector3(3.10*s,0,-1.56*s)
			var tint := RED if s<0 else Color("05ab72")
			drum(p-Y*0.13,0.546,0.332,tint,14,0.52)
			drum(p+Y*0.202,0.37,0.36,tint,14,0.294)
			drum(p+Y*0.562,0.294,0.276,WHITE,14,0.235)
			drum(p+Y*0.838,0.235,0.241,tint,14,0.178)
			drum(p+Y*1.071,0.284,0.092,tint,14)
			cast(MOORINGS,"LanternLow",Transform3D(Basis.from_scale(Vector3.ONE*0.783),p+Y*1.151))
			arc(p+Y*0.068,X*0.725,Z*0.631,0.036,SEA,18,0.42*i,4.97)


func _gulls() -> void:
	for i in (7 if low else 14):
		var a := i*2.371
		var p := Vector3(24.5*cos(a),12.96+1.92*sin(i*3.76),24.5*sin(a))
		var tangent := Vector3(-sin(a),0,cos(a))
		var span := tangent.cross(Y)
		var tail := p-tangent*0.33
		tri(tail,p-tangent*0.053+span*0.12,p+tangent*0.286,WHITE)
		tri(tail,p-tangent*0.053-span*0.12,p+tangent*0.286,WHITE)
		for s: int in SIDES:
			var elbow := p+span*s*0.466+Y*0.238
			var tip := p+span*s*0.949+Y*0.042-tangent*0.168
			quad(p-tangent*0.127,p+tangent*0.121,elbow+tangent*0.108,elbow-tangent*0.149,WHITE)
			tri(elbow+tangent*0.108,tip,elbow-tangent*0.149,WHITE)
			tri(elbow.lerp(tip,0.77)+tangent*0.044,tip+span*s*0.128,elbow.lerp(tip,0.77)-tangent*0.028,NAVY)
