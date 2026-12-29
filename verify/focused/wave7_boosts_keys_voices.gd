extends SceneTree
## Hard regression checks for Wave 7 systems:
## - Modular persistent BoostRegistry / BoostManager / BoostHud / BoostFxOverlay
## - 9 bespoke Blender Room Keys + KeyLore + random unowned free Store upgrade
## - Spotify-style Smart Shuffle (no-repeat-last-3) across 144 new voice lines & subtitles

const Fixture = preload("res://verify/focused/fixture.gd")
const BoostRegistry = preload("res://game/campaign/boost_registry.gd")
const BoostManager = preload("res://game/campaign/boost_manager.gd")
const Garden = preload("res://game/scale/maps/winter/works.gd")
const BoostHud = preload("res://ui/boost_hud.gd")
const BoostFxOverlay = preload("res://ui/boost_fx_overlay.gd")
const KeyLore = preload("res://game/campaign/key_lore.gd")
const Kit = preload("res://game/campaign/supplies.gd")
const CleanerVoice = preload("res://game/cleaner_voice.gd")
const NarratorVoice = preload("res://game/narrator_voice.gd")
const TourAudio = preload("res://game/scale/tour_audio_director.gd")
const HotelAudio = preload("res://game/campaign/voice_director.gd")
const GalleryVoice = preload("res://game/campaign/gallery_voice.gd")
const ShiftSubtitles = preload("res://ui/shift_subtitles.gd")

var t := Fixture.new("wave7-boosts-keys-voices")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_check_boost_system()
	_check_garden_glass()
	_check_keys_and_free_upgrades()
	await _check_key_cards()
	await _check_dialogue_turns()
	await _check_smart_shuffle_voices()
	t.finish(self)

func _check_boost_system() -> void:
	for icon_name: String in ["boost_speed.png", "boost_reach.png", "boost_power.png", "boost_venue.png", "boost_all.png"]:
		var path := "res://assets/art/boosts/" + icon_name
		var tex := ResourceLoader.load(path) as Texture2D
		t.check(tex != null and tex.get_width() == 256 and tex.get_height() == 256, "boost sprite loads at 256x256: " + icon_name)
	var bm := BoostManager.new()
	t.check(not bm.is_boosted() and bm.active_list().is_empty(), "BoostManager starts empty")
	bm.grant(&"fruit_tonic", 10.0)
	bm.grant(&"leaf_tonic", 12.0)
	t.check(bm.is_boosted() and bm.active_list().size() == 2, "multiple boosts stack cleanly")
	t.check(bm.total_speed_pct() >= 60 and bm.total_reach_m() >= 0.79, "fruit + leaf totals apply speed and reach")
	bm.tick(2.0, false)
	t.check(is_equal_approx(bm.remaining(&"fruit_tonic"), 10.0), "boost timer pauses when not in active play")
	bm.tick(2.0, true)
	t.check(is_equal_approx(bm.remaining(&"fruit_tonic"), 8.0), "boost timer ticks down during active play")
	t.check(bm.boost_intensity() > 0.0, "boost intensity ramps up when active")
	# Custom plop-in boost registration
	BoostRegistry.register(&"test_custom_turbo", {
		"label": "Test Turbo", "icon": "res://assets/art/boosts/boost_all.png",
		"color": Color("ffe177"), "speed_pct": 25, "power_pct": 25, "reach_m": 0.2,
		"duration": 5.0, "vfx_tag": &"all"
	})
	bm.grant(&"test_custom_turbo")
	t.check(bm.has(&"test_custom_turbo"), "custom plop-in boost registers and grants cleanly")
	BoostRegistry.unregister(&"test_custom_turbo")
	var hud := BoostHud.new()
	root.add_child(hud)
	hud.bind(bm)
	hud._process(0.1)
	t.check(hud.visible and hud.get_child_count() == 3, "BoostHud shows all active boosts")
	var fx := BoostFxOverlay.new()
	root.add_child(fx)
	fx.update_fx(0.1, bm.boost_intensity(), bm.primary_vfx_tag(), 1.0, false)
	t.check(fx.visible, "BoostFxOverlay activates with active boost")
	bm.clear()
	hud._process(0.5)
	hud._process(0.0)
	t.check(not bm.is_boosted() and not hud.visible, "clearing boosts resets manager and hides BoostHud")
	hud.queue_free()
	fx.queue_free()

