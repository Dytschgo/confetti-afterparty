extends Node3D

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const Card = preload("res://ui/room_card.gd")
const Controls = preload("res://game/controls.gd")

const Ledger = preload("res://game/ledger.gd")
const Venue = preload("res://game/venue.gd")
const PaperView = preload("res://game/paper_view.gd")
const Field = preload("res://game/paper_field.gd")
const Sounds = preload("res://game/sounds.gd")
const CleanerVoice = preload("res://game/cleaner_voice.gd")
const NarratorVoice = preload("res://game/narrator_voice.gd")
const VoiceLines = preload("res://game/voice_lines.gd")
const RoomMusic = preload("res://game/room_music.gd")
const Interface = preload("res://ui/interface.gd")
const BoostFx = preload("res://ui/boost_fx_overlay.gd")
const BoostArt = preload("res://game/scale/boost_art.gd")
const ToolAnimation = preload("res://game/tool_animation.gd")
const SkillRegistry = preload("res://game/campaign/skill_registry.gd")
const SkillCast = preload("res://game/campaign/skills/skill_cast.gd")
const AnnihilatorBehavior = preload("res://game/campaign/skills/annihilator_behavior.gd")
const CampaignBank = preload("res://game/buried/campaign_bank.gd")
const BankView = preload("res://game/buried/bank_view.gd")
const PackedPile = preload("res://game/buried/packed_pile.gd")
const Chokepoint = preload("res://game/buried/packed_chokepoint.gd")
const CHOKEPOINT_NATIVE_HARNESS := "res://verify/focused/packed_chokepoint_native.gd"
const PackedView = preload("res://game/buried/packed_pile_view.gd")
const ROOMS := ["Hotel Lobby", "The After Hours"]
const LookMotion = preload("res://game/look_motion.gd")
const Options = preload("res://game/options.gd")
const MOUSE_SCALE := LookMotion.RADIANS_PER_PIXEL
const SPAWN_Z := [6.7, 7.9]
const FAN_BLAST_DURATION := 2.8
const RoomSurface = preload("res://game/campaign/room_surface.gd")
const PLAYER_RADIUS := RoomSurface.PLAYER_RADIUS
const HAND_REACH := 2.75
## A sale that has begun holds on to a player who shuffles about at the counter.
const SALE_LEASH := 3.5
const VACUUM_REACH := 3.8
const PULL_EPS := 0.000001
const BANK_MARK_SCALE := 0.56
const PACKED_MARK_SCALE := 0.30
const PACKED_CADENCE := 0.12
const STRIP_OFFSETS := [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
	Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]

const Metal = preload("res://ui/ui_theme.gd")
const ShiftCounts = preload("res://ui/shift_counts.gd")
const Journey = preload("res://game/campaign/journey.gd")
const PassUI = preload("res://ui/journey_overlay.gd")
const PassageDoor = preload("res://game/campaign/passage_doors.gd")
const HotelCast = preload("res://game/campaign/hotel_cast.gd")
const PaperScan = preload("res://game/campaign/paper_scan.gd")
const ItemWall = preload("res://game/campaign/item_wall.gd")
var journey: Journey
const GalleryVoice := preload("res://game/campaign/gallery_voice.gd")
const VoiceDirector = preload("res://game/campaign/voice_director.gd")
var _voice_director: VoiceDirector
var gallery_voice: GalleryVoice
var pages: PassUI
var hotel_cast: HotelCast
var scan: PaperScan
const FindOffer = preload("res://game/campaign/find_offer.gd")
var _find_offer := FindOffer.new()
var wall: ItemWall
const DeskSign = preload("res://game/campaign/desk_sign.gd")
const LobbyShow = preload("res://game/campaign/lobby_show.gd")
var lobby: LobbyShow
const ClubShow = preload("res://game/campaign/club_show.gd")
var club: ClubShow
var _tool_lowering := 0.0
# Like the Tour rig, project the complete hand and vacuum closer to the
# eye. Uniform camera-space scaling keeps their size and aim unchanged.
const HOTEL_TOOL_SCALE := 0.14
var tool_mount: Node3D
var door_target := -1
var _returning := false

var ledger := Ledger.new()
var campaign := preload("res://game/campaign.gd").new()
var campaign_error := ""
var switching := false
var new_game_seed := 4819
var _collection_run := false
var stress_count := 0
var trial_count := 0
var venue: Node3D
var paper: Node3D
var bank_view: BankView
var packed_view: PackedView
## Opt-in packed-paper look from --packed-paper=bank|floor. Renderer only: IDs, saves and payout match.
var packed_paper_scale := PackedView.PaperScale.LEGACY
var bank_view_low := false
var bank_occluders: Array[AABB] = []
var camera: Camera3D
var spotlight: SpotLight3D
var _hotel_env := Environment.new()
var rig: Node3D
var hand: Node3D
var vacuum: Node3D
var tool_animation: ToolAnimation
var finds := preload("res://game/discoveries.gd").new()
var ui: CanvasLayer
var boost_fx: BoostFx
var _move_ratio := 0.0
var sound: Sounds
var cleaner_voice: CleanerVoice
var narrator_voice: NarratorVoice
var room_music: RoomMusic
var entered_dance := false
var mode := "title"
var back_mode := "pause"
var notice := ""
var notice_time := 0.0
var collect_wait := 0.0
var collecting_last_tick := false
var _dry_seconds := 0.0
var _pickup_pressed := false
var fan_time := 0.0
## The motor runs up while the player turns round to the runway.
var fan_windup := 0.0
const FAN_WINDUP := 2.4
enum Counter { AWAY, APPROACH, SUPPLIES, SELL, UNLOADING }
var _counter_hint := Counter.AWAY
var _counter_due := 0
var ui_timer := 0.0
var save_timer := 0.0
var dirty := false
var photo_busy := false
var photo_room := 0
var legacy_bank_fixture := false
var elapsed := 0.0
var feet := 0.0
var motion := Vector2.ZERO
var aim_indicator: MeshInstance3D
var _ready_ink: StandardMaterial3D
var _pull_ink: StandardMaterial3D
var _idle_ink: StandardMaterial3D
var started := false
var _greeted := false
var bench := false
var walkthrough := false
## Set only under the opt-in native chokepoint benchmark harness. Keeps the pointer free and skips photos.
var native_proof := false
var closing := false
var first_ready_ms := 0
var portraits := {}

func _ready() -> void:
	if OS.get_cmdline_user_args().has("--factory-playtest") or OS.get_cmdline_user_args().has("--boss-playtest"):
		process_mode = Node.PROCESS_MODE_DISABLED
		var args := OS.get_cmdline_user_args()
		get_tree().set_meta("factory_launch", {
			"mode": "boss" if args.has("--boss-playtest") else "valley",
			"low": args.has("--low"),
			"reduced": args.has("--reduced"),
			"confetti": 1000000000 if args.has("--boss-playtest") else 0,
			"campaign_return": false,
		})
		get_tree().change_scene_to_file.call_deferred("res://game/factory/factory_host.tscn")
		return
	if OS.get_cmdline_user_args().has("--express-playtest"):
		# Enter before opening either campaign or reading any user checkpoint.
		process_mode = Node.PROCESS_MODE_DISABLED
		if OS.get_cmdline_user_args().size() != 1:
			get_tree().quit(2)
			return
		get_tree().set_meta("express_playtest", true)
		get_tree().change_scene_to_file.call_deferred("res://game/scale/grand_tour.tscn")
		return
	if OS.get_cmdline_user_args().has("--drift-pilot"):
		# Open the standalone study before initializing campaign saves or audio.
		process_mode = Node.PROCESS_MODE_DISABLED
		get_tree().change_scene_to_file.call_deferred("res://drift_pilot.tscn")
		return
	camera = Camera3D.new()
	spotlight = SpotLight3D.new()
	rig = Node3D.new()
	sound = Sounds.new()
	add_child(finds)
	finds.closed.connect(_resume_discovery)
	cleaner_voice = CleanerVoice.new()
	narrator_voice = NarratorVoice.new()
	room_music = RoomMusic.new()
	get_tree().auto_accept_quit = false
	var seed_value := 4819
	var player_save := OS.get_user_data_dir().path_join("shift-v2")
	var save_dir := player_save
	var stress := 0
	var walk_path := ""
	var phase := "fresh"
	var perf_path := ""
	var low_run := false
	var packed_count := 0
	var chokepoint := false
	var explicit_save_dir := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			seed_value = int(argument.trim_prefix("--seed="))
		elif argument.begins_with("--save-dir="):
			save_dir = argument.trim_prefix("--save-dir=")
			explicit_save_dir = true
		elif argument.begins_with("--walk="):
			walk_path = argument.trim_prefix("--walk=")
		elif argument.begins_with("--phase="):
			phase = argument.trim_prefix("--phase=")
		elif argument.begins_with("--perf="):
			perf_path = argument.trim_prefix("--perf=")
		elif argument.begins_with("--stress="):
			var requested := int(argument.trim_prefix("--stress="))
			stress = clampi(requested, Field.DANCE, 100000) if requested > 0 else 0
		elif argument == "--low":
			low_run = true
		elif argument == "--packed-trial":
			packed_count = Ledger.PACKED_COUNT
		elif argument == "--packed-trial-stress":
			packed_count = Ledger.PACKED_STRESS_COUNT
		elif argument == "--packed-chokepoint-proof":
			chokepoint = true
		elif argument == "--packed-chokepoint-native":
			native_proof = true
		elif argument == "--packed-paper=bank":
			packed_paper_scale = PackedView.PaperScale.BANK
		elif argument == "--packed-paper=floor":
			packed_paper_scale = PackedView.PaperScale.FLOOR
	# A normal launch owns its own application directory (project.godot).
	# Replays of the old QA fixtures use explicit disposable roots. The
	# isolated Collection launcher and recordings identify their new slots.
	_collection_run = not explicit_save_dir or OS.get_cmdline_user_args().has("--collection-06")
	bench = not perf_path.is_empty()
	walkthrough = not walk_path.is_empty()
	# Recipe 4 draws natively only under its benchmark harness script, never from the game itself.
	var harness: Script = get_tree().get_script()
	var native_harness := native_proof and harness != null and harness.resource_path == CHOKEPOINT_NATIVE_HARNESS
	if native_proof and not (chokepoint and native_harness):
		push_error("--packed-chokepoint-native is reserved for " + CHOKEPOINT_NATIVE_HARNESS)
		get_tree().quit(2)
		return
	if chokepoint:
		if packed_count != 0 or walkthrough or bench or AudioServer.get_driver_name() != "Dummy" \
				or (DisplayServer.get_name() != "headless" and not native_harness):
			push_error("The chokepoint proof needs headless display and Dummy audio in its own trial")
			get_tree().quit(2)
			return
		packed_count = Ledger.PACKED_STRESS_COUNT
	if walkthrough and (save_dir.is_empty() or save_dir.simplify_path() == player_save):
		push_error("The walkthrough needs a separate --save-dir")
		get_tree().quit(2)
		return
	# The verified walkthrough may drive the 50k trial. It already requires its own save directory.
	if packed_count != 0 and (not explicit_save_dir or save_dir.is_empty() or bench \
			or (walkthrough and packed_count != Ledger.PACKED_COUNT) \
			or ProjectSettings.globalize_path(save_dir).simplify_path().trim_suffix("/").nocasecmp_to(player_save) == 0):
		push_error("The packed trial needs a separate --save-dir and campaign mode")
		get_tree().quit(2)
		return
	Card.hold(self)
	await Card.beat("host")
	if not bench and not chokepoint:
		new_game_seed = seed_value
		stress_count = stress
		trial_count = packed_count
		campaign.open(save_dir, explicit_save_dir or _collection_run, packed_count > 0)
		await Card.beat("campaign")
		save_dir = campaign.hotel_path
	# Laying out the paper is pure calculation. It runs beside the moving card.
	var opened := [false]
	await Card.aside(func() -> void: opened[0] = ledger.setup(seed_value, "" if bench else save_dir, stress, packed_count, chokepoint))
	await Card.beat("ledger")
	if not opened[0]:
		push_error("Unable to open shift. The packed trial requires fresh or pre-gate progress and a matching trial recipe.")
		get_tree().quit(2)
		return
	if not bench and not chokepoint:
		campaign.check_hotel(ledger)
		campaign_error = campaign.warning()
		if not packed_count and not stress and not legacy_bank_fixture:
			_attach_journey()
			if journey and journey.collection:
				await Card.casts(get_tree(), journey.kit.belt.equipped_ids())
	Options.hold_display = bench or walkthrough or native_proof
	Controls.install(get_tree())
	Options.apply(get_tree(), ledger.settings)
	await Card.beat("journey")
	entered_dance = ledger.room == 1 or ledger.fields[1].left < ledger.fields[1].points.size()
	# Keep the vertical cut fixture available to benchmark its old save recipe.
	# Play uses the field's one-to-one hills, including for existing masks.
	if not legacy_bank_fixture:
		ledger.bank = null
	if bench:
		ledger.room = 1
		ledger.position = Vector3(0, 0, 5.5)
		ledger.levels = {"vacuum": 1, "width": 2, "capacity": 3}
		ledger.remote = true
		ledger.settings.low_graphics = low_run
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	var world := WorldEnvironment.new()
	var environment := _hotel_env
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#183134")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_plain_light()
	Vfx.configure_venue(environment, ledger.settings.low_graphics)
	world.environment = environment
	add_child(world)
	add_child(rig)
	rig.add_child(camera)
	Options.eye(camera)
	camera.near = 0.011 if journey else 0.05
	camera.current = true
	camera.add_child(spotlight)
	spotlight.light_color = Color("#ffefd2")
	spotlight.light_energy = 0.34
	spotlight.spot_range = 7.0
	spotlight.spot_angle = 54
	ui = Interface.new()
	add_child(ui)
	ui.connect("action", _menu_action)
	await Card.beat("ui")
	if journey:
		scan = PaperScan.new()
		add_child(scan)
		pages = PassUI.new()
		add_child(pages)
	await Card.beat("pages")
	add_child(sound)
	await Card.beat("bank",true)
	if journey:
		gallery_voice = journey.audio.attach(self,ledger.settings,false)
		await Card.beat("cast",true)
		hotel_cast = HotelCast.new()
		add_child(hotel_cast)
		hotel_cast.synth.set_level(ledger.settings.volume)
	sound.set_level(ledger.settings.volume)
	sound.set_room(ledger.room)
	await Card.beat("sound")
	add_child(cleaner_voice)
	cleaner_voice.set_level(ledger.settings.volume * ledger.settings.cleaner_gain)
	add_child(narrator_voice)
	narrator_voice.set_level(ledger.settings.volume * ledger.settings.narrator_gain)
	narrator_voice.load_seen(ledger.narrator_seen)
	narrator_voice.sync_progress(ledger)
	narrator_voice.line_started.connect(_on_narrator_started)
	narrator_voice.line_skipped.connect(_on_narrator_skipped)
	if journey:
		room_music = journey.audio.score(self,room_music)
	else:
		add_child(room_music)
	room_music.set_room(ledger.room)
	room_music.set_level(ledger.settings.volume)
	room_music.set_process(not bench)
	_voice_director = VoiceDirector.new(cleaner_voice, narrator_voice, gallery_voice,
			pages.subtitles if pages else null, room_music, sound)
	await Card.beat("voices",true)
	await make_venue()
	await Card.beat("venue")
	if journey:
		ui.render(view_state())
		ui.hud.bind_boosts(journey.boosts)
		boost_fx = BoostFx.new()
		ui.hud.add_child(boost_fx)
		ui.hud.move_child(boost_fx, 0)
		journey.boosts.boost_started.connect(_on_boost_started)
		pages.setup(journey,ui.hud,_journey_action)
		pages.menu_cue.connect(sound.play_ui)
		pages.first_tool_help = _first_tool_help
	await Card.beat("menus",true)
	build_tools()
	if journey and not ledger.relic:
		finds.warm()
	await Card.beat("tools")
	update_pose()
	if _returning:
		started = true
		set_mode("play")
		journey.audio.arrive(sound)
		if get_tree().has_meta("factory_notice"):
			var fnotice := str(get_tree().get_meta("factory_notice"))
			get_tree().remove_meta("factory_notice")
			if not fnotice.is_empty():
				message(fnotice)
	elif get_tree().has_meta("start_lobby"):
		var expected: String = get_tree().get_meta("start_lobby")
		get_tree().remove_meta("start_lobby")
		if campaign.hotel_path == expected and not campaign.unreadable and ledger.room == 0 and ledger.campaign_started:
			_menu_action("start")
		else:
			campaign_error = "Could not open the new game. Please check your save folder."
			set_mode("title")
	else:
		set_mode("play" if bench else "title")
	Card.loaded(self)
	first_ready_ms = Time.get_ticks_msec()
	if bench or walkthrough:
		var script := load("res://verify/driver.gd") as Script
		if not script or not script.can_instantiate():
			push_error("Could not initialize graphical verifier")
			get_tree().quit(2)
			return
		var tester := script.new() as Node
		add_child(tester)
		tester.call_deferred("run", self, walk_path, phase, perf_path)

