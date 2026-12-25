extends SceneTree
## Elevation and conservation for the count-scaled Grand Tour recipe.
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/scale/field.gd")
const View = preload("res://game/scale/view.gd")
const Tour = preload("res://game/scale/tour.gd")
const Rooms = preload("res://game/scale/rooms.gd")
const Station = preload("res://game/scale/service_station.gd")
const PEAKS := [0.85,1.47,2.40,3.10,3.75,4.50,3.35,4.00,4.50]
const ORDER := [0,1,2,3,6,4,7,5,8]
var t := Fixture.new("tower-scale")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

# Bound the static envelope using the actual imported triangles. A metre
# bin includes all contributing columns within the 92 cm footing radius.
func _clearance(stage: int, field: Field) -> float:
	var tops := PackedFloat32Array()
	tops.resize(24*20)
	for c in field.CELLS:
		var x := (c%Field.WIDTH)/10
		var z := (c/Field.WIDTH)/10
		var eye := maxf(1.64,1.64-Field.PASS_HEIGHT+field.remaining[c]*field.rise)
		var slot := x+24*z
		tops[slot] = maxf(tops[slot],eye)
	var room := (load("res://assets/scale/%s.glb" % Rooms.HALLS[stage]) as PackedScene).instantiate()
	root.add_child(room)
	var gap := INF
	for child in room.find_children("*","MeshInstance3D",true,false):
		var part := child as MeshInstance3D
		if part.name in Rooms.MOTION:
			continue
		var faces := part.mesh.get_faces()
		var pose := part.global_transform
		for i in range(0,faces.size(),3):
			var a := pose*faces[i]
			var b := pose*faces[i+1]
			var c := pose*faces[i+2]
			var lo := a.min(b).min(c)
			var hi := a.max(b).max(c)
			if hi.y <= 0.003 or lo.y >= 7.0 or hi.x <= -12 or lo.x >= 12 or hi.z <= -10 or lo.z >= 10:
				continue
			for z in range(maxi(0,floori(lo.z+9.08)),mini(20,ceili(hi.z+10.92))):
				for x in range(maxi(0,floori(lo.x+11.08)),mini(24,ceili(hi.x+12.92))):
					gap = minf(gap,lo.y-tops[z*24+x])
	room.free()
	return gap

func _room(stage: int) -> float:
	var tour := Tour.new()
	tour.stage = stage
	var f := Field.new()
	var title: String = Rooms.HALLS[stage]
	if not t.check(f.setup(tour.total(),tour.seed_value(),{},true,true) and f.towers,title+" fresh towers"):
		return 0
	var count := 0
	var high := 0
	var peak := 0
	var valid := true
	var lane := true
	for c in f.CELLS:
		var p := f.centers[c]
		var n := f.remaining[c]
		valid = valid and n == f.first[c+1]-f.first[c] and n <= 65535 and (n>0) != Station.reserved(p)
		count += int(n>0)
		high += int(n*f.rise>1.64)
		if absf(p.x)<0.30 and n*f.rise>Field.PASS_HEIGHT:
			lane = false
		if n > f.remaining[peak]:
			peak = c
	var volume := f.live_count*f.rise*Field.PITCH*Field.PITCH
	var height := f.remaining[peak]*f.rise
	var gap := _clearance(stage,f)
	var stride := maxi(1,roundi(0.007/f.rise))
	print("TOWER ",JSON.stringify({"room":title,"pieces":f.live_count,"area_m2":count*0.01,
		"above_1_64_m2":high*0.01,"peak_m":height,"volume_m3":volume,
		"static_eye_clearance_min_m":minf(gap,7.0-(height+1.40)),"stride":stride}))
	t.check(valid and count==45072 and f.first[0]==0 and f.first[-1]==tour.total(),title+" protected footprint and address ranges")
	t.check(lane and f.can_walk(Vector2(0,8)) and f.footing(Vector2(0,8))<0.01,title+" entry and central route")
	t.check(gap>=0.15 and is_equal_approx(height,PEAKS[stage]),title+" climbable crest clears overhead hardware")
	t.check(f.remaining[peak]<=View.PACKET*View.MAX_PACKETS*stride,title+" exposed cut wall fits packet limit")
	if tour.total()==100000000:
		t.check(high>=f.CELLS/2,title+" half the floor above standing eye")
	var p := f.centers[peak]
	var eye := Vector3(p.x,1.64+f.footing(p),p.y)
	var taken := f.pull(eye,Vector3.DOWN,17,0.04,4.5)
	t.check(taken==17 and f.taken.size()==3 and f.taken[0]==peak and f.taken[1]==f.first[peak+1]-taken,title+" exact crest pull")
	var restored := Field.new()
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(f.snapshot()))
	t.check(restored.setup(tour.total(),tour.seed_value(),snapshot) and restored.towers and restored.furnished
		and restored.first==f.first and restored.remaining==f.remaining and restored.live_count==f.total-17
		and restored.rise==f.rise,title+" restored ID spans and heights without launch switch")
	return volume

func _run() -> void:
	var previous := 0.0
	for stage in ORDER:
		var volume := _room(stage)
		if stage != 8:
			t.check(volume>previous,"volume increases at contract "+str(stage+1))
			previous = volume
	var old := Field.new()
	old.setup(100000000,5675,{},true)
	var restored := Field.new()
	t.check(restored.setup(old.total,old.seed_value,old.snapshot(),true,true) and not restored.towers
		and old.first==restored.first and old.rise==restored.rise,"unplayed legacy room ignores the new preference")
	var bad := old.snapshot()
	bad.relief = 999
	t.check(not Field.new().setup(old.total,old.seed_value,bad,true,true),"unknown elevation recipe fails closed")
	t.finish(self)
