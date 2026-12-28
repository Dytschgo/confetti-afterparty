extends SceneTree
## Physical field fixtures and real two-slot writes. No live profile, movement,
## scoring or timing assumptions. Supply a new absolute --save-dir.
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Doors = preload("res://game/campaign/tour_doors.gd")
const Identity = Journey.Identity
const Records = Journey.Records
const Games = Journey.Activities
const Hall = preload("res://game/scale/grand_tour.gd")
const Temper = Journey.Tour.Temper
const ROUTE := [0,1,2,3,4,5,8,6,9,10,7]
var t := Fixture.new("route-aurora-and-activities")

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	_check_stage_light()
	_clear_receipts()
	_ice_record(t.work_dir("first-flight"))
	_route(t.work_dir("fresh"))
	_aurora(t.work_dir("partial"))
	_prior_clear(t.work_dir("prior-clear"))
	_express(t.work_dir("completed"))
	_legacy(t.work_dir("mixed"))
	_split(t.work_dir("split"))
	_source_race(t.work_dir("source-race"))
	_background_saves(t.work_dir("background-saves"))
	_refusal(t.work_dir("unknown"),"unknown")
	_refusal(t.work_dir("unreadable"),"unreadable")
	_refusal(t.work_dir("bad-wallet"),"bad-wallet")
	_refusal(t.work_dir("future-route"),"future-route")
	_passage(t.work_dir("tidal"))
	_rewards(t.work_dir("rewards"))
	for room in [Games.NEON, Games.EMBER, Games.ORBIT, Identity.FINAL]:
		_last_cast(t.work_dir("last-cast-%d" % room), room)
		await process_frame
	await Hall.Sounds.drain(self)
	t.finish(self)

func _clear_receipts() -> void:
	var j := Journey.new()
	for room in [2, 3, Identity.EXPRESS]:
		var field := Journey.Field.new()
		if not t.check(field.setup_hall(room - Identity.HOTEL_COUNT,0,{},true,true), "build clear receipt for "+Identity.key(room)):
			return
		field.live_count = 0
		field.remaining.fill(0)
		var data := field.snapshot()
		t.check(j._valid_field(room,data,0,true), "validate every zero column in "+Identity.key(room))
		var wrong := data.duplicate()
		var raw := Marshalls.base64_to_raw(data.columns)
		raw[-1] = 1
		wrong.columns = Marshalls.raw_to_base64(raw)
		t.check(not j._valid_field(room,wrong,0,true), "zero total cannot hide a nonzero final byte")
		wrong.columns = data.columns.left(-4)
		t.check(not j._valid_field(room,wrong,0,true), "reject shortened zero-filled grid")
		wrong = data.duplicate()
		wrong.map = "not_this_hall"
		t.check(not j._valid_field(room,wrong,0,true) and not j._valid_field(room,data,1,true),
			"clear receipt still requires the correct map and lap seed")
		data.press = {"opened":true,"spent_mask":3,"active_jar":1,"pulls_left":1,"juices":63}
		t.check(j._valid_field(room,data,0,true) == (room == 3), "only the cleared garden can serve both jars")
		if room == 3:
			for key in ["opened","spent_mask","active_jar","pulls_left","juices"]:
				var invalid: Dictionary = data.press.duplicate()
				invalid[key] = false if key == "opened" else 100
				t.check(not Journey.Press.valid_clean_collection(invalid) and not Journey.Press.valid(field,invalid,true),
						"fast and physical press checks both reject invalid "+key)

func _background_saves(path: String) -> void:
	var old := _model()
	_stage(old, 6, Identity.TOTALS[6])
	_stage(old, 7, 53)
	old.legacy_return = 7
	old.last_away = 6
	old.kit.deposit(6)
	_slot(path, _staged(old), 1)
	var j := _open(path)
	if not t.check(j != null and j.checkpoint({}, true) and not j.autosaving() and j.records.generation == 1,
			"finish the watched import on the main thread"):
		return
	var held := j.kit.count
	if not t.check(held == 7 and j.checkpoint({}, true) and j.autosaving() and j.tour.generation == 1,
			"starting a background write cannot acknowledge it"):
		return
	j.kit.deposit(1)
	j.kit.items["later"] = true
	j.rooms["7"]["later"] = true
	var ok := j.finish_autosave()
	j.kit.items.erase("later")
	j.rooms["7"].erase("later")
	var saved := j.records._read(j.records.path(0))
	t.check(ok and not j.autosaving() and j.records.generation == 2 and j.hotel.revision == 2
			and j.tour.generation == 2 and saved.kit.count == held and not saved.wall.has("later")
			and not saved.rooms["7"].has("later"), "writer owns a frozen bag, wall and room snapshot")
	var peer := _open(path)
	if not t.check(peer != null and peer.kit.count == held and j.checkpoint({}, true), "another session sees the last committed bag"):
		return
	j.kit.deposit(1)
	t.check(j.checkpoint() and j.records.generation == 4 and not j.autosaving() and _open(path).kit.count == held + 2,
			"manual save joins the previous generation and includes the next two pickups")
	t.check(peer.checkpoint({}, true) and not peer.finish_autosave() and peer.records.superseded
			and _open(path).kit.count == held + 2, "stale background writer cannot replace either newer slot")
	var claim := j.records.folder.path_join(Records.CLAIM)
	var barrier := FileAccess.open(claim, FileAccess.WRITE)
	if not t.check(barrier != null, "simulate a blocked publication"):
		return
	barrier.close()
	t.check(j.checkpoint({}, true) and not j.finish_autosave() and j.records.generation == 4
			and not j.records.superseded, "failed publication does not acknowledge a generation")
	t.check(DirAccess.remove_absolute(claim) == OK and j.checkpoint() and j.records.generation == 5
			and _open(path).kit.count == held + 2, "retry after a blocked write preserves the latest bag")
	for name in DirAccess.get_files_at(j.records.folder):
		t.check(not ".writing-" in name and not name.begins_with(".writer-"), "no abandoned temporary save or witness")

