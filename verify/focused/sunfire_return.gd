extends "res://verify/focused/connected_effects.gd"
## The inherited guard requires a fresh absolute save directory and headless Dummy.
## Stage the earned stamp, wallet, kit and Lobby clear. Use real hotel shop events
## for the purchase, cold Resume for persistence and the normal travel transaction.
const Tour = preload("res://game/scale/tour.gd")
const MAIN := "res://main.tscn"

func _run() -> void:
	t = Fixture.new("sunfire-return")
	for low in [false,true]:
		for room in [0,1]:
			if not t.check(await _case(room,low),"hotel %d, low=%s" % [room,low]):
				break
	if current_scene:
		current_scene.process_mode = Node.PROCESS_MODE_DISABLED
		for player: AudioStreamPlayer in current_scene.find_children("*","AudioStreamPlayer",true,false):
			player.stop()
		current_scene.queue_free()
	await process_frame
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)

func _load_title() -> void:
	change_scene_to_file(MAIN)
	await scene_changed
	await process_frame

func _case(room: int, low: bool) -> bool:
	await _load_title()
	if not _choose(current_scene.ui,"StartButton"):
		return false
	if current_scene.mode == "confirm_new":
		if not _choose(current_scene.ui,"ConfirmButton"):
			return false
		await scene_changed
		await process_frame
	var h = current_scene
	var j = h.journey
	var k = j.kit
	h.ledger.settings.low_graphics = low
	h.apply_graphics()
	k.cash = 100000
	if not k.buy("vacuum"):
		return false
	for i in 4:
		if not k.buy("shock"):
			return false
	j.tour.temper = Tour.Temper.STAMPED
	if not _cross(h):
		return false
	if room == 0:
		h._travel(0)
	h.checkpoint()
	var balance: int = k.cash
	await _load_title()
	h = current_scene
	if not _choose(h.ui,"ResumeButton"):
		return false
	j = h.journey
	if not t.check(j.current == room and j.tour.temper == Tour.Temper.STAMPED and j.kit.cash == balance
			and h.ledger.settings.low_graphics == low,"cold Resume restores earned, unpaid offer"):
		return false
	_tap(KEY_B)
	var shop = h.pages.shop
	if not _choose(shop,"AbilitiesTab"):
		return false
	var offer := shop.find_child("Buy_temper",true,false) as Button
	if not t.check(offer and shop.fact("temper").status == "Ready" and offer.get_node("Price").text == "$12,000",
			"offer shows exact price and affordability") or not _choose(shop,"Buy_temper"):
		return false
	var paid := balance - 12000
	if not t.check(j.kit.cash == paid and j.tour.tempered() and h.pages.mode=="shop" and not h.dirty
			and offer.get_node("Price").text=="Owned" and root.gui_get_focus_owner()==offer,
			"fitted once and refreshed without losing focus"):
		return false
	var generation: int = j.records.generation
	if not _choose(shop,"Buy_temper") or not t.check(j.kit.cash == paid and generation == j.records.generation,
			"duplicate activation denied without debit or another checkpoint"):
		return false
	# Force a disk read before another action can mask a missing purchase checkpoint.
	await _load_title()
	h = current_scene
	if not _choose(h.ui,"ResumeButton"):
		return false
	j = h.journey
	if not t.check(j.current == room and j.tour.tempered() and j.kit.cash == paid and j.warning.is_empty(),
			"purchase checkpoint reloads the exact balance and finish"):
		return false
	h._travel(1-room)
	if not t.check(j.current == 1-room and j.tour.tempered() and j.kit.cash == paid,
			"travel retains Sunfire and wallet"):
		return false
	_tap(KEY_B)
	return _choose(h.pages.shop,"AbilitiesTab") and _choose(h.pages.shop,"Buy_temper") \
			and t.check(j.kit.cash == paid and h.pages.shop.find_child("Buy_temper",true,false).get_node("Price").text=="Owned",
				"destination shop also refuses a second payment")
