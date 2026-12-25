extends SceneTree
## Both hotel rooms, built many times on the thread behind the moving card, the
## way a player's change of room does it. A fault between the two threads closes
## the game without a word, seldom in play and within some dozen builds here.
## Also: the signs fit, just as when they are built on the main thread.
## Real time.
const Fixture = preload("res://verify/focused/fixture.gd")
const Card = preload("res://ui/room_card.gd")
const Venue = preload("res://game/venue.gd")
const SECONDS := 25.0
var t := Fixture.new("built-beside-card")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	set_meta("room_card",true)
	var plain := []
	for room in 2:
		var venue := Venue.new()
		venue.build(room,true,false,2)
		root.add_child(venue)
		plain.append(_signs(venue))
		venue.free()
	t.check(plain[0].size() > 3 and plain[1].size() > 3,"both rooms have signs")
	var builds := 0
	var wrong := 0
	var end := Time.get_ticks_msec()+int(SECONDS*1000)
	while Time.get_ticks_msec() < end:
		var room := builds%2
		Card.live = Card.new()
		root.add_child(Card.live)
		Card.live._show(room)
		await process_frame
		await process_frame
		var venue := Venue.new()
		await Card.aside(venue.build.bind(room,true,false,2))
		root.add_child(venue)
		await process_frame
		if _signs(venue) != plain[room]:
			wrong += 1
		venue.free()
		Card.live.free()
		Card.live = null
		await process_frame
		builds += 1
		if builds%50 == 0:
			print(builds," builds")
	t.check(wrong == 0,"every sign has its size, %d builds wrong" % wrong)
	t.check(builds >= 60,"enough builds: %d" % builds)
	t.finish(self)

func _signs(venue: Node) -> Array:
	var all := []
	for sign: Label3D in venue.find_children("*","Label3D",true,false):
		all.append([sign.text,sign.pixel_size])
	return all
