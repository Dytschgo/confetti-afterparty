extends "res://verify/focused/connected_effects.gd"
## Replay the observed opening with ordinary look deltas, physical W and E
## and held left mouse. No position, money, kit or field changes. Only the
## game clock runs between commands. This is a fixed input regression, not timing.
const TRACE := [
	[[30,0,0,"W"]],
	[[10,0,200,""]],
	[[30,0,0,"L"]],
	[[60,0,0,"WL"],[15,-150,0,"L"],[60,0,0,"WL"],[20,300,0,"L"],[60,0,0,"WL"]],
	[[20,0,80,"L"],[30,-60,20,"L"],[30,120,0,"L"],[30,-60,30,"L"]],
	[[30,40,10,"L"],[30,-80,10,"L"],[30,40,-20,"L"],[30,60,30,"L"],[30,-40,10,"L"],[30,-60,-10,"L"],[30,80,20,"L"],[30,0,20,"L"]],
	[[30,30,20,"L"],[30,-50,10,"L"],[30,20,30,"L"],[30,-30,-10,"L"],[30,50,20,"L"],[30,-20,20,"L"]],
	[[30,20,10,"L"],[30,-30,20,"L"],[30,40,0,"L"]],
	[[40,0,10,"L"],[30,-20,10,"L"]],
	[[40,0,0,"L"],[20,0,-350,""],[20,683,0,""],[20,683,0,""],[20,0,0,""]],
	[[15,0,150,""],[30,0,20,"L"],[30,-40,10,"L"],[30,80,0,"L"],[20,0,-300,""],[10,0,0,""]],
	[[60,0,0,"W"],[60,0,0,"W"],[30,0,0,"W"],[15,0,0,""]],
	[[15,-120,-30,""],[20,0,0,"W"],[8,0,0,"E"],[40,0,0,""]],
	[[15,-180,-60,""],[30,0,0,"E"],[30,0,0,""]],
	[[15,0,180,""],[6,0,0,"E"],[25,0,0,""],[6,0,0,"E"],[30,0,0,""]],
	[[35,0,0,"W"],[12,60,-40,""],[8,0,0,"E"],[30,0,0,""]],
	[[60,0,0,""],[60,0,0,""],[60,0,0,""]]
]
var walking := false
var picking := false
var interacting := false

