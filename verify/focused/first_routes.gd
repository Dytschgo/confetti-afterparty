extends SceneTree
## Headless gameplay routes. Feed Godot's process-local input state, never desktop input.
## A discovery is allowed to interrupt the route. Do not auto-dismiss or claim a key.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
const DT := 1.0/60.0
const START := Vector2(0,8)
const CREST := Vector2(5.95,1.85)
const OUT := 151
const FRAMES := 240
var t := Fixture.new("first-routes")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _primary(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _aim(g: Game, heading: Vector2) -> void:
	# A headless viewport has no mouse area. Deliver the relative motion directly
	# to the same callback used by normal mouse look, without setting the eye pose.
	var event := InputEventMouseMotion.new()
	var yaw := atan2(-heading.x,-heading.y)
	event.relative = Vector2(g.eye.rotation.y-yaw,g.eye.rotation.x+1.12)/(0.0023*g.sensitivity)
	g._input(event)
	t.check(absf(g.eye.rotation.x+1.12)<0.001 and absf(angle_difference(g.eye.rotation.y,yaw))<0.001,"aim along route")

func _stage(path: String, stage: int, legacy: bool) -> bool:
	var tour := Tour.new()
	tour.root = path
	tour.stage = stage
	tour.rank = stage
	tour.skills = [mini(stage,2),maxi(stage-2,0),0]
	tour.medals = (1<<stage)-1
	if not legacy:
		return tour.save({})
	# A real distant pickup makes this a started, furnished version-2 room.
	# Empty contracts opt into the newest relief when they are first opened.
	var old := Field.new()
	if not old.setup(tour.total(),tour.seed_value(),{},true,false):
		return false
	var taken := old.pull(Vector3(-6.5,3.2,-5.5),Vector3.DOWN,1)
	return taken == 1 and tour.collect(taken) and tour.save(old.snapshot())

func _position(g: Game) -> Vector2:
	return Vector2(g.eye.position.x,g.eye.position.z)

func _case(path: String, stage: int, legacy: bool, right: bool) -> Dictionary:
	if not t.check(_stage(path,stage,legacy),"prepare isolated starting shift"):
		return {}
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	if not t.check(g.playing and g.field.furnished and g.field.towers != legacy,"requested layout restored"):
		g.free()
		return {}
	var heading := (CREST-START).normalized() if right else Vector2.UP
	var target := START+heading*START.distance_to(CREST)
	var before := g.field.remaining.duplicate()
	var bag := g.tour.bin
	var live := g.field.live_count
	var initial_height := g.field.height(target)
	var modal_tick := -1
	var attempts := 0
	var misses := 0
	var full_ticks := 0
	var peak_y := g.eye.position.y
	var closest := INF
	var walked := 0.0
	var actual := START
	g.automated = false
	_aim(g,heading)
	_primary(true)
	var code: Key = KEY_W
	_key(code,true)
	t.check(Input.is_physical_key_pressed(code) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),"headless held input")
	for frame in FRAMES:
		if frame in [OUT,OUT+15,OUT+30]:
			_key(code,false)
			code = KEY_D if frame == OUT else (KEY_A if frame == OUT+15 else KEY_S)
			_key(code,true)
		var pulse := g.field.pulse
		var full := g.tour.bin == g.tour.capacity()
		full_ticks += int(full)
		var due := g.playing and not full and g.cooldown-DT <= 0.000001
		g._physics_process(DT)
		if due and g.playing:
			attempts += 1
			misses += int(g.field.pulse == pulse)
		var pos := _position(g)
		closest = minf(closest,pos.distance_to(target))
		walked += pos.distance_to(actual)
		actual = pos
		peak_y = maxf(peak_y,g.eye.position.y)
		if g.finds.current and modal_tick < 0:
			modal_tick = frame
	_key(code,false)
	_primary(false)
	g.automated = true
	t.check(not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_physical_key_pressed(KEY_S),"release input")
	var bare := 0
	var changed := 0
	var loss := 0
	for c in Field.CELLS:
		var delta := before[c]-g.field.remaining[c]
		if delta:
			changed += 1
			loss += delta
			bare += int(g.field.remaining[c]==0)
	var taken := live-g.field.live_count
	var reached := closest < 0.10
	t.check(reached or (modal_tick >= 0 and modal_tick < OUT),"arrived within 10 cm or interrupted by inspection")
	t.check(taken > 0 and loss == taken and taken == g.tour.bin-bag and g.tour.removed == g.tour.bin,"field and inventory agree")
	t.check(attempts == misses+g.field.pulse and (g.playing or modal_tick>=0),"attempts accounted for")
	t.check(g.tour.cash == (g.lost_key.value if g.field.lost_key else 0),"only earned key tips")
	var report := {"stage":stage,"room":Tour.NAMES[stage],"layout":"legacy" if legacy else "fresh",
		"route":"crest" if right else "aisle","sim_s":FRAMES*DT,"walk_m":walked,
		"approach_m":closest,"reached":reached,"peak_eye_m":peak_y,"initial_target_m":initial_height,
		"remaining_target_m":g.field.height(target),"taken":taken,"attempts":attempts,"empty":misses,
		"bag":g.tour.bin,"capacity":g.tour.capacity(),"full_ticks":full_ticks,"cells_changed":changed,
		"newly_bare":bare,"bare_m2":bare*Field.PITCH*Field.PITCH,"key_exposed":g.lost_key.discovered,
		"key_claimed":g.field.lost_key,"inspection_tick":modal_tick,"playing":g.playing,
		"arena_lit":g.arena_show != null and g.arena_show.discovered,
		"clock_awake":g.orbital_clock != null and g.orbital_clock.awake}
	print("FIRST_ROUTE ",JSON.stringify(report))
	var saved := Tour.new()
	t.check(g._checkpoint() and saved.restore(path) and saved.removed == g.tour.removed and saved.bin == g.tour.bin and saved.saved_field.get("columns") == g.field.snapshot().columns and saved.saved_field.has("relief") != legacy,"saved mask and recipe agree")
	g.free()
	return report

