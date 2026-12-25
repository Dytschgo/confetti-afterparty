extends SceneTree
## Geometry, orbit and call scheduling. Dummy cannot draw or read instance data.
const Fixture = preload("res://verify/focused/fixture.gd")
const Marine = preload("res://game/scale/marine_life.gd")
const ORBIT := TAU / 0.089
const STEPS := 720
var t := Fixture.new("reef-checks")
var playbacks: Array[WeakRef] = []

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	for passage in [false,true]:
		for low in [false,true]:
			var life := Marine.new()
			root.add_child(life)
			life.setup(low,passage)
			_check_room(life,passage,low)
			life.free()
	for low in [false,true]:
		await _check_song(low)
	# Dummy retires stopped streams on its mixer thread, after the final physics tick.
	# Let all four playbacks drain before SceneTree.quit tears down the audio server.
	var deadline := Time.get_ticks_msec() + 1500
	while playbacks.any(_still_mixing) and Time.get_ticks_msec() < deadline:
		await process_frame
	t.check(not playbacks.any(_still_mixing),"all stopped whale calls retired before shutdown")
	t.finish(self)

func _still_mixing(playback: WeakRef) -> bool:
	return playback.get_ref() != null

func _check_song(low: bool) -> void:
	var hall := Marine.new()
	var tunnel := Marine.new()
	root.add_child(hall)
	root.add_child(tunnel)
	tunnel.position.x = 112.0
	hall.setup(low,false)
	tunnel.setup(low,true)
	var voice := hall.voice
	var sample := voice.stream as AudioStreamWAV
	t.check(tunnel.voice == null and voice.bus == &"Ambience","single environmental voice")
	t.check(not sample.stereo and sample.mix_rate == 32000 and sample.loop_mode == AudioStreamWAV.LOOP_DISABLED
		and absf(sample.get_length()-7.6)<0.01,"spatial mono, no loop")
	t.check(not hall.take_pass(),"no sound at load")
	hall.advance(0.6)
	hall.mix_call(0.016,hall.whales,Vector3.ZERO,hall.take_pass(),true,1.0,false)
	# Spatial players commit pending playback on their physics update.
	await physics_frame
	await physics_frame
	t.check(voice.playing and not hall.take_pass() and voice.global_position.is_equal_approx(hall.whales[0].global_position),"one call at adult crossing")
	if voice.playing:
		playbacks.append(weakref(voice.get_stream_playback()))
	var db := voice.volume_db
	hall.mix_call(2.0,hall.whales,Vector3.ZERO,false,false,1.0,false)
	t.check(voice.stream_paused and hall.call_age == 0.0,"menu freezes phrase")
	hall.mix_call(0.2,hall.whales,Vector3.ZERO,false,true,1.0,true)
	t.check(not voice.stream_paused and voice.volume_db < db - 8.0,"resume under dialogue")
	tunnel.advance(0.6)
	hall.mix_call(3.7,tunnel.whales,tunnel.global_position,tunnel.take_pass(),true,1.0,false)
	t.check(hall.call_age > 3.8 and voice.global_position.is_equal_approx(tunnel.whales[1].global_position),"area change keeps phrase and calf follows local orbit")
	hall.mix_call(0.1,tunnel.whales,tunnel.global_position,false,true,0.0,false)
	t.check(not voice.playing,"mute stops phrase")
	tunnel.advance(0.6 + Marine.PASS_PERIOD)
	hall.mix_call(Marine.PASS_PERIOD,tunnel.whales,tunnel.global_position,tunnel.take_pass(),true,0.0,false)
	hall.mix_call(0.016,tunnel.whales,tunnel.global_position,tunnel.take_pass(),true,1.0,false)
	t.check(not voice.playing,"muted pass cannot restart on unmute")
	tunnel.advance(0.6 + 2.0*Marine.PASS_PERIOD)
	hall.mix_call(Marine.PASS_PERIOD,tunnel.whales,tunnel.global_position,tunnel.take_pass(),true,1.0,false)
	await physics_frame
	await physics_frame
	t.check(voice.playing and voice.global_position.is_equal_approx(tunnel.whales[0].global_position),"new passage call follows adult")
	if voice.playing:
		playbacks.append(weakref(voice.get_stream_playback()))
	voice.stop()
	hall.free()
	tunnel.free()

