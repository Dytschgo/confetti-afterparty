extends "res://verify/focused/first_routes.gd"
## A fresh Foundry contract with staged equipment. Only movement input moves
## the player. Ticks count simulated play at 60 Hz, excluding setup and reload.
const Forge = preload("res://game/scale/forge.gd")
const Show = preload("res://game/scale/forge_show.gd")
var rings := 0

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("forge-walk")
	_prove.call_deferred()

func _cue(id: StringName) -> void:
	if id==&"forge":
		rings += 1

func _open_game(path: String, low: bool) -> Game:
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0,"sensitivity":1.0})
	var g := Game.new()
	g.origin_path = path
	g.automated = true
	g.sound.cue_dispatched.connect(_cue)
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	return g

func _plate(g: Game, site_id: int) -> bool:
	var site := Forge.SITES[site_id]
	var before := g.tour.removed
	var initial := ticks
	var previous := rings
	var position_before := _position(g)
	_tap(KEY_G)
	var heading := Vector2(-g.eye.basis.z.x,-g.eye.basis.z.z).normalized()
	if not t.check(_position(g)==position_before and heading.dot(position_before.direction_to(site))>0.999,"G points to unlit seal %d"%site_id):
		return false
	_key(KEY_W,true)
	for frame in 360:
		if not g.playing or _position(g).distance_to(site)<0.65:
			break
		_step(g)
	_key(KEY_W,false)
	if not t.check(g.playing and _position(g).distance_to(site)<0.65,"walk to seal %d"%site_id):
		return false
	var arrival := ticks
	var retargets := 0
	_primary(true)
	for frame in 300:
		if not g.playing or g.forge.mask & (1<<site_id):
			break
		if g.cooldown<=DT+0.000001:
			_tap(KEY_G)
			var pin := g.forge_show._markers[site_id] as MeshInstance3D
			var anchor := Vector2(pin.position.x,pin.position.z)
			var live := g.field.height(anchor)
			var direct := -g.eye.basis.z.dot(g.eye.position.direction_to(pin.position))
			t.check(pin.visible and live>0 and anchor.distance_to(site)<=Forge.RADIUS
				and is_equal_approx(live,pin.position.y),"pin tracks a surviving column in this disc")
			t.check(direct>0.999,"G aims at the visible pin")
			if g.field.height(site)==0:
				retargets += 1
		_step(g)
	_primary(false)
	print("FORGE_WALK ",JSON.stringify({"low":g.low,"site":site_id,"start_tick":initial,"arrival_tick":arrival,
		"retargets":retargets,"lit_tick":ticks,"mask":g.forge.mask,"taken":g.tour.removed-before,"walk_m":walked_m}))
	return t.check(g.playing and rings==previous+1 and g.forge.mask & (1<<site_id) and g.tour.removed>before,"held suction lit seal %d once"%site_id)

