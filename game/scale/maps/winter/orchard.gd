extends RefCounted
## The sakura is a sculpted Blender crown of braided wood and blossom over
## a fluted basin. The live springs and lanterns are separate.
const Craft = preload("res://game/scale/maps/winter/craft.gd")
const Nursery = preload("res://game/scale/maps/winter/nursery.gd")
const UP := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const WOOD := Color("83472f")
const CHERRY := preload("res://assets/props/rebuild/winter_blossom_tree.glb")
const BASIN := preload("res://assets/props/rebuild/winter_fountain_basin.glb")
const CITRUS := preload("res://assets/props/rebuild/winter_citrus_tree.glb")
const CURRENT := Color("5de5fa80")
var _c: Craft
var _g: Nursery
var _rng := RandomNumberGenerator.new()
var _parent: Node3D
var _citrus_trees := {}
## For thaw.gd: the crown, the jets and everything snow has to lie on.
var tree: Node3D
var jets: Node3D
var snowy: Array = []

func build(parent: Node3D, craft: Craft, garden: Nursery, islands: Array[PackedVector2Array],
		tree: Vector2, radius: float, water: ShaderMaterial) -> void:
	_c = craft
	_g = garden
	_parent = parent
	_rng.seed = 56226
	var origin := Craft.v(tree)
	Craft.mount(parent,BASIN,"ScallopedFountain",Transform3D(
		Basis.IDENTITY.scaled(Vector3(radius/2.14,1.0,radius/2.14)),origin))
	snowy.append(parent.get_node("ScallopedFountain"))
	_rim(origin,radius)
	_c.attach(parent,"FountainPlanting")
	_pool(origin,radius)
	_c.attach(parent,"FountainPool",water)
	_springs(origin)
	jets = _c.attach(parent,"EightSprings",water)
	_cherry(parent,origin)
	for index in range(2,islands.size()):
		_parterre(islands[index],index)
	_c.attach(parent,"ParterreWalls")

func _rim(at: Vector3, r: float) -> void:
	var n := 32 if _c.low else 64
	for i in 6:
		var p := at+Craft.radial(TAU*i/6.0)*(r-0.09)
		_g.light(p+UP*0.61,0.84)
	_c.band(at+UP*0.003,r+0.32,0.037,Craft.GOLD,n)
	_c.band(at+UP*0.003,r+0.41,0.016,Craft.BRONZE,n)
	_c.turn(at,[Vector2(1.15,0.37),Vector2(1.05,0.72),Vector2(0.24,0.79),Vector2(0,0.79)],
		[Craft.INK,Color("394936"),Color("514332")],24)
	for i in 24:
		var angle := i*TAU/24.0
		var d := Craft.radial(angle)
		var scale := _rng.randf_range(0.18,0.31)
		var p := at+d*0.985+UP*0.615
		_g.stone(p,Vector3(1.04,0.92,1.0)*scale,angle*3.7)
		if i%3==0:
			var pipe := at+d*1.16+UP*0.87
			_c.stem(pipe-d*0.32-UP*0.18,pipe,0.102,0.072,Craft.BRONZE)
			_c.cylinder(pipe+d*0.038,0.087,0.094,Craft.GOLD,10,Craft.along(d))
		else:
			var seed := p-d*0.18+UP*0.12
			_g.leaves(seed,0.50+0.27*sin(2.3*i),angle)
			# The frozen buds fold in toward their origin. Meet that point
			# even when the clump underneath is the short frond variant.
			var bud := seed+UP*(0.38+scale*0.32)
			_c.stem(seed-UP*0.045,bud,0.016,0.011,Color("49804e"),4)
			_g.flower(bud,0.138,d+UP*0.54,Nursery.SNOW if i%2 else Nursery.ROSE,angle)

func _pool(at: Vector3, r: float) -> void:
	var waterline := at+UP*0.485
	var n := 32 if _c.low else 64
	_c.turn(waterline,[Vector2(r-0.18,0),Vector2(0.95,0)],[Color("259eaa")],n)

func _springs(at: Vector3) -> void:
	var waterline := at+UP*0.485
	for i in 8:
		var d := Craft.radial(TAU*i/8.0)
		var prev := at+d*1.224+UP*0.87
		var steps := 6 if _c.low else 10
		for j in steps:
			var t := (j+1.0)/steps
			var p := at+d*(1.224+0.39*t)+UP*(0.87+0.36*t-0.751*t*t)
			_c.stem(prev,p,0.045,0.045+0.011*t,CURRENT,5)
			prev = p
		var splash := waterline+d*1.614+UP*0.008
		_c.band(splash,0.098,0.036,Color("d4ffff"),14)
		_c.band(splash,0.172,0.018,Color("a2f7ff"),18)
		if not _c.low:
			_c.band(splash,0.237,0.012,Color("84e1eb"),24)

