extends Node3D
## A room owns its activity entrances. The attempt owns only its local
## camera, controls and game pieces while the hall player is paused.
const Boost = preload("res://game/scale/activities/activity_boost.gd")
const Controls = preload("res://game/controls.gd")
const ActivityAudio = preload("res://game/scale/activities/activity_audio.gd")
const Record = preload("res://game/campaign/activity_record.gd")
const Signs = preload("res://game/scale/activities/venue_signs.gd")
const Forge = preload("res://game/scale/forge.gd")
const Station = preload("res://game/scale/service_station.gd")
const Surface = preload("res://game/campaign/room_surface.gd")
const Tour = preload("res://game/scale/tour.gd")
const Trials = preload("res://game/scale/orrery_trials.gd")
const PaperView = preload("res://game/scale/view.gd")
const Guide := preload("res://ui/game_guide.gd")
const Options := preload("res://game/options.gd")
const SCRIPTS := {
	Record.OCEAN:"res://game/scale/activities/ocean/arcade.gd",
	Record.NEON:"res://game/scale/activities/neon/arcade.gd",
	Record.ORBIT:"res://game/scale/orrery_arcade.gd",
	Record.EMBER:"res://game/scale/activities/foundry/arcade.gd",
	Record.TIDAL:"res://game/scale/activities/tidal/arcade.gd",
	Record.EXPRESS:"res://game/scale/activities/express/arcade.gd"
}
const NAMES := {
	Record.OCEAN:["Grand Departures","Freight Yard","Lighthouse Island"],
	Record.NEON:["Stage Drums","Rooftop Circuit","Star Pinball"],
	Record.ORBIT:Trials.NAMES,
	Record.EMBER:["Glassworks","Sun Press","Magnetic Crane"],
	Record.TIDAL:["Whale Gallery","Pearl Current","The Sunken Grand"],
	Record.EXPRESS:["Clocktower Junction","Suitcase 101","Summit Run"]
}
## What winning one game gives. A game that only counts towards a part names
## the part's own effect.
const PRIZES := {
	Record.OCEAN:["clock area swept","a clear yard","a flushed island"],
	Record.NEON:["1.5M pieces pay double","a shortcut home","a gold vacuum"],
}
var _hall
var _room: int
var _attempt
enum Opening { IDLE, PRESSED, SAVE, WAIT, SCENE, PRESENT, AUDIO, REVEAL, GUIDE }
var _opening := Opening.IDLE
## The moving pictures over the frozen game, before its first start and on H.
var _guide: Guide
var _guide_first := false
var _curtain: CanvasLayer
var _activity_camera: Camera3D
var _script: Script
var _loading := false
var _audio: ActivityAudio
var _site := -1
var _replay := false
var _won := false
var _signs: Signs
var _mask := 0
var _pose: Transform3D
var _result := ""
var _floor: Surface
var _hall_console := false
var _pause_room := false
var _tracked := -1
var _guide_aisle := false
# The player has seen the way to the ready part and wants to go on cleaning.
var _put_off := false
const PRIZE_DOCK := 3

static func available(room: int) -> bool:
	return SCRIPTS.has(room) and ResourceLoader.exists(SCRIPTS[room],"Script")

func setup(host, room: int, checkpoint: Dictionary) -> void:
	_hall = host
	_room = room
	# Each room has a single script with the three stages and their
	# preloaded models. Keep it alive through retries and nearby cabinets.
	set_process(false)
	if DisplayServer.get_name() != "headless" and host is Node and not host.get("automated"):
		_loading = ResourceLoader.load_threaded_request(SCRIPTS[room], "Script") == OK
		set_process(_loading)
	_mask = Record.bits(room,checkpoint) & Record.ALL
	var room_node = host.get("room")
	_floor = room_node.floor_area if room_node else null
	if room in [Record.OCEAN, Record.NEON] and not _mapped():
		_signs = Signs.new()
		add_child(_signs)
		_signs.setup(room,NAMES[room],_mask)