func _check_garden_glass() -> void:
	# Entering the garden with a running boost must rebuild the right glass
	# on the vacuum, including the time left in it.
	var field := preload("res://game/scale/field.gd").new()
	if not t.check(field.setup(3000000, 4926, {}, true, true), "Winter Garden floor loads"):
		return
	Garden.register()
	for i in Garden.COUNT:
		var boosts := BoostManager.new()
		boosts.grant(Garden.BOOSTS[i])
		boosts.tick(Garden.SECONDS / 2.0)
		var vacuum := Node3D.new()
		var works := Garden.new()
		works.setup({"journey": {"boosts": boosts}, "upgrades": {"_model": vacuum}}, field, true, true)
		var glass := vacuum.get_node_or_null("JuiceGlass") as Node3D
		var label: String = Garden.NAMES[i]
		t.check(works._head is MeshInstance3D and works._wheel is MeshInstance3D
				and works._stand_sap != null and works._stand_sap.mesh != null, "press can fill the glass for " + label)
		t.check(glass != null and glass.visible and works._glass_sap != null and works._glass_sap.mesh != null
				and is_equal_approx(works._glass_sap.scale.y, 0.5), "half-full glass restored for " + label)
		var charms := works._charms.filter(func(charm: Node3D) -> bool: return charm.visible)
		t.check(charms.size() == 1 and charms[0].name == "GlassCharm%d" % i
				and charms[0].mesh != null, "only the active juice charm shows for " + label)
		boosts.tick(Garden.SECONDS / 2.0)
		works._pose_glass(0.0)
		t.check(glass != null and not glass.visible, "empty glass disappears for " + label)
		works.free()
		vacuum.free()

func _check_key_cards() -> void:
	var cards := preload("res://game/discoveries.gd").new()
	root.add_child(cards)
	for stage in 9:
		for replay in [false, true]:
			cards.reduced_motion = replay
			if replay:
				cards.service_part(KeyLore.load_model(stage), KeyLore.title(stage), cards.KEY_BENEFIT,
						KeyLore.hint(stage), 0.0, false, true)
			else:
				cards.guest_key(KeyLore.load_model(stage), stage, 0, 0.0, false, false,
						false, false, "Second Wind Tier 10", true)
			await process_frame
			var bottom := cards.current.button.position.y
			var fits := cards.current.button.text == ("OK" if replay else "Equip upgrade")
			var lines := 0
			for child in cards.current.panel.get_children():
				if child is Label and child.theme_type_variation in [&"Display", &"Heading", &"BodyDark"]:
					lines += 1
					fits = fits and child.get_rect().end.y < bottom and child.get_visible_line_count() == child.get_line_count()
			t.check(fits and lines == 3, "Room %d %s text clears its action button" % [101 + stage, "wall" if replay else "offer"])
			if replay:
				var view := cards.current
				var pose := view.pivot.transform
				await process_frame
				t.check(view.clock == 0.0 and not view.sparks.visible and view.panel.modulate.a == 1.0
						and pose.is_equal_approx(view.pivot.transform) and view.pivot.scale.is_equal_approx(Vector3.ONE),
						"reduced motion settles instantly on key "+str(stage))
				view.rotate_model(0.2,0.1)
				t.check(not pose.is_equal_approx(view.pivot.transform), "manual rotation remains available")
			else:
				t.check(cards.current.is_processing(), "regular key reveal still animates")
			cards.current.dismiss()
	cards.queue_free()
	await process_frame

