extends SceneTree
## The Works built beside the moving card must be the same place as the Works
## built in one go: every pile, every part of the mills.
##   --headless --script res://verify/focused/works_card.gd
const Tests = preload("res://verify/focused/fixture.gd")
const Card = preload("res://ui/room_card.gd")
const Architecture = preload("res://game/factory/valley/valley_architecture.gd")
const Paper = preload("res://game/factory/valley/valley_paper.gd")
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
	var piles := Paper.new()
	piles.build(false)

	Card.live = Card.new()
	root.add_child(Card.live)
	var steps := Architecture.new()
	var beside := Paper.new()
	await Card.aside(steps.build.bind(false, false))
	await Card.aside(beside.build.bind(false))
	root.add_child(steps)
	Card.live.queue_free()
	Card.live = null

	var a := _places(whole, [])
	var b := _places(steps, [])
	t.check(a.size() == b.size() and a.size() > 100 and _apart(a, b) < 0.001, "the valley is the same: %d and %d places, %.4f m apart" % [a.size(), b.size(), _apart(a, b)])
	t.check(piles.left() == Paper.TOTAL and beside.left() == Paper.TOTAL, "all the paper is there: %d" % beside.left())
	for i in 2:
		t.check(piles.floors[i].field.remaining == beside.floors[i].field.remaining, "every column of floor %d is the same" % i)
	piles.free()
	beside.free()
	for mill in steps.factories:
		var stick: Node3D = mill.star.get_child(0)
		t.check(stick.position.length() < 0.6 and absf(stick.global_basis.get_scale().x - 1.15) < 0.2, "the dynamite of mill %d lies in its trunk: %s" % [mill.index, stick.transform])
	t.finish(self)