func save_to(data: Dictionary) -> void:
	# Passage sites have their own claim action and keep the old paper too.
	if _room in Record.DIRECT and _mask:
		data[Record.field(_room)] = _mask

func active() -> bool:
	return _opening != Opening.IDLE or _attempt != null

func _mapped() -> bool:
	return _floor!=null and _floor.targets.size()==3

func _shortcut_room() -> bool:
	return _room in [Record.OCEAN,Record.NEON]

func _here() -> int:
	if active() or _hall.ride.mounted or _hall.journey.unloading():
		return -1
	if Record.PARTS.has(_room):
		if not _hall.service:
			return -1
		if _hall.service.inside:
			var stop: int = _hall.service.game_at(_hall.eye.position)
			# The saloon with the prize lies behind the last game of the carriage.
			# Whoever walks on into it does not want that game again.
			if stop==2 and _room==Record.EXPRESS and _hall.service.completed()==3 and -_hall.eye.global_basis.z.z < -0.35 \
					and _hall.service.local_point(_hall.eye.position).y < _hall.service.sites[2].y-0.9:
				return -1
			return stop
	if _mapped():
		return _floor.console_at(_hall.eye.position,-_hall.eye.global_basis.z)
	if _signs:
		return _signs.facing(_hall.eye)
	if _room!=Record.EMBER or not _hall.forge or _hall.forge.mask!=Record.ALL:
		return -1
	var p: Vector3 = _hall.eye.position
	for i in Forge.SITES.size():
		var mark := Forge.SITES[i]
		if Vector2(p.x,p.z).distance_to(mark)>2.35:
			continue
		var facing: Vector3 = -_hall.eye.global_basis.z
		if facing.dot(p.direction_to(Vector3(mark.x,0.025,mark.y)))>0.68:
			return i
	return -1

func _locked(site: int) -> bool:
	if _room not in [Record.EMBER,Record.EXPRESS]:
		return false
	# An inherited completed site remains available as a replay.
	return not (_mask & (1<<site)) and (_mask & ((1<<site)-1))!=((1<<site)-1)

func _needs_seals() -> bool:
	return _room==Record.EMBER and (not _hall.forge or _hall.forge.mask!=Record.ALL)

func _next() -> int:
	for i in 3:
		if not (_mask & (1<<i)):
			return i
	return -1

func _prize_ready() -> bool:
	return _room==Record.EXPRESS and _mask==Record.ALL and _hall.service and not _hall.service.claimed

func _next_game(start: int) -> int:
	if _prize_ready():
		return PRIZE_DOCK if start==0 else -1
	for i in range(start,3):
		if not _locked(i) and (_mask==Record.ALL or not (_mask & (1<<i))):
			return i
	return -1

func clear_route() -> void:
	_tracked = -1
	_guide_aisle = false

# Direction only. The player chooses a game and still has to walk to it
# and use the normal E prompt. Nothing here changes the room's save data.
func find_game(first := false) -> void:
	if active():
		return
	if _hall._inside_service():
		# The carriage has its own goal and route. J asks to see that arrow
		# even beside the platform door, without pinning a game on the floor.
		if _room==Record.EXPRESS:
			_guide_aisle = true
			_hall.sound.play_ui(&"ui_focus")
			return
		_hall._message("Follow the arrow   ·   "+passage_goal())
		return
	if not _mapped():
		return
	if _hall.ride.mounted:
		_hall._message("Step off to find a game")
		return
	if _needs_seals():
		_hall._message("Uncover all three seals to play")
		return
	_tracked = _next_game(0 if first else _tracked+1)
	# The way to a game replaces the hint about the charge.
	if _hall.notice == _hall.CHARGE_HINT:
		_hall.notice_time = 0.0
	if _prize_ready():
		_put_off = _tracked<0
	_hall.sound.play_ui(&"ui_focus" if _tracked>=0 else &"ui_back")
	_hall.hud_key = ""

func guiding() -> bool:
	return _tracked>=0 and not active() and not _hall.ride.mounted and not _hall._inside_service() \
			and not _hall.journey.unloading()

