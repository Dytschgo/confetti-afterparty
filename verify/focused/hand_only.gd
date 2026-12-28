extends "res://verify/focused/boost_continuity.gd"
## Shared guard, physics stepping and staged room clears from boost_continuity.
## Use the starter wallet and actual hotel completion bonuses, never grant gear.
func _initialize() -> void:
	super._initialize()
	t = Fixture.new("hand-only")

func _watch(g) -> void:
	cues.clear()
	g.sound.cue_dispatched.connect(func(id): cues.append(id))

func _frame(g) -> void:
	g._physics_process(DT)
	if g.journey.current<2:
		g._process(DT)

func _hand(g, label: String) -> void:
	var k = g.journey.kit
	var hotel: bool = g.journey.current<2
	var tool = g.tool_animation if hotel else g.tool
	_frame(g)
	t.check(not k.level("vacuum") and not k.serviced and k.power()==1 and is_equal_approx(k.cadence(),k.HAND_SECONDS),
			label+" starter kit")
	t.check(tool.fingers!=null and tool.fingers.is_visible_in_tree() and not tool.hose.is_visible_in_tree(),
			label+" visible articulated hand with vacuum hidden")
	var before: int = k.count
	var prior: int = g.journey.removed()
	_mouse(true)
	for i in 9:
		_frame(g)
	var took: int = k.count-before
	t.check(took>=1 and took<=k.HANDFUL and g.journey.removed()==prior+took,label+" one real handful")
	t.check(tool.pickup_time>0.0 and tool.pickup_time<tool.PICKUP_DURATION
			and not tool.hand.transform.is_equal_approx(tool.hand_rest)
			and tool.fingers!=null and tool.fingers.get_blend_shape_value(1)>0,
			label+" hand reaches and closes around paper")
	t.check(not tool.suction_active and is_zero_approx(tool.suction_pose)
			and not g.sound._held and not g.sound._idle.playing and not g.sound._loaded.playing,
			label+" no running motor or suction on held LMB")
	_mouse(false)
	# At the top of the lift the fingertip returns toward the player.
	# Measure its extra depth above the reach alone in camera-local metres.
	for i in 9:
		_frame(g)
	if hotel:
		var anchor: Vector3 = tool.PICKUP_FINGERTIPS
		var tip: Vector3 = tool.hand.transform * (tool.hand_rest.affine_inverse() * anchor)
		var reach := 1.0 - smoothstep(0.225, tool.PICKUP_DURATION, tool.pickup_time)
		var lift: float = tip.z - anchor.z - tool.pickup_offset.z * reach
		var expected := 0.1394 if g.ledger.settings.low_graphics else 0.205
		t.check(absf(lift - expected) < 0.009, label+" preset lift after release")
	for i in 41:
		_frame(g)
	t.check(cues.count(&"paper")==1 and not cues.any(func(id): return str(id).begins_with("vac_")),
			label+" one hand rustle without start, intake or release "+str(cues))
	t.check(tool.hand.transform.is_equal_approx(tool.hand_rest) and k.count==before+took,
			label+" release settles with no extra pickup")

func _equipped(g, label: String) -> void:
	t.check(g.sound._machine == 0 and g.sound._drive == g.sound.DRIVE[0] and g.sound._speed == 1.0,
			label + " uses the stock pressure profile")
	var tool = g.tool_animation if g.journey.current<2 else g.tool
	_frame(g)
	t.check(g.journey.kit.level("vacuum")==1 and not g.journey.kit.level("motor") and not g.journey.kit.serviced
			and tool.hose.is_visible_in_tree() and (tool.fingers==null or not tool.fingers.is_visible_in_tree()),
			label+" purchased stock model replaces pickup hand")

