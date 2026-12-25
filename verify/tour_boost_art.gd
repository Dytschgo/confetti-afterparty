extends SceneTree
const Boost := preload("res://game/scale/boost_art.gd")
const Model := preload("res://assets/props/lobby-vac-equipped.glb")
var failures := 0
var checks := 0

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(reason)

func _initialize() -> void:
	run.call_deferred()

func cycle(art: Boost, hz: int) -> Array:
	art._drive = 0
	art._phase = 0
	var poses := []
	for tenth in 19:
		if tenth in [1,3,5,7]:
			art.take_load(41,50)
		for j in int(hz/10.0):
			art.animate(1.0/hz,tenth < 8,tenth >= 2 and tenth < 7)
		var shine: Vector3 = art._enamels[0].get_shader_parameter("drive")
		poses.append([Vector3(art._drive,art._pressure,art._overdrive),art._shoulder.transform,shine])
	check(poses[0][0].y > 0.0 and poses[0][0].y < 0.9,"gradual startup")
	check(poses[5][2].x > poses[1][2].x and poses[5][2].z > 0.99,"boost reflection")
	check(poses[8][0].x != poses[7][0].x and poses[8][0].y > 0.5,"freewheel coast")
	check(is_equal_approx(poses[13][0].x,art._drive) and art._last_light.x == 0.0,"park and fade")
	check(is_equal_approx(art._shoulder.position.x,-0.256),"return to socket")
	return poses

# Trace the three visible assembly faces from the real equipped camera. A
# previous instrument passed mesh checks while being buried inside the case.
func visible_on_body(shell: TriangleMesh, point: Vector3, label: String, frame := Rect2(665,390,590,284)) -> void:
	var basis := Basis.from_euler(Vector3(-0.13,0.35,-0.10)).scaled(Vector3.ONE*0.74)
	var camera_from_model := Transform3D(basis,Vector3(0.45,-0.64,-1.04))
	var camera := camera_from_model.affine_inverse().origin
	var local := camera_from_model * point
	var pixel := Vector2(640,360)+Vector2(local.x,-local.y)*360.0/(-local.z*tan(deg_to_rad(77.0)*0.5))
	check(frame.has_point(pixel),"%s misses the tool frame at %s" % [label,pixel])
	check(shell.intersect_segment(camera,point).is_empty(),"%s hidden by case at %s" % [label,pixel])

