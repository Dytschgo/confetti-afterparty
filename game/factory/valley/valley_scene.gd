extends Node3D
## Standalone, local-space finale. Configure before adding to the tree or immediately after.
signal blackout_complete(collected_confetti: int)
signal exit_to_lobby()
signal leave_requested(id: String)

const Architecture = preload("res://game/factory/valley/valley_architecture.gd")
const Mill = preload("res://game/factory/valley/mill.gd")
const Lock = preload("res://game/factory/valley/lock.gd")
const Card = preload("res://ui/room_card.gd")
const Controls = preload("res://game/controls.gd")
const Paper = preload("res://game/factory/valley/valley_paper.gd")
const Finder = preload("res://game/campaign/paper_scan.gd")
const Cleaning = preload("res://game/campaign/cleaning_passives.gd")
const Flash = preload("res://game/campaign/cleaning_flash.gd")
const SkillCast = preload("res://game/campaign/skills/skill_cast.gd")
const ValleySkills = preload("res://game/factory/valley/valley_skills.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const Hud = preload("res://game/factory/valley/valley_hud.gd")
const Sound = preload("res://game/factory/valley/valley_audio.gd")
const ThemeKit = preload("res://ui/ui_theme.gd")
const LookMotion = preload("res://game/look_motion.gd")
const Options = preload("res://game/options.gd")
const LIMIT := 1000000000
const Layout = preload("res://game/factory/valley/layout.gd")
const Belt = preload("res://game/campaign/ability_belt.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Activities = preload("res://game/campaign/activity_record.gd")
const Tour = preload("res://game/scale/tour.gd")
const Tool = preload("res://game/tool_animation.gd")
const PulseIris = preload("res://game/scale/pulse_iris.gd")
const VoidIntake = preload("res://game/scale/void_intake.gd")
const Station = preload("res://game/scale/service_station.gd")
const Ride = preload("res://game/scale/ride_collector.gd")
const PassUI = preload("res://ui/journey_overlay.gd")
const Ledger = preload("res://game/ledger.gd")
const Door = preload("res://game/campaign/passage_doors.gd")
## The eye over the floor, as in every hall. Paper underfoot lifts it further.
const EYE := 1.64
const EYE_DRIVING := 2.2
## The last hundredth comes to the player, as in the halls.
const LAST_SCRAPS := 0.01
## What one swept piece is worth in the fight, whose counter runs to a billion.
const AMMO_PER_PIECE := 5
const CHAIN := [0,1,2,3]
## The paper is the ammunition of the fight: one shot takes half a million pieces.
const SHOT := 500_000
## More than this a fight hardly uses. The blasts alone shake loose the first 20.
const FULL_SHOTS := 200
const BLAST_PAPER := 2_500_000
## Where the player stands to work a lock: before the dial, so that it fills the view.
const STANCE := Vector3(0, 0, 2.72)
const DIAL := Vector3(0, 1.63, 1.45)
const STEP_UP := 0.35
const PLUNGER_RANGE := 3.35
## What spare money buys for the fight. The boss reads it from kit.boss_help.
const HELP := {"tonic": 15_000_000, "second_try": 40_000_000}
const STAND_RANGE := 3.0
## A message waits for a more important one, or is dropped if it is only small talk.
enum Say { HINT, RECEIPT, STEP, URGENT }
const REVEAL_TIME := 3.65
const BLAST_TIME := 1.95
const BLACKOUT_TIME := 4.0
## The Sun looks up: the HUD opens its eyes here.
const EYES_OPEN := 2.35
const ARRIVAL := Layout.ARRIVAL
const KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_SPACE, KEY_E, KEY_B, KEY_V, KEY_ESCAPE, KEY_F, KEY_Q, KEY_C, KEY_X]

var world: Architecture
var banks: Paper
var scan: Finder
var camera := Camera3D.new()
var hud := Hud.new()
var audio := Sound.new()
var player_pos := ARRIVAL
var phase := "explore"
var collected_confetti := 0
var factories_destroyed := 0
var in_vehicle := false
var carrying := -1
var tour := Tour.new()
var belt := Belt.new()
var sound: Sound:
	get:
		return audio
var cash: int:
	get:
		return tour.cash
	set(value):
		tour.cash = maxi(0, value)
var bag: int:
	get:
		return tour.bin
var shopping := false
# TourShop consults room-specific attachments only at their original stops.
var forge: Node
var service: Node
var tiers: Array[int] = [0,0,0,0]
var armed := 0
var _dial := -1
var _lock := Lock.new()
var _stepping := 0.0
var _warned := false # The detonator has named the price of leaving now.
var _notice := ""
var _notice_end := 0.0
var _notice_rank := Say.HINT
var _notice_next: Array = [] # [text, rank]
## Set by the host while somebody speaks: a hint waits for the end of the line.
var spoken := false
var _shock := false
var _reveal_time := REVEAL_TIME
var _clock := 0.0
var _elapsed := 0.0
var _low := false
var _reduced := false
var _journey: Journey
var _jets := false
var _iris := PulseIris.new()
var _skills := ValleySkills.new()
var _shock_fx := 0.0
var _next_pull := 0.0
# The halls' cleaning streak and right-click machine state.
var _flow := 0
var _flow_left := 0.0
var _recharge := 0.0
var _tide := 0.0
var _alt := false
var _void_ring := VoidIntake.new()
var _aim_ring := MeshInstance3D.new()
var _paid := false # A sale rings when its sack has landed.
var _selling := -1.0 # Seconds of an unload without a campaign.
var _scrap_wait := 0.0
var _scrap_step := 0
var _transfer_left := 0.0
var _transfer_armed := false
## A campaign host handles saving and the retry dialog together on close.
var save_on_close := true
var _save_dirty := false
var _save_at := INF
var _yaw := 0.0
var _pitch := 0.09
var _velocity := Vector3.ZERO
## How far the paper underfoot holds the player up.
var _lift := 0.0
var _fall := 0.0
var _drive := 0.0
var _stride := 0.0
var _foot := 0
var _latched := false
var _eyes_open := false
var _scored := false
var _keys: Dictionary = {}
var _suction := false
var _paused := false
var _previous_mouse := Input.MOUSE_MODE_VISIBLE
var _volume := 0.75
var _sensitivity := 1.0


func configure(starting_confetti: int, low_graphics: bool, reduced_motion: bool,
		starting_cash: int = 0) -> void:
	collected_confetti = clampi(starting_confetti, 0, LIMIT)
	if not _journey:
		cash = starting_cash
	var rebuild := _low != low_graphics or _reduced != reduced_motion
	_low = low_graphics
	_reduced = reduced_motion
	if not is_node_ready():
		return
	if rebuild and factories_destroyed == 0 and carrying == -1 and armed == 0 and phase == "explore":
		world.nozzle.hide()
		world.nozzle.queue_free()
		for old: Node in [world, banks]:
			remove_child(old)
			old.queue_free()
		_lay_paper()
		_build()
	_update_hud()


func attach_campaign(profile: Journey, jets := false) -> void:
	assert(not is_node_ready())
	_journey = profile
	tour = profile.tour
	belt = profile.kit.belt
	_jets = jets


func set_settings(volume: float, sensitivity: float) -> void:
	_volume = clampf(volume, 0.0, 1.0)
	_sensitivity = clampf(sensitivity, 0.1, 4.0)
	if audio:
		audio.set_volume(_volume)


func set_reduced_motion(value: bool) -> void:
	_reduced = value
	if is_node_ready():
		_skills.card.reduced = _low or _reduced
		_skills.calm = _low or _reduced
		hud.calm = _reduced


func set_audio_settings(volume: float, sensitivity: float = -1.0) -> void:
	set_settings(volume, _sensitivity if sensitivity < 0 else sensitivity)


func get_state() -> Dictionary:
	return {
		"factories_left": 4 - factories_destroyed,
		"factories_destroyed": factories_destroyed,
		"factories_armed": armed,
		"detonator_ready": armed == 4 and phase == "explore",
		"arming_factory": _dial,
		"timing_hits": _lock.hits,
		"timing_phase": fposmod(_lock.needle+0.5,1.0),
		"timing_gold": _dial >= 0 and _lock.in_gold(),
		"shots": shots(),
		"cash": cash,
		"bag": bag,
		"capacity": tour.capacity(),
		"shopping": shopping,
		"tiers": tiers.duplicate(),
		"collected_confetti": collected_confetti,
		"carrying_dynamite": carrying != -1,
		"in_vehicle": in_vehicle,
		"phase": phase,
		"player_pos": player_pos,
	}


func _ready() -> void:
	_previous_mouse = Input.mouse_mode
	camera.near = 0.018
	get_viewport().msaa_3d = Viewport.MSAA_2X if _low else Viewport.MSAA_4X
	camera.far = 320
	Options.eye(camera)
	add_child(camera)
	camera.make_current()
	_lay_paper()
	add_child(audio)
	await Card.beat("camera", true)
	await audio.build()
	await Card.beat("engine", true)
	add_child(_iris)
	camera.add_child(_void_ring)
	_build_aim_ring()
	add_child(_skills)
	_skills.collected.connect(_collect)
	await Card.beat("skills", true)
	audio.set_volume(_volume)
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	layer.add_child(hud)
	_watch_passives()
	await Card.beat("hud", true)
	_skills.card = preload("res://ui/cast_receipt.gd").new()
	_skills.card.reduced = _low or _reduced
	hud.add_child(_skills.card)
	hud.resume_requested.connect(_pause.bind(false))
	hud.help_wanted.connect(_buy_help)
	hud.help_closed.connect(_resume)
	hud.kit_wanted.connect(_open_shop.bind(true))
	hud.has_kit = _journey != null and _journey.collection
	hud.lobby_requested.connect(_leave)
	hud.leave_requested.connect(_leave)
	await _build()
	if _journey and DisplayServer.get_name() != "headless":
		await hud.rehearse_supplies(self, _journey)
	_mouse(true)
	Card.loaded(get_parent())


func _build() -> void:
	await Card.beat("host")
	world = Architecture.new()
	await Card.aside(world.build.bind(_low, _reduced))
	await Card.beat("walls")
	while _heaps and _heaps.is_alive():
		await Card.beat("heaps", true)
	if _heaps:
		_heaps.wait_to_finish()
		_heaps = null
	if _returning_to_fight():
		# The reserve already includes the first four blasts, past sweeps and
		# loss bonuses. Old saves without a count have a full gun.
		collected_confetti = _journey.fight_paper if _journey.fight_paper > 0 else LIMIT
	else:
		collected_confetti = mini(LIMIT, maxi(collected_confetti, banks.swept() * AMMO_PER_PIECE))
	await Card.beat("heaps")
	add_child(world)
	world.mount_vacuum(camera)
	await Card.beat("world")
	add_child(banks)
	banks.dress(world.decks)
	banks.follow_visibility()
	await Card.beat("banks")
	_skills.configure(banks, camera, tour.kit, _room_left)
	_skills.calm = _low or _reduced
	_refresh_kit()
	_show_offers()
	world.tool.reset(_yaw)
	hud.calm = _reduced
	world.advance(0, _clock)
	_look()
	_update_hud()


## The paper takes as long as the whole valley and needs nothing from it, so it
## is laid beside it. Without a card there is nobody waiting: all at once.
var _heaps: Thread

func _lay_paper() -> void:
	banks = Paper.new()
	var scenario := get_world_3d().scenario
	var at := global_position
	var swept := _journey.valley_swept if _journey else 0
	var work := func() -> void:
		banks.build(_low, swept)
		banks.unfold(scenario, at)
	if Card.live:
		_heaps = Thread.new()
		_heaps.start(work)
	else:
		work.call()


func _build_aim_ring() -> void:
	var card := PlaneMesh.new()
	card.size = Vector2(0.096,0.096)
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://game/scale/aim_ring.gdshader")
	ink.render_priority = 4
	_aim_ring.mesh = card
	_aim_ring.material_override = ink
	_aim_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim_ring.hide()
	add_child(_aim_ring)


func _vacuum_owned() -> bool:
	return not _journey or _journey.kit.level("vacuum") > 0


func _watch_passives() -> void:
	if _journey and belt != _journey.kit.belt:
		if belt.passive_fired.is_connected(_on_passive_fired):
			belt.passive_fired.disconnect(_on_passive_fired)
		belt = _journey.kit.belt
	if not belt.passive_fired.is_connected(_on_passive_fired):
		hud.bind_belt(belt)
		belt.passive_fired.connect(_on_passive_fired)


func _on_passive_fired(id: String) -> void:
	if phase != "explore" or _paused or shopping or (_journey and belt != _journey.kit.belt):
		return
	hud.notify_passive(id, _low or _reduced)
	if audio.campaign:
		audio.campaign.play_passive(id)


func _refresh_kit() -> void:
	if banks:
		for floor_part in banks.floors:
			floor_part.view.set_luck(tour.kit.level("luck") if tour.kit else 0)
	if not _journey:
		belt.configure({"shock": tour.upgrade_level("shock"), "overdrive": 1, "magnet": 1}, tour.elite[2])
	hud.refresh_belt(in_vehicle)
	world.show_kit(belt if hud.has_kit else null)
	var wide := tour.upgrade_level("wide")
	var motor := tour.kit.level("motor") if tour.kit else tour.motor
	var reach := tour.kit.level("reach") if tour.kit else wide
	tiers = [reach, motor, wide, tour.upgrade_level("speed")]
	banks.set_shock_tier(tour.upgrade_level("shock"), tour.sweep_interval())
	_void_ring.configure(_vacuum_owned() and tour.machine() == 8 and tour.motor >= 3)
	world.vacuum_upgrades.configure(tour.machine(), tour.motor, tour.skills, _jets, _low)
	world.vacuum_upgrades.star_finish(_journey != null and _journey.has_star_finish())
	world.tool.vacuum.visible = _vacuum_owned()
	world.tool.hand.visible = not world.tool.vacuum.visible
	audio.configure_engine(tour.machine(), tour.motor)
	_iris.mat.set_shader_parameter("tempered", tour.tempered())


func _exit_tree() -> void:
	if belt.passive_fired.is_connected(_on_passive_fired):
		belt.passive_fired.disconnect(_on_passive_fired)
	if _heaps:
		_heaps.wait_to_finish()
	if DisplayServer.get_name() != "headless" and phase not in ["complete", "exit"]:
		Input.mouse_mode = _previous_mouse


func _mouse(capture: bool) -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func _clear_input() -> void:
	_keys.clear()
	_shock = false
	_suction = false
	_alt = false
	_velocity = Vector3.ZERO
	_drive = 0
	_next_pull = _clock
	_lock.let_go()
	if world:
		world.tool.reset(_yaw)


func _pause(value: bool) -> void:
	if shopping:
		_resume()
	if not value:
		_watch_passives()
	_paused = value
	_clear_input()
	_mouse(not value)
	audio.suspend(value)
	_skills.suspend(value or phase != "explore")
	hud.menu(value)


func _leave(to := "lobby") -> void:
	if phase == "exit":
		return
	if not _save_campaign("Save failed. Reopen the pause menu to retry."):
		_pause(false)
		return
	phase = "exit"
	hud.menu(false)
	_mouse(false)
	if to == "lobby":
		exit_to_lobby.emit()
	else:
		leave_requested.emit(to)


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and phase == "explore" and not _paused and hud.is_inside_tree():
		_pause(true)
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and save_on_close and not Card.busy():
		_save_campaign()


func _input(event: InputEvent) -> void:
	if phase in ["complete", "exit"]:
		return
	if event is InputEventKey:
		var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if shopping:
			if code in [KEY_ESCAPE, KEY_E, KEY_B]:
				if event.pressed and not event.echo:
					_resume()
				get_viewport().set_input_as_handled()
			return
		if code not in KEYS:
			return
		if code == KEY_ESCAPE and event.pressed and not event.echo:
			if _paused:
				hud.menus.back()
			else:
				_pause(true)
			get_viewport().set_input_as_handled()
			return
		if _paused:
			return
		get_viewport().set_input_as_handled()
		if event.echo or phase != "explore":
			return
		_keys[code] = event.pressed
		if code == KEY_E and not event.pressed:
			_release_lock()
		if event.pressed:
			match code:
				KEY_F:
					_find_paper()
				KEY_Q, KEY_C, KEY_X:
					_cast_socket(belt.equipped_id(Belt.SOCKET_KEYS.find(code)))
				KEY_V:
					_vehicle()
				KEY_E:
					_interact()
				KEY_B:
					if phase == "explore" and not in_vehicle and (_journey or _at_station()):
						# The two counters in the square open on the fight kit.
						var at_bench := _at_stand() or (armed == 4 and player_pos.distance_to(Layout.SQUARE) <= PLUNGER_RANGE)
						_open_shop(hud.has_kit and at_bench)
	elif not shopping and not _paused and phase == "explore":
		if event is InputEventMouseMotion:
			var turn := LookMotion.angles(event, _sensitivity)
			_yaw -= turn.x
			_pitch = clampf(_pitch - turn.y, -1.33, 1.3)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and _locking():
				_keys[KEY_E] = true
				_press_lock()
			elif not event.pressed and _dial >= 0:
				_keys[KEY_E] = false
				_release_lock()
			_suction = event.pressed and not _locking()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			_alt = event.pressed and not _locking()
			get_viewport().set_input_as_handled()


func _find_paper() -> void:
	if not belt.ring or _unloading() or _locking():
		return
	if not belt.skill_level("find"):
		_message(Cleaning.FIND_LOCKED)
		return
	if not scan:
		scan = Finder.new()
		add_child(scan)
	var part := banks._on(player_pos)
	scan.position.y = part.up+Paper.DECK
	if scan.scan_field(part.field,_low or _reduced,belt.find_phase(),tour.kit.level("luck")) == 0:
		_message("No paper left on this floor")
		return
	if audio.campaign:
		audio.campaign.play_ui(&"ui_focus")
	if belt.find_phase() == 3 and _smart_sweep(0,true):
		scan.advance(0.0)
		_update_hud()

func _passive_pulse(point: Vector3, radius: float, limit: int) -> int:
	var taken := banks.collect_area(player_pos,point,radius,limit)
	if taken > 0:
		_collect(taken)
	return taken

func _smart_sweep(amount: int, finding := false) -> int:
	if not belt.ring or _unloading() or _locking() or not _room_left() or not banks.left():
		return 0
	var from := player_pos+Vector3.UP*_lift
	var held := tour.kit.pending()
	var avoid: Array[Vector3] = []
	var targets := banks.crests.bind(player_pos,player_pos,Cleaning.RANGE,8,avoid,Cleaning.SEPARATION)
	var result := Cleaning.sweep(tour.kit,from,amount,_room_left(),targets,_passive_pulse,finding,
			{"chain":_flow,"rollers":in_vehicle},_shock_radius())
	if result.is_empty():
		return 0
	Flash.new().play(self,result,_low or _reduced,_skills.card,tour.kit.pending()-held,tour.tempered())
	if result.id == "shock" and not _reduced:
		banks.shock_ring(to_global(from),result.radius)
	_save_at = minf(_save_at,_clock+1.0)
	return result.taken

func _cast_socket(id: String) -> void:
	if id.is_empty():
		_message(Cleaning.EMPTY)
		return
	var state := belt.slot(id)
	var label := Skills.display_name(id)
	if not state.level:
		_message("%s   ·   Unlock in Supplies" % label)
	elif in_vehicle and id == "magnet":
		_message("Step off to use Magnet")
	elif not state.ready:
		_message(SkillCast.resting(label, state))
	elif id == "shock":
		_shock = true
	elif Skills.is_plugin(id):
		var before := banks.swept()
		_skills.sound = audio.campaign
		if _room_left() == 0:
			_message(SkillCast.BAG_FULL)
			return
		if not _skills.cast(id, player_pos):
			_message("No paper nearby" if Skills.mechanic(id) == "swarm" else "Aim at paper")
			return
		belt.activate_skill(id)
		var swept := banks.swept() - before
		_message(SkillCast.receipt(id, state.level, _skills.last) if swept else Skills.swarm_caption(id, state.level))
		_save_dirty = true
		_save_at = minf(_save_at, _clock + 1.0)
	elif belt.activate(id):
		audio.ability(id, state.level)
		_save_dirty = _journey != null
	hud.refresh_belt(in_vehicle)


const BRAKE_FIRST := "Brake to step off"

func _vehicle() -> void:
	if in_vehicle:
		if absf(_drive) > 0.05:
			_message(BRAKE_FIRST)
			return
		in_vehicle = false
		audio.collector_stop()
		for offset: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var candidate := player_pos + world.collector.basis * offset * 3.2
			if world.passable(candidate, 0.38):
				player_pos = candidate
				break
	elif player_pos.distance_to(world.collector.position) <= 5.0:
		in_vehicle = true
		player_pos = world.collector.position
		var nose := -world.collector.basis.z
		_yaw = atan2(-nose.x, -nose.z)
		_pitch = -0.12
	else:
		return
	_velocity = Vector3.ZERO
	_drive = 0
	player_pos.y = Architecture.elevation(player_pos.z)
	_skills.mounted = in_vehicle
	hud.refresh_belt(in_vehicle)
	world.tool.reset(_yaw)
	_look()


## The goal's mill. Another one must be clearly nearer to take its place.
var _target: Mill
const SWITCH := 6.0

func _nearest() -> Mill:
	if carrying >= 0:
		return world.factories[carrying]
	var best: Mill
	var distance := INF
	for site in world.factories:
		if site.destroyed or site.armed:
			continue
		var d := player_pos.distance_squared_to(site.threshold() + site.outward()*2)
		if d < distance:
			best = site
			distance = d
	if _target and is_instance_valid(_target) and not _target.destroyed and not _target.armed and best:
		if player_pos.distance_to(_target.threshold() + _target.outward()*2) < sqrt(distance) + SWITCH:
			return _target
	_target = best
	return best


func _in_reach(site: Mill) -> bool:
	var offset := site.trunk_at if carrying < 0 else site.core_at
	return player_pos.distance_to(site.position + offset) <= 3.05


func _message(text: String, rank := Say.STEP) -> void:
	if _clock < _notice_end and rank < _notice_rank and text != _notice:
		if rank == Say.STEP:
			_notice_next = [text, rank]
		return
	if _clock < _notice_end and _notice_rank == Say.STEP and rank == Say.URGENT:
		_notice_next = [_notice, _notice_rank]
	_notice = text
	_notice_rank = rank
	_notice_end = _clock + ThemeKit.notice_seconds(text)


func _next_message() -> void:
	if _clock >= _notice_end and not _notice_next.is_empty():
		var waiting := _notice_next
		_notice_next = []
		_message(waiting[0], waiting[1])


## Each hint goes for good once the player has done it, or after its time.
func _open_shop(fight_kit := false) -> void:
	shopping = true
	_skills.suspend(true)
	_clear_input()
	audio.suspend(true)
	_mouse(false)
	if _journey:
		var seen := maxi(_journey.seen_drive, _journey.unseen_drive())
		if seen > _journey.seen_drive:
			_journey.seen_drive = seen
			_save_dirty = true
		_save_campaign()
	hud.open_shop(self, _journey, "", fight_kit)
	# After the shop has taken its first focus, or that would cut the click off.
	audio.cue("ui_click")
	_update_hud()


## The stand on the square: help for the fight, once each.
func _open_stand() -> void:
	shopping = true
	_skills.suspend(true)
	_clear_input()
	audio.suspend(true)
	_mouse(false)
	_save_campaign()
	hud.open_help(cash, HELP, _journey.kit.boss_help)
	audio.cue("ui_click")
	_update_hud()


## The money and the help reach the save together, or neither changes hands.
func _buy_help(id: String) -> void:
	if not shopping or _journey == null or not HELP.has(id):
		return
	var kit := _journey.kit
	if kit.boss_help.get(id, false) or kit.cash < HELP[id]:
		audio.cue("shop_denied")
		return
	var before := kit.boss_help.duplicate()
	kit.cash -= HELP[id]
	kit.boss_help[id] = true
	if not _journey.checkpoint():
		kit.cash += HELP[id]
		kit.boss_help = before
		audio.cue("shop_denied")
		hud.open_help(cash, HELP, kit.boss_help, "Could not save. Nothing was paid.")
		return
	_save_dirty = false
	_save_at = INF
	audio.purchase("help", 4, false)
	_show_offers()
	hud.open_help(cash, HELP, kit.boss_help)
	_update_hud()


## What is bought has left the counter.
func _show_offers() -> void:
	var help: Dictionary = _journey.kit.boss_help if _journey else {}
	world.offers.Bottle.visible = not help.get("tonic", false)
	world.offers.Medal.visible = not help.get("second_try", false)


func _resume() -> void:
	if not shopping:
		return
	_watch_passives()
	shopping = false
	_skills.suspend(false)
	hud.close_shop()
	_clear_input()
	audio.suspend(false)
	audio.cue("ui_click")
	_mouse(true)
	_update_hud()


func _charge_cost() -> int:
	return belt.charge_cost()


func _shock_radius() -> float:
	if _journey:
		return _journey.kit.shock_reach()
	return maxf(3.6, belt.shock_radius())


func _skill_swapped(_socket: int, _id: String) -> void:
	hud.refresh_belt(in_vehicle)
	world.show_kit(belt if hud.has_kit else null)
	_save_dirty = true
	if not _save_campaign():
		_resume()


func _buy_upgrade(id: String) -> void:
	if not shopping or in_vehicle or not (_journey or _at_station()):
		return
	var equipped := _vacuum_owned()
	var accepted := false
	match id:
		"service":
			accepted = _journey != null and _journey.kit.claim_service(_journey.hotel_clean())
		"temper":
			accepted = tour.fit_temper()
		"riptide":
			if _journey and _journey.current == Activities.TIDAL:
				var saved: Dictionary = _journey.rooms.get(str(Activities.TIDAL), {})
				accepted = tour.fit_with_pumps(Activities.count_done(Activities.bits(Activities.TIDAL, saved)))
				_jets = _jets or accepted
		_:
			accepted = tour.buy_upgrade(id)
	if not accepted:
		audio.cue("shop_denied")
		return
	_refresh_kit()
	if _journey:
		_save_dirty = true
		if _save_campaign():
			hud.refresh_shop()
		else:
			_resume()
	else:
		_resume()
	var fitted_vacuum := not equipped and _vacuum_owned()
	var tier := 4 if id in ["riptide", "temper"] else tour.upgrade_level(id)
	audio.purchase(id, tier, fitted_vacuum, tour.kit)
	if fitted_vacuum:
		world.tool.equip_vacuum()
	_update_hud()


func _fit_temper() -> void:
	_buy_upgrade("temper")


func _save_campaign(failure := "Could not save your supplies. Return to Cleanup Service to retry.") -> bool:
	if not _journey or not _save_dirty:
		return true
	_journey.valley_swept = maxi(_journey.valley_swept, banks.swept())
	if _journey.checkpoint():
		_save_dirty = false
		_save_at = INF
		return true
	_save_at = INF
	_message(_journey.save_message(failure), Say.URGENT)
	return false


func _at_station() -> bool:
	return player_pos.distance_to(Layout.SERVICE) <= Station.RANGE


func _at_stand() -> bool:
	return _journey != null and player_pos.distance_to(Layout.STAND) <= STAND_RANGE


func _interact() -> void:
	if phase != "explore" or in_vehicle:
		return
	if _at_station():
		_begin_unload()
		return
	if _at_stand():
		_open_stand()
		return
	if player_pos.distance_to(Layout.SQUARE) <= PLUNGER_RANGE:
		if armed < 4:
			audio.cue("shop_denied")
		elif shots() < FULL_SHOTS and not _warned:
			_warned = true
			audio.cue("latch", 0.6)
		else:
			_begin_chain()
		return
	var site := _nearest()
	if not site or not _in_reach(site):
		return
	if carrying < 0 and not site.taken:
		site.taken = true
		site.star.hide()
		carrying = site.index
		audio.pick_up()
	elif _dial < 0:
		_dial = site.index
		_lock = Lock.new(site.index, _reduced)
		_stepping = STEP_UP
		_keys.erase(KEY_E) # This press planted the charge; the next one works the lock.
		_suction = false
		_alt = false
		site.dial(_lock.needle + 0.5, 0)
		audio.cue("tick")
	else:
		_press_lock()
	_update_hud()


## The player stands at an open lock. The vacuum is put down meanwhile.
func _locking() -> bool:
	return _dial >= 0 and not in_vehicle and _in_reach(world.factories[_dial])


func _press_lock() -> void:
	if _lock.press():
		_sink_pin()
	elif _lock.missed:
		audio.cue("shop_denied")


func _release_lock() -> void:
	if _dial < 0:
		return
	if _lock.release():
		_sink_pin()
	elif _lock.missed:
		audio.cue("shop_denied")


func _sink_pin() -> void:
	var site := world.factories[_dial]
	site.dial(_lock.needle + 0.5, _lock.hits)
	audio.lock_tap(armed, _lock.hits - 1)
	if _lock.hits == 3:
		_arm(site)
		audio.armed(armed)


func _work_lock(dt: float) -> void:
	var site := world.factories[_dial]
	if not _locking():
		_lock.let_go()
		site.effort = 1.0
		return
	if _stepping > 0.0:
		# One step up to the dial, unless the player walks.
		_stepping = 0.0 if _velocity.length() > 0.5 else _stepping - dt
		var part := minf(1.0, dt * 11.0)
		player_pos.x = lerpf(player_pos.x, site.position.x + site.core_at.x + STANCE.x, part)
		player_pos.z = lerpf(player_pos.z, site.position.z + site.core_at.z + STANCE.z, part)
		_yaw = lerp_angle(_yaw, 0.0, part)
		_pitch = lerpf(_pitch, -0.075, part)
	var missed := _lock.missed
	match _lock.tick(dt, _keys.get(KEY_E, false)):
		"tick":
			audio.cue("tick")
		"pin":
			_sink_pin()
			return
	if _lock.missed and not missed:
		audio.cue("shop_denied")
	site.effort = _lock.effort()
	site.dial(_lock.needle + 0.5, _lock.hits)


func _returning_to_fight() -> bool:
	return _journey != null and _journey.valley_cleared and not _journey.boss_defeated


## The preview and the explosions must count the same four blasts just once.
func _blast_reward() -> int:
	return 0 if _returning_to_fight() else BLAST_PAPER


func shots() -> int:
	return (collected_confetti + _blast_reward() * (4 - factories_destroyed)) / SHOT


func _hear_mill() -> void:
	var best := Vector3.INF
	for site in world.factories:
		if not site.destroyed and (not best.is_finite() or player_pos.distance_squared_to(site.position) < player_pos.distance_squared_to(best)):
			best = site.position
	audio.mill_near(to_global(best) if best.is_finite() else best, _lock.effort() if _locking() else 1.0)


## An armed workshop stops once the player is outside and can see it.
func _quiet_mills() -> void:
	for site in world.factories:
		if site.armed and site.quiet == 0.0 and not site.destroyed:
			var d := player_pos-site.position
			if absf(d.x) > Mill.WIDTH or absf(d.z) > Mill.DEPTH:
				site.settle(_clock)
				audio.settled(armed)


func _arm(site: Mill) -> void:
	if site.armed:
		return
	site.arm()
	world.circuits[site.index].emission_energy_multiplier = 2.4
	armed += 1
	carrying = -1
	_dial = -1
	site.effort = 1.0


func _held(key: Key) -> float:
	return 1.0 if _keys.get(key, false) else 0.0


## The step, the speed and the footing of a hall. Nothing eases in or out.
func _move(dt: float) -> void:
	var lean := Controls.stick()
	var steer := clampf(_held(KEY_D) - _held(KEY_A) + lean.x, -1.0, 1.0)
	var throttle := clampf(_held(KEY_W) - _held(KEY_S) - lean.y, -1.0, 1.0)
	var radius := 1.96 if in_vehicle else 0.38
	if in_vehicle:
		var braking := _held(KEY_SPACE) > 0.0 or throttle * _drive < 0.0
		var target := throttle * (Ride.TOP_SPEED if throttle >= 0.0 else Ride.REVERSE)
		_drive = move_toward(_drive, 0.0 if braking else target, dt * (Ride.BRAKING if braking else Ride.ACCEL if target else 4.25))
		_yaw -= steer * dt * 1.6 * clampf(_drive / 3.0, -1.0, 1.0)
		_velocity = Vector3.FORWARD.rotated(Vector3.UP, _yaw) * _drive
		# The advice is taken: the key line below says the rest.
		if absf(_drive) <= 0.05 and _notice == BRAKE_FIRST:
			_notice_end = minf(_notice_end, _clock)
		world.brush.rotation.x -= dt * _drive * (0.2 if _reduced else 1.4)
		audio.collector(dt, _drive / Ride.TOP_SPEED, throttle, _suction or _alt)
	else:
		var direction := Vector3(steer, 0, -throttle).limit_length(1.0).rotated(Vector3.UP, _yaw)
		var moving := not direction.is_zero_approx()
		var sprint := _held(KEY_SHIFT) > 0
		var speed := tour.kit.step(dt, moving, sprint) if tour.kit else (5.4 if sprint and tour.rank >= 1 else 3.4)
		if _alt_ready() and tour.machine() >= 4 and tour.machine() != 7 and _room_left() > 0 and banks.left() > 0:
			# The heavy machines pull their driver along.
			speed = maxf(speed, 7.0 if tour.machine() == 8 else 4.2)
			if not moving and not _keys.get(KEY_S, false) and not _keys.get(KEY_A, false):
				direction = Vector3.FORWARD.rotated(Vector3.UP, _yaw) * 0.55
		_velocity = direction * speed
		_step_sound(dt, sprint)
	var before := player_pos
	for axis in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		var next := player_pos
		next[axis] += _velocity[axis] * dt
		if world.passable(next, radius):
			player_pos = next
	if in_vehicle and absf(_drive) > 0.5 and before.distance_to(player_pos) < absf(_drive) * dt * 0.3:
		_drive = 0.0
	player_pos.y = Architecture.elevation(player_pos.z)
	_follow_surface(dt)
	if in_vehicle:
		world.collector.position = player_pos + Vector3.UP * _lift
		var slope := atan(0.5) if player_pos.z < Layout.RAMP_FOOT and player_pos.z > Layout.RAMP_HEAD else 0.0
		world.collector.basis = Basis(Vector3.RIGHT, slope) * Basis(Vector3.UP, _yaw)
	_look()
	if _dial >= 0:
		_work_lock(dt)
	_step_unload(dt)
	_stow(dt)
	_sweep(dt, steer)


## Climb onto paper at once, drop off it with weight. Same curve as in a hall.
func _follow_surface(dt: float) -> void:
	var target := banks.footing(player_pos)
	if target >= _lift:
		_fall = 0.0
		_lift = maxf(target - 0.40, lerpf(_lift, target, 1.0 - exp(-23.0 * dt)))
	else:
		_fall = minf(6.0, _fall + dt * 19.0)
		_lift = move_toward(_lift, target, _fall * dt)
		if _lift == target:
			_fall = 0.0


## The nozzle drops out of the way of a counter, as at every station.
func _stow(dt: float) -> void:
	var low := not in_vehicle and not (_suction or _alt) and (_at_station() or _at_stand() or player_pos.distance_to(Layout.SQUARE) <= PLUNGER_RANGE)
	var rest := -0.21 if low else 0.0
	world.nozzle.position.y = rest if _reduced else move_toward(world.nozzle.position.y, rest, 0.78 * dt)


## Boots on the paving, by distance covered.
func _step_sound(dt: float, sprint: bool) -> void:
	var speed := Vector2(_velocity.x, _velocity.z).length()
	if speed < 1.0:
		return
	_stride += speed * dt
	if _stride < (3.3 if sprint else 2.3):
		return
	_stride = 0.0
	_foot = _foot % 3 + 1
	audio.cue("step_%d" % _foot, randf_range(0.94, 1.06), -8.0 if sprint else -11.0)


func _alt_ready() -> bool:
	return _alt and not in_vehicle and _vacuum_owned() and tour.machine() >= 2


## Same brush as GrandTour._brush_radius, without the hall-only attachments.
func _brush_radius(alt: bool) -> float:
	var radius := tour.kit.floor_radius(banks.swept(),Paper.TOTAL) if tour.kit else tour.radius()
	radius += mini(4, _flow / 6) * 0.10 + belt.radius_bonus()
	if alt:
		radius *= 1.5
		match tour.machine():
			5:
				if _recharge <= 0.0:
					radius += 0.65
			7:
				radius += 0.60 + 0.45 * sin(_tide)
	return radius


func _brush_reach(alt: bool) -> float:
	if alt and tour.machine() == 7:
		return tour.riptide_reach() if _jets else tour.reach() + Tour.NAUTILUS_REACH
	return tour.reach()+(belt.radius_bonus() if belt.ring else 0.0)


## One pull of the machine the player brought, at the halls' own strength.
## Room in the bag for this many more pieces.
func _room_left() -> int:
	return maxi(0, tour.capacity() - bag)


## One pull of the machine the player brought, by the rules of a hall.
func _pull_paper(alt: bool, burst: bool) -> int:
	var kit := tour.kit
	var machine := tour.machine()
	var ready := _recharge <= 0.0
	var power := tour.power(_flow)
	var flow := mini(4, _flow / 6)
	var style := {"burst": burst, "near": belt.ready("shock"), "seek": (alt and machine >= 3) or tour.elite[1] >= 3}
	if alt and not burst:
		if tour.rank >= 4:
			power *= 2
		match machine:
			2:
				power += power * flow / 10
			3:
				style.vortex = true
			4:
				style.harvest = true
			5:
				if ready:
					power *= 3
					style.aurora = true
			6:
				power += int(power * flow * 0.35)
				style.bellows = (flow + 1) * 0.2
			7:
				style.tide = 0.5 + 0.5 * sin(_tide)
			8:
				if ready:
					power *= 4
	var radius := _brush_radius(alt)
	if burst:
		radius = _shock_radius()
		power = kit.shock_power({"chain": _flow, "rollers": in_vehicle}) if kit else power * tour.shock_multiplier()
	elif kit:
		power = kit.ordinary_limit(power)
	else:
		power = belt.pull_limit(power)
		if _transfer_left > 0.0:
			power += power / 2
	var got := 0
	if in_vehicle:
		if not burst:
			power *= 3
			radius = minf(2.25, 0.88 + tour.radius() * 0.44)
		got = banks.roll(to_local(world.brush.global_position), _yaw, mini(power, _room_left()), radius, burst)
	else:
		got = banks.pull(camera.position, -camera.basis.z, mini(power, _room_left()), radius, _brush_reach(alt), style)
		if got == 0 and not burst and Cleaning.can_magnet(kit):
			got = banks.pull(camera.position,-camera.basis.z,mini(power,_room_left()),
					radius+Belt.Passives.EXTRA_REACH,_brush_reach(alt)+Belt.Passives.EXTRA_REACH,style)
			if got > 0:
				belt.effects.fire("magnet",belt.training)
	if burst and got > 0 and not _reduced:
		banks.shock_ring(to_global(banks.last_hit), radius)
	if got > 0 and alt and not burst:
		if machine == 7:
			_tide = fposmod(_tide + 0.45, TAU)
		elif machine == 5 and ready:
			_recharge = 1.2
		elif machine == 8 and ready:
			_recharge = 0.5 if kit and kit.items.has("cam") else 0.7
			world.vacuum_upgrades.strike_piston(_low or _reduced)
	return got


## The last scraps fly in from anywhere while the player holds the vacuum.
func _gather(dt: float, holding: bool) -> int:
	_scrap_wait = maxf(0.0, _scrap_wait - dt)
	var left := banks.left()
	if not holding or _scrap_wait > 0.0 or left <= 0 or left > int(Paper.TOTAL * LAST_SCRAPS):
		return 0
	if _scrap_step == 0:
		_scrap_step = maxi(1, ceili(left / 16.0))
		_message("Last scraps   ·   They come to you")
	_scrap_wait = 0.16
	return banks.gather(camera.position, mini(_scrap_step, _room_left()))


func _sweep(dt: float, steer: float) -> void:
	var available := not belt.ring or (_room_left() > 0 and not _unloading() and not _locking())
	belt.tick(dt,available,available and not in_vehicle)
	if scan and scan.visible:
		if scan._field == banks._on(player_pos).field:
			scan.advance(dt)
		else:
			scan.clear()
	_shock_fx = maxf(0.0, _shock_fx - dt)
	_recharge = maxf(0.0, _recharge - dt)
	_flow_left = maxf(0.0, _flow_left - dt)
	if _flow_left <= 0.0:
		_flow = 0
		_tide = 0.0
	_iris.tick(dt)
	var kit := tour.kit
	var cadence := tour.sweep_interval()
	var overdrive := belt.pull_limit(100) / 100.0
	if kit:
		kit.tick_transfer(dt)
	elif not _transfer_armed:
		_transfer_left = maxf(0.0, _transfer_left - dt)
	var alt := _alt_ready()
	var holding := (_suction or alt or (in_vehicle and _alt)) and _room_left() > 0 and not _unloading()
	var vacuuming := holding
	var due := vacuuming and _clock >= _next_pull
	var struck := false
	var got := 0
	if _shock or due:
		var charged := _recharge <= 0.0
		if _unloading() or _room_left() == 0:
			if _shock:
				_message(SkillCast.BAG_FULL)
				_shock = false
		else:
			got = _pull_paper(alt, _shock)
			if _shock and got == 0:
				_message("Aim at paper")
		struck = charged and _recharge > 0.0
	if due and not _shock:
		# Keep the fraction of a tick between pulls, but never a backlog.
		_next_pull = maxf(_next_pull + cadence, _clock)
	elif not vacuuming:
		_next_pull = _clock
	if got > 0:
		_flow = mini(24, _flow + 1)
		_flow_left = 1.2
		if kit:
			kit.record_intake(got, _shock)
		else:
			belt.record_pull(got, _shock)
			if not _shock:
				_transfer_armed = false
		if not in_vehicle and _vacuum_owned():
			world.tool.sweep(cadence)
		elif not in_vehicle:
			world.tool.pickup(camera.to_local(to_global(banks.last_hit)))
			audio.cue("paper")
		_collect(got)
		if belt.ring and not _shock:
			_smart_sweep(got)
		if _shock:
			var tier := tour.upgrade_level("shock")
			_shock_fx = Belt.RECOVERY
			_iris.fire(camera, to_global(banks.last_hit),
					_low or _reduced, false, tier, in_vehicle)
			audio.ability("shock", tier, tour.tempered())
	_shock = false
	if _vacuum_owned() and not in_vehicle:
		var scraps := _gather(dt, holding)
		if scraps > 0:
			_collect(scraps)
	var hand_vacuum := holding and not in_vehicle and _vacuum_owned()
	_animate_tool(dt, steer, hand_vacuum, overdrive > 1.0 or alt)
	var pressure_limit := maxi(1, tour.power())
	var pressure := mini(got, pressure_limit)
	if got > 0 and not in_vehicle and _vacuum_owned():
		world.vacuum_upgrades.take_load(pressure, pressure_limit)
		_void_ring.load_level = clampf(float(pressure) / pressure_limit, 0.0, 1.0)
	elif got > 0 and in_vehicle:
		audio.collector_load(pressure, pressure_limit)
	audio.vacuum(hand_vacuum, got > 0 and _vacuum_owned(), dt, pressure, pressure_limit,
			overdrive > 1.0 or struck, alt, struck)
	var intake := world.brush if in_vehicle else world.vacuum_intake
	_void_ring.advance(dt, intake.global_position, hand_vacuum or _shock_fx > 0.22, _low or _reduced)
	# End at the apparent mouth of the near-field tool, never inside the lens.
	var mouth := to_local(intake.global_position)
	if not in_vehicle:
		mouth = camera.position + (mouth - camera.position) / world.nozzle.scale.x
	banks.animate(dt, mouth, camera.position)
	_show_target(holding, alt)


func _show_target(held: bool, alt: bool) -> void:
	var at := Vector3.INF
	if not in_vehicle and _vacuum_owned() and _room_left() > 0 and not _locking():
		at = banks.preview(camera.position, -camera.basis.z, _brush_radius(alt), _brush_reach(alt))
	_aim_ring.visible = at.is_finite()
	if not _aim_ring.visible:
		banks.show_brush(Vector3.ZERO, 0.0, 0.0)
		return
	_aim_ring.position = at
	_aim_ring.quaternion = Quaternion(Vector3.UP, at.direction_to(camera.position))
	_aim_ring.scale = Vector3.ONE * minf(5.0, at.distance_to(camera.position))
	banks.show_brush(to_global(at), _brush_radius(alt), 0.95 if held else 0.58)


func _animate_tool(dt: float, steer: float, active: bool, overdrive: bool) -> void:
	if in_vehicle:
		return
	if not _vacuum_owned():
		world.tool.animate_pickup(dt, _yaw, _low or _reduced)
		return
	var cast_weight := 0.0
	if _iris.visible and _shock_fx > 0.42:
		cast_weight = Tool.cast_load(Belt.RECOVERY - _shock_fx, tour.upgrade_level("shock"))
	world.tool.set_suction_active(active or _shock_fx > 0.22)
	world.tool.animate_sweep(dt, _yaw, steer, _low or _reduced, cast_weight)
	world.tool.animate_airflow(dt, camera.global_position, _low or _reduced)
	world.vacuum_upgrades.animate(dt, active or _shock_fx > 0.0, (active and overdrive) or _shock_fx > 0.0)


func _collect(got: int) -> void:
	var before := shots()
	var first := collected_confetti == 0
	collected_confetti = mini(LIMIT, collected_confetti + got * AMMO_PER_PIECE)
	if _returning_to_fight() and _journey.fight_paper > 0:
		_journey.fight_paper = collected_confetti
	if first and got > 0:
		_message("Paper is your ammo against the Proprietor", Say.HINT)
	if before < FULL_SHOTS and shots() >= FULL_SHOTS:
		_message("%d shots: enough for the fight. More still counts" % FULL_SHOTS, Say.RECEIPT)
	hud.picked(got)
	if tour.kit:
		if tour.kit.deposit(got) and _journey:
			Tour.Foil.pickup(tour.kit,Journey.WORKS,banks.swept(),got)
			_journey.valley_swept = maxi(_journey.valley_swept,banks.swept())
			if _clock>=_notice_end and not in_vehicle and _room_left()>0:
				var hint: String = _journey.fitting_notice()
				if hint:
					_message(hint,Say.HINT)
		_save_dirty = true
	else:
		# The standalone tour's sale counter counts this paper as its own.
		tour.bin += got
		tour.removed += got
	if _room_left() == 0:
		audio.cue("full")


func _unloading() -> bool:
	return _journey.unloading() if _journey else _selling >= 0.0


## E at the station: the sack flies, the timer runs, then the money comes.
func _begin_unload() -> void:
	if _unloading():
		return
	if bag == 0:
		_message("Bin empty")
		return
	if _journey:
		if not _journey.hotel.begin_unload():
			return
	else:
		_selling = 0.0
	_ring_sale()
	_suction = false
	_alt = false
	if _notice == Ledger.CANCELLED:
		_notice_end = _clock
	world.sack.toss(camera)
	audio.cue("unload")


func _step_unload(dt: float) -> void:
	if world.sack.tick(dt):
		_ring_sale()
	if not _unloading():
		return
	var near := _at_station() and not in_vehicle
	var paid := 0
	if _journey:
		paid = _journey.hotel.step_unload(dt, near)
	else:
		_selling = -1.0 if not near else _selling + dt
		if _selling >= Station.THROW:
			_selling = -1.0
			paid = tour.unload()
			_transfer_left = tour.quick_bonus()
			_transfer_armed = _transfer_left > 0.0
	if _unloading():
		return
	if not near:
		world.sack.cancel()
		_message(Ledger.CANCELLED)
		return
	if _journey:
		if paid > 0:
			_journey.pace().record_sale(paid)
		_save_dirty = true
		_save_at = minf(_save_at, _clock + 0.2)
	_paid = paid > 0
	if world.sack.elapsed < 0.0:
		_ring_sale()


func _ring_sale() -> void:
	if _paid:
		_paid = false
		audio.cue("money")


func _look() -> void:
	world.nozzle.visible = not in_vehicle and not _locking()
	camera.position = player_pos + Vector3.UP * (Architecture.TOP + _lift + (EYE_DRIVING if in_vehicle else EYE))
	if in_vehicle:
		camera.position += Vector3.BACK.rotated(Vector3.UP, _yaw) * 0.66
	camera.rotation = Vector3(_pitch, _yaw, 0)


func _begin_chain() -> bool:
	# Only the first blackout saves. On a replay, checkpoint new pickups
	# while the player can still retry at the detonator.
	if _returning_to_fight() and not _save_campaign("Paper not saved   ·   E  Retry detonator"):
		return false
	if shopping:
		_resume()
	_clear_input()
	_iris.hide()
	_void_ring.hide()
	_aim_ring.hide()
	_skills.suspend(true)
	world.nozzle.hide()
	banks.hide()
	if audio.campaign:
		audio.campaign.stop_passives()
	audio.vacuum(false,false,1)
	audio.collector_stop()
	audio.mill_near(Vector3.INF)
	_latched = false
	_eyes_open = false
	phase = "chain"
	_elapsed = 0
	_update_hud()
	return true


func _blast(site: Mill) -> void:
	if site.destroyed:
		return
	site.explode()
	factories_destroyed += 1
	collected_confetti = mini(LIMIT, collected_confetti + _blast_reward())
	world.circuits[site.index].emission_energy_multiplier = 0.0
	audio.cue("burst_%d" % clampi(factories_destroyed - 1, 0, 3))
	audio.paper_rain(1.9 if factories_destroyed < 4 else 2.6)


func _chain() -> void:
	world.plunger.position.y = 1.976-0.52*smoothstep(0,0.19,_elapsed)
	world.sunset(smoothstep(0.1,3.9,_elapsed))
	if not _latched and _elapsed >= 0.19:
		# The handle bottoms out.
		_latched = true
		audio.cue("latch", 0.72)
	if _elapsed < 0.44:
		camera.position = Layout.SQUARE+Vector3(1.2,2.25,3.2)
		camera.look_at(to_global(Layout.SQUARE+Vector3.UP*1.1),Vector3.UP)
		return
	var shot := (_elapsed-0.44)/1.08
	while factories_destroyed < 4 and factories_destroyed <= floori(shot):
		_blast(world.factories[CHAIN[factories_destroyed]])
	if shot >= 4.0:
		_start_reveal(REVEAL_TIME)
		return
	var site := world.factories[CHAIN[floori(shot)]]
	var glide := 0.0 if _reduced else smoothstep(0.0,1.0,fposmod(shot,1.0))
	var side := -signf(site.position.x)
	# On this side of the cableway, or the wire crosses the picture.
	camera.position = site.position+Vector3(side*(9+7*glide),19+8*glide,35+5*glide)
	camera.position.z = minf(camera.position.z,7.5+3.0*glide)
	camera.look_at(to_global(site.position+Vector3.UP*(10+5*glide)),Vector3.UP)


func _start_reveal(duration: float) -> void:
	phase = "sunset"
	_elapsed = 0.0
	_reveal_time = duration
	world.sunset(1.0)
	# The score is cut to the full-length reveal.
	_scored = is_equal_approx(duration, REVEAL_TIME) and audio.awaken()
	if not _scored:
		audio.cue("sunset")
	_reveal(0.0)


func _reveal(dt: float) -> void:
	var t := clampf(_elapsed/_reveal_time,0.0,1.0)
	var lift := smoothstep(0.0,0.92,t)
	var push := 0.0 if _reduced else smoothstep(0.41,1.0,t)
	# The shot is framed on the citadel, whatever its place and size.
	camera.position = Layout.CITADEL+Layout.CITADEL_SIZE*Vector3(0,20+23*lift,89-35*push)
	camera.look_at(to_global(Layout.CITADEL+Layout.CITADEL_SIZE*Vector3(0,31+36*lift,10+29*lift)),Vector3.UP)
	world.sun.awaken(t,dt,camera.global_position)


func trigger_test_detonate_all() -> void:
	# Keep the host fixture's immediate payout and deterministic 117 + 240 ticks.
	if phase != "explore":
		return
	if _paused:
		_pause(false)
	if not _begin_chain():
		return
	for site in world.factories:
		_arm(site)
		_blast(site)
	_start_reveal(BLAST_TIME)
	_update_hud()


func _physics_process(delta: float) -> void:
	if _paused or shopping or phase in ["complete","exit"]:
		return
	_clock += delta
	if _clock >= _save_at:
		_save_campaign()
	if phase != "blackout":
		world.advance(delta,_clock)
	match phase:
		"explore":
			_move(delta)
			if scan and phase != "explore":
				scan.clear()
			_hear_mill()
			_quiet_mills()
			_next_message()
		"chain":
			_elapsed += delta
			_chain()
		"sunset":
			_elapsed += delta
			_reveal(delta)
			if _elapsed >= _reveal_time-0.00001:
				phase = "blackout"
				_elapsed = 0
				world.hide()
				if not _scored:
					audio.cue("awake")
		"blackout":
			_elapsed += delta
			if not _eyes_open and _elapsed >= EYES_OPEN:
				_eyes_open = true
				if not _scored:
					audio.cue("catch", 0.6)
			if _elapsed >= BLACKOUT_TIME-0.00001:
				phase = "complete"
				_mouse(false)
				blackout_complete.emit(collected_confetti)
				return
	_update_hud()


func _update_hud() -> void:
	hud.cinematic = phase != "explore"
	hud.blackout = _elapsed if phase == "blackout" else -1.0
	hud.queue_redraw()
	hud.panel.visible = not hud.cinematic and not _paused and not shopping
	if hud.cinematic:
		return
	var site := _nearest()
	var target := _waypoint(site)
	hud.prompt = ""
	hud.lock = null
	hud.arming = _dial >= 0
	hud.shots = shots()
	hud.full_shots = FULL_SHOTS
	if player_pos.distance_to(Layout.SQUARE) > PLUNGER_RANGE + 1.0:
		_warned = false
	hud.at_plunger = false
	hud.last_call = false
	if in_vehicle:
		hud.prompt = "V  Step off" if absf(_drive) <= 0.05 else "Space  Brake"
	elif _unloading():
		hud.prompt = Ledger.UNLOADING
	elif _at_station():
		if bag > 0:
			hud.prompt = PassUI.sale_prompt(_journey, true) if _journey else "E  Unload    B  Supplies"
		else:
			hud.prompt = "B  Supplies"
	elif _at_stand():
		hud.prompt = "E  Fight supplies    B  Fight kit" if hud.has_kit else "E  Help for the fight"
	elif player_pos.distance_to(Layout.SQUARE) <= PLUNGER_RANGE:
		hud.at_plunger = true
		# The shots stand beside the bag.
		hud.last_call = _warned and shots() < FULL_SHOTS
		hud.prompt = ("E  Fight with %d shots" % shots() if hud.last_call else "E  Slam Master Detonator") if armed == 4 else "Master Detonator  ·  %d / 4 armed" % armed
		if armed == 4 and hud.has_kit:
			hud.prompt += "    B  Fight kit"
	elif site and _in_reach(site):
		if _dial >= 0:
			hud.lock = _lock
			hud.prompt = _lock.prompt()
			var middle := to_global(site.position + site.core_at + DIAL)
			hud.dial_at = Vector2.INF if camera.is_position_behind(middle) else camera.unproject_position(middle)
			hud.dial_radius = hud.dial_at.distance_to(camera.unproject_position(middle + camera.global_basis.x * 0.5)) if hud.dial_at.is_finite() else 0.0
		else:
			hud.prompt = "E  Take Dynamite" if carrying < 0 else "E  Plant Dynamite"
	elif player_pos.distance_to(world.collector.position) <= 3.2:
		hud.prompt = "V  Board Rail Collector"
	elif bag > 0 and _journey and PassUI.approaching_station(player_pos, -camera.global_basis.z, Vector2(Layout.SERVICE.x, Layout.SERVICE.z)):
		hud.prompt = PassUI.sale_prompt(_journey, false)
	# The arrow gives way to a prompt, as in the halls. A driver keeps it.
	var way := hud.lock == null and not _unloading() and (hud.prompt.is_empty() or in_vehicle)
	hud.arrow.indicate(Door.bearing(camera, Vector2(target.x, target.z)) if way else Vector2.ZERO)
	var kit := tour.kit
	hud.aim(world.tool.sweep_time if _vacuum_owned() else 0.0, kit.stride if kit else null)
	hud.refresh({"cleaned": banks.swept(), "total": Paper.TOTAL, "armed": armed, "cash": cash, "bag": bag,
		"foil_earned":tour.kit.foil_earned if tour.kit else 0,
			"capacity": tour.capacity(), "pending": kit.pending() if kit else 0,
			"unload_progress": _unload_progress(), "timed_unload": _unloading(),
			"tool": "Rail Collector" if in_vehicle else (kit.title() if kit else "Lobby Vac"),
			"notice": _notice if _clock < _notice_end else ""}, carrying >= 0)


func _unload_progress() -> float:
	if _journey:
		return _journey.hotel.unload_progress()
	return _selling / Station.THROW if _selling >= 0.0 else -1.0


## Where the goal line sends the player, and the name for it.
func _waypoint(site: Mill) -> Vector3:
	if bag >= tour.capacity() and carrying < 0 and _dial < 0:
		hud.destination = "station"
		for mill in world.factories:
			var off := player_pos-mill.position
			if absf(off.x) <= Mill.WIDTH and absf(off.z) <= Mill.DEPTH:
				return mill.position+Mill.DOOR # First out by the door.
		return _approach(Layout.SERVICE + Vector3(0, 0, 1.6))
	for other in world.factories:
		var d := player_pos-other.position
		if absf(d.x) <= Mill.WIDTH and absf(d.z) <= Mill.DEPTH and other != site:
			hud.destination = "Exit workshop"
			hud.next_mill = Mill.TITLES[site.index] if site else "detonator"
			return other.position+Mill.DOOR
	if not site:
		hud.destination = "Master Detonator"
		return _approach(Layout.SQUARE)
	var q := player_pos-site.position
	if (absf(q.x) < Mill.WIDTH and absf(q.z) < Mill.DEPTH) or (absf(q.x)<2.2 and q.z>0 and q.z<12):
		hud.destination = "Core Pedestal" if carrying >= 0 else "Smiling Sun Trunk"
		return site.position+(site.core_at if carrying>=0 else site.trunk_at)
	hud.destination = Mill.TITLES[site.index]
	return _approach(site.position+Mill.DOOR)


## Down the avenue, across the square, then up the right road. The way across
## leads round the front of the detonator, never through it.
func _approach(target: Vector3) -> Vector3:
	if player_pos.z > 18.0:
		return Vector3(0, 0, 36) if absf(player_pos.x) > 4.0 and player_pos.z > 37.0 else Vector3(0, 0, 16)
	var here := snappedf(player_pos.x, Layout.BAY)
	var on_road := player_pos.z < 11.4 and here != 0.0 and absf(player_pos.x - here) < 3.4
	if (player_pos.z < 6.0 or on_road) and (absf(target.x - player_pos.x) > 6 or target.z > 7.0):
		return Vector3(here, 0, 12)
	var round := minf(player_pos.x, target.x) < -1.6 and maxf(player_pos.x, target.x) > 1.6
	var front := player_pos.z > 14.4 and absf(player_pos.x) < 3.6
	if round and player_pos.z < 15.4 and not front:
		return Vector3(signf(player_pos.x) * 3.4, 0, 16.1)
	if player_pos.z >= 6.0 and target.z < 6 and absf(target.x - player_pos.x) > 2.5:
		return Vector3(target.x, 0, 15.6)
	return target


