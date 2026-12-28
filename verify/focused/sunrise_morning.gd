extends "res://verify/focused/room_gallery.gd"
## The Sunrise Ballroom answers its portraits. Headless, on the real game scene:
## an old floor and an old save, each portrait's change, the finish, the paper
## that slides, the tall pile and the music bus it leaves behind.
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/scale/field.gd")
const Slide = preload("res://game/scale/paper_slide.gd")
const Score = preload("res://game/scale/sunrise_score.gd")
const Morning = preload("res://game/scale/sunrise_morning.gd")
## Of every column's first ID, as the floor was laid until 24 December 2026.
const OLD_FLOOR := 348830228
var t := Fixture.new("sunrise-morning")


func _initialize() -> void:
	room = 2
	save = Fixture.arg("save-dir")
	low = Fixture.flag("low")
	if DisplayServer.get_name() != "headless" or save.is_empty():
		quit(2)
		return
	_run.call_deferred()


static func _sum(field: Field) -> int:
	var n := 0
	for c in field.remaining:
		n += c
	return n


func _old_floor() -> void:
	var fresh := Field.new()
	fresh.setup_hall(0,0,{},true,true)
	t.check(fresh.fringe_recipe == Field.HEAP_FRINGE and fresh.live_count == 1000000 and _sum(fresh) == 1000000, "a new floor has the tall pile and one million pieces")
	t.check(fresh.height(Field.HEAP) > 1.3 and fresh.height(Field.HEAP) < 1.62, "the pile is tall and under eye height: %.2f m" % fresh.height(Field.HEAP))
	var saved: Dictionary = fresh.snapshot()
	saved.fringe = Field.FRINGE
	saved.live = 0
	var bare := PackedByteArray()
	bare.resize(fresh.cell_count*2)
	saved.columns = Marshalls.raw_to_base64(bare)
	var old := Field.new()
	t.check(old.setup_hall(0,0,saved,true,true) and old.fringe_recipe == Field.FRINGE and hash(old.first) == OLD_FLOOR
			and is_equal_approx(old.rise, 1.0/120.0), "a floor saved before keeps its own layout, column for column")
	t.check(old.snapshot() == saved, "and is written back unchanged")


func _slides() -> void:
	var field := Field.new()
	field.setup_hall(0,0,{},true,true)
	var slide := Slide.new()
	slide.setup(field)
	var none: Array[Vector2] = []
	t.check(slide.advance(1.0,none).is_empty(), "an untouched floor lies still")
	var kept: Array[Vector2] = [Field.HEAP+Vector2(0,1.0)]
	var eye := Vector3(Field.HEAP.x,1.64+field.footing(Field.HEAP+Vector2(0,2.8)),Field.HEAP.y+2.8)
	var total := 0
	for i in 12:
		field.pull(eye,(Vector3(Field.HEAP.x,0.3,Field.HEAP.y+1.0)-eye).normalized(),3000,0.95,6.0)
		# Paper slides with each gulp.
		var gulp := field.remaining.duplicate()
		for c in slide.advance(0.0,kept):
			if field.remaining[c] > gulp[c] and field.centers[c].distance_to(kept[0]) < 0.75:
				t.check(false,"paper slid onto the uncovered portrait")
				return
		total += slide.moved
	var live := field.live_count
	var steps := 0
	while steps < 400:
		var before := field.remaining.duplicate()
		var cells := slide.advance(Slide.PERIOD,kept)
		if not slide.busy():
			break
		steps += 1
		total += slide.moved
		for c in cells:
			if field.remaining[c] > before[c] and field.centers[c].distance_to(kept[0]) < 0.75:
				t.check(false,"paper slid onto the uncovered portrait")
				return
	var fits := true
	for c in field.cell_count:
		fits = fits and field.remaining[c] >= 0 and field.remaining[c] <= field.first[c+1]-field.first[c]
	t.check(total > 400 and steps < 400, "a steep cut slides and comes to rest: %d pieces in %d steps" % [total,steps])
	t.check(_sum(field) == live and field.live_count == live and fits, "sliding keeps every piece in a column that can hold it")
	var again := Field.new()
	t.check(again.setup_hall(0,0,field.snapshot(),true,true) and again.remaining == field.remaining, "a floor saved after a slide opens the same")


