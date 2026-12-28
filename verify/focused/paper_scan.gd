extends SceneTree

const Fixture = preload("res://verify/focused/fixture.gd")
const Scan = preload("res://game/campaign/paper_scan.gd")
const Tour = preload("res://game/scale/tour.gd")

# Dummy has no instance-buffer readback. Capture the exact world positions
# sent to the real MultiMesh, including refreshes that follow a pickup.
class Probe extends Scan:
	var positions := PackedVector3Array()
	var kinds := PackedInt32Array()

	func _mark(at: Vector3) -> void:
		if _count == 0:
			positions.clear()
			kinds.clear()
		positions.append(at)
		kinds.append(_kind)
		super(at)

var t := Fixture.new("paper-scan")
var scan := Probe.new()

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.position = Vector3(2,1.5,6)
	eye.rotation = Vector3(-0.3,1.6,0)
	var pose := eye.global_transform
	root.add_child(scan)
	var batch := scan.multimesh
	t.check(not scan.visible and batch.visible_instance_count == 0,"inactive until triggered")
	_equipment(eye)
	_diamonds()
	_hotel()
	_terrain()
	_venues()
	t.check(eye.global_transform == pose,"no camera motion")
	t.check(scan.multimesh == batch and batch.instance_count == Scan.CAPACITY and scan.get_child_count() == 0,
		"all rooms and rescans share one bounded batch")
	scan.free()
	eye.free()
	t.finish(self)

# Sample actual authored geometry, including the moving head and upgraded
# intake. An opaque surface nearer than both layers wins the depth test.
func _depth(eye: Camera3D, rig: Node3D) -> float:
	var far := 0.0
	for m: MeshInstance3D in rig.find_children("*","MeshInstance3D",true,false):
		if not m.mesh or not m.is_visible_in_tree():
			continue
		var local := eye.global_transform.affine_inverse()*m.global_transform
		far = maxf(far,-(local*m.get_aabb()).position.z)
	return far

func _equipment(eye: Camera3D) -> void:
	var hand := preload("res://assets/props/crew-pickup.glb").instantiate() as Node3D
	var anchor := Node3D.new()
	var body := preload("res://assets/props/lobby-vac-equipped.glb").instantiate() as Node3D
	var art := preload("res://game/scale/boost_art.gd").new()
	eye.add_child(hand)
	eye.add_child(anchor)
	anchor.add_child(body)
	body.position = Vector3(0.45,-0.64,-1.04)
	body.rotation = Vector3(-0.13,0.35,-0.10)
	body.scale = Vector3.ONE*0.74
	body.add_child(preload("res://assets/props/vacuum-grip.glb").instantiate())
	var head := body.get_node("Nozzle") as Node3D
	var tool := preload("res://game/tool_animation.gd").new(hand,anchor,body.transform*head.position,body)
	anchor.add_child(art)
	art.setup(body)
	var depth := _depth(eye,hand)
	tool.pickup(Vector3(0.0,-0.5,-1.5))
	for tick in 27:
		tool.animate_pickup(1.0/60.0,0.0)
		depth = maxf(depth,_depth(eye,hand))
	t.check(depth>0.9 and depth<Scan.HOTEL_DEPTH,"pickup hand before both marker layers (%.3f m)"%depth)
	for low in [false,true]:
		var far := 0.0
		for drive in 9:
			art.configure(drive,4,[2,2,2],drive==7,low)
			tool.reset(0.0)
			tool.equip_vacuum()
			for tick in 80:
				tool.set_suction_active(tick>=30 and tick<60)
				tool.animate_sweep(1.0/60.0,0.0,5.0 if tick<45 else -5.0,low,1.0 if tick==37 else 0.0)
				if tick%4==0 or tick==37:
					far = maxf(far,_depth(eye,anchor))
		t.check(far>1.0 and far<Scan.HOTEL_DEPTH and far*0.23<Scan.TOUR_DEPTH,
			"both vacuum rigs before both diamond layers, low=%s, depth %.3f m"%[low,far])
		var cab := preload("res://game/scale/collector_cockpit.gd").new()
		eye.add_child(cab)
		cab.setup(low)
		var cab_depth := _depth(eye,cab)
		t.check(cab_depth>0.3 and cab_depth<Scan.TOUR_DEPTH,"cab before marks, low=%s, depth %.3f m"%[low,cab_depth])
		cab.free()
	anchor.free()
	hand.free()

func _diamonds() -> void:
	var mesh := scan.multimesh.mesh
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var paired: bool = vertices.size()==8 and arrays[Mesh.ARRAY_INDEX].size()==12
	for i in 4:
		paired = paired and vertices[i].z==1.0 and vertices[i+4].z==0.0 and vertices[i]-vertices[i+4]==Vector3.BACK
	t.check(paired and mesh.get_surface_count()==1 and mesh.surface_get_material(0)==scan._ink,
			"corner and face layers align in one surface")
	t.check(not "depth_test_disabled" in Scan.INK and "depth_draw_never" in Scan.INK and not "hint_depth_texture" in Scan.INK,
			"opaque gear clips both layers without a depth texture or depth writes")


