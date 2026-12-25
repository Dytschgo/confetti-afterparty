extends RefCounted
## A freestanding through-lit patisserie. All four counter faces are finished
## because both lanes return around the gabled shop to the lake window.
const Craft = preload("res://game/scale/maps/winter/craft.gd")
const Nursery = preload("res://game/scale/maps/winter/nursery.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const RASPBERRY := Color("ce344f")
const PLUM := Color("863645")
const PORCELAIN := Color("fff1d7")
const KIOSK := preload("res://assets/props/rebuild/winter_market_kiosk.glb")
const FLOWER_CLOCK := preload("res://assets/props/rebuild/winter_market_clock.glb")
# Café Fleuri fills the north-west glasshouse corner outside the walkable
# contour: one shopfront faces the transept, the other the main hall, so the
# entry vista sees its awnings, wreath clock and turret on the left edge.
const CAFE := preload("res://assets/props/rebuild/winter_cafe_arcade.glb")
const CAFE_CORNER := Vector3(-12.68,0.0,-4.22)
# The frontispiece seats just above the gable awning and in front of the
# bargeboards. Everything stays over the solid shop box, above head height.
const CLOCK_SEAT := Vector3(0.19,3.58,0.0)
var _c: Craft
var _g: Nursery

func build(parent: Node3D, craft: Craft, garden: Nursery, site: Vector2, size: Vector2) -> void:
	_c = craft
	_g = garden
	var shop := Craft.v(site)
	var length := 0.50*size.x
	var width := 0.50*size.y
	# Counter, hutch, posts and pastry stands are one Blender kit.
	var kiosk := KIOSK.instantiate() as Node3D
	kiosk.name = "MarketKiosk"
	kiosk.position = shop
	parent.add_child(kiosk)
	for mesh in kiosk.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).material_override = _c.finish
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 3:
		var p := shop+X*(i-1)*0.96
		_c.beam(p+Y*2.90,p+Y*3.24,0.034,Craft.BRONZE)
		_g.globe(p+Y*2.68,0.90)
	for i: int in 2:
		_bouquet(shop+Vector3(-1.50,1.031,i*0.96-0.48),1+i)
	_bouquet(shop+Vector3(0.46,1.031,-0.66),4)
	for side: float in [-1,1]:
		var end := shop+X*length*side
		_awning(end+Y*3.56,X*side,width,8)
		_awning(shop+Z*width*side+Y*3.56,Z*side,length,16)
		_gable(end,X*side,width,side>0)
		var ridge := shop+Y*5.14
		var eave := shop+Z*side*(width+0.15)+Y*3.57
		_c.quad(eave-X*(length+0.09),eave+X*(length+0.09),ridge+X*(length+0.09),
			ridge-X*(length+0.09),Craft.MALACHITE)
		_c.beam(eave-X*(length+0.10),eave+X*(length+0.10),0.132,Craft.GOLD)
		for j in 9:
			var dx := X*(length+0.09)*(j/4.0-1.0)
			_c.beam(eave+dx,ridge+dx,0.058,Craft.DEEP)
		for k in range(1,4):
			var rail := eave.lerp(ridge,k/4.0)
			_c.beam(rail-X*length,rail+X*length,0.042,Craft.GOLD)
	_c.beam(shop-X*(length+0.158)+Y*5.14,shop+X*(length+0.158)+Y*5.14,0.137,Craft.DEEP)
	_c.attach(parent,"ClockflowerMarket")
	_flower_clock(parent,shop+X*length)
	# Two recessed flower sellers outside the rail at the market crossing.
	# Their counters stop at the surveyed curb, leaving both entrances open.
	_flowers(Vector3(-14.065,0,2.94),-Z)
	_flowers(Vector3(-16.975,0,-4.09),Z)
	_c.attach(parent,"AlpineFlowerStalls")
	_cafe(parent)

func _cafe(parent: Node3D) -> void:
	var cafe := CAFE.instantiate() as Node3D
	cafe.name = "CafeFleuri"
	cafe.position = CAFE_CORNER
	parent.add_child(cafe)
	for mesh in cafe.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Gilt lettering on the two nameboards above the awnings.
	_sign(cafe,"CAFÉ FLEURI",Transform3D(Basis.IDENTITY,Vector3(-1.39,2.99,-0.042)))
	_sign(cafe,"PÂTISSERIE · FLEURS",Transform3D(Basis(Y,PI/2.0),Vector3(-0.042,2.99,-1.75)))
	if not _c.low:
		var glow := OmniLight3D.new()
		glow.name = "CafeWindowGlow"
		glow.position = Vector3(0.55,1.55,0.45)
		glow.light_color = Color("ffbd78")
		glow.omni_range = 4.6
		glow.omni_attenuation = 1.2
		glow.light_energy = 1.15
		glow.light_specular = 0.5
		glow.shadow_enabled = false
		cafe.add_child(glow)

func _sign(parent: Node3D, words: String, frame: Transform3D) -> void:
	var label := Label3D.new()
	label.name = "Sign"+str(parent.get_child_count())
	label.text = words
	label.font = ThemeDB.fallback_font
	label.font_size = 64
	label.pixel_size = 0.135/64.0
	label.outline_size = 0
	label.modulate = Color("ffd27a")
	label.double_sided = false
	label.shaded = false
	label.transform = frame
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)

