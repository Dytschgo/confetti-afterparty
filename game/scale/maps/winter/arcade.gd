extends RefCounted
## A planted viaduct crosses the falls, high enough to clear the tallest
## Winter pile. Its two island piers leave both routes to the apse open.
const Craft = preload("res://game/scale/maps/winter/craft.gd")
const Nursery = preload("res://game/scale/maps/winter/nursery.gd")
const Y := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
# Alpha is the finish index in cascade.gdshader: 0.5 falling, 0.8 pool, 1 foam.
const POOL := Color("1c8fa6cc")
const STREAM := [Color("72caff80"),Color("accfff80"),Color("43b6ef80"),Color("94edff80")]
const EAST := Vector3(6.70,4.68,4.34)
const CREST := Vector3(6.90,5.94,-5.87)
const WEST := Vector3(2.95,5.64,-10.92)
# Bedded slate with worn spillways under the two waterfall ribbons.
const ROCKERY := preload("res://assets/props/rebuild/winter_rockery.glb")
const PLANTER := preload("res://assets/props/rebuild/winter_planter.glb")
const ROCKERY_AT := Vector3(6.55,0.0,-9.85)
const CASCADE := preload("res://game/scale/maps/winter/cascade.gdshader")
## The falls own a frothy layered finish; layout.gd advances its clock.
var cascade: ShaderMaterial
var _c: Craft
var _g: Nursery
var _foam: MeshInstance3D

func build(parent: Node3D, craft: Craft, garden: Nursery, pool: PackedVector2Array, water: ShaderMaterial) -> void:
	_c = craft
	_g = garden
	_bank(pool)
	_crags(parent)
	_c.attach(parent,"RimeCliff")
	var ids := Geometry2D.triangulate_polygon(pool)
	for i in range(0,ids.size(),3):
		_c.tri(Craft.v(pool[ids[i]],0.237),Craft.v(pool[ids[i+2]],0.237),
			Craft.v(pool[ids[i+1]],0.237),POOL)
	_falls(Vector3(6.28,4.34,-8.70),1.0,1.36,1.94)
	_falls(Vector3(6.61,2.76,-11.28),-1.0,1.03,1.21)
	cascade = ShaderMaterial.new()
	cascade.shader = CASCADE
	cascade.set_shader_parameter("still",water.get_shader_parameter("still"))
	_foam.material_override = cascade
	_c.attach(parent,"TwinCascades",cascade)
	_viaduct(parent)
	_c.attach(parent,"CamelliaViaduct")
	_pavilion(EAST,1.28,true)
	_pavilion(Vector3(6.63,7.29,-9.72),1.34)
	_c.attach(parent,"HangingPavilions")

func _bank(loop: PackedVector2Array) -> void:
	for i in loop.size():
		var a := Craft.v(loop[i-1])
		var b := Craft.v(loop[i])
		_c.quad(a,b,b+Y*0.30,a+Y*0.30,Craft.DEEP)
		_c.beam(a+Y*0.063,b+Y*0.063,0.079,Craft.GOLD,0.074)
		_c.beam(a+Y*0.30,b+Y*0.30,0.152,Craft.STONE,0.105)
		_c.beam(a+Y*0.40,b+Y*0.40,0.084,Craft.JADE)
		_c.beam(a+Y*0.71,b+Y*0.71,0.084,Craft.GOLD)
		var count := ceili(a.distance_to(b)/0.52)
		for k in count:
			var q := a.lerp(b,float(k)/count)
			_c.beam(q+Y*0.28,q+Y*0.73,0.057,Craft.JADE)
		_c.box(b+Y*0.45,Vector3(0.17,0.83,0.17),Craft.JADE)
		_c.box(b+Y*0.83,Vector3(0.214,0.064,0.214),Craft.GOLD)
		if i%2==0:
			_g.light(b+Y*0.86,0.76)
		var inward := a.direction_to(b).cross(Y)
		var foot := a.lerp(b,0.5)+inward*0.31+Y*0.26
		_g.stone(foot,Vector3(0.33,0.30,0.36)*(0.92+0.10*sin(i*2.1)),i*2.4)
		if i%3!=0:
			_g.leaves(foot+Y*0.18,0.73,i*1.84)
			_g.flower(foot+Y*0.78-inward*0.11,0.184,-inward+Y*0.34,Nursery.POPPY if i%3==2 else Nursery.SNOW,i)

func _crags(parent: Node3D) -> void:
	# The terraced cliff is one sculpted piece. Its toes stay inside the
	# coping, both throats stay open and the crown seats the pavilion.
	var cliff := ROCKERY.instantiate() as Node3D
	cliff.name = "FallsRockery"
	cliff.position = ROCKERY_AT
	parent.add_child(cliff)
	for mesh in cliff.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).material_override = _c.finish
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The torn white water at both landings moves with the falls.
	_foam = cliff.find_child("PlungeFoam",true,false)
	# Ivy still trails from the crown, matching the viaduct planters.
	for i in 9:
		var a := TAU*i/9.0
		var d := Craft.radial(a)
		var point := Vector3(6.60,6.80,-9.75)+d*1.02
		_g.vine(point+d*0.30,1.05+0.42*sin(a*3.0),PI/2-a)