## At the destination the Take or Return button is enough.
func guiding_passage() -> bool:
	if not _guide_aisle or not _hall._inside_service():
		return false
	var service = _hall.service
	return not service.at_exit(_hall.eye) if service.claimed else not service.facing_prize(_hall.eye)

func _stand(site := _tracked) -> Vector2:
	return Vector2(0,8) if site==PRIZE_DOCK else _floor.landmarks["site_%d"%site]

func _face(site := _tracked) -> Vector3:
	return _hall.service_beacon.aim_point() if site==PRIZE_DOCK else _floor.targets[site]

func _arrived(site := _tracked) -> bool:
	if site==PRIZE_DOCK:
		return _hall._service_dock() and _hall.service_beacon.facing(_hall.eye)
	return _here()==site

## A hall can point out the next game without changing the player's J pin.
func next_game_waypoint() -> Vector2:
	var site := _next()
	return waypoint(site) if _mapped() and site>=0 else Vector2.INF

func waypoint(site := _tracked) -> Vector2:
	var eye: Vector3 = _hall.eye.position
	var pos := Vector2(eye.x,eye.z)
	if _arrived(site):
		return pos
	var stand := _stand(site)
	if pos.distance_squared_to(stand)<0.64:
		var face := _face(site)
		return Vector2(face.x,face.z)
	return _hall.field.paths.next_landmark(pos,stand) if _hall.field.paths else stand

func guide_goal() -> String:
	var title: String = _hall.service.prize if _tracked==PRIZE_DOCK else NAMES[_room][_tracked]
	var eye: Vector3 = _hall.eye.position
	var distance := Vector2(eye.x,eye.z).distance_to(_stand())
	if _arrived():
		return _goal_for(_tracked) if _tracked!=PRIZE_DOCK else _prize_text()
	if distance<0.8:
		var ray := eye.direction_to(_face())
		if -_hall.eye.global_basis.z.y > ray.y+0.28:
			return "Look down   ·   "+title
		if -_hall.eye.global_basis.z.y < ray.y-0.28:
			return "Look up   ·   "+title
		return "Face "+title
	# Another game stands right in front of the player: that one has the word.
	if _here()>=0:
		return "Pinned: %s   ·   %d m" % [title,ceili(distance)]
	if PRIZES.has(_room) and _tracked!=PRIZE_DOCK and not _mask & (1<<_tracked):
		return "%s: %s  ·  %d m" % [title,_prize_for(_tracked),ceili(distance)]
	return "Go to %s   ·   %d m" % [title,ceili(distance)]

func _prize_for(site: int) -> String:
	if _room==Record.EMBER:
		return "gold Shockwaves"
	# The liner's horn has already sent for this load.
	if _loaded(site):
		return "a shortcut to the station" if site==1 else "Venue Surge"
	if _room==Record.OCEAN and not _finds_paper(site):
		return "Venue Surge"
	return PRIZES[_room][site] if PRIZES.has(_room) else _hall.service.reward

func _loaded(site: int) -> bool:
	return _room==Record.OCEAN and _hall.sailing!=null and _hall.sailing.called(site)

## The belt, the crane and the tide only help where paper is left.
func _finds_paper(site: int) -> bool:
	return _hall.sailing==null or _hall.sailing.gift.finds_paper(site)

func _goal_for(site: int) -> String:
	if PRIZES.has(_room) or _mask==Record.ALL:
		return "Play %s: %s" % [NAMES[_room][site],_prize_for(site)]
	# The part takes three different games: a replay does not count twice. The 30 second boost of a single win
	# is a different thing and has its own name on the result.
	var task := "Win 3 for" if _room==Record.ORBIT else "3 games for"
	return "%s: %s %s   ·   %d/3" % [NAMES[_room][site],task,_prize_for(site),Record.count_done(_mask)]

## The part all three games have earned, until it is taken or put off with J.
func prize_goal() -> String:
	return _prize_text() if _prize_ready() and not _put_off and not _hall._inside_service() else ""

