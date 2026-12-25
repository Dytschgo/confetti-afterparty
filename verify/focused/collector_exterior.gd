extends SceneTree
const Model = preload("res://game/scale/collector_exterior.gd")
const Ride = preload("res://game/scale/ride_collector.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("collector-exterior")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var park := Vector2(1.55,8.0)
	for low in [false,true]:
		var body := Model.new()
		root.add_child(body)
		body.setup(low)
		var obj := body.get_node("Express101") as MeshInstance3D
		var limits := obj.get_aabb()
		t.check(limits.size.y>1.4 and limits.end.y<1.49 and absf(limits.position.y)<0.0001,"tires on floor and beacon below eye")
		t.check(limits.position.x>=-Ride.HALF_WIDTH and limits.end.x<=Ride.HALF_WIDTH and limits.position.z>=-Ride.HALF_LENGTH and limits.end.z<=Ride.HALF_LENGTH,"vehicle within driver bounds "+str(limits))
		var tris := 0
		var valid := true
		for i in obj.mesh.get_surface_count():
			var data := obj.mesh.surface_get_arrays(i)
			var ids: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
			for j in range(0,ids.size(),3):
				var a := vertices[ids[j]]
				var cross := (vertices[ids[j+2]]-a).cross(vertices[ids[j+1]]-a)
				if not cross.is_finite() or cross.normalized().dot(normals[ids[j]])<0.99:
					valid = false
				tris += 1
		t.check(valid and obj.mesh.get_surface_count()==3 and tris>1000 and tris<25000,"finite outward triangles and three surfaces: %d low=%s"%[tris,low])
		var safe := true
		for i in 16:
			var angle := TAU*i/16
			var ride := Ride.new()
			ride.setup(park,angle,func(_p: Vector2) -> bool: return true)
			for step in [Vector2(1.03,0),Vector2(-1.03,0),Vector2(0,1.42),Vector2(0,-1.42)]:
				var p: Vector2 = park + step.rotated(-angle)
				var eye := Vector3(p.x,1.64,p.y)
				body.sync(park,angle,0,false,eye)
				safe = safe and body.visible and not body.blocks(p) and body.blocks(park) and ride.mount(p)
				body.sync(park,angle,0,true,eye)
				safe = safe and not body.visible and not body.blocks(p) and ride.dismount().is_finite()
				body.sync(park,angle,0,false,Vector3(park.x,1.64,park.y))
				safe = safe and not body.visible and not body.blocks(park)
		t.check(safe,"side, nose, rear, mount, near-eye and rotated clearances")
		_survey(body,obj.mesh,low)
		body.free()
	t.finish(self)

const Field = preload("res://game/scale/field.gd")

func _survey(model: Model, mesh: ArrayMesh, low: bool) -> void:
	# Fetch the actual indexed tire geometry and its rigid bone assignment.
	var data := mesh.surface_get_arrays(Model.ENAMEL)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
	var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
	var bottom := Vector4(INF,INF,INF,INF)
	for j in vertices.size():
		var k := bones[4*j]-1
		if k>=0 and k<4 and weights[4*j]>0.999:
			bottom[k] = minf(bottom[k],vertices[j].y)
	if not t.check(bottom.is_zero_approx(),"all four indexed tires touch the rest plane"):
		return
	var cases := [Vector2(1.16,6.66),Vector2(2.4,1.85),Vector2(0,8),Vector2(1.16,7.72),Vector2(8.30,8.15)]
	# Cross steep boundaries at both lane ends as well as the station apron.
	for x in range(-9,10):
		for z in [-8.15, -7.75, 7.75, 8.15]:
			cases.append(Vector2(x,z))
	for z in range(-7,8):
		for x in [-10.0, -9.5, 9.5, 10.0]:
			cases.append(Vector2(x,z))
	var sample_count := 0
	var worst := 0.0
	var worst_before := 0.0
	var lean := 0.0
	for lap in [0,1,4]:
		var field := Field.new()
		if not t.check(field.setup(100000000,4819+107*8+997*lap,{},true,true),"fresh Express lap %d"%lap):
			return
		var neutral := field.snapshot()
		for pos: Vector2 in cases:
			for yaw in [0.0,0.49,-1.3,PI/2,PI]:
				sample_count += 1
				var row := _measure(model,field,pos,yaw,bottom)
				worst_before = maxf(worst_before,row.x)
				worst = maxf(worst,row.y)
				lean = maxf(lean,row.z)
				if lap==0 and yaw==0.0 and pos in cases.slice(0,5):
					print("Parked ",pos," before, after, degrees: ",row)
		t.check(field.snapshot()==neutral,"unchanged ID spans and column heights")
		# Cut a hollow under one corner, then clean the whole footprint.
		var bay: Vector2 = cases[0]
		var target := bay+Vector2(0.435,0.58)
		for radius in [0.37,2.05]:
			var eye := Vector3(target.x,field.height(target)+0.30,target.y)
			var count := field.pull(eye,Vector3.DOWN,2000000,radius)
			t.check(count>0 and field.live_count<100000000,"real floor cut at radius %.2f"%radius)
			var left := field.live_count
			var row := _measure(model,field,bay,0.0,bottom)
			worst = maxf(worst,row.y)
			t.check(left==field.live_count and row.y<0.001,"no collection or visible gaps after cut")
			target = bay
	print("PARKED_CONTACT ",JSON.stringify({"low":low,"parking_poses":sample_count,"baseline_m":worst_before,"residual_m":worst,"tilt_deg":lean}))
	t.check(sample_count>=2100 and worst_before>3.0 and worst<0.001 and lean>10.0 and lean<14.1,"capped bank, physical contact at four treads")

func _measure(model: Model, field: Field, at: Vector2, yaw: float, bottom: Vector4) -> Vector3:
	var old := field.footing(at)
	var before := 0.0
	var residual := 0.0
	var safe := true
	for offset in [Vector2(1.03,0),Vector2(-1.03,0),Vector2(0,1.42),Vector2(0,-1.42)]:
		var p: Vector2 = at + offset.rotated(-yaw)
		model.sync(at,yaw,old,false,Vector3(p.x,1.64+field.footing(p),p.y),field)
		safe = safe and model.visible and not model.blocks(p) and model.blocks(at)
	for i in 4:
		var patch := Vector2(-0.435 if i<2 else 0.435,-0.58 if i%2==0 else 0.58)
		var world := model.transform*model._rig.get_bone_pose(i+1)*Vector3(patch.x,bottom[i],patch.y)
		var ground := field.height(Vector2(world.x,world.z))
		before = maxf(before,absf(old-ground))
		residual = maxf(residual,absf(world.y-ground))
		safe = safe and Vector2(world.x,world.z).distance_to(at+patch.rotated(-yaw))<0.0001
		var jack := model._rig.get_bone_pose(i+5)
		var foot := jack * Vector3(0,Ride.TIRE_RADIUS,0)
		var head := jack * Vector3(0,Ride.TIRE_RADIUS+Model.REST,0)
		var stripe := model._rig.get_bone_pose(i+9)*Vector3(0,Ride.TIRE_RADIUS+Model.REST*0.56,0)
		safe = safe and absf(foot.y+old-ground-Ride.TIRE_RADIUS)<0.001 and foot.y<stripe.y and stripe.y<head.y
		safe = safe and absf(stripe.y-lerpf(foot.y,head.y,0.56))<0.001
	var angle := rad_to_deg(model._rig.get_bone_pose(0).basis.y.angle_to(Vector3.UP))
	if not safe or residual>0.001:
		t.check(false,"suspension and exit clearance at %s yaw %.3f residual %.4f safe %s"%[at,yaw,residual,safe])
	return Vector3(before,residual,angle)
