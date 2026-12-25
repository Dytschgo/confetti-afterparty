extends SceneTree
## The Works built beside the moving card must be the same place as the Works
## built in one go: every heap, every part of the mills.
##   --headless --script res://verify/focused/works_card.gd
const Tests = preload("res://verify/focused/fixture.gd")
const Card = preload("res://ui/room_card.gd")
const Architecture = preload("res://game/factory/valley/valley_architecture.gd")
const Banks = preload("res://game/factory/valley/banks.gd")
var t := Tests.new("works-card")


func _initialize() -> void:
	_run.call_deferred()


func _places(node: Node, into: PackedVector3Array) -> PackedVector3Array:
	if node is Node3D:
		into.append(node.position)
		into.append(node.basis.x)
		into.append(node.basis.z)
	for child in node.get_children():
		_places(child, into)
	return into


func _apart(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var worst := 0.0
	for i in mini(a.size(), b.size()):
		worst = maxf(worst, a[i].distance_to(b[i]))
	return worst


func _run() -> void:
	var whole := Architecture.new()
	root.add_child(whole)
	whole.build(false, false)
	var heaps := Banks.new()
	root.add_child(heaps)
	heaps.build(whole, false, false, false)

	Card.live = Card.new()
	root.add_child(Card.live)
	var steps := Architecture.new()
	var beside := Banks.new()
	await Card.aside(steps.build.bind(false, false))
	await Card.aside(beside.build.bind(steps, false, false, false))
	root.add_child(steps)
	root.add_child(beside)
	Card.live.queue_free()
	Card.live = null

	var a := _places(whole, [])
	var b := _places(steps, [])
	t.check(a.size() == b.size() and a.size() > 100 and _apart(a, b) < 0.001, "the valley is the same: %d and %d places, %.4f m apart" % [a.size(), b.size(), _apart(a, b)])
	t.check(heaps.banks.size() == beside.banks.size() and heaps.banks.size() > 20, "as many heaps: %d and %d" % [heaps.banks.size(), beside.banks.size()])
	var far := 0.0
	var same := true
	for i in mini(heaps.banks.size(), beside.banks.size()):
		far = maxf(far, _apart(heaps.banks[i].feet, beside.banks[i].feet))
		same = same and heaps.banks[i].loads == beside.banks[i].loads and heaps.banks[i].slots == beside.banks[i].slots
	t.check(same and far < 0.001, "every heap has its place and its paper: %.3f m apart" % far)
	for mill in steps.factories:
		var stick: Node3D = mill.star.get_child(0)
		t.check(stick.position.length() < 0.6 and absf(stick.global_basis.get_scale().x - 1.15) < 0.2, "the dynamite of mill %d lies in its trunk: %s" % [mill.index, stick.transform])
	t.finish(self)
