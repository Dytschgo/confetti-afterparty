extends "res://verify/focused/uniform_sales.gd"
## Preserve a 1,800-piece lot through service, Tip Jar, a door and a cold
## Lobby return. Staged ID lots, ordinary E/B and menu actions.
func _fixture_name() -> String:
	return "partial-service"

func _route_sales() -> bool:
	if not _hotel_earnings() or not await _resume(HOTEL_SCENE) or not await _door(true):
		return false
	if not _add(1800) or not g.link.checkpoint() or not await _resume(VENUE_SCENE):
		return false
	t.check(j.kit.cash==392 and j.kit.service_refund()==608 and j.kit.count==1800 and j.kit.pending()==1800
			and j.kit.capacity()==1815 and j.kit.power()==110,"before service after Resume")
	if not await _shop("service",-608):
		return false
	t.check(j.kit.count==1800 and j.kit.pending()==1800 and j.kit.power()==650 and j.kit.capacity()==150015
			and j.kit.cash==1000 and j.kit.serviced and j.kit.service_refund()==0,"service preserves the unsold lot and only repays bought tiers")
	if not await _resume(VENUE_SCENE):
		return false
	t.check(not j.kit.claim_service(true) and j.kit.cash==1000 and j.kit.pending()==1800
			and j.kit.count==1800 and g.field.live_count==998200,"cold checkpoint never duplicates the credit")
	if not await _shop("tips",120) or not await _door(false) or not await _resume(HOTEL_SCENE):
		return false
	t.check(j.kit.cash==880 and j.kit.pending()==3600 and j.kit.count==1800 and j.kit.serviced
			and j.kit.capacity()==150015 and j.kit.power()==650,"repriced lot on cold Lobby return")
	var station: Vector2 = g.venue.station()
	j.hotel.position = Vector3(station.x,0,station.y-1.0)
	g.update_pose()
	await _tap(KEY_E)
	if not t.check(j.hotel.unload_elapsed>=0 and j.kit.cash==880,"no instant payment in Lobby"):
		return false
	for frame in 180:
		g._physics_process(1.0/60.0)
	g.checkpoint()
	if not await _resume(HOTEL_SCENE):
		return false
	return t.check(j.kit.cash==4480 and not j.kit.count and not j.kit.pending() and not j.kit.claim_service(true)
			and not j.hotel.begin_unload() and j.milestone.lifetime==3700,"one sale and one refund, distinct from lifetime")
