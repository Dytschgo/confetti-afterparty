extends "res://verify/focused/arena_show.gd"
const View = preload("res://game/scale/view.gd")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("vortex-aim")
	_probe.call_deferred()

func _aim_case(path: String, low: bool) -> int:
	var tour := Tour.new()
	tour.stage = 3
	tour.rank = 3
	tour.medals = 7
	tour.skills = [2,1,0]
	tour.root = path
	tour.upgrades.shock = 3
	t.check(tour.save({}),"fresh Arena save")
	var g := _game(path,low)
	g.set_physics_process(false)
	g.eye.rotation.x = -0.62
	var hit := g.field.aim(g.eye.position,-g.eye.basis.z,g.tour.reach())
	var near := g.field.nearest(g.eye.position)
	t.check(hit.is_finite() and hit.distance_to(near)>1.6,"clearly separate reticle from nearest paper")
	var amount := g._sweep(true)
	t.check(amount>0 and g.field.last_hit.is_equal_approx(hit),"prefer sightline over paper underfoot")
	var mouth := g.flight_target()
	var size := g.view.flying
	var valid := size>10 and size<=View.CAP
	var ids := {}
	var max_spread := 0.0
	var paths := []
	for item in g.view._flights:
		valid = valid and item.size()==View.VORTEX_FIELDS and not ids.has(item[0])
		ids[item[0]]=true
		var end := mouth+Vector3(0.20,0.05,0)
		valid = valid and View.flight_position(item,mouth,0.0).is_equal_approx(item[1])
		valid = valid and View.flight_position(item,end,1.0).is_equal_approx(end)
		var at := View.flight_position(item,mouth,0.46)
		var plain: Array = item.slice(0,13)
		max_spread = maxf(max_spread,at.distance_to(View.flight_position(plain,mouth,0.46)))
		paths.append(at)
	t.check(valid and max_spread>0.12,"unique scraps spiral from source to moving socket")
	g._sweep(false)
	var stable := g.view.flying>size
	for i in size:
		stable = stable and View.flight_position(g.view._flights[i],mouth,0.46)==paths[i]
	t.check(stable,"button switch preserves the launched vortex")
	g.view.animate(0.40,mouth)
	t.check(g.view.flying==0,"release drains the shared pool")
	g.eye.rotation.x = 1.3
	t.check(g._sweep(false)==0,"ordinary suction misses sky")
	t.check(g._sweep(true)>0,"Vortex still finds nearby scraps on a miss")
	t.check(g.field.live_count+g.tour.bin==30000000,"all removals conserved")
	g.eye.rotation.x = -0.62
	var low_hit := g.eye.global_position - g.eye.global_basis.z * ((g.eye.global_position.y - 0.02)/g.eye.global_basis.z.y)
	g.arena_show._strike(low_hit)
	var pose := g.arena_show.local_wave.global_transform
	t.check(pose.origin.y-absf(pose.basis.y.y)>=0.034 and pose.basis.z.normalized().dot(g.eye.global_basis.z)>0.5
		and is_equal_approx(pose.basis.x.length(),pose.basis.y.length()),"shallow Vortex pickup keeps the entire disc above the tiles")
	var total := g.tour.bin
	g.free()
	return total

func _probe() -> void:
	var folder := Fixture.arg("save-dir")
	var base := folder.path_join("vortex-aim")
	if folder.is_empty() or DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(base)!=OK:
		quit(2)
		return
	var normal := _aim_case(base.path_join("normal"),false)
	await process_frame
	t.check(_aim_case(base.path_join("low"),true)==normal,"preset-independent collection")
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