func _prize_text() -> String:
	if _hall._service_dock() and not _hall.service_beacon.facing(_hall.eye):
		return "Face the boarding sign: %s" % _hall.service.prize
	var show = _hall.deliveries.show_node if _hall.deliveries else null
	return show.PRIZE if show and "PRIZE" in show else "Take the %s: %s" % [_hall.service.prize,_hall.service.reward]

func prize_place() -> Vector2:
	var at: Vector3 = _hall.service_beacon.aim_point()
	if _hall._service_dock():
		return Vector2(at.x,at.z)
	var here := Vector2(_hall.eye.position.x,_hall.eye.position.z)
	return _hall.field.paths.next_landmark(here,Vector2(0,8)) if _hall.field.paths else Vector2(0,8)

## The next game with what it gives, or nothing when all three are won.
func game_goal() -> String:
	if not _mapped() or _needs_seals():
		return ""
	if _prize_ready():
		return "" if _put_off else _prize_text()
	return "" if _mask==Record.ALL else _goal_for(_next())

func mounted_console_prompt() -> String:
	if active() or not _mapped() or not _hall.ride.mounted or _hall.journey.unloading():
		return ""
	var site := _floor.console_at(_hall.eye.position,-_hall.eye.global_basis.z)
	if site < 0:
		return ""
	if _locked(site):
		return "V  Step off   ·   " + _lock_text(site)
	var verb := "replay " if _mask & (1<<site) else "play "
	return "V  Step off to " + verb + NAMES[_room][site]

## Why a cabinet is shut: a fact, not a second job beside the goal line.
func _lock_text(site: int) -> String:
	if _needs_seals():
		return "Opens with three seals   ·   %d/3 clear" % (_hall.forge.count_lit() if _hall.forge else 0)
	var first := []
	for i in site:
		if not (_mask & (1<<i)):
			first.append(NAMES[_room][i])
	return "Opens after "+" and ".join(first)

## True while a game's sign is in front of the player and close enough to use.
func reading() -> bool:
	return _here()>=0

func prompt() -> String:
	var site := _here()
	if site<0:
		if not active() and _mapped() and not _hall.ride.mounted and not _hall._inside_service() and not _hall.journey.unloading():
			var near := _floor.approach_console(_hall.eye.position,-_hall.eye.global_basis.z)
			if near >= 0:
				return "Move closer   ·   " + NAMES[_room][near]
		return ""
	if _needs_seals() or _locked(site):
		return _lock_text(site)
	var action := "E  Replay " if _mask & (1<<site) else "E  Play "
	if _room == Record.EXPRESS and (_hall._inside_service() or not _hall.aim_indicator.visible):
		action = "Click / " + action
	var shortcut := "   ·   G  Station" if _shortcut_room() and (_mask & 2) else ""
	# The goal line already names the machine and its prize.
	if _tracked == site or _next_aboard() == site:
		return action.strip_edges()+shortcut
	# What the first win gives stands beside the key, not only in the goal line.
	var prize := ""
	if not _mask & (1<<site):
		prize = "   ·   %s %s" % ["Win" if PRIZES.has(_room) else "3 games for",_prize_for(site)]
	return action + NAMES[_room][site] + prize + shortcut

## The game the carriage's goal line names.
func _next_aboard() -> int:
	if not _hall._inside_service():
		return -1
	return _hall.service.next_site(_hall.service.local_point(_hall.eye.position))

func passage_goal() -> String:
	var service = _hall.service
	if service.claimed:
		return "Return to hall   ·   Replays open"
	var site: int = service.next_site(service.local_point(_hall.eye.position))
	if site < 0:
		return "Take the %s: %s" % [service.prize,service.reward]
	return "Play %s: %s   ·   %d/3" % [NAMES[_room][site],service.reward,service.completed()]

