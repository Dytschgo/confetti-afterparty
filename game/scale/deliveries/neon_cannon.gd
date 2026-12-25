extends Node3D
## One twin-barrelled encore cannon on the crown of a curtain arch. The show
## aims, charges and fires it; between encores it rests level.
const MODEL := preload("res://assets/props/rebuild/neon_cannon.glb")
const FINISH := preload("res://game/scale/maps/neon/finish.gdshader")
const TURNTABLE := 0.27
const TRUNNION := 0.66
const TUBE := 0.31
const MUZZLE := 1.125
const SIZE := 1.25
const REST := 0.10
const KICK := 0.34
var hue := Color.WHITE
var calm := false
var charge := 0.0
var _head := Node3D.new()
var _gun := Node3D.new()
var _barrels: Array[Node3D] = []
var _glass: Array[StandardMaterial3D] = []
var _heat := [0.0,0.0]
var _flash: OmniLight3D
var _yaw := 0.0
var _pitch := REST
var _want := Vector2(0,REST)

func setup(low: bool, reduced: bool, tint: Color) -> void:
	calm = reduced
	hue = tint
	scale = Vector3.ONE*SIZE
	var paint := ShaderMaterial.new()
	paint.shader = FINISH
	paint.set_shader_parameter(&"simple",low)
	var art := MODEL.instantiate()
	_part(art,"Mount",self,paint)
	add_child(_head)
	_head.position.y = TURNTABLE
	_part(art,"Head",_head,paint)
	_head.add_child(_gun)
	_gun.position.y = TRUNNION
	_part(art,"Cradle",_gun,paint)
	for side: float in [-1.0,1.0]:
		var tube := Node3D.new()
		tube.position.x = side*TUBE
		_gun.add_child(tube)
		_barrels.append(tube)
		_part(art,"Barrel",tube,paint)
		var glass := StandardMaterial3D.new()
		glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glass.append(glass)
		_part(art,"Coil",tube,glass)
	art.free()
	if not low:
		_flash = OmniLight3D.new()
		_flash.light_color = Color("ffdf9c")
		_flash.omni_range = 9.0
		_flash.light_energy = 0.0
		_flash.position = Vector3(0,0,MUZZLE+0.35)
		_flash.hide()
		_gun.add_child(_flash)
	rest()
	_yaw = _want.x
	tick(0.0)

func _part(art: Node, title: String, parent: Node3D, paint: Material) -> void:
	var part := MeshInstance3D.new()
	part.mesh = (art.find_child(title,true,false) as MeshInstance3D).mesh
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)

func _pivot() -> Vector3:
	return position+Vector3(0,(TURNTABLE+TRUNNION)*SIZE,0)

func _angles(target: Vector3) -> Vector2:
	var to := target-_pivot()
	var flat := Vector2(to.x,to.z).length()
	# Lob the paper: well above the straight line to the landing place.
	return Vector2(atan2(to.x,to.z),clampf(atan2(to.y,flat)+0.62,0.12,0.85))

func rest() -> void:
	_want = Vector2(_angles(Vector3(0,0,3)).x,REST)
	charge = 0.0

func aim(target: Vector3) -> void:
	_want = _angles(target)

## Where the paper of a shot at this target leaves the barrel.
func mouth(target: Vector3, barrel: int) -> Vector3:
	var a := _angles(target)
	var axes := Basis(Vector3.UP,a.x)*Basis(Vector3.RIGHT,-a.y)
	return _pivot()+axes*(Vector3((barrel*2-1)*TUBE,0,MUZZLE)*SIZE)

func fire(barrel: int) -> void:
	_heat[barrel] = 1.0
	if _flash:
		_flash.light_energy = 2.0 if calm else 6.0
		_flash.show()

func tick(delta: float) -> void:
	var ease := 1.0-exp(-7.0*delta)
	_yaw = lerp_angle(_yaw,_want.x,ease)
	_pitch = lerpf(_pitch,_want.y,ease)
	_head.rotation.y = _yaw
	_gun.rotation.x = -_pitch
	for i in 2:
		_heat[i] = maxf(0.0,_heat[i]-delta/0.55)
		var h: float = _heat[i]
		# A hard kick, then the spring pushes the barrel back.
		_barrels[i].position.z = 0.0 if calm else -KICK*h*h*minf(1.0,(1.0-h)*14.0+0.35)
		_glass[i].albedo_color = hue.darkened(0.72).lerp(hue,charge).lerp(Color("fff3cf"),h)
	if _flash and _flash.visible:
		_flash.light_energy = maxf(0.0,_flash.light_energy-delta*16.0)
		_flash.visible = _flash.light_energy > 0.0
