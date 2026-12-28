extends "res://verify/focused/arena_route.gd"
## Continue the earned route through Neon Arena. Funding uses primary
## suction alone. No staged wallets, field changes or camera teleports.
const FOURTH := 24000
var show_tick := -1
var earned_tick := -1
var deposited := 0
var trips := 0

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("vortex-route")
	_vortex_route.call_deferred()

func _stash(g: Game, label: String) -> bool:
	var path := g.origin_path.get_base_dir().path_join(label)
	if not g._checkpoint() or not _fork(g.origin_path,path):
		return false
	var d := Tour.new()
	var ok := (d.restore(path) and d.generation==g.tour.generation and d.stage==g.tour.stage and d.rank==g.tour.rank
		and d.bin==g.tour.bin and d.cash==g.tour.cash and d.removed==g.tour.removed and d.upgrades==g.tour.upgrades
		and d.skills==g.tour.skills and d.medals==g.tour.medals and d.tip_tenths==g.tour.tip_tenths)
	if g.tour.removed>0:
		ok = ok and d.saved_field.get("arena_show",false) and d.saved_field.columns==g.field.snapshot().columns
	else:
		ok = ok and d.saved_field.is_empty()
	print("VORTEX_SAVE ",label," ",[ticks,d.generation,d.removed,d.cash,d.bin])
	return t.check(ok,"retained exact earned "+label)

func _arena_bag(g: Game) -> bool:
	var last := ticks
	_primary(true)
	while g.playing and g.tour.bin<g.tour.capacity() and g.field.live_count and ticks<LIMIT and ticks-last<480:
		var before := g.tour.removed
		if moving or g.cooldown<=DT+0.000001:
			var p := g.field.nearest(g.eye.position)
			var aisle := Vector3(clampf(p.x,-9.4,9.4),p.y,clampf(p.z,-9.1,9.1))
			var walk := p.distance_to(g.eye.position)>3.0 and _position(g).distance_to(Vector2(aisle.x,aisle.z))>0.1
			_look_at(g,aisle if walk else p)
			_forward(walk)
		_advance_tick(g)
		if g.tour.removed>before:
			last = ticks
		if show_tick<0 and g.arena_show.discovered:
			show_tick = ticks
			var disk := Tour.new()
			t.check(g.arena_show.hits==24 and disk.restore(g.origin_path) and disk.saved_field.get("arena_show",false)
				and disk.removed==g.tour.removed,"streak saved on the 24th successful pull")
		if g.tour.cash+g.tour.pending_cash()>=FOURTH:
			earned_tick = ticks
			break
	_primary(false)
	_forward(false)
	if g.tour.bin<g.tour.capacity() and earned_tick<0:
		print("VORTEX_STALL ",[ticks,g.tour.removed,g.eye.position,g.field.nearest(g.eye.position)])
	return t.check(g.playing and (g.tour.bin==g.tour.capacity() or earned_tick>=0),"fill bag or fund final tier")

func _deposit(g: Game, buying: bool) -> bool:
	if not _travel(g,START) or not g._near_station():
		return false
	var before := g.tour.cash
	var due := g.tour.pending_cash()
	if buying and not _stash(g,"arena-before-sale"):
		return false
	_tap(KEY_E)
	_advance_tick(g)
	_tap(KEY_E)
	deposited += due
	trips += 1
	return t.check(due>0 and g.tour.cash==before+due and g.tour.bin==0 and deposited*10+g.tour.tip_tenths==(g.tour.removed/1000)*12,
		"Tip Jar II settlement %d paid once"%trips)