## The light of a room that does not change it. The Lobby sets its own.
func _plain_light() -> void:
	_hotel_env.ambient_light_color = Color("#f5e0c9")
	_hotel_env.ambient_light_energy = 0.58

func make_venue() -> void:
	_find_offer = FindOffer.new()
	if tool_animation != null:
		tool_animation.reset(ledger.yaw)
	if is_instance_valid(venue):
		remove_child(venue)
		venue.queue_free()
	venue = Venue.new()
	await Card.beat("old",true)
	await Card.aside(venue.build.bind(ledger.room,journey != null,ledger.settings.low_graphics,ledger.fields[ledger.room].layout))
	add_child(venue)
	await Card.beat("walls",true)
	wall = null
	_tool_lowering = 0.0
	if journey and ledger.room == 0:
		DeskSign.dress(venue.reception_heading)
		await Card.beat("desk",true)
		wall = ItemWall.new()
		venue.add_child(wall)
		wall.setup(ledger.settings.low_graphics)
		wall.refresh(journey.kit.items)
		if journey.proprietor.has("win"):
			wall.crown_words = Journey.Proprietor.words(journey.proprietor.win)
		await Card.beat("wall case",true)
	lobby = null
	club = null
	_plain_light()
	if ledger.room == 0:
		lobby = LobbyShow.new()
		venue.add_child(lobby)
		lobby.setup(venue,ledger.fields[0],_hotel_env,ledger.settings.low_graphics,_calm_effects())
		if ledger.level("vacuum"):
			lobby.lend()
	elif ledger.packed == null and ledger.bank == null:
		club = ClubShow.new()
		venue.add_child(club)
		if journey:
			club.piece_cents = journey.kit.cents_per_piece
		club.setup(venue,ledger,_hotel_env,ledger.settings.low_graphics,_calm_effects())
	await Card.beat("show",true)
	bank_occluders.clear()
	if dance_terrain() != null:
		var station: Vector2 = venue.station()
		var gate: Vector2 = venue.door()
		# These are the solid fixtures within reach of the entry-side bank.
		bank_occluders.append(AABB(Vector3(station.x - 1.15, 0.0, station.y - 0.30), Vector3(2.30, 1.47, 0.98)))
		bank_occluders.append(AABB(Vector3(gate.x - 1.67, 0.0, gate.y + 0.20), Vector3(3.34, 3.02, 0.44)))
	var mark := TorusMesh.new()
	mark.inner_radius = 0.075
	mark.outer_radius = 0.092
	mark.rings = 16
	mark.ring_segments = 8
	aim_indicator = MeshInstance3D.new()
	aim_indicator.mesh = mark
	_ready_ink = venue.material(Venue.CYAN, true)
	_pull_ink = venue.material(Color("ffce54"), true)
	_idle_ink = venue.material(Color("#c3bbae"))
	aim_indicator.material_override = _ready_ink
	aim_indicator.hide()
	venue.add_child(aim_indicator)
	await Card.beat("wall case",true)
	rebuild_paper()
	await Card.beat("paper",true)
	venue.relic_display.visible = ledger.relic
	update_signs()
	apply_graphics()
	var terrain: Variant = dance_terrain()
	if terrain != null and not terrain.can_stand_at(flat(ledger.position), PLAYER_RADIUS):
		var safe: Vector2 = terrain.safe_position(flat(ledger.position), PLAYER_RADIUS)
		if safe.is_finite():
			ledger.position = Vector3(safe.x, 0.0, safe.y)
			dirty = true
	# Earlier saves could leave the camera inside a table or a cabinet. Recover at
	# the guaranteed clear entrance, retaining the shift, pickups and bag.
	if venue.furniture_at(flat(ledger.position), PLAYER_RADIUS):
		ledger.position = Vector3(0.0, 0.0, SPAWN_Z[ledger.room])
		dirty = true

func rebuild_paper() -> void:
	if is_instance_valid(packed_view):
		packed_view.free()
		packed_view = null
	if is_instance_valid(paper):
		remove_child(paper)
		paper.queue_free()
	bank_view = null
	paper = PaperView.new()
	add_child(paper)
	var static_exclusion := ledger.loose_exclusion() if ledger.bank != null else Callable()
	paper.setup(ledger.fields[ledger.room], ledger.settings.low_graphics, static_exclusion)
	rebuild_bank(bool(ledger.settings.low_graphics))
	rebuild_packed_view(bool(ledger.settings.low_graphics))

func dance_terrain() -> Variant:
	return (ledger.packed if ledger.packed != null else ledger.bank) if ledger.room == 1 else null

func rebuild_packed_view(low_graphics: bool) -> void:
	if ledger.room != 1 or ledger.packed == null:
		return
	if is_instance_valid(packed_view):
		packed_view.free()
	packed_view = PackedView.new()
	packed_view.paper_scale = packed_paper_scale
	paper.add_child(packed_view)
	packed_view.setup(ledger.packed, get_world_3d().scenario, PackedView.Layout.ALL_LIVE, low_graphics)
	paper.set_packed_flight_mesh(packed_view.flight_mesh())

func rebuild_bank(low_graphics: bool) -> void:
	if ledger.room != 1 or ledger.bank == null:
		return
	if bank_view != null:
		paper.remove_child(bank_view)
		bank_view.queue_free()
	bank_view = BankView.new()
	bank_view_low = low_graphics
	paper.add_child(bank_view)
	bank_view.setup(ledger.bank, low_graphics)

func build_tools() -> void:
	tool_mount = Node3D.new()
	camera.add_child(tool_mount)
	if journey:
		tool_mount.scale = Vector3.ONE*HOTEL_TOOL_SCALE
	hand = preload("res://assets/props/crew-pickup.glb").instantiate() as Node3D
	tool_mount.add_child(hand)
	vacuum = Node3D.new()
	tool_mount.add_child(vacuum)
	var tool_model := preload("res://assets/props/lobby-vac-equipped.glb").instantiate() as Node3D
	vacuum.add_child(tool_model)
	tool_model.position = Vector3(0.45, -0.64, -1.04)
	tool_model.rotation = Vector3(-0.13, 0.35, -0.10)
	tool_model.scale = Vector3.ONE * 0.74
	tool_model.add_child(preload("res://assets/props/vacuum-grip.glb").instantiate())
	var nozzle_head := tool_model.get_node("Nozzle") as Node3D
	var nozzle := vacuum.transform * (tool_model.transform * nozzle_head.position)
	tool_animation = ToolAnimation.new(hand, vacuum, nozzle, tool_model)
	if hotel_cast:
		hotel_cast.attach(camera,tool_model)
		hotel_cast.fit(journey,sound)

func apply_graphics() -> void:
	var low_graphics := bool(ledger.settings.low_graphics)
	Vfx.set_venue_quality(_hotel_env, low_graphics)
	get_viewport().msaa_3d = Viewport.MSAA_2X if low_graphics else Viewport.MSAA_4X
	if is_instance_valid(paper):
		paper.low = low_graphics
	if bank_view != null and bank_view_low != low_graphics:
		rebuild_bank(low_graphics)
	if packed_view != null and packed_view.low != low_graphics:
		rebuild_packed_view(low_graphics)
	if is_instance_valid(venue.accent_lights):
		venue.accent_lights.visible = not low_graphics
	spotlight.visible = not low_graphics
	if is_instance_valid(lobby):
		lobby.set_quality(low_graphics,_calm_effects())
	if is_instance_valid(club):
		club.set_quality(low_graphics,_calm_effects())
	if journey and venue.doors:
		venue.doors.set_low(low_graphics)
	if is_instance_valid(wall):
		wall.set_low(low_graphics)

func set_mode(next: String) -> void:
	mode = next
	if journey:
		# Supplies and the menus show what the player owns, not what is lent.
		journey.kit.demo_held = mode=="play"
		if mode!="play":
			if is_instance_valid(aim_indicator):
				aim_indicator.hide()
			collecting_last_tick = false
			_dry_seconds = 0.0
			_pickup_pressed = false
			scan.clear()
			hotel_cast.clear()
		if mode in PassUI.SCREENS and started:
			var suggest := mode=="shop" and _find_offer.buying(journey.kit,ledger.fields[ledger.room].left)
			pages.show_page(mode,door_target,{},suggest)
			if mode=="shop":
				_find_offer.dismiss()
		else:
			pages.close()
	# A door report pauses controls while the old room tone continues into travel.
	if journey and mode == "door":
		sound.set_vacuum_intent(false)
	var keep_room := not bench and (mode == "play" or (journey != null and mode in ["door", "places"]))
	sound.set_active(keep_room)
	if gallery_voice:
		gallery_voice.set_active(mode=="play")
	cleaner_voice.set_active(not bench and mode in ["play", "ending", "door"])
	narrator_voice.set_active(not bench and mode in ["play", "ending", "door"])
	# The title has the room's music as well, so the first menu is not silent.
	room_music.set_active(keep_room or (not bench and (mode in ["title","confirm_new"] or mode == "settings" and back_mode == "title")))
	if not walkthrough and not bench and not native_proof and LookMotion.can_capture():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mode == "play" else Input.MOUSE_MODE_VISIBLE
	draw_ui()

func _open_tour() -> void:
	if journey:
		if journey.current < 2 or journey.blocked:
			return
		switching = true
		get_tree().set_meta("journey_session",journey)
		sound.stop_all()
		Card.go(get_tree(),Card.HALL,journey.current,journey.travel_saved,_stay_here)
		return
	if campaign.recovery_blocked:
		message("Tour saves unreadable. Your hotel is safe.")
		return
	if dirty or started:
		checkpoint(true)
		if dirty:
			return
	switching = true
	get_tree().set_meta("tour_settings", ledger.settings.duplicate())
	get_tree().set_meta("hotel_fittings", ledger.levels.duplicate())
	get_tree().set_meta("campaign_tour_path", campaign.tour_path)
	sound.stop_all()
	get_tree().change_scene_to_file.call_deferred("res://game/scale/grand_tour.tscn")

func _reload_title() -> void:
	switching = true
	sound.stop_all()
	Card.go(get_tree(), Card.HOTEL, 0)

func _start_new_game(clean_slate := false) -> void:
	if journey:
		if not clean_slate and not journey.started and not journey.blocked:
			if journey.begin():
				# The title preview preceded the fresh campaign's paper recipe.
				rebuild_paper()
				if lobby:
					lobby.bind(ledger.fields[0])
				dirty = false
				_menu_action("start")
				return
		else:
			var path := journey.clean_slate(new_game_seed) if clean_slate else journey.restart(new_game_seed)
			if path:
				switching = true
				get_tree().set_meta("start_lobby",path)
				sound.stop_all()
				get_tree().change_scene_to_file.call_deferred("res://main.tscn")
				return
		campaign_error = "Could not save a new game. Your earlier game is safe."
		set_mode("title")
		return
	if not campaign.has_progress(ledger) and not campaign.unreadable:
		ledger.campaign_started = true
		if ledger.save_game():
			dirty = false
			_menu_action("start")
			return
		ledger.campaign_started = false
	elif campaign.restart(ledger, new_game_seed, stress_count, trial_count):
		# Rebuild all scene-owned state, including pickups, narration and photos.
		switching = true
		get_tree().set_meta("start_lobby", campaign.base.path_join("%08d" % (campaign.number + 1)))
		sound.stop_all()
		get_tree().change_scene_to_file.call_deferred("res://main.tscn")
		return
	campaign_error = "Could not save a new game. Check your disk space and try again."
	set_mode("title")

