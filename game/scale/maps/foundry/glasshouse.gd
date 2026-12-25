extends RefCounted
## Two firebrick ovens on one clipped plinth, beneath a leaded barrel vault.
## The cold aisle at their backs looks directly onto the canal and bridge.
const C = preload("res://game/scale/maps/foundry/cast.gd")
const KILN = preload("res://assets/props/rebuild/foundry_kiln.glb")
const CHANDELIER = preload("res://assets/props/rebuild/foundry_chandelier.glb")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const JEWELS := [C.GLASS,C.INDIGO,C.ROSE,C.HONEY,C.GLASS,C.HONEY,C.ROSE]

func build(parent: Node3D, m: C, at: Vector3) -> void:
	var base := Transform3D(Basis(Y,PI*.5),at)
	m.frame = base
	_plinth(m)
	for side: int in [-1,1]:
		var seat := base*Transform3D(Basis.IDENTITY,Vector3(1.507*side,0,-.118))
		_cast(parent,KILN,"GlassKiln","SculptedKiln%s" % ("West" if side<0 else "East"),seat)
		m.frame = seat
		_hearth(m)
		if side==1 or not m.low:
			m.lamp(parent,Vector3(0,1.26,1.696),C.HOT,5.95,2.39)
	m.frame = base
	m.rod(Vector3(-2.793,4.739,-.758),Vector3(2.793,4.739,-.758),.18,C.COPPER,16)
	for x: float in [-2.726,-1.865,-.259,.259,1.865,2.726]:
		m.disc(Vector3(x,4.739,-.758),.207,.074,C.GOLD,14,X)
	m.rod(Vector3(0,4.739,-.758),Vector3(0,7.525,-.758),.228,C.BRONZE,20)
	for h: float in [4.96,5.16,6.90,7.42]:
		m.disc(Vector3(0,h,-.758),.291,.086,C.GOLD,14)
	m.install(parent,"TwinFirebrickKilns")
	_vault(m)
	_chandelier(m,Vector3(-17.33,9.44,11.632))
	_cast(parent,CHANDELIER,"MuranoSpiral","MuranoSpiral",
		Transform3D(Basis.IDENTITY,Vector3(-17.33,9.44,11.632)))
	if not m.low:
		m.lamp(parent,Vector3(-16.99,4.42,10.75),C.GLASS,8.4,1.89)
		m.lamp(parent,Vector3(-22.43,3.06,14.55),C.PEARL,7.2,1.36)
	m.install(parent,"LeadedGlassArcade")

func _plinth(m: C) -> void:
	var rim := [Vector3(-2.42,0,-1.57),Vector3(2.42,0,-1.57),
		Vector3(3.2,0,-.79),Vector3(3.2,0,.79),Vector3(2.42,0,1.57),
		Vector3(-2.42,0,1.57),Vector3(-3.2,0,.79),Vector3(-3.2,0,-.79)]
	for i in rim.size():
		var a: Vector3 = rim[i-1]
		var b: Vector3 = rim[i]
		m.tri(Y*.207,b+Y*.207,a+Y*.207,C.STONE)
		m.quad(a-Y*.638,a+Y*.207,b+Y*.207,b-Y*.638,C.ROCK)
		m.beam(a+Y*.174,b+Y*.174,.07,C.GOLD)
		m.beam(a+Y*.069,b+Y*.069,.038,C.COPPER)
	# The charging doors stay visible over the low brass lip.
	for z: float in [-1.479,1.494]:
		m.rod(Vector3(-2.42,.575,z),Vector3(2.42,.575,z),.028,C.GOLD,8)
		for x: float in [-2.41,-.671,0,.671,2.41]:
			var p := Vector3(x,0,z)
			m.rod(p+Y*.21,p+Y*.659,.031,C.GREEN,7)
			m.disc(p+Y*.274,.065,.109,C.GOLD,8)
			m.ball(p+Y*.665,Vector3.ONE*.052,C.EDGE,8,5)

func _cast(parent: Node3D, scene: PackedScene, source: String, title: String, at: Transform3D) -> void:
	var model := scene.instantiate()
	var part := model.find_child(source,true,false) as MeshInstance3D
	part.get_parent().remove_child(part)
	part.owner = null
	part.name = title
	part.transform = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	model.free()

# The charging-side sunburst, its ember slots and the fire's spill of light
# belong to the room batch around each sculpted furnace.
func _hearth(m: C) -> void:
	m.disc(Vector3(0,1.384,-1.329),.43,.089,C.BRONZE,24,Z)
	m.sun(Vector3(0,1.384,-1.383),.372,-X,Y)
	for i in 5:
		var x := (i-2)*.173
		m.rod(Vector3(x,.56,-1.31),Vector3(x,.895,-1.31),.031,C.HOT,6)
	m.glow(Vector3(0,1.07,1.637),X*1.493,Y*1.632,C.HOT,.54)
	m.glow(Vector3(0,.938,1.638),X*.978,Y*1.012,C.AMBER,.42)