# The hall occupies [-13,13] x [-11,11]. The smaller scene has two dry
# cross galleries plus three connecting corridors. Test its flooded wells
# against all four sides so a fish cannot swim through an internal gallery.
func _gap(b: AABB, passage: bool) -> float:
	var x := maxf(b.position.x,-b.end.x)
	if not passage:
		return maxf(x-13.0,maxf(b.position.z,-b.end.z)-11.0)
	var outside := maxf(x-9.2,maxf(b.position.z-2.2,-15.2-b.end.z))
	var width := minf(x-2.2,4.8-maxf(absf(b.position.x),absf(b.end.x)))
	return maxf(outside,minf(width,minf(b.position.z+10.8,-6.2-b.end.z)))

# In whale_skin.gdshader the flippers rise independently of the flukes.
# Bound every vertex over *all* stroke phases. A radial support plane is
# sufficient for every triangle, including the membrane between fin tips.
func _envelope(whale: Node3D) -> Vector2:
	var span := Vector2.ZERO
	for child in whale.find_children("*","MeshInstance3D",true,false):
		var part := child as MeshInstance3D
		var local_pose := whale.global_transform.affine_inverse()*part.global_transform
		for i in part.mesh.get_surface_count():
			var vertices: PackedVector3Array = part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			for p: Vector3 in vertices:
				var u := clampf((-p.x+0.65)/5.7,0,1)
				var reach := smoothstep(0.85,2.85,absf(p.z))*smoothstep(-1.8,0.75,p.x)
				var rise := 1.14*u*u+0.48*reach
				var q := (local_pose*p).abs()+local_pose.basis.y.abs()*rise+local_pose.basis.z.abs()*(0.13*u)
				span.x = maxf(span.x,q.x)
				span.y = maxf(span.y,Vector2(q.y,q.z).length())
	return span

# Project through an actual window from a level 1.64 m stance. Hall side
# panes are 22/6 m apart with a 1.47 m inner rim at y=2.94. Stay 12 cm
# inside that rim. Passage looks through the north-end braces at ±1.65 m.
func _window(p: Vector3, passage: bool) -> int:
	if passage:
		if p.z >= -15.2:
			return 0
		var slice := Vector3(0,1.64,-13).lerp(p,2.2/(-13.0-p.z))
		return 1 if absf(slice.x)<1.50 and slice.y>1.0 and slice.y<3.25 else 0
	if absf(p.x) <= 13.0:
		return 0
	var cut := Vector3(9.4*signf(p.x),1.64,0).lerp(p,3.6/(absf(p.x)-9.4))
	if Vector2(absf(cut.z)-11.0/6.0,cut.y-2.94).length()>1.35:
		return 0
	var mask := 1 if cut.z<0 else 2
	return mask if p.x<0 else mask<<2

