extends SceneTree
## The shortcuts that make a hall open quickly change nothing: a floor laid
## out on several cores equals one laid out cell by cell, and a model poured
## from memory equals the one on the graphics card.
const Field = preload("res://game/scale/field.gd")
const Mould = preload("res://game/scale/maps/mould.gd")
const KITS := ["res://assets/props/rebuild/ocean_moorings.glb", "res://assets/props/rebuild/neon_hall_kit.glb"]
var checks := 0
var failures := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", what)

func _initialize() -> void:
	for stage in 9:
		var quick := Field.new()
		var plain := Field.new()
		plain.parallel = false
		check(quick.setup_hall(stage,0,{},true,true) and plain.setup_hall(stage,0,{},true,true), "hall %d opens" % stage)
		check(quick.first == plain.first and quick.remaining == plain.remaining and quick.centers == plain.centers
			and quick._held == plain._held and quick.held_count == plain.held_count, "hall %d has the same piles" % stage)
	for path: String in KITS:
		var model := (load(path) as PackedScene).instantiate()
		for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			for i in part.mesh.get_surface_count():
				var straight := SurfaceTool.new()
				straight.append_from(part.mesh,i,Transform3D(Basis(Vector3.UP,0.7),Vector3.ONE))
				var poured := SurfaceTool.new()
				poured.append_from(Mould.of(part.mesh),i,Transform3D(Basis(Vector3.UP,0.7),Vector3.ONE))
				check(straight.commit_to_arrays() == poured.commit_to_arrays(), "%s is poured exactly" % part.name)
		model.free()
	await process_frame
	check(Mould._kept.is_empty(), "the moulds are let go after the frame")
	print("FOCUSED quick-open %s: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(1 if failures else 0)
