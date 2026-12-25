extends SceneTree
## A save made before a hall was rearranged still opens with every piece.
const Field = preload("res://game/scale/field.gd")
var checks := 0
var failures := 0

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

func _initialize() -> void:
	_other_layout()
	print("FOCUSED layout-change %s: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(1 if failures else 0)

## A save from a hall that has been rearranged since. Shift its columns by
## some rows, which no real layout matches, at several stages of cleaning.
func _other_layout() -> void:
	for stage in [4,8]:
		for left in [1.0,0.5,0.02]:
			for waits in [true,false]:
				var field = Field.new()
				field.setup_hall(stage,0,{},true,true)
				if not waits:
					field.land_all()
				field.gather(Vector3(0,1.6,8),int(field.floor_left()*(1.0-left)))
				var saved: Dictionary = field.snapshot()
				var raw := Marshalls.base64_to_raw(saved.columns)
				var cut: int = 2*3*field.cols
				saved.columns = Marshalls.raw_to_base64(raw.slice(cut)+raw.slice(0,cut))
				if not waits:
					saved.erase("waves")
				var other = Field.new()
				var what := "stage %d with %d%% left, %s" % [stage,int(left*100),"deliveries waiting" if waits else "older save"]
				if not check(other.setup_hall(stage,0,saved,true,true), what+" opens in another layout"):
					continue
				check(other.live_count == field.live_count and _sum(other) == other.floor_left(), what+" keeps every piece")
				check(other.held_count == field.held_count, what+" keeps its deliveries")
				var fits := true
				for c in other.cell_count:
					fits = fits and other.remaining[c] >= 0 and other.remaining[c] <= other.first[c+1]-other.first[c]
				check(fits, what+" stays inside the piles")
				var short := saved.duplicate()
				short.erase("waves")
				short.live = int(saved.live)+1
				check(not Field.new().setup_hall(stage,0,short,true,true), what+" is refused if the count is wrong")