## Opt-in --sunrise-purchase starts with a missing save, not a staged Tour.
## The strip is fixed before play. Every one of its 300 cells must go bare.
var strip := PackedInt32Array()
var ticks := 0
var pulls := 0
var empty := 0
var stalled := 0
var walked_m := 0.0
var strip_tick := -1
var funds_tick := -1
var inspection := -1

func _left(g: Game) -> int:
	for c in strip:
		if g.field.remaining[c]:
			return c
	return -1

func _step(g: Game) -> void:
	var pos := _position(g)
	var pulse := g.field.pulse
	var due := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and g.cooldown <= DT+0.000001 and g.tour.bin < g.tour.capacity()
	g._physics_process(DT)
	ticks += 1
	if due and g.playing:
		pulls += 1
		empty += int(g.field.pulse == pulse)
	var distance := pos.distance_to(_position(g))
	walked_m += distance
	stalled += int(Input.is_physical_key_pressed(KEY_W) and g.playing and distance < 0.001)
	if strip_tick < 0 and _left(g) < 0:
		strip_tick = ticks
	var pending := floori(g.tour.removed/1000.0)-floori((g.tour.removed-g.tour.bin)/1000.0)
	if funds_tick < 0 and g.tour.cash+pending >= g.tour.cost():
		funds_tick = ticks
	if inspection < 0 and g.finds.current:
		inspection = ticks

func _walk(g: Game, target: Vector2, sweeping: bool) -> void:
	var path := target-_position(g)
	_aim(g,path.normalized())
	_primary(sweeping)
	_key(KEY_W,true)
	for frame in roundi(path.length()/(DT*3.4)):
		if not g.playing or (sweeping and funds_tick >= 0):
			break
		_step(g)
	_key(KEY_W,false)
	_primary(false)

func _tap(code: Key) -> void:
	_key(code,true)
	_key(code,false)

func _aim_cell(g: Game, c: int) -> void:
	var point := g.field.centers[c]
	_look_at(g,Vector3(point.x,g.field.height(point),point.y))

func _look_at(g: Game, target: Vector3) -> void:
	var ray := target-g.eye.position
	var motion := InputEventMouseMotion.new()
	var yaw := atan2(-ray.x,-ray.z)
	var pitch := atan2(ray.y,Vector2(ray.x,ray.z).length())
	motion.relative = Vector2(g.eye.rotation.y-yaw,g.eye.rotation.x-pitch)/(0.0023*g.sensitivity)
	g._input(motion)