# Leave the station action to E. Winning a shortcut never sells a bag,
# grants credit or moves the player without an explicit second input.
func take_shortcut() -> void:
	if not _shortcut_room() or not (_mask & 2) or _here()<0:
		return
	var landing := Station.CENTER - Vector2(0,2.17)
	# Standing on a drift is legal. Use the same body and furniture limits
	# as walking, then sample the support height under the player.
	if not _hall.room.contains_player(landing) or not _hall.station.can_walk(landing):
		_hall._message("Station route blocked")
		return
	_hall.view.animate(1.0,_hall.flight_target())
	_hall.skill_reveal.dismiss()
	_hall.sound.set_vacuum_intent(false)
	_hall._reset_suction_input()
	_hall.iris.hide()
	_hall.aim_indicator.hide()
	_hall.pulse_time = 0.0
	_hall.fall_speed = 0.0
	_hall.eye.position = Vector3(landing.x,1.64+_hall.field.footing(landing),landing.y)
	_hall.eye.look_at(Vector3(Station.CENTER.x,1.1,Station.CENTER.y))
	_hall.hud_key = ""
	_hall._update_hud()

func forge_goal() -> String:
	if _room!=Record.EMBER or not _hall.forge or _hall.forge.mask!=Record.ALL or _mask==Record.ALL:
		return ""
	var site := _next()
	return _goal_for(site)

func _process(_delta: float) -> void:
	if _loading:
		var path: String = SCRIPTS[_room]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_loading = false
			if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_script = ResourceLoader.load_threaded_get(path) as Script
	match _opening:
		Opening.IDLE:
			set_process(_loading)
		Opening.PRESSED:
			# Give the pressed state a draw before snapshotting the floor.
			_opening = Opening.SAVE
		Opening.SAVE:
			if _hall.journey.autosaving() or _loading:
				return
			if not _available_script():
				leave()
				_hall._message("Activity unavailable   ·   Hall stays open")
				return
			_hall.dirty = true
			if not _hall._checkpoint(true):
				leave()
				return
			_opening = Opening.WAIT
		Opening.WAIT:
			# Grand Tour accepts the completed writer in its idle callback.
			if _hall.journey.autosaving():
				return
			if _hall.save_failed:
				leave()
				return
			_opening = Opening.SCENE
		Opening.SCENE:
			_build_scene()
			# Submit the room build before the first activity-camera draw.
			_activity_camera = get_viewport().get_camera_3d()
			_attempt.process_mode = Node.PROCESS_MODE_DISABLED
			_hall.eye.make_current()
			_opening = Opening.PRESENT
		Opening.PRESENT:
			_present_scene()
			_opening = Opening.AUDIO
		Opening.AUDIO:
			_setup_audio()
			_opening = Opening.REVEAL
		Opening.REVEAL:
			_finish_opening()
			if Options.learn(_hall.journey.hotel.settings, "how_%d_%d" % [_room, _site]):
				_hall.dirty = true
				_show_guide(true)
			else:
				_attempt.process_mode = Node.PROCESS_MODE_INHERIT

func _available_script() -> bool:
	if not _script:
		_script = load(SCRIPTS[_room]) as Script
	return _script != null and _script.can_instantiate()

func _show_opening() -> void:
	_opening = Opening.PRESSED
	_curtain = CanvasLayer.new()
	_curtain.layer = 20
	add_child(_curtain)
	var shade := ColorRect.new()
	shade.color = Color("071626e8")
	_curtain.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := Label.new()
	title.text = "Opening " + NAMES[_room][_site] + "…"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("88ffec"))
	shade.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hall.sound.play_ui(&"ui_focus")
	set_process(true)

func _finish_opening() -> void:
	_opening = Opening.IDLE
	if _curtain:
		_curtain.hide()
		_curtain.queue_free()
		_curtain = null
	set_process(_loading)

func _show_guide(first: bool) -> void:
	_close_guide()
	_opening = Opening.GUIDE
	_guide_first = first
	if _audio:
		_audio.advance(_attempt.game,0.0,0.0)
	_attempt.process_mode = Node.PROCESS_MODE_DISABLED
	var layer := CanvasLayer.new()
	layer.layer = 19
	add_child(layer)
	_guide = Guide.new()
	layer.add_child(_guide)
	_guide.open(_room, _site, NAMES[_room][_site],
		first, _hall.journey.hotel.settings.get("reduce_motion", false))
	_hall.pages.subtitles.set_guide(_guide)
	_guide.closed.connect(_guide_closed)

