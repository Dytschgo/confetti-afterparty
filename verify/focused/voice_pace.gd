extends SceneTree
## Advance the production voice directors with a normal sequence of room events.
## Only the audio device clock is simulated. Stop each real player at its MP3 length.
const Fixture = preload("res://verify/focused/fixture.gd")
const TourAudio = preload("res://game/scale/tour_audio_director.gd")
const Hotel = preload("res://game/campaign/voice_director.gd")
const Boss = preload("res://game/factory/boss/boss_audio.gd")
const NeonShow = preload("res://game/scale/deliveries/neon_show.gd")
const STEP := 0.1
var t := Fixture.new("voice-pace")
var room := 0
var ends := {}
var last_end := -100.0
var count := 0
var run := 0
var longest := 0
var errors := PackedStringArray()

# Only the room state used by the Neon cannons. Fire the real opening shot.
class Arena extends Node3D:
	var _audio: TourAudio
	var tour: TourAudio.Tour
	var field := {"live_count":0}
	var arena_show: Node
	var volume := 0.75

class Works extends "res://game/factory/factory_host.gd":
	func _ready() -> void:
		_low = true
		_start_valley(0)

func _initialize() -> void:
	_test.call_deferred()

func _test() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or t.work_dir("pace").is_empty():
		quit(2)
		return
	for i in 13:
		room = i
		count = 0
		longest = 0
		last_end = -100.0
		ends.clear()
		errors.clear()
		var seconds := 180 if i < 2 or i >= 11 else 270
		if i < 11:
			_hall(seconds)
		else:
			_finale(seconds)
		print("SUMMARY %d %d %d %.2f %d" % [room,seconds,count,count*60.0/seconds,longest])
		t.check(count > 0 and longest <= 2 and errors.is_empty(), "place %d pacing %s" % [i,errors])
	_check_bloom()
	_check_encore(false)
	_check_encore(true)
	_check_ocean()
	# The dummy device drains the final MP3 on wall time even with fixed FPS.
	var until := Time.get_ticks_msec()+400
	while Time.get_ticks_msec() < until:
		await process_frame
		OS.delay_msec(8)
	t.finish(self)

func _finish(now: float) -> void:
	for player: AudioStreamPlayer in ends.keys():
		if now >= ends[player]:
			player.stop()
			ends.erase(player)

func _sample(now: float, players: Array) -> void:
	for player: AudioStreamPlayer in players:
		if not player.playing or ends.has(player):
			continue
		var id := player.stream.resource_path.get_file().get_basename()
		var gap := now-last_end
		var end := now+player.stream.get_length()
		print("LINE %d %.2f %.2f %s" % [room,now,end,id])
		if not ends.is_empty() or gap < -0.001:
			errors.append("overlap at "+id)
		if room < 12 and gap < 1.999:
			errors.append("short gap at "+id)
		var guide := room == 0 and id in ["hand_pickup","station_unload","buy_vacuum","vacuum_sweep","vacuum"]
		var ending := room == 12 and id == "boss_victory"
		var answer := count == 1 and id == str(TourAudio.ARRIVAL_LINES.get(room-2,""))
		var encore := room == 5 and id in ["encore_protest","encore_bonus"]
		if gap < 59.999 and not (guide or ending or answer or encore):
			errors.append("early remark "+id)
		ends[player] = end
		last_end = end
		count += 1
		run = run+1 if gap < 8.0 else 1
		longest = maxi(longest,run)