func _menu_action(name: String, value: Variant = null) -> void:
	if switching:
		return
	# A second copy may advance the same slot while this title or its
	# confirmation is open. Refresh before accepting either decision.
	var opening := mode == "title" and name in ["new_game", "resume_game"]
	var confirming := mode == "confirm_new" and name in ["confirm_new", "confirm_clean_slate"]
	if journey and (opening or confirming):
		if journey.records.publishing():
			campaign_error = Journey.PUBLISHING
			set_mode("title")
			return
		if not journey.records.current():
			_reload_title()
			return
		if campaign_error == Journey.PUBLISHING:
			campaign_error = journey.warning
	match name:
		"new_game":
			if mode == "title":
				if campaign.has_progress(ledger) or campaign.unreadable:
					sound.play_ui(&"ui_click")
					set_mode("confirm_new")
				else:
					_start_new_game()
		"cancel_new":
			if mode == "confirm_new":
				back()
		"confirm_new", "confirm_clean_slate":
			if confirming:
				_start_new_game(name == "confirm_clean_slate")
		"resume_game":
			if mode == "title" and campaign.has_progress(ledger):
				if campaign.tour_ready:
					_open_tour()
				else:
					_menu_action("start")
		"tour":
			if not journey and mode == "play" and ledger.room == 1 and ledger.ending and near_door():
				_open_tour()
		"focus":
			sound.play_ui(&"ui_focus")
		"start":
			sound.play_ui(&"ui_click")
			started = true
			set_mode("play")
			if not _greeted:
				_greeted = _voice_director.greet(ledger)
			ensure_room_photos()
		"resume":
			sound.play_ui(&"ui_click")
			set_mode("play")
		"settings":
			sound.play_ui(&"ui_click")
			back_mode = mode
			set_mode("settings")
		"back":
			back()
		"album":
			if mode == "photos":
				photo_room = int(value)
				sound.play_ui(&"ui_click")
				draw_ui()
		"photos":
			sound.play_ui(&"ui_click")
			back_mode = mode
			photo_room = ledger.room
			set_mode("photos")
		"shop":
			if journey or near_station():
				sound.play_ui(&"ui_click")
				if ledger.level("vacuum") == 0 and ledger.cash >= Ledger.FIRST_TOOL_COST:
					if narrator_voice.cancel_cue(&"buy_vacuum"):
						ledger.mark_narrator_seen(&"buy_vacuum")
						dirty = true
				set_mode("shop")
			else:
				sound.play_ui(&"ui_denied")
		"shop_denied":
			if mode == "shop":
				sound.play_ui(&"shop_denied")
		"equip_skill":
			if journey:
				sound.play_ui(&"ui_focus")
				checkpoint()
				draw_ui()
		"buy":
			if mode != "shop":
				return
			var id := str(value)
			if journey:
				var equipped := bool(ledger.level("vacuum"))
				var bought := false
				match id:
					"service": bought = journey.kit.claim_service(journey.hotel_clean())
					"temper": bought = journey.tour.fit_temper()
					_: bought = journey.buy(id)
				if not bought:
					sound.play_ui(&"shop_denied")
					pages.shop.refresh()
					return
				if id in ["vacuum", "motor", "service"]:
					hotel_cast.fit(journey,sound)
				if not equipped and ledger.level("vacuum"):
					journey.kit.demo = 0
					if lobby:
						lobby.lend()
					if _voice_director.has_method("on_upgrade_bought"):
						_voice_director.call("on_upgrade_bought")
					# Supplies already paused the sentence. Retire obsolete starter
					# instructions only after a successful first fitting.
					if narrator_voice.current_id in [&"hand_pickup", &"station_unload", &"buy_vacuum"]:
						narrator_voice.skip()
					sound.play_ui(&"shop_vac_buy")
					tool_animation.equip_vacuum()
					cleaner_voice.queue_line(&"vacuum",0.4)
					for cue in narrator_voice.mark_through(&"buy_vacuum"):
						ledger.mark_narrator_seen(cue)
					narrator_voice.queue_cue(&"vacuum_sweep",0.25,false,true)
				elif id=="motor":
					sound.machine_cue(&"motor",journey.kit.level(id))
				else:
					sound.play_upgrade(4 if id=="temper" else clampi(journey.kit.level(id),1,4))
				var save_started := Time.get_ticks_usec()
				checkpoint()
				pages.shop.last_purchase_save_usec = Time.get_ticks_usec() - save_started
				pages.shop.refresh()
				return
			if not near_station() or not ledger.buy(id):
				sound.play_ui(&"shop_denied")
				return
			if id == "vacuum":
				if _voice_director.has_method("on_upgrade_bought"):
					_voice_director.call("on_upgrade_bought")
				sound.play_ui(&"shop_vac_buy")
				tool_animation.equip_vacuum()
				cleaner_voice.queue_line(&"vacuum", 0.4)
				for seen_id in narrator_voice.mark_through(&"buy_vacuum"):
					ledger.mark_narrator_seen(seen_id)
				narrator_voice.queue_cue(&"vacuum_sweep", 0.25, false, true)
			else:
				sound.play_upgrade(ledger.level(id))
			message("%s upgraded" % Ledger.UPGRADES[id][0])
			checkpoint()
		"volume", "narrator_gain", "cleaner_gain":
			ledger.settings[name] = clampf(float(value), 0.0, 1.0 if name == "volume" else 2.0)
			sound.set_level(ledger.settings.volume)
			if hotel_cast:
				hotel_cast.synth.set_level(ledger.settings.volume)
			cleaner_voice.set_level(ledger.settings.volume * ledger.settings.cleaner_gain)
			narrator_voice.set_level(ledger.settings.volume * ledger.settings.narrator_gain)
			if gallery_voice:
				gallery_voice.set_level(ledger.settings.volume,ledger.settings.cleaner_gain,ledger.settings.narrator_gain)
			room_music.set_level(ledger.settings.volume)
			dirty = true
		"sensitivity", "reduce_motion":
			# The same way as in the halls: at once, also for the open room.
			Options.change(get_tree(), ledger.settings, name, value)
			if name == "reduce_motion":
				apply_graphics()
			dirty = true
		"subtitles":
			ledger.settings[name] = bool(value)
			dirty = true
		"low_graphics":
			sound.play_ui(&"ui_click")
			ledger.settings.low_graphics = bool(value)
			apply_graphics()
			dirty = true
		"quit":
			sound.play_ui(&"ui_click")
			close_game()
		_:
			if Options.handles(name):
				Options.change(get_tree(), ledger.settings, name, value)
				if ledger.settings[name] is bool or ledger.settings[name] is String:
					sound.play_ui(&"ui_click")
				dirty = true

func back() -> void:
	if journey and started and mode in PassUI.SCREENS:
		pages.back()
		return
	match mode:
		"confirm_new":
			sound.play_ui(&"ui_back")
			set_mode("title")
		"play":
			sound.play_ui(&"ui_click")
			set_mode("pause")
			checkpoint()
		"settings", "photos":
			sound.play_ui(&"ui_back")
			if dirty:
				checkpoint()
			set_mode(back_mode)
		"shop", "pause", "ending":
			sound.play_ui(&"ui_back")
			set_mode("play")

func _award_discovery(item: StringName) -> void:
	if walkthrough or bench or native_proof:
		sound.play_effect("relic_found")
	else:
		finds.pending.append(item)

func _inspect(item: StringName, replay := false) -> void:
	sound.set_vacuum_intent(false)
	ui.hide()
	if not walkthrough and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	finds.reduced_motion = ledger.settings.get("reduce_motion", false)
	finds.hotel(item, ledger.settings.volume, ledger.fan, replay)

func _resume_discovery() -> void:
	ui.show()
	if mode == "play" and not walkthrough and LookMotion.can_capture():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	draw_ui()

func _input(event: InputEvent) -> void:
	if journey and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		collecting_last_tick = false
		_dry_seconds = 0.0
	if finds.current or (mode == "play" and not finds.pending.is_empty()):
		_pickup_pressed = false
		return
	# A short click can begin and end before the next physics tick. Keep one
	# edge for that tick only. The usual aim and cooldown checks still apply.
	if journey and mode=="play" and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT \
			and event.pressed and fan_time<=0.0 and ledger.unload_elapsed<0.0 and not ledger.bag_full():
		_pickup_pressed = true
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I and mode == "play" and fan_time <= 0.0 and ledger.unload_elapsed < 0.0:
		if ledger.relic:
			_inspect(&"skate", true)
			if ledger.remote:
				finds.pending.append(&"replay_remote")
		elif ledger.remote:
			_inspect(&"remote", true)
		else:
			message("No finds yet" + (" · Look under the dance floor piles" if ledger.room else ""))
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if journey and mode == "play" and event.keycode in [KEY_Q,KEY_C,KEY_X,KEY_F]:
			_use_ability(event.keycode)
			get_viewport().set_input_as_handled()
			return
		match event.keycode:
			KEY_ESCAPE:
				back()
				get_viewport().set_input_as_handled()
			KEY_E:
				if mode == "play":
					interact()
					get_viewport().set_input_as_handled()
			KEY_B:
				if mode == "play":
					_menu_action("shop")
					if mode == "shop":
						get_viewport().set_input_as_handled()
				elif mode == "shop":
					back()
					get_viewport().set_input_as_handled()
			KEY_P:
				if mode == "play":
					_menu_action("photos")
			KEY_F:
				if not journey and mode == "play" and ledger.room == 1 and ledger.ending and near_door():
					change_room(0)
			KEY_TAB:
				if mode == "play" and (narrator_voice.is_speaking() or narrator_voice.story_busy()):
					narrator_voice.skip()
					get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion and mode == "play":
		var turn := LookMotion.angles(event, ledger.settings.sensitivity)
		ledger.yaw = wrapf(ledger.yaw - turn.x, -PI, PI)
		ledger.pitch = clampf(ledger.pitch - turn.y, -1.51, 0.84)
		update_pose()

func _physics_process(delta: float) -> void:
	var clicked := _pickup_pressed
	_pickup_pressed = false
	if mode != "play" or finds.current or not finds.pending.is_empty():
		collecting_last_tick = false
		_dry_seconds = 0.0
		return
	var axis := Controls.wish()
	var speed := 4.8 if Controls.down(KEY_SHIFT) else 3.15
	if journey:
		speed = journey.kit.step(delta,not axis.is_zero_approx(),Controls.down(KEY_SHIFT))
		journey.tick(delta,true,fan_time>0.0)
		scan.advance(delta)
		if wall:
			wall.tick(delta,wall.inspect_target(camera))
	motion = axis*speed
	var step := Vector3(motion.x, 0.0, motion.y).rotated(Vector3.UP, ledger.yaw) * delta
	_move_ratio = 0.0
	if step.length_squared() > 0.000001:
		var before := ledger.position
		move_player(flat(step))
		if journey:
			_move_ratio = before.distance_to(ledger.position) / maxf(delta * journey.kit.sprint_mps(), 0.001)
		feet += delta * 9.1
		dirty = true
	update_pose()
	# At Easy Empty VI the toss can outlast the payment.
	if venue.sack.elapsed >= 0.0:
		venue.sack.tick(delta)
	if ledger.unload_elapsed >= 0.0:
		_advance_unload(delta)
	if ledger.room == 0 and ledger.level("vacuum") == 0 and _unsold() and ledger.bag_units() > 0 \
			and ledger.unload_elapsed < 0.0 and near_station():
		if narrator_voice.cancel_cue(&"hand_pickup"):
			ledger.mark_narrator_seen(&"hand_pickup")
		narrator_voice.queue_cue(&"station_unload", 0.25, true, false)
	if fan_windup > 0.0:
		fan_windup -= delta
		if fan_windup <= 0.0 or _faces_runway():
			start_fan()
	elif fan_time > 0.0:
		fan_time -= delta
		if fan_time <= 0.0:
			finish_fan()
	var aimed := floor_aim()
	var eye := camera.global_position
	var bank_face := bank_aim(eye, -camera.global_basis.z)
	var packed_face := packed_focus(aimed)
	if bank_face != null and flat(eye).distance_squared_to(aimed) < flat(eye).distance_squared_to(flat(bank_face.position)):
		bank_face = null
	var has_aim := packed_face != null or bank_face != null or aimed != Vector2.INF
	aim_indicator.visible = has_aim and not ledger.bag_full() and fan_time <= 0.0
	if aim_indicator.visible:
		if packed_face != null:
			mark_packed_face(packed_face)
		elif bank_face != null:
			mark_bank_face(bank_face)
		else:
			var surface: float = ledger.fields[ledger.room].surface_height(aimed, ledger.loose_exclusion())
			aim_indicator.position = Vector3(aimed.x, 0.036 + surface, aimed.y)
			aim_indicator.rotation = Vector3.ZERO
			if not journey:
				_mark_loose(true)
	# Use the same partial-tick accounting as the connected large rooms.
	# Fresh presses do not inherit debt from idle time or an empty target.
	var remainder := collect_wait - delta
	collect_wait = maxf(0.0, remainder)
	var held := clicked or Controls.mouse(MOUSE_BUTTON_LEFT)
	var suction_active := held and ledger.level("vacuum") > 0 and fan_time <= 0.0 and ledger.unload_elapsed < 0.0 \
			and not (journey and ledger.bag_full())
	if hotel_cast:
		hotel_cast.held = suction_active
	sound.set_vacuum_intent(suction_active)
	tool_animation.set_suction_active(suction_active or (hotel_cast != null and hotel_cast.drawing()))
	var trying := held and fan_time <= 0.0 and ledger.unload_elapsed < 0.0 and not ledger.bag_full()
	var drawing := trying and has_aim
	# A thinning pile can drop below the ray's reach. Keep counting as long
	# as the player holds the button and is still looking down at the floor.
	_dry_seconds = _dry_seconds + delta if journey and trying and (has_aim or camera.global_basis.z.y >= 0.08) else 0.0
	var continuous := journey != null and drawing and suction_active and Controls.mouse(MOUSE_BUTTON_LEFT)
	if not continuous:
		collecting_last_tick = false
	# The last scraps come to a held vacuum, also when it points past the reach.
	var calling := trying and not has_aim and _dry_seconds >= SCRAPS_AFTER and _scraps_come()
	_aim_missed = not has_aim
	if (drawing or calling) and collect_wait <= (PULL_EPS if journey else 0.0):
		collect(flat(ledger.position) if calling else aimed, bank_face, packed_face)
		# Only productive held vacuum pulses start or extend the chain.
		# A miss leaves the timer at zero. Waiting alone never earns credit.
		if collecting_last_tick and collect_wait > PULL_EPS:
			collect_wait = maxf(0.0,collect_wait + clampf(remainder,-delta,0.0))
		collecting_last_tick = continuous and collect_wait > PULL_EPS and mode == "play"
	if journey and ledger.unload_elapsed < 0.0:
		var lane_only := _lane_search()
		_find_offer.advance(delta,journey.kit,ledger.fields[ledger.room].left,
				not (_scraps_come() and not journey.kit.level("find"))
				and (ledger.room==0 or ledger.ending or lane_only) and fan_time<=0.0 and not ledger.bag_full()
				and ledger.packed==null and not scan.visible,near_station(),lane_only)
	# Read after intake so the pulse that removes the last piece, fills
	# the bag or starts recovery cannot leave a ready ring on bare tile.
	if journey and aim_indicator.visible:
		if ledger.bag_full() or ledger.unload_elapsed >= 0.0:
			aim_indicator.hide()
		elif bank_face == null and packed_face == null:
			# A held stroke already ran the query or is recharging.
			_mark_loose(not drawing and collect_wait <= PULL_EPS and _can_lift(aimed, eye), drawing and collect_wait > PULL_EPS)
		else:
			aim_indicator.material_override = _pull_ink if drawing and collect_wait > PULL_EPS else _idle_ink