func _hotel() -> void:
	var lobby := Scan.Papers.new()
	lobby.setup(0,4819)
	t.check(scan.scan_hotel(lobby) == lobby.left,"one diamond per live lobby scrap")
	lobby.remove(PackedInt32Array(range(1,lobby.left-1)),lobby.left)
	scan.advance(0.016)
	t.check(scan.multimesh.visible_instance_count == 2 and _at(0,lobby.points[0]) and _at(1,lobby.points[-1]),
		"both distant survivors remain marked on the next frame")
	lobby.remove(PackedInt32Array([0,lobby.points.size()-1]),2)
	scan.advance(0.016)
	t.check(not scan.visible and scan.multimesh.visible_instance_count == 0,"last pickup clears the batch")

	var dance := Scan.Papers.new()
	dance.setup(1,6078)
	var view := Scan.PaperView.new()
	view.setup(dance,true)
	t.check(scan.scan_hotel(dance,null,true,view) == dance.left,"Low includes the entire dance floor")
	t.check(scan._ink.get_shader_parameter("equipment_depth")==Scan.HOTEL_DEPTH and scan._ink.get_shader_parameter("reduced"),"hotel depth guard and steady Low")
	t.check(scan.kinds.count(0) == dance.left and scan.multimesh.use_custom_data,"base Find uses plain markers")
	t.check(scan.scan_hotel(dance,null,true,view,1) == dance.left and scan.kinds.has(1) and not scan.kinds.has(2),
			"Enhanced Find calls out dense real hotel piles")
	var id: int = view._heights.keys()[0]
	var base := float(view._heights[id])
	var support: int = view._supports[id][0]
	view.picked(dance.remove(PackedInt32Array([support]),1),Vector2.ZERO)
	scan.advance(0.016)
	view._settle(0.5)
	scan.advance(0.5)
	var y := scan.positions[id-int(support < id)].y
	t.check(view._heights[id] < base and is_equal_approx(y,Scan.PaperView.FLOOR_HEIGHT+view._heights[id]+(id%7)*0.001),
		"diamond follows the rendered hill after a supporting scrap leaves")
	view.gust()
	scan.advance(0.016)
	t.check(scan.multimesh.visible_instance_count == dance.left-dance.live_pile,"no ghost pile during the fan flight")
	dance.move_pile()
	view.settle_pile()
	scan.advance(0.016)
	t.check(scan.multimesh.visible_instance_count == dance.left and _at(-1,dance.points[-1]),"markers move to the settled runway")
	scan.clear()
	view.free()

func _at(i: int, point: Vector2) -> bool:
	var pos := scan.positions[i]
	return Vector2(pos.x,pos.z).is_equal_approx(point)

func _terrain() -> void:
	var dance := Scan.Papers.new()
	dance.setup(1,4819)
	var bank := Scan.Bank.new()
	if not t.check(bank.setup(dance,4819),"hotel bank fixture"):
		return
	var floor_count := dance.left-bank.live_count
	t.check(scan.scan_hotel(dance,bank) == floor_count+Scan.Bank.TILES_WIDE**2,
		"legacy bank crests replace donor locations exactly once")
	t.check(is_equal_approx(scan.positions[floor_count].y,bank.height(Vector2i.ZERO)),"legacy crest follows bank height")
	var pile := Scan.Packed.new()
	if not t.check(pile.setup(4819,50000,Scan.Packed.CAMPAIGN_RECIPE_VERSION),"packed hotel fixture"):
		return
	var loose := 0
	for point in dance.points:
		if pile.height_at(point) <= Scan.Packed.WALK_HEIGHT:
			loose += 1
	var count := scan.scan_hotel(dance,pile,true)
	var ok := count > loose and count <= Scan.CAPACITY
	for i in count:
		var pos := scan.positions[i]
		var top := pile.height_at(Vector2(pos.x,pos.z))
		ok = ok and (top <= Scan.Packed.WALK_HEIGHT if i < loose else top > 0 and is_equal_approx(pos.y,top))
	t.check(ok,"packed columns mark real crests and suppress the buried floor")

