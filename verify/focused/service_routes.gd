extends SceneTree

const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
var t := Fixture.new("service-routes")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	run.call_deferred()

func run() -> void:
	t.check(not Tour._service_valid(7,[5,0,0,true]) and not Tour._service_valid(4,[-1,0,0,false]) and not Tour._service_valid(2,[0,0,0,true]),"reject forged or malformed side job")
	for low in [false,true]:
		for stage in [4,7,8]:
			check_room(stage,low)
			await process_frame
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)

func key(g: Game, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	g.automated = false
	g._input(event)
	g.automated = true

func open_game(path: String) -> Game:
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	return g

func walk(g: Game, to: Vector2) -> void:
	var v := g.service
	var gap := to-v.local_point(g.eye.position)
	var n := maxi(1,ceili(gap.length()/0.08))
	for i in n:
		g.eye.position = v.move_player(g.eye.position,gap/n)
	t.check(v.local_point(g.eye.position).distance_to(to)<0.002,"walk to %s"%to)

func clean(g: Game, i: int) -> void:
	var v := g.service
	walk(g,v.sites[i])
	g.eye.rotation = Vector3(-1.52,0,0)
	for n in 30:
		if not v.live[i]:
			break
		g._sweep(true)
	v.tick(0.4,g.flight_target())
	t.check(v.live[i]==0 and v.paper[i].visible_instance_count==0,"surface cleared %d"%i)

func _lane_route(v: Node, start: Vector2, goal: Vector2) -> float:
	var p := start
	var length := 0.0
	for i in 10:
		var turn: Vector2 = v.Guide.next_step(v.bounds,p,goal)
		var end: Vector3 = v.move_player(v.OFFSET+Vector3(p.x,1.64,p.y),turn-p)
		var at: Vector2 = v.local_point(end)
		length += p.distance_to(at)
		if at.distance_to(goal)<0.001:
			return length
		p = at
	return INF

func check_room(stage: int, low: bool) -> void:
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
	var path := t.work_dir("route-%d-%s"%[stage,low])
	var seed := Tour.new()
	seed.root = path
	seed.stage = stage
	seed.rank = mini(5,stage)
	seed.skills = [2,1,seed.rank-3]
	seed.motor = 4
	seed.medals = (1<<stage)-1
	t.check(seed.save({}),"write fresh stage %d"%stage)
	var g := open_game(path)
	var home := g.eye.transform
	t.check(g.service_beacon.is_visible_in_tree(),"boarding sign at spawn")
	var main := g.field.snapshot()
	var radius := g._shock_radius()
	var width := g._brush_radius(true)
	key(g,KEY_G)
	if not t.check(g._inside_service(),"enter from spawn"):
		g.free()
		return
	var v := g.service
	t.check(not g.service_beacon.visible,"hide boarding sign in passage")
	for goal in v.sites:
		var here := Vector2.ZERO
		for step in 12:
			var next := v.Guide.next_step(v.bounds,here,goal)
			var end := v.move_player(v.OFFSET+Vector3(here.x,1.64,here.y),next-here)
			here = v.local_point(end)
			if here.distance_to(goal)<0.01:
				break
		t.check(here.distance_to(goal)<0.01,"F route stays in connected aisles")
	t.check(v.global_position.x>80.0 and g.hud.cleaned_value.text=="0 / 1,920","outside sky and local goal shown")
	t.check(not v.walkable(v.space.discovery()) and not v.can_claim(g.eye.position),"locked discovery")
	if stage==4:
		walk(g,Vector2(-6,0))
	elif stage==7:
		walk(g,Vector2(0,-4))
	else:
		walk(g,Vector2(-1.62,-2))
	walk(g,v.sites[0])
	g.eye.rotation = Vector3(-1.52,0,0)
	t.check(g._sweep(false)>0 and v.live[0]>0,"partial local suction")
	var partial := v.live[0]
	key(g,KEY_G)
	t.check(g.eye.transform.is_equal_approx(home) and not g._inside_service(),"emergency return")
	g.free()
	g = open_game(path)
	key(g,KEY_G)
	v = g.service
	t.check(v.live[0]==partial and v.paper[0].visible_instance_count==partial,"partial pile survives reload")
	match stage:
		4:
			walk(g,Vector2(-6,0))
			t.check(is_equal_approx(v.space.lab_fill[0],1.0-float(partial)/v.SIZE) and v.space.lab_lit==0,"first lab restores partial power")
			clean(g,0)
			v.tick(1.0,g.flight_target())
			t.check(v.space.lab_lit==1 and is_equal_approx(v.space.lab_fill[0],1.0) and v.space.lab_fill[1]==0.0 and v.space.lab_fill[2]==0.0,"only the cleared lab lights")
			walk(g,Vector2(-6,-11))
			clean(g,1)
			walk(g,Vector2(6,-11))
			clean(g,2)
			walk(g,Vector2(6,0))
			walk(g,Vector2.ZERO)
		7:
			walk(g,Vector2(0,-4))
			t.check(v.space._speeds[0]>v.space._speeds[1],"partially unjammed pump survives reload")
			clean(g,0)
			v.tick(0.6,g.flight_target())
			t.check(is_equal_approx(v.space._speeds[0],2.4) and is_equal_approx(v.space._speeds[1],0.36) and is_equal_approx(v.space._speeds[2],0.36),"one pump independently spools up")
			var south := Vector2(0,-4)
			var north := Vector2(0,-13)
			var long_way := _lane_route(v,south,north)
			t.check(is_equal_approx(long_way,23.0) and not v.walkable(v.space.discovery()),"one pump leaves the long outer loop")
			for mouth in [south,north]:
				var blocked := v.move_player(v.OFFSET+Vector3(0,1.64,mouth.y),v.space.discovery()-mouth)
				t.check(absf(blocked.z-mouth.y)<1.8,"closed grate stops crossing from either end")
			# Opposite clearing orders leave different last pumps for F.
			var second := 2 if low else 1
			var third := 1 if low else 2
			clean(g,second)
			t.check(g.notice.begins_with("Current lane open") and g.notice.ends_with("F to track"),"second pump announces shortcut")
			t.check(not v.space._shutters.visible and v.space._current.is_visible_in_tree() and v.walkable(v.space.discovery()),"grates and walking bounds agree on second pump")
			t.check(v.live[third]==640 and not v.claimed and not v.space._prize.visible,"two pumps release no prize")
			key(g,KEY_G)
			g.free()
			g = open_game(path)
			key(g,KEY_G)
			v = g.service
			t.check(v.live[third]==640 and v.live.count(0)==2 and v.space._current.visible and not v.space._shutters.visible,"shortcut restored from two-pump progress")
			t.check(is_equal_approx(_lane_route(v,south,north),9.0) and is_equal_approx(_lane_route(v,north,south),9.0),"guide and player cross in nine metres both ways")
			walk(g,south)
			walk(g,north)
			walk(g,south)
			walk(g,v.space.discovery())
			key(g,KEY_E)
			t.check(not v.claimed and g.finds.current==null and not v.space._prize.visible,"cannot claim early from open lane")
			key(g,KEY_F)
			var exit_z := -13.0 if low else -4.0
			t.check((-g.eye.basis.z).z*signf(exit_z+8.5)>0.95,"F guides along the current toward the remaining pump")
			walk(g,Vector2(0,exit_z))
			clean(g,third)
			t.check(g.notice.begins_with("Impeller ready") and g.notice.ends_with("F to track"),"third pump announces prize")
			t.check(v.live.count(0)==3 and v.pull(third,640)==0 and g.tour.cash==0 and g.tour.removed==0 and g.tour.bin==0,"exactly 1,920 local scraps and no contract credit")
			walk(g,Vector2(0,exit_z))
		8:
			walk(g,Vector2(-1.62,-2))
			clean(g,0)
			walk(g,Vector2(-1.62,-7.4))
			clean(g,2)
			walk(g,Vector2(1.62,-7.4))
			clean(g,1)
			walk(g,Vector2(1.62,-7.4))
			walk(g,v.sites[2])
	walk(g,v.space.discovery())
	t.check(v.space.get_node("Discovery").is_visible_in_tree(),"reward appears after third cleanup")
	key(g,KEY_E)
	t.check(v.claimed and not v.space.get_node("Discovery").visible,"claimed once")
	var card := g.finds.current
	if not t.check(card!=null and not g.playing and not g.mount.visible and not g.hud.visible,"inspection pauses play"):
		g.free()
		return
	t.check(card.pivot.find_children("*","MeshInstance3D",true,false).size()>0,"inspection contains 3D part")
	var angle := card.yaw
	card.rotate_model(0.4,0.1)
	t.check(card.yaw!=angle,"part rotates")
	key(g,KEY_G)
	t.check(v.inside,"no travel during inspection")
	card.dismiss()
	t.check(g.playing and g.mount.visible and g.hud.visible,"resume after finding part")
	key(g,KEY_I)
	if t.check(g.finds.current!=null,"reinspect fitted part"):
		g.finds.current.dismiss()
	if stage==8:
		walk(g,v.sites[2])
		walk(g,Vector2(1.62,-7.4))
		walk(g,Vector2(1.62,-2))
	walk(g,Vector2.ZERO)
	key(g,KEY_E)
	t.check(not v.inside and g.tour.removed==0 and g.tour.bin==0 and g.tour.cash==0 and main==g.field.snapshot(),"return preserves contract and money")
	g.free()
	g = open_game(path)
	t.check(g.service.claimed,"restore reward")
	key(g,KEY_G)
	t.check(not g.service.space.get_node("Discovery").visible,"no duplicate on reload")
	if stage==4:
		t.check(g.service.space.lab_lit==7 and g.service.space.lab_fill.count(1.0)==3,"all three labs stay powered on reload")
	key(g,KEY_I)
	if t.check(g.finds.current!=null,"inspect on reload"):
		g.finds.current.dismiss()
	key(g,KEY_G)
	t.check(g.service_beacon.visible and not g.service.inside,"return to fitted dock")
	if stage==4:
		t.check(is_equal_approx(g._shock_radius(),radius+1.0),"Gravity Lens")
	elif stage==7:
		t.check(is_equal_approx(g._brush_radius(true),width+0.8),"Pearl Impeller")
	else:
		g.eye.rotation.x=-1.3
		t.check(g._sweep(true)>0 and is_equal_approx(g.boost,0.5),"Conductor cam")
	g.free()