func _route() -> bool:
	var h = current_scene
	if not _choose(h.ui,"StartButton"):
		return false
	var k = h.journey.kit
	_watch(h)
	var field = h.ledger.fields[0]
	for i in field.points.size():
		var p: Vector2 = field.points[i]
		if absf(p.x)<6 and absf(p.y)<6 and not h.venue.furniture_at(p+Vector2.DOWN*1.6,h.PLAYER_RADIUS):
			h.ledger.position = Vector3(p.x,0,p.y+1.6)
			h.ledger.pitch = -atan2(1.64,1.6)
			h.ledger.yaw = 0
			h.update_pose()
			if h.floor_aim().distance_to(p)<0.12:
				break
	h.ledger.settings.low_graphics = false
	h.apply_graphics()
	_hand(h,"Lobby Normal")
	h.ledger.settings.low_graphics = true
	h.apply_graphics()
	if not t.check(_aim_back_row(h)>=0,"second Lobby target"):
		return false
	cues.clear()
	_hand(h,"Lobby Low")
	if not _cross(h):
		return false
	# The settled fan lane supplies exposed pieces for a physical club pickup.
	h.journey.earn("remote")
	h.journey.earn("skate")
	if not t.check(h.ledger.fan_on(),"stage settled lane"):
		return false
	var target: Vector2 = h.ledger.fields[1].lane_destination(h.ledger.fields[1].pile_begin+88)
	h.ledger.position = Vector3(target.x,0,target.y+1.6)
	h.ledger.pitch = -atan2(1.64,1.6)
	h.ledger.yaw = 0
	h.update_pose()
	cues.clear()
	h.ledger.settings.low_graphics = true
	h.apply_graphics()
	_hand(h,"After Hours Low")
	h.ledger.settings.low_graphics = false
	h.apply_graphics()
	target = h.ledger.fields[1].lane_destination(h.ledger.fields[1].pile_begin+72)
	h.ledger.position = Vector3(target.x,0,target.y+1.6)
	h.update_pose()
	cues.clear()
	_hand(h,"After Hours Normal")
	if not _cross(h) or not await _arrive(HALL):
		return false
	var g = current_scene
	_watch(g)
	var cash: int = k.cash
	_tap(KEY_B)
	if not t.check(g.pages.mode=="shop" and g.pages.shop.find_child("Buy_service",true,false).is_visible_in_tree(),
			"free service available but optional"):
		return false
	_tap(KEY_B)
	t.check(g.playing and k.cash==cash and not k.serviced,"decline the free fitting")
	g.eye.position = Vector3(4,1.64+g.field.footing(Vector2(4,-2)),-2)
	g.eye.rotation = Vector3(-1.1,0,0)
	_hand(g,"Ballroom")
	_tap(KEY_B)
	if not _choose(g.pages.shop,"Buy_vacuum"):
		return false
	t.check(g.pages.mode=="shop" and k.cash==cash-108 and cues.count(&"shop_vac_buy")==1,
			"stock purchase charges exactly $108 and confirms once")
	_tap(KEY_B)
	_equipped(g,"Ballroom")
	var before: int = k.count
	var live: int = g.field.live_count
	cues.clear()
	_mouse(true)
	for i in 6:
		_frame(g)
	t.check(k.count==before+6 and g.field.live_count==live-6 and g.tool.suction_active and g.tool.suction_pose>0.0,
			"vacuum intake pulls six actual pieces")
	t.check(g.sound._held and cues.count(&"vac_idle")==1 and not cues.has(&"paper"),"motor begins after purchase")
	_mouse(false)
	_frame(g)
	t.check(not g.sound._held and not g.tool.suction_active and cues.count(&"vac_stop")==1,"release stops suction")
	_tap(KEY_ESCAPE)
	if not _choose(g.pages.menus,"OtherRoomsButton") or not _choose(g.pages.menus,"Visit0") or not await _arrive(HOTEL):
		return false
	h = current_scene
	_equipped(h,"Lobby return")
	var bag: int = k.count
	_tap(KEY_ESCAPE)
	if not _choose(h.pages.menus,"TitleButton"):
		return false
	# Replace the whole title scene to rule out reuse of the in-memory kit.
	change_scene_to_file(HOTEL)
	await scene_changed
	await process_frame
	h = current_scene
	if not _choose(h.ui,"ResumeButton"):
		return false
	_equipped(h,"cold Resume")
	return t.check(h.journey.current==0 and h.journey.kit!=k and h.journey.kit.cash==cash-108
			and h.journey.kit.count==bag and h.journey.warning.is_empty(),"paid tool, wallet and bag saved exactly once")
