extends "res://verify/focused/uniform_sales.gd"
## Stage a real split Tour save one floor past Winter with no medal for
## Winter. Its one-shot reward cannot be verified and must not replay.
const OldTour = preload("res://game/scale/tour.gd")

func _fixture_name() -> String:
	return "migrated-q"

func _route_sales() -> bool:
	var old := OldTour.new()
	old.root = path.path_join("grand-tour-v1")
	old.stage = 2
	old.medals = 1
	old.upgrades.shock = 1 if low else 0
	if not old.save({}):
		return false
	var c := Campaign.new()
	c.open(path,true)
	var h := Ledger.new()
	if not h.setup(4819,c.hotel_path):
		return false
	c.check_hotel(h)
	j = Journey.new()
	if not t.check(j.open(c,h) and j.current==4 and j.imported and j.kit.belt.garden_claimed
			and not j.rooms.has("3"),"Ocean split import protects unknown previous Winter reward"):
		return false
	j.hotel.settings.low_graphics = low
	lifetime = j.milestone.lifetime
	if not j.travel(3) or not await _resume(VENUE_SCENE):
		return false
	var pass_node = g.garden_pass
	var stop: Vector2 = pass_node.STOPS[0]
	g.eye.position = Vector3(stop.x,1.64,stop.y+0.8)
	g.eye.rotation = Vector3.ZERO
	g._update_hud()
	if not t.check(g.link.prompt().begins_with("E  Ride") and j.kit.level("shock")==int(low),"Winter ride prompt and imported tier"):
		return false
	var before: Dictionary = j.kit.belt.snapshot()
	await _tap(KEY_E)
	t.check(pass_node.discovered and Vector2(g.eye.position.x,g.eye.position.z).distance_to(pass_node.LANDINGS[1])<0.01,
			"first current-run crossing still rides")
	t.check(before==j.kit.belt.snapshot() and not before.reserved and before.charge==0,"no replayed Q or pending grant")
	t.check(not "charg" in g.notice.to_lower(),"no false saved or paid charge notice, got "+g.notice)
	if not await _resume(VENUE_SCENE):
		return false
	return t.check(g.garden_pass.discovered and before==j.kit.belt.snapshot(),"cold Resume preserves just the crossing")