func _guide_closed(start: bool) -> void:
	_close_guide()
	if not start and _guide_first:
		leave()
		return
	_hall.sound.play_ui(&"ui_focus")

func _close_guide() -> void:
	if not _guide:
		return
	_opening = Opening.IDLE
	_hall.pages.subtitles.set_guide()
	_guide.get_parent().queue_free()
	_guide = null
	if _attempt:
		_attempt.process_mode = Node.PROCESS_MODE_INHERIT

## Freeze replay status before the attempt can change the completion mask.
func _start_attempt(site: int, hall_console: bool) -> void:
	_site = site
	_tracked = -1
	_hall_console = hall_console
	_replay = (_mask & (1<<site))!=0
	_won = false
	_result = ""

func try_enter() -> bool:
	if active():
		return true
	var site := _here()
	if site<0:
		return false
	if _needs_seals() or _locked(site):
		if _room == Record.EXPRESS and _locked(site) and _mapped() and not _hall._inside_service():
			var open_site := _next()
			if open_site >= 0:
				_tracked = open_site
				_hall.hud_key = ""
				_hall.sound.play_ui(&"ui_focus")
				return true
		# The prompt in front of the player already says why.
		_hall.sound.play_ui(&"ui_back")
		return true
	var immediate := DisplayServer.get_name() == "headless" or bool(_hall.automated)
	if immediate:
		if not _available_script():
			_hall._message("Activity unavailable   ·   Hall stays open")
			return true
		_hall.dirty = true
		if not _hall._checkpoint():
			_hall._message("Unsaved   ·   Esc to retry")
			return true
	_start_attempt(site, _mapped() and not _hall._inside_service())
	_pose = _hall.eye.transform
	_hall._begin_inspection()
	_hall.aim_indicator.hide()
	_hall.iris.hide()
	_hall.voices.set_active(false)
	# The race keeps its lap plate and its drift scale there.
	if _room == Record.NEON and _site == 1:
		_hall.pages.subtitles.set_activity(true,236,90)
	# Crystal Breaker's lanes fill the upper half.
	elif _room == Record.ORBIT and _site == 0:
		_hall.pages.subtitles.set_activity(true,470)
	# The other two keep their count under the name.
	elif _room == Record.ORBIT:
		_hall.pages.subtitles.set_activity(true,132,0,190.0 if _site == 1 else 280.0)
	# The Glassworks' board begins a little further left than the others.
	elif _room == Record.EMBER and _site == 0:
		_hall.pages.subtitles.set_activity(true,96,0,190.0)
	else:
		# The drums' goal is wide and reaches over the lane at 16:9: captions begin below it.
		var top := 122.0 if _room == Record.NEON and _site == 0 else 96.0
		# Larger letters make the game's name plate taller.
		_hall.pages.subtitles.set_activity(true,roundi(top+120.0*(preload("res://game/options.gd").text-1.0)))
	_hall.music.set_ducked(_hall._audio.speaking())
	_hall.notice_time = 0.0
	_pause_room = _room == Record.EMBER and _site == 1 and _mapped() and _hall.room.is_processing()
	if _pause_room:
		_hall.room.set_process(false)
	if immediate:
		_build_scene()
		_present_scene()
		_setup_audio()
	else:
		_show_opening()
	return true

func _build_scene() -> void:
	_attempt = _script.new()
	Controls.scope = "arcade"
	_attempt.position = Vector3.ZERO if _mapped() else Vector3(0,640,0)
	add_child(_attempt)
	if _attempt.has_signal("note"):
		_attempt.connect("note",_play_note)
	if _attempt.has_signal("phrase"):
		_attempt.connect("phrase",_drum_phrase)
	_attempt.setup(_site,_replay,_hall.low,_hall.journey.hotel.settings.get("reduce_motion",false),
		_hall.room if _mapped() else null)