func _falls(lip: Vector3, side: float, width: float, throw_length: float) -> void:
	# Adjacent strips share their edge curve. Separate ribbons catch light;
	# the pool below carries the foam and the expanding rings.
	var strands := 6 if _c.low else 11
	var steps := 7 if _c.low else 13
	for i in strands:
		var x0 := float(i)/strands-0.5
		var x1 := (i+1.0)/strands-0.5
		var prev := _flow(lip,side,width,throw_length,x0,0.0)
		var other := _flow(lip,side,width,throw_length,x1,0.0)
		# The spring runs over the worn spillway before it drops.
		var source := Vector3(0,0.012,-side*0.66)
		_c.quad(prev+source,prev,other,other+source,STREAM[i%4])
		for j in steps:
			var t := (j+1.0)/steps
			var a := _flow(lip,side,width,throw_length,x0,t)
			var b := _flow(lip,side,width,throw_length,x1,t)
			_c.quad(prev,a,b,other,STREAM[i%4])
			if i%3==0 or i==strands-1:
				_c.stem(prev,a,0.031,0.034,Color("e4ffff80"),4)
			prev = a
			other = b

func _flow(lip: Vector3, side: float, width: float, travel: float, across: float, t: float) -> Vector3:
	var y := (0.216-lip.y)*t*t
	var z := travel*(1.0-pow(1.0-t,2.4))+0.063*sin(across*23.0+t*3.0)
	return lip+Vector3(across*width*(1.0+0.138*t),y,side*z)

# Two cubic spans meet tangentially over a pier at the edge of the pool.
func _track(t: float) -> Vector3:
	if t<=1.0:
		return EAST.bezier_interpolate(Vector3(10.35,5.30,2.21),Vector3(11.16,5.94,-4.36),CREST,t)
	return CREST.bezier_interpolate(Vector3(3.86,5.94,-6.95),Vector3(2.95,5.76,-8.04),WEST,t-1.0)

func _edge(t: float, side: float) -> Vector3:
	var delta := _track(minf(2.0,t+0.002))-_track(maxf(0.0,t-0.002))
	return _track(t)+delta.cross(Y).normalized()*side*0.83

func _viaduct(parent: Node3D) -> void:
	_pier(EAST,0.53)
	_pier(CREST,0.17)
	# The apse post carries the cantilever clear of the north door fan.
	_c.box(WEST-Y*0.38,Vector3(1.90,0.77,0.68),Craft.DEEP)
	_c.box(WEST-Y*0.74,Vector3(1.96,0.10,0.70),Craft.GOLD)
	_c.beam(Vector3(2.15,3.92,-11.16),WEST+X*0.67-Y*0.75,0.18,Craft.JADE)
	var pieces := 12 if _c.low else 20
	for j in pieces*2:
		var t := float(j)/pieces
		var u := (j+1.0)/pieces
		var h := 0.51+0.79*pow(absf(2.0*fposmod(t,1.0)-1.0),3)
		var k := 0.51+0.79*pow(absf(2.0*fposmod(u,1.0)-1.0),3)
		var a := _edge(t,-1)
		var b := _edge(t,1)
		var p := _edge(u,-1)
		var q := _edge(u,1)
		_c.quad(a,p,q,b,Color("98a9aa") if j%2==0 else Color("b0bcbc"))
		_c.quad(a-Y*h,b-Y*h,q-Y*k,p-Y*k,Craft.INK)
		for side: float in [-1,1]:
			var start := a if side<0 else b
			var stop := p if side<0 else q
			var normal := _track(t).direction_to(start)
			_c.quad(start,stop,stop-Y*k,start-Y*h,Craft.JADE)
			_c.beam(start-Y*h,stop-Y*k,0.154,Craft.BRONZE,0.137)
			_c.eaves.append_array([start-Y*(h+0.05),stop-Y*(k+0.05)])
			_c.beam(start-Y*(h-0.095),stop-Y*(k-0.095),0.159,Craft.EDGE,0.035)
			_c.beam(start-Y*0.083,stop-Y*0.083,0.146,Craft.GOLD,0.086)
			if not _c.low or j%2==0:
				var r := start+normal*0.05
				_c.beam(r-Y*(h-0.14),stop+normal*0.05-Y*0.099,0.039,Craft.BRONZE)
			if _track(t).distance_to(EAST)<0.80:
				continue
			_c.beam(start+Y*0.11,stop+Y*0.11,0.098,Craft.JADE)
			_c.beam(start+Y*0.75,stop+Y*0.75,0.108,Craft.GOLD,0.085)
			_c.beam(start+Y*0.58,stop+Y*0.58,0.055,Craft.DEEP)
			_c.beam(start,start+Y*0.79,0.082,Craft.DEEP)
			if j%4==0:
				_c.box(start+Y*0.38,Vector3(0.152,0.91,0.152),Craft.JADE)
				_c.box(start+Y*0.80,Vector3(0.192,0.09,0.192),Craft.GOLD)
				_g.light(start+Y*0.843,0.78)
			if j%4==2:
				var planter := start.lerp(stop,0.5)+Y*0.32+normal*0.08
				var axis := start.direction_to(stop)
				var yaw := Basis(Y,atan2(-axis.z,axis.x))
				var holder := yaw * Basis.from_scale(
					Vector3(start.distance_to(stop)*1.25,1.0,0.46))
				var planter_name := "ViaductPlanter%d%s" % [j,"L" if side<0 else "R"]
				Craft.mount(parent,PLANTER,planter_name,Transform3D(holder,planter-Y*0.15))
				_g.leaves(planter,0.69,j*1.64)
				_g.vine(planter+normal*0.16,1.05+0.21*cos(j),atan2(normal.x,normal.z))
				for m in 3:
					var bud := start.lerp(stop,(m+0.5)/3.0)+Y*(0.66+sin(m*2.3)*0.08)
					_g.flower(bud+normal*0.165,0.162,normal+Y*0.23,2+m%2,j*1.21+m)

