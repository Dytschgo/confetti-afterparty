extends SceneTree
## Held-back paper: counts, landing, saving in every state, and the last scraps.
const Field = preload("res://game/scale/field.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var checks := 0
var failures := 0

# Only the waiting reload repeats a recipe. Its cold reference is the initial
# build or the previous midair reload, which saves that wave as landed.
class WaitingReloads:
	var store: RefCounted
	var waiting := false
	var hits := 0

	func restore(field) -> bool:
		if not waiting or not store.restore(field):
			return false
		hits += 1
		return true

	# Field calls this before applying the save. Never publish a played floor.
	func publish(field) -> void:
		if field.released < field.waves:
			store.publish(field)

func check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", what)
	return ok

func _sum(field) -> int:
	var n := 0
	for c in field.remaining:
		n += c
	return n

func _again(field, stage: int):
	var saved: Dictionary = JSON.parse_string(JSON.stringify(field.snapshot()))
	var other = Field.new()
	check(other.setup_hall(stage,0,saved,true,true), "stage %d reloads" % stage)
	check(other.waves == field.waves and other.released == field.released
			and other.first == field.first and other.rise == field.rise and other.centers == field.centers
			and other._weight == field._weight and other.links == field.links and other.access != field.access
			and other._held.slice(field.released) == field._held.slice(field.released),
			"stage %d restores the columns and future loads after %d releases" % [stage,field.released])
	return other

func _initialize() -> void:
	var opted_in := not Fixture.arg("field-basis").is_empty()
	var reloads := WaitingReloads.new()
	reloads.store = Field.basis_store
	check((reloads.store != null) == opted_in, "only an opted-in run shares columns")
	if reloads.store:
		Field.basis_store = reloads
	for stage in [3,4,5,6,7,8]:
		var field = Field.new()
		if not check(field.setup_hall(stage,0,{},true,true), "stage %d builds" % stage):
			continue
		check(field.waves >= 1 and field.held_count > field.total/10, "stage %d holds paper back" % stage)
		check(field.live_count == field.total and _sum(field) == field.floor_left(), "stage %d counts the held paper" % stage)
		for wave in field.waves:
			for p in [Vector2(3,3),Vector2(-7,5),Vector2(8,-8),Vector2(0,0)]:
				var all := 0.0
				for w in field.waves:
					all += field.recipe.share(w,p)
				check(all <= 1.0001, "stage %d shares fit at %s" % [stage,p])
			var before: int = field.floor_left()
			reloads.waiting = true
			var back = _again(field,stage)
			reloads.waiting = false
			check(back.remaining == field.remaining and back.held_count == field.held_count, "stage %d wave %d waits after a reload" % [stage,wave])
			check(field.release_wave(), "stage %d wave %d starts" % [stage,wave])
			field.land(0.5)
			check(field.landing() and _sum(field) == field.floor_left(), "stage %d wave %d is half way" % [stage,wave])
			back = _again(field,stage)
			check(not back.landing() and back.live_count == field.live_count, "stage %d wave %d saved in the air" % [stage,wave])
			field.land(1.0)
			check(not field.landing() and back.remaining == field.remaining and back.held_count == field.held_count,
					"stage %d wave %d lands the same either way" % [stage,wave])
			check(field.floor_left() > before, "stage %d wave %d brings paper" % [stage,wave])
		check(not field.release_wave() and field.held_count == 0 and _sum(field) == field.total, "stage %d ends with everything" % stage)
		for c in field.cell_count:
			if field.remaining[c] != field.first[c+1]-field.first[c]:
				check(false, "stage %d column %d differs" % [stage,c])
				break
		var got := 0
		for i in 40:
			got += field.gather(Vector3(0,1.6,8),field.total/40+1)
		check(got == field.total and field.live_count == 0 and _sum(field) == 0, "stage %d last scraps all come in" % stage)
		var old: Dictionary = field.snapshot()
		old.erase("waves")
		var plain = Field.new()
		check(plain.setup_hall(stage,0,old,true,true) and plain.waves == 0 and plain.live_count == 0
				and plain.released == 0 and plain.held_count == 0, "stage %d opens an older save" % stage)
	Field.basis_store = reloads.store
	if reloads.store:
		print("Reused pristine columns for %d waiting reloads" % reloads.hits)
	print("FOCUSED deliveries %s: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(1 if failures else 0)