func _hall(seconds: int) -> void:
	var host := Node.new()
	root.add_child(host)
	var a := TourAudio.new()
	a.setup(host,null,{},a.on_story_line)
	a.voices = TourAudio.Voices.new()
	host.add_child(a.voices)
	a.resume()
	var tour := TourAudio.Tour.new()
	var h: Hotel
	var ledger := Hotel.Ledger.new()
	if room < 2:
		ledger.setup(4819,"")
		ledger.room = room
		h = Hotel.new(a.cleaner,a.story,a.voices,null,a.music,a.sound)
		h.greet(ledger)
		if room == 1:
			a.cleaner.queue_line(&"dance",1.65)
	else:
		a.journey = TourAudio.Journey.new()
		a.journey.collection = true
		a.journey.hotel = ledger
		a.journey.started = true
		a.journey.factory_unlocked = true
		tour.stage = room-2
		a.pace.rng.seed = 4819+room
		a.enter_room(tour,0,false)
	a.cleaner.pace.rng.seed = 4819+room
	a.cleaner.rng.seed = 4819+room
	a.story._rng.seed = 4819+room
	a.cleaner.quiet_left = 68.0
	var players := [a.cleaner.speaker,a.story.speaker,a.voices.speaker,a.commentator]
	var games := 0
	for tick in seconds*10:
		var now := tick*STEP
		_finish(now)
		if room < 2:
			if room == 0:
				match tick:
					180: a.story.queue_cue(&"station_unload",0.25)
					330: a.story.queue_cue(&"buy_vacuum",0.9)
					490:
						a.story.queue_cue(&"vacuum_sweep",0.25,false,true)
						a.cleaner.queue_line(&"vacuum",0.4)
			else:
				match tick:
					350: a.cleaner.queue_line(&"skate",0.45)
					800: a.cleaner.queue_line(&"remote",0.45)
					870: a.cleaner.queue_line(&"fan",0.4)
					1680: a.cleaner.queue_line(&"ending",1.0)
			if tick == 960: h.on_boost_picked()
			if tick == 1280: h.on_key_found()
			h.update(STEP,false,false,false)
			if tick%20 == 0: a.cleaner.on_collection(a.story.suppresses_ambient())
		else:
			if room == 3 and tick == 1850: a.on_hall_event(&"garden_bloom")
			if room == 5 and tick == 940: a.on_first_encore(tour)
			if tick == 240: a.on_boost_picked()
			if tick == 460: a.on_key_found()
			if tick == 920: a.on_upgrade_bought()
			if tick == 1490: a.on_boost_picked()
			if tick in [620,1320,2140]:
				if room == 2: a.voices.place([620,1320,2140].find(tick))
				elif room in [4,5,6,8,9,10]: games = (games<<1)|1
			if tick == 2570: tour.removed = tour.total()
			a.tick(STEP,tour,games,tick>=2570,0.75,null,null)
			if tick%20 == 0 and tick < 2570: a.on_collection(tour,false,false)
		_sample(now,players)
	host.free()

func _finale(seconds: int) -> void:
	var host := Works.new()
	root.add_child(host)
	var boss := Boss.new()
	host.add_child(boss)
	var players := [host._nick.speaker,host._david.speaker,boss._speech]
	for tick in seconds*10:
		var now := tick*STEP
		_finish(now)
		if room == 11:
			if tick == 1500: host._active.phase = "chain"
			if tick == 1560: host._active.factories_destroyed = 4
			host._process(STEP)
		else:
			match tick:
				0: boss.callout(&"boss_intro")
				140: boss.callout(&"boss_hit")
				470: boss.callout(&"boss_danger")
				820: boss.callout(&"boss_phase2")
				1640: boss.callout(&"boss_victory")
			boss.step(STEP)
		_sample(now,players)
	host.free()

func _check_bloom() -> void:
	var id := &"garden_bloom"
	var host := Node.new()
	root.add_child(host)
	var a := TourAudio.new()
	a.setup(host,null,{},a.on_story_line)
	a.resume()
	var tour := TourAudio.Tour.new()
	tour.stage = 1
	tour.removed = 1
	a.enter_room(tour,0,false)
	a.on_hall_event(id)
	a.on_key_found()
	a.cleaner.quiet_left = 0.0
	a.on_collection(tour,false,false)
	for i in 8:
		a.tick(STEP,tour,0,false,0.75,null,null)
	t.check(a.cleaner.speaker.playing and a.cleaner.story_id == id and not a.story.speaker.playing
		and a.cleaner.story_caption() == a.cleaner.CAPTIONS[id] and a.music._ducked and a.sound._voice_active,
		"%s takes the random slot with a caption and duck" % id)
	var captions := TourAudio.Subtitles.new()
	host.add_child(captions)
	captions.update_voices(true,a.cleaner,a.commentator)
	t.check(captions.visible and captions.line.text == a.cleaner.CAPTIONS[id] and captions.speaker.text == "Cleaner",
		"%s shows the words on the live subtitle lane" % id)
	a.cleaner.set_level(0.0)
	t.check(a.cleaner.speaker.volume_db <= -79.9, "%s respects the cleaner slider" % id)
	a.cleaner.clear()
	a.tick(STEP,tour,0,false,0.75,null,null)
	a.on_hall_event(id)
	a.on_key_found()
	a.tick(STEP,tour,7,false,0.75,null,null)
	for i in 105:
		a.tick(1.0,tour,7,false,0.75,null,null)
	t.check(not a.speaking() and a.cleaner.pending_id == &"" and a.pace.optional(),
		"%s and three simultaneous wins do not play later" % id)
	host.free()

