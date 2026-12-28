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
const FITTED := [&"StationTitle", &"StationReverse", &"UnloadFront", &"UnloadReverse", &"Destination"]
var t := Fixture.new("built-beside-card")

# In Godot 4.6.3 the Dummy renderer's material RID owner isn't thread-safe.
# Even a canvas draw can flush its frees while the worker allocates. Keep
# exercising the live card's fonts, but leave rendering until after the join.
class DummyCard extends Card:
	var samples: Array[int] = []

	func _draw_once() -> void:
		var face := _face.get_child(0) as Card.Face
		face._name.get_string_size(String(face.words[0]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 62)
		face._line.get_string_size(face.words[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
		samples.append(Time.get_ticks_usec())
		OS.delay_usec(60)

	func beside(work: Callable) -> bool:
		var span: Array[int] = []
		await Card.aside(func() -> void:
			if OS.get_thread_caller_id() != OS.get_main_thread_id():
				span.append(Time.get_ticks_usec())
			work.call()
			span.append(Time.get_ticks_usec()), true)
		return span.size() == 2 and samples.any(func(at: int) -> bool: return span[0] < at and at < span[1])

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
	var early := 0
	var headless := DisplayServer.get_name() == "headless"
	var overlaps := 0
	var end := Time.get_ticks_msec()+int(SECONDS*1000)
	while Time.get_ticks_msec() < end:
		var room := builds%2
		Card.live = DummyCard.new() if headless else Card.new()
		root.add_child(Card.live)
		Card.live._show(room)
		await process_frame
		await process_frame
		var venue := Venue.new()
		var work := venue.build.bind(room,true,false,2)
		if headless:
			if await (Card.live as DummyCard).beside(work):
				overlaps += 1
		else:
			await Card.aside(work)
		# Lettering.fit must still be waiting for ready. Measuring on the
		# worker can give the correct size and only occasionally crash.
		for sign: Label3D in venue.find_children("*","Label3D",true,false):
			if sign.name in FITTED and not sign.ready.has_connections():
				early += 1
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
	t.check(early == 0,"counter and door signs wait for the main thread, %d early" % early)
	t.check(wrong == 0,"every sign has its size, %d builds wrong" % wrong)
	t.check(builds >= 60,"enough builds: %d" % builds)
	if headless:
		t.check(overlaps >= 60,"card measured text during %d worker builds" % overlaps)
	t.finish(self)

func _signs(venue: Node) -> Array:
	var all := []
	for sign: Label3D in venue.find_children("*","Label3D",true,false):
		all.append([sign.text,sign.pixel_size])
	return all
