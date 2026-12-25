extends RefCounted
## East lifting bay. The four suspension lines have fixed upper ends and
## stretch with the hoist. The magnet itself and its cargo stay rigid.
const C = preload("res://game/scale/maps/foundry/cast.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const GANTRY = preload("res://assets/props/rebuild/foundry_gantry.glb")
const HOOK_Y := 4.62
const HEAD := 1.074
var _car: MeshInstance3D
var _wires: MeshInstance3D
var _magnet: MeshInstance3D

func build(parent: Node3D, m: C, at: Vector3) -> void:
	var model := GANTRY.instantiate() as Node3D
	model.position = at
	parent.add_child(model)
	_car = model.find_child("CraneTrolley",true,false) as MeshInstance3D
	_wires = model.find_child("Suspension",true,false) as MeshInstance3D
	_magnet = model.find_child("Electromagnet",true,false) as MeshInstance3D
	for part in model.find_children("*","MeshInstance3D",true,false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.frame = Transform3D(Basis.IDENTITY,at)
	_floor(m)
	for x: float in [-2.87,2.87]:
		m.glow(Vector3(x,4.501,.324),X*.47,Y*.36,C.AMBER,.28)
	m.lamp(parent,Vector3(0,3.97,.79),C.WARM,7.6,2.10)
	if not m.low:
		m.lamp(parent,Vector3(1.84,1.65,-.4),C.MINT,4.77,1.20)
	m.install(parent,"LoadingApron")
	if not m.low:
		m.frame = Transform3D(Basis.IDENTITY,at)
		for z: float in [-1.55,1.55]:
			m.panel(Vector3(0,.602,z),X*3.11,Y*.354,C.GLASS)
		m.glass(parent,"SafetyGlazing")

func advance(seconds: float) -> void:
	# Low and reduced motion get the loaded, mid-lift silhouette at t = 0.
	var swing := .5-.5*cos(seconds*.392)
	var x := lerpf(-1.51,1.73,swing)
	# The brass magnet rim stops just over its mating die.
	var y := 1.06+.75*sin(swing*PI)-.566*smoothstep(.78,.998,swing)
	_car.position = X*x
	_magnet.position = _car.position+Y*y
	_wires.position = _magnet.position+Y*HEAD
	_wires.scale.y = HOOK_Y-y-HEAD

func _floor(m: C) -> void:
	# Eight clipped corners match the cast bed's opening in the quay.
	var border := [Vector3(-4.07,0,-1.65),Vector3(4.07,0,-1.65),
		Vector3(4.50,0,-1.22),Vector3(4.50,0,1.22),Vector3(4.07,0,1.65),
		Vector3(-4.07,0,1.65),Vector3(-4.50,0,1.22),Vector3(-4.50,0,-1.22)]
	for i in border.size():
		var a: Vector3 = border[i-1]
		var b: Vector3 = border[i]
		m.tri(Y*.137,b+Y*.137,a+Y*.137,C.BLUE)
		m.quad(a-Y*.63,a+Y*.137,b+Y*.137,b-Y*.63,C.INK)
		m.beam(a+Y*.127,b+Y*.127,.043,C.GOLD,.048)
	for i in 17:
		var x := .46*(i-8)
		m.strip(Vector3(x,.139,-1.298),Vector3(x,.139,1.298),.015,C.STEEL)
	for z: float in [-1.55,1.55]:
		m.box(Vector3(0,.191,z),Vector3(7.87,.103,.193),C.INK)
		for j in 27:
			var a := Vector3((j-13)*.282-.092,.245,z-.092)
			m.quad(a,a+Vector3(.09,0,.184),a+Vector3(.223,0,.184),a+X*.133,C.GOLD)
		for y: float in [.321,.944]:
			m.rod(Vector3(-3.174,y,z),Vector3(3.174,y,z),.038,C.GOLD,8)
		for x: float in [-3.105,-1.982,-.055,1.522,3.105]:
			var p := Vector3(x,0,z)
			m.rod(p+Y*.211,p+Y*.976,.047,C.GREEN,8)
			m.disc(p+Y*.31,.073,.106,C.EDGE,8)
			m.disc(p+Y*.952,.074,.103,C.GOLD,8)
			if absf(x)>3:
				m.ball(p+Y*1.082,Vector3.ONE*.106,C.MINT,10,6)
	var at := X*1.73
	m.disc(at+Y*.172,1.202,.064,C.BRONZE,36)
	m.disc(at+Y*.210,1.161,.043,C.STEEL,36)
	m.disc(at+Y*.239,1.021,.026,C.INK,36)
	m.arc(at+Y*.256,X*.972,-Z*.972,.055,C.MINT)
	m.sun(at+Y*.254,.693,X,-Z,16)
	for i in 16:
		m.disc(at+X.rotated(Y,i*TAU/16)*1.089+Y*.241,.026,.026,C.EDGE,7)