func _blow() -> void:
	var field := Field.new()
	field.setup_hall(0,0,{},true,true)
	var slide := Slide.new()
	slide.setup(field)
	slide.eye = Vector2(Field.HEAP.x,8.9)
	var none: Array[Vector2] = []
	var eye := Vector3(Field.HEAP.x,1.64,8.9)
	var ray := (Vector3(Field.HEAP.x,1.2,Field.HEAP.y+0.6)-eye).normalized()
	var got := field.pull(eye,ray,26100,2.8,14.0)
	var hit := Vector2(field.last_hit.x,field.last_hit.z)
	var before := field.height(hit)
	t.check(slide.advance(0.1,none).is_empty() and field.height(hit) == before, "the paper waits for the blade")
	var start := Time.get_ticks_usec()
	slide.advance(0.3,none)
	var ms := (Time.get_ticks_usec()-start)/1000.0
	var hole := before-field.height(hit)
	var steps := 0
	while slide.busy() and steps < 400:
		slide.advance(Slide.PERIOD,none)
		steps += 1
	var rest := before-field.height(hit)
	var fits := true
	for c in field.cell_count:
		fits = fits and field.remaining[c] >= 0 and field.remaining[c] <= field.first[c+1]-field.first[c]
	t.check(hole > 0.3 and rest > 0.25 and steps < 400, "a cut of %d opens a lane: %.2f m, at rest %.2f m after %d steps" % [got,hole,rest,steps])
	t.check(_sum(field) == field.live_count and field.live_count == field.total-got and fits, "the blow keeps every piece %s" % [[_sum(field),field.live_count,field.total,got,fits]])
	t.check(ms < 25.0, "thrown in %.1f ms" % ms)


func _filters() -> int:
	var bus := AudioServer.get_bus_index(&"Music")
	var n := 0
	for i in AudioServer.get_bus_effect_count(bus):
		n += int(AudioServer.get_bus_effect(bus,i) is AudioEffectLowPassFilter)
	return n


func _play(seconds: float) -> void:
	var show = game.hunt.ballroom
	for i in ceili(seconds*30.0):
		show.tick(1.0/30.0)


func _hang(id: int) -> void:
	game.hunt.found |= 1 << id
	game.hunt.placed |= 1 << id
	game.gallery.restore(game.hunt.placed)
	game.hunt.ballroom.hang(id)
	game.hunt.placement.emit(id)


func _close_ballroom() -> void:
	# The entire show runs in one frame. The finale and pending spatial
	# notes belong to the hall, but the journey score lives beside it.
	var pending: Array[WeakRef] = []
	var owners: Array[WeakRef] = [weakref(game), weakref(game.music), weakref(game.voices)]
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for player in root.find_children("*", kind, true, false):
			if player.has_stream_playback():
				pending.append(weakref(player.get_stream_playback()))
			if game.is_ancestor_of(player):
				player.stop()
	journey.audio.shutdown()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.queue_free()
	# Fixed frames can outrun Dummy. Observe the mixer's last references.
	var held := func(ref: WeakRef) -> bool: return ref.get_ref() != null
	var deadline := Time.get_ticks_msec() + 4000
	while (owners.any(held) or pending.any(held)) and Time.get_ticks_msec() < deadline:
		await process_frame
	t.check(not owners.any(held), "the hall, journey score and portrait commentary were freed")
	t.check(_filters() == 0, "leaving takes the veil off the music bus")
	t.check(not pending.is_empty() and not pending.any(held), "the mixer released all %d ballroom and journey playbacks" % pending.size())