func _pier(top: Vector3, y: float) -> void:
	var h := top.y-y
	_c.turn(top,[Vector2(0.51,-h),Vector2(0.51,-h+0.24),Vector2(0.36,-h+0.41),
		Vector2(0.30,-1.53),Vector2(0.44,-1.40),Vector2(0.54,-1.31),
		Vector2(0.84,-0.38),Vector2(0.84,-0.23),Vector2(0,-0.23)],
		[Craft.DEEP,Craft.GOLD,Craft.JADE,Craft.GOLD,Craft.BRONZE,Craft.JADE,Craft.EDGE,Craft.INK],10)
	for i in 8:
		var d := Craft.radial(i*PI/4.0)
		_c.beam(top+d*0.358-Y*(h-0.31),top+d*0.305-Y*1.36,0.037,Craft.GOLD)
		_c.beam(top+d*0.31-Y*1.64,top+d*0.84-Y*0.37,0.075,Craft.BRONZE)

func _pavilion(at: Vector3, r: float, connected := false) -> void:
	var n := 10
	var approach := Vector3(0.864,0,-0.504)
	_c.turn(at,[Vector2(0,-0.47),Vector2(r*0.72,-0.44),Vector2(r,-0.21),
		Vector2(r,-0.10),Vector2(r,0.01),Vector2(0,0.01)],
		[Craft.INK,Craft.JADE,Craft.BRONZE,Craft.EDGE,Craft.STONE],n)
	for j in n:
		var theta := TAU*j/n
		var d := Craft.radial(theta)
		var p := at+d*(r-0.142)
		var q := at+Craft.radial(theta+TAU/n)*(r-0.142)
		if not connected or d.dot(approach)<0.75:
			_c.beam(p,p+Y*1.94,0.094,Craft.JADE)
		_c.beam(p+Y*1.61,q+Y*1.61,0.067,Craft.GOLD)
		_c.beam(p+Y*1.61,p.lerp(q,0.5)+Y*1.94,0.045,Craft.GOLD)
		_c.beam(p.lerp(q,0.5)+Y*1.94,q+Y*1.61,0.045,Craft.GOLD)
		if connected and Craft.radial(theta+PI/n).dot(approach)>0.68:
			continue
		_c.beam(p+Y*0.29,q+Y*0.29,0.195,Craft.DEEP,0.49)
		_c.beam(p+Y*0.54,q+Y*0.54,0.225,Craft.GOLD,0.074)
		_g.leaves(p+Y*0.48,0.46,j*2.21)
		_g.flower(p+Y*0.72+d*0.086,0.136,d+Y*0.46,2+j%2,theta)
		if j%2==0:
			_g.vine(p+d*0.20+Y*0.52,1.06,PI/2-theta)
	_c.turn(at,[Vector2(0,1.91),Vector2(r+0.09,1.91),Vector2(r+0.09,2.00),
		Vector2(r*0.72,2.11),Vector2(r*0.28,2.53),Vector2(0.108,2.72),Vector2(0,2.93)],
		[Craft.DEEP,Craft.GOLD,Craft.MALACHITE,Craft.JADE,Craft.DEEP,Craft.GOLD],n)
	for j in n:
		var d := Craft.radial(TAU*j/n)
		_c.beam(at+d*r*0.72+Y*2.115,at+d*r*0.28+Y*2.545,0.038,Craft.GOLD)
	_c.beam(at+Y*1.62,at+Y*1.91,0.028,Craft.GOLD)
	_g.globe(at+Y*1.28,1.28)