func _inspect(g: Game) -> void:
	var panel := g.finds.current
	if not t.check(panel != null and panel.opened and not g.playing,"earned 3D inspection"):
		return
	var before := g.tour.removed
	var yaw := panel.yaw
	_tap(KEY_RIGHT)
	t.check(panel.adjusted and panel.yaw != yaw,"turn the key")
	_tap(KEY_ENTER)
	t.check(g.playing and not g.finds.current and g.tour.removed == before,"resume from inspection")

func _dig(g: Game) -> void:
	var start := g.eye.transform
	var n := g.tour.removed
	_tap(KEY_I)
	t.check(g.playing and not g.field.lost_key and g.tour.removed == n and g.tour.cash == 0 and g.eye.transform == start,"hint does not move or award")
	t.check(g.notice.contains("101") and g.lost_key.clue.is_visible_in_tree() and not g.lost_key.model.is_visible_in_tree(),"Room 101 spark is visible over the buried key")
	print("SUNRISE_HINT ",g.notice)
	_walk(g,Vector2(-2.6,4.15),true)
	_primary(true)
	for frame in 120:
		if g.lost_key.discovered or not g.playing:
			break
		if g.cooldown <= DT+0.000001:
			_aim_cell(g,g.lost_key.cell)
		_step(g)
	_primary(false)
	t.check(g.lost_key.discovered and not g.field.lost_key and g.tour.cash == 0 and g.playing,"exposed from a distance without payout")
	t.check(not g.lost_key.clue.visible and g.lost_key.model.is_visible_in_tree() and g.lost_key.hint.is_visible_in_tree(),"uncovering key replaces spark with walk-over prompt")
	_walk(g,g.lost_key.site,false)
	_inspect(g)
	var saved := Tour.new()
	t.check(saved.restore(g.origin_path) and saved.cash == 25 and saved.saved_field.get("lost_key",false) and saved.removed == g.tour.removed,"walk-over saves $25 and the exact pickup count")

func _second(path: String, claim: bool, initial_ticks: int) -> Dictionary:
	ticks = 0
	pulls = 0
	empty = 0
	stalled = 0
	walked_m = 0.0
	funds_tick = -1
	inspection = -1
	var branch := "room-101" if claim else "bypass"
	var copy := path.get_base_dir().path_join(branch)
	if not t.check(DirAccess.make_dir_absolute(copy)==OK,"new isolated branch"):
		return {}
	for i in 2:
		var file := "tour-%d.save" % i
		if not t.check(DirAccess.copy_absolute(path.path_join(file),copy.path_join(file))==OK,"fork exact motor 1 checkpoint"):
			return {}
	var g := Game.new()
	g.automated = true
	g.origin_path = copy
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	var start := g.tour.removed
	t.check(g.playing and g.tour.motor == 1 and g.tour.bin == 0 and not g.field.lost_key,"reopen motor 1 for "+branch)
	if claim:
		_dig(g)
	var tip := 25 if claim else 0
	var price := g.tour.cost()
	# Both branches sweep the same west windrows until the next sale covers motor 2.
	for p in [Vector2(-5.95,4.2),Vector2(-5.95,-5.9),Vector2(-4.4,-5.9),Vector2(-4.4,3.4),Vector2(-7.5,3.4),Vector2(-7.5,-5.9),Vector2(-3.1,-5.9)]:
		if funds_tick >= 0 or not g.playing:
			break
		_walk(g,p,true)
	t.check(funds_tick>=0 and g.tour.cash==tip and g.field.lost_key==claim,"funded without unexpected discoveries")
	_walk(g,Vector2(0,8.5),false)
	t.check(g._near_station() and stalled == 0 and g.playing,"walk back to station")
	var expected := floori(g.tour.removed/1000.0)-floori(start/1000.0)
	var cleared := g.tour.removed
	var columns: String = g.field.snapshot().columns
	_tap(KEY_E)
	_step(g)
	_tap(KEY_E)
	_step(g)
	t.check(g.tour.cash == tip+expected and g.tour.bin == 0,"exact second payout, duplicate ignored")
	_tap(KEY_B)
	await process_frame
	_tap(KEY_ENTER)
	await process_frame
	_step(g)
	t.check(g.tour.motor == 2 and g.tour.cash == tip+expected-price and g.playing,"motor 2 via workshop")
	var report := {"route":branch,"from_motor_1_s":ticks*DT,"total_sim_s":(ticks+initial_ticks)*DT,
		"funded_s":funds_tick*DT,"tip":tip,"taken":cleared-start,"paid":expected,"cost":price,"cash_left":g.tour.cash,
		"base_power":g.tour.power(),"walk_m":walked_m,"attempts":pulls,"empty":empty,"stalled":stalled,
		"inspection_tick":inspection,"menu_and_inspection_delay_s":0}
	print("SUNRISE_SECOND ",JSON.stringify(report))
	g.free()
	var restored := Game.new()
	restored.automated = true
	restored.origin_path = copy
	root.add_child(restored)
	restored.set_physics_process(false)
	restored.automated = false
	t.check(restored.playing and restored.tour.motor == 2 and restored.tour.bin == 0 and restored.tour.removed == cleared and restored.field.snapshot().columns == columns and restored.field.lost_key == claim,"restore second motor and exact cleared field")
	if claim:
		_tap(KEY_I)
		_inspect(restored)
		_step(restored)
	t.check(restored.tour.cash == tip+expected-price and restored.tour.bin == 0,"no second tip on reopen or replay")
	restored.free()
	return report