func _last_cast(path: String, room: int) -> void:
	# Leave one patch directly over a landmark. No subsequent vacuum
	# pull should be required to discover the change or save the reward.
	var skill := "typhoon_drones" if room == Games.EMBER else "annihilator"
	var spot := Vector2(0.05, 4.15)
	if room == Games.EMBER:
		spot = Hall.Forge.SITES[1]
	elif room == Games.ORBIT:
		spot = Hall.OrbitalClock.SITE
	elif room == Identity.FINAL:
		skill = "prism_ricochet"
	var j := _model()
	# Reproduce the preceding cleanups. Owning a room key alone does
	# not unlock its motor, and Neon precedes Foundry and Orbital.
	for prior: int in ROUTE:
		if prior == room:
			break
		if prior < 2:
			j.visited |= 1 << prior
			j._select(prior)
			var total: int = Identity.TOTALS[prior]
			j.hotel.fields[prior].remove(PackedInt32Array(range(total)), total)
			j.tick(0.25)
		elif _stage(j, prior, Identity.TOTALS[prior]).is_empty():
			return
	var field := Journey.Field.new()
	if not t.check(field.setup_hall(room-2,0,{},true,true), "lay out the last pickup in "+Identity.key(room)):
		return
	var radius := 0.95 if room == Games.EMBER else 0.38
	field.land_all()
	field.live_count = 0
	for i in field.remaining.size():
		if field.centers[i].distance_to(spot) > radius:
			field.remaining[i] = 0
		field.live_count += field.remaining[i]
	j.visited |= 1 << room
	j._select(room)
	j.tour.removed = field.total - field.live_count
	j.tick(0.25)
	if not t.check(field.live_count > 0 and j.sync(field.snapshot()), "place the final pile at "+str(spot)):
		return
	j.kit.cash = 200000000
	var gear := {"vacuum":1,"motor":mini(ROUTE.find(room) + 2, 9),"bag":11,"pull":5}
	for item in gear:
		while j.kit.level(item) < gear[item]:
			if not j.buy(item):
				t.check(false, "fit "+item+" in "+Identity.key(room))
				return
	# Train against the actual receipts once the staged campaign has a
	# writable checkpoint. A full active and Find cost 22 points.
	_slot(path, _staged(j), 1)
	j = _open(path)
	if not j:
		return
	var cash := j.kit.cash
	if not t.check(j.skill_points() >= 22 and j.train_skill("find"),"earn Find for the last cast"):
		return
	for n in 6:
		if not t.check(j.train_skill(skill) and j.kit.level(skill)==n+1 and j.kit.cash==cash, "train "+skill):
			return
	var held_before := j.kit.count
	j.hotel.settings.volume = 0.0
	j.hotel.settings.low_graphics = true
	set_meta("journey_session",j)
	var hall := Hall.new()
	hall.automated = true
	root.add_child(hall)
	if not t.check(hall.playing and hall.field.live_count == field.live_count, "load the isolated cast fixture"):
		hall.free()
		return
	if room == Games.EMBER:
		t.check(hall.arcade._needs_seals(), "last seal still covered")
		hall.link.key(KEY_J)
		t.check(not hall.arcade.guiding() and "seals" in hall.notice, "no marker beyond the last locked seal")
		var target := hall.forge.target(hall.field, 1)
		var pile := hall.field.live_count
		var pulse := {"taken":0,"stop":false}
		var gone := 0
		for shot in 200:
			pulse = hall._swarm_pulse_tour(skill,6,Hall.SkillRegistry.behavior_script(skill),target)
			gone += int(pulse.taken)
			if pulse.stop:
				break
			target = hall.forge.target(hall.field, 1)
		t.check(pulse.stop and gone == pile and hall.forge.mask == 7
				and not hall.arcade._needs_seals(), "a last drone pulse opens Glassworks immediately")
	else:
		hall.eye.position = Vector3(spot.x,1.64,spot.y + 2.5)
		hall.eye.look_at(hall.field.nearest(hall.eye.position))
		if room == Games.NEON:
			hall.arena_show.hits = 23
		if room == Games.ORBIT:
			t.check(not hall.orbital_clock.awake, "stars start covered")
		t.check(hall._cast_plugin_skill(skill), "finish the room with "+skill)
		if room == Games.NEON:
			t.check(hall.arena_show.discovered and hall.chain == 0, "Encore can finish on a cast without granting vacuum flow")
		elif room == Games.ORBIT:
			t.check(hall.orbital_clock.awake, "a cast over the last star starts the clock")
		else:
			t.check(hall.aurora_show.tier == 5 and hall.tour.feats == Hall.Feats.NORTHERN_LIGHTS,
					"Prism lights the final tier without granting suction feats")
	t.check(hall.field.live_count == 0 and hall.score_fx.finished and not hall.save_failed, "one clear fanfare and checkpoint")
	if hall.arcade:
		_check_game_guide(hall,room)
	hall.free()
	var cold := _open(path)
	t.check(cold and cold.current == room and cold.can_leave() and cold.kit.count == held_before + field.live_count and cold.kit.level(skill)==6
			and (room != Games.NEON or cold.tour.saved_field.get("arena_show",false))
			and (room != Identity.FINAL or cold.tour.feats == Hall.Feats.NORTHERN_LIGHTS),
			"exact sale bag, room clear and awards survive a cold open")