func _physical(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _buttons(held: String) -> void:
	if ("W" in held)!=walking:
		walking = not walking
		_physical(KEY_W,walking)
	if ("E" in held)!=interacting:
		interacting = not interacting
		_physical(KEY_E,interacting)
	if ("L" in held)!=picking:
		picking = not picking
		_mouse(picking)

func _step(g, action: Array) -> void:
	var n: int = action[0]
	var motion := Vector2(action[1],action[2])/n
	_buttons(action[3])
	for i in n:
		if motion!=Vector2.ZERO:
			var ev := InputEventMouseMotion.new()
			ev.relative = motion
			ev.screen_relative = motion
			g._input(ev)
		var was_in_range: bool = g.near_station()
		var was_unloading: bool = g.ledger.unload_elapsed>=0
		var hint_before = g._counter_action()
		g._physics_process(1.0/60.0)
		g._process(1.0/60.0)
		if was_in_range!=g.near_station() or hint_before!=g._counter_action() or was_unloading!=(g.ledger.unload_elapsed>=0):
			_current_hint(g,"movement or transfer")

func _current_hint(g, edge: String) -> void:
	var text: String=g.ui.hud._prompt_text
	var expected: String=g.view_state().prompt
	t.check(text==expected,"same-frame station hint at "+edge+" expected "+expected+" displayed "+text)

# Replay projections in the 720p HUD coordinate space. Headless windows
# report a square viewport. KEEP_HEIGHT lets the same rays cover a 16:9 crop.
func _marquee(g, number: int) -> void:
	var fixture := g.venue.get_node_or_null("StationMarquee") as MeshInstance3D
	if not t.check(fixture!=null and fixture.mesh.get_surface_count()==3,"metal, enamel and light strips share one header"):
		return
	var front := fixture.get_node_or_null("StationTitle") as Label3D
	var back := fixture.get_node_or_null("StationReverse") as Label3D
	if not t.check(front and back and front.text=="CLEANUP STATION" and back.text==front.text
			and not front.billboard and not back.billboard and front.basis.z.dot(back.basis.z)<-0.999,
			"both approaches have fixed lettering on the counter"):
		return
	var bounds := fixture.get_aabb()
	var size: Vector3 = bounds.size*fixture.scale
	var bottom: float = bounds.position.y*fixture.scale.y
	t.check(size.x<=2.30 and bottom>1.43 and bottom<1.45
			and bounds.end.z*fixture.scale.z<0.68,"posts touch the worktop inside the cabinet footprint")
	var eye: Camera3D = g.camera
	var res: Vector2 = eye.get_viewport().get_visible_rect().size
	var screen := Rect2()
	var label := front.get_aabb()
	for i in 4:
		var point := front.to_global(label.position+Vector3(label.size.x*(i%2),label.size.y*(i>>1),0))
		var corner := (eye.unproject_position(point)-res*0.5)*(720.0/res.y)+Vector2(640,360)
		screen = Rect2(corner,Vector2.ZERO) if i==0 else screen.expand(corner)
	print("HOTEL SIGN ",number," ",screen)
	t.check(Rect2(0,0,1280,720).encloses(screen) and screen.size.y>=12
			and not screen.intersects(Rect2(440,0,400,76)) and not screen.intersects(Rect2(0,0,300,121))
			and not screen.intersects(Rect2(1040,0,240,95)),"readable off the three HUD plates at approach "+str(number))


# Check new geometry on the live fixture without moving the real camera.
func _badge(g) -> void:
	var badge := g.venue.get_node_or_null("CounterBadge") as MeshInstance3D
	if not t.check(badge!=null and badge.mesh.get_surface_count()==1,"one local enamel batch"):
		return
	var bounds := badge.get_aabb()
	t.check(bounds.position.y>1.30 and bounds.end.y<1.44 and bounds.position.z> -0.26 and bounds.end.z<0.70,"inside rolled edge height, above unload gauge")
	for rear in [false,true]:
		var label := badge.get_node_or_null("UnloadReverse" if rear else "UnloadFront") as Label3D
		if not t.check(label!=null and label.text=="UNLOAD" and not label.billboard and not label.double_sided,"fixed action lettering"):
			return
		var normal := Vector3.BACK if rear else Vector3.FORWARD
		var contact := 0.695 if rear else -0.255
		t.check(label.basis.z.dot(normal)>0.999 and is_equal_approx((label.position.z-contact)*normal.z,0.004),"4 mm decal clearance")
		var width := label.pixel_size*label.font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_CENTER,-1,label.font_size).x
		t.check(is_equal_approx(width,0.44) and is_equal_approx(label.position.y,1.371),"centred on 536 mm plaque")
		if rear:
			continue
		for pose in [[Vector3(-6.816638,1.64,3.007739),Vector3(-0.342865,-0.341488,0.875117)],
				[Vector3(-5.381215,1.64,3.570132),Vector3(-0.026701,-0.341488,0.939507)]]:
			var ray: Vector3 = pose[1]
			var inverse := Basis.looking_at(ray).transposed()
			var focal := 360.0/tan(deg_to_rad(g.camera.fov)*0.5)
			for dx: float in [-0.22,0.22]:
				for dy: float in [-0.05,0.05]:
					var eye: Vector3 = inverse*(label.global_position+Vector3(dx,dy,0)-pose[0])
					var pixel := Vector2(640,360)+focal*Vector2(eye.x,-eye.y)/(-eye.z)
					t.check(eye.z<0 and Rect2(16,130,1248,212).has_point(pixel),"badge clears HUD at 85/86")

func _test(g) -> void:
	if not _choose(g.ui,"StartButton"):
		return
	_badge(g)
	var j = g.journey
	var k = j.kit
	t.check(not k.count and not k.cash and j.removed()==0 and not k.level("vacuum"),"fresh hand kit")
	for i in TRACE.size():
		for action in TRACE[i]:
			_step(g,action)
		_buttons("")
		g.draw_ui()
		var state: Dictionary = g.view_state()
		var number := i+2
		print("FIRST SALE ",number," ",g.ledger.position," ",k.count," ",k.cash," ",state.prompt," | ",state.notice)
		if number in [13,14,15]:
			_marquee(g,number)
		match number:
			4:
				t.check(k.count>0 and j.removed()==k.count,"first held pickup")
			5:
				t.check(k.count>1 and k.pending()==k.count and k.cash==0,"walking with held input collects paper")
			12:
				t.check(k.count==18 and k.pending()==18 and not k.cash and state.prompt.is_empty() and state.objective=="Sell it at the teal Cleanup Station"
					and not g.ui.hud.notice_panel.visible,"one sale destination on full bag")
			14,15,16:
				t.check(not g.near_station() and g.ledger.unload_elapsed<0 and k.count==18 and not k.cash
					and state.prompt=="Move closer to sell · $18 pending","outside E gives guidance, no premature credit "+str(number))
			17:
				t.check(g.near_station() and g.ledger.unload_elapsed>0 and not k.cash and k.pending()==18
					and state.prompt=="Unloading • stay in range" and not g.ui.hud.notice_panel.visible,"one prompt while unloading")
			18:
				t.check(not k.count and not k.pending() and k.cash==18 and j.pace().cash_paid==18
					and j.removed()==18 and j.milestone.lifetime==18 and state.prompt=="B  Supplies","first bag credits exactly once")
	_tap(KEY_E)
	t.check(k.cash==18 and g.ledger.unload_elapsed<0,"empty E does not repeat payment")
	# Leave the counter in reverse, then walk back with an empty bag.
	_physical(KEY_S,true)
	_step(g,[35,0,0,""])
	_physical(KEY_S,false)
	t.check(not g.near_station() and g.ui.hud._prompt_text!="B  Supplies","leaving removes the empty counter offer")
	_step(g,[35,0,0,"W"])
	_buttons("")
	t.check(g.near_station() and g.ui.hud._prompt_text=="B  Supplies" and k.cash==18,"returning offers supplies without a second sale")
	_quote_chain(g)