# The ledger's ordinary brush includes permanent width and the ability belt.
# Only widen loose vacuum queries. Keep hand, shock and packed rules intact.
func _sweep_bonus() -> float:
	if not journey or ledger.shock_active or not ledger.level("vacuum"):
		return 0.0
	return journey.boosts.reach_bonus()

func _can_lift(point: Vector2, eye: Vector3) -> bool:
	var extra := _sweep_bonus()
	if extra <= 0.0:
		return ledger.can_lift(point, eye)
	return ledger._pickup_limit() > 0 and ledger.fields[ledger.room].has_exposed(
			point, ledger.radius() + extra, ledger.room == 1 and not ledger.fan, ledger.loose_exclusion(), eye)

## Pieces left in a hotel room that no longer need an aim, as in the halls.
const LAST_SCRAPS := [6, 14]
## Held this long over bare floor before they come.
const SCRAPS_AFTER := 0.35
var _scraps_called := -1

var _aim_missed := false

## The scrap that comes next to a held vacuum, or -1 while there is still too much
## paper, no room in the bag or no vacuum.
func _next_scrap() -> int:
	if not journey or not journey.kit.level("vacuum") or fan_time > 0.0:
		return -1
	var field = ledger.fields[ledger.room]
	if field.left < 1 or field.left > LAST_SCRAPS[ledger.room] or ledger._pickup_limit() <= 0:
		return -1
	return field.nearest(flat(ledger.position), ledger.room == 1 and not ledger.fan, ledger.loose_exclusion())

## Since the first hint: whoever has walked needs the other half of it.
var _hint_from := Vector2.INF

func _has_walked() -> bool:
	if not _hint_from.is_finite():
		_hint_from = flat(ledger.position)
	return _hint_from.distance_to(flat(ledger.position)) > 1.2

func _paper_near() -> bool:
	var field = ledger.fields[ledger.room]
	var id: int = field.nearest(flat(ledger.position),false)
	return id >= 0 and flat(ledger.position).distance_to(field.points[id]) < 1.4

func _scraps_come() -> bool:
	return _next_scrap() >= 0

func _take_loose(point: Vector2, eye: Vector3) -> PackedInt32Array:
	var aimed := _take_aimed(point, eye)
	if not aimed.is_empty() or _dry_seconds < SCRAPS_AFTER:
		return aimed
	var id := _next_scrap()
	if id < 0:
		return aimed
	if _scraps_called != ledger.room:
		_scraps_called = ledger.room
		message("Last scraps   ·   They come to you")
	var ids := ledger._commit_pickup(PackedInt32Array([id]))
	# The next one follows at the pace of the tool, not after another wait.
	_scrap_run = true
	return ids

var _scrap_run := false

func _take_aimed(point: Vector2, eye: Vector3) -> PackedInt32Array:
	var extra := _sweep_bonus()
	if extra <= 0.0:
		return ledger.take(point, eye)
	var limit := ledger._pickup_limit()
	if limit <= 0:
		return PackedInt32Array()
	var ids: PackedInt32Array = ledger.fields[ledger.room].exposed(point, ledger.radius() + extra,
			limit, ledger.room == 1 and not ledger.fan, false, ledger.loose_exclusion(), eye)
	return ledger._commit_pickup(ids)

func _mark_loose(ready_now: bool, pulling := false) -> void:
	var ink := _pull_ink if pulling else (_ready_ink if ready_now else _idle_ink)
	if aim_indicator.material_override != ink:
		aim_indicator.material_override = ink
	var size := 0.60
	if ready_now or pulling:
		size = (2.7 if ledger.level("vacuum") else 0.89) + ledger.level("width") * 0.66
		size *= 1.0 + _sweep_bonus() / ledger.radius()
	aim_indicator.scale = Vector3(size, 0.30, size)

func move_player(step: Vector2) -> void:
	var from := flat(ledger.position)
	var bounds := Vector2(11.82, 10.18) if ledger.room == 1 else Vector2(8.5, 9.40)
	var dest := (from + step).clamp(-bounds, bounds)
	var terrain: Variant = dance_terrain()
	for axis in 2:
		var target := from
		target[axis] = dest[axis]
		target = venue.slide_axis(from, target, axis, PLAYER_RADIUS)
		if terrain == null or terrain.can_walk_axis(from, target, PLAYER_RADIUS):
			from = target
	ledger.position = Vector3(from.x, 0.0, from.y)

func _on_boost_started(id: StringName) -> void:
	boost_fx.burst_for(journey.boosts, id)
	if _voice_director.has_method("on_boost_picked"):
		_voice_director.call("on_boost_picked")

func _process(delta: float) -> void:
	if not finds.current and not finds.pending.is_empty() and mode == "play":
		var item: StringName = finds.pending.pop_front()
		var replay := item == &"replay_remote"
		if near_door() and not replay:
			# The next E belongs to the door. The card stays under I.
			message("Disco Skate   ·   +10% speed, +15 bag" if item == &"skate" else "Stage Remote   ·   Stage fan unlocked")
		else:
			_inspect(&"remote" if replay else item, replay)
	var active_play := mode == "play" and not finds.current
	if journey:
		var reduced := bool(ledger.settings.get("reduce_motion", false))
		ui.hud.boost_hud.reduced_motion = reduced
		boost_fx.update_room(delta, journey.boosts, camera, active_play, _move_ratio, reduced)
		if active_play:
			pages.bar.set_stowed(journey.intake_blocked() or fan_time>0.0,false)
		if not active_play or not finds.pending.is_empty() or ledger.unload_elapsed >= 0.0:
			aim_indicator.hide()
		pages.update_strip(active_play,scan.visible)
		if active_play:
			pages.arrow.indicate(_hotel_bearing(), true)
			var by_hand := not ledger.level("vacuum")
			var progress := 1.0 - collect_wait / ledger.cadence() if by_hand and collect_wait > 0.0 else 1.0
			pages.hand_aim.update_aim(by_hand and aim_indicator.visible, progress, reduced)
	var report := mode == "door"
	var voice_talking := _voice_director.update(delta, (active_play or report) and ledger.settings.get("subtitles", true),
		false, fan_time > 0.0, report)
	var low_graphics := bool(ledger.settings.low_graphics)
	if active_play:
		elapsed += delta
		if is_instance_valid(lobby):
			lobby.tick(delta,sound)
		if is_instance_valid(club):
			club.point_at(camera.global_position,-camera.global_basis.z,delta)
			club.tick(delta,room_music,sound,fan_time)
			# The Ballroom brings the whole tour along. Read it well before the door.
			if journey and ledger.fields[1].left * 4 <= ledger.fields[1].points.size():
				Card.prepare(get_tree(), 2)
			if club.sign_changed():
				update_signs()
		# The ledger records a completed blast, never a continuously powered fan.
		if fan_windup > 0.0 and is_instance_valid(venue.fan_rotor):
			venue.fan_rotor.rotate_object_local(Vector3.BACK,delta*15.0*smoothstep(0.0,0.6,FAN_WINDUP-fan_windup))
		elif fan_time > 0.0 and is_instance_valid(venue.fan_rotor):
			ToolAnimation.spin_fan(venue.fan_rotor, delta, FAN_BLAST_DURATION - fan_time)
		if is_instance_valid(venue.disco) and not low_graphics:
			venue.disco.rotate_y(delta * 0.35)
	var unload_fraction := 1.0
	if ledger.unload_elapsed >= 0.0:
		unload_fraction = maxf(0.04, ledger.unload_progress())
	venue.station_light.scale.x = unload_fraction
	if not is_instance_valid(hand):
		return
	if journey:
		paper.finish_light(delta,active_play and not scan.visible and fan_time <= 0.0
				and ledger.unload_elapsed < 0.0 and not ledger.bag_full() and ledger.packed == null)
	var equipped := ledger.level("vacuum") > 0
	hand.visible = active_play and not equipped
	vacuum.visible = active_play and equipped
	var cast_weight := 0.0
	if hotel_cast:
		if equipped and boost_fx.strength > 0.01 and not hotel_cast.upgrades:
			hotel_cast.upgrades = BoostArt.new()
			hotel_cast.add_child(hotel_cast.upgrades)
			hotel_cast.upgrades.setup_stock(vacuum.get_child(0) as Node3D)
		if hotel_cast.upgrades:
			hotel_cast.upgrades.set_boost_visual(boost_fx.strength, boost_fx.active_tag,
					low_graphics or ui.hud.boost_hud.reduced_motion)
		if active_play:
			cast_weight = hotel_cast.advance(delta, voice_talking)
		elif hotel_cast.running or hotel_cast.iris.visible or hotel_cast.held:
			hotel_cast.clear()
	if not active_play:
		tool_animation.reset(ledger.yaw)
		paper.cancel_intake()
	elif low_graphics:
		var use_motion := 0.036 * sin(elapsed * 31.0) if Controls.mouse(MOUSE_BUTTON_LEFT) else 0.0
		tool_animation.show_low_graphics(ledger.yaw, use_motion, collect_wait, delta)
	elif equipped:
		tool_animation.animate_sweep(delta, ledger.yaw, motion.x, false, cast_weight)
	else:
		tool_animation.animate_pickup(delta, ledger.yaw)
	if journey and active_play:
		var depth := _hotel_depth(camera.global_position,ledger.room==1) if equipped else HOTEL_TOOL_SCALE
		if not is_equal_approx(tool_mount.scale.x,depth):
			tool_mount.scale = Vector3.ONE*depth
		var inspecting := not Controls.mouse(MOUSE_BUTTON_LEFT) and _inspecting_fixture()
		_tool_lowering = move_toward(_tool_lowering,1.0 if inspecting else 0.0,delta * 4.8)
		if _tool_lowering > 0.0:
			var weight := smoothstep(0.0,1.0,_tool_lowering)
			var held_model := vacuum if equipped else hand
			held_model.position.y -= 0.92*weight
			held_model.visible = _tool_lowering < 1.0
	if active_play:
		if equipped:
			tool_animation.animate_airflow(delta, camera.global_position, low_graphics)
			if hotel_cast and hotel_cast.ring.active:
				hotel_cast.ring.advance(delta,tool_animation.intake.global_position,
						hotel_cast.held or hotel_cast.drawing(),low_graphics)
		paper.animate(delta, tool_animation.intake if equipped else null, tool_mount.scale.x)
	notice_time = maxf(0.0, notice_time - delta)
	ui_timer -= delta
	if journey and active_play:
		# The action changes on a physics tick. Don't show the previous
		# key or a finished transfer until the next periodic HUD refresh.
		var counter := _counter_action()
		# Another pickup can change the sale price without changing the action.
		var due: int = ledger.pending if counter == Counter.SELL or counter == Counter.APPROACH else 0
		if counter != _counter_hint or due != _counter_due:
			_counter_hint = counter
			_counter_due = due
			ui_timer = 0.0
	save_timer += delta
	if journey and journey.autosave_ready() and not journey.finish_autosave():
		# Say so and try again the ordinary way.
		checkpoint()
	if ui_timer <= 0.0:
		ui_timer = 0.085
		draw_ui()
	if dirty and save_timer >= 1.25 and started and not bench:
		# Let the player read the choice for as long as they want. An
		# automatic retry here would overwrite the explicit exit warning.
		if journey and (pages.warned_exit("title") or pages.warned_exit("quit") or pages.warned_retired()):
			return
		_autosave()

func update_pose() -> void:
	rig.position = ledger.position
	rig.rotation.y = ledger.yaw
	camera.position.y = 1.64 + sin(feet) * (0.024 if motion.length_squared() > 0.01 else 0.0)
	camera.rotation.x = ledger.pitch
	sound.set_room_tone_distance(flat(ledger.position).length())

func _reach() -> float:
	if not ledger.level("vacuum"):
		return HAND_REACH
	return VACUUM_REACH + (journey.kit.direct_bonus() if journey else 0.0)

func floor_aim() -> Vector2:
	var direction: Vector3 = -camera.global_basis.z
	if direction.y > -0.08:
		return Vector2.INF
	var origin := camera.global_position
	var horizontal := flat(direction)
	var aim_range := _reach()
	var floor_distance := origin.y / -direction.y
	var field = ledger.fields[ledger.room]
	var excluded := ledger.loose_exclusion()
	var start := maxf(0.0, (origin.y - Field.MAX_STACK_HEIGHT - 0.025) / -direction.y)
	var limit := minf(floor_distance, aim_range / maxf(horizontal.length(), 0.001))
	var step := 0.09 / maxf(horizontal.length(), 0.001)
	var distance := start
	while distance <= limit:
		var point := origin + direction * distance
		var surface: float = field.surface_height(flat(point), excluded)
		if surface > 0.0 and point.y <= surface + 0.024:
			return flat(point) if field.clear_sight(origin, point) else Vector2.INF
		distance += step
	var floor_point := origin + direction * floor_distance
	return flat(floor_point) if floor_distance <= limit and field.clear_sight(origin, floor_point) else Vector2.INF

func bank_aim(origin: Vector3, direction: Vector3) -> CampaignBank.Hit:
	if ledger.room != 1 or ledger.bank == null or ledger.bank.live_count == 0:
		return null
	var reach := _reach()
	var end := origin + direction * reach / maxf(flat(direction).length(), 0.001)
	for solid in bank_occluders:
		if solid.has_point(origin):
			return null
		var block: Variant = solid.intersects_segment(origin, end)
		if block != null:
			reach = minf(reach, flat(origin).distance_to(flat(block)) - 0.001)
	var hit := ledger.bank.aim(origin, direction, reach)
	return hit if hit.id >= 0 else null

func bank_strip(center: CampaignBank.Hit) -> Array[CampaignBank.Hit]:
	var hits: Array[CampaignBank.Hit] = [center]
	if ledger.level("vacuum") == 0:
		return hits
	var normal := Vector3(center.normal)
	var along := camera.global_basis.x if center.normal == Vector3i.UP else Vector3.UP.cross(normal)
	var across := normal.cross(along)
	var width := 0.27 + ledger.level("width") * 0.15
	var origin := camera.global_position
	for offset: Vector2 in STRIP_OFFSETS:
		var target := center.position + along * offset.x * width + across * offset.y * 0.30
		var hit := bank_aim(origin, target - origin)
		# Keep the sweep at the face under the nozzle as the row opens up.
		if hit != null and absf((hit.position - center.position).dot(normal)) <= CampaignBank.CELL_SIZE + 0.001:
			hits.append(hit)
	return hits