func _flower_clock(parent: Node3D, gable: Vector3) -> void:
	# Blender sculpt: conservatory arch, floral wreath around a glowing
	# gilt dial, chalet eaves and two lantern sconces. Faces Market Gate.
	var crest := FLOWER_CLOCK.instantiate() as Node3D
	crest.name = "AlpineFlowerClock"
	crest.transform = Transform3D(Basis(Y,PI/2.0),gable+CLOCK_SEAT)
	parent.add_child(crest)
	for mesh in crest.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _bouquet(p: Vector3, variety: int) -> void:
	_c.turn(p,[Vector2(0.12,0),Vector2(0.178,0.257),Vector2(0.19,0.268),Vector2(0.19,0.298),
		Vector2(0,0.298)],[Craft.MALACHITE,Craft.BRONZE,Craft.GOLD,Craft.INK],16)
	_g.leaves(p+Y*0.258,0.448,variety*2.43)
	for j in 6:
		var d := Craft.radial(j*2.40)
		var top := p+Y*(0.62+0.092*sin(j*1.48))+d*0.131
		_c.stem(p+Y*0.26,top,0.011,0.009,Nursery.GREENS[1],4)
		_g.flower(top,0.10,d+Y*0.76,(j+variety)%4,j*2.1)

func _awning(p: Vector3, front: Vector3, half: float, stripes: int) -> void:
	var x := Y.cross(front)
	var step := 2.0*half/stripes
	for j in stripes:
		var a := p+x*(step*j-half)
		var b := a+x*step
		var end := front*0.41-Y*0.27
		var tint := PORCELAIN if j%2==0 else RASPBERRY
		_c.quad(a,b,b+end,a+end,tint)
		_c.beam(a+end,b+end,0.021,Craft.IVORY)
		var mid := (a+b)*0.5+end
		var prev := a+end
		for k in 5:
			var angle := PI*(k+1)/5.0
			var next := mid-x*(0.5*step*cos(angle))-Y*0.149*sin(angle)
			_c.tri(mid,prev,next,tint)
			_c.beam(prev,next,0.013,Craft.IVORY)
			prev = next

func _gable(p: Vector3, front: Vector3, half: float, clock: bool) -> void:
	var x := Y.cross(front)
	var top := p+Y*5.14
	var foot := p+Y*3.56
	var peak := top+front*0.10
	_c.tri(foot-x*half,foot+x*half,top,Craft.DEEP)
	for side: float in [-1,1]:
		var end := foot+x*side*(half+0.14)+front*0.10
		_c.beam(end,peak,0.135,Craft.DEEP)
		_c.beam(end+front*0.081,peak+front*0.081,0.045,Craft.GOLD)
		_c.beam(end,foot+front*0.10,0.088,Craft.GOLD)
		for j in 3:
			var offset := x*side*(j+1)*0.221
			_c.beam(foot+offset+front*0.026,foot+offset+Y*(1.54-0.348*(j+1))+front*0.026,
				0.060,Craft.BRONZE)
	_c.turn(peak,[Vector2(0.067,0),Vector2(0.055,0.133),Vector2(0.109,0.212),
		Vector2(0,0.428)],[Craft.GOLD,Craft.EDGE,Craft.BRONZE],8)
	# The east gable carries the sculpted flower clock instead.
	if clock:
		return
	var at := foot+Y*0.487+front*0.125
	var face := Craft.along(front)
	_c.cylinder(at,0.532,0.165,Craft.GOLD,32,face)
	_c.cylinder(at+front*0.089,0.49,0.041,Craft.INK,32,face)
	var panel := at+front*0.119
	for i in 12:
		var theta := TAU*i/12.0
		var d := x*sin(theta)+Y*cos(theta)
		_c.beam(panel+d*0.392,panel+d*0.463,0.022,Craft.EDGE)
		_g.leaves(at+d*0.527,0.19,i*2.42,0.74)
		_g.flower(at+d*0.565+front*0.091,0.115,front+d*0.30,2 if i%4==0 else 3,theta)
	_g.flower(panel+front*0.024,0.335,front,Nursery.BLUSH,-0.34)

func _flowers(p: Vector3, front: Vector3) -> void:
	var x := Y.cross(front)
	var frame := Basis(x,Y,front)
	var origin := p-front*0.174
	_c.box(origin+Y*0.454,Vector3(2.29,0.932,0.44),PLUM,frame)
	_c.box(origin+Y*0.94,Vector3(2.32,0.103,0.47),Craft.GOLD,frame)
	for side: float in [-1,1]:
		var end := origin+x*side*1.08
		_c.beam(end+Y*0.93,end+Y*3.06,0.065,Craft.GOLD)
		_c.beam(end+Y*2.23,end+Y*2.88-x*side*0.47,0.064,Craft.BRONZE)
		_g.light(end+Y*0.98,0.72)
	_c.beam(origin-x*1.13+Y*2.99,origin+x*1.13+Y*2.99,0.09,Craft.DEEP)
	_awning(origin+Y*3.02,front,1.15,10)
	for i in 5:
		_bouquet(origin+x*(i-2)*0.398+Y*0.99,i)