func _check_game_guide(hall: Hall, room: int) -> void:
	var games := hall.arcade
	var j := hall.journey
	var cash := j.kit.cash
	var bag := j.kit.count
	var landing := hall.doors.forward.approach()
	hall.eye.position = Vector3(landing.x,1.64,landing.y)
	hall.eye.look_at(hall.doors.forward.global_position+Vector3.UP*1.64)
	var pose := hall.eye.transform
	hall.link.refresh()
	hall.link.page("door",j.next_room())
	var button: Button = hall.pages.menus.get_button("FindGameButton")
	if not t.check(button!=null and "0/3" in button.text and not games.guiding(),
			"the exit offers unfinished games without auto-selecting a detour"):
		return
	button.pressed.emit()
	hall._update_hud()
	t.check(hall.playing and hall.eye.transform==pose and hall.pages.arrow.visible and games._tracked==0
			and games.NAMES[room][0] in hall.hud.objective_label.text, "opt in at the exit without turning or teleporting")
	hall.eye.rotate_y(PI)
	hall._update_hud()
	var away: bool = games.NAMES[room][0] in hall.hud.objective_label.text
	hall.eye.transform = pose
	hall._update_hud()
	t.check(away and games._tracked==0 and ("door" in hall.hud.objective_label.text)==hall.doors.forward.unlocked, "back at the exit an open door goes first, the pick stays: %s, %s" % [away,hall.hud.objective_label.text])
	var area := hall.room.floor_area
	var options := 1 if room==Games.EMBER else 3
	for i in options:
		var stand: Vector2 = area.landmarks["site_%d"%i]
		hall.eye.position = Vector3(stand.x,1.64,stand.y)
		hall.eye.look_at(area.targets[i])
		hall._update_hud()
		t.check(games._tracked==i and not hall.pages.arrow.visible and hall.link.prompt().begins_with("E  Play"),
				"facing the playable cabinet gives E priority at site "+str(i))
		if room == Games.ORBIT:
			const Scope = preload("res://game/scale/activities/orbital_scope.gd")
			t.check(Scope.TITLES[i] in hall.hud.objective_label.text,
					"the tracker names the same game as the cabinet at site "+str(i))
		hall.link.key(KEY_J)
	t.check(not games.guiding() and j.current==room and j.kit.cash==cash and j.kit.count==bag and games._mask==0,
			"end the route before locked games without changing progress or money")
	games._mask = 1
	t.check(games._next_game(0)==1 and games._next_game(2)==(-1 if room==Games.EMBER else 2),
			"skip won games and respect the foundry sequence")
	games._mask = 0