func _present_scene() -> void:
	_frame_activity(_attempt)
	if _activity_camera:
		_activity_camera.make_current()
	if _ice_run() and not _hall.origin_path.is_empty():
		_attempt.set_record_path(_hall.origin_path.path_join("ice-belt.cfg"))

func _setup_audio() -> void:
	var site := _site
	if ActivityAudio.SITES.has(_room) and ActivityAudio.SITES[_room][site] != ActivityAudio.Mode.NONE:
		_audio = ActivityAudio.new()
		_attempt.add_child(_audio)
		_audio.setup(_room, site, _attempt.game)
		if _attempt.has_signal("tool_cue"):
			_attempt.connect("tool_cue",_audio.foundry_cue)
		_audio.advance(_attempt.game,0.0,_mix_volume())
	if _room == Record.NEON and site == 0:
		_attempt.set_drum_mix(_hall.volume,_hall.music)

static func _frame_activity(attempt: Node) -> void:
	# A game can use its own layer or the actual room as a backdrop. Never
	# change the player's camera or hide, rebuild or collect live paper.
	for camera: Camera3D in attempt.find_children("*","Camera3D",true,false):
		camera.cull_mask &= ~PaperView.PAPER_LAYER

func _play_note(tier: int) -> void:
	# Drums have their own feedback and a circuit lap shouldn't play the shop chime.
	if _room == Record.NEON and _site in [0, 1] and tier < 4:
		return
	# A plunger, boost or collision is not a purchase. Only chime for a
	# checkpoint, earned point or win when the game has its own sound cues.
	if _audio and tier < 4 and (_hall.forge or _attempt.game.score <= _audio.score):
		return
	_hall.sound.play_upgrade(clampi(tier,1,4))

func handle(event: InputEvent) -> void:
	if _guide:
		# A key let go behind the pictures must not stay held in the game.
		if (event is InputEventKey or event is InputEventMouseButton) and not event.pressed:
			_attempt.handle(event)
		else:
			_guide.handle(event)
		return
	if _opening != Opening.IDLE:
		if event is InputEventKey and event.pressed and not event.echo and KEY_ESCAPE in [event.keycode, event.physical_keycode]:
			leave()
		return
	if event is InputEventKey and event.pressed and not event.echo and KEY_H in [event.keycode, event.physical_keycode] and not _won:
		_hall.sound.play_ui(&"ui_focus")
		_show_guide(false)
		return
	if _attempt.handle(event):
		leave()
	elif (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed) or (_room == Record.EXPRESS and event is InputEventMouse and _attempt.game.won):
		# A last puzzle move and Escape can arrive in the same physics tick.
		advance(0.0)

func _drum_phrase(tier: int) -> void:
	if _hall.arena_show:
		_hall.arena_show.stage_intensity(float(tier)/3.0)

func _ice_run() -> bool:
	return _room == Record.ORBIT and _site == Trials.Lab.ICE

func _grant_booster(percent: int) -> void:
	var boost := Boost.for_room(_hall,_hall.room)
	var session = boost.boosts()
	# The clock stands still in the carriages, so a second win there adds nothing.
	var full: bool = session != null and session.has(Boost.VENUE) and session.remaining(Boost.VENUE) >= Boost.SECONDS-0.1
	boost.venue(percent)
	if full:
		_result += "   ·   %s +%d%% waits for the hall" % [Boost.label(),maxi(percent,boost._venue)]
		return
	_result += "   ·   %s +%d%% for %d s" % [Boost.label(),percent,int(Boost.SECONDS)]

func _mix_volume() -> float:
	return _hall.volume * (0.42 if _hall._audio.speaking() else 1.0)