func _check_keys_and_free_upgrades() -> void:
	for stage in range(9):
		var model := KeyLore.load_model(stage)
		t.check(model != null, "unique Blender room key loads for stage %d" % stage)
		if model != null:
			model.free()
		t.check(not KeyLore.title(stage).is_empty() and KeyLore.hint(stage).length() in range(10, 70),
			"KeyLore has a title and one short line for stage %d" % stage)
	var kit := Kit.new(true)
	kit.cash = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# Before vacuum is owned, eligible free upgrades must NEVER require vacuum!
	var pre_vac := kit.eligible_free_upgrades()
	t.check(not pre_vac.is_empty(), "pre-vacuum has valid eligible upgrades")
	for id: String in pre_vac:
		t.check(not kit.requires_vacuum(id), "pre-vacuum eligible list never includes vacuum-gated id: " + id)
	t.check(pre_vac==["bag","walk","sprint"] and kit.preview_upgrade("motor").is_empty(),
			"only the three cheapest available steps qualify before the vacuum")
	t.check(kit.grant_free_upgrade("vacuum") and kit.eligible_free_upgrades()==["motor","bag","luck"],
			"the first tune enters the cheapest three at $20")
	var pick := kit.pick_random_free_upgrade(rng)
	if not t.check(pick.get("id") in ["motor","bag","luck"] and pick==kit.preview_upgrade(pick.id),
			"the random prize quotes a real available fitting"):
		return
	t.check(kit.grant_free_upgrade(pick.id,pick.step) and kit.step_index(pick.id)==pick.step+1 and kit.cash==0,
			"a prize advances only the quoted step at zero cost")
	var fitted := kit.snapshot()
	t.check(not kit.grant_free_upgrade(pick.id,pick.step) and kit.snapshot()==fitted,"no replay of the same card")
	# Exhaust the real next steps, including the final two and final single choice.
	while not kit.eligible_free_upgrades().is_empty():
		var choices := kit.eligible_free_upgrades()
		var eligible: Array[String] = []
		for id: String in Kit.Trial.EQUIPMENT:
			if kit.price(id)>=0 and not kit.requires_vacuum(id):
				eligible.append(id)
		eligible.sort_custom(func(a,b): return kit.price(a)<kit.price(b) or (
				kit.price(a)==kit.price(b) and Kit.Trial.EQUIPMENT.find(a)<Kit.Trial.EQUIPMENT.find(b)))
		var next := kit.pick_random_free_upgrade(rng)
		if not t.check(choices==eligible.slice(0,3) and next.get("id") in choices
				and kit.grant_free_upgrade(next.id,next.step) and kit.step_index(next.id)==next.step+1,
				"one of the cheapest three advances exactly once"):
			return
	t.check(kit.eligible_free_upgrades().is_empty() and kit.pick_random_free_upgrade(rng).is_empty()
			and Kit.Trial.EQUIPMENT.all(func(id): return kit.step_index(id)==kit.step_count(id)),
			"maxed shop returns empty eligible list (never duplicates owned upgrades)")
	t.check(not kit.grant_free_upgrade("wide"), "grant_free_upgrade rejects already-maxed upgrade")