func _ice_record(path: String) -> void:
	const Arcade = preload("res://game/scale/orrery_arcade.gd")
	if path.is_empty():
		return
	var filename := path.path_join("grand-tour-v1/ice-belt.cfg")
	var flight := Arcade.new()
	root.add_child(flight)
	flight.setup(Arcade.Trials.Lab.ICE, false, true, true)
	flight.set_record_path(filename)
	t.check(not FileAccess.file_exists(filename) and flight.game.best_gates == 0, "fresh profile has no Ice Belt record")
	flight.game.won = true
	flight.game.score = 12
	flight.game.peak_speed = 57.5
	t.check(flight.save_record() and FileAccess.file_exists(filename), "first flight creates its missing Tour folder")
	flight.free()
	var replay := Arcade.new()
	root.add_child(replay)
	replay.setup(Arcade.Trials.Lab.ICE, true, true, true)
	replay.set_record_path(filename)
	t.check(replay.game.best_gates == 12 and is_equal_approx(replay.game.best_speed, 57.5), "a new attempt shows the saved gate and speed records")
	replay.free()

# Forward+ qualifies references to a later uniform even inside a local
# scope. The dummy renderer accepts the source but never compiles the GLSL.
func _check_stage_light() -> void:
	var code := FileAccess.get_file_as_string("res://game/scale/stage_light.gdshaderinc")
	var uniforms := RegEx.create_from_string("(?m)^uniform\\s+\\w+\\s+(\\w+)")
	var locals := RegEx.create_from_string("(?m)^[ \\t]+(?:float|int|bool|vec[234])\\s+(\\w+)")
	var names := PackedStringArray()
	for declaration in uniforms.search_all(code):
		names.append(declaration.get_string(1))
	t.check("pulse" in names and "brush" in names, "deck and ridge lighting uniforms found")
	var conflicts := PackedStringArray()
	for local in locals.search_all(code):
		var id := local.get_string(1)
		if id in names:
			conflicts.append(id)
	t.check(conflicts.is_empty(), "stage light locals must not mask uniforms " + str(conflicts))

func _open(path: String, expected := true) -> Journey:
	var campaign := Journey.Campaign.new()
	campaign.open(path,true)
	var h := Journey.Ledger.new()
	if not t.check(h.setup(4819,campaign.hotel_path),"prepare isolated hotel"):
		return null
	campaign.check_hotel(h)
	var j := Journey.new()
	j.collection = true
	if not t.check(j.open(campaign,h) == expected and j.blocked != expected,"open status for "+path.get_file()):
		return null
	return j

func _model(collection := true) -> Journey:
	var j := Journey.new()
	j.profile = Journey.Campaign.new()
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819,"")
	j.started = true
	j.collection = collection
	j.kit = Journey.Kit.new(collection)
	j._bind()
	return j

# Lay out actual contiguous physical columns. For a complete contract use
# collect() for the final piece so its medal and held payment are genuine.
func _stage(j: Journey, room: int, amount: int) -> Dictionary:
	var f := Journey.Field.new()
	var total: int = Identity.TOTALS[room]
	if not t.check(f.setup(total,Identity.field_seed(room-2,0),{},true,true),"field "+Identity.key(room)):
		return {}
	var left := amount
	for i in f.remaining.size():
		var n := mini(left,f.remaining[i])
		f.remaining[i] -= n
		f.live_count -= n
		left -= n
		if not left:
			break
	j.visited |= 1 << room
	j._select(room)
	j.tour.removed = amount
	if amount == total:
		j.tour.removed -= 1
		if not t.check(j.tour.collect(1),"last physical pickup"):
			return {}
	j.tick(0.25)
	var data := f.snapshot()
	if room == 2:
		data.gallery_found = 7
		data.gallery_mask = 7
	if not t.check(j.sync(data),"synchronize "+Identity.key(room)):
		return {}
	return data

func _staged(j: Journey) -> Dictionary:
	var d := j._snapshot(false).duplicate(true)
	if j.collection:
		d.venues = Identity.manifest(d,{},Identity.STAGED)
		t.check(not d.venues.is_empty(),"valid staged Express manifest")
	d.format = Records.COLLECTION if j.collection else Records.VERSION
	return d

# Independently write a receipt, including unsupported and invalid test
# cases that the production writer must never be asked to manufacture.
func _slot(path: String, state: Dictionary, seq: int) -> String:
	var file := path.path_join("journey-%d.save" % (seq % 2))
	var data := state.duplicate(true)
	data.seq = seq
	var body := JSON.stringify(data,"",false,true)
	var f := FileAccess.open(file,FileAccess.WRITE)
	if not t.check(f != null,"create disposable generation %d" % seq):
		return ""
	f.store_line(body.sha256_text())
	f.store_string(body)
	f.close()
	return file