func packed_aim(origin: Vector3, direction: Vector3) -> PackedPile.Hit:
	if ledger.room != 1 or ledger.packed == null or ledger.packed.live_count == 0:
		return null
	var reach := _reach()
	var unit := direction.normalized()
	for solid in bank_occluders:
		if solid.has_point(origin):
			return null
		var block: Variant = solid.intersects_segment(origin, origin + unit * reach)
		if block != null:
			reach = minf(reach, origin.distance_to(block) - 0.001)
	var hit := ledger.packed.aim(origin, unit, reach)
	return hit if hit.id >= 0 else null

func packed_focus(floor_point: Vector2) -> PackedPile.Hit:
	var eye := camera.global_position
	var hit := packed_aim(eye, -camera.global_basis.z)
	if hit != null and flat(eye).distance_squared_to(floor_point) < flat(eye).distance_squared_to(flat(hit.position)):
		return null
	return hit

func packed_sweep(center: PackedPile.Hit) -> Array[PackedPile.Hit]:
	var hits: Array[PackedPile.Hit] = [center]
	if ledger.level("vacuum") == 0:
		return hits
	var normal := Vector3(center.normal)
	var along := camera.global_basis.x if center.normal == Vector3i.UP else Vector3.UP.cross(normal)
	var across := normal.cross(along)
	var width := 0.22 + ledger.level("width") * 0.06
	var spacing := 0.19 if center.normal == Vector3i.UP else 0.095
	var origin := camera.global_position
	var seen := {center.id: true}
	for row in [0, -1, 1, -2, 2, -3, 3]:
		for column in [0, -1, 1, -2, 2]:
			if row == 0 and column == 0:
				continue
			var target := center.position + along * float(column) * width + across * float(row) * spacing
			var hit := packed_aim(origin, target - origin)
			if hit != null and not seen.has(hit.id) and absf((hit.position - center.position).dot(normal)) <= 0.55:
				hits.append(hit)
				seen[hit.id] = true
	return hits

func mark_packed_face(hit: PackedPile.Hit) -> void:
	var normal := Vector3(hit.normal)
	aim_indicator.position = hit.position + normal * 0.028
	aim_indicator.quaternion = Quaternion(Vector3.UP, normal)
	aim_indicator.scale = Vector3(PACKED_MARK_SCALE, 0.30, PACKED_MARK_SCALE)

func mark_bank_face(hit: CampaignBank.Hit) -> void:
	var normal := Vector3(hit.normal)
	var base := ledger.bank.cell_corner(hit.cell) + Vector3.UP * ledger.bank.elevation(hit.layer)
	var extent := CampaignBank.GRID_SCALE
	var inset: float = aim_indicator.mesh.outer_radius * BANK_MARK_SCALE + 0.003
	var marker := hit.position
	# Keep the ring inside its exposed face even at a step or a corner.
	for axis in 3:
		if normal[axis] == 0.0:
			marker[axis] = clampf(marker[axis], base[axis] + inset, base[axis] + extent[axis] - inset)
	aim_indicator.position = marker + normal * 0.028
	aim_indicator.quaternion = Quaternion(Vector3.UP, normal)
	aim_indicator.scale = Vector3(BANK_MARK_SCALE, 0.30, BANK_MARK_SCALE)

func flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

## A tip for a find comes before the first sale. It must not skip that lesson.
func _unsold() -> bool:
	return ledger.cash <= (lobby.tips() if journey and lobby else 0)

## Pays what this pickup uncovered, before the save that records the pickup.
## Clearing the bell cart puts the Lobby's own vacuum in the player's hand for
## forty pieces, each paid as it is swept: the reason to want one.
func _lend_vacuum() -> void:
	lobby.lend()
	if journey.kit.level("vacuum"):
		return
	journey.kit.demo = Journey.Kit.DEMO
	narrator_voice.cancel_cue(&"station_unload")
	sound.play_ui(&"shop_vac_buy")
	tool_animation.equip_vacuum()

func _return_vacuum() -> void:
	sound.set_vacuum_intent(false)
	collecting_last_tick = false
	sound.play_effect("buy")
	message("The demo sold %d pieces for you  ·  +$%d" % [Journey.Kit.DEMO,lobby.lent])

func _pay_finds() -> void:
	var show: Node3D = lobby if lobby else club
	if not is_instance_valid(show):
		return
	for id in show.swept():
		if not journey:
			continue
		var tip: int = show.tip(id)
		ledger.cash += tip
		var words: String = show.celebrate(id,sound)
		if id == ClubShow.ARMED:
			update_signs()
		if id == LobbyShow.CART:
			_lend_vacuum()
		if not words.is_empty():
			message(words)
		if lobby and ledger.level("vacuum") == 0 and ledger.cash >= Ledger.FIRST_TOOL_COST and ledger.cash-tip < Ledger.FIRST_TOOL_COST:
			narrator_voice.queue_cue(&"buy_vacuum",0.9,true,false)

## What is left to do for the first vacuum, for Supplies.
func _first_tool_help(missing: int) -> String:
	# The lent vacuum sells the rest of its pieces for a dollar each.
	var lent: int = 0 if journey.kit.level("vacuum") else journey.kit.demo
	if lent >= missing:
		return "Sweep %d more with the lent vacuum" % missing
	missing -= lent
	var slots: int = maxi(1,journey.kit.capacity())
	var loads := ceili(float(missing)/slots)
	var words := "%d more load%s by hand" % [loads,"" if loads == 1 else "s"]
	var tip: String = lobby.waiting_tip() if is_instance_valid(lobby) else ""
	if tip.begins_with("bell"):
		# By far the shortest way, so it stands alone.
		return "Bell cart: $%d tip and a vacuum to try" % LobbyShow.TIP
	return words if tip.is_empty() else tip.left(1).to_upper()+tip.substr(1)+"  ·  "+words

func near_station() -> bool:
	return flat(ledger.position).distance_to(venue.station()) < 2.05

# Reuse the Tour's turn cue. The station can be behind the player when the
# first bag fills. Never steer the camera or point past a nearby interaction.
func _hotel_bearing() -> Vector2:
	if (fan_time > 0.0 or fan_windup > 0.0) and club and not club.gusting:
		# Stand at the fan and the show is behind you. Point down the runway.
		if not _faces_runway():
			return PassageDoor.bearing(camera,Vector2(0.0,-2.6))
	if fan_time > 0.0 or (journey and journey.kit.trying()) or ledger.unload_elapsed >= 0.0 or not finds.pending.is_empty() or near_door():
		return Vector2.ZERO
	# A clean room leads out, as in every hall. The bag comes along.
	if ledger.fields[ledger.room].left == 0:
		return PassageDoor.bearing(camera, venue.door())
	elif ledger.bag_full():
		if not near_station():
			return PassageDoor.bearing(camera, venue.station())
	elif ledger.room == 0 and not ledger.level("vacuum") and ledger.cash >= Ledger.FIRST_TOOL_COST:
		# The goal says to buy the vacuum, and B works anywhere.
		return Vector2.ZERO
	elif lobby and journey.removed() > 0 and not lobby.goal().is_empty():
		var find := lobby.waypoint()
		if find.is_finite() and find.distance_to(flat(ledger.position)) > 2.6:
			return PassageDoor.bearing(camera, find)
	elif club and club.waypoint().is_finite() and club.waypoint().distance_to(flat(ledger.position)) > 3.0:
		return PassageDoor.bearing(camera, club.waypoint())
	return Vector2.ZERO

# The approach cone is guidance only. E and cancellation both use near_station().
func _counter_action() -> Counter:
	if ledger.unload_elapsed >= 0.0:
		return Counter.UNLOADING
	if near_station():
		return Counter.SELL if ledger.bag_units() else Counter.SUPPLIES
	if journey and ledger.bag_units() and PassUI.approaching_station(ledger.position,-camera.global_basis.z,venue.station()):
		return Counter.APPROACH
	return Counter.AWAY

func near_door() -> bool:
	if journey:
		return venue.doors.facing(camera.global_position,-camera.global_basis.z) != null
	return flat(ledger.position).distance_to(venue.door()) < 1.85

func collect(aimed: Vector2, bank_face: CampaignBank.Hit = null, packed_face: PackedPile.Hit = null) -> void:
	if ledger.bag_full() or ((bank_face != null or packed_face != null) and fan_time > 0.0):
		return
	var held_value := journey.kit.pending() if journey and ledger.shock_active else 0
	var gate_before := ledger.gate_open()
	var field = ledger.fields[ledger.room]
	var demo := bool(journey and journey.kit.trying())
	var cash_before := ledger.cash
	var impacts := {}
	var packed_art := {}
	var ids: PackedInt32Array
	if packed_face != null:
		var hits := packed_sweep(packed_face)
		for hit in hits:
			packed_art[hit.id] = packed_view.flight_art(hit)
		ids = ledger.take_packed(hits)
	elif bank_face == null:
		ids = _take_loose(aimed, camera.global_position)
	else:
		var hits := bank_strip(bank_face)
		ids = ledger.take_bank(hits)
		for hit in hits:
			if hit.id in ids and not impacts.has(hit.id):
				impacts[hit.id] = hit.position
	if journey and not ids.is_empty():
		_dry_seconds = SCRAPS_AFTER if _scrap_run else 0.0
		_scrap_run = false
		journey.commit_main_pickup()
	if ledger.room == 1 and not ledger.remote and bank_face == null and packed_face == null \
			and aimed.distance_to(Field.REMOTE) < 0.36 and ledger.unload_elapsed < 0.0:
		find_remote()
		if ids.is_empty():
			_save_beside()
	if ids.is_empty():
		return
	if journey:
		var recorded := not demo and journey.kit.record_intake(ids.size(),ledger.shock_active)
		if recorded and ledger.shock_active:
			collecting_last_tick = false
			sound.shockwave(hotel_cast.synth.enabled or journey.kit.level("shock")==4)
			hotel_cast.fire(camera,paper,ids,aimed,ledger.settings.low_graphics,
					journey.kit.level("shock"),journey.tour.tempered())
			tool_animation.set_suction_active(true)
			journey.pace().record_shock(ids.size())
			pages.show_cast(ids.size(),journey.kit.pending()-held_value)
		update_signs()
	collect_wait = ledger.cadence()
	if packed_face != null and ledger.level("vacuum") > 0:
		collect_wait = minf(collect_wait, PACKED_CADENCE)
	# Low still needs a confirmed contact to start the reduced glove arc.
	if not ledger.settings.low_graphics or not ledger.level("vacuum"):
		if ledger.level("vacuum") > 0:
			tool_animation.sweep(collect_wait)
		elif packed_face != null:
			tool_animation.pickup(camera.to_local(packed_art[ids[0]].origin))
		else:
			var id := ids[0]
			var piece: Vector2 = field.points[id]
			var height: float = PaperView.FLOOR_HEIGHT + field.heights[id]
			var origin: Vector3 = impacts.get(id, Vector3(piece.x, height, piece.y))
			tool_animation.pickup(camera.to_local(origin))
	if packed_face != null:
		packed_view.flush()
		if ledger.level("vacuum") > 0:
			paper.picked_packed(ids, packed_art)
	else:
		paper.picked(ids, flat(ledger.position), impacts, ledger.level("vacuum") > 0)
	if ledger.level("vacuum"):
		if hotel_cast:
			var kit := journey.kit
			var limit := kit.shock_power() if ledger.shock_active else kit.ordinary_limit(kit.power())
			hotel_cast.pickup(ids.size(),limit)
			sound.vacuum_pickup(ids.size(),limit,false,ledger.shock_active)
		else:
			sound.vacuum_pickup(ids.size())
	else:
		sound.play_effect("paper")
		if ledger.room == 0 and ledger.fields[0].points.size() - ledger.fields[0].left >= 2:
			if narrator_voice.cancel_cue(&"hand_pickup"):
				ledger.mark_narrator_seen(&"hand_pickup")
	# This pickup can add fifteen slots. Resolve the discovery before
	# choosing the sound for the bag the player actually has.
	if ledger.room == 1 and not ledger.relic and field.remaining(field.relic_begin, field.pile_begin) <= 7:
		ledger.relic = true
		if journey:
			journey.earn("skate")
		venue.relic_display.show()
		message("Disco Skate   ·   +10% speed, +15 bag")
		_award_discovery(&"skate")
		cleaner_voice.queue_line(&"skate", 0.45)
	if ledger.bag_full():
		sound.play_effect("full")
		if journey and ledger.room == 0 and journey.kit.collection and ledger.level("vacuum") and ledger.capacity() == Journey.Kit.Bags.BASE[0]:
			pages.suggest_bag()
		# The connected HUD already directs a full bag to the station.
		if not journey:
			message(SkillCast.BAG_FULL)
		if ledger.room == 0 and ledger.level("vacuum") == 0 and _unsold():
			if narrator_voice.cancel_cue(&"hand_pickup"):
				ledger.mark_narrator_seen(&"hand_pickup")
			narrator_voice.queue_cue(&"station_unload", 0.35, true, false)
	if not gate_before and ledger.gate_open():
		message("The After Hours is open!")
		sound.play_door(&"door_latch", flat(ledger.position).distance_to(venue.door()))
		update_signs()
	if ledger.room == 1:
		if not ledger.remote and field.remaining(field.remote_begin, field.relic_begin) <= 7:
			find_remote()
	var bonus := ledger.reward_clear()
	if bonus:
		if journey:
			message("Room clear   ·   +%s   ·   %s open" % [Metal.money(bonus),journey.title(ledger.room+1)])
			update_signs()
		else:
			message("Room clear   ·   +%s   ·   P for photos" % Metal.money(bonus))
		capture_photo(ledger.room,"after")
	var finished_club := bool(journey and bonus and ledger.room == 1 and not bench)
	if finished_club:
		cleaner_voice.queue_line(&"ending",1.0)
	if ledger.room == 1 and ledger.fan and not ledger.ending and ledger.lane_left() == 0:
		ledger.ending = true
		update_signs()
		if journey:
			if not bonus:
				message("Fan lane clear   ·   %d left in the room" % field.left)
		else:
			message("")
		sound.play_effect("buy")
		narrator_voice.cancel_pending()
		if not bench and not journey:
			cleaner_voice.queue_line(&"ending",1.0)
			set_mode("ending")
	elif ledger.level("vacuum") > 0:
		cleaner_voice.irritation = 1.0 - float(field.left) / field.points.size() if ledger.room == 1 else 0.0
		cleaner_voice.on_collection(narrator_voice.suppresses_ambient() or (gallery_voice!=null and gallery_voice.has_work()))
	if demo:
		lobby.lent += ledger.cash-cash_before
		if journey.kit.demo == 0:
			_return_vacuum()
	_pay_finds()
	# Every pull used to stop the picture for a save. Only a finished room does now.
	dirty = true
	if bonus or not journey:
		checkpoint()
	else:
		_autosave()

