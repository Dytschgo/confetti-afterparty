extends RefCounted
## An open-ended, flowing ice grotto, sculpted in Blender. The load-bearing ice is entirely
## inside the two surveyed islands. Only the vault spans the travel lane.
const W = preload("res://game/scale/maps/aurora/atelier.gd")
const GROTTO = preload("res://assets/props/rebuild/aurora_glacier_arch.glb")
const ICE = preload("res://game/scale/maps/aurora/grotto.gdshader")
const Y := Vector3.UP
const PALE := Color("7adff5cc")
var _w: W
var _start: Vector3
var _along: Vector3
var _across: Vector3
var _run: float
var _half: float
var _width: float
var _ice: TriangleMesh

func build(parent: Node3D,works: W,mouth: Vector2,axis: Vector2,crossway: Vector2,
		length_m: float,half_span: float,pier: float) -> void:
	_w = works
	_start = W.ground(mouth)
	_along = W.ground(axis)
	_across = W.ground(crossway)
	_run = length_m
	_half = half_span
	_width = pier
	_grotto(parent)
	for s: int in [-1,1]:
		_footings(s)
		_sconces(s)
	_w.flush(parent,&"PierSconces")
	_w.lanterns(parent,"PassLamps")
	var center := _start+_along*(_run*0.5)
	_w.pool(parent,center+Y*5.35,Color("3edfff"),9.8,2.88)
	_w.pool(parent,_start+Y*3.02-_along,Color("66fff4"),7.8,1.72)
	_w.pool(parent,_start+Y*3.02+_along*(_run+1),Color("94baff"),7.8,1.74)

func _point(u: float,h: float,z: float) -> Vector3:
	return _start+_across*u+Y*h+_along*z

# The casting is authored in pass space: -x across, +z along. Its meshes move
# up to the hall so the vault and drips stay ordinary direct children.
func _grotto(parent: Node3D) -> void:
	var model := GROTTO.instantiate() as Node3D
	var seat := Transform3D(Basis(-_across,Y,_along),_start)
	_ice = (model.find_child("BlueIcePiers",true,false) as MeshInstance3D).mesh.generate_triangle_mesh()
	var ice := ShaderMaterial.new()
	ice.shader = ICE
	for title: String in ["BlueIcePiers","RimeVault","IceTeeth"]:
		var part := model.find_child(title,true,false) as MeshInstance3D
		part.get_parent().remove_child(part)
		part.owner = null
		part.transform = seat
		part.material_override = ice
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(part)
	model.free()

# Brass footings mark both safe sides of the pass at ground level.
func _footings(side: int) -> void:
	for radius: float in [_half-0.18,_half-0.29]:
		var a := _point(radius*side,0.003,0.0)
		var b := a+_along*_run
		_w.line(a,b,0.033,W.GOLD)
		for k in 6:
			var at := a+_along*((k+0.5)*_run/6.0)
			_w.line(at-_along*0.15,at+_along*0.15,0.044,W.AQUA)

# Distance from the middle of the pass to the ice at this height. The casting
# is cut in uneven facets, so each lamp is fitted to the wall behind it.
func _wall(side: int,h: float,along: float) -> float:
	var out := Vector3(-side,0,0)
	var from := Vector3(0,h,along)
	var hit := _ice.intersect_segment(from,from+out*(_half+_width+1.0))
	return absf((hit.position as Vector3).x) if hit else _half+0.3

func _sconces(side: int) -> void:
	var inward := -_across*side
	for j in 3:
		# The near pier begins behind the wind-vane clock.
		var along := 2.2 if side<0 and j==0 else 1.5+j*3.0
		var middle := 2.574
		# The wreath lies flat against the most forward facet it touches.
		var face := _wall(side,middle,along)
		for k in 24:
			var a := TAU*k/24
			for r: float in [0.40,0.62,0.80]:
				face = minf(face,_wall(side,middle+r*sin(a),along+r*cos(a)))
		var plate := (face-0.07)*side
		var lamp := (face-0.47)*side
		var center := _point(plate,middle,along)
		_w.arc(center,_along*side,Y,0.479,0.059,W.GOLD,0,TAU,28)
		_w.arc(center+inward*0.012,_along*side,Y,0.541,0.073,PALE,0,TAU,24)
		_w.rose(center+Y*0.672+inward*0.01,_along*side,Y,0.197)
		# A boss in the wreath carries the arm. Its root is buried in the ice.
		var foot := _point(lamp,2.284,along)
		var root := _point((_wall(side,2.284,along)+0.16)*side,2.284,along)
		_w.beam(root,foot+inward*0.05,0.105,W.BRONZE)
		_w.beam(_point((_wall(side,1.90,along)+0.10)*side,1.90,along),foot-Y*0.045,0.072,W.GOLD)
		_w.beam(_point((_wall(side,middle-0.479,along)+0.1)*side,middle-0.479,along),center-Y*0.479,0.06,W.GOLD)
		_w.beam(_point((_wall(side,middle+0.479,along)+0.1)*side,middle+0.479,along),center+Y*0.479,0.06,W.GOLD)
		_w.lamp(foot,1.297)
		if _w.low:
			continue
		for k in 13:
			var t := k*1.957+side
			var up := 2.598+1.332*sin(t)
			var on := along+0.03+0.88*cos(t)
			var bubble := _point((_wall(side,up,on)-0.02)*side,up,on)
			_w.arc(bubble,_along*side,Y,0.035+0.026*cos(2.61*k),0.009,W.FROST,0,TAU,10)