func _check_encore(with_intro: bool) -> void:
	var host := Arena.new()
	root.add_child(host)
	var a := TourAudio.new()
	a.setup(host,null,{},a.on_story_line)
	a.journey = TourAudio.Journey.new()
	a.journey.collection = true
	a.journey.hotel = Hotel.Ledger.new()
	a.voices = TourAudio.Voices.new()
	host.add_child(a.voices)
	a.resume()
	var tour := a.journey.tour
	tour.stage = 3
	tour.removed = 1
	a.enter_room(tour,0,false)
	var captions := TourAudio.Subtitles.new()
	host.add_child(captions)
	var heard: Array[StringName] = []
	var players := [a.cleaner.speaker,a.story.speaker,a.commentator,a.voices.speaker]
	ends.clear()
	host._audio = a
	host.tour = tour
	var show := NeonShow.new()
	host.add_child(show)
	show.setup(host,true,true,0)
	show.figure = 0
	var intro_end := 0.0
	if with_intro:
		a.start_introduction(tour)
		intro_end = a.commentator.stream.get_length()
		ends[a.commentator] = intro_end
	var last := intro_end
	var quiet_until := 0.0
	var overlap := false
	var early := false
	for tick in 1250:
		var now := tick*STEP
		_finish(now)
		if tick == 0:
			show._fire(0,[Vector2i(0,0)],true,false)
			t.check(a.cleaner.pending_id == &"encore_protest" and is_equal_approx(a.cleaner.delay_left,0.6),
				"the opening cannon queues the protest after 0.6 seconds")
			a.on_key_found()
			a.cleaner.quiet_left = 0.0
			a.on_collection(tour,false,false)
		if tick in [1,150,250,610,1120]:
			if tick == 610:
				tour.laps += 1
			a.on_first_encore(tour)
		if tick in [150,190,350,610]:
			a.on_key_found()
			a.on_collection(tour,false,false)
		if tick == 350:
			a.voices.place(0)
		a.tick(STEP,tour,7 if tick >= 190 else 0,false,0.75,null,null)
		if now > last and now < quiet_until and (a.pace.optional() or a.pace.guidance()):
			early = true
		for player: AudioStreamPlayer in players:
			if not player.playing or ends.has(player):
				continue
			overlap = overlap or not ends.is_empty() or now < last
			var id := StringName(player.stream.resource_path.get_file().get_basename())
			heard.append(id)
			a.caption_voices(captions,true)
			print("ENCORE %.2f %.2f %s %s" % [now,now+player.stream.get_length(),captions.speaker.text,captions.line.text])
			if id == &"encore_protest":
				if with_intro:
					t.check(now >= intro_end+TourAudio.VoiceLines.PAIR_BREAK,"the protest waits for a fresh turn")
				else:
					t.check(now+STEP >= 0.6 and now+STEP < 0.8,"the protest starts on time in a free turn")
				t.check(player == a.cleaner.speaker and player.volume_db > -79.9 and a.music._ducked and a.sound._voice_active
					and captions.visible and captions.speaker.text == "Cleaner" and captions.line.text == a.cleaner.STORY[id],
					"the cleaner captions the protest and ducks the mix")
				a.cleaner.set_level(0.0)
				t.check(player.volume_db <= -79.9,"the protest respects the cleaner slider")
			if id == &"encore_bonus":
				t.check(now-last >= TourAudio.VoiceLines.ANSWER_GAP and now-last < 3.0 and player == a.story.speaker
					and player.volume_db > -79.9 and a.music._ducked and a.sound._voice_active and captions.visible
					and captions.speaker.text == "Narrator" and captions.line.text == a.story.STORY[id],
					"the narrator captions the bonus after the answer gap")
				a.story.set_level(0.0)
				t.check(player.volume_db <= -79.9,"the bonus respects the narrator slider")
				quiet_until = now+player.stream.get_length()+a.pace.rest
			last = now+player.stream.get_length()
			ends[player] = last
	t.check(heard == [&"encore_protest",&"encore_bonus"] and not overlap,"one exchange, no overlap or legacy line: %s" % [heard])
	t.check(quiet_until > 65.0 and not early and a.pace.optional() and a.pace.guidance(),"full quiet interval after the reply")
	t.check(not a.speaking() and a.cleaner.pending_id == &"","no delayed repeat, key or simultaneous win cues")
	t.check(a.journey.hotel.narrator_seen.has("encore_protest"),"the run remembers the exchange across scene changes")
	host.free()

func _check_ocean() -> void:
	var host := Node.new()
	root.add_child(host)
	var a := TourAudio.new()
	a.setup(host,null,{"volume":0.75,"narrator_gain":0.5,"cleaner_gain":1.0},a.on_story_line)
	a.resume()
	var tour := TourAudio.Tour.new()
	tour.stage = 2
	a.enter_room(tour,0,false)
	var captions := TourAudio.Subtitles.new()
	host.add_child(captions)
	a.tick(STEP,tour,0,false,0.75,null,null)
	captions.update_voices(true,a.cleaner,a.commentator)
	t.check(captions.visible and captions.speaker.text == "Narrator" and captions.line.text ==
		"Ocean Terminal. The last ship is waiting. Sadly, he's loading it.", "Ocean names the waiting ship")
	t.check(a.music._ducked and a.sound._voice_active and is_equal_approx(a.commentator.volume_linear,0.75*0.5*0.86),
		"Ocean uses the narrator slider and ducks both beds")
	host.free()