func run() -> void:
	var rig := Model.instantiate() as Node3D
	root.add_child(rig)
	var art := Boost.new()
	root.add_child(art)
	art.setup(rig)
	var shell := (rig.get_node("Canister") as MeshInstance3D).mesh.generate_triangle_mesh()
	var hose := rig.get_node("Hose") as MeshInstance3D
	var hose_poses := [(hose.mesh.surface_get_arrays(0))[Mesh.ARRAY_VERTEX]]
	for shape in (hose.mesh as ArrayMesh).surface_get_blend_shape_arrays(0):
		hose_poses.append(shape[Mesh.ARRAY_VERTEX])
	var shoe := rig.get_node("Nozzle") as Node3D
	var original := shoe.position
	var draw := (shoe.get_node("SuctionPose") as Node3D).position
	var seen := {}
	var sheet := Image.create(9*96,3*96,false,Image.FORMAT_RGBA8)
	sheet.fill(Color("172128"))
	for kind in 3:
		for i in [9,5,3][kind]:
			var texture := Boost.icon(i) if kind == 0 else (Boost.motor_icon(i) if kind == 1 else Boost.skill_icon(i))
			check(texture != null,"missing texture")
			var im := texture.get_image()
			if im.is_compressed():
				im.decompress()
			im.convert(Image.FORMAT_RGBA8)
			var code := hash(im.get_data())
			check(not seen.has(code) and im.get_used_rect().size.x > 20,"distinct readable sprite")
			seen[code] = true
			im.resize(88,88)
			sheet.blend_rect(im,Rect2i(0,0,88,88), Vector2i(i*96+4,kind*96+4))
	var largest := 0
	var finishes := {}
	for rank in 9:
		for motor in 5:
			art.configure(rank,motor,[2,1,2])
			check(art._fins.size()==motor,"one cooling vane per motor")
			if motor:
				check(is_equal_approx(art._fins[-1].scale.x,0.34),"vane starts retracted during lift")
				for i in motor-1:
					check(is_equal_approx(art._fins[i].scale.x,1.0),"previous vanes stay extended")
			check(art._arms.size() == (2 if rank >= 2 else 0),"intake wings")
			if not motor and rank > 0:
				check(art._shoulder.position.x > -0.24,"housing starts in engaged socket")
			if motor:
				check(art._cartridges[-1].position.y < -0.06,"purchase starts below rail")
			var start := art._badge.get_child_count()
			art.configure(rank,motor,[2,1,2])
			check(art._badge.get_child_count() == start,"stable configuration")
			for i in 90:
				art.animate(1.0/60.0,i<50,i<30)
				if rank == 6:
					check(art._pleats.size()==6 and art._pleats[-1].position.y < 0.080 and art._pleats[0].position.y >= -0.071,"bellows travel")
				if rank == 8:
					var pivot: Vector3 = art._coupler.transform * Vector3(0.114,0,0)
					check(is_equal_approx(pivot.x,art._crosshead.position.x) and absf(pivot.y)<0.0001,"rod engages piston")
				for arm in art._arms:
					check(absf(arm.position.x)-0.064 < 0.287,"rail detached")
					if rank >= 6:
						check(arm.get_parent()==art._shoe and art._shoe.get_parent()==shoe,"saddle follows nozzle")
						var extent := (arm as MeshInstance3D).mesh.get_aabb()
						check(extent.position.z+art._shoe.position.z>0 and extent.end.z+art._shoe.position.z<0.268,"straight lip and rear clearance")
						check(extent.position.y+art._shoe.position.y> -0.043 and extent.end.y < 0.18,"inside vertical sweep")
				if i == 20 and motor == 4:
					visible_on_body(shell,art._shoulder.to_global(Vector3(0,0,0.055)),"shoulder")
					visible_on_body(shell,art._badge.to_global(Vector3(0,0,0.036)),"instrument")
					for cell in art._cartridges:
						visible_on_body(shell,cell.to_global(Vector3(0,0,0.031)),"motor")
					for step in 11:
						shoe.position = original + 0.1*step*draw
						visible_on_body(shell,art._shoe.to_global(Vector3(-0.22,-0.08,0.248)),"nozzle spine")
						if rank >= 6:
							visible_on_body(shell,art._arms[0].to_global(Vector3(-0.058,0.04,0.190)),"encore wing",Rect2(560,455,245,160))
					shoe.position = original
				if i == 35 and motor:
					for fin in art._fins:
						check(fin.scale.x > 1.17,"louvres extend on boost")
						var box := fin.mesh.get_aabb()
						visible_on_body(shell,fin.to_global(Vector3(box.position.x*0.72,0.013,0.043)),"cooling slit")
				if i == 20:
					check(art._pressure > 0.99 and art._overdrive > 0.99,"full power")
					for rotor in art._spinners:
						var axis := Vector3.BACK if rotor.get_parent() == art._badge else Vector3.UP
						check(rotor.basis.z.is_equal_approx(axis),"rotor escaped its axle")
						check(not is_zero_approx(rotor.basis.x.z) or not is_zero_approx(rotor.basis.x.y),"rotor stationary")
			check(art._pressure == 0 and art._overdrive == 0,"pressure decay")
			check(is_equal_approx(art._shoulder.position.x,-0.256),"shoulder reseats on release")
			check(art._engines.size()==[0,2,0,1,0,2,0,3,1][rank],"rank-specific turbines")
			var count := 0
			for part in [art._badge, art._shoe, art._shoulder, art._rack]:
				for m: MeshInstance3D in part.find_children("*","MeshInstance3D",true,false):
					count += m.mesh.surface_get_array_index_len(0)/3
			largest = maxi(count,largest)
			# Modelled fittings: at most the size of the machine they sit on.
			check(count < 18500,"triangle budget %d rank %d motor %d" % [count,rank,motor])
			check(art._cartridges.size()==motor,"one cartridge per upgrade")
			for fin in art._fins:
				check(is_equal_approx(fin.scale.x,1.0),"cooling vane resets on release")
			if motor == 4:
				# A common separating plane through all three authored hose poses
				# also bounds their linear interpolation, including equip travel.
				var front := -INF
				for vertices: PackedVector3Array in hose_poses:
					for p in vertices:
						front = maxf(front,art._shoulder.to_local(hose.to_global(p)).z)
				var base := art._shoulder.get_node("CoolingManifold") as MeshInstance3D
				var rear := base.mesh.get_aabb().position.z
				for fin in art._fins:
					rear = minf(rear,fin.mesh.get_aabb().position.z)
				# Even the maximum preload and compression leave a clear seat.
				# Local Z rotation keeps the separating plane parallel.
				check(rear-front > Boost.FIT_TRAVEL+0.009,"hose clears intake manifold during deployment")
			for cell in art._cartridges:
				check(absf(cell.position.y)<0.0001,"slide fully seated")
			var body := rig.get_node("Canister") as MeshInstance3D
			var panel := body.get_surface_override_material(0) as ShaderMaterial
			check(panel != null,"new enamel on canister")
			if panel:
				finishes[panel.get_shader_parameter("paint")] = true
	print("Maximum accessory triangles ",largest)
	check(finishes.size()==9,"nine distinct chassis paints")
	var reference := cycle(art,60)
	for hz in [10,30,120]:
		var sample := cycle(art,hz)
		for i in reference.size():
			for j in 3:
				check(reference[i][j].is_equal_approx(sample[i][j]),"drive timing %dHz frame %d channel %d" % [hz,i,j])
	art.take_load(0,50)
	art.animate(0.04,false,false)
	check(art._load==0.0 and art._compression==0.0,"empty pull stays still")
	art.take_load(50,50)
	art.animate(0.04,true,true)
	check(art._compression>0.5 and art._compression<0.6,"loaded mount compression")
	check(shoe.position.is_equal_approx(original),"load never changes the nozzle socket")
	art.configure(6,4,[2,1,2])
	art.animate(1.0,true,true)
	art._phase = TAU-0.00001
	var last := art._pleats[-1].position.y
	art.animate(0.00001,true,true)
	check(absf(last-art._pleats[-1].position.y)<0.0001,"no bellows snap at phase wrap")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sheet="):
			sheet.save_png(arg.trim_prefix("--sheet="))
	art.free()
	rig.free()
	print("Boost art: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