func _fork(from: String, to: String) -> bool:
	if not t.check(DirAccess.make_dir_absolute(to)==OK,"new gallery checkpoint directory"):
		return false
	for i in 2:
		var file := "tour-%d.save" % i
		if not t.check(DirAccess.copy_absolute(from.path_join(file),to.path_join(file))==OK,"copy both checkpoint generations"):
			return false
	return true

func _open_gallery(path: String) -> Game:
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	return g

func _portrait(g: Game, i: int) -> void:
	_walk(g,Vector2(16.25,g.gallery.panels[i].position.z),false)
	_tap(KEY_G)
	t.check(g._in_gallery() and g.gallery.facing(g.eye)==i,"G faces the next unread exhibit %d" % i)
	var mask := g.gallery.inspected | (1<<i)
	_tap(KEY_E)
	_step(g)
	t.check(g.gallery.inspected==mask and g.gallery.markers[i].get_node("Checked").visible,"E checks off painting %d" % i)
	var generation := g.tour.generation
	var charge := g.charge
	_tap(KEY_E)
	_step(g)
	t.check(g.gallery.inspected==mask and g.charge==charge and g.tour.generation==generation,"caption replay never re-awards")

func _gallery_route(path: String, first_ticks: int) -> void:
	var copy := path.get_base_dir().path_join("gallery")
	var preview := path.get_base_dir().path_join("key-preview")
	if not _fork(path,copy):
		return
	ticks = 0
	stalled = 0
	walked_m = 0.0
	funds_tick = -1
	inspection = -1
	var g := _open_gallery(copy)
	_dig(g)
	var key_tick := ticks
	var start := g.tour.removed
	var bin := g.tour.bin
	var columns: String = g.field.snapshot().columns
	if not _fork(copy,preview):
		g.free()
		return
	_walk(g,Vector2(8,8.85),false)
	_walk(g,Vector2(16.25,8.85),false)
	_portrait(g,2)
	var reload_tick := ticks
	g.free()
	g = _open_gallery(copy)
	t.check(g.playing and g.gallery.inspected==4 and not g.gallery_bonus and g.gallery.markers[2].get_node("Checked").visible and g.field.lost_key and g.tour.cash==25 and g.tour.bin==bin and g.field.snapshot().columns==columns,"reopen after C with exact inventory and key")
	_tap(KEY_G)
	t.check(g.notice.contains("gallery"),"G directs player to gallery after reopen")
	_walk(g,Vector2(8,8.85),false)
	_walk(g,Vector2(16.25,8.85),false)
	_portrait(g,1)
	_portrait(g,0)
	var bonus_tick := ticks
	var complete := Tour.new()
	t.check(complete.restore(copy) and complete.saved_field.get("gallery_mask")==7 and complete.saved_field.get("gallery_bonus",false) and g.gallery_bonus and g.charge==g._charge_cost(),"all three portraits bank one Q")
	_tap(KEY_R)
	_walk(g,Vector2(16.25,-8.85),false)
	_tap(KEY_R)
	_walk(g,Vector2(8,-8.85),false)
	_walk(g,Vector2(6,-5.0),false)
	t.check(not g._in_gallery() and g.playing and not stalled and g.tour.removed==start and g.tour.cash==25 and g.tour.bin==bin,"opposite arch is passable without changing economics")
	_aim(g,Vector2.DOWN)
	_tap(KEY_Q)
	_step(g)
	var taken := g.tour.removed-start
	t.check(taken>0 and g.tour.bin==bin+taken and g.charge==0 and not g.gallery_bonus,"productive Q consumes reward")
	columns = g.field.snapshot().columns
	g.free()
	g = _open_gallery(copy)
	t.check(g.gallery.inspected==7 and not g.gallery_bonus and g.charge==0 and g.tour.removed==start+taken and g.tour.cash==25 and g.tour.bin==bin+taken and g.field.snapshot().columns==columns,"spent Q and changed pile saved together")
	var burst_tick := ticks
	var distance := walked_m
	_walk(g,Vector2(8,8.85),false)
	_walk(g,Vector2(16.25,8.85),false)
	_walk(g,Vector2(16.25,6.55),false)
	_look_at(g,g.gallery.panels[2].global_position)
	t.check(g.gallery.facing(g.eye)==2,"look back at C")
	_tap(KEY_E)
	_step(g)
	t.check(g.notice.contains("101") and not g.gallery_bonus and g.charge==0 and g.tour.cash==25 and g.tour.bin==bin+taken and g.tour.removed==start+taken,"revisit after spending gives no new charge or money")
	g.free()
	var pristine := Tour.new()
	t.check(pristine.restore(preview) and pristine.saved_field.lost_key and pristine.cash==25 and pristine.removed==start and not pristine.saved_field.get("gallery_mask",0),"unchanged pre-gallery key checkpoint")
	print("SUNRISE_GALLERY ",JSON.stringify({"sim_hz":60,"motor_to_key_s":key_tick*DT,"key_to_C_s":(reload_tick-key_tick)*DT,"reload_to_bonus_s":(bonus_tick-reload_tick)*DT,"bonus_to_Q_s":(burst_tick-bonus_tick)*DT,"motor_to_Q_s":burst_tick*DT,"spawn_to_Q_s":(first_ticks+burst_tick)*DT,"walk_m":distance,"stalls":stalled,"Q_taken":taken,"cash":pristine.cash,"menu_or_loading_s":0}))