func find_remote() -> void:
	ledger.remote = true
	venue.remote_display.hide()
	venue.lane_lights.show()
	message("Stage Remote found")
	_award_discovery(&"remote")
	cleaner_voice.queue_line(&"remote", 0.45)

func _advance_unload(delta: float) -> void:
	var amount := ledger.step_unload(delta, near_station() or flat(ledger.position).distance_to(venue.station()) < SALE_LEASH)
	if ledger.unload_elapsed >= 0.0:
		return
	if ledger.bag_units() > 0:
		venue.sack.cancel()
		message(Ledger.CANCELLED)
		return
	if amount > 0:
		if journey:
			journey.pace().record_sale(amount)
		sound.play_effect("money")
		for seen_id in [&"hand_pickup", &"station_unload"]:
			if narrator_voice.cancel_cue(seen_id):
				ledger.mark_narrator_seen(seen_id)
		if ledger.level("vacuum") == 0 and ledger.cash >= Ledger.FIRST_TOOL_COST:
			# Give the immediate B prompt a chance to work. Opening Supplies
			# retires pending advice before the first word can be cut in half.
			var hint_delay := 2.0 if journey and journey.collection else 0.45
			narrator_voice.queue_cue(&"buy_vacuum", hint_delay, true, false)
	if journey and amount>0:
		# The cash plate shows the one settled amount.
		notice_time = 0.0
	else:
		message("+%s   ·   Bag empty" % Metal.money(amount) if amount > 0 else "Bag empty   ·   %s held for next unload" % ledger.pending_text())
	_save_beside()

func interact() -> void:
	if journey:
		if _inspect_wall():
			return
		var door = venue.doors.facing(camera.global_position,-camera.global_basis.z)
		if door:
			_open_passage(ledger.room+1 if door==venue.doors.forward else 0)
			return
		if lobby and lobby.bell_in_reach(camera):
			lobby.ring(sound)
			return
	if near_station():
		if ledger.begin_unload():
			if journey and lobby:
				# A handful on the counter is counted at a glance.
				ledger.unload_duration = minf(ledger.unload_duration,remap(clampi(ledger.bag,18,100),18,100,0.9,2.8))
			venue.sack.toss(camera)
			sound.set_vacuum_intent(false)
			sound.play_effect("unload")
			for seen_id in [&"hand_pickup", &"station_unload"]:
				if narrator_voice.cancel_cue(seen_id):
					ledger.mark_narrator_seen(seen_id)
			if not journey:
				message("Unloading… stay at the station.")
			elif notice in [Ledger.CANCELLED, SkillCast.BAG_FULL]:
				# The bottom prompt owns the timed sale. Keep unrelated rewards and warnings.
				notice_time = 0.0
			if ledger.unload_duration == 0.0:
				_advance_unload(0.0)
		else:
			sound.play_ui(&"ui_denied")
		return
	if not journey and near_door():
		if ledger.room == 1 and ledger.ending:
			_menu_action("tour")
		elif ledger.room == 1 or ledger.gate_open():
			change_room(1 - ledger.room)
		else:
			sound.play_door(&"door_locked", flat(ledger.position).distance_to(venue.door()))
			message("Clean %d to open the dance floor" % ledger.gate_target())
		return
	if club and club.can_blow() and fan_time <= 0.0:
		_blow_floor()
		return
	if ledger.room == 1 and ledger.remote and not ledger.fan and fan_time <= 0.0 and flat(ledger.position).distance_to(Field.FAN_PILE) < 3.0:
		if ledger.fields[1].lane_obstructions() == 0:
			if fan_windup > 0.0:
				return
			if club and not _faces_runway():
				fan_windup = FAN_WINDUP
				venue.lane_lights.show()
				sound.play_ui(&"ui_click")
			else:
				start_fan()
		else:
			sound.play_ui(&"ui_denied")
			message("The fan needs a clear runway  ·  %d left" % ledger.fields[1].lane_obstructions())

func change_room(next_room: int) -> void:
	sound.play_door(&"door_open", flat(ledger.position).distance_to(venue.door()))
	cleaner_voice.cancel_pending()
	narrator_voice.cancel_pending()
	ledger.unload_elapsed = -1.0
	ledger.room = next_room
	sound.set_room(next_room)
	room_music.set_room(next_room)
	var z: float = SPAWN_Z[next_room] if next_room == 1 else -7.8
	if not journey:
		ledger.position = Vector3(0.0,0.0,z)
		ledger.yaw = 0.0 if next_room == 1 else PI
		ledger.pitch = -0.24
	fan_time = 0.0
	fan_windup = 0.0
	await make_venue()
	update_pose()
	if next_room == 1 and not entered_dance:
		entered_dance = true
		cleaner_voice.queue_line(&"dance", 1.65)
		for seen_id in narrator_voice.mark_through(&"vacuum_sweep"):
			ledger.mark_narrator_seen(seen_id)
		if not ledger.fan and not ledger.ending and VoiceLines.on("narrator", &"dance_aside"):
			narrator_voice.queue_cue(&"dance_aside", 0.65, true, false)
		dirty = true
	ensure_room_photos()
	# The journey was saved on its way here. What the narrator said just now
	# goes with the next save.
	if not journey:
		checkpoint()

## The switch stands with its back to the show.
func _faces_runway() -> bool:
	var way := Vector2(0.0,-2.6)-flat(camera.global_position)
	return flat(-camera.global_basis.z).normalized().dot(way.normalized()) >= 0.86

func start_fan() -> void:
	fan_windup = 0.0
	cleaner_voice.cancel_pending()
	narrator_voice.cancel_pending()
	fan_time = FAN_BLAST_DURATION
	notice_time = 0.0
	sound.set_vacuum_intent(false)
	paper.gust()
	venue.lane_lights.show()
	if club:
		club.blow()
	sound.play_effect("fan", clampf(1.0 - flat(ledger.position).distance_to(Field.FAN_PILE) / 8.0, 0.32, 1.0))
	# The goal line and its arrow say where the paper goes. Nothing repeats it.
	if not club:
		message("Stand clear — the fan is working")
	update_signs()

## The Stage Remote turns the fan on the floor the player points at.
func _blow_floor() -> void:
	cleaner_voice.cancel_pending()
	fan_time = ClubShow.GUST_SECONDS
	notice_time = 0.0
	sound.set_vacuum_intent(false)
	var blown := club.blow_here()
	paper.blow(blown.ids,blown.from,ClubShow.GUST_SECONDS*0.96)
	club.blow()
	sound.play_effect("fan",0.8)
	update_signs()

func finish_fan() -> void:
	if club and club.gusting:
		club.landed()
		update_signs()
		return
	if ledger.fan_on():
		if ledger.packed is Chokepoint:
			packed_view.refresh_recipe_cells(ledger.packed.settlement_cells)
		paper.settle_pile()
		if club:
			club.sort_lane()
		update_signs()
		if not journey:
			message("Sweep the marked lane to finish the shift.")
		if not bench:
			cleaner_voice.queue_line(&"fan", 0.40)
		_save_beside()

func update_signs() -> void:
	if journey:
		venue.doors.refresh(journey.removed(),journey.TOTALS[ledger.room],journey.can_choose())
	if ledger.room == 0:
		if journey:
			return
		venue.gate_sign.text = "OPEN  /  DANCE FLOOR" if ledger.gate_open() else "CLEAN %d TO OPEN" % ledger.gate_target()
		venue.gate_panel.material_override = venue.material(Venue.CYAN if ledger.gate_open() else Venue.CORAL, true)
	else:
		venue.lane_lights.visible = ledger.remote or fan_time > 0.0
		venue.remote_display.visible = not ledger.remote
		if ledger.ending and not journey:
			venue.gate_sign.text = Controls.say("E  GRAND TOUR    /    F  LOBBY")
		venue.stage_status.text = "STAGE FAN  /  RUNNING" if fan_time > 0.0 else (
			("STAGE FAN  /  READY" if club and club.aiming() else "STAGE FAN  /  OFF") if ledger.fan else (
			"STAGE FAN  /  READY" if ledger.remote and ledger.fields[1].lane_obstructions() == 0 else "STAGE FAN"))
	venue.relic_display.visible = ledger.relic

func _on_narrator_started(id: StringName) -> void:
	cleaner_voice.quiet_left = maxf(cleaner_voice.quiet_left, narrator_voice.current_length() + 6.0)
	if ledger.mark_narrator_seen(id):
		dirty = true
		if started and not bench:
			_save_beside()

func _on_narrator_skipped(id: StringName) -> void:
	if ledger.mark_narrator_seen(id):
		dirty = true

func message(text: String) -> void:
	notice = text
	notice_time = Metal.notice_seconds(text)

## The routine save while sweeping. The disk can take a tenth of a second, so it
## is written on the side, as in the Tour. Purchases, pause and exit use
## checkpoint(), which waits for a write in progress.
func _autosave() -> void:
	if not journey or not journey.collection or mode != "play" or campaign.unreadable or not campaign_error.is_empty():
		checkpoint()
	elif not journey.autosaving():
		save_timer = 0.0
		dirty = false
		if not journey.checkpoint({},true):
			checkpoint()

## A sale, a find or a cast saves at once, without stopping the picture.
## One that comes while the last is still being written waits for its own.
func _save_beside() -> void:
	dirty = true
	if journey and journey.autosaving():
		checkpoint()
	else:
		_autosave()

func _exit_tree() -> void:
	if journey:
		journey.finish_autosave()

func checkpoint(crossing := false) -> void:
	if bench or campaign.unreadable:
		return
	if journey:
		save_timer = 0.0
		dirty = not journey.checkpoint()
		if dirty:
			campaign_error = journey.save_message("Could not save. Check your disk space or reopen the latest game.")
			if started:
				message(campaign_error)
				if pages.mode:
					pages.failure(campaign_error)
		else:
			campaign_error = ""
		return
	if campaign.hotel_damaged:
		# Title settings still apply to the playable Tour for this session.
		# Saving them in a fresh hotel slot would overwrite damaged data.
		dirty = false
		return
	save_timer = 0.0
	campaign.mark_route(ledger, started, crossing)
	dirty = not ledger.save_game()
	if not started:
		campaign_error = "Settings could not be saved. Check your disk space." if dirty else campaign.warning()
		if mode == "title":
			draw_ui()
	elif dirty:
		message("Save failed — retrying soon")

func close_game() -> void:
	if closing:
		return
	# A window close can be the first checkpoint after another window saves.
	# Give the player the same explicit choice as a paused Tour.
	if (started or dirty) and not (journey and pages and pages.warned_retired()):
		var acknowledged: bool = journey and pages and pages.warned_exit("quit")
		checkpoint()
		if dirty and started and journey and not acknowledged:
			set_mode("pause")
			pages.warn_exit("quit")
			return
	shutdown()

func shutdown(exit_code := 0) -> void:
	if closing:
		return
	closing = true
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	if hotel_cast:
		hotel_cast.clear()
	for controller: Node in [sound, cleaner_voice, narrator_voice, room_music]:
		controller.set_process(false)
		for child in controller.get_children():
			if child is AudioStreamPlayer:
				child.stop()
	Card.rest(get_tree())
	await Sounds.drain(get_tree())
	get_tree().quit(exit_code)

func _notification(what: int) -> void:
	if sound == null:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		sound.set_vacuum_intent(false)
		if hotel_cast:
			hotel_cast.clear()
		# Like every other area, stop when the player switches away mid-shift.
		if mode == "play" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			back()
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not Card.busy():
		close_game()

# While ordinary scraps remain, keep the fan objective. Once Find is
# owned its F prompt is already shown at the bottom of the screen.
func _lane_search() -> bool:
	return ledger.room==1 and ledger.fan and not ledger.ending and fan_time<=0.0 \
			and ledger.lane_left()==ledger.fields[1].left and not journey.kit.level("find")

func objective_text() -> String:
	if journey:
		var room_id := ledger.room
		if ledger.fields[room_id].left == 0:
			return "Choose a room at the lit door" if journey.can_choose() else "Go to the lit door: "+journey.title(room_id+1)
		if room_id == 0 and pages and pages.bag_suggested and not journey.kit.level("bag") and mode == "play" and ledger.unload_elapsed < 0.0:
			return pages.bag_goal()
		if room_id == 0 and journey.kit.trying():
			return "Try the lent vacuum: it sells as it sweeps  ·  %d" % journey.kit.demo
		if room_id == 0 and journey.removed() == 0 and not ledger.level("vacuum"):
			# Whoever looks at the bell cart hears what clearing it is worth.
			if lobby and lobby.cart_in_view(camera):
				return lobby.goal(true)
			return "Pick up paper: every piece earns $1"
		var lane_only := _lane_search()
		if lane_only or (room_id==1 and ledger.ending) or (room_id==0 and ledger.level("vacuum")):
			if ledger.unload_elapsed >= 0.0 or mode!="play":
				return ""
			if _scraps_come() and not journey.kit.level("find"):
				return "Last scraps: look down and hold the vacuum"
			var note := _find_offer.hint(journey.kit,ledger.fields[room_id].left,near_station())
			if room_id==0 and note.is_empty() and lobby and not ledger.bag_full():
				var errand := lobby.goal()
				if errand.is_empty():
					errand = "Clean the Lobby: open the After Hours  ·  %d" % ledger.fields[0].left
				return errand
			if room_id==1 and note.is_empty() and club and not ledger.bag_full():
				return club.goal(false)
			if not lane_only or not note.is_empty():
				return note
		if room_id == 0 and not ledger.level("vacuum") and ledger.cash>=Ledger.FIRST_TOOL_COST:
			return "B  ·  Buy the Lobby Vac"
		if room_id == 0 and not ledger.level("vacuum"):
			if lobby and not ledger.bag_full() and ledger.unload_elapsed < 0.0 and not lobby.goal().is_empty():
				return lobby.goal(true)
			if ledger.bag_full() and ledger.cash == 0:
				return "Sell it at the teal Cleanup Station"
			return "Sell paper: the Lobby Vac  ·  $%d / $%d" % [ledger.cash, Ledger.FIRST_TOOL_COST]
	var count: int = ledger.fields[ledger.room].points.size() - ledger.fields[ledger.room].left
	if ledger.room == 0:
		if not ledger.level("vacuum"):
			return "Earn $%d for the Lobby Vac" % Ledger.FIRST_TOOL_COST
		if not ledger.gate_open():
			return "Clean %d of %d for the doors" % [count, ledger.gate_target()]
		return "Head through the far doors"
	if ledger.ending:
		if campaign.recovery_blocked:
			return "Tour save unreadable"
		if near_door():
			return "One way   ·   Hotel cash stays"
		return "Grand Tour at the rear doors"
	if club:
		# The arrow leads to the station then, so the words do too.
		if ledger.bag_full() and fan_time <= 0.0:
			return "Unload at the station"
		return club.goal(fan_time > 0.0 or fan_windup > 0.0, _hotel_bearing() == Vector2.ZERO)
	if ledger.fan:
		return "Sweep the marked fan lane"
	if fan_time > 0.0:
		return "Watch the fan line up the paper"
	if ledger.remote:
		var left: int = ledger.fields[1].lane_obstructions()
		if left > 0:
			return "Clear the runway: start the fan  ·  %d" % left
		return "Use the remote at the fan: a big sweep"
	if not ledger.relic:
		return "Sweep by the booths: +10% speed, +15 bag"
	return "Find the remote by the steps: big fan"