func _check_dialogue_turns() -> void:
	var host := Node.new()
	root.add_child(host)
	var audio := TourAudio.new()
	audio.setup(host, null, {}, func(_id: StringName) -> void: pass)
	audio.voices = GalleryVoice.new()
	host.add_child(audio.voices)
	audio.resume()
	t.check(audio.story.play_extra_category("key") and audio.speaking(), "a live key reaction owns the voice bus")
	audio.voices.place(2)
	audio._advance_voices(0.1)
	t.check(audio.voices.queue.size() == 1 and not audio.voices.is_speaking(), "a new portrait waits for the key narrator")
	audio.story.speaker.stop()
	audio._advance_voices(0.1)
	t.check(audio.voices.queue.size() == 1, "the narrator caption also has time to finish")
	audio.story.story_tick(audio.story.story_left)
	audio._advance_voices(0.1)
	t.check(audio.voices.current_id == &"place_broom" and audio.speaking(), "portrait line follows exactly once")
	audio.voices.clear()
	_check_tour_clear_reactions(audio)
	audio.journey = TourAudio.Journey.new()
	audio.journey.hotel = TourAudio.Journey.Ledger.new()
	var captions := TourAudio.Subtitles.new()
	host.add_child(captions)
	t.check(audio.story.play_extra_category("clear"), "a cleared floor starts its closing line")
	audio.cleaner.queue_line(&"ending", 0.05)
	var remaining := audio.story.story_left
	audio.pause(false, true, null, null)
	audio.finish_line(0.1, captions, true)
	t.check(audio.story.speaker.playing and not audio.story.speaker.stream_paused
			and is_equal_approx(audio.story.story_left, remaining - 0.1)
			and captions.visible and captions.line.text == audio.story.story_caption(),
			"the report lets the current voice and its caption finish together")
	audio.pause(false, false, null, null)
	audio.finish_line(0.2, captions, false)
	t.check(audio.story.speaker.stream_paused and is_equal_approx(audio.story.story_left, remaining - 0.1),
			"a normal pause freezes both clocks")
	audio.resume()
	audio.story.speaker.stop()
	audio.finish_line(remaining, captions, true)
	t.check(not captions.visible and audio.cleaner.pending_id == &"" and not audio.cleaner.speaker.playing,
			"a report drops the unplayed reaction")
	audio.story.clear()
	audio.cleaner.clear()
	var hotel := HotelAudio.new(audio.cleaner, audio.story, audio.voices, null, audio.music, audio.sound)
	hotel.update(0.1, true, false, false)
	hotel.update(91.0, true, false, false)
	hotel.on_boost_picked()
	hotel.update(0.1, true, false, false)
	var left := audio.story.story_left
	t.check(left > 0.0 and not audio.story.story_caption().is_empty(), "Hotel boost caption begins")
	audio.story.set_active(false)
	hotel.update(1.0, true, false, false)
	t.check(audio.story.story_left == left, "paused boost keeps its remaining time")
	audio.story.set_active(true)
	audio.story.speaker.stop()
	hotel.update(left + 0.1, true, false, false)
	t.check(audio.story.story_caption().is_empty(), "the finished boost no longer hides later subtitles")
	hotel.on_boost_picked()
	hotel.update(0.1, true, false, false)
	t.check(not audio.story.story_busy(), "every other boost passes without a word")
	hotel.update(91.0, true, false, false)
	hotel.on_upgrade_bought()
	hotel.update(0.1, true, false, false)
	t.check(not audio.story.story_busy(), "a line that is switched off stays quiet")
	hotel.on_boost_picked()
	hotel.update(0.1, true, false, false)
	t.check(audio.story.story_busy() and audio.story.queue_cue(&"station_unload", 0.0), "second reaction can precede new advice")
	t.check(audio.story.skip() and not audio.story.story_busy() and not audio.story.speaker.playing
			and audio.story.pending_id == &"station_unload" and not audio.story.is_seen(&"station_unload"),
			"skip only dismisses the playing reaction")
	host.queue_free()
	await process_frame

