extends SceneTree
## Stage the long sweeps and the three empty baggage aisles. Exercise the actual
## gallery, dispatch, card, replay, final pickup and transition handlers.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
const Ticket = preload("res://game/scale/claim_ticket.gd")
var t := Fixture.new("claim-ticket")
var folder := ""

func _initialize() -> void:
	folder = Fixture.arg("save-dir").path_join("claim-ticket")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or Fixture.arg("save-dir").is_empty() or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	run.call_deferred()

func run() -> void:
	var ticket := Ticket.new()
	t.check(not ticket.stamp(0,3) and not ticket.stamp(2,7) and not ticket.send(2),"partial gallery and wrong room cannot earn claim")
	t.check(ticket.stamp(0,7) and not ticket.stamp(0,7) and not ticket.send(1)
		and ticket.card(8,8,"plain") == "plain", "a stamp alone earns no callback")
	t.check(ticket.send(2) and not ticket.send(2) and ticket.card(7,7,"plain") == "plain"
		and ticket.card(8,8,"plain").contains("half second") and ticket.card(8,4,"plain").contains("25%"),
		"one dispatch, Express only, both reward descriptions intact")
	_slots()
	for clues in [true,false]:
		_route(clues)
		await process_frame
	await Fixture.drain_audio(self, 0.35)
	t.finish(self)

func _write(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path)
	var file := FileAccess.open(path.path_join("tour-%d.save" % (int(data.seq)%2)),FileAccess.WRITE)
	var body := JSON.stringify(data)
	file.store_line(body.sha256_text())
	file.store_line(body)
	file.close()

func _legacy() -> Dictionary:
	return {"version":1,"seq":1,"stage":0,"rank":0,"skills":[0,0,0],"cash":0,
		"bin":0,"motor":0,"removed":0,"medals":0,"field":{}}

func _slots() -> void:
	for seen in [3,7]:
		var old := _legacy()
		old.field.gallery_mask = seen
		var profile := folder.path_join("old-gallery-%d"%seen)
		_write(profile,old)
		var recovered := Tour.new()
		t.check(recovered.restore(profile) and recovered.claim_ticket.stamped()==(seen==7),"legacy stamp requires a completed gallery")
		t.check(recovered.claim_ticket.send(2)==(seen==7) and not recovered.claim_ticket.send(2),"recovered stamp mails once")
	var path := folder.path_join("fallback")
	_write(path,_legacy())
	var data := _legacy()
	data.seq = 2
	for bad in [true, "sent", 0.5, -1, 1, 2, 3]:
		data.claim_ticket = bad
		_write(path,data)
		var a := Tour.new()
		t.check(a.restore(path) and a.generation == 1 and a.claim_ticket.state == Ticket.NONE,
			"malformed or premature ticket falls back to legacy slot (%s)" % str(bad))

func _room(path: String) -> Game:
	var g := Game.new()
	g.origin_path = path
	g.automated = true
	root.add_child(g)
	t.check(g.ready_to_save and g.playing,"open isolated stage %d" % g.tour.stage)
	return g