# The Lobby posts and After Hours steel columns are much closer than
# the surrounding walls. Only shorten depth in those small pockets.
# The visual reaches less than twice its camera scale. Sliding along
# the side of a post uses distance to the edge, not just face depth.
const NORTH_UPRIGHTS := [-8.28, -2.10, 2.10, 5.72, 8.28]
const SOUTH_UPRIGHTS := [-8.28, -4.30, 0.0, 4.30, 8.28]

static func _hotel_depth(eye: Vector3, club: bool) -> float:
	var reach := 2.0 * HOTEL_TOOL_SCALE
	# The side posts sit at z = -8, -4, 0, 4, 8. The projecting
	# reeding leaves 98 mm at the side limit, 198 mm at the ends.
	var dx := (12.046 if club else 8.598) - absf(eye.x)
	if dx < reach:
		var center_z := clampf(snappedf(eye.z,4.0),-8.0,8.0)
		var offset := maxf(0.0, absf(eye.z-center_z) - (0.196 if club else 0.19))
		reach = minf(reach, Vector2(dx, offset).length())
	# Only the Lobby end walls project into the held machine's range.
	var dz := 9.598 - absf(eye.z)
	if not club and dz < reach:
		for center: float in (NORTH_UPRIGHTS if eye.z < 0.0 else SOUTH_UPRIGHTS):
			var offset := maxf(0.0, absf(eye.x - center) - 0.19)
			reach = minf(reach, Vector2(offset, dz).length())
	# A 50 mm projection keeps the nearest grip clear of the near plane.
	return maxf(0.05, reach * 0.5)

func _inspecting_fixture() -> bool:
	# Look up to see the mirror ball or skyline without aiming the
	# idle floor tool at the ceiling. Held suction still takes priority.
	var toward: Vector3 = -camera.global_basis.z
	if toward.y > 0.51:
		return true
	# The four Lobby windows share a sill at x = -8.62. When the
	# player leans over it, the right-hand grip can go behind the wood
	# even while the centre of the gaze is still inside the room.
	if ledger.room==0:
		var eye := camera.global_position
		if eye.x < -7.0 and absf(eye.z)<8.0 and toward.y > -0.81:
			var reach := 1.60*minf(0.0,toward.x)+0.86*minf(0.0,camera.global_basis.x.x)
			if toward.x < 0.10 and eye.x+reach < -8.62:
				return true
	if ledger.unload_elapsed>=0.0 or near_station() or venue.doors.facing(camera.global_position,-camera.global_basis.z):
		return true
	if ledger.room==1 and ledger.fields[1].left==0:
		# At the shared landing a single aim can frame both open doors.
		var at := camera.global_position
		if at.z>=5.4 and absf(at.x)<3.6 and -camera.global_basis.z.z>0.72:
			return true
	return wall!=null and not wall.inspect_target(camera).is_empty()

func context_text() -> String:
	if journey:
		var d = venue.doors.facing(camera.global_position,-camera.global_basis.z)
		if d:
			if journey.can_choose():
				return "E  Choose a room"
			return ("E  "+d.destination) if d.unlocked else ("%s   ·   %d left" % [d.destination,ledger.fields[ledger.room].left])
		if wall:
			var item := wall.inspect_target(camera)
			if item:
				return wall.prompt(item)
		var approach = venue.doors.approaching(camera.global_position,-camera.global_basis.z)
		if approach and ledger.unload_elapsed < 0.0:
			return "Move closer · "+("All rooms" if journey.can_choose() else approach.destination)
	if journey and lobby and lobby.bell_in_reach(camera):
		return "E  Ring the bell"
	match _counter_action():
		Counter.APPROACH:
			return PassUI.sale_prompt(journey,false)
		Counter.UNLOADING:
			return Ledger.UNLOADING
		Counter.SELL:
			return PassUI.sale_prompt(journey,true) if journey else "E  Unload %s    B  Supplies" % ledger.pending_text()
		Counter.SUPPLIES:
			return pages.supplies_prompt(journey,_find_offer.buying(journey.kit,ledger.fields[ledger.room].left)) if journey else "B  Supplies"
	if journey and ledger.fields[ledger.room].left>0 and ledger.fields[ledger.room].left<=FindOffer.LAST_MARKS and journey.kit.level("find") and not scan.visible and not ledger.bag_full():
		return "F  Mark paper"
	if not journey and near_door():
		if ledger.room == 1 and ledger.ending:
			return "F  Hotel lobby" if campaign.recovery_blocked else "E  Grand Tour    F  Hotel lobby"
		return "E  Enter %s" % ROOMS[1 - ledger.room] if ledger.room == 1 or ledger.gate_open() else "Clean %d to open" % ledger.gate_target()
	if ledger.room == 1 and ledger.remote and not ledger.fan and flat(ledger.position).distance_to(Field.FAN_PILE) < 3.0:
		if fan_time > 0.0 or fan_windup > 0.0:
			return "" if club else "Watch the marked lane"
		if ledger.fields[1].lane_obstructions() != 0:
			return "The fan needs a clear runway"
		return "E  Switch on stage fan"
	if club and club.aiming() and fan_time <= 0.0:
		return club.prompt()
	if ledger.bag_full():
		# The first time the goal line says it, with the way. In a clean room the door is the goal.
		return "" if journey and (ledger.fields[ledger.room].left == 0 or _unsold() and ledger.room == 0 or club and fan_time <= 0.0) else SkillCast.BAG_FULL
	if journey and _dry_seconds >= 2.0 and ledger.fields[ledger.room].left > 0:
		return "Aim closer to your feet" if _aim_missed else "Move to fresh paper"
	if journey and (ledger.room>0 or journey.removed()>0):
		return ""
	if journey and not ledger.level("vacuum"):
		# How to do the one thing the goal asks for, a step at a time.
		if not aim_indicator.visible:
			return "Look down at the paper in front of you" if _has_walked() and _paper_near() else "WASD  Walk to it and look down"
		return "LMB  Hold"
	if not ledger.level("vacuum"):
		return "Hold LMB on paper • WASD to move"
	return "Hold LMB and sweep the floor"

func view_state() -> Dictionary:
	var field = ledger.fields[ledger.room]
	var total: int = field.points.size()
	var left: int = field.left
	if ledger.room == 1 and ledger.packed != null:
		total += ledger.packed.initial_count
		left += ledger.packed.live_count
	var state := {"mode": mode, "room": ROOMS[ledger.room], "room_index": ledger.room,
		"bag": ledger.bag, "capacity": ledger.capacity(), "pending": ledger.pending, "cash": ledger.cash,
		"cleaned": total - left, "total": total, "gate_target": ledger.gate_target() if ledger.room == 0 else total,
		"tool": journey.kit.title() if journey else ("Lobby Vac" if ledger.level("vacuum") else "By hand"),
		"prompt": context_text(), "objective": objective_text(), "notice": notice if notice_time > 0.0 else "",
		"timed_unload": ledger.unload_elapsed >= 0.0,
		"unload_progress": ledger.unload_progress(),
		"relic": ledger.relic, "remote": ledger.remote, "fan": ledger.fan and (not journey or (ledger.room==1 and not ledger.ending and ledger.lane_left()>0)), "lane_left": ledger.lane_left(), "lane_badge": journey == null,
		"has_save": campaign.has_progress(ledger), "campaign_error": campaign_error,
		"album_room": ROOMS[photo_room], "album_index": photo_room, "album_left": ledger.fields[photo_room].left + (ledger.packed.live_count if photo_room == 1 and ledger.packed != null else 0),
		"before_photo": get_photo("before") if mode == "photos" else null,
		"after_photo": get_photo("after") if mode == "photos" else null, "upgrades": ledger.upgrade_rows()}
	state.merge(ledger.settings)
	if ledger.packed_bag > 0 or ledger.packed_carry > 0:
		state.bag_load = float(ledger.bag_units()) / Ledger.PACKED_PER_SLOT
		state.pending_text = ("+%s pending" if ledger.bag_units() > 0 else "%s held") % ledger.pending_text()
	return state

func draw_ui() -> void:
	if is_instance_valid(ui) and not finds.current:
		if journey and not pages.mode.is_empty():
			ui.hide()
			return
		ui.show()
		ui.render(view_state())
		if journey:
			if mode=="play":
				ShiftCounts.apply(ui.hud,journey.removed(),journey.TOTALS[journey.current],journey.kit.count,journey.kit.capacity())
				if journey.kit.trying():
					# The lent vacuum sells as it sweeps: a red FULL would say stop.
					ui.hud.bag_value.text = "SELLS ITSELF"
					ui.hud.bag_value.remove_theme_color_override("font_color")
			pages.update_strip(mode=="play",scan.visible)

func photo_path(index: int, name: String) -> String:
	return ledger.save_dir.path_join("room-%d-%s.png" % [index, name])

func get_photo(name: String) -> Texture2D:
	var file := photo_path(photo_room, name)
	if portraits.has(file):
		return portraits[file]
	if not FileAccess.file_exists(file):
		return null
	var image := Image.load_from_file(file)
	if image and not image.is_empty():
		portraits[file] = ImageTexture.create_from_image(image)
	return portraits.get(file)

func ensure_room_photos() -> void:
	if bench:
		return
	if ledger.cleared[ledger.room]:
		if not FileAccess.file_exists(photo_path(ledger.room, "after")):
			capture_photo(ledger.room, "after")
	elif not FileAccess.file_exists(photo_path(ledger.room, "before")):
		capture_photo(ledger.room, "before")

func capture_photo(index: int, name: String) -> void:
	if bench or native_proof or photo_busy or DisplayServer.get_name() == "headless":
		return
	photo_busy = true
	_take_photo.call_deferred(index, name)

## A camera of its own takes the picture, so play goes on and nothing blinks.
const NOT_IN_PHOTOS := 1 << 18

func _take_photo(index: int, name: String) -> void:
	# The first paper settles in two frames.
	for batch in 3:
		await get_tree().process_frame
	var kept := {}
	for held: Node in [camera, aim_indicator]:
		for part: VisualInstance3D in held.find_children("*", "VisualInstance3D", true, false) + ([held] if held is MeshInstance3D else []):
			kept[part] = part.layers
			part.layers = NOT_IN_PHOTOS
	var studio := SubViewport.new()
	studio.size = Vector2i(960, 540)
	studio.world_3d = get_world_3d()
	# The same as in play: another setting would prepare every material anew.
	studio.msaa_3d = get_viewport().msaa_3d
	studio.render_target_update_mode = SubViewport.UPDATE_ONCE
	var postcard := Camera3D.new()
	postcard.cull_mask &= ~NOT_IN_PHOTOS
	studio.add_child(postcard)
	add_child(studio)
	postcard.fov = 77.0
	postcard.look_at_from_position(Vector3(4.7, 3.1, 7.4), Vector3(-0.8, 0.0, -3.6))
	postcard.make_current()
	await RenderingServer.frame_post_draw
	for part in kept:
		if is_instance_valid(part):
			part.layers = kept[part]
	var image := await _read_back(studio)
	studio.queue_free()
	var saved := [false]
	if image and not image.is_empty():
		var destination := photo_path(index, name)
		var staging := destination + ".writing"
		# Packing a picture takes longer than a frame.
		var work := WorkerThreadPool.add_task(func() -> void:
			saved[0] = image.save_png(staging) == OK and DirAccess.rename_absolute(staging, destination) == OK)
		while not WorkerThreadPool.is_task_completed(work):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(work)
		portraits.erase(destination)
	photo_busy = false
	if saved[0] and name == "after":
		sound.play_effect("photo_complete")
	elif not saved[0]:
		message("Photo failed: come back in to try again")

## Waiting for the graphics card to hand over a picture holds up the frame.
func _read_back(view: SubViewport) -> Image:
	var device := RenderingServer.get_rendering_device()
	var picture := RenderingServer.texture_get_rd_texture(view.get_texture().get_rid()) if device else RID()
	if picture.is_valid() and device.texture_get_format(picture).format == RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM:
		var got := []
		if device.texture_get_data_async(picture, 0, func(data: PackedByteArray) -> void: got.append(data)) == OK:
			for i in 60:
				await get_tree().process_frame
				if not got.is_empty():
					break
			if not got.is_empty() and got[0].size() == view.size.x * view.size.y * 4:
				var image := Image.create_from_data(view.size.x, view.size.y, false, Image.FORMAT_RGBA8, got[0])
				image.convert(Image.FORMAT_RGB8)
				return image
	return view.get_texture().get_image()

func _attach_journey() -> void:
	if get_tree().has_meta("journey_session"):
		journey = get_tree().get_meta("journey_session")
		get_tree().remove_meta("journey_session")
		campaign = journey.profile
		_returning = true
	else:
		journey = Journey.new()
		journey.collection = _collection_run
		journey.open(campaign,ledger)
	ledger = journey.hotel
	campaign_error = journey.warning

func _open_passage(destination: int) -> void:
	if fan_time>0.0 or fan_windup>0.0 or ledger.unload_elapsed>=0.0:
		return
	if journey.can_choose():
		var last := journey.last_place()
		Card.prepare(get_tree(), mini(last,Card.WORKS))
		checkpoint()
		set_mode("places")
		return
	if not journey.can_travel(destination):
		sound.play_door(&"door_locked",1.0)
		message("%d pieces left for %s" % [ledger.fields[ledger.room].left, journey.title(destination)])
		return
	door_target = destination
	Card.prepare(get_tree(), destination)
	checkpoint()
	set_mode("door")