func _check_tour_clear_reactions(audio: TourAudio) -> void:
	var tour := TourAudio.Tour.new()
	tour.removed = tour.total() - 1
	audio.enter_room(tour, 0, false)
	audio._reaction = ""
	audio._advance_story(0.1, tour, 0, false, 1.0)
	t.check(audio.cleaner.pending_id == &"", "a resumed partial floor still has work left")
	audio._reaction = "nar_room_sunrise"
	tour.removed += 1
	audio.on_collection(tour, false, true)
	audio._advance_story(0.1, tour, 0, true, 1.0)
	t.check(audio.cleaner.pending_id in audio.cleaner.CLEAR_LINES,
			"the final vacuum pull queues one shuffled clear instead of the Hotel ending")
	t.check(audio._reaction.is_empty(), "a delayed introduction cannot ask for work already finished")
	audio.cleaner.clear()
	audio._advance_story(0.1, tour, 0, true, 1.0)
	t.check(audio.cleaner.pending_id == &"", "a finished line cannot requeue on the next tick")
	audio.journey = TourAudio.Journey.new()
	audio.journey.collection = true
	audio.journey.hotel = TourAudio.Journey.Ledger.new()
	tour.stage = 8
	tour.removed = tour.total()
	audio.enter_room(tour, 0, false)
	t.check(audio._arrival_line == &"" and audio._reaction.is_empty(),
			"a restored clean Express skips first-visit directions even without voice history")
	audio._advance_story(0.1, tour, 0, true, 1.0)
	t.check(audio.cleaner.pending_id == &"" and audio._clear_line_played,
			"revisiting a cleared hall does not replay victory or queue a victory follow-up")
	tour.removed -= 1
	audio.enter_room(tour, 0, false)
	t.check(audio._arrival_line == &"story_express", "an unfinished first visit still gets its arrival line")
	audio.journey = null
	tour.removed += 1
	audio._advance_story(0.1, tour, 0, true, 1.0)
	t.check(audio.cleaner.pending_id in audio.cleaner.CLEAR_LINES, "a last skill hit can still earn a clear")
	audio.cleaner.clear()
	audio.story.clear()

func _check_smart_shuffle_voices() -> void:
	var cleaner := CleanerVoice.new()
	root.add_child(cleaner)
	await process_frame
	cleaner.set_active(true)
	cleaner.set_room_key("")
	var picked_ids: Array[StringName] = []
	cleaner.line_started.connect(func(id: StringName): picked_ids.append(id))
	var no_recent_repeat := true
	for i in range(40):
		cleaner.quiet_left = 0.0
		cleaner.speaker.stop()
		cleaner.story_left = 0.0
		cleaner.pending_id = &""
		cleaner.on_collection(false)
	t.check(picked_ids.size() == 40, "40 general bark picks succeeded")
	for i in range(picked_ids.size()):
		for back in range(1, mini(4, i + 1)):
			if picked_ids[i] == picked_ids[i - back]:
				no_recent_repeat = false
	t.check(no_recent_repeat, "general barks obey Spotify-style no-repeat-last-3 smart shuffle")
	# Check room-cleared smart shuffle
	var clear_ids: Array[StringName] = []
	var clear_ok := true
	for i in range(20):
		cleaner.speaker.stop()
		cleaner.story_left = 0.0
		cleaner.pending_id = &""
		var before := picked_ids.size()
		cleaner.play_room_cleared()
		cleaner.update(0.35, false)
		if picked_ids.size() > before:
			clear_ids.append(picked_ids.back())
	for i in range(clear_ids.size()):
		for back in range(1, mini(4, i + 1)):
			if clear_ids[i] == clear_ids[i - back]:
				clear_ok = false
	t.check(clear_ok and clear_ids.size() == 20, "room-cleared lines obey no-repeat-last-3 smart shuffle")
	# Verify subtitle coverage for sample Neon + Muse IDs across every category
	var cleaner_samples: Array[StringName] = [
		&"bark_neon_01", &"bark_muse_01", &"room_winter_02", &"room_aurora_05",
		&"mg_neon_kart_a", &"mg_foundry_glassworks_a", &"clear_01", &"clear_08"
	]
	for sid in cleaner_samples:
		t.check(not CleanerVoice.caption_for(sid).is_empty(), "cleaner caption exists for " + str(sid))
	var narrator_samples: Array[StringName] = [
		&"nar_room_winter", &"nar_key_01", &"nar_clear_04", &"nar_boost_03"
	]
	for sid in narrator_samples:
		t.check(not NarratorVoice.caption_for(sid).is_empty(), "narrator caption exists for " + str(sid))
	cleaner.speaker.stop()
	cleaner.queue_free()
	await process_frame
	# Sixty rapid replacements leave old streams queued on the mixer.
	# Use the same wall-clock drain as the game when closing a session.
	await TourAudio.Sounds.drain(self)