func _trial(path: String, low: bool) -> Array:
	ticks = 0
	walked_m = 0.0
	rings = 0
	var tour := Tour.new()
	tour.root = path
	tour.stage = 6
	tour.rank = 5
	tour.skills = [2,2,1]
	tour.medals = 63
	tour.motor = 4
	tour.upgrades.shock = 4
	if not t.check(tour.save({}),"prepare fresh shift"):
		return []
	var g := _open_game(path,low)
	if not t.check(g.low==low and g.playing and _position(g)==START and g.forge!=null and g.forge.mask==0 and g.charge==0,"start at spawn with no charge"):
		g.free()
		return []
	var original_min := g.field.open_min_z
	for shutter in [0.0,-4.0,original_min]:
		g.field.open_min_z = shutter
		g.forge_show.step(0.0,g.eye.position)
		for i in 3:
			var site := Forge.SITES[i]
			var pin := g.forge_show._markers[i] as MeshInstance3D
			t.check(pin.visible==(site.y>=shutter),"only reachable bays advertise their seal")
			if pin.visible:
				var paint := pin.material_override as ShaderMaterial
				t.check(pin.mesh is QuadMesh and paint.get_shader_parameter("plate_index")==i,"numbered seal pin")
				t.check(pin.position.is_equal_approx(Vector3(site.x,g.field.height(site),site.y)),"guide targets surface under pin")
	var initial := g._shock_radius()
	var result := []
	for site in [0,2,1]:
		if not _plate(g,site):
			g.free()
			return []
		result.append(ticks)
		t.check(not g.forge_show._markers[site].visible,"seal hands off pin to engraving")
		var echo := g.forge_show._echoes[site] as MeshInstance3D
		t.check(echo.visible and echo.position.y > g.field.height(Forge.SITES[site]),"confirmation appears above remaining paper")
		g.forge_show.step(0.42)
		g.forge_show.reveal(g.forge.mask)
		g.forge_show.step(1.2)
		t.check(not echo.visible and g.forge_show._plates[site].visible,"duplicate mask does not restart the fading confirmation")
	_tap(KEY_G)
	t.check(g.forge_show._key.visible and -g.eye.basis.z.dot(g.eye.position.direction_to(Show.KEY_AT))>0.999,"G reveals the completed Night Key")
	t.check(is_equal_approx(g._shock_radius(),initial+1.0) and rings==3,"three rings and one metre earned")
	_primary(true)
	for frame in 300:
		if not g.playing or g.charge>=g._charge_cost():
			break
		if g.cooldown<=DT+0.000001:
			_tap(KEY_F)
		_step(g)
	_primary(false)
	_tap(KEY_F)
	var before := g.tour.removed
	_tap(KEY_Q)
	t.check(g.playing and g.tour.removed>before and g.charge==0 and is_equal_approx(g.pull_radius,initial+1.0),"earned Q consumes charge with expanded radius")
	var removed := g.tour.removed
	result.append(removed)
	t.check(g._checkpoint() and g.tour.bin==removed and g.field.live_count+removed==tour.total(),"save matching field and bag")
	g.free()
	g = _open_game(path,low)
	t.check(g.forge.mask==7 and g.forge_show._key.visible and rings==3 and is_equal_approx(g._shock_radius(),initial+1.0)
		and g.tour.bin==removed and g.tour.removed==removed,"restore key, reach and bag without replay")
	for pin in g.forge_show._markers:
		t.check(not pin.visible,"restored seal stays unmarked")
	for echo in g.forge_show._echoes:
		t.check(not echo.visible,"restored discoveries stay settled")
	g.free()
	return result

func _hollow(path: String, low: bool) -> void:
	# Wide late-game pulls can light a seal before its centre empties.
	# Guarantee a hollow centre independently with an isolated partial save.
	var tour := Tour.new()
	tour.root = path
	tour.stage = 6
	tour.medals = 63
	var field := Field.new()
	if not t.check(field.setup(tour.total(),tour.seed_value(),{},true,true),"stage hollow centre"):
		return
	var plates := Forge.new()
	plates.setup(field)
	var site := Forge.SITES[0]
	for attempt in 2:
		var point := plates.target(field,0)
		var count := field.pull(point+Vector3.UP,Vector3.DOWN,tour.capacity()-tour.bin,0.22)
		t.check(tour.collect(count) and not plates.refresh(field),"partial sweep leaves more than 20 percent")
		var next := plates.target(field,0)
		t.check(next!=point and field.height(site)==0 and next.y>0
			and Vector2(next.x,next.z).distance_to(site)<=Forge.RADIUS,"spent pin moves to surviving in-disc paper")
	if not t.check(tour.save(field.snapshot()),"save hollow centre"):
		return
	var g := _open_game(path,low)
	var pin := g.forge_show._markers[0] as MeshInstance3D
	t.check(g.forge.mask==0 and pin.visible and pin.position.is_equal_approx(plates.target(field,0)),
		"reopen with the same live pin away from the empty centre")
	_tap(KEY_G)
	t.check(-g.eye.basis.z.dot(g.eye.position.direction_to(pin.position))>0.999999,
		"G aims at the surviving column on reload")
	_key(KEY_W,true)
	for frame in 240:
		if _position(g).distance_to(site)<1.5:
			break
		_step(g)
	_key(KEY_W,false)
	_tap(KEY_G)
	var before := g.tour.removed
	_primary(true)
	_step(g)
	_primary(false)
	t.check(g.tour.removed>before and Vector2(g.field.last_hit.x,g.field.last_hit.z).distance_to(site)<=Forge.RADIUS,
		"walk up and use G to sweep paper inside the hollow seal")
	g.free()

func _prove() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("forge-walk")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	_hollow(path.path_join("hollow-normal"),false)
	await process_frame
	_hollow(path.path_join("hollow-low"),true)
	await process_frame
	var normal := _trial(path.path_join("normal"),false)
	await process_frame
	var low := _trial(path.path_join("low"),true)
	t.check(normal.size()==4 and normal==low,"matched seal ticks and pickups across presets")
	await create_timer(0.45).timeout
	t.finish(self)