func _fund(g: Game) -> bool:
	_reset_trace()
	if not t.check(g.tour.cash==0 and g.tour.upgrade_cost("shock")==FOURTH and not g.arena_show.discovered,"fresh Arena, Shockwave III"):
		return false
	for i in 14:
		if not _arena_bag(g) or not _deposit(g,earned_tick>=0):
			return false
		if i==0 and not _stash(g,"arena-encore"):
			return false
		if earned_tick>=0:
			break
	if not t.check(show_tick>0 and earned_tick>0 and quota_tick<0 and g.tour.removed<g.tour.quota() and g.tour.cash>=FOURTH and bursts==0
		and g.tour.cash==deposited+(g.lost_key.value if g.field.lost_key else 0),"primary-only sales fund IV before the gate opens"):
		return false
	print("VORTEX_FUND ",JSON.stringify({"show":show_tick,"quota":quota_tick,"pending":earned_tick,"buy":ticks,"sim_s":ticks*DT,
		"taken":g.tour.removed,"paid":deposited,"wallet":g.tour.cash,"sales":trips,"attempts":pulls,"misses":empty,"walk_m":walked_m}))
	return _stash(g,"arena-shock-iv-ready") and _shop_row(g,"shock") and _stash(g,"arena-shock-iv")

func _finish_arena(g: Game) -> bool:
	t.check(not g.low and g.encore.spots.size()==2 and g.encore.shafts.size()==2,
		"reload finishes hall setup with both Arena spotlights and beams")
	if not t.check(g.arena_show.discovered and g.arena_show.wave==1.0 and g.tour.shock_multiplier()==24
		and g._charge_cost()==24 and g.tour.cash==deposited-FOURTH+(g.lost_key.value if g.field.lost_key else 0)
		and g.charge==0 and g.tour.upgrades.values().min()==2,"reload settled encore and purchased tier without free charge"):
		return false
	for i in 6:
		if not g.field.live_count:
			break
		if not _sweep_bag(g) or not _deposit(g,false):
			return false
	if not t.check(g.tour.medals==15 and g.tour.can_prestige() and quota_tick>earned_tick and bursts>=3 and g.iris.mat.get_shader_parameter("tier")==4
		and g.tour.removed==30000000 and deposited==36000,"live IV cast and complete Arena payout"):
		return false
	if not _stash(g,"arena-perfect") or not _travel(g,Vector2(0,-8.5)) or not g._at_gate():
		return false
	var gear := g.tour.upgrades.duplicate()
	var cash := g.tour.cash
	_tap(KEY_E)
	if not _intake(g,&"_confirm") or not _intake(g,&"_advance"):
		return false
	print("VORTEX_CLEAR ",JSON.stringify({"clear_tick":clear_tick,"exit_tick":ticks,"q":bursts,"sales":trips,
		"wallet_reset":cash,"attempts":pulls,"misses":empty,"walk_m":walked_m}))
	return t.check(g.tour.stage==4 and g.tour.rank==4 and g.tour.skills==[2,2,0] and g.tour.upgrades==gear and g.tour.cash==0,
		"fourth prestige carries fittings to Orbital") and _stash(g,"orbital-start")

func _vortex_route() -> void:
	var folder := Fixture.arg("save-dir")
	var base := folder.path_join("vortex-route")
	if folder.is_empty() or DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(base)!=OK:
		quit(2)
		return
	var path := base.path_join("earned")
	if _earn(path):
		await process_frame
		var g := _open_gallery(path)
		var ok := _winter_clear(g) and _mail(g) and _retain(g,"ocean-540")
		g.free()
		if t.check(ok,"earn Ocean and first mail payout"):
			await process_frame
			g = _open_gallery(path)
			ok = _to_arena(g) and _stash(g,"arena-start") and _fund(g)
			g.free()
			if t.check(ok,"earn and save Shockwave IV"):
				await process_frame
				g = _open_gallery(path)
				ok = _finish_arena(g)
				g.free()
				if t.check(ok,"earn Orbital Pavilion"):
					await process_frame
					g = _open_gallery(path)
					t.check(g.playing and g.tour.stage==4 and g.tour.rank==4 and g.tour.medals==15 and g.tour.skills==[2,2,0]
						and g.tour.shock_multiplier()==24 and g.tour.upgrades.values().min()==2 and g.tour.cash==0
						and g.field.live_count==60000000 and g.arena_show==null,"reload fresh Orbital with fourth tier and no Arena show")
					g.free()
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