func _key(g: Game, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	g.automated = false
	g._input(event)
	g.automated = true

func _travel(path: String, destination: int, expected: int) -> Tour:
	var a := Tour.new()
	t.check(a.restore(path) and a.claim_ticket.state == expected,"story persists after reload")
	while a.stage < destination:
		a.removed = a.total()
		a.medals |= 1 << a.stage
		if not t.check(a.advance(0 if a.stage == 0 else -1) and a.save({}),"advance via contract or prestige"):
			break
		a = Tour.new()
		if not t.check(a.restore(path) and a.claim_ticket.state == expected and a.saved_field.is_empty(),
				"fresh field preserves story"):
			break
	return a

func _route(clues: bool) -> void:
	var path := folder.path_join("stamped" if clues else "legacy")
	if clues:
		var lobby := _room(path)
		for index in [1,0,0,2]:
			var panel := lobby.gallery.panels[index].global_position
			lobby.eye.position = panel + Vector3(-2.2,-0.41,0)
			lobby.eye.look_at(panel)
			_key(lobby,KEY_E)
			t.check(lobby.tour.claim_ticket.stamped() == (index == 2),"only three distinct portraits stamp the claim")
		lobby.free()
	else:
		_write(path,_legacy())
	_travel(path,2,Ticket.STAMPED if clues else Ticket.NONE)
	var port := _room(path)
	port.eye.position = Vector3(-11.1,1.64,-1.83)
	_key(port,KEY_G)
	t.check(port.tour.claim_ticket.state != Ticket.SENT, "empty chute cannot send a ticket")
	var target := port.field.nearest(Vector3(0,1.64,0))
	port.eye.position = target + Vector3(0,1.64,0.10)
	port.eye.look_at(target)
	t.check(port._sweep(false)>0,"real contract scraps enter the bag")
	var payment := port.tour.pending_cash()
	var cash := port.tour.cash
	port.eye.position = Vector3(0,1.64,0)
	_key(port,KEY_G)
	t.check(port.tour.bin>0 and port.tour.claim_ticket.state != Ticket.SENT, "guidance does not dispatch")
	port.eye.position = Vector3(-11.1,1.64,-1.83)
	_key(port,KEY_G)
	t.check(port.notice.contains(Ticket.MAIL_SENT) == clues and port.tour.cash == cash+payment
		and port.tour.bin == 0, "Port Mail adds only the bag sale")
	port.free()
	var a := _travel(path,8,Ticket.SENT if clues else Ticket.NONE)
	# Stage one final scrap and an open coach. Preserve the room ID recipe.
	var field := Field.new()
	t.check(field.setup(a.total(),a.seed_value(),{},true),"build Express field")
	var at := field.nearest(Vector3(0,1.64,0))
	var c := field.centers.find(Vector2(at.x,at.z))
	if not t.check(c>=0,"locate final column"):
		return
	field.remaining.fill(0)
	field.remaining[c] = 1
	field.live_count = 1
	a.removed = a.total()-1
	var data := field.snapshot()
	data.service = [0,0,0,false]
	t.check(a.save(data),"stage last pickup")
	for replay in [false,true]:
		var g := _room(path)
		g.eye.position = Vector3(0,1.64,8)
		_key(g,KEY_G)
		var point: Vector2 = g.service.space.discovery()
		g.eye.position = g.service.OFFSET + Vector3(point.x,1.64,point.y)
		_key(g,KEY_I if replay else KEY_E)
		if not t.check(g.service.claimed and g.finds.current != null,"claim and reopen the Cam by keyboard"):
			g.free()
			return
		var copy := ""
		for label in g.finds.current.panel.get_children():
			if label is Label and label.theme_type_variation == &"BodyDark":
				copy = label.text
		t.check(not copy.is_empty() and copy.contains("Claim 101") == clues and g.tour.cash == a.cash
			and g.tour.removed == a.removed, "correct conductor card, zero credit on claim or replay")
		g.finds.current.dismiss()
		if replay:
			_key(g,KEY_G)
			target = g.field.nearest(Vector3(0,1.64,0))
			g.eye.position = target + Vector3(0,1.64,0.1)
			g.eye.look_at(target)
			t.check(g._sweep(false)==1 and g.gate.unlocked and g.tour.removed==a.total(), "final sweep unlocks the same ending")
			g.eye.position = Vector3(0,1.64,8)
			g._unload()
			g._unload()
			t.check(g.tour.cash == a.cash+1 and g.tour.bin==0,"last thousand pays exactly once")
			g.eye.position = g.gate.position + Vector3(0,1.64,2)
			g._advance(-2)
			var next := Tour.new()
			t.check(next.restore(path) and next.laps == 1 and next.stage == 0 and next.claim_ticket.state == Ticket.NONE,
				"new tour has no ticket")
		g.free()
