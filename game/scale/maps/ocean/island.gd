extends "res://game/scale/maps/ocean/fittings.gd"
## The summit is a raised masonry plinth inside its own solid island.
## Both flanks, the keeper's terrace and the skiff slip are level at y=0.
const TOWER := preload("res://assets/props/rebuild/ocean_lighthouse.glb")
const COTTAGES := preload("res://assets/props/rebuild/ocean_cottages.glb")
const PLANTS := preload("res://assets/props/rebuild/ocean_plants.glb")
const SLATE := Color("7d8f9c")
const SLIP := Vector3(17.82,WATER,-31.08)
# Blender sculpt: lofted red mail packet with a gold strake, wheelhouse,
# raked funnel, signal flags and mail sacks. Origin on the waterline.
const MAIL_BOAT := preload("res://assets/props/rebuild/ocean_mail_boat.glb")
var _lens: MeshInstance3D
var _skiff: Node3D


func build(host: Node3D, beacon: Vector2, helm: Vector2) -> void:
	art_instance(host,TOWER,"StripedLighthouse",Transform3D(Basis.IDENTITY,xyz(beacon)),"Lighthouse")
	# Posed by its node: baked into the mesh it would circle the whole hall.
	_lens = art_instance(host,TOWER,"FresnelLens",Transform3D.IDENTITY,"Optic")
	_lens.position = xyz(beacon,10.84)
	_coast()
	commit(host,"IslandShore",_stone)
	_planting()
	commit(host,"IslandPlanting",_matte)
	_cottage(Vector2(3.40,-36.65),Vector2(7.0,-38.60),"CottageAwning")
	_cottage(Vector2(11.40,-38.60),Vector2(14.70,-36.25),"CottageRing")
	frame = Transform3D.IDENTITY
	console(host,helm,2)
	commit(host,"KeepersTerrace")
	_skiff = MAIL_BOAT.instantiate() as Node3D
	_skiff.name = "MooredMailSkiff"
	host.add_child(_skiff)
	for mesh in _skiff.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func advance(seconds: float) -> void:
	_lens.rotation.y = seconds*0.59
	_skiff.position = SLIP+Y*(0.059*sin(seconds*1.64+0.45))
	_skiff.rotation = Vector3(0.022*sin(seconds*1.64),0.027,0.024*cos(seconds*1.37))


# Both walks round the island read these: foot, outward normal and phase.
func _shore(each: Callable) -> void:
	# Keep all the stone beyond the edge coping. Leave the two causeway
	# ends and the whole east slip free for the timber deck and skiff.
	var coast := [Vector2(5.2,-27.8),Vector2(2.8,-29.4),Vector2(1.75,-32.8),
		Vector2(3.4,-36.65),Vector2(7,-38.60),Vector2(11.4,-38.60),
		Vector2(14.7,-36.25),Vector2(16.1,-33.25)]
	for j in coast.size()-1:
		var a: Vector2 = coast[j]
		var b: Vector2 = coast[j+1]
		var normal := Y.cross(xyz(a.direction_to(b)))
		for i in 4:
			each.call(xyz(a.lerp(b,(i+0.5)/4.0)),normal,7*j+i,j==3 or j==5)


func _coast() -> void:
	_shore(func(edge: Vector3, normal: Vector3, n: int, walled: bool) -> void:
		var crown := _crown(n,walled)
		if walled:
			# A slim row between the quay and the cottage sea wall.
			rock("BoulderC",edge+normal*0.53-Y*2.0,Vector3(0.40,2.0+crown,0.33),0.0,SLATE)
			return
		var reach := 0.80+0.12*sin(n*2.6)
		rock(["BoulderA","BoulderB"][n%2],edge+normal*(reach+0.13)-Y*2.0,
			Vector3(reach,2.0+crown,reach*0.94),n*2.13,SLATE)
		if n%2==0:
			rock("BoulderC",edge+normal*(2*reach+0.36)-Y*2.0,
				Vector3(0.66,1.24+0.24*sin(n*1.7),0.58),n*1.31,SLATE.darkened(0.06)))
	for foot: Vector3 in _trees():
		rock("BoulderA",foot-Y*2.0,Vector3(0.96,2.07,0.92),foot.x,SLATE)
	# Rocks against the outer corners of both sea walls.
	for plot: Transform3D in [_plot(Vector2(3.40,-36.65),Vector2(7.0,-38.60)),
			_plot(Vector2(11.40,-38.60),Vector2(14.70,-36.25))]:
		frame = plot
		for s: int in SIDES:
			rock("BoulderB",Vector3(s*2.72,-2.0,-2.55),Vector3(0.86,1.72,0.94),s*1.4,SLATE)
			rock("BoulderA",Vector3(s*2.30,-2.0,-3.96),Vector3(1.02,2.24,0.98),s*2.2,SLATE)
		rock("BoulderB",Vector3(0.3,-2.0,-4.40),Vector3(1.15,1.80,0.80),0.6,SLATE)
	frame = Transform3D.IDENTITY


func _crown(n: int, walled: bool) -> float:
	return -0.24+0.09*sin(n*1.9) if walled else 0.05+0.17*sin(n*2.6)


func _trees() -> Array[Vector3]:
	# The cypresses stand clear of both cottage eaves and doors.
	return [Vector3(1.24,0,-34.14),Vector3(7.36,0,-39.82),Vector3(16.13,0,-36.58)]


func _planting() -> void:
	_shore(func(edge: Vector3, normal: Vector3, n: int, walled: bool) -> void:
		var reach := 0.80+0.12*sin(n*2.6)
		var at := edge+normal*(0.53 if walled else reach+0.10)+Y*(_crown(n,walled)-0.05)
		for tree in _trees():
			if at.distance_to(tree)<0.62:
				return
		var size := 0.86 if walled else 1.0+0.12*sin(n*3.1)
		cast(PLANTS,"Thrift" if n%3==1 else "Daisies",
			Transform3D(Basis(Y,n*1.9).scaled(Vector3.ONE*size),at)))
	var trees := _trees()
	cast(PLANTS,"StonePine",Transform3D(Basis.IDENTITY,trees[0]))
	cast(PLANTS,"Cypress",Transform3D(Basis.IDENTITY,trees[1]))
	cast(PLANTS,"Cypress",Transform3D(Basis(Y,2.2).scaled(Vector3(1,0.95,1)),trees[2]))


# The plot lies outside the rim edge from a to b, with its door toward it.
func _plot(a: Vector2, b: Vector2) -> Transform3D:
	var along := xyz(a.direction_to(b))
	return Transform3D(Basis(along,Y,along.cross(Y)),xyz((a+b)*0.5))


func _cottage(a: Vector2, b: Vector2, title: String) -> void:
	frame = _plot(a,b)
	cast(COTTAGES,title,Transform3D.IDENTITY)
	if title=="CottageRing":
		life_ring(Vector3(0,3.80,-0.958),0.245)
	frame = Transform3D.IDENTITY