func advance(delta: float) -> void:
	if _opening != Opening.IDLE:
		return
	var finished: bool = _attempt.advance(delta)
	if _audio:
		_audio.advance(_attempt.game,delta,_mix_volume())
	if _ice_run() and _attempt.game.crashed:
		leave()
		return
	if not finished or _won:
		return
	_won = true
	if _room == Record.OCEAN and _site == 2 and _attempt.game.place() == 0 and _hall.get("journey"):
		_hall.journey.race_gold = true
	if _room==Record.NEON and _hall.arena_show:
		_hall.arena_show.won(_site,_hall)
	if _replay:
		_result = "Replay complete"
	else:
		if Record.PARTS.has(_room) and not _hall.service.win_game(_site,_hall_console):
			return
		_mask |= 1<<_site
		if _room == Record.EXPRESS and _mask == Record.ALL and _hall_console and _hall.service_beacon:
			_hall.service_beacon.show()
		_result = NAMES[_room][_site]+" complete"
		if _signs:
			_signs.update_progress(_mask)
		if _shortcut_room():
			if _site==1:
				_result = "Shortcut open   ·   G at a game for the station"
			elif _room==Record.NEON and _site==2:
				_hall.upgrades.star_finish(true)
				_result = "Gold Star finish fitted"
			elif _room==Record.NEON and _site==0:
				_result = "On return: double pay for 30 s, up to 1.5M pieces"
		if _room==Record.EMBER and _mask==Record.ALL:
			_hall.tour.temper = Tour.Temper.FITTED
			_hall.iris.mat.set_shader_parameter("tempered",true)
			_result = "Sunfire fitted   ·   Gold rings on Shockwave"
		elif _room==Record.OCEAN and not _loaded(_site) and _finds_paper(_site):
			# The hall answers when the player is back in it.
			_result = "Return to the hall: "+["the belt clears the clock hall","the crane clears the yard","the tide flushes the pier"][_site]
		elif Record.PARTS.has(_room) and _mask==Record.ALL:
			if _hall.get("annex_retired") == true:
				_result = _hall.service.prize+" unlocked   ·   "+_hall.service.reward
			else:
				_result = _hall.service.prize+" ready"
		elif Record.PARTS.has(_room) or _room==Record.EMBER:
			_result += "   ·   %d of 3 won" % Record.count_done(_mask)
	if not _replay and _hall.get("journey") and _hall.journey.collection:
		var prize := Tour.Foil.prize(_room)
		_hall.journey.kit.cash += prize
		_result += "   ·   +$%dk first win" % (prize/1000)
	if not _ice_run():
		_grant_booster(25+(_attempt.game.bonus() if _attempt.game.has_method("bonus") else 0))
	var screen = _attempt.get("screen")
	if screen and screen.has_method("result"):
		screen.result(_result)
	_hall.dirty = true
	_hall._checkpoint()

func leave() -> void:
	if not active():
		return
	if _ice_run() and _won and not _result.is_empty():
		var record_saved: bool = _attempt.save_record()
		var run: Trials = _attempt.game
		_result = "%s   ·   %d crystals   ·   %.0f m/s peak" % [NAMES[_room][_site],run.score,run.peak_speed]
		_grant_booster(run.boost_percent())
		if not record_saved:
			_result += "   ·   Record unsaved"
		_hall.dirty = true
		_hall._checkpoint()
	_close_guide()
	_finish_opening()
	_activity_camera = null
	if _attempt:
		if _room == Record.NEON and _site == 0:
			_attempt.clear_drum_mix()
		_audio = null
		remove_child(_attempt)
		_attempt.queue_free()
	if _pause_room:
		_hall.room.set_process(true)
		_pause_room = false
	_attempt = null
	Controls.scope = "rooms"
	_hall.eye.transform = _pose
	_hall.eye.make_current()
	_hall._reset_suction_input()
	_hall.pages.subtitles.set_activity(false)
	_hall._finish_inspection()
	if _hall.save_failed:
		_hall._message("Unsaved   ·   Esc to retry")
	elif not _result.is_empty() and not _hall._inside_service():
		# Back in the hall: the way there needs no more words.
		var back := _result.trim_prefix("Return to the hall: ")
		_hall._message(back.left(1).to_upper()+back.substr(1))
		_hall.notice_time = 4.0
	_hall.hud_key = ""
	_hall._update_hud()
