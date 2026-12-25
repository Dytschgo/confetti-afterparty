extends Node3D
## The meadow cutouts, collision and outfall positions share the export survey.
const Layout = preload("res://game/factory/valley/layout.gd")
const Mill = preload("res://game/factory/valley/mill.gd")
const Shop = preload("res://game/factory/valley/workshop.gd")
const FLOW = preload("res://game/factory/valley/current.gdshader")
const R := Layout.RIVER_HALF
const C := Layout.CANAL_HALF
const BED := -0.4
var _material := ShaderMaterial.new()
var _surface := SurfaceTool.new()
var _spray := ShaderMaterial.new()
var _seeds := RandomNumberGenerator.new()
var _banks := Shop.new()
var _low := false
var _clear := Vector4.ZERO


func blocked(p: Vector3, radius: float) -> bool:
	var border := radius + 0.22
	if p.z < Layout.outfall(0).z+C+border and absf(p.x) < R+border:
		return true
	for i in Layout.SITES.size():
		var q := Layout.outfall(i)
		if absf(p.z-q.z) > C+border or signf(p.x) != signf(q.x) or absf(p.x) > absf(q.x)+C+border:
			continue
		# The clocktower approach bridges the western feeder.
		if i == 0 and absf(p.x-Layout.SITES[1].x) < Layout.ROAD_HALF-radius:
			continue
		return true
	return false


func build(library: Array[Mesh], low: bool, calm: bool) -> void:
	_low = low
	_seeds.seed = 771
	_spray.shader = FLOW
	_spray.set_shader_parameter("speed",0.32 if calm else 1.0)
	_spray.set_shader_parameter("skimming",true)
	add_child(_banks)
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := Layout.outfall(0).z+C
	var middle := Layout.outfall(1).z
	var upper := Layout.outfall(3).z
	# New colours join on their own bank, gradually narrowing the existing lanes.
	_ribbon(Vector3(0,BED,start),Vector3(0,BED,middle),Vector3.RIGHT*R,[0,2])
	_ribbon(Vector3(0,BED,middle),Vector3(0,BED,upper),Vector3.RIGHT*R,[1,0,2])
	_ribbon(Vector3(0,BED,upper),Vector3(0,BED,-92),Vector3.RIGHT*R,[1,0,2,3])
	_wall(Vector3(-R,0,start),Vector3(R,0,start))
	for side: int in [-1,1]:
		var cursor := start
		for i in [0,2,1,3]:
			var mouth := Layout.outfall(i)
			if signf(mouth.x) != side:
				continue
			_wall(Vector3(side*R,0,cursor),Vector3(side*R,0,mouth.z+C))
			cursor = mouth.z-C
			var cap := mouth+Vector3.RIGHT*side*C
			var join := Vector3(side*R,mouth.y,mouth.z)
			_ribbon(cap+Vector3.UP*BED,join+Vector3.UP*BED,Vector3.BACK*C,[i])
			if mouth.y > 0:
				# A high spillway drops directly inside the northbound river.
				var rim := join+Vector3.UP*BED
				_ribbon(rim,Vector3(side*(R-0.86),BED,mouth.z),Vector3.BACK*C,[i])
			_wall(cap-Vector3.BACK*C,cap+Vector3.BACK*C)
			for lip: int in [-1,1]:
				var offset := Vector3.BACK*lip*C
				_wall(cap+offset,join+offset)
		_wall(Vector3(side*R,0,cursor),Vector3(side*R,0,-92))
	_banks.bake(library)
	var water := MeshInstance3D.new()
	water.mesh = _surface.commit()
	_material.shader = FLOW
	_material.set_shader_parameter("speed",0.32 if calm else 1.0)
	water.material_override = _material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _wall(a: Vector3, b: Vector3) -> void:
	var lateral := is_equal_approx(a.z,b.z)
	var count := ceili(a.distance_to(b) / (1.6 if _low else 0.92))
	for j in count:
		var p := a.lerp(b,(j+0.5)/count)
		var span := a.distance_to(b)/count
		if lateral and absf(p.z+1.0) < 2.0 and absf(p.x-Layout.SITES[1].x) < Layout.ROAD_HALF+span*0.5:
			continue
		var h := Layout.elevation(p.z)
		var shape := Vector3(span+0.002, h+1.1, 0.32) if lateral else Vector3(0.32,h+1.1,span+0.002)
		var tint := Color("63566a").lightened(0.048*(j%4))
		_banks.block(Vector3(p.x,h*0.5-0.46,p.z),shape,tint)
		shape.y = 0.15
		shape.x += 0.08 if not lateral else -0.022
		shape.z += 0.08 if lateral else -0.022
		_banks.block(Vector3(p.x,h+0.16,p.z),shape,Color("d9a17c") if j%5 else Shop.GOLD)


func _ribbon(a: Vector3, b: Vector3, extent: Vector3, dyes: Array) -> void:
	var width := 2.0*extent.length()/dyes.size()
	var length_m := a.distance_to(b)
	# A second layer of individual, tumbling slips rides the patterned current.
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = QuadMesh.new()
	batch.instance_count = ceili(length_m*width*dyes.size()*(7 if _low else 21))
	var downstream := a.direction_to(b)
	var right := extent.normalized()
	var normal := right.cross(downstream)
	if normal.y < 0:
		normal = -normal
	for i in batch.instance_count:
		var lane := i%dyes.size()
		var start := a+extent*(2.0*(lane+_seeds.randf_range(0.03,0.97))/dyes.size()-1.0)
		batch.set_instance_transform(i,Transform3D(Basis(right,normal,downstream),start))
		batch.set_instance_color(i,Color(Mill.PAPER[dyes[lane]].lightened(_seeds.randf_range(0.01,0.3)),dyes[lane]*0.25))
		batch.set_instance_custom_data(i,Color(_seeds.randf(),_seeds.randf(),_seeds.randf(),length_m))
	var flecks := MultiMeshInstance3D.new()
	flecks.multimesh = batch
	flecks.custom_aabb = AABB(a,Vector3.ZERO).expand(b).grow(extent.length()+0.3)
	flecks.material_override = _spray
	flecks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flecks)
	var rows := ceili(length_m*2)
	for lane in dyes.size():
		for row in rows:
			for corner: Vector2 in [Vector2.ZERO,Vector2.DOWN,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.RIGHT]:
				var u := (lane+corner.x)/dyes.size()
				var t := (row+corner.y)/rows
				var p := a.lerp(b,t)+extent*(2.0*u-1.0)
				_surface.set_uv(Vector2(corner.x*width,t*length_m))
				_surface.set_color(Color(Mill.PAPER[dyes[lane]],dyes[lane]*0.25))
				_surface.add_vertex(p)


## One workshop's paper leaves the water, 0 to 1.
func clear(mill: int, amount: float) -> void:
	_clear[mill] = amount
	_material.set_shader_parameter("clear",_clear)
	_spray.set_shader_parameter("clear",_clear)


func advance(clock: float) -> void:
	_material.set_shader_parameter("age",clock)
	_spray.set_shader_parameter("age",clock)