func _venues() -> void:
	var tour := Tour.new()
	for stage in Tour.TOTALS.size():
		tour.stage = stage
		var field := Scan.Field.new()
		if not t.check(field.setup(tour.total(),tour.seed_value(),{},true,true),Tour.NAMES[stage]):
			return
		var before := field.remaining.duplicate()
		var expected := {}
		var centers := field.centers
		for c in before.size():
			if before[c]:
				expected[Vector2i((centers[c]/Scan.PATCH).floor())] = true
		var count := scan.scan_field(field,stage%2 == 0)
		t.check(scan._ink.get_shader_parameter("equipment_depth")==Scan.TOUR_DEPTH and scan._ink.get_shader_parameter("reduced")== (stage%2==0),"Tour depth guard and motion setting")
		var valid := count > 0 and count <= expected.size()*2 and count <= Scan.CAPACITY
		for pos in scan.positions:
			var point := Vector2(pos.x,pos.z)
			valid = valid and pos.y > 0 and is_equal_approx(pos.y,field.height(point))
			expected.erase(Vector2i((point/Scan.PATCH).floor()))
		t.check(valid and expected.is_empty() and before == field.remaining and field.live_count == tour.total(),
			"every occupied patch, no empty tile, no paper mutation")
		if stage == 0:
			field.paint_finishes(2)
			scan.scan_field(field,false,2)
			var marked := false
			var accurate := true
			for i in scan.positions.size():
				var gold := field.finish_at(scan.positions[i]) == Scan.Field.Finish.GOLD
				marked = marked or gold
				accurate = accurate and (scan.kinds[i] == 2) == gold
			t.check(marked and accurate,"Master marks exactly the gold finishes at displayed positions")
			scan.scan_field(field)
			t.check(scan.kinds.count(0) == scan.positions.size(),"a base scan clears every previous highlight")
			_cut(field)
		if stage == Tour.LAST:
			field.gold_foil = true
			scan.scan_field(field,true,1,5)
			t.check(scan.kinds.has(1) and not scan.kinds.has(2),"Enhanced highlights crests before gold")
			scan.scan_field(field,true,2,5)
			t.check(scan.kinds.has(2) and field.remaining == before and scan._ink.get_shader_parameter("reduced"),
					"Master also highlights Luck foil on Low without altering the floor")
			_last_scraps(field)

func _cut(field: Scan.Field) -> void:
	var end := scan.positions[0]
	var point := Vector2(end.x,end.z)
	var patch := Vector2i((point/Scan.PATCH).floor())
	var id := field.centers.find(point)
	field.live_count -= field.remaining[id]
	field.remaining[id] = 0
	scan.advance(0.01)
	var moved := false
	for pos in scan.positions:
		if Vector2i((Vector2(pos.x,pos.z)/Scan.PATCH).floor()) == patch:
			moved = true
	t.check(moved and not scan.positions.has(end),"dense edge moves onto surviving paper in the same patch")
	for c in field.centers.size():
		if Vector2i((field.centers[c]/Scan.PATCH).floor()) == patch:
			field.live_count -= field.remaining[c]
			field.remaining[c] = 0
	scan.advance(0.01)
	var empty := true
	for pos in scan.positions:
		if Vector2i((Vector2(pos.x,pos.z)/Scan.PATCH).floor()) == patch:
			empty = false
	t.check(empty and scan.visible,"a cleared patch loses every mark while neighboring patches remain")

func _last_scraps(field: Scan.Field) -> void:
	var ids := PackedInt32Array()
	for c in field.remaining.size():
		if field.remaining[c] >= 2 and field.centers[c].y > 0.0:
			ids.append(c)
			if ids.size() == 4:
				break
	field.remaining.fill(0)
	for c in ids:
		field.remaining[c] = 2
	field.live_count = ids.size()*2
	field.open_min_z = 0.0
	scan.advance(0.1)
	t.check(scan.multimesh.visible_instance_count == ids.size(),"sparse columns in one patch all receive diamonds")
	var points := scan.positions.duplicate()
	t.check(scan.scan_field(field,true) == ids.size() and points == scan.positions,"identical Low and Normal anchors")
	field.remaining[ids[0]] = 0
	field.remaining[ids[1]] = 1
	field.live_count -= 3
	scan.advance(0.01)
	t.check(scan.multimesh.visible_instance_count == 3 and _at(0,field.centers[ids[1]]) and is_equal_approx(scan.positions[0].y,field.rise),
		"spent column disappears and a shrinking column tracks its new top")
	field.open_min_z = 10.0
	scan.advance(0.01)
	t.check(not scan.visible and scan.scan_field(field) == 0,"closed bays hide all inaccessible scraps")
	field.open_min_z = Scan.Field.MIN_Z
	scan.scan_field(field)
	scan.advance(Scan.DURATION-0.2)
	scan.scan_field(field)
	scan.advance(0.3)
	t.check(scan.visible,"repeat F renews without a cooldown")
	scan.advance(Scan.DURATION)
	t.check(not scan.visible and scan.multimesh.visible_instance_count == 0 and scan._patches.is_empty(),
		"expiry drops the marks and the column index")
