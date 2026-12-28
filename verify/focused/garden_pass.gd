extends SceneTree
## Measure a return trip with a loaded bag and the base tool, then reopen
## the checkpoint from before unloading. All input stays inside this game.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
const START := Vector2(-7.43, -6.0)
const NORTH := Vector2(-7.43, -9.2)
const SOUTH := Vector2(-3.71, 9.2)
const STEP := 3.4 / 60.0
var t := Fixture.new("garden-pass")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _game(path: String, low: bool) -> Game:
	set_meta("tour_settings", {"low_graphics":low, "volume":0.0})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	return g

func _key(g: Game, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	g.automated = false
	g._input(event)
	g.automated = true

func _walk(g: Game, goal: Vector2, to_station := false) -> int:
	var p := Vector2(g.eye.position.x,g.eye.position.z)
	for tick in 500:
		if (to_station and g._near_station()) or (not to_station and p.distance_to(goal) < 0.001):
			return tick
		p = g._step_position(p,(goal-p).limit_length(STEP))
		g._follow_surface(p,1.0/60.0)
	t.check(false,"blocked route to %s at %s" % [goal,p])
	return -1

func _destinations(arch: Node3D) -> void:
	for stop_name in ["NorthStop","StationStop"]:
		var stop := arch.get_node(stop_name) as Node3D
		var plate := stop.get_node("DestinationPlate") as MeshInstance3D
		var sign := stop.find_children("*","Label3D",false,false)[0] as Label3D
		var destination := "STATION" if stop_name == "NorthStop" else "NORTH GARDEN"
		t.check(sign.text == destination and sign.autowrap_mode == TextServer.AUTOWRAP_WORD,"board names the destination at "+stop_name)
		var bounds := plate.get_aabb()
		t.check(plate.mesh.get_surface_count()==1 and bounds.end.z>0.18 and sign.position.z>bounds.end.z and sign.position.z-bounds.end.z<0.01,"single surface shields type from guide at "+stop_name)
		var text := sign.font.get_multiline_string_size(destination,HORIZONTAL_ALIGNMENT_CENTER,sign.width,sign.font_size,TextServer.BREAK_MANDATORY|TextServer.BREAK_WORD_BOUND)
		t.check(text.x*sign.pixel_size<=1.06 and text.y*sign.pixel_size<bounds.size.y-0.045 and sign.pixel_size>0.0025,"large lettering fits inside brass at "+stop_name)

func _seeds(g: Game) -> void:
	# The connected inner rectangle reaches even the furthest wall strips.
	# Check geometric reach once the intervening paper is cleared. No claim
	# that a buried scrap can be hit through its neighbors.
	var valid := PackedByteArray()
	valid.resize(Field.CELLS)
	for c in Field.CELLS:
		var p := Field.center(c)
		var stand := p.clamp(Vector2(-9.8,-9.4),Vector2(9.8,9.4))
		if g.room.contains_player(stand) and g.station.can_walk(stand) \
				and p.distance_squared_to(stand) + 1.64*1.64 <= g.tour.reach()**2:
			valid[c] = 1
	for lap in 10:
		var recipe := Tour.new()
		recipe.stage = 1
		recipe.laps = lap
		var field := Field.new()
		if not t.check(field.setup(recipe.total(),recipe.seed_value(),{},true),"build seed %d" % recipe.seed_value()):
			return
		var count := 0
		for c in Field.CELLS:
			if valid[c]:
				count += field.remaining[c]
		t.check(count == recipe.total(),"all %d paper IDs within geometric reach on lap %d" % [count,lap])

func _route(path: String, loaded: bool) -> void:
	var tour := Tour.new()
	tour.root = path
	tour.stage = 1
	tour.cash = 17
	var field := Field.new()
	if not t.check(field.setup(tour.total(),tour.seed_value(),{},true),"Winter Garden layout"):
		return
	if loaded:
		var target := field.nearest(Vector3(0,1.64,0))
		if not t.check(tour.collect(field.pull(target+Vector3.UP,Vector3.DOWN,1234,1.6)) and tour.bin == 1234,"stage partial clean"):
			return
	var before := field.snapshot()
	if not t.check(tour.save(before),"save without discovery flag"):
		return
	var g := _game(path,not loaded)
	if not t.check(g.playing and g.garden_pass != null and not g.garden_pass.discovered,"Winter alone offers the shortcut"):
		g.free()
		return
	var palms := 0
	for node in g.room.get_children():
		if node is Node3D and node.scene_file_path == Game.Rooms.PALM.resource_path:
			palms += 1
			t.check(g.garden_pass.endpoint(node.position) == -1,"neither entrance overlaps a planter")
	t.check(palms == 1,"retain the opposite garden planter")
	if loaded:
		_seeds(g)
	var start := Vector3(START.x,1.64+g.field.footing(START),START.y)
	g.eye.position = start
	g._update_hud()
	t.check(g.hud.objective_label.text.contains("Find station arch"),"north aisle offers a clue before entering the trigger")
	var generation := g.tour.generation
	_key(g,KEY_G)
	var arch := g.garden_pass
	_destinations(arch)
	t.check(arch.guide_side==0 and arch._guide_light.visible and g.notice.contains("First ride charges Q"),"first guide previews the free charge")
	t.check((-g.eye.basis.z).dot(start.direction_to(Vector3(-7.43,1.88,-10.52)))>0.999,"face the station arch")
	t.check(g.tour.generation==generation and not g.charge and g.tour.bin==tour.bin,"guidance never spends, saves or rewards")
	g._update_hud()
	t.check(g.hud.objective_label.text.ends_with("2.3 m") and not g.notice.contains("4.5 m"),"count down to boarding range, not the wall")
	t.check(g.hud._prompt_text.contains("lit arch"),"show the current walking action")
	var clue := g.notice
	g.eye.position.z -= 1.0
	g._update_hud()
	t.check(g.hud.objective_label.text.ends_with("1.3 m") and g.notice == clue,"walk updates distance without replaying the reward notice")
	g.eye.position = start
	arch.tick(0.90)
	t.check(is_equal_approx(arch._guide_paint.get_shader_parameter("age"),0.90 if loaded else 0.0),"light rises only in Normal")
	arch.tick(2.1)
	t.check(arch.guide_side==-1 and not arch._guide_light.visible,"fades after three seconds")
	_key(g,KEY_R)
	t.check((-g.eye.basis.z).dot(start.direction_to(g.station.slot))>0.999,"R still finds the cabinet directly")
	_key(g,KEY_G)
	t.check(g.eye.position == start and not g.garden_pass.discovered,"no remote shortcut")
	var direct := _walk(g,Game.Station.CENTER,true)
	g.eye.position = start
	g.fall_speed = 0.0
	var shortcut := _walk(g,NORTH)
	t.check(g.garden_pass.endpoint(g.eye.position) == 0,"north arch accessible")
	g._update_hud()
	t.check(g.hud.objective_label.text=="Glasshouse Express" and g.hud._prompt_text=="G  Ride to station","boarding replaces distance on arrival")
	_key(g,KEY_G)
	t.check(not arch._guide_light.visible and arch.guide_side==-1,"riding clears the beacon immediately")
	shortcut += 1
	t.check(g._near_station() and g.garden_pass.discovered and g.charge == g._charge_cost(),"one use reaches the station and readies Q")
	t.check(direct > 0 and shortcut > 1 and shortcut*4 <= direct*3,"walk %d ticks vs shortcut %d including G" % [direct,shortcut])
	var landing := g.eye.position
	_key(g,KEY_G)
	t.check(g.eye.position == landing and g.garden_pass.endpoint(landing) == -1,"no bounce on arrival")
	t.check(g.field.snapshot() == before and g.tour.bin == tour.bin and g.tour.cash == 17,"no paper taken and no implicit unload")
	g.free()
	# No explicit save here. The first crossing itself must have committed.
	g = _game(path,not loaded)
	if not t.check(g.playing and g.garden_pass != null and g.garden_pass.discovered,"discovery survives reopening even at zero progress"):
		g.free()
		return
	t.check(g.tour.bin == tour.bin and g.tour.cash == 17 and g.field.snapshot() == before,"reopen preserves every column and pending credit")
	g.charge = 0
	g._update_hud()
	t.check(g.hud.objective_label.text.contains("Find garden arch")==(not loaded),"unload takes priority over outbound guidance")
	_key(g,KEY_G)
	t.check(g.garden_pass.guide_side==1 and g.notice=="To North Garden" and g.hud._prompt_text=="W  Walk to the lit arch","reopen shows the direction, no premature boarding or reward")
	_walk(g,SOUTH)
	g._update_hud()
	t.check(g.garden_pass.endpoint(g.eye.position)==1 and g.hud.objective_label.text=="Glasshouse Express" and g.hud._prompt_text=="G  Ride to north garden","south boarding replaces the approach on reload")
	_key(g,KEY_G)
	var p := Vector2(g.eye.position.x,g.eye.position.z)
	t.check(g.charge==0 and g.hud.objective_label.text.contains("Find station arch")==loaded,"after reload only a loaded bag suggests return")
	_key(g,KEY_G)
	t.check(g.notice=="To the station" and g.hud._prompt_text.contains("lit arch"),"explicit G still guides either rider home")
	t.check(p.distance_to(NORTH) < 2 and g.room.contains_player(p) and g.station.can_walk(p) and g.garden_pass.endpoint(g.eye.position) == -1,"reverse landing clear of walls and trigger")
	_walk(g,NORTH)
	_key(g,KEY_G)
	t.check(g._near_station() and g.charge == 0,"repeat travel cannot farm shockwaves")
	if loaded:
		_key(g,KEY_E)
		g._update_hud()
		t.check(not g.tour.bin and g.hud.objective_label.text.contains("Find garden arch"),"selling at the station restores outbound guidance immediately")
		_key(g,KEY_E)
		var reopened := Tour.new()
		t.check(reopened.restore(path) and reopened.cash == 18 and reopened.bin == 0 and reopened.removed == 1234 \
				and reopened.saved_field.get("garden_pass",false),"station unload pays once and keeps discovery")
	g.free()

func _first_outbound(path: String) -> void:
	var seed := Tour.new()
	seed.root = path
	seed.stage = 1
	if not t.check(seed.save({}),"empty Winter start"):
		return
	var g := _game(path,false)
	_key(g,KEY_G)
	t.check(g.notice.contains("First ride charges Q") and g.hud._prompt_text.contains("lit arch"),"first outbound previews the charge")
	_walk(g,SOUTH)
	g._update_hud()
	t.check(g.hud._prompt_text=="G  Ride to north garden" and not g.charge,"walking alone never grants Q")
	_key(g,KEY_G)
	t.check(g.charge==g._charge_cost() and g.notice.contains("Q charged") and g.hud._prompt_text.contains("Q") and g.hud.objective_label.text=="Clear 70% to advance","free Q at north landing without a return instruction")
	g.free()

func _run() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("garden-pass")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	_first_outbound(path.path_join("outbound"))
	await process_frame
	_route(path.path_join("loaded"),true)
	await process_frame
	_route(path.path_join("empty"),false)
	await process_frame
	var g := _game(path.path_join("sunrise"),false)
	var start := g.eye.position
	_key(g,KEY_G)
	t.check(g.garden_pass == null and g.eye.position == start and g.charge == 0,"Sunrise has no Winter shortcut")
	g.free()
	await Fixture.drain_audio(self, 0.35)
	t.finish(self)
