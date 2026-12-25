extends SceneTree
## The shortcuts that keep frames short give the same answers as the plain way:
## wall queries, saved columns and the deliveries' surveys.
const Field = preload("res://game/scale/field.gd")
const Orbital = preload("res://game/scale/deliveries/orbital_show.gd")
const Foundry = preload("res://game/scale/deliveries/foundry_show.gd")
var checks := 0
var failures := 0


func check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", what)
	return ok


func _initialize() -> void:
	for stage in [1,4,6,8]:
		var field := Field.new()
		if not check(field.setup_hall(stage,0,{},true,true), "stage %d builds" % stage):
			continue
		_walls(field,stage)
		_columns(field,"stage %d at rest" % stage)
		if field.waves:
			var lying: int = field.floor_left()
			if stage == 6:
				check(Foundry.survey(field) == lying, "the Foundry counts what lies there")
			if stage == 4:
				var found: Array = Orbital.survey(field)
				var held := 0
				for wave in field.waves:
					for n: int in field._held[wave]:
						held += n
				var ringed := 0
				for n: int in found[1]:
					ringed += n
				check(found[0].size() == 4 and absi(ringed-held) <= field.cell_count and ringed > 0, "the Orbital rings hold the coming paper")
			field.release_wave()
			field.land(0.4)
			check(field.landing(), "stage %d has paper in the air" % stage)
			_columns(field,"stage %d while a load lands" % stage)
			_columns(field,"stage %d saved again" % stage)
	print("FOCUSED speed_same %s: %d checks, %d failures" % ["PASS" if not failures else "FAIL", checks, failures])
	quit(1 if failures else 0)


# The same question with and without the short list of obstacles.
func _walls(field: Field, stage: int) -> void:
	var area = field.floor_area
	var chance := RandomNumberGenerator.new()
	chance.seed = 40+stage
	var wrong := 0
	var near := 0
	for spot in 40:
		var at: Vector2 = field.centers[chance.randi_range(0,field.cell_count-1)]
		var region := Rect2(at,Vector2.ZERO).grow(chance.randf_range(1.0,6.0))
		for i in 60:
			var a := at+Vector2(chance.randf_range(-8,8),chance.randf_range(-8,8))
			var ask := Rect2(a,Vector2(chance.randf_range(-2,2),chance.randf_range(-2,2))).abs()
			area._region = Rect2()
			var plain: bool = area.near_obstacle(ask)
			area.focus(region)
			wrong += int(area.near_obstacle(ask) != plain)
			near += int(plain)
	check(wrong == 0 and near > 0, "stage %d: %d of 2400 wall queries differ (%d near a wall)" % [stage,wrong,near])


func _columns(field: Field, what: String) -> void:
	var before := field.remaining.duplicate()
	var plain := PackedByteArray()
	plain.resize(field.cell_count*2)
	for c in field.cell_count:
		plain.encode_u16(c*2,field.remaining[c])
	for i in range(field._landing_at,field._landing.size()):
		var c := field._landing[i]
		plain.encode_u16(c*2,field.remaining[c]+field._held[field.released-1][c])
	check(field.snapshot().columns == Marshalls.raw_to_base64(plain), what+": the saved columns are the same bytes")
	check(field.remaining == before, what+": saving leaves the floor alone")