func _travel(destination: int) -> void:
	if not journey.travel(destination, {}, Card.comes(get_tree())):
		pages.failure(DOOR_SHUT)
		return
	pages.close()
	scan.clear()
	dirty = false
	if destination >= 2:
		journey.audio.opening = true
		_open_tour()
		return
	Card.cover(get_tree(), self, destination, func() -> void:
		await change_room(destination)
		set_mode("play"), journey.travel_saved, _stay_here)

const DOOR_SHUT := "The door stayed closed. Check your progress and available disk space."

## The save behind the card failed: back at the door, with the reason.
func _stay_here() -> void:
	journey.audio.opening = false
	switching = false
	get_tree().remove_meta("journey_session")
	set_mode("door")
	pages.failure(DOOR_SHUT)

func _journey_action(id: String, value: Variant = null) -> void:
	if switching:
		return
	match id:
		"travel":
			if mode == "door" and int(value)==door_target:
				_travel(door_target)
		"lobby":
			_travel(0)
		"return_away":
			_travel(int(value))
		"factory":
			if journey and journey.can_enter_factory():
				checkpoint()
				if dirty:
					pages.failure("Could not save. Your current game is still open.")
					return
				switching = true
				sound.stop_all()
				var fight: bool = value == Journey.FIGHT and journey.can_reach(Journey.FIGHT)
				get_tree().set_meta("factory_launch", {
					"mode": "boss" if fight else "valley",
					"low": ledger.settings.low_graphics,
					"reduced": bool(ledger.settings.get("reduce_motion", false)),
					"volume": float(ledger.settings.get("volume", 0.75)),
					"sensitivity": float(ledger.settings.get("sensitivity", 1.0)),
					"confetti": 0,
					"save_dir": campaign.root,
					"journey": journey,
					"campaign_return": true,
				})
				Card.go(get_tree(),Card.FACTORY,Card.FIGHT if fight else Card.WORKS)
		"title":
			if pages.warned_retired():
				_reload_title()
				return
			var acknowledged := pages.warned_exit("title")
			checkpoint()
			if dirty:
				if acknowledged:
					_reload_title()
				else:
					pages.warn_exit("title")
				return
			started = false
			set_mode("title")
		"back":
			sound.play_ui(&"ui_back")
			if mode == "settings":
				if dirty:
					checkpoint()
				set_mode("pause")
			else:
				set_mode("play")
		_:
			_menu_action(id,value)

func _ability_hint(key: Key, text: String) -> void:
	# A repeated Q must never replace a discovery, door, or perfect-clear payoff.
	if key != KEY_Q or (notice_time <= 0.0 and ledger.fields[ledger.room].left > 0):
		message(text)

func _annihilator_floor_aim(max_dist := 14.0) -> Vector3:
	var local := floor_aim()
	if local.is_finite():
		var field = ledger.fields[ledger.room]
		var y: float = PaperView.FLOOR_HEIGHT + field.surface_height(local, ledger.loose_exclusion())
		return Vector3(local.x, y, local.y)
	var direction: Vector3 = -camera.global_basis.z
	if direction.y >= -0.04:
		return Vector3.INF
	var origin := camera.global_position
	var t := origin.y / -direction.y
	if t <= 0.1 or t > max_dist:
		return Vector3.INF
	var hit := origin + direction * t
	return Vector3(hit.x, PaperView.FLOOR_HEIGHT, hit.z)

func _cast_plugin_skill_hotel(key: Key, id: String) -> void:
	var kit := journey.kit
	var tier := kit.level(id)
	var refusal := SkillCast.refusal(kit, id, ledger.bag_full())
	if not refusal.is_empty():
		_ability_hint(key, refusal)
		return
	var mechanic := SkillRegistry.mechanic(id)
	if mechanic == "swarm":
		_deploy_swarm_hotel(key, id, tier)
		return
	var radius := kit.skill_radius(id)
	var power := kit.skill_power(id)
	var space := kit.capacity() - kit.count
	var held_value := kit.pending()
	var gate_before := ledger.gate_open()
	var field = ledger.fields[ledger.room]
	var result := {}
	if mechanic == "chain":
		if not SkillRegistry.behavior_has(id, "execute_hotel"):
			_ability_hint(key, "%s   ·   Unavailable" % SkillRegistry.display_name(id))
			return
		var aim_world := _annihilator_floor_aim(maxf(14.0, radius + 5.0))
		if not aim_world.is_finite():
			_ability_hint(key, "Aim at paper")
			return
		var raw = SkillRegistry.behavior_script(id).call("execute_hotel",
				field, aim_world, tier, power, space, ledger, camera.global_position)
		result = raw if raw is Dictionary else {}
	elif mechanic == "corridor":
		if not SkillRegistry.behavior_has(id, "execute_hotel"):
			_ability_hint(key, "%s   ·   Unavailable" % SkillRegistry.display_name(id))
			return
		var fwd := Vector3(-camera.global_basis.z.x, 0.0, -camera.global_basis.z.z)
		if fwd.length_squared() < 0.0001:
			_ability_hint(key, "Aim down a lane")
			return
		fwd = fwd.normalized()
		var start_pos := Vector3(ledger.position.x, PaperView.FLOOR_HEIGHT, ledger.position.z) + fwd * 1.5
		var raw = SkillRegistry.behavior_script(id).call("execute_hotel",
				field, start_pos, fwd, tier, power, space, ledger, camera.global_position)
		result = raw if raw is Dictionary else {}
		if not result.has("hit") or not (result.hit is Vector3) or not result.hit.is_finite():
			result["hit"] = start_pos
	else:
		var aim_world := _annihilator_floor_aim(maxf(14.0, radius + 5.0))
		if not aim_world.is_finite():
			_ability_hint(key, "Aim at paper")
			return
		result = AnnihilatorBehavior.execute_hotel(
			field, aim_world, power, space, radius, ledger, camera.global_position)
	if not bool(result.get("ok", false)):
		_ability_hint(key, SkillCast.miss(result))
		return
	kit.belt.activate_skill(id)
	journey.commit_main_pickup()
	var ids: PackedInt32Array = result.get("ids", PackedInt32Array())
	var taken := int(result.get("taken", ids.size()))
	paper.picked(ids, flat(ledger.position), {}, ledger.level("vacuum") > 0)
	update_signs()
	pages.show_cast(taken, kit.pending() - held_value, id)
	SkillCast.present(self, id, tier, result, radius, _skill_bag_origin_hotel(), _calm_effects(), sound, pages.receipt, camera)
	message(SkillCast.receipt(id, tier, result))
	_after_plugin_pickup_hotel(field, gate_before)
	if ledger.bag_full():
		sound.play_effect("full")
	_save_beside()
	draw_ui()

func _calm_effects() -> bool:
	return bool(ledger.settings.low_graphics) or bool(ledger.settings.get("reduce_motion", false))

func _skill_bag_origin_hotel() -> Vector3:
	return tool_animation.intake.global_position if tool_animation and tool_animation.intake else (camera.global_position + Vector3(0.0, -0.35, 0.0))

## Relic, gate, remote and clear payoffs shared by every plug-in pickup.
func _after_plugin_pickup_hotel(field, gate_before: bool) -> void:
	_dry_seconds = 0.0
	if ledger.room == 1 and not ledger.relic and field.remaining(field.relic_begin, field.pile_begin) <= 7:
		ledger.relic = true
		journey.earn("skate")
		venue.relic_display.show()
		message("Disco Skate   ·   +10% speed, +15 bag")
		_award_discovery(&"skate")
		cleaner_voice.queue_line(&"skate", 0.45)
	if not gate_before and ledger.gate_open():
		message("The After Hours is open!")
		sound.play_door(&"door_latch", flat(ledger.position).distance_to(venue.door()))
		update_signs()
	if ledger.room == 1 and not ledger.remote and field.remaining(field.remote_begin, field.relic_begin) <= 7:
		find_remote()
	_pay_finds()
	var bonus := ledger.reward_clear()
	if bonus:
		message("Room clear   ·   +%s   ·   %s open" % [Metal.money(bonus), journey.title(ledger.room + 1)])
		capture_photo(ledger.room, "after")
		update_signs()
		if ledger.room == 1 and not bench:
			cleaner_voice.queue_line(&"ending", 1.0)

## Typhoon Servitors: drones roam the current room for several seconds and
## pulse every 0.36 s, each pulse a separate, bag-checked pickup.
func _deploy_swarm_hotel(key: Key, id: String, tier: int) -> void:
	var kit := journey.kit
	var room := ledger.room
	var field = ledger.fields[room]
	if field.left <= 0:
		_ability_hint(key, "Room clear")
		return
	if not (SkillRegistry.behavior_has(id, "pulse_hotel") and SkillRegistry.behavior_has(id, "find_swarm_targets_hotel")):
		_ability_hint(key, "%s   ·   Unavailable" % SkillRegistry.display_name(id))
		return
	var beh := SkillRegistry.behavior_script(id)
	var fwd := Vector3(-camera.global_basis.z.x, 0.0, -camera.global_basis.z.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var spawn_pos := Vector3(ledger.position.x, PaperView.FLOOR_HEIGHT, ledger.position.z) + fwd * 4.2
	var target_finder := func(count: int) -> Array:
		if not is_inside_tree() or journey == null or ledger.room != room:
			return []
		var found = beh.call("find_swarm_targets_hotel", ledger.fields[room], camera.global_position, count, 60.0, ledger)
		return found if found is Array else []
	var pulse_cb := func(point: Vector3) -> Dictionary:
		return _swarm_pulse_hotel(id, tier, room, beh, point)
	var bag_provider := func() -> Vector3:
		return _skill_bag_origin_hotel() if is_inside_tree() else Vector3.INF
	var can_advance := func() -> bool:
		return mode == "play" and not finds.current and finds.pending.is_empty()
	if not SkillCast.deploy(self, id, tier, kit.skill_radius(id), spawn_pos, _calm_effects(), sound,
			pulse_cb, target_finder, bag_provider, can_advance):
		_ability_hint(key, "%s   ·   Unavailable" % SkillRegistry.display_name(id))
		return
	kit.belt.activate_skill(id)
	message(SkillRegistry.swarm_caption(id, tier))
	dirty = true
	draw_ui()

## One drone pulse. Returns {taken, ids, stop}; stop ends the swarm early.
func _swarm_pulse_hotel(id: String, _tier: int, room: int, beh: Script, point: Vector3) -> Dictionary:
	var halt := {"taken": 0, "ids": PackedInt32Array(), "stop": true}
	if not is_inside_tree() or journey == null or bench or ledger.room != room:
		return halt
	if mode != "play" or finds.current or not finds.pending.is_empty() or ledger.unload_elapsed >= 0.0 or fan_time > 0.0:
		return {"taken": 0, "ids": PackedInt32Array(), "stop": false}
	var kit := journey.kit
	var field = ledger.fields[room]
	if field.left <= 0 or ledger.bag_full():
		return halt
	var held_value := kit.pending()
	var gate_before := ledger.gate_open()
	var raw = beh.call("pulse_hotel", field, point, kit.skill_power(id),
			kit.capacity() - kit.count, kit.skill_radius(id), ledger, camera.global_position)
	if not raw is Dictionary:
		return halt
	var ids: PackedInt32Array = raw.get("ids", PackedInt32Array())
	if ids.is_empty():
		return {"taken": 0, "ids": ids, "stop": false}
	journey.commit_main_pickup()
	paper.picked(ids, flat(ledger.position), {}, ledger.level("vacuum") > 0)
	update_signs()
	pages.show_cast(ids.size(), kit.pending() - held_value, id)
	_after_plugin_pickup_hotel(field, gate_before)
	var full := ledger.bag_full()
	if full:
		sound.play_effect("full")
		message(SkillCast.BAG_FULL)
	dirty = true
	draw_ui()
	return {"taken": ids.size(), "ids": ids, "stop": full or field.left <= 0}

func _use_ability(key: Key) -> void:
	if ledger.unload_elapsed >= 0 or fan_time>0.0:
		return
	var kit := journey.kit
	if key == KEY_F:
		if not kit.levels.find:
			message("Find Paper   ·   Available in Supplies")
		elif scan.scan_hotel(ledger.fields[ledger.room],dance_terrain(),ledger.settings.low_graphics,paper) == 0:
			message("No exposed paper left")
		else:
			sound.play_ui(&"ui_focus")
		return
	var slot_idx := 0 if key == KEY_Q else (1 if key == KEY_C else 2)
	var belt := kit.belt
	var id := belt.equipped_id(slot_idx)
	if id.is_empty():
		id = "shock" if key==KEY_Q else ("overdrive" if key==KEY_C else "magnet")
	if SkillRegistry.is_plugin(id):
		_cast_plugin_skill_hotel(key, id)
		return
	if not kit.level(id):
		_ability_hint(key, "%s   ·   Unlock in Supplies" % kit.LABELS[id])
		return
	if id != "shock" and journey.intake_blocked():
		_ability_hint(key, SkillCast.BAG_FULL)
		return
	if not belt.ready(id):
		var state := belt.slot(id)
		_ability_hint(key, SkillCast.resting(kit.LABELS[id], state))
		return
	if id != "shock":
		if belt.activate(id):
			sound.machine_cue(StringName(id),kit.level(id))
			_save_beside()
		return
	if ledger.bag_full():
		_ability_hint(key, SkillCast.BAG_FULL)
		return
	var aim := floor_aim()
	if not aim.is_finite():
		_ability_hint(key, "Aim at paper")
		return
	var before := kit.count
	ledger.shock_active = true
	collect(aim)
	ledger.shock_active = false
	if kit.count == before:
		_ability_hint(key, "Aim at paper")

func _inspect_wall() -> bool:
	if not wall:
		return false
	var id := wall.inspect_target(camera)
	if id.is_empty():
		return false
	var entry := wall.inspect(id)
	if not entry.earned:
		message(entry.detail)
		return true
	if id in ["skate","remote"]:
		_inspect(StringName(id),true)
	else:
		var model := wall.inspection_model(id)
		if model:
			ui.hide()
			sound.set_vacuum_intent(false)
			if not walkthrough and DisplayServer.get_name()!="headless":
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			finds.reduced_motion = ledger.settings.get("reduce_motion", false)
			finds.service_part(model,entry.title,entry.benefit,entry.detail,0.0,false,true)
	return true
