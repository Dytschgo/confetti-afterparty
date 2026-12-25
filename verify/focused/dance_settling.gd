extends SceneTree
## godot --headless --audio-driver Dummy --script res://verify/focused/dance_settling.gd
const Field = preload("res://game/paper_field.gd")
const Paper = preload("res://game/paper_view.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("dance-settling")

func _initialize() -> void:
	for low in [false,true]:
		var f := Field.new()
		f.setup(1,4819)
		var v := Paper.new()
		v.setup(f,low)
		var before := f.heights.duplicate()
		var picked := f.remove(f.exposed(Field.RELIC,0.35,18,true,false),18)
		v.picked(picked,Vector2.ZERO)
		t.check(v._settling.size()>1,"skate hill responds to a pulse")
		if v._settling.is_empty():
			v.free()
			continue
		var id: int = v._settling.keys()[0]
		v.animate(0.08)
		var midway: float = v._heights[id]
		t.check(midway < before[id] and midway > v._rest_height(id),"smooth drop")
		v.picked(f.remove(PackedInt32Array([id]),1),Vector2.ZERO,{},true)
		var origin: Vector3 = v.flies.back().intake_origin
		t.check(is_equal_approx(origin.y,Paper.FLOOR_HEIGHT+midway+(id%7)*0.001),"suction starts at the falling scrap")
		v.animate(0.5)
		t.check(v._settling.is_empty() and f.heights == before and f.left == 1361,"settlement preserves simulation")
		var restored := Field.new()
		restored.setup(1,4819)
		restored.restore(f.alive.duplicate())
		var copy := Paper.new()
		copy.setup(restored,low)
		var slots := {}
		var exact := true
		for n in Field.DANCE:
			if f.alive[n]:
				slots[Vector2i(v.chunk_for[n],v.slot_for[n])] = true
				exact = exact and copy._heights.get(n,before[n]) == v._heights.get(n,before[n])
			if n >= f.pile_begin:
				exact = exact and not v._heights.has(n)
		t.check(slots.size() == f.left and exact,"one slot per live ID, reload exact and fan unchanged")
		copy.set_packed_flight_mesh(QuadMesh.new())
		t.check(copy._heights.is_empty() and copy._above.is_empty(),"packed trial remains independent")
		copy.free()
		v.free()
	t.finish(self)
