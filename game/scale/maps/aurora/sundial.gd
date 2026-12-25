extends RefCounted
## The onward door sits inside the southern chord of this instrument.
## Its live lettering and the real Arctic beacon are supplied by the host.
const W = preload("res://game/scale/maps/aurora/atelier.gd")
const PAVILION = preload("res://assets/props/rebuild/aurora_pavilion.glb")
const PRISM = preload("res://game/scale/maps/aurora/prism.gdshader")
const BEAM = preload("res://game/scale/maps/aurora/beam.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
var _w: W
var _hub: Vector3
var _rotor: MeshInstance3D
var _needle: MeshInstance3D
var _crystals := ShaderMaterial.new()
var _rays := ShaderMaterial.new()
var _escapements: Array[MeshInstance3D] = []

func build(parent: Node3D,works: W,site: Vector2,rim: PackedVector2Array,
		weather: Vector2) -> void:
	_w = works
	_hub = W.ground(site)
	_drum(rim)
	_hour_plate()
	_w.flush(parent,&"MeridianClock")
	_w.lanterns(parent,"DialLamps")
	for side: int in [-1,1]:
		var at := _hub+Vector3(side*3.326,1.337,3.326)
		var frame := Basis(Y,side*PI*0.25)
		_gear(parent,at,frame)
	_pavilion(parent)
	_beams(parent)
	_weather(parent,W.ground(weather))
	_w.pool(parent,_hub+Y*6.52+Z*1.43,Color("44fff0"),10.0,2.76)
	_w.pool(parent,_hub+Y*2.81+Z*5.35,Color("ffa03a"),7.43,2.34)

func _drum(rim: PackedVector2Array) -> void:
	# Follow the exact island vertices down through the cut in the deck.
	# Every profile ledge steps in towards the instrument, never into a lane.
	for i in range(1,rim.size()):
		var a := W.ground(rim[i-1])
		var b := W.ground(rim[i])
		var u := a.direction_to(b)
		var norm := u.cross(Y)
		var base := (a+b)*0.5
		var p := _hub.lerp(a,0.946)
		var q := _hub.lerp(b,0.946)
		_w.quad(a-Y*0.4,b-Y*0.4,b+Y*0.37,a+Y*0.37,W.INK)
		_w.quad(a+Y*0.37,b+Y*0.37,q+Y*2.14,p+Y*2.14,W.TEAL if i%4 else W.BLUE)
		_w.quad(p+Y*2.14,q+Y*2.14,_hub.lerp(q,0.59)+Y*2.78,_hub.lerp(p,0.59)+Y*2.78,W.INK)
		for height: float in [0.045,0.217,0.361,2.08,2.219]:
			var f := clampf((height-0.37)/1.77,0,1)
			var c := a.lerp(p,f)+Y*height
			var d := b.lerp(q,f)+Y*height
			_w.beam(c,d,0.113,W.LIGHT if height==0.217 else W.GOLD,0.071)
		_w.beam(a+Y*0.372,p+Y*2.136,0.095,W.BRONZE)
		if i%2==0 and i>5 and i<29:
			var medallion := base+Y*1.221-norm*0.057
			_w.arc(medallion,u,Y,0.321,0.044,W.GOLD,0,TAU,20)
			_w.rose(medallion+norm*0.019,u,Y,0.281,W.EDGE,W.BRONZE)
			_w.ball(medallion+norm*0.023,0.063,W.AQUA,6)
		if i%4==1:
			_w.lamp(p+Y*2.235,1.42)
	# The casing and shutter remain in front of the inset watch movement.
	_w.box(_hub+Vector3(0,1.936,2.854),Vector3(4.437,3.907,.094),W.INK)
	for side: int in [-1,1]:
		var jamb := _hub+Vector3(side*2.093,1.939,3.433)
		_w.box(jamb,Vector3(.198,3.878,1.124),W.BLUE)
		for dz: float in [-.493,-.252,.028,.271]:
			_w.box(jamb-X*side*.101+Z*dz,Vector3(.021,3.855,.035),W.GOLD)

func _hour_plate() -> void:
	_w.turn(_hub,[Vector2(2.79,1.98),Vector2(2.79,2.8),Vector2(2.87,2.84),
			Vector2(2.87,2.974),Vector2(2.78,3.019),Vector2(0,3.019)],
			[W.INK,W.GOLD,W.EDGE,W.BRONZE,W.BLUE],64)
	var plate := _hub+Y*3.028
	for r: float in [1.6,2.11,2.53,2.76]:
		_w.arc(plate,X,-Z,r,0.047,W.GOLD,0,TAU,72)
	for i in 96:
		var radial := X.rotated(Y,TAU*i/96)
		var length := 1.14 if i%4==0 else .22
		_w.line(plate+radial*(2.736-length),plate+radial*2.736,
				0.052 if i%4==0 else 0.022,W.EDGE)
		if i%4==0:
			_w.rose(plate+radial*2.337+Y*0.012,radial,radial.rotated(Y,PI*0.5),0.18)
	# North-pointing triangular gnomon and its rolled brass leading edge.
	for side: int in [-1,1]:
		var a := plate+X*side*0.095
		_w.tri(a,a-Z*2.52,a+Y*3.24,W.GOLD)
	_w.beam(plate-Z*2.55,plate+Y*3.24,0.228,W.EDGE)
	_w.beam(plate-Z*2.52,plate,0.19,W.BRONZE)
	_w.turn(plate,[Vector2(1.47,0),Vector2(1.407,0.28),Vector2(1.272,0.318),
			Vector2(1.118,0.757),Vector2(1.183,0.844),Vector2(0,0.844)],
			[W.GOLD,W.EDGE,W.TEAL,W.GOLD,W.MINT],40)

func _pavilion(parent: Node3D) -> void:
	var model := PAVILION.instantiate() as Node3D
	model.position = _hub
	parent.add_child(model)
	for part in model.find_children("*","MeshInstance3D",true,false):
		var piece := part as MeshInstance3D
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.visibility_range_end = 175.0
	_crystals.shader = PRISM
	_crystals.set_shader_parameter(&"fine",not _w.low)
	var fan := model.find_child("FiveIceLances",true,false) as MeshInstance3D
	fan.material_override = _crystals
	for i in range(-2,3):
		var ray := Vector3(sin(.37*i),cos(.37*i),-.07*absf(i)).normalized()
		var root := _hub+Y*3.343
		var h := 8.29-.66*absf(i)
		_w.glow(root+ray*h,1.29,Color("50c6ff"))
		_w.glow(root+ray*(h-1.62),2.03,Color("32c8ff"))
	for side: int in [-1,1]:
		_w.glow(_hub+Vector3(2.034*side,4.726,4.045),1.42,Color("ffaf41"))
		_w.glow(_hub+Vector3(3.484*side,3.626,2.356),1.26,Color("ffaf41"))
	_w.glow(_hub+Vector3(0,5.18,4.52),1.47,Color("fda648"))
	# Furnace light spilling from behind the central clockwork.
	_w.glow(_hub+Vector3(0,1.97,3.3),2.45,Color("ff7a1c"))
	_w.glow(_hub+Vector3(0,1.97,3.45),1.3,Color("ffc14d"))

# Soft shafts continue each crystal lance up into the aurora. Every shaft
# turns about its own axis to face the camera, so none reads as a flat card.
func _beams(parent: Node3D) -> void:
	if _w.low:
		return
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(-2,3):
		var ray := Vector3(sin(.37*i),cos(.37*i),-.07*absf(i)).normalized()
		var from := _hub+Y*3.343+ray*(8.29-.66*absf(i)-.4)
		for step in 8:
			for uv: Vector2 in [Vector2(-1,0),Vector2(1,0),Vector2(1,1),
					Vector2(-1,0),Vector2(1,1),Vector2(-1,1)]:
				var along := (step+uv.y)/8.0
				sheet.set_uv(Vector2(uv.x,along))
				sheet.set_uv2(Vector2(i,0))
				sheet.set_normal(ray)
				sheet.add_vertex(from+ray*along*(17.0-1.5*absf(i)))
	_rays.shader = BEAM
	var shafts := MeshInstance3D.new()
	shafts.name = "AuroraBeams"
	shafts.mesh = sheet.commit()
	shafts.material_override = _rays
	shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shafts.extra_cull_margin = 2.0
	parent.add_child(shafts)

func _gear(parent: Node3D,at: Vector3,frame: Basis) -> void:
	_w.drum(Vector3.ZERO,1.012,0.33,W.INK,W.FACE,36)
	_w.hoop(Z*0.188,0.967,0.088,0.236,W.GOLD,W.FACE)
	_w.hoop(Z*0.227,0.874,0.042,0.15,W.LIGHT,W.FACE)
	_w.hoop(Z*0.209,0.664,0.121,0.145,W.BRONZE,W.FACE,36)
	_w.hoop(Z*0.275,0.61,0.049,0.069,W.EDGE,W.FACE,36)
	for i in 24:
		var arm := Basis(Z,i*TAU/24)
		_w.box(arm.x*0.743+Z*0.23,Vector3(0.123,0.087,0.131),W.GOLD,arm)
		if i%4==0:
			_w.box(arm.x*0.354+Z*0.24,Vector3(0.501,0.081,0.091),W.GOLD,arm)
			_w.ball(arm.x*0.48+Z*0.301,0.039,W.EDGE,6)
	_w.drum(Z*0.229,0.235,0.351,W.GOLD,W.FACE,12)
	_w.drum(Z*0.412,0.113,0.044,W.TEAL,W.FACE,12)
	var gear := _w.flush(parent,&"ClockworkEast" if at.x>0 else &"ClockworkWest")
	gear.position = at
	gear.basis = frame
	_escapements.append(gear)

# An aneroid barometer on the north turnout. The separate playable
# Polar instrument stays on its own shelf, across the Arctic passage.
func _weather(parent: Node3D,base: Vector3) -> void:
	_w.place(parent,"Barometer",base)
	_needle = _w.place(parent,"AneroidNeedle",base+Y*2.016)
	_rotor = _w.place(parent,"WindCups",base+Y*3.13)

func advance(t: float) -> void:
	_crystals.set_shader_parameter(&"phase",t)
	_rays.set_shader_parameter(&"phase",t)
	_rotor.rotation.y = -2.24*t
	_needle.rotation.z = -0.365+0.149*sin(t*0.53)
	for gear in _escapements:
		var side := signf(gear.position.x)
		gear.basis = Basis(Y,side*PI*0.25)*Basis(Z,side*t*0.103)