func _check_room(life: Marine, passage: bool, low: bool) -> void:
	var note := "%s %s" % ["passage" if passage else "hall","Low" if low else "Normal"]
	var school := life.school
	var fish := school.get_node_or_null("GlassReefFish") as MultiMeshInstance3D
	var count := (5 if passage else 7)*(3 if low else 5)
	if not t.check(fish!=null and fish.multimesh!=null and fish.multimesh.mesh!=null and
			fish.multimesh.instance_count==count and fish.multimesh.use_custom_data and
			school.poses.size()==count and fish.material_override is ShaderMaterial,note+" populated fish batch"):
		return
	if not t.check(life.whales.size()==2 and life.skins.size()==2,note+" whale pair"):
		return
	var envelope := [_envelope(life.whales[0]),_envelope(life.whales[1])]
	var center := Vector3(0,0,-6.4 if passage else 0.0)
	var radius := Vector2(9.2,8.8).length() if passage else Vector2(13,11).length()
	var first := school.poses.duplicate()
	var start := [life.whales[0].transform,life.whales[1].transform]
	var travel := PackedFloat32Array()
	travel.resize(count)
	var valid := true
	var clocks := true
	var steps_ok := true
	var fish_gap := INF
	var both := 0
	var crossings := [0,0]
	var paired := 0
	var widest := 0.0
	var ledge := school.get_node("GlassCoral") as MeshInstance3D
	var shelf := ledge.get_aabb()
	var shelf_gap := INF
	var low_fish := INF
	var side_fish := 0.0
	var clearances := PackedFloat32Array([INF,INF])
	var previous := first.duplicate()
	var last := start.duplicate()
	# Includes the bent tail (0.24 * 0.87² lateral sweep) and the
	# spread pectorals. Their tips fold inward on the recovery stroke.
	var swept := AABB(Vector3(-0.581,-0.247,-0.24),Vector3(1.005,0.494,0.48))
	for sample in STEPS+1:
		var seconds := ORBIT*sample/STEPS
		life.advance(seconds)
		clocks = clocks and is_equal_approx(float(school._skin.get_shader_parameter("seconds")),seconds)
		var panes := 0
		for i in count:
			var pose := school.poses[i]
			valid = valid and pose.is_finite() and pose.basis.determinant()>0.08
			var fish_box := pose*swept
			panes |= _window(pose.origin,passage)
			fish_gap = minf(fish_gap,_gap(fish_box,passage))
			if passage:
				low_fish = minf(low_fish,fish_box.position.y)
			else:
				side_fish = maxf(side_fish,maxf(absf(fish_box.position.x),absf(fish_box.end.x)))
			var prior: Transform3D = previous[i]
			var step_size := prior.origin.distance_to(pose.origin)
			if sample>0:
				steps_ok = steps_ok and step_size>0.025 and step_size<0.18
			travel[i] += step_size
			previous[i] = pose
		if panes==(1 if passage else 15):
			both += 1
		var pair := 0
		for i in 2:
			var tr := life.whales[i].transform
			var windows := _window(tr.origin,passage)
			crossings[i] |= windows
			if windows:
				pair += 1
			var prior: Transform3D = last[i]
			var step_size := tr.origin.distance_to(prior.origin)
			if sample>0:
				steps_ok = steps_ok and step_size>0.11 and step_size<0.25
			last[i] = tr
			var cycle := seconds*(1.68 if i==0 else 2.15)+i*2.2
			clocks = clocks and is_equal_approx(float(life.skins[i].get_shader_parameter("cycle")),cycle)
			var scale := 0.59 if i else 1.0
			valid = valid and tr.is_finite() and tr.basis.get_scale().is_equal_approx(Vector3.ONE*scale)
			var radial := (tr.origin-center)*Vector3(1,0,1)
			var axis := tr.basis.transposed()*radial.normalized()
			var span: Vector2 = envelope[i]
			var support := span.x*absf(axis.x)+span.y*Vector2(axis.y,axis.z).length()
			clearances[i] = minf(clearances[i],radial.length()-support-radius)
			var tangent := Vector3(-radial.z,0,radial.x).normalized()
			var side := tr.basis.transposed()*tangent
			var along := span.x*absf(side.x)+span.y*Vector2(side.y,side.z).length()
			widest = maxf(widest,Vector2(radial.length()+support,along).length())
		if pair==2:
			paired += 1
	var mask := 1 if passage else 15
	t.check(crossings[0]==mask and crossings[1]==mask and paired>=16,note+" both whale centres through player-height panes, paired samples %d"%paired)
	t.check(both>=180,note+" simultaneous shoal sightlines through windows %d/%d"%[both,STEPS+1])
	if passage:
		# Farthest possible reach of the animals vs. every branch and its width.
		t.check(widest+0.6 < 26.2-1.44-0.1,note+" full-stroke outer radius %.2f clear of spires"%widest)
		var anchored := 0
		for point: Vector3 in ledge.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if point.y <= -9.0:
				anchored |= 1 << (int(point.x>0)*2+int(point.z > -8.5))
		t.check(anchored == 15,note+" all four reef crags reach the seabed")
		shelf_gap = low_fish-shelf.end.y
	else:
		shelf_gap = 15.94-0.50-side_fish
	t.check(shelf_gap>0.0 and ledge.mesh.get_surface_count()==1,note+" one coral batch clear of swept fins %.3f m"%shelf_gap)
	t.check(valid and clocks,note+" finite transforms and shader clocks")
	for length_swum in travel:
		steps_ok = steps_ok and length_swum>35.0
	t.check(steps_ok,note+" continuous translation at every step")
	t.check(fish_gap>0.15,note+" minimum swept fish clearance %.3f m" % fish_gap)
	for i in 2:
		var span: Vector2 = envelope[i]
		t.check(span.x>5.0 and span.y>2.89 and clearances[i]>0.0,
			note+" whale %d full-stroke radial margin %.3f m" % [i,clearances[i]])
	life.advance(0.0)
	t.check(school.poses==first and life.whales[0].transform==start[0] and life.whales[1].transform==start[1],
		note+" seeking to the original time restores every transform")