func _doors(j: Journey, back: int, next: int, can_return: bool) -> void:
	var doors := Doors.new()
	doors.setup(j.tour.stage,true,j)
	var expected_forward := "Confetti Works" if next == Identity.END else j.title(next)
	t.check(doors.target(doors.forward) == next and doors.target(doors.back) == back \
		and doors.forward.destination == expected_forward and doors.back.destination == j.title(back) \
		and doors.target(doors.lobby) == 0 and doors.lobby.unlocked and doors.back.unlocked == can_return,
		"destinations and return rights in "+j.title(j.current))
	t.check(doors.arrival(next).z < 0 and doors.arrival_yaw(next) == PI \
		and doors.arrival(back).z > 0 and absf(doors.arrival_yaw(back)) < 0.5,
		"inward landings follow itinerary")
	t.check(doors.refresh(j.removed(),j.tour.total(),true) == j.can_travel(next),"forward lock agrees with Journey")
	doors.free()

func _route(path: String) -> void:
	var j := _open(path)
	if not t.check(j != null and j.begin() and Identity.ORDER == ROUTE and not j.can_enter_factory() \
			and not j.record_proprietor_victory({"victory":true}),"fresh v3 and locked factory"):
		return
	for place in ROUTE.size():
		var room: int = ROUTE[place]
		var next: int = ROUTE[place+1] if place+1 < ROUTE.size() else Identity.END
		if not t.check(j.current == room and j.next_room() == next and not j.can_travel(next),
				"room %d begins locked at position %d" % [room,place+1]):
			return
		var total: int = Identity.TOTALS[room]
		if room < 2:
			j.hotel.fields[room].remove(PackedInt32Array(range(total)),total)
			j.tick(0.25)
		else:
			var snap := _stage(j,room,total)
			if snap.is_empty():
				return
			if room in [8,10,7]:
				snap.lost_key = true
				t.check(j.sync(snap) and j.kit.items.has("key%d" % (room+99)),"guest key stays on its physical room")
			t.check(j.tour.stage == room-2 and snap.seed == 4819+107*(room-2) \
				and bool(j.tour.medals & (1 << (room-2))) and j.clocks[room].removed == total,
				"physical stage, seed, medal and clock for "+Identity.key(room))
			_doors(j,ROUTE[place-1],next,true)
		if room == Identity.EXPRESS:
			t.check(not j.can_travel(Identity.END) and not j.can_enter_factory(),"Express opens only Aurora on a fresh run")
		if not t.check(j.can_travel(next) and not j.completed,"clear still needs deliberate travel"):
			return
		if room == Identity.FINAL:
			break
		if not t.check(j.travel(next),"cross to "+Identity.key(next)):
			return
		j = _open(path)
		if not j:
			return
	if not t.check(j.can_enter_factory() and not j.completed and j.checkpoint(),
			"Aurora unlocks Works before the deliberate exit"):
		return
	var stale := _open(path)
	if not t.check(stale != null and j.checkpoint() and not stale.travel(Identity.END) and not stale.completed,
			"failed exit rolls back the completion flag"):
		return
	var held := j.kit.pending()
	if not t.check(j.travel(Identity.END) and j.completed and j.finished_here() and j.current == Identity.FINAL \
			and not j.travel(Identity.END) and j.milestone.lifetime == 414001900 \
			and j.kit.pending() == held and j.tour.medals == 511,"single Last Stop without an extra field or payout"):
		return
	j = _open(path)
	if not j:
		return
	var prior := _open(path)
	if not t.check(j.completed and j.can_enter_factory() and not j.record_proprietor_victory({"victory":false}) \
			and j.record_proprietor_victory({"victory":true}) and not j.record_proprietor_victory({}) \
			and j.kit.pending() == held and j.kit.cash == 0,"one crown, no automatic sale"):
		return
	t.check(prior != null and not prior.record_proprietor_victory({}) and not prior.boss_defeated \
		and not prior.kit.items.has(Journey.CROWN),"stale factory checkpoint rolls back both victory and trophy")
	j = _open(path)
	if not t.check(j != null and j.boss_defeated and j.kit.items.has(Journey.CROWN) and j.travel(0) \
			and j.last_away == 7 and j.lobby_targets()[0] == 7 and j.can_travel(10) and j.can_travel(8),
			"cold trophy, most recent Lobby return and earlier visits"):
		return
	if not t.check(not j.restart(5000).is_empty() and not j.checkpoint(),
			"a new run retires the old writer"):
		return
	j = _open(path)
	t.check(j != null and j.current == 0 and not j.completed and not j.can_enter_factory() \
		and j.boss_defeated and j.kit.items.has(Journey.CROWN) and j.tour.medals == 511 \
		and j.kit.items.has("key106") and j.kit.items.has("key107") and j.kit.items.has("key109") \
		and j.visited == 1 and not j.can_travel(7) and j.rooms.is_empty(),"trophy and keys survive while route resets")

