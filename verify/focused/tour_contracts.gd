extends SceneTree
## Staged checkpoints, real room, sweep, input handler and save transactions.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
var t := Fixture.new("tour-contracts")
var folder := ""

func _initialize() -> void:
	folder = Fixture.arg("save-dir").path_join("contracts")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or Fixture.arg("save-dir").is_empty() or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	for version in [1, 2]:
		_station_and_travel(version)
		await process_frame
	_preview()
	await process_frame
	_auto_transfer()
	await process_frame
	_full_bin()
	await process_frame
	for stage in [5, 7]:
		_late_promotion(stage)
		await process_frame
	# Let the Dummy mixer release one-shot audio before tearing down the tree.
	await create_timer(0.3).timeout
	t.finish(self)

func _room(path: String) -> Game:
	var g := Game.new()
	g.origin_path = path
	g.automated = true
	root.add_child(g)
	t.check(g.ready_to_save and g.playing, "checkpoint opens straight onto the floor")
	return g

func _key(g: Game, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	g.automated = false
	g._input(event)
	g.automated = true

## Empty columns in ID order. Preserve exact first-ID spans, seed and saved layout.
func _stage(name: String, stage: int, skills: Array, version: int, furnished: bool, target := "quota") -> Game:
	var tour := Tour.new()
	tour.root = folder.path_join(name)
	tour.stage = stage
	tour.skills = skills
	tour.rank = skills[0] + skills[1] + skills[2]
	tour.medals = (1 << stage) - 1
	tour.removed = tour.quota() - 1
	tour.bin = 2001
	if target == "perfect":
		tour.removed = tour.total() - 1
	elif target == "capacity":
		tour.bin = tour.capacity() - 1
		tour.removed = tour.bin
	tour.cash = 500
	var field := Field.new()
	field.layout = version
	t.check(field.setup(tour.total(), tour.seed_value(), {}, furnished), "seed " + name)
	for c in Field.CELLS:
		field.remaining[c] = maxi(0, field.first[c+1] - maxi(field.first[c], tour.removed))
	field.live_count = tour.total() - tour.removed
	t.check(tour.save(field.snapshot()), "save " + name)
	var g := _room(tour.root)
	t.check(g.field.layout == version and g.field.first == field.first and g.field.remaining == field.remaining
		and g.station.furnished == furnished, "original ID spans, live columns and furniture preserved for " + name)
	return g

func _cross(g: Game) -> void:
	if g.tour.removed < g.tour.quota():
		g.eye.position = g.gate.position + Vector3(0, 1.64, 2)
		_key(g, KEY_E)
		t.check(g.playing and not g.gate.unlocked and g.tour.bin == 2001, "one short of quota blocks door and payout")
	else:
		t.check(g.gate.unlocked and not g.tour.can_prestige(), "ordinary exit available one short of perfect")
	var target := g.field.nearest(g.eye.position)
	g.eye.position = target + Vector3(0, 1.64, 0.10)
	# Aim at east-edge scraps from the ballroom aisle, outside the gallery.
	g.eye.position.x = minf(g.eye.position.x,9.4)
	g.eye.look_at(target)
	var count := g._sweep(false)
	t.check(count > 0 and g.gate.unlocked and g.tour.removed + g.field.live_count == g.tour.total(),
		"real sweep opens the door and conserves the contract")
	g.eye.position = g.gate.position + Vector3(0, 1.64, 2)

func _station_tread(g: Game, furnished: bool) -> void:
	var cabinet := g.station.find_child("StationCabinet",true,false) as MeshInstance3D
	if not t.check(cabinet != null and cabinet.mesh != null,"station cabinet available for tread check"):
		return
	# Forward of the rolled sill only the pad and tread reach the player.
	# Test the transformed vertices, including the actual imported scale.
	var highest := -INF
	for surface in cabinet.mesh.get_surface_count():
		var vertices: PackedVector3Array = cabinet.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for v in vertices:
			if v.z < -0.34:
				highest = maxf(highest,cabinet.to_global(v).y)
	var clear := highest > 0.065 if furnished else highest < 0.0
	t.check(is_finite(highest) and clear,"station tread above reserved floor or below legacy paper (furnished=%s, top=%.5f)" % [furnished,highest])

func _station_and_travel(version: int) -> void:
	var g := _stage("legacy-%d" % version, 1, [1, 0, 0], version, false)
	_station_tread(g,false)
	_cross(g)
	var bag := g.tour.bin
	_key(g, KEY_E)
	t.check(not g.playing and not g.tour.can_prestige(), "ordinary exit menu opens without prestige")
	g._advance(-1)
	t.check(g.tour.stage == 1 and g.tour.cash == 500 and g.tour.bin == bag, "ordinary door cannot sell paper")
	_key(g, KEY_ESCAPE)
	g.eye.position = Vector3(0, 1.64, 0)
	_key(g, KEY_E)
	_key(g, KEY_B)
	g._advance(0)
	t.check(g.playing and not g.shopping and g.tour.bin == bag and g.tour.stage == 1, "no remote service or travel")
	g.eye.position = Vector3(0, 1.64, 8)
	_key(g, KEY_E)
	_key(g, KEY_E)
	var paid := int(g.tour.removed / 1000.0) - int((g.tour.removed - bag) / 1000.0)
	t.check(g.tour.cash == 500 + paid and g.tour.bin == 0 and g.station.bag.visible, "one physical station payout")
	_key(g, KEY_B)
	t.check(g.shopping and not g.playing and g.tour.motor == 0, "B opens a preview")
	g._buy_motor()
	g._buy_motor()
	t.check(g.playing and g.tour.motor == 1 and g.tour.cash == 400 + paid, "confirmed motor debited once")
	g.tap_button = MOUSE_BUTTON_LEFT
	_key(g, KEY_ESCAPE)
	var elapsed := g.station.bag.elapsed
	g._physics_process(0.4)
	t.check(not g.playing and g.tap_button == 0 and g.station.bag.elapsed == elapsed, "pause clears pending sweep and freezes bag")
	_key(g, KEY_ESCAPE)
	t.check(g.playing and g.hud.visible, "resume restores HUD")
	g.eye.position = g.gate.position + Vector3(0, 1.64, 2)
	_key(g, KEY_E)
	g._confirm(-1)
	g._advance(-1)
	t.check(g.tour.stage == 2 and g.station.furnished and g.tour.motor == 1 and g.tour.cash == 400 + paid
		and g.tour.rank == 1 and g.tour.bin == 0, "legacy player enters furnished room with purchased motor and cash")
	_station_tread(g,true)
	var clip := g.commentator.stream
	_key(g, KEY_ESCAPE)
	t.check(g.commentator.stream_paused and not g.playing, "pause freezes the new room introduction")
	_key(g, KEY_ESCAPE)
	t.check(g.commentator.playing and not g.commentator.stream_paused and g.commentator.stream == clip, "resume keeps the same introduction")
	g.eye.position = Vector3(0, 1.64, 8)
	_key(g, KEY_B)
	t.check(g.shopping and g.commentator.playing and not g.commentator.stream_paused, "Supplies lets the introduction finish")
	g._workbench("bag")
	t.check(g.commentator.stream == clip and not g.commentator.stream_paused, "refresh preserves the playing stream")
	_key(g, KEY_B)
	var intro_path := g.origin_path
	t.check(g._checkpoint() and g.tour.removed == 0, "save before first pickup")
	g.free()
	var reopened := _room(intro_path)
	t.check(reopened.tour.introduction_started and not reopened.commentator.playing, "reopen does not replay the room introduction")
	reopened.free()

func _auto_transfer() -> void:
	var g := _stage("automatic", 2, [0, 0, 2], 2, true)
	_cross(g)
	var expected := 500 + int(g.tour.removed / 1000.0) - int((g.tour.quota()-2002) / 1000.0)
	t.check(g.tour.bin == 0 and g.tour.cash == expected and not g.station.bag.visible, "Logistics pays at quota")
	var path := g.origin_path
	g.free()
	g = _room(path)
	g.eye.position = g.gate.position + Vector3(0, 1.64, 2)
	_key(g, KEY_E)
	g._advance(-1)
	t.check(g.tour.stage == 3 and g.tour.cash == expected and g.tour.rank == 2, "no repeat credit on reopen or travel")
	g.free()

func _full_bin() -> void:
	var g := _stage("capacity", 2, [0, 0, 2], 2, true, "capacity")
	var target := g.field.nearest(Vector3(0, 1.64, 0))
	g.eye.position = target + Vector3(0, 1.64, 0.1)
	g.eye.look_at(target)
	t.check(not g._near_station() and g._sweep(false) == 1, "final bag slot limits an off-site pulse to one scrap")
	var expected := 500 + int(g.tour.capacity() / 1000.0)
	t.check(not g.gate.unlocked and g.tour.bin == 0 and g.tour.cash == expected, "Logistics transfers a full bag below quota")
	var saved := Tour.new()
	t.check(saved.restore(g.origin_path) and saved.bin == 0 and saved.cash == expected
		and saved.removed == g.tour.capacity(), "automatic payment and collection share a checkpoint")
	g.free()

func _late_promotion(stage: int) -> void:
	var g := _stage("promotion-%d" % stage, stage, [2, 2, 0], 2, true, "perfect")
	_cross(g)
	_key(g, KEY_E)
	g._confirm(2)
	var title := false
	for label in g.overlay.find_children("*", "Label", true, false):
		title = title or label.text == Tour.TITLES[stage + 1]
	t.check(title, "late prestige previews " + Tour.TITLES[stage + 1])
	g._advance(2)
	var path := g.origin_path
	g.free()
	g = _room(path)
	t.check(g.tour.stage == stage + 1 and g.tour.machine() == stage + 1 and g.tour.skills == [2, 2, 1]
		and g.tour.cash == 0 and g.tour.bin == 0 and g.tour.removed == 0 and g.field.live_count == g.tour.total(),
		"reopened promotion delivers the advertised machine and permanent skill")
	g.free()


func _preview() -> void:
	var g := _stage("preview",0,[0,0,0],2,true,"perfect")
	_cross(g)
	g.tour.motor = 4
	g.tour.upgrades.bag = 1
	_key(g, KEY_E)
	for i in 3:
		var next := g._preview_promotion(i)
		t.check(next.power()==[1812,1450,1450][i] and next.capacity()==[500000,500000,1000000][i]
			and next.cost()==100 and next.skills[i]==1, "base power and capacity after branch %d" % i)
		g._confirm(i)
		var text := ""
		for label in g.overlay.find_children("*","Label",true,false):
			text += label.text
		t.check(text.contains("2,184 → "+Game.num(next.power())) and text.contains("$500 cash") and text.contains("$3 unsold"),"show reset costs before committing")
		if i == 0:
			_key(g, KEY_ESCAPE)
		else:
			for button in g.overlay.find_children("*","Button",true,false):
				if button.text=="Back":
					button.pressed.emit()
					break
		var choices := 0
		for button in g.overlay.find_children("*","Button",true,false):
			for pair in Game.BENEFITS:
				if button.text==pair[0]:
					choices += 1
		t.check(choices==3 and not g.playing and not g.confirming and g.tour.motor==4
			and g.tour.skills==[0,0,0] and g.tour.cash==500 and g.tour.bin==2002,"cancel returns to exit choices without spending")
	g.free()
