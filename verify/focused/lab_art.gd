extends SceneTree
## Run with --headless --audio-driver Dummy --script res://verify/focused/lab_art.gd
const Lab := preload("res://game/scale/orbital_passage.gd")
const Fixture := preload("res://verify/focused/fixture.gd")
var t := Fixture.new("lab-art")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_check.call_deferred()

func _check() -> void:
	for low in [false,true]:
		var annex := Lab.new()
		root.add_child(annex)
		annex.setup(low)
		var hall := annex.get_node("StarLabs") as MeshInstance3D
		t.check(hall.mesh.get_surface_count()==1,"single shared hall surface")
		var loop := annex.areas(false)
		t.check(annex.piles()==[Vector2(-6,-4.5),Vector2(0,-11),Vector2(6,-4.5)] and annex.discovery()==Vector2(0,-5.5),"unaltered targets")
		var vertices := 0
		for site in 3:
			vertices += _check_bay(annex,site)
			annex.lab_progress(site,0.5,true)
			t.check(annex.lab_fill[site]==0.5 and (annex.lab_lit & (1<<site))==0,"partial dial")
			annex.lab_progress(site,1.0)
			annex.tick(0.9)
			t.check((annex.lab_lit & (1<<site))!=0,"dial still completes")
		print("LAB_ART low=",low," triangles=",vertices/3)
		t.check(vertices<=3*(2500 if low else 4000),"added triangles within preset allowance")
		annex.reveal()
		annex.tick(1.0)
		t.check(annex.areas(false)==loop and annex.areas(true).size()==loop.size()+1 and annex._lens.visible and is_equal_approx(annex._lens.position.y,1.0),"lens and bridge unaffected")
		annex.free()
	t.finish(self)

func _check_bay(annex: Lab, site: int) -> int:
	# Isolate the exact additions. Also catch a detached helper that no longer
	# contributes to StarLabs by checking representative geometry in the hall.
	var side := site!=1
	var pad := annex.piles()[site]
	var axes := Basis(Vector3.UP,(3 if site==2 else 1-site)*PI/2)
	var origin := Vector3(pad.x,0,pad.y)
	var centre := origin+Vector3.UP*(2.12 if side else 2.68)-axes.z*(2.66 if side else 1.87)
	var tint: Color = [Lab.CYAN,Lab.GOLD,Lab.IRIS][site]
	annex._begin()
	annex._workstation(site,centre,axes,tint)
	var mesh := annex._batch.commit()
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var hall := annex.get_node("StarLabs") as MeshInstance3D
	var all_verts: PackedVector3Array = hall.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var safe := true
	var feet := 0
	var profile := 0
	var etch := 0
	var matches := false
	for v in verts:
		var q := axes.transposed()*(v-origin)
		if absf(q.z)<1.2:
			# No new marks overlap the star or the progress bars.
			var r := Vector2(q.x,q.z).length()
			safe = safe and r>0.74 and r<1.0 and v.y>0 and v.y<0.006
			etch += 1
		else:
			safe = safe and v.is_finite() and q.z<(-1.65 if side else -1.51) and q.z>=(-3.69 if side else -2.90)
			if v.y<0 and q.z>(-1.75 if side else -1.60):
				feet += 1
			if q.x>1.6 and v.y>1.2:
				if profile==0:
					for u in all_verts:
						if v.distance_squared_to(u)<0.000001:
							matches = true
							break
				profile += 1
	t.check(safe and feet>0 and profile>100 and matches,"outboard silhouette and braced mounting %d"%site)
	t.check(etch==4*6*((6 if annex._low else 10)+site+2),"station index %d"%site)
	return verts.size()