func _purchase(path: String) -> void:
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	if not t.check(g.playing and g.tour.stage == 0 and g.tour.removed == 0 and g.tour.cash == 0 and g.tour.motor == 0 and g.field.towers,"fresh Sunrise shift"):
		g.free()
		return
	g.automated = false
	var starting_paper := 0
	for row in 30:
		for col in 10:
			var c := Field.cell_at(-0.45+col*0.1,6.95-row*0.1)
			strip.append(c)
			starting_paper += int(g.field.remaining[c] > 0)
	t.check(starting_paper == 300,"fixed 1 x 3 metre centre strip initially occupied")
	var price := g.tour.cost()
	var base := g.tour.power()
	_walk(g,Vector2(0,4.2),true)
	# Trim the last visible edges from this stance using the normal mouse callback.
	var trim := 0
	if _left(g)>=0:
		_primary(true)
		for frame in 180:
			var c := _left(g)
			if c < 0 or not g.playing:
				break
			if g.cooldown <= DT+0.000001:
				_aim_cell(g,c)
				trim += 1
			_step(g)
		_primary(false)
	t.check(strip_tick > 0 and _left(g)<0,"fully cleared rectangle")
	for waypoint in [CREST,Vector2(5.95,-2.8),Vector2(4.4,-2.8),Vector2(4.4,3.8),Vector2(6.9,3.8),Vector2(6.9,-2.8)]:
		if funds_tick >= 0 or not g.playing:
			break
		_walk(g,waypoint,true)
	t.check(funds_tick > 0,"collected first motor price")
	_walk(g,Vector2(0,8.5),false)
	t.check(g.playing and g._near_station() and inspection == -1 and stalled == 0,"reachable station without modal or stall")
	var collected := g.tour.removed
	var columns: String = g.field.snapshot().columns
	var sale := Tour.new()
	_tap(KEY_E)
	_step(g)
	var paid_tick := ticks
	var cash := g.tour.cash
	t.check(sale.restore(path) and sale.cash == floori(collected/1000.0) and sale.bin == 0 and sale.motor == 0 and sale.removed == collected and sale.saved_field.columns == columns,"first sale checkpoint")
	_tap(KEY_E)
	_step(g)
	t.check(g.tour.cash == cash,"repeat unload never pays twice")
	_tap(KEY_B)
	await process_frame
	t.check(g.shopping and not g.playing and root.gui_get_focus_owner() is Button,"workshop focused")
	_tap(KEY_ENTER)
	await process_frame
	_step(g)
	var upgraded := Tour.new()
	t.check(g.playing and upgraded.restore(path) and upgraded.motor == 1 and upgraded.cash == cash-price and upgraded.saved_field.columns == columns,"Enter installs one motor and saves")
	print("SUNRISE_PURCHASE ",JSON.stringify({"sim_hz":60,"strip_s":strip_tick*DT,"trim_aims":trim,"funded_s":funds_tick*DT,"sale_s":paid_tick*DT,
		"motor_s":ticks*DT,"attempts":pulls,"empty":empty,"walk_m":walked_m,"stalled":stalled,"inspection_tick":inspection,
		"taken":collected,"paid":cash,"price":price,"cash_left":g.tour.cash,"power_before":base,"power_after":g.tour.power(),
		"sale_generation":sale.generation,"motor_generation":upgraded.generation,"menu_delay_s":0}))
	g.free()
	var restored := Game.new()
	restored.automated = true
	restored.origin_path = path
	root.add_child(restored)
	t.check(restored.playing and restored.tour.motor == 1 and restored.tour.removed == collected and restored.tour.cash == cash-price and restored.tour.bin == 0 and restored.field.snapshot().columns == columns,"reopen exact field and motor")
	restored.free()
	var first_ticks := ticks
	var bypass := await _second(path,false,first_ticks)
	var claim := await _second(path,true,first_ticks)
	if not bypass.is_empty() and not claim.is_empty():
		t.check(claim.paid < bypass.paid and claim.inspection_tick > 0 and bypass.inspection_tick == -1,"only the deliberate discovery earned a tip")
		var preview := Tour.new()
		t.check(preview.restore(path) and preview.generation == upgraded.generation and preview.motor == 1 and preview.saved_field.columns == columns and not preview.saved_field.lost_key,"unclaimed motor 1 preview remains intact")
		print("SUNRISE_TIME_DELTA_S ",float(claim.from_motor_1_s)-float(bypass.from_motor_1_s))
		if Fixture.flag("sunrise-gallery"):
			_gallery_route(path,first_ticks)

func _run() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("first-routes")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	set_meta("tour_settings",{"volume":0.0,"sensitivity":1.0,"low_graphics":false})
	if Fixture.flag("sunrise-purchase"):
		await _purchase(path.path_join("sunrise"))
		await Fixture.drain_audio(self, 0.5)
		t.finish(self)
		return
	print("FIRST_ROUTE_POLICY 240 ticks at 60 Hz with LMB, pitch -1.12 rad, W151 D15 A15 S59, motor 0. Legacy starts with one distant piece in bag.")
	for stage in 5:
		for legacy in [false,true]:
			var aisle := _case(path.path_join("%d-%s-aisle" % [stage,legacy]),stage,legacy,false)
			await process_frame
			var crest := _case(path.path_join("%d-%s-crest" % [stage,legacy]),stage,legacy,true)
			await process_frame
			if not aisle.is_empty() and not crest.is_empty():
				t.check(aisle.sim_s == crest.sim_s and aisle.capacity == crest.capacity,"matched contract and simulation time")
				print("FIRST_DELTA ",JSON.stringify({"stage":stage,"legacy":legacy,"crest_minus_aisle":int(crest.taken)-int(aisle.taken),"empty_delta":int(crest.empty)-int(aisle.empty)}))
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)
