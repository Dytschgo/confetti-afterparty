extends "res://verify/focused/boost_continuity.gd"
## Exercise the live shop in both hosts. Staged hotel clears, earned equipment
## from a test wallet, and forced flow streaks. The Q input itself is real.
const Ink = preload("res://ui/ui_theme.gd")

func _initialize() -> void:
	super._initialize()
	t = Fixture.new("shot-quote")

func _quote(g, cap: int, next: int, free: int, active: bool) -> bool:
	_tap(KEY_B)
	if not t.check(g.pages.mode=="shop","Supplies opens") or not _choose(g.pages.shop,"AbilitiesTab"):
		return false
	var shop = g.pages.shop
	shop.find_child("Buy_shock",true,false).grab_focus()
	var details: String = shop.fact("shock").detail
	var note: String = shop._note.text
	t.check(details.begins_with(Ink.count(cap)+" › "+Ink.count(next)+" pieces"),"live tier comparison "+details)
	t.check((note=="Your bag has room for %s of it"%Ink.count(free))==(free<next),"a nearly full bag is named: "+note)
	t.check(note.contains("boost")==(active and free>=next),"active effects are named: "+note)
	_tap(KEY_B)
	return g.pages.mode.is_empty()

func _route() -> bool:
	var h = current_scene
	if not _choose(h.ui,"StartButton"):
		return false
	var j=h.journey
	var k=j.kit
	k.cash=10000
	for id in ["vacuum","motor","motor","motor","shock","overdrive","empty"]:
		if not t.check(k.buy(id),"buy "+id):
			return false
	if not _quote(h,7800,10400,k.capacity(),false):
		return false
	if not _cross(h) or not _cross(h) or not await _arrive(HALL):
		return false
	var g=current_scene
	if not _quote(g,7800,10400,k.capacity(),false):
		return false
	var first := Vector2(-3,-3)
	g.eye.position=Vector3(first.x,1.64+g.field.footing(first),first.y)
	g.eye.rotation=Vector3(-1.1,0,0)
	_tap(KEY_C)
	k.belt.grant_shock()
	g.chain=24
	g.grace=1.2
	if not _quote(g,15600,20800,k.capacity(),true):
		return false
	var live: int=g.field.live_count
	_tap(KEY_Q)
	t.check(g.cast.requested==15600 and g.cast.taken==15600 and live-g.field.live_count==15600 and k.count==15600,
		"full chain and Overdrive use the quoted independent Q at the actual scene")
	for i in 100:
		g._physics_process(DT)
	if not _quote(g,7800,10400,k.capacity()-k.count,false):
		return false
	t.check(k.shock_power({"chain":12,"coach":true})==14625 and k.shock_power({"wind":true})==11700
		and k.shock_power({"rollers":true})==23400 and k.shock_power({"chain":24,"rollers":true})==46800,
		"coach, wind and seated roller base cases")
	j.earn("lens")
	t.check(is_equal_approx(k.shock_reach(1.0),5.95) and is_equal_approx(g._shock_radius(),4.95),"lens stacks with seals")
	# A synthetic mixed bag leaves room for less than one ordinary pulse.
	if not t.check(k.deposit(k.capacity()-k.count-77),"leave 77 free") or not _quote(g,7800,10400,77,false):
		return false
	k.belt.grant_shock()
	g.eye.position=Vector3(4,1.64+g.field.footing(Vector2(4,-2)),-2)
	_tap(KEY_Q)
	t.check(g.cast.taken==77 and k.count==k.capacity(),"space-limited shot takes exactly 77")
	return true
