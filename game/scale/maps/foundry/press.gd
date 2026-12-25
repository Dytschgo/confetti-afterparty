extends RefCounted
## The press is seen from every side of the court. The return carries its
## own accumulator, sight gauges and double steam feed behind the die.
const C = preload("res://game/scale/maps/foundry/cast.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const PRESS = preload("res://assets/props/rebuild/foundry_sun_press.glb")
var _ram: MeshInstance3D

func build(parent: Node3D, m: C, at: Vector3) -> void:
	var model := PRESS.instantiate() as Node3D
	model.position = at
	parent.add_child(model)
	_ram = model.find_child("StampAndPiston",true,false) as MeshInstance3D
	for part in model.find_children("*","MeshInstance3D",true,false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.frame = Transform3D(Basis.IDENTITY,at)
	_accumulator(m)
	m.sun(Vector3(0,1.635,.22),.654,X,-Z,16)
	_shields(m,false)
	m.lamp(parent,Vector3(0,2.24,.93),C.HOT,7.25,3.2)
	if not m.low:
		m.lamp(parent,Vector3(0,5.47,3.54),C.PEARL,8.7,2.17)
		m.lamp(parent,Vector3(-1,3.2,-3.26),C.WARM,7.8,1.65)
	m.glow(Vector3(0,1.565,1.36),X*2.26,Y*.92,C.HOT,.47)
	m.glow(Vector3(0,2.31,1.31),X*1.19,Y*2.24,C.AMBER,.21)
	m.install(parent,"AccumulatorAndSteamLines")
	if not m.low:
		m.frame = Transform3D(Basis.IDENTITY,at)
		_shields(m,true)
		m.glass(parent,"DieScreens")

func advance(seconds: float) -> void:
	# Long dwell for the blank, short working stroke, eased return. The
	# shoulder of the sleeve remains engaged even at bottom dead centre.
	var phase := fposmod(seconds,6.8)
	var stroke := smoothstep(3.72,4.44,phase)*(1.0-smoothstep(4.62,6.39,phase))
	_ram.position = Y*(3.02-1.365*stroke)

func _accumulator(m: C) -> void:
	var drum := Vector3(0,0,-1.174)
	m.turn(drum,[Vector2(.904,.748),Vector2(.904,1.136),Vector2(.811,1.256),
		Vector2(.809,4.523),Vector2(.943,4.612),Vector2(.943,4.805),
		Vector2(.792,4.966),Vector2(.791,6.639),Vector2(.634,6.92),Vector2(0,7.163)],
		[C.BRONZE,C.GOLD,C.COPPER,C.BRONZE,C.GOLD,C.EDGE,C.OXIDE,C.COPPER,C.GOLD],24)
	for h: float in [1.50,2.43,3.78,4.17,5.69]:
		m.disc(drum+Y*h,.854,.119,C.BRONZE,24)
	for side: int in [-1,1]:
		var x := float(side)
		var outer := Vector3(2.157*x,0,-.177)
		m.rod(outer+Y*.751,outer+Y*4.16,.234,C.COPPER,16)
		for h: float in [.938,1.174,2.641,3.84]:
			m.disc(outer+Y*h,.295,.149,C.GOLD,16)
			m.disc(outer+Y*(h+.073),.302,.031,C.EDGE,16)
		m.hoop(outer+Y*4.16-X*x*.608,X*x*.608,Y*.608,.234,C.COPPER,0,PI*.5,12,10)
		m.rod(outer+Y*4.768-X*x*.608,outer+Y*4.768-X*x*1.62,.234,C.COPPER,14)
		# Two continuous overhead racetracks, one taller than its neighbour.
		var foot := Vector3(1.584*x,0,.84)
		var y := 7.68 if side<0 else 7.03
		m.rod(foot+Y*6.28,foot+Y*y,.205,C.COPPER,16)
		m.hoop(foot+Y*y-Z*.417,Z*.417,Y*.417,.205,C.COPPER,0,PI*.5,10,10)
		m.rod(foot+Y*(y+.417)-Z*.417,foot+Y*(y+.417)-Z*1.715,.205,C.COPPER,16)
		m.hoop(foot+Y*y-Z*1.715,Y*.417,-Z*.417,.205,C.COPPER,0,PI*.5,10,10)
		m.rod(foot+Y*y-Z*2.132,foot+Y*5.309-Z*2.132,.205,C.COPPER,16)
		for d: float in [.68,1.44]:
			m.disc(foot+Y*(y+.417)-Z*d,.243,.093,C.GOLD,14,Z)
		for d: float in [0,2.132]:
			m.disc(foot+Y*(y-.18)-Z*d,.247,.11,C.GOLD,14)
		var gauge := Vector3(.45*x,0,-2.010)
		m.box(gauge+Y*2.969,Vector3(.229,2.559,.221),C.GREEN)
		m.box(gauge+Y*2.95-Z*.123,Vector3(.089,2.217,.05),C.INK)
		m.box(gauge+Y*(2.38+.21*x)-Z*.16,Vector3(.061,1.078+.42*x,.033),C.AMBER)
		for j in 10:
			m.box(gauge+Vector3(.077*x,1.92+.23*j,-.141),Vector3(.054,.019,.02),C.EDGE)
		var valve := outer+Y*2.108+Z*.541
		m.rod(valve-Z*.414,valve+Z*.032,.116,C.BRONZE,10)
		m.hoop(valve,X*.351,Y*.351,.043,C.RED,0,TAU,22)
		for i in 5:
			m.rod(valve,valve+X.rotated(Z,TAU*i/5)*.347,.027,C.RED,6)
		m.disc(valve+Z*.038,.074,.033,C.EDGE,6,Z)

func _shields(m: C, panes: bool) -> void:
	for side: int in [-1,1]:
		var u := X*side*2.408
		var v := Z*2.408
		# Leave both the coin channel and the gauge pedestal unobstructed.
		var span := .742 if side<0 else .474
		for j in 6:
			var a := .253+span*j/6
			var b := .253+span*(j+1)/6
			var p := u*cos(a)+v*sin(a)
			var q := u*cos(b)+v*sin(b)
			if panes:
				m.quad(p+Y*.826,q+Y*.826,q+Y*1.72,p+Y*1.72,C.GLASS)
				continue
			m.rod(p+Y*1.734,q+Y*1.734,.036,C.EDGE,8)
			if j==0 or j==5:
				var foot := p if j==0 else q
				m.rod(foot+Y*.735,foot+Y*1.757,.046,C.GOLD,10)
				m.disc(foot+Y*.841,.084,.185,C.BRONZE,10)
				m.ball(foot+Y*1.774,Vector3.ONE*.076,C.GOLD,9,5)
