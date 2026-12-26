extends "res://game/scale/maps/ocean/fittings.gd"
## Freight Yard. The walk-through box, casting feet and loaded stacks
## occupy the pads in layout.gd. The travelling spreader never lands.
const CONTAINERS := preload("res://assets/props/rebuild/ocean_container.glb")
const GANTRY := preload("res://assets/props/rebuild/ocean_gantry_crane.glb")
var _travel: MeshInstance3D
var _rail_origin: Vector3
## 0 on its round, 1 held above the pile while it lifts.
var grab := 0.0


func build(host: Node3D, tunnel: Vector2, feet: Array, controls: Vector2) -> void:
	var entry := xyz(tunnel)
	# Foundations seal the two island cutouts. The central flooring stays open.
	frame = Transform3D(Basis.IDENTITY,entry)
	box(Vector3(-2.80,-0.059,0),Vector3(2.56,0.116,4.20),IRON)
	box(Vector3(1.66,-0.059,0),Vector3(0.28,0.116,4.20),IRON)
	var freight := commit(host,"OpenContainerAndFreight").mesh as ArrayMesh
	append_art(freight,CONTAINERS,Transform3D(Basis.IDENTITY,entry),"Passage")
	_container(freight,entry+Vector3(-2.94,0.0,0),Vector3(2.27,2.07,4.18),"Red")
	_container(freight,entry+Vector3(-2.94,2.07,0),Vector3(2.27,2.07,4.18),"Blue")
	_container(freight,entry+Vector3(-1.14,4.35,0),Vector3(5.78,2.18,2.38),"Navy")
	var stack := Vector3(-15.1,0,-18.30)
	_container(freight,stack,Vector3(2.76,2.55,5.38),"Blue")
	_container(freight,stack+Y*2.55,Vector3(2.76,2.55,5.38),"Red")
	frame = Transform3D.IDENTITY
	var left := xyz(feet[0])
	var right := xyz(feet[1])
	bunting(right+Y*8.61,Vector3(13.1,8.14,-10.4),1.63,15,0.59)
	console(host,controls,1)
	var gantry := commit(host,"FreightGantry").mesh as ArrayMesh
	append_art(gantry,GANTRY,Transform3D(Basis.IDENTITY,(left+right)*0.5),"Gantry")
	_rail_origin = Vector3(controls.x,0,feet[0].y)
	_travel = MeshInstance3D.new()
	_travel.name = "TravellingSpreader"
	_travel.mesh = ArrayMesh.new()
	_travel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(_travel)
	append_art(_travel.mesh,GANTRY,Transform3D.IDENTITY,"TravellingGear")
	_container(_travel.mesh as ArrayMesh,Y*4.51,Vector3(4.22,1.69,1.841),"Ochre")


func advance(seconds: float) -> void:
	_travel.position = _rail_origin+X*lerpf(0.88*sin(seconds*0.285)-0.63,-1.75,smoothstep(0,1,grab))


## Underside of the hanging box, in hall metres.
func box_mouth() -> Vector3:
	return _travel.position+Y*4.5


func _container(target: ArrayMesh, p: Vector3, size: Vector3, variant: String) -> void:
	var axes := Basis.from_scale(size)
	if size.x > size.z:
		axes = Basis(Y,PI*0.5)*Basis.from_scale(Vector3(size.z,size.y,size.x))
	append_art(target,CONTAINERS,Transform3D(axes,p),variant)
