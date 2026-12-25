extends "res://verify/focused/journey_cycles.gd"
## Staged column lots via the original cycle proof.
## No guest-key cash pickups. No sale value on side repairs or donations.
## Buy Tip IV only after Sunrise on each full cycle. No free levels.
const Paint = preload("res://ui/ui_theme.gd")
const EDGE := 2147483647
# Run 0 restarts partway through Ocean, retaining keys 101 and 102.
# On run 1 the Winter key opens V. The other drives are paid on their
# own floors. Later runs inherit every key, so XI is paid in Sunrise.
# Expected cash includes $500 in hotel bonuses, Tip IV after Sunrise,
# $0 for the 500,000-piece shipment and each actual fitting at list price.
const FIRST_DRIVES := [5,5,6,7,8,9,10,11,11]
const EXPECTED := [
	[1489140,23989140,95231140,320213140,770177140,1520125140,1820057140,2344970640,3094970640],
	[1721590,31721590,126721590,426721590,1026721590,2026721590,2426721590,3126721590,4126721590]]
var seen_crossings := 0
var held_above := 0

func _initialize() -> void:
	t = Fixture.new("wallet-cycles")
	var folder := Fixture.arg("save-dir")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not folder.is_absolute_path() or DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(folder):
		ship.free()
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	path = t.work_dir("cycles")
	ship.launched.connect(func(): launches+=1)
	var ok := _route()
	ship.free()
	t.check(ok and seen_billion and lifetime==5000000+6*FULL and j.milestone.run==7 and seen_crossings==6 and held_above>0,"six signed-wallet crossings and one signed lifetime crossing")
	t.finish(self)

func _route() -> bool:
	if not super() or lifetime!=5000000+3*FULL or j.milestone.run!=4:
		return false
	for cycle in range(4,7):
		if not _hotel():
			return false
		for room in range(2,11):
			if not _floor(room,false):
				return false
		if not t.check(j.completed and lifetime==5000000+cycle*FULL,"later run counts once"):
			return false
		if not _restart(cycle,[]):
			return false
	return t.check(Paint.count(j.milestone.lifetime)=="2,489,045,960","exact lifetime formatter after 6 complete cycles")

func _floor(room: int, partial: bool, motor_cap := 11) -> bool:
	var cycle := j.milestone.run
	if not super(room,partial,motor_cap):
		return false
	if not cycle:
		return true
	if room==2:
		for cost in [120,240,520,7680]:
			if j.kit.price("tips")!=cost or not j.kit.buy("tips"):
				return false
		if not j.checkpoint():
			return false
	var planned: int = EXPECTED[mini(cycle,2)-1][room-2]
	var tier: int = FIRST_DRIVES[room-2] if cycle==1 else 11
	if not t.check(j.kit.level("motor")==tier and j.kit.cash==planned,
			"cycle %d room %d expected motor %d cash %d, held motor %d cash %d"%[cycle,room,tier,planned,j.kit.level("motor"),j.kit.cash]):
		return false
	var seq := j.records.generation
	if not t.check(j.kit.cash==planned and not j.kit.carry and _open() and j.records.generation==seq and j.kit.level("motor")==tier and j.kit.cash==planned and j.hotel.cash==planned and j.tour.cash==planned and not j.kit.pending() and not j.tour.unload(),"exact latest paid slot cycle %d room %d wallet %d"%[cycle,room,planned]):
		return false
	if room==10:
		var text := "$3,094,970,640" if cycle==1 else "$4,126,721,590"
		return t.check(Paint.money(j.kit.cash)==text,"shop/HUD money formatter "+text)
	return true

func _lot(f: Field, n: int) -> bool:
	var cash := j.kit.cash
	var carry := j.kit.carry
	var cycle := j.milestone.run
	if not super(f,n):
		return false
	if not cycle or j.current<8:
		return true
	var quote := (carry+n*(7500000 if cycle==1 else 10000000))/1000000
	if not t.check(j.kit.pending()==quote and j.hotel.pending==quote and j.tour.pending_cash()==quote,"same independent whole-dollar quote across APIs"):
		return false
	var crosses := cash<=EDGE and cash+quote>EDGE
	if crosses or (cash>EDGE and held_above==0):
		if crosses:
			seen_crossings+=1
		else:
			held_above+=1
		if not j.checkpoint(f.snapshot()):
			return false
		var seq := j.records.generation
		return t.check(_open() and seq==j.records.generation and j.kit.cash==cash and j.kit.carry==carry and j.kit.count==n and j.kit.pending()==quote,"latest unemptied lot over 32-bit edge, cycle %d"%cycle)
	return true