func _vault(m: C) -> void:
	var axis := Vector3(-26.56,5.16,11.712)
	var u := Z*5.69
	var v := Y*4.52
	var step := 3.52
	var n := 16 if m.low else 24
	for bay in 5:
		var p := axis+X*bay*step
		m.hoop(p,u,v,.126,C.BRONZE,0,PI,n)
		m.hoop(p,u*.98,v*.974,.047,C.EDGE,0,PI,n)
		for side: int in [-1,1]:
			var foot := p+u*side-Y*5.16
			_column(m,foot)
			if bay<4:
				var center := foot+X*step*.5+Y*3.441
				m.hoop(center,X*step*.50,Y*1.689,.121,C.IVORY,0,PI,19)
				m.hoop(center,X*step*.472,Y*1.587,.049,C.GOLD,0,PI,19)
				m.hoop(center,X*step*.519,Y*1.849,.051,C.BRONZE,0,PI,19)
				m.beam(foot+Y*5.14,foot+Y*5.14+X*step,.24,C.GOLD,.19)
				var drop := center+Y*1.654-Z*.464*side
				_pendant(m,drop,.851+.37*(bay%2),JEWELS[(bay*2+side+2)%JEWELS.size()])
		if bay==4:
			break
		for i in n:
			var t := PI*i/n
			var t2 := PI*(i+1)/n
			var a := p+u*cos(t)+v*sin(t)
			var b := p+u*cos(t2)+v*sin(t2)
			var rows := 2 if m.low else 4
			for j in rows:
				var d := step/rows
				var left := X*(d*j)
				var right := left+X*d
				var dye: Color = JEWELS[(i+2*bay+absi(j*2-rows+1))%JEWELS.size()]
				var h := (a+b+left+right)*.5
				var light := Color(dye.lightened(.26),.91)
				m.tri(a+left,b+left,h,dye)
				m.tri(b+left,b+right,h,light)
				m.tri(b+right,a+right,h,dye)
				m.tri(a+right,a+left,h,Color(dye.darkened(.18),.79))
				m.beam(a+left,b+left,.037,C.INK)
				if not m.low and (i+j)%2==0:
					m.beam(a+left,b+right,.029,C.BRONZE)
			m.beam(a,a+X*step,.057,C.INK)
			if i%4==0:
				m.beam(a-Y*.041,a+X*step-Y*.041,.041,C.GOLD)
	m.rod(axis+v-Y*.22,axis+v+X*step*4.0-Y*.22,.12,C.BRONZE,12)

func _column(m: C, foot: Vector3) -> void:
	m.turn(foot,[Vector2(.317,-1.83),Vector2(.317,.46),Vector2(.347,.50),
		Vector2(.347,.636),Vector2(.229,.746),Vector2(.208,3.177),Vector2(.264,3.243),
		Vector2(.264,3.445),Vector2(.187,3.512),Vector2(.174,4.86),Vector2(.314,5.06),
		Vector2(.316,5.238),Vector2(0,5.238)],
		[C.ROCK,C.GOLD,C.BRONZE,C.EDGE,C.IVORY,C.GOLD,C.BRONZE,C.EDGE,C.GREEN,C.COPPER,C.GOLD,C.EDGE],14)
	if m.low:
		return
	for j in 7:
		var ray := X.rotated(Y,j*TAU/7)
		m.rod(foot+ray*.217+Y*.773,foot+ray*.208+Y*3.171,.014,C.GOLD,5)

func _pendant(m: C, attachment: Vector3, drop: float, dye: Color) -> void:
	var p := attachment-Y*drop
	m.rod(p+Y*.291,attachment,.015,C.BRONZE,6)
	m.turn(p,[Vector2(0,-.502),Vector2(.132,-.426),Vector2(.195,-.315),
		Vector2(.212,-.147),Vector2(.181,-.018),Vector2(.093,.113),Vector2(.065,.219),
		Vector2(.088,.24),Vector2(.084,.301),Vector2(0,.357)],
		[C.GOLD,dye,Color(dye.lightened(.18),.93),dye,dye,dye,C.EDGE,C.GOLD,C.BRONZE],12)
	if not m.low:
		for i in 5:
			var ray := X.rotated(Y,i*TAU/5)
			m.rod(p-Y*.453+ray*.089,p-Y*.2+ray*.218,.012,C.BRONZE,5)
			m.rod(p-Y*.2+ray*.218,p+Y*.201+ray*.066,.012,C.BRONZE,5)
	m.ball(p-Y*.502,Vector3.ONE*.041,C.GOLD,7,4)

# The blown spirals are a single casting. Five jewel pendants ring it.
func _chandelier(m: C, at: Vector3) -> void:
	for j in 5:
		var q := at+X.rotated(Y,j*TAU/5)*1.977
		_pendant(m,q-Y*.311,1.60+.492*(j%2),JEWELS[j])
