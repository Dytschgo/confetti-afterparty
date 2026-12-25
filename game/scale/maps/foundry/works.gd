extends RefCounted
## Three permanent walk-up instruments. All input, unlocks and activity
## cameras belong to the host. These models remain in the hall throughout.
const C = preload("res://game/scale/maps/foundry/cast.gd")
const Press = preload("res://game/scale/maps/foundry/press.gd")
const Glasshouse = preload("res://game/scale/maps/foundry/glasshouse.gd")
const Crane = preload("res://game/scale/maps/foundry/crane.gd")
const CONSOLES = preload("res://assets/props/rebuild/foundry_consoles.glb")
const Y := Vector3.UP
const Z := Vector3.BACK
var _press := Press.new()
var _lift := Crane.new()
var _needle: MeshInstance3D

func build(parent: Node3D, m: C, kilns: Vector2, press: Vector2, crane: Vector2,
		aims: Array[Vector3], names: Array) -> void:
	Glasshouse.new().build(parent,m,Vector3(kilns.x,0,kilns.y))
	_press.build(parent,m,Vector3(press.x,0,press.y))
	_lift.build(parent,m,Vector3(crane.x,0,crane.y))
	var shells := C.meshes(CONSOLES)
	for i in aims.size():
		var axes := Basis(Y,PI*.5) if i==0 else Basis.IDENTITY
		# The plaque sits 40 mm proud of the solid face. Its centre is the
		# host's exact 3D aim point even when the console faces the canal.
		var foot := aims[i]-axes.z*.58-Y*aims[i].y
		m.frame = Transform3D(axes,foot)
		m.label(parent,names[i],Vector3(0,aims[i].y,.58),.00235)
		var title: String = ["GlassTable","PunchClock","GantryDesk"][i]
		m.cast(shells[title])
		m.install(parent,title)
		if i==1:
			m.cast(shells["PressureNeedle"])
			_needle = m.install(parent,"PressureNeedle")
			_needle.position = foot+Vector3(0,1.53,-.221)

func advance(seconds: float) -> void:
	_press.advance(seconds)
	_lift.advance(seconds)
	_needle.rotation.z = -.08-.76*sin(seconds*1.06)
