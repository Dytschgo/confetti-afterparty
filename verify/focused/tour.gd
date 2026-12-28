extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
var checks := 0
var failed := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ",why)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].begins_with("--out=") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	var output := args[0].trim_prefix("--out=")
	var folder := output.path_join("tour-proof")
	if not Fixture.isolated_path(output) or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	var t := Tour.new()
	check(t.restore(folder),"empty save")
	for stage in 5:
		var preview := Tour.new()
		preview.stage = stage
		preview.rank = stage
		preview.removed = preview.quota()
		check(preview.prestige_target() == Tour.TOTALS[stage],"prestige rises with contract")
		check(not preview.can_prestige() and not preview.advance(0),"70% only unlocks travel")
		preview.removed = preview.total()-1
		check(not preview.advance(0),"one scrap left blocks prestige")
		check(preview.advance(-1),"ordinary exit stays available")
	var total := 0
	for stage in 6:
		var f := Field.new()
		check(t.stage == stage and t.rank == stage,"progress")
		check(f.setup(t.total(),t.seed_value()),"recipe")
		check(not t.advance(0),"early advance refused")
		check(t.power(5) == t.power() and t.power(24)==2*t.power() and t.power(100)==2*t.power(),"flow starts after six and caps at double")
		check(t.power(6)<t.power(12) and t.power(12)<t.power(18) and t.power(18)<t.power(24),"four flow steps")
		var pulses := 0
		var transfers := 0
		# Staged overhead sweeps exercise the real bounded brush and final lone scrap.
		for c in Field.CELLS:
			if f.remaining[c] == 0:
				continue
			var p := Field.center(c)
			while f.remaining[c] > 0:
				var n := f.pull(Vector3(p.x,3.1,p.y),Vector3.DOWN,mini(t.power(),t.capacity()-t.bin),t.radius())
				if n <= 0 or not t.collect(n):
					printerr("stalled ",stage," ",c)
					quit(1)
					return
				pulses += 1
				if t.bin == t.capacity():
					t.unload()
					transfers += 1
		t.unload()
		check(t.unload()==0 and t.cash==int(t.total()/1000.0),"exact payout")
		check(f.live_count==0 and t.removed == t.total() and not t.collect(1),"full clear")
		check(t.save(f.snapshot()),"checkpoint")
		var resumed := Tour.new()
		check(resumed.restore(folder) and resumed.cash==t.cash and resumed.medals==t.medals,"reload")
		var loaded := Field.new()
		check(loaded.setup(resumed.total(),resumed.seed_value(),resumed.saved_field) and loaded.live_count==0,"restore field")
		print("STAGE ",stage+1," total=",t.total()," pulses=",pulses," transfers=",transfers," base seconds=",pulses*0.1)
		total += t.removed
		if stage < 5:
			check(resumed.advance(-1) and resumed.rank==stage and resumed.cash==t.cash,"soft path")
			check(t.upgrade(),"buy")
			check(t.advance([2,2,0,1,0][stage]) and t.motor==0 and t.cash==0 and not t.advance(0),"atomic prestige")
			check(t.save({}),"rank save")
			t = Tour.new()
			check(t.restore(folder) and t.rank==stage+1 and t.stage==stage+1,"rank once")
	check(t.medals==63 and total==204000000,"all rooms")
	var broken := FileAccess.open(folder.path_join("tour-%d.save" % ((t.generation+1)%2)),FileAccess.WRITE)
	broken.store_string("interrupted")
	broken.close()
	var recovered := Tour.new()
	check(recovered.restore(folder) and recovered.removed==100000000 and recovered.rank==5,"interrupted write")
	check(recovered.new_lap() and recovered.stage==0 and recovered.rank==5 and recovered.medals==63,"new lap retains tree")
	check(not recovered.new_lap() and recovered.save({}),"no double reset")
	var lap := Tour.new()
	check(lap.restore(folder) and lap.rank==5 and lap.laps==1 and lap.seed_value()!=4819,"permanent prestige")
	check(lap.skills==[2,2,2],"full rank encore unlocks final skill")
	check(lap.collect(lap.total()) and not lap.advance(1) and not lap.advance(-1),"the exit cannot pay a full bag")
	lap.unload()
	check(lap.advance(-1),"rank cap still permits travel after station unload")
	print("TOUR ", "pass" if failed==0 else "FAIL"," checks=",checks)
	quit(0 if failed==0 else 1)