func _cherry(parent: Node3D, at: Vector3) -> void:
	# Blender sculpt (scripts/blender/hero_winter_ocean_tidal.py): a braided
	# trunk, seven spreading limbs, layered blossom clouds and six warm
	# glass lanterns. The blossom skirt stays above 3.15 m over the ring walk
	# and the roots land on the soil crown inside the scalloped basin.
	tree = CHERRY.instantiate() as Node3D
	tree.name = "FloweringCherry"
	tree.position = at
	parent.add_child(tree)
	for mesh in tree.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _parterre(loop: PackedVector2Array, index: int) -> void:
	var h := 0.52 if index!=4 else 0.62
	var ids := Geometry2D.triangulate_polygon(loop)
	for j in range(0,ids.size(),3):
		_c.tri(Craft.v(loop[ids[j]],h),Craft.v(loop[ids[j+2]],h),
			Craft.v(loop[ids[j+1]],h),Color("334639"))
	for i in loop.size():
		var a := Craft.v(loop[i-1])
		var b := Craft.v(loop[i])
		_c.quad(a,b,b+UP*h,a+UP*h,Craft.JADE)
		_c.beam(a+UP*0.066,b+UP*0.066,0.084,Craft.BRONZE,0.103)
		_c.beam(a+UP*h,b+UP*h,0.116,Craft.GOLD,0.103)
		_c.beam(a+UP*(h+0.067),b+UP*(h+0.067),0.135,Craft.IVORY,0.047)
		_c.beam(a,a+UP*h,0.072,Craft.GOLD)
		var d := a.direction_to(b)
		var inward := d.cross(UP)
		var count := maxi(1,ceili(a.distance_to(b)/(0.57 if _c.low else 0.346)))
		for j in count:
			var p := a.lerp(b,(j+0.5)/count)+UP*h+inward*0.22
			var scale := _rng.randf_range(0.43,0.81)
			_g.leaves(p,scale,j*2.41+i)
			var q := p+UP*(scale*0.68+0.18)-inward*0.13
			_c.stem(p,q,0.014,0.011,Color("49804e"),4)
			_g.flower(q,0.14+0.04*cos(i+j),UP*0.57-inward,(i+j)%4,i+j*1.4)
		if i%4==1:
			_c.cylinder(b+UP*(h+0.116),0.137,0.16,Craft.DEEP,8)
			_g.light(b+UP*(h+0.196),0.76)
	if index==4:
		_citrus(Vector3(15.98,h,-0.71),1.0,0)
		_citrus(Vector3(17.96,h,-0.39),1.13,1)
	elif index==2:
		for i in 5:
			var p := Vector3(-7.87,h,1.29).lerp(Vector3(-5.85,h,4.63),i/4.0)
			_g.leaves(p,1.08,0.73*i)
			for j in 3:
				var start := p+Craft.radial(j*2.09)*0.14
				var top := start+UP*(0.89+0.34*sin(0.83*i+j*1.25))
				_c.stem(start,top,0.018,0.012,Color("518c42"),5)
				for k in 4:
					var d := Craft.radial(k*1.82+j*2.4)
					_g.flower(top-UP*0.12*k+d*0.052,0.105,d+UP*0.22,1+(j%2),1.6*k)

# Sculpted Blender orange trees: a gnarled braided trunk, layered glossy
# leaves, fruit and blossom (scripts/blender/polish_winter.py).
func _citrus(base: Vector3, scale: float, variant: int) -> void:
	if _citrus_trees.is_empty():
		var model := CITRUS.instantiate()
		for part in model.find_children("*","MeshInstance3D",true,false):
			_citrus_trees[String(part.name)] = (part as MeshInstance3D).mesh
		model.free()
	var title := "CitrusTree%d" % variant
	var citrus := MeshInstance3D.new()
	citrus.name = title
	citrus.mesh = _citrus_trees[title]
	citrus.transform = Transform3D(Basis(UP,0.7+2.3*variant).scaled(Vector3.ONE*scale),base)
	citrus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parent.add_child(citrus)
	snowy.append(citrus)
	# The old procedural crown drew 36 values; keep later parterres unchanged.
	for j in 36:
		_rng.randf()