func _aurora(path: String) -> void:
	var old := _model()
	_stage(old,6,Identity.TOTALS[6])
	_stage(old,7,53)
	old.legacy_return = 7
	old.last_away = 6
	old.kit.deposit(6)
	var state := _staged(old)
	var source := _slot(path,state,1)
	var hash_before := FileAccess.get_sha256(source)
	var j := _open(path)
	if not t.check(j != null and j.imported and j.records.folder == path.path_join(Records.ROOT) \
			and not j.records.generation and j.current == 7 and j.removed() == 53 and j.kit.pending() == 7,
			"staged v2 is a read-only source, with held bag and partial Aurora"):
		return
	_doors(j,10,11,false)
	if not t.check(not j.travel(10) and not j.travel(11) and j.travel(0) and not j.can_travel(10) \
			and j.last_away == 7 and j.can_travel(7),"neither the back door nor Lobby unlocks unseen Express"):
		return
	var record := j.records._read(j.records.path(1))
	if not t.check(record.get("format") == 3 and record.venues.route == "aurora" \
			and not record.venues.proof.is_empty() and record.venues.proof.terms.is_empty() \
			and j._restore(record,true),"navigation proof without economic terms survives v3"):
		return
	var bad := record.duplicate(true)
	bad.kit.split_tail = 1
	t.check(not j._restore(bad,true),"a navigation proof cannot authorize a split tail")
	bad = record.duplicate(true)
	bad.kit.former_power = 50
	t.check(not j._restore(bad,true),"a navigation proof cannot authorize a historical motor")
	j = _open(path)
	if not t.check(j != null and j.travel(6) and not j.can_travel(9) and j.travel(0) and j.last_away == 6 \
			and j.travel(5) and j.can_travel(8) and j.travel(8) and j.kit.pending() == 7,
			"an old departure into Orbital offers Ember and keeps the last actual Lobby target"):
		return
	t.check(FileAccess.get_sha256(source) == hash_before and not FileAccess.file_exists(path.path_join("journey-0.save")),
		"both original slot positions untouched after repeated writes")

func _prior_clear(path: String) -> void:
	var old := _model()
	_stage(old,7,Identity.TOTALS[7])
	_stage(old,10,Identity.TOTALS[10])
	_slot(path,_staged(old),1)
	var j := _open(path)
	if not t.check(j != null and j.can_enter_factory() and not j.completed and j.travel(7) \
			and j.removed() == Identity.TOTALS[7] and j.can_travel(11) and j.travel(11),
			"previously cleared Aurora needs only its deliberate exit"):
		return
	j = _open(path)
	t.check(j != null and j.completed and j.kit.count == 2 and j.milestone.lifetime == 200000000 \
		and j.rooms["7"].seed == 5354 and j.rooms["10"].seed == 5675,"two distinct 100M fields, no reclean")

func _express(path: String) -> void:
	var old := _model()
	_stage(old,10,Identity.TOTALS[10])
	old.completed = true
	var source := _slot(path,_staged(old),1)
	var before := FileAccess.get_sha256(source)
	var j := _open(path)
	if not t.check(j != null and j.completed and j.finished_here() and not j.cleared_aurora_this_run() \
			and j.can_enter_factory() and not j.can_travel(11) and j.checkpoint(),
			"completed Express keeps Last Stop and Works"):
		return
	j = _open(path)
	if not t.check(j != null and j.completed and j.travel(7) and not j.can_travel(11) and j.travel(10) \
			and j.completed and j.kit.count == 1 and not j.kit.cash and j.milestone.lifetime == 100000000,
			"Aurora remains optional without a second ending or reward"):
		return
	t.check(not j.restart(5001).is_empty() and FileAccess.get_sha256(source) == before,
		"restart never publishes into the old campaign")

func _legacy(path: String) -> void:
	var old := _model(false)
	old.kit.levels.vacuum = 1
	old.kit.levels.tips = 1
	old.kit.levels.overdrive = 1
	old.kit.carry = 900000
	old.kit.split_tail = 999
	old.kit.split_tips = 1
	if not t.check(old.kit._configure() and old.kit.belt.activate("overdrive") and old.kit.deposit_hotel(3,0) \
			and old.kit.deposit(2),"stage v1 mixed bag and live overdrive"):
		return
	old.kit.hotel_due = 15
	var original := _slot(path,_staged(old),1)
	var before := FileAccess.get_sha256(original)
	var j := _open(path)
	if not t.check(j != null and j.kit.hotel_due == 15 and j.kit.split_tail == 999 and j.kit.carry == 900000 \
			and j.kit.belt.slot("overdrive").active and j.checkpoint(),"v1 held rates and cast copied once"):
		return
	var due := j.kit.pending()
	j = _open(path)
	if not t.check(j != null and j.kit.pending() == due and j.kit.unload() == due and j.checkpoint(),
			"first v3 sale keeps the exact promised quote"):
		return
	j = _open(path)
	t.check(j != null and not j.kit.unload() and not j.kit.split_tail and j.kit.cash == due \
		and FileAccess.get_sha256(original) == before,"no second settlement and no write to v1")

