extends "res://verify/focused/connected_detours.gd"
## Synthetic prefix, actual Ocean intake and station/overlay handlers.
## No pressure on audio or rendering. Only a new --save-dir may be used.
const PRE := 4796436
const SOLD := 4996470

func _initialize() -> void:
	t = Fixture.new("ocean-credit")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]) \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_credit_case.call_deferred()

func _credit_case() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_prefix(),"seeded Ocean, one slot before the 5M crossing"):
		t.check(await _cross_and_ship(),"one real pickup, one launch, one surplus sale and one voluntary restart")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await create_timer(0.4).timeout
	t.finish(self)

func _prefix() -> bool:
	if not _open() or not j.begin() or not _hotel() or not _floor(2,false,4) or not _floor(3,false,4):
		return false
	for id in ["bag","bag","tips"]:
		if not j.buy(id):
			return false
	# $2,400 after service, +$4M earlier sales, minus IV ($1,750), Bag I+II
	# ($260) and Tip I ($120). The fixture's prior key flags grant slots only.
	if not t.check(j.current==4 and lifetime==4001900 and j.kit.cash==4000270 and j.kit.items==WALL
			and j.kit.capacity()==600017 and j.kit.piece_value()==2,"known opening balance, two keys and skate"):
		return false
	var f := Field.new()
	cursor = 0
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true) or not _lot(f,398083):
		return false
	if j.tour.unload()!=796166 or not j.pace().record_sale(796166) or not _lot(f,600016):
		return false
	j.hotel.settings.sensitivity = 1.35
	j.hotel.settings.low_graphics = true
	return j.kit.cash==PRE and j.kit.pending()==1200032 and lifetime==4999999 and j.checkpoint(f.snapshot())

func _five(donated: int, amount: int, balance: int, label: String) -> bool:
	return t.check(j.current==4 and not j.completed and not j.can_leave() and j.removed()==998100
		and g.field.live_count==9001900 and j.milestone.lifetime==5000000
		and j.milestone.run==0 and j.kit.cash==balance and j.kit.count==amount and j.kit.pending()==2*amount
		and j.kit.carry==0 and j.donated==donated and g.ship.snapshot()==donated
		and j.ship_award==(donated==Ship.GOAL) and departures==int(j.ship_award)
		and j.pace().cash_paid==balance-4000270 and not g.save_failed,label)

func _cross_and_ship() -> bool:
	if not await _resume_venue() or not t.check(j.milestone.lifetime==4999999
			and j.kit.count==600016 and j.kit.cash==PRE and j.removed()==998099,"one short after cold Resume"):
		return false
	# Stage only the sightline. Let the real brush and one free slot select the ID.
	var aim: Vector3 = g.field.nearest(g.eye.position)
	if not aim.is_finite():
		return false
	g.eye.look_at(aim)
	var generation := j.records.generation
	var picked: int = g._sweep(false)
	# No await, tick, sync, explicit credit or checkpoint between the two observations.
	if not t.check(picked==1 and g.field.taken.size()==3 and g.field.taken[2]==1
			and j.records.generation==generation,"ordinary one-ID intake without an intermediate save") \
			or not _five(0,600017,PRE,"exact 5M inside the same tick"):
		return false
	if not g.link.checkpoint() or not await _resume_venue() or not _five(0,600017,PRE,"reconciliation and cold read do not re-credit"):
		return false
	if not await _chute(1) or not await _choose(g.pages.port,"DonateCargo"):
		return false
	var slider = g.pages.port.find_child("DonationAmount",true,false)
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	await _tap(KEY_LEFT)
	if not t.check(slider and root.gui_get_focus_owner()==slider and slider.value==499999,"one short of shipment") \
			or not await _choose(g.pages.port,"ConfirmDonation"):
		return false
	if not _five(499999,100018,PRE,"no payment for first gift") or not await _resume_venue() \
			or not _five(499999,100018,PRE,"partial ship and balance restored") or not await _chute(1):
		return false
	# The real slider caps at one. Send an intentionally oversized request to its
	# guarded gameplay receiver while still at the east counter in freight mode.
	if not await _choose(g.pages.port,"DonateCargo"):
		return false
	slider = g.pages.port.find_child("DonationAmount",true,false)
	if not t.check(slider and slider.max_value==1,"confirmation caps the final gift at one"):
		return false
	g.link.action("donate",100018)
	if not _five(500000,100017,PRE,"only one accepted, one launch, $200,034 retained") \
			or not await _resume_venue() or not _five(500000,100017,PRE,"no launch or credit replay"):
		return false
	if not await _chute(0):
		return false
	await _tap(KEY_E)
	if not _five(500000,0,SOLD,"west pays $200,034 once despite second E") or not await _resume_venue() \
			or not _five(500000,0,SOLD,"sale and lifetime survive Resume"):
		return false
	await _tap(KEY_ESCAPE)
	if not await _new_run() or not _fresh("confirmed once") \
			or not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not _fresh("cold read"):
		return false
	return t.check(current_scene.journey.ship_award and current_scene.journey.donated==0
		and departures==1,"only the lifetime award survives, no new launch or cash")