# Following the blind input trace, stage reachable counter poses only.
# Each quote changes via a real click on remaining Lobby paper, without
# crossing a range boundary that would already force a HUD refresh.
func _counter_pickup(g, near: bool) -> bool:
	var station: Vector2 = g.venue.station()
	var field = g.ledger.fields[0]
	var radius := 1.91 if near else 3.45
	for i in 48:
		var offset := Vector2.UP.rotated(i*TAU/48.0)*radius
		var at := station+offset
		if absf(at.x)>8.4 or absf(at.y)>9.35 or g.venue.furniture_at(at,g.PLAYER_RADIUS):
			continue
		for p: Vector2 in field.points:
			var delta := p-at
			if delta.length()<0.65 or delta.length()>2.5:
				continue
			# Only the approach hint needs a forward view of the station.
			# Within E range, aim sideways at the paper beside the cabinet.
			if not near and delta.normalized().dot(-offset.normalized())<0.78:
				continue
			g.ledger.position = Vector3(at.x,0,at.y)
			g.ledger.pitch = -atan2(1.64,delta.length())
			g.ledger.yaw = atan2(-delta.x,-delta.y)
			g.update_pose()
			var aim: Vector2 = g.floor_aim()
			if aim == Vector2.INF or not g.ledger.can_lift(aim,g.camera.global_position):
				continue
			# Prime the periodic drawing clock, leaving five ticks before
			# its next refresh. Keep idle fingers off the mouse until now.
			_step(g,[60,0,0,""])
			for tick in 7:
				if g.ui_timer>0.08:
					break
				_step(g,[1,0,0,""])
			var due: int = g.ledger.pending
			var offer = g._counter_action()
			if due>0 and (offer!=(g.Counter.SELL if near else g.Counter.APPROACH) or not g.ui.hud._prompt_text.contains("$%d"%due)):
				continue
			_step(g,[1,0,0,"L"])
			_buttons("")
			if not t.check(g.ledger.pending>due and g.ledger.pending<=due+3 and g.near_station()==near,"one more handful with unchanged range"):
				return false
			var side := "sell" if near else "approach"
			_current_hint(g,side+" pickup")
			t.check(g.ui.hud.pending_label.text=="+$%d pending"%g.ledger.pending,"same-frame "+side+" bag quote")
			print("COUNTER QUOTE ",side," ",due," -> ",g.ledger.pending," | ",g.ui.hud._prompt_text)
			return true
	return t.check(false,"no reachable paper at the station")

func _quote_chain(g) -> void:
	# First pickup changes the action. The next four update only dollars.
	for near in [false,false,false,true,true]:
		if not _counter_pickup(g,near):
			return
	var due: int = g.ledger.pending
	var cash: int = g.ledger.cash
	_step(g,[1,0,0,"E"])
	_buttons("")
	t.check(due>=5 and g.ledger.unload_elapsed>=0.0 and g.ledger.cash==cash,"partial bag starts at the quoted amount")
	_step(g,[180,0,0,""])
	t.check(g.ledger.pending==0 and g.ledger.cash==cash+due and g.journey.pace().cash_paid==cash+due,"station pays the displayed amount once")

func _run() -> void:
	t = Fixture.new("first-sale")
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await process_frame
	_test(current_scene)
	_buttons("")
	current_scene.process_mode = Node.PROCESS_MODE_DISABLED
	for player: AudioStreamPlayer in current_scene.find_children("*","AudioStreamPlayer",true,false):
		player.stop()
	current_scene.queue_free()
	await process_frame
	await create_timer(0.5).timeout
	t.finish(self)