func _split(path: String) -> void:
	var h := Journey.Ledger.new()
	if not t.check(h.setup(4819,path),"fresh split shift"):
		return
	h.cash = 42
	h.campaign_started = true
	var tour := Journey.Tour.new()
	tour.root = path.path_join("grand-tour-v1")
	tour.cash = 7
	if not t.check(h.save_game() and tour.save({}),"write separate hotel and Tour fixtures"):
		return
	var shift := path.path_join("shift-1.save")
	var hall := tour.root.path_join("tour-1.save")
	var hashes := [FileAccess.get_sha256(shift),FileAccess.get_sha256(hall)]
	var j := _open(path)
	if not t.check(j != null and j.kit.cash == 49 and j.checkpoint(),"split wallets imported exactly once"):
		return
	j = _open(path)
	t.check(j != null and j.kit.cash == 49 and j._snapshot().venues.proof.split \
		and hashes == [FileAccess.get_sha256(shift),FileAccess.get_sha256(hall)],"both split sources unchanged")

func _source_race(path: String) -> void:
	var d := _staged(_model())
	_slot(path,d,1)
	var j := _open(path)
	d.kit.cash = 23
	d.hotel.cash = 23
	_slot(path,d,2)
	if not t.check(j != null and not j.checkpoint() and not FileAccess.file_exists(j.records.path(1)),
			"source changed between validation and first publication"):
		return
	j = _open(path)
	t.check(j != null and j.kit.cash == 23 and j.checkpoint(),"reopen selects the new source once")

func _refusal(path: String, kind: String) -> void:
	var valid := _staged(_model())
	var older := _slot(path,valid,1)
	var newer := valid.duplicate(true)
	if kind == "unknown":
		newer.format = 77
	elif kind == "bad-wallet":
		newer.hotel.pending = 1
	elif kind == "future-route":
		newer.venues.route = "unknown"
	var bad := _slot(path,newer,2)
	if kind == "unreadable":
		var f := FileAccess.open(bad,FileAccess.WRITE)
		f.store_string("torn")
		f.close()
	var hashes := [FileAccess.get_sha256(older),FileAccess.get_sha256(bad)]
	var j := _open(path,false)
	t.check(j != null and not j.begin() and not j.checkpoint() and not j.records.generation \
		and hashes == [FileAccess.get_sha256(older),FileAccess.get_sha256(bad)],"refuse v2 fallback on "+kind)
	# A damaged v3 also blocks any attempt to import a usable v2 again.
	_slot(path,valid,2)
	j = _open(path)
	if not t.check(j != null and j.checkpoint(),"publish known v3 before "+kind):
		return
	older = j.records.path(1)
	newer = j.records._read(older)
	if kind == "unknown":
		newer.format = 77
	elif kind == "bad-wallet":
		newer.hotel.pending = 1
	elif kind == "future-route":
		newer.venues.route = "unknown"
	bad = _slot(j.records.folder,newer,2)
	if kind == "unreadable":
		var f := FileAccess.open(bad,FileAccess.WRITE)
		f.store_string("torn")
		f.close()
	hashes = [FileAccess.get_sha256(older),FileAccess.get_sha256(bad)]
	j = _open(path,false)
	t.check(j != null and not j.checkpoint() and not j.records.generation \
		and hashes == [FileAccess.get_sha256(older),FileAccess.get_sha256(bad)],"refuse v3 fallback on "+kind)

