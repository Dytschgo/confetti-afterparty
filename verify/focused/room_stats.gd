extends SceneTree
## Exercise room receipts without touching user profiles, gameplay or UI.
const Pace = preload("res://game/campaign/room_pace.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("room-stats")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	_all_rooms()
	_boundaries()
	_compression()
	_legacy()
	_corrupt()
	t.finish(self)

func _all_rooms() -> void:
	var j := Journey.new()
	t.check(j.clocks.size()==11,"all connected rooms own a pace recorder")
	for i in j.clocks.size():
		j.current = i
		var p := j.pace()
		var n := i + 1
		p.advance(n * 0.25,n)
		t.check(p.record_sale(n*7) and p.record_sale(n) and p.record_shock(n) and not p.stats_partial,
			"%s accepts receipts" % j.title(i))
	for i in j.clocks.size():
		var p := j.clocks[i]
		var n := i + 1
		var restored := Pace.new()
		var saved: Dictionary = JSON.parse_string(JSON.stringify(p.snapshot()))
		t.check(Pace.valid(saved,j.TOTALS[i],n) and restored.restore(saved)
			and restored.cash_paid==n*8 and restored.shock_uses==1 and restored.shock_times()==[n*250000]
			and not restored.stats_partial and restored.snapshot()==p.snapshot(),"isolated room %d after JSON"%i)

func _boundaries() -> void:
	var p := Pace.new()
	t.check(not p.record_shock(1) and not p.record_sale(1),"uninitialized clocks accept nothing")
	p.setup(5)
	var zero := p.snapshot()
	t.check(not p.record_sale(-1) and not p.record_sale(0) and not p.record_shock(-1)
		and not p.record_shock(0) and p.snapshot()==zero,"empty attempt or zero payment does not count")
	p.record_sale(80)
	t.check(p.cash_paid==80 and p.removed==0,"selling a carried bag credits only this room")
	p.record_shock(1)
	p.commit(1)
	p.advance(0.234567,2)
	p.record_shock(1)
	p.advance(0.765433,3)
	p.record_shock(2)
	p.commit(5)
	p.advance(70,5)
	p.record_shock(1)
	p.record_sale(30)
	t.check(p.shock_times()==[0,234567,1000000,1000000] and p.shock_uses==4
		and p.cash_paid==110 and p.snapshot().counts==[4] and p.baseline==1 and not p.stats_partial
		and p.seconds==1 and p.average()==4 and p.peak()==4,
		"between-tick, final, side job and post-clear sale preserve the room clock")
	var copy := p.shock_times()
	copy.clear()
	var saved := p.snapshot()
	saved.stats.times.clear()
	t.check(p.shock_times().size()==4,"UI and save copies cannot mutate the original")
	t.check(p.setup(50) and p.shock_times().is_empty() and not p.shock_uses and not p.cash_paid and not p.stats_partial,
		"next run resets all evidence")

func _compression() -> void:
	var p := Pace.new()
	p.setup(1000000)
	var stable := true
	var expected := {}
	for i in range(1,1025):
		p.advance(0.75,i)
		p.record_shock(1)
		var time := i * 750000
		expected[(time-1)/8000000] = time
		if i==128:
			t.check(p.shock_times().size()==128,"every timestamp retained through 128 uses")
		if i==129:
			t.check(p.shock_times().slice(0,4)==[750000,1500000,3000000,3750000],"full buckets retain their latest actual timestamp including exact edges")
		if i%31==0:
			var saved := p.snapshot()
			var copy := Pace.new()
			if not copy.restore(JSON.parse_string(JSON.stringify(saved))) or copy.snapshot()!=saved or copy.shock_times().size()>128:
				stable = false
				break
			p = copy
	t.check(stable and p.shock_uses==1024 and p.shock_times()==expected.values()
		and p.shock_times().size()==96 and p.removed==1024,"1024 real observations survive JSON and repeated bin merges")
	p.advance(86400,1024)
	t.check(p.shock_times()==[768000000] and p.shock_uses==1024 and Pace.valid(p.snapshot()),
		"idle bin doubling preserves latest observed stamp, never invents one")
	p.record_shock(1)
	t.check(p.shock_times()==[768000000,87168000000] and p.shock_uses==1025,"late cast remains visible")

func _legacy() -> void:
	var p := Pace.new()
	var old := {"version":1,"total":100,"removed":50,"baseline":20,"usec":1700000,"counts":[12,18]}
	t.check(p.restore(old) and p.stats_partial and not p.cash_paid and not p.shock_uses and p.shock_times().is_empty()
		and p.snapshot().counts==old.counts,"six-key legacy snapshot supplies no invented receipts")
	p.record_sale(14)
	p.record_shock(1)
	p.commit(51)
	var copy := Pace.new()
	t.check(copy.restore(p.snapshot()) and copy.cash_paid==14 and copy.shock_times()==[1700000]
		and copy.stats_partial,"old floor counts only subsequent events and remembers incomplete history")
	p.setup(100,40)
	t.check(p.stats_partial and p.shock_uses==0 and p.cash_paid==0,"untimed split-save imported pickups remain unknown")

func _corrupt() -> void:
	var p := Pace.new()
	p.setup(10)
	p.advance(1.25,7)
	p.record_sale(100)
	p.record_shock(7)
	var saved := p.snapshot()
	var rejected := true
	for patch in [{"paid":false},{"paid":-1},{"paid":0.1},{"paid":Pace.MAX_SAFE+1},{"uses":-1},{"uses":1.1},
			{"uses":false},{"uses":0},{"uses":2},{"partial":1},{"extra":true},{"times":null},{"times":[1.2]},
			{"times":[false]},{"times":[-1]},{"times":[1250001]},{"uses":2,"times":[2,1]},
			{"uses":129,"times":[]},{"uses":130,"times":[1,2]},{"uses":129,"times":range(129)}]:
		var bad := saved.duplicate(true)
		bad.stats.merge(patch,true)
		if p.restore(bad) or p.snapshot()!=saved:
			rejected = false
	t.check(rejected and not p.restore(saved.merged({"stats":null},true)) and p.snapshot()==saved,
		"reject corrupted receipts, inconsistent samples and out-of-range clocks atomically")
	t.check(p.record_sale(Pace.MAX_SAFE-100) and not p.record_sale(1) and p.cash_paid==Pace.MAX_SAFE,
		"overflow cannot corrupt a future save")
