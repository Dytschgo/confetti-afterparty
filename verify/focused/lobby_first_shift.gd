extends "res://verify/focused/whole_game.gd"
## The very first shift, from New Game and not from a save: the Lobby's two
## finds lie under the paper that is really there. Each pays its tip once, the
## cart lends the vacuum, and the lamps follow the floor (--collection-06).
const Show = preload("res://game/campaign/lobby_show.gd")

func _run() -> void:
	t.case_name = "lobby-first-shift"
	if t.check(await _title(false),"New Game starts"):
		await _frames(30)
		_clean()
	t.finish(self)

func _clean() -> void:
	var g = current_scene
	var field = g.ledger.fields[0]
	t.check(g.lobby != null and g.lobby._field == field,"the Lobby reads the floor the player cleans")
	t.check(g.lobby.step == 0 and not g.lobby.done.values().has(true),"nothing is found yet")
	for id: StringName in [Show.TAG,Show.CART]:
		var cash: int = g.ledger.cash
		for piece: int in g.lobby._ids[id]:
			field.alive[piece] = 0
			field.left -= 1
		g._pay_finds()
		t.check(g.ledger.cash == cash+Show.TIP,"%s pays $%d" % [id,g.ledger.cash-cash])
		g._pay_finds()
		t.check(g.ledger.cash == cash+Show.TIP,"%s pays once" % id)
	t.check(g.journey.kit.trying(),"the bell cart lends its vacuum")
	for piece in field.points.size():
		field.alive[piece] = 0
	field.left = 0
	g._pay_finds()
	t.check(g.lobby.step == Show.STEPS.size(),"a clean floor lights every lamp")