func _passage(path: String) -> void:
	var old := _model()
	var paper := _stage(old,Games.TIDAL,17)
	var sites := [0,528,640,false]
	old.rooms["9"].service = sites.duplicate()
	old.milestone.credit_service(9,1168,0)
	old.kit.deposit(4)
	old.kit.cash = 321
	var original := _slot(path,_staged(old),1)
	var hash_before := FileAccess.get_sha256(original)
	var j := _open(path)
	if not t.check(j != null and j.travel(0,paper) and not paper.has("service") and j.travel(9),
			"paper-only Lobby detour before the first game"):
		return
	j = _open(path)
	if not t.check(j != null and j.tour.saved_field.service == sites and not j.tour.saved_field.has("activities"),
			"cold legacy counters remain on Tidal"):
		return
	var old_marks := j.milestone.snapshot()
	var wallet := j.kit.snapshot()
	var seq := j.records.generation
	var bad := paper.duplicate(true)
	bad.service = [0,0,0,true]
	t.check(not j.checkpoint(bad) and not j.commit_service_pickup(0) and j.records.generation == seq \
		and j.tour.saved_field.service == sites and not j.kit.items.has("impeller") \
		and j.milestone.snapshot() == old_marks,"refuse invented pickups and prize before any mask")
	var win := paper.duplicate(true)
	win.activities = 3
	if not t.check(j.checkpoint(win) and j.checkpoint(paper) and j.tour.saved_field.service == sites \
			and j.tour.saved_field.activities == 3 and not j.checkpoint(bad),"a win never changes the service array"):
		return
	win.activities = 15
	t.check(not j.checkpoint(win),"cannot skip the final activity")
	win.activities = 7
	if not t.check(j.checkpoint(win) and not j.kit.items.has("impeller"),"three wins wait for a separate claim"):
		return
	var stale := _open(path)
	win.activities = 15
	if not t.check(stale != null and j.checkpoint() and not stale.checkpoint(win),"interrupted claim cannot publish"):
		return
	j = _open(path)
	if not t.check(j != null and not j.kit.items.has("impeller") and j.checkpoint(win) and j.checkpoint(win),
			"retry claim and replay"):
		return
	j = _open(path)
	t.check(j != null and j.kit.items == {"impeller":true} and j.tour.saved_field.service == sites \
		and j.kit.snapshot() == wallet and j.milestone.snapshot() == old_marks \
		and old_marks.marks[Identity.side_mark(9)] == 752 and FileAccess.get_sha256(original) == hash_before,
		"one Impeller, same bag, cash, lifetime and historical side mark")

func _rewards(path: String) -> void:
	var old := _model()
	_stage(old,Games.ORBIT,0)
	old.rooms["6"].service = [0,0,0,true]
	old.milestone.credit_service(6,0,0)
	old.kit.items.lens = true
	_stage(old,Games.EXPRESS,0)
	old.rooms["10"].service = [640,470,0,false]
	old.milestone.credit_service(10,1110,0)
	var valid := _staged(old)
	var older := _slot(path,valid,1)
	var bad := valid.duplicate(true)
	bad.wall.erase("lens")
	var newer := _slot(path,bad,2)
	var hashes := [FileAccess.get_sha256(older),FileAccess.get_sha256(newer)]
	var refused := _open(path,false)
	t.check(refused != null and not refused.checkpoint() \
		and hashes == [FileAccess.get_sha256(older),FileAccess.get_sha256(newer)],
		"inherited service claim requires a wall item even with no activity mask")
	_slot(path,valid,2)
	var j := _open(path)
	if not j:
		return
	var coach := j.tour.saved_field.duplicate(true)
	coach.activities = 5
	if not t.check(Games.bits(10,j.tour.saved_field) == 4 and j.checkpoint(coach),"third-only Express coach keeps its bit"):
		return
	j = _open(path)
	if not t.check(j != null and j.tour.saved_field.activities == 5 and j.tour.saved_field.service == [640,470,0,false],
			"cold Express activities and counters stay independent"):
		return
	var ember := _stage(j,Games.EMBER,0)
	j.tour.temper = Temper.FITTED
	if not t.check(j.checkpoint(ember) and j._restore(j._snapshot(),true),"purchased Sunfire can predate all games"):
		return
	ember.activities = 7
	if not t.check(not j.kit.level("shock") and j.checkpoint(ember),"three Ember games fit Sunfire without Q"):
		return
	var first := j.records.path(j.records.generation%2)
	var before := FileAccess.get_sha256(first)
	for temper in [Temper.NONE,Temper.STAMPED]:
		bad = j._snapshot().duplicate(true)
		bad.travel.temper = temper
		t.check(not j._restore(bad,true) and not j._restore(bad) and j.tour.temper == Temper.FITTED \
			and FileAccess.get_sha256(first) == before,"reject missing finish without changing the good slot")
	j = _open(path)
	if not t.check(j != null and j.tour.temper == Temper.FITTED and not j.has_star_finish(),"cold Ember win"):
		return
	j.visited |= 2
	var star := _stage(j,Games.NEON,0)
	star.activities = 4
	j.kit.cash = 1000
	if not t.check(j.buy("vacuum") and j.buy("motor") and j.checkpoint(star) and j.has_star_finish() and j.travel(0),
			"Star Pinball travels to the hotel"):
		return
	j = _open(path)
	if not t.check(j != null and j.has_star_finish() and j.buy("motor") and j.has_star_finish() \
			and j.travel(1) and j.has_star_finish(),"both hotel rooms and a motor upgrade keep the star"):
		return
	if not t.check(not j.restart(5002).is_empty(),"New Game after winning a part"):
		return
	j = _open(path)
	t.check(j != null and j.kit.items.has("lens") and not j.has_star_finish() and j.tour.temper == Temper.NONE \
		and j.rooms.is_empty(),"wall items survive cleared activity masks and reset finishes")