func _run() -> void:
	_old_floor()
	_slides()
	_blow()
	t.check(Score.HARMONY.size() == Score.BARS, "every bar of the recording has its notes")
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var wait := 0
	while not (game.ready_to_save and game.hunt and game.hunt.ballroom) and wait < 2400:
		await process_frame
		wait += 1
	game.playing = false
	var show = game.hunt.ballroom
	# The first journey score attaches deferred. Exercise its actual track
	# before advancing the portraits synchronously.
	var deadline := Time.get_ticks_msec() + 4000
	while show.score.beat() < 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	t.check(show.score.beat() >= 0, "the shared Sunrise recording is playing")
	var morning = show.morning
	var floor_light: ShaderMaterial = game.view.ground_material
	t.check(morning != null and _filters() == 1, "the hall has its morning and one veil on the music")
	t.check(morning.curtains == 0.0 and morning.lustres == Vector3.ZERO and show.score.pipes == 0.0 and show.score.velvet == 1.0, "a new visit starts behind curtains, unlit and without the organ")
	var low_sun: float = morning.elevation()
	_play(8.0)
	t.check(morning.arrived == 1.0 and morning.elevation() > low_sun+4.0, "the sun comes up while the player looks")
	t.check(floor_light.get_shader_parameter("sun_slope").y > 0.05 and floor_light.get_shader_parameter("sun_slope") == game.view._flight_mesh.surface_get_material(0).get_shader_parameter("sun_slope"),
			"paper on the floor and in the air share the sun")
	var dawn: float = morning.elevation()
	# Any order. The cat first.
	_hang(1)
	t.check(morning.lustres == Vector3.ZERO, "a change waits for the player to look round")
	_play(8.0)
	t.check(morning.lustres == Vector3.ONE and show.score.glass == 1.0 and morning.curtains == 0.0, "the cat lights the chandeliers and nothing else")
	_hang(0)
	_play(9.0)
	t.check(morning.curtains == 1.0 and show.score.velvet == 0.0 and show.finale < 0.0, "the goose opens the curtains and clears the music")
	_hang(2)
	_play(5.2)
	t.check(show.finale > 0.0, "the third portrait starts the finish")
	_play(14.0)
	t.check(show.score.pipes == 1.0 and game.organ.awake == 1.0 and not show.busy() and morning.lustres == Vector3.ONE and morning.hush == 0.0,
			"the bulldog wakes the organ and the hall settles")
	t.check(morning.elevation() > dawn+4.0, "the sun climbs with the portraits")
	for id in 3:
		t.check(game.gallery.stories[id].text == game.gallery.STORY[id], "plate %d tells its part" % id)
	# An old save, with each picture already on its wall.
	for mask in 8:
		t.check(game.hunt.restore({"gallery_mask":mask,"gallery_found":mask}), "record %d opens" % mask)
		t.check((morning.curtains == 1.0) == bool(mask & 1) and (morning.lustres == Vector3.ONE) == bool(mask & 2)
				and (game.organ.awake == 1.0) == bool(mask & 4) and not show.busy()
				and is_equal_approx(morning.hour, Morning.share(show.cleaned(), show._count(mask))), "record %d shows its room at once" % mask)
	# The tall pile is the job while a strong skill rests ready, and only then.
	game.hunt.restore({})
	t.check(show.pile_goal().is_empty(), "no word of a skill the player does not have")
	t.check(Staged.prepare(journey,{"solar_guillotine":1}), "learn Find and Solar Guillotine with skill points")
	t.check(journey.fit_skill("solar_guillotine",2), "move the skill to the third socket")
	var goal: String = show.pile_goal()
	t.check(goal.length() <= 45 and goal.begins_with("X at the tall pile:"), "the pile names the equipped key: %s" % goal)
	var belt = journey.kit.belt
	t.check(belt.activate_skill("solar_guillotine") and show.pile_goal().is_empty(), "the hint rests during cooldown")
	belt.tick(belt.slot_at(2).seconds)
	t.check(not goal.is_empty() and show.pile_goal() == goal, "the tall pile is named again when the skill is ready")
	for c in game.field.cell_count:
		if game.field.centers[c].distance_to(Field.HEAP) < 2.7:
			game.field.live_count -= game.field.remaining[c]
			game.field.remaining[c] = 0
	t.check(show.pile_goal().is_empty(), "and the word is gone with the pile")
	t.check(show.voice.has_stream_playback() and show.voice.stream.resource_path == "res://assets/audio/arena/encore.wav",
			"the ballroom finale has a playback at teardown")
	await _close_ballroom()
	t.finish(self)
