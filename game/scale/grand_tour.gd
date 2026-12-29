extends Node3D
const OneTask = preload("res://game/campaign/one_task.gd")
const LookMotion = preload("res://game/look_motion.gd")
const Controls = preload("res://game/controls.gd")
const Options = preload("res://game/options.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
const MaterialPull = preload("res://game/scale/material_pull.gd")
const PaperResponse = preload("res://game/scale/paper_response.gd")
const PaperHint = preload("res://ui/paper_hint.gd")
const View = preload("res://game/scale/view.gd")
const Rooms = preload("res://game/scale/rooms.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const ThemeKit = preload("res://ui/ui_theme.gd")
const Tool = preload("res://game/tool_animation.gd")
const TourAudioDirector = preload("res://game/scale/tour_audio_director.gd")
const Sounds = TourAudioDirector.Sounds
const Music = preload("res://game/room_music.gd")
const Cleaner = preload("res://game/cleaner_voice.gd")
const BENEFITS := [["+25% base power", "+50% base total"], ["Wider sweeps", "Reach two metres farther"], ["Double capacity", "Unload automatically"]]
const ABILITIES := ["Hold to sweep", "Sprint with Shift", "RMB wide sweep · Up to +40% with Flow", "Right click for a vortex", "RMB to harvest  ·  WASD to steer", "RMB to surge  ·  WASD to steer", "RMB to stoke  ·  Build Flow", "RMB for a tidal sweep", "RMB to sprint  ·  WASD to steer"]
const Prestige = preload("res://game/scale/prestige_hint.gd")
const Gate = preload("res://game/scale/tour_gate.gd")
const SkillPaths = preload("res://game/scale/skill_paths.gd")
var gate: Gate
const Service = preload("res://game/scale/service_passage.gd")
var service: Service
## Mapped Orbital and Tidal rooms play their three games in the hall, so the
## side annex has no sign or entrance and the relic is awarded on the spot.
var annex_retired := false
var _annex_done := 0
const VenueArcade = preload("res://game/scale/activities/venue_arcade.gd")
var arcade: VenueArcade
const Beacon = preload("res://game/scale/service_beacon.gd")
var service_beacon: Beacon
const Gallery = preload("res://game/scale/incident_gallery.gd")
const GalleryFoley = preload("res://game/scale/gallery_foley.gd")
var gallery_foley: GalleryFoley
var gallery: Gallery
var gallery_bonus := false
const GardenPass = preload("res://game/scale/garden_pass.gd")
var garden_pass: GardenPass
const PortDispatch = preload("res://game/scale/port_dispatch.gd")
var port_dispatch: PortDispatch
var _donated_seen := 0

## Mapped Ocean Terminal sells at the cleanup station only. The east hatch
## stays as the Mail Ship's donation desk and the west selling chute is gone.
class DonationDesk extends "res://game/scale/port_dispatch.gd":
	func setup(low := false) -> void:
		super.setup(low)
		var west := get_node("WestDispatch")
		remove_child(west)
		west.free()
		for label: Label3D in get_node("EastDispatch").find_children("*","Label3D",false,false):
			label.text = "MAIL SHIP"

	func endpoint(eye: Vector3) -> int:
		return 1 if super.endpoint(eye) == 1 else -1

	func closest(_eye: Vector3) -> int:
		return 1

const ArenaShow = preload("res://game/scale/arena_show.gd")
var arena_show: ArenaShow
const Updraft = preload("res://game/scale/updraft.gd")
var updraft: Updraft
const OrbitalClock = preload("res://game/scale/orbital_clock.gd")
var orbital_clock: OrbitalClock
const Deliveries = preload("res://game/scale/deliveries/director.gd")
var deliveries: Deliveries
# The low-tide walk of the Tidal Observatory. Null in every other hall.
const TidalCrossing = preload("res://game/scale/maps/tidal/crossing.gd")
var tidal_crossing: TidalCrossing
const AuroraShow = preload("res://game/scale/aurora_show.gd")
var aurora_show: AuroraShow
const Forge := preload("res://game/scale/forge.gd")
const ForgeShow := preload("res://game/scale/forge_show.gd")
const FoundryBays := preload("res://game/scale/foundry_bays.gd")
const SealArc := preload("res://game/scale/seal_arc.gd")
const GARDEN_READY := "Glasshouse Express   ·   Q charged"
const GARDEN_FOUND := "Glasshouse Express   ·   Garden pass found"
const CHARGE_HINT := "Keep sweeping to charge"
const SUNFIRE_EARNED := "Sunfire earned   ·   B to gild Q"
const KEY_FORGED := "Night Key forged   ·   G to view"
const KEY_INSPECTED := "Night Key   ·   Three seals united"
var seal_arc: SealArc
var foundry_bays: FoundryBays
var night_key_hint := false
var _temper_cast := false
var _sunfire_pending := false
var forge: Forge
var forge_show: ForgeShow
const Polar = preload("res://game/scale/polar_expedition.gd")
var polar: Polar
var mount := Node3D.new()
const Organ = preload("res://game/scale/organ_surprise.gd")
var organ: Organ
var tour := Tour.new()
var field: Field
var material_pull: MaterialPull
var paper_response: PaperResponse
var paper_hint: PaperHint
var view: View
var room: Rooms
const Station := preload("res://game/scale/service_station.gd")
var station: Station
const LostKey := preload("res://game/scale/lost_key.gd")
var lost_key: LostKey
var _pending_key_upgrade := {}
var shopping := false
var dock_paid := false
# -1 is the cleanup station. A chute sale must finish at its original end.
var _unload_chute := -1
var eye := Camera3D.new()
const Ride = preload("res://game/scale/ride_collector.gd")
const ParkedCollector = preload("res://game/scale/collector_exterior.gd")
var parked_collector: ParkedCollector
const Cockpit = preload("res://game/scale/collector_cockpit.gd")
var ride := Ride.new()
var cab: Cockpit
var _audio := TourAudioDirector.new()
var collector_audio := _audio.collector_audio
var sound := _audio.sound
var encore := _audio.encore
var score_fx := _audio.score_fx
var arena_chime := _audio.arena_chime
var volume := 0.75
var charge := 0:
	get:
		return journey.kit.belt.charge if journey else charge
	set(value):
		if journey:
			journey.kit.belt.charge = clampi(value,0,journey.kit.belt.max_charge())
		else:
			charge = value
var pulse_time := 0.0
## VenueLink and checkpoint code use these live player and queue properties.
const Narration = TourAudioDirector.Narration
const ARRIVAL_LINES = TourAudioDirector.ARRIVAL_LINES
var cleaner := _audio.cleaner
var commentator := _audio.commentator
var story := _audio.story
var music: Music:
	get: return _audio.music
	set(value): _audio.music = value
var intro_dirty: bool:
	get: return _audio.intro_dirty
	set(value): _audio.intro_dirty = value
var _intro_waiting: bool:
	get: return _audio._intro_waiting
	set(value): _audio._intro_waiting = value
var _arrival_line: StringName:
	get: return _audio._arrival_line
	set(value): _audio._arrival_line = value
var _games_seen: int:
	get: return _audio._games_seen
	set(value): _audio._games_seen = value
const ShiftHud = preload("res://ui/hud.gd")
const Art = preload("res://ui/ui_art.gd")
const BoostArt = preload("res://game/scale/boost_art.gd")
const BoostFx = preload("res://ui/boost_fx_overlay.gd")
var boost_fx: BoostFx
var _move_ratio := 0.0
var finds := preload("res://game/discoveries.gd").new()
var hud := ShiftHud.new()
var skill_reveal := preload("res://game/scale/skill_reveal.gd").new()
var upgrades := BoostArt.new()
var badges: Array[TextureRect] = []
var chain := 0
var tide_phase := 0.0
var grace := 0.0
var hud_key := ""
var last_brush := Vector4.INF
var meters: Array[ProgressBar] = []
var burst_label: Label
var reticle := Label.new()
var aim_socket := ColorRect.new()
var aim_indicator := MeshInstance3D.new()
var locator := preload("res://game/scale/scrap_locator.gd").new()
var fall_speed := 0.0
var pull_radius := 0.0
var tool: Tool
var overlay := Control.new()
var low := false
var sensitivity := 1.0
var playing := false
var ready_to_save := false
var _closing := false
var dirty := false
var save_failed := false
var autosave := 0.0
var tap_button := 0
# Only a Shockwave key press during suction can arm Aurora Relay. Polling can
# cancel a missed release, never manufacture a press on focus regain.
var afterglow_age := -1.0
var cooldown := 0.0
var sweeping_last_tick := false
var transfer_boost := 0.0:
	get:
		return journey.kit.transfer_left if journey else transfer_boost
var transfer_armed := false:
	get:
		return journey.kit.transfer_armed if journey else transfer_armed
var boost := 0.0
const GALLERY_FLOOR := "Gallery   ·   Sweep on the Ballroom floor"
var notice := ""
var notice_time := 0.0
var confirming := false
var menu_at_exit := false
var origin_path := "user://grand-tour-v1"
var automated := false
var express_playtest := false
const Feats = preload("res://game/scale/feats.gd")
var feats := Feats.new()
var feat_queue: int = 0
var tower_layout := true
var iris := preload("res://game/scale/pulse_iris.gd").new()
var void_ring := preload("res://game/scale/void_intake.gd").new()
var void_synth := _audio.void_synth
var express_started := false

# The connected profile owns a single wallet, tool and charge across all rooms.
# Standalone verification scenes retain their independent legacy checkpoints.
const ShiftCounts = preload("res://ui/shift_counts.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Passage = preload("res://game/campaign/tour_doors.gd")
const JourneyPages = preload("res://ui/journey_overlay.gd")
const Finder = preload("res://game/campaign/paper_scan.gd")
const Hunt = preload("res://game/campaign/portrait_hunt.gd")
const Voices = preload("res://game/campaign/gallery_voice.gd")
const Press = preload("res://game/campaign/winter_press.gd")
const MailFoley = preload("res://game/campaign/mail_foley.gd")
const Ferry = preload("res://game/campaign/mail_ship.gd")
const Cast = preload("res://game/campaign/shock_pull.gd")
const SkillRegistry = preload("res://game/campaign/skill_registry.gd")
const Cleaning = preload("res://game/campaign/cleaning_passives.gd")
const Flash = preload("res://game/campaign/cleaning_flash.gd")
const SkillCast = preload("res://game/campaign/skills/skill_cast.gd")
const AnnihilatorBehavior = preload("res://game/campaign/skills/annihilator_behavior.gd")
const Link = preload("res://game/campaign/venue_link.gd")
const Card = preload("res://ui/room_card.gd")
const Mould = preload("res://game/scale/maps/mould.gd")
const Sailing = preload("res://game/scale/maps/ocean/sailing.gd")
var journey: Journey
var doors: Passage
var pages: JourneyPages
var scan: Finder
var hunt: Hunt
var voices: Voices:
	get: return _audio.voices
	set(value): _audio.voices = value
var press: Press
var ship: Ferry
## The Ocean Terminal's liner and what its harbour games clear.
var sailing: Sailing
var cast := Cast.new()
var link: Link

func _ready() -> void:
	add_child(finds)
	finds.closed.connect(_finish_inspection)
	get_tree().auto_accept_quit = false
	if not automated:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--save-dir="):
				origin_path = arg.trim_prefix("--save-dir=").path_join("grand-tour-v1")
	var from_campaign := get_tree().has_meta("campaign_tour_path")
	if from_campaign:
		if not automated:
			origin_path = get_tree().get_meta("campaign_tour_path")
		get_tree().remove_meta("campaign_tour_path")
	var settings: Dictionary = get_tree().get_meta("tour_settings", {})
	if get_tree().has_meta("journey_session"):
		journey = get_tree().get_meta("journey_session")
		get_tree().remove_meta("journey_session")
		tour = journey.tour
		origin_path = journey.profile.tour_path
		settings = journey.hotel.settings
	Controls.install(get_tree())
	Options.apply(get_tree(), settings)
	low = settings.get("low_graphics",false)
	sensitivity = settings.get("sensitivity",1.0)
	Card.hold(self)
	get_viewport().msaa_3d = Viewport.MSAA_2X if low else Viewport.MSAA_4X
	volume = settings.get("volume",0.75)
	await Card.beat("host",true)
	if journey and journey.collection:
		await Card.casts(get_tree(), journey.kit.belt.equipped_ids())
	_audio.setup(self, journey, settings, _on_story_line)
	await Card.beat("sound")
	add_child(iris)
	eye.add_child(void_ring)
	add_child(eye)
	# Keep the .031–.039 cyan annulus at the real hit, including pulls
	# assisted off the sightline. A graphite keyline on each edge keeps the
	# core readable against bright scraps. Its outer radius projects to
	# 19.5 px at 720p/77°, inside the Foundry pin's 20 px clear zone.
	var ring := PlaneMesh.new()
	ring.size = Vector2(0.096,0.096)
	var cyan := ShaderMaterial.new()
	cyan.shader = preload("res://game/scale/aim_ring.gdshader")
	cyan.render_priority = 4
	aim_indicator.mesh = ring
	aim_indicator.material_override = cyan
	aim_indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_indicator.hide()
	add_child(aim_indicator)
	Options.eye(eye)
	eye.near = 0.018
	var anchor := Node3D.new()
	# Near-field rig keeps the same projected silhouette at the wall clearance.
	eye.add_child(mount)
	mount.scale = Vector3.ONE * 0.23
	mount.add_child(anchor)
	# Both tools inherit the same near-field scale and fixture stow.
	var grip := preload("res://assets/props/crew-pickup.glb").instantiate() as Node3D if journey else Node3D.new()
	mount.add_child(grip)
	var vac := preload("res://assets/props/lobby-vac-equipped.glb").instantiate() as Node3D
	anchor.add_child(vac)
	vac.position = Vector3(0.45,-0.64,-1.04)
	vac.rotation = Vector3(-0.13,0.35,-0.10)
	vac.scale = Vector3.ONE * 0.74
	vac.add_child(preload("res://assets/props/vacuum-grip.glb").instantiate())
	tool = Tool.new(grip,anchor,vac.transform * (vac.get_node("Nozzle") as Node3D).position,vac)
	await Card.beat("tool")
	add_child(upgrades)
	upgrades.setup(vac)
	await Card.beat("fittings")
	_build_ui()
	await Card.beat("hud")
	if journey:
		hud.bind_boosts(journey.boosts)
		boost_fx = BoostFx.new()
		hud.add_child(boost_fx)
		hud.move_child(boost_fx, 0)
		journey.boosts.boost_started.connect(_on_boost_started)
		link = Link.new()
		add_child(link)
		pages = JourneyPages.new()
		add_child(pages)
		pages.setup(journey,hud,link.action)
		pages.menu_cue.connect(sound.play_ui)
		preload("res://ui/skill_point_notice.gd").install(pages, func() -> bool:
			return playing and ready_to_save and not save_failed and not finds.current \
				and finds.pending.is_empty() and not (arcade and arcade.active()))
		await Card.beat("pages")
		scan = Finder.new()
		add_child(scan)
		_audio.attach_gallery(self, settings)
		link.setup(self,journey)
		# The new pages lay themselves out in the next picture. Let that be one of its own.
		await Card.beat("pages",true)
		_open_stage()
		return
	if get_tree().get_meta("express_playtest",false):
		get_tree().remove_meta("express_playtest")
		express_playtest = true
		origin_path = ""
		_start_express(true,false)
		return
	var hotel: Dictionary = get_tree().get_meta("hotel_fittings",{})
	if get_tree().has_meta("hotel_fittings"):
		get_tree().remove_meta("hotel_fittings")
	if not tour.restore(origin_path):
		_error("Both tour checkpoints are unreadable. Your files are preserved.")
		return
	var fitted := tour.inherit_hotel(hotel)
	_load_stage()
	# A silent arrival with no purchased fittings must also resume here.
	if ready_to_save and (fitted or (from_campaign and tour.generation == 0)):
		dirty = fitted
		intro_dirty = true
		if _checkpoint() and fitted:
			_message("Hotel upgrades fitted   ·   B at the station")

func _start_express(clear_platform: bool, play := true) -> void:
	# This session has no backing files. Neither a reset nor an exit can save it.
	tour = Tour.new()
	tour.stage = 8
	tour.rank = 5
	tour.skills = [2,1,2]
	tour.medals = 255
	tour.elite = [3,3,2]
	tour.motor = 4
	dirty = false
	_load_stage(clear_platform)
	if play and ready_to_save:
		_resume()

## Behind the card the hall is built in steps, and nothing in it runs meanwhile.
func _open_stage() -> void:
	await _load_stage()
	Card.loaded(self)

func _load_stage(clear_platform := false) -> void:
	_clear_passives()
	locator.clear()
	afterglow_age = -1.0
	collector_audio.pause()
	skill_reveal.dismiss()
	parked_collector = null
	ride = Ride.new()
	if cab:
		cab.hide()
	mount.show()
	feats.reset()
	iris.hide()
	feat_queue = 0
	_sunfire_pending = false
	ready_to_save = false
	if view:
		view.release()
		view = null
	if room:
		room.free()
	room = Rooms.new()
	await Card.beat("old room")
	field = Field.new()
	material_pull = null
	paper_response = null
	if paper_hint:
		paper_hint.clear()
	Mould.hold()
	Card.models(tour.stage+Plan.Identity.HOTEL_COUNT)
	# An existing checkpoint owns its ID spans and relief, even before the first pickup.
	var checkpoint := tour.saved_field
	var loaded: bool
	if express_playtest:
		loaded = field.setup(tour.total(),tour.seed_value(),checkpoint)
	else:
		# A second of pure calculation. It runs beside the moving card.
		var piles := field
		var result := [false]
		var connected: bool = journey!=null and journey.collection
		await Card.aside(func() -> void: result[0] = piles.setup_hall(tour.stage,tour.laps,checkpoint,tower_layout,connected))
		loaded = result[0]
	if not loaded or field.live_count != tour.total() - tour.removed:
		Mould.let_go()
	if not loaded and field.access and not field.access.valid:
		_error("Paper could not be placed on open floor. Your checkpoint is preserved.")
		return
	if not loaded or field.live_count != tour.total() - tour.removed:
		_error("The saved pile does not match the contract. Your checkpoint is preserved.")
		return
	await Card.beat("field")
	var quiet_map: bool = journey!=null and journey.hotel.settings.get("reduce_motion",false)==true
	# Built outside the tree, beside the card, and hung in whole.
	var hall := room
	var pile := field
	await Card.aside(func() -> void: hall.build(tour.stage,low,pile.floor_area,quiet_map))
	await Card.beat("walls")
	add_child(room)
	await Card.beat("build")
	var mapped := journey != null and room.floor_area != null and room.floor_area.hall == tour.stage
	service = null
	arcade = null
	service_beacon = null
	gallery_foley = null
	gallery = null
	gallery_bonus = false
	garden_pass = null
	port_dispatch = null
	sailing = null
	annex_retired = false
	_annex_done = 0
	arena_show = null
	updraft = null
	orbital_clock = null
	deliveries = null
	tidal_crossing = null
	aurora_show = null
	seal_arc = null
	foundry_bays = null
	night_key_hint = false
	forge = null
	forge_show = null
	polar = null
	mount.position.y = 0.0
	organ = null
	if tour.stage == 0:
		organ = Organ.new()
		room.get_node("NorthGallery").add_child(organ)
		organ.setup(low)
		await Card.beat("organ",true)
		gallery = Gallery.new()
		room.add_child(gallery)
		await Card.beat("frames",true)
		gallery_foley = GalleryFoley.new()
		gallery.add_child(gallery_foley)
	elif tour.stage == 1:
		garden_pass = GardenPass.new()
		room.add_child(garden_pass)
		garden_pass.setup(tour.saved_field.get("garden_pass",false) == true, low)
	elif tour.stage == 2:
		port_dispatch = DonationDesk.new() if mapped else PortDispatch.new()
		_donated_seen = journey.donated if journey else 0
		room.add_child(port_dispatch)
		port_dispatch.setup(low)
	elif tour.stage == 3:
		arena_show = ArenaShow.new()
		room.add_child(arena_show)
		var still_lights: bool = low or (journey != null and journey.hotel.settings.get("reduce_motion",false) == true)
		arena_show.setup(room,tour.saved_field.get("arena_show",false) == true,still_lights)
	await Card.beat("parts")
	_audio.configure_hall(room, tour.stage, volume, low, arena_show == null or arena_show.discovered)
	last_brush = Vector4.INF
	_scrap_wait = 0.0
	_scraps_called = false
	if not journey:
		charge = 0
	pulse_time = 0.0
	await Card.beat("audio")
	if journey and journey.collection and VenueArcade.available(journey.current):
		arcade = VenueArcade.new()
		room.add_child(arcade)
		arcade.setup(self,journey.current,checkpoint)
	await Card.beat("arcade")
	if not express_playtest and Service.ROOMS.has(tour.stage):
		service = Service.new()
		room.add_child(service)
		# Never turn a missing optional activity into legacy paper rewards.
		service.setup(tour.stage,checkpoint,journey!=null and journey.collection)
		annex_retired = mapped and arcade != null and service.instruments and tour.stage in [4,7]
		if annex_retired:
			_annex_done = service.completed()
		else:
			service_beacon = Beacon.new()
			room.add_child(service_beacon)
			service_beacon.setup(tour.stage,service.title,low,"E" if journey else "G")
			service_beacon.set_claimed(service.claimed)
			if mapped and arcade and tour.stage == 8 and service.completed() < 3:
				# The three games are in the station. Board only once the
				# Conductor's Cam is waiting in the observation car.
				service_beacon.hide()
			if arcade and service.instruments:
				await Card.beat("service",true)
				service.game_names = arcade.NAMES[tour.stage+2]
				await Card.aside(service.furnish.bind(low))
				await Card.beat("carriage",true)
				service.prepare(low)
	await Card.beat("service")
	if gallery:
		gallery.restore(int(checkpoint.get("gallery_mask",0)))
		gallery_bonus = gallery.inspected == 7 and checkpoint.get("gallery_bonus",false) and field.live_count > 0
		if gallery_bonus and not journey:
			charge = _charge_cost()
	await Card.beat("gallery")
	if journey:
		doors = Passage.new()
		room.add_child(doors)
		doors.setup(tour.stage,low,journey)
		if gallery:
			await Card.beat("passage",true)
			hunt = Hunt.new()
			await Card.aside(hunt.mould)
			await Card.beat("frames",true)
			room.add_child(hunt)
			if not hunt.setup(field,gallery,checkpoint):
				_error("Gallery data could not be opened. The checkpoint is preserved.")
				return
			voices.load_placed(hunt.placed)
			hunt.placement.connect(link.placement)
		if garden_pass:
			await Card.beat("glasshouse",true)
			press = Press.new()
			room.add_child(press)
			if not press.setup(field,low,checkpoint.get("press",{}),journey.collection,true):
				_error("The garden could not be restored. The checkpoint is preserved.")
				return
			while press.works and not press.works.rest.is_empty():
				await Card.beat("press",true)
				press.works.rest.pop_front().call()
		if port_dispatch:
			await Card.beat("passage",true)
			ship = Ferry.new()
			room.add_child(ship)
			ship.setup(low)
			ship.restore(journey.donated)
			await Card.beat("ship",true)
			MailFoley.new().attach(self)
			if mapped:
				await Card.beat("horn",true)
				sailing = Sailing.new()
				room.add_child(sailing)
				sailing.setup(self,low,_calm_effects())
				ship.paper_burst.connect(sailing.greet)
	await Card.beat("doors",tour.stage in [4,6])
	if tour.stage == 4:
		orbital_clock = OrbitalClock.new()
		await Card.aside(orbital_clock.setup.bind(field,low),true)
		room.add_child(orbital_clock)
		if service:
			orbital_clock.link(field,service.claimed)
	elif tour.stage == 5:
		aurora_show = AuroraShow.new()
		room.add_child(aurora_show)
		aurora_show.setup(tour.removed,low)
		if field.towers:
			aurora_show.curtain.position.y = 2.5
		if journey and journey.collection:
			if Card.live:
				# The first use of each of the finale's four shaders takes a turn.
				const Finale = AuroraShow.Farewell
				for shader: Shader in [Finale.LIGHT,Finale.HAZE,Finale.WASH,Finale.WAY]:
					await Card.beat("curtain")
					shader.get_rid()
			aurora_show.prepare_finale(self,_calm_effects())
		polar = Polar.new()
		room.add_child(polar)
		polar.setup(low)
	elif tour.stage == 6:
		var plates := Forge.new()
		plates.setup(field)
		if plates.available_mask == 7:
			forge = plates
			forge_show = ForgeShow.new()
			forge_show.covered = func() -> bool: return ready_to_save and not playing
			# Finish all three seals before the pins start following the camera.
			await Card.aside(forge_show.setup.bind(field,Forge.SITES,forge.mask,low,forge),true)
			room.add_child(forge_show)
			# Only the separate earned playtest has this marker. The mask is
			# recovered from the saved field, including during a shutter lift.
			if not origin_path.is_empty() and FileAccess.file_exists(origin_path.path_join("foundry-bays.opt-in")):
				foundry_bays = FoundryBays.new()
				room.add_child(foundry_bays)
				foundry_bays.setup(forge.mask,low)
				seal_arc = SealArc.new()
				room.add_child(seal_arc)
				seal_arc.setup(low)
				_advance_bays(0.0)
				forge_show.step(0.0)
	await Card.beat("stage")
	station = Station.new()
	room.add_child(station)
	station.build(field.furnished,tour.stage)
	if field.furnished:
		lost_key = LostKey.new()
		room.add_child(lost_key)
		lost_key.setup(tour.stage,field,station,0 if _key_grants_upgrade() else _key_tip())
	if express_playtest and clear_platform:
		# Keep sweepable side banks beside a wide view of the moving train.
		for c in field.cell_count:
			if absf(field.cell_center(c).x) < 7.5:
				field.live_count -= field.remaining[c]
				field.remaining[c] = 0
		tour.removed = tour.total() - field.live_count
	await Card.beat("station")
	view = View.new()
	var paper := view
	var scenario := get_world_3d().scenario
	var venue_id := tour.stage+Plan.Identity.HOTEL_COUNT if journey and journey.collection else -1
	await Card.aside(func() -> void:
		if venue_id>=0:
			pile.paint_finishes(venue_id)
		paper.setup(pile,scenario,low))
	if pile.finishes:
		material_pull = MaterialPull.new(pile,journey.kit)
		if not paper_hint:
			paper_hint = PaperHint.new()
			hud.add_child(paper_hint)
		paper_response = PaperResponse.new()
		room.add_child(paper_response)
		paper_response.setup(eye,low)
	await Card.beat("view")
	if tour.stage == 7:
		await Card.beat("sea",true)
	if field.waves:
		var show_script: Script = Deliveries.Show.HALLS.get(tour.stage)
		if show_script and show_script.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "survey"):
			await Card.aside(func() -> void: pile.set_meta(&"survey",show_script.survey(pile)))
		deliveries = Deliveries.new()
		room.add_child(deliveries)
		await deliveries.setup(self,low,_calm_effects() if journey else low)
	if annex_retired and tour.stage == 7:
		await Card.beat("tide",true)
		tidal_crossing = TidalCrossing.new()
		room.add_child(tidal_crossing)
		tidal_crossing.setup(self,low,_calm_effects(),checkpoint.get("tide_chest",false) == true)
		tidal_crossing.hang_signs(doors.forward.destination)
	if field.towers and tour.stage < 5:
		updraft = Updraft.new()
		room.add_child(updraft)
		updraft.setup(view)
	await Card.beat("deliveries")
	for deck in encore.paving:
		view.bind_deck(deck)
	if hunt:
		hunt.attach(self)
	await Card.beat("decks",true)
	eye.position = Vector3(0,1.64,2 if clear_platform else 8)
	fall_speed = 0.0
	aim_indicator.hide()
	# Frame the north windows on first arrival. No scripted camera movement.
	# In the Terminal a little higher, or the aim would sit on the sorter's name.
	eye.rotation = Vector3(0.105 if tour.stage == 7 and tour.removed == 0 else -0.08 if tour.stage == 2 else -0.06 if tour.stage == 3 else -0.12,0,0)
	if journey:
		var entry := doors.arrival(journey.previous)
		entry.y = 1.64 + field.footing(Vector2(entry.x,entry.z))
		eye.position = entry
		eye.rotation.y = doors.arrival_yaw(journey.previous)
		if press:
			press.tick(0,eye.position)
	eye.current = true
	await Card.beat("entry",true)
	# The card looks round all six ways once the collector is in place.
	if _collector_hall():
		var heading := PI*0.5 if tour.stage == Plan.AURORA else 0.0
		if ride.setup(Plan.park(tour.stage),heading,_ride_space) or ride.setup(Vector2(0,8),0,_ride_space):
			await _sync_parked()
	await Card.beat("ride")
	_audio.enter_room(tour, int(arcade._mask) if arcade else 0, express_playtest)
	await Card.beat("voice",true)
	ready_to_save = true
	hud.reset_room_feedback()
	chain = 0
	tide_phase = 0.0
	grace = 0
	_refresh_kit()
	Mould.let_go()
	cooldown = 0
	sweeping_last_tick = false
	transfer_boost = 0.0
	transfer_armed = false
	boost = 0
	notice_time = 0
	if express_playtest:
		_menu()
		return
	await Card.beat("kit",true)
	if journey:
		link.arrive()
		Card.beat("arrive")
		return
	gate = Gate.new()
	room.add_child(gate)
	gate.setup("Last stop" if tour.stage == Tour.LAST else Tour.NAMES[tour.stage + 1],tour.stage == Tour.LAST,tour.stage == 6)
	gate.refresh(tour.removed >= tour.quota(),tour.full_clear_only())
	_resume()
	if gallery and gallery.inspected != 7 and (field.lost_key or gallery.inspected):
		_message("G   ·   Resume the east gallery case" if gallery.inspected else "Guest 101   ·   G for east gallery")
	elif gallery_bonus:
		_message("Case closed   ·   Q ready")
	else:
		_message("Hold left mouse to vacuum" if tour.stage == 0 and tour.removed == 0 else ABILITIES[tour.machine()])
	_update_hud()

func _start_introduction() -> void:
	_audio.start_introduction(tour)

func _at_gate() -> bool:
	if doors:
		return doors.facing(eye) != null
	return not express_playtest and is_instance_valid(gate) and gate.near(eye.position)

func _gate_hint(normal: String) -> String:
	if journey:
		return normal
	if express_playtest:
		return normal
	var ready := tour.removed >= tour.quota()
	gate.refresh(ready,tour.full_clear_only())
	if _at_gate():
		if ready:
			return "E   Final stop" if tour.stage == Tour.LAST else "E   Enter " + Tour.NAMES[tour.stage+1]
		return "Door locked   ·   %s to go" % short_count(tour.quota()-tour.removed)
	if ready and tour.bin < tour.capacity():
		var delta_gate := gate.position - eye.position
		var local := eye.basis.inverse() * delta_gate
		var way := "Ahead" if absf(local.x) < -local.z*0.4 else ("Behind" if absf(local.x) < local.z*0.4 else ("Left" if local.x < 0 else "Right"))
		return "Exit   ·   %s   ·   %d m" % [way,roundi(Vector2(delta_gate.x,delta_gate.z).length())]
	return normal

func _try_gate() -> bool:
	if not _at_gate():
		return false
	if tour.removed >= tour.quota() and tour.skills[2] == 2 and tour.bin:
		_unload(true)
	if tour.removed < tour.quota():
		sound.play_door(&"door_locked",1)
		_message("Sweep %s more for the door" % num(tour.quota()-tour.removed))
	else:
		_menu(true)
	return true

func _exit_tree() -> void:
	if pages and pages.bar and pages.bar.belt.passive_fired.is_connected(_on_passive_fired):
		pages.bar.belt.passive_fired.disconnect(_on_passive_fired)
	_finish_autosave()
	afterglow_age = -1.0
	if view:
		view.release()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		afterglow_age = -1.0
		if arcade and arcade.active() and not automated:
			arcade.leave()
			_menu()
			return
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and not Card.busy():
		if not _closing and _accept_window_close():
			shutdown()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and playing and not automated:
		_menu()

func shutdown() -> void:
	if _closing:
		return
	_closing = true
	playing = false
	var tree := get_tree()
	if journey:
		journey.audio.shutdown()
	for player_type in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for player in find_children("*",player_type,true,false):
			player.stop()
	process_mode = Node.PROCESS_MODE_DISABLED
	Card.rest(tree)
	await Sounds.drain(tree)
	tree.quit()

func _accept_window_close() -> bool:
	if arcade and arcade.active():
		arcade.leave()
	if journey and pages.warned_retired():
		return true
	var acknowledged: bool = journey and pages.warned_exit("quit")
	# Timers and stamina can change without a pickup. Like pause, save
	# the live connected floor even when the field has remained clean.
	if journey and ready_to_save and (playing or finds.current != null):
		dirty = true
	# Closing the window dismisses an outstanding offer just like OK.
	if finds.current and not _pending_key_upgrade.is_empty():
		finds.current.dismiss()
	if _checkpoint() or acknowledged:
		return true
	# The inspection draws above Pause. Expose the failure and the
	# deliberate discard warning before permitting a second close.
	if journey and finds.current:
		finds.current.dismiss()
	_menu()
	if journey and save_failed:
		pages.warn_exit("quit")
	return false

func _room_snapshot() -> Dictionary:
	var data := field.snapshot()
	# Until OK, a saved floor must still have a claimable key. The next
	# checkpoint publishes the key, its wall slot and the fitting together.
	if not _pending_key_upgrade.is_empty():
		data.lost_key = false
	if arcade:
		arcade.save_to(data)
	if service:
		service.save_to(data)
	if gallery and gallery.inspected:
		data.gallery_mask = gallery.inspected
		data.gallery_bonus = gallery_bonus
	if hunt:
		data.merge(hunt.snapshot(),true)
	if press:
		data.press = press.snapshot()
	if garden_pass and garden_pass.discovered:
		data.garden_pass = true
	if arena_show and arena_show.discovered:
		data.arena_show = true
	if tidal_crossing and tidal_crossing.taken:
		data.tide_chest = true
	return data

func _tick_autosave(delta: float) -> void:
	# Start the save interval at the first unsaved pickup, even after a
	# long walk. Further pickups leave the timer running until _checkpoint.
	if dirty:
		autosave += delta
		if autosave >= 15.0 - 0.000001:
			_save_during_play()

func _finish_autosave() -> bool:
	if journey and not journey.finish_autosave():
		dirty = true
		save_failed = true
		autosave = 0.0
		return false
	return true

func _save_during_play() -> void:
	if not journey or not journey.collection or automated or not playing or save_failed:
		_checkpoint()
		return
	if not ready_to_save or not dirty:
		return
	if journey.autosaving():
		# Several drone pulses can cross milestones in a single frame.
		# Coalesce them into a fresh snapshot as soon as this one lands.
		autosave = 15.0
		return
	autosave = 0.0
	if journey.checkpoint(_room_snapshot(), true):
		dirty = false
		intro_dirty = false
	else:
		save_failed = true

## A sale, a prize or a cast must not stop the picture for the disk.
## One that comes while the last is still being written waits for its own.
func save_beside() -> void:
	dirty = true
	if journey and journey.autosaving():
		_checkpoint()
	else:
		_save_during_play()

# Activity entry holds input and waits for the writer before starting
# the game. Purchases, travel and all other callers remain synchronous.
func _checkpoint(background := false) -> bool:
	if not _finish_autosave():
		return false
	if express_playtest:
		dirty = false
		autosave = 0.0
		return true
	if ready_to_save and (dirty or intro_dirty):
		# Retry at the next scheduled interval or immediately on pause.
		autosave = 0.0
		# An introduction alone must not materialize an untouched pile.
		if journey:
			save_failed = not journey.checkpoint(_room_snapshot(), background)
		else:
			save_failed = not tour.save(_room_snapshot() if dirty else tour.saved_field)
		if save_failed:
			return false
		dirty = false
		intro_dirty = false
	return true

func _button(parent: Control, title: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 46
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.theme_type_variation = "DarkPrimaryButton" if primary else "GhostButton"
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _label(parent: Control, title: String, style: String) -> Label:
	var l := Label.new()
	l.text = Controls.say(title)
	l.theme_type_variation = style
	parent.add_child(l)
	return l

func _vacuum_owned() -> bool:
	return not journey or journey.kit.level("vacuum")>0

func _refresh_kit() -> void:
	# Only the successful Supplies transition from hand to vacuum earns a line.
	if journey and shopping and tool.hand.visible and _vacuum_owned() and _audio.has_method("on_upgrade_bought"):
		_audio.call("on_upgrade_bought")
	tool.vacuum.visible = _vacuum_owned()
	tool.hand.visible = not tool.vacuum.visible
	iris.mat.set_shader_parameter("tempered",tour.tempered())
	view.shock_tier = tour.upgrade_level("shock")
	view.set_luck(journey.kit.level("luck") if journey else 0)
	view.pulse_interval = tour.sweep_interval()
	if material_pull:
		material_pull.kit = journey.kit
	upgrades.configure(tour.machine(),tour.motor,tour.skills,_riptide_powered(),low)
	upgrades.star_finish(journey!=null and journey.has_star_finish())
	sound.configure_tour_engine(tour.machine(),tour.motor)
	void_ring.configure(tour.machine()==8 and tour.motor>=3)
	# A connected motor travels with the player. Legacy rank and stage
	# alone cannot distinguish a Nautilus from a Night Piston.
	void_synth.equip(void_ring.active,volume)
	if service:
		if tour.stage==7 and tour.machine()==7 and not journey:
			service.reward = "Tide radius +0.8 m"
		elif tour.stage==8:
			service.reward = "Suction +50%"
	badges[0].texture = BoostArt.icon(tour.machine())
	badges[1].texture = BoostArt.motor_icon(tour.motor)
	badges[2].texture = BoostArt.skill_icon(tour.skills.find(tour.skills.max()))
	badges[2].modulate = Color.WHITE if tour.rank else Color(0.45,0.45,0.45)
	hud_key = ""

func _badge(parent: Control, texture: Texture2D, side := 54) -> void:
	var badge := TextureRect.new()
	badge.texture = texture
	badge.custom_minimum_size = Vector2(side,side)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(badge)

func _equipment(parent: Control, rank: int, detail: String) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation",14)
	parent.add_child(bar)
	_badge(bar,BoostArt.icon(rank),62)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(stack)
	_label(stack,"Void Vacuum" if rank==8 and void_ring.active else Tour.TITLES[rank],"CardTitle")
	_label(stack,detail,"Muted")
	if rank == tour.machine():
		_badge(bar,BoostArt.motor_icon(tour.motor))
		_label(bar,"Motor %d/4" % tour.motor,"CardTitle")

func _skills(parent: Control, can_choose: bool) -> void:
	var heads := HBoxContainer.new()
	heads.add_theme_constant_override("separation",10)
	parent.add_child(heads)
	for i in 3:
		var heading := HBoxContainer.new()
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heading.alignment = BoxContainer.ALIGNMENT_CENTER
		heads.add_child(heading)
		_badge(heading,BoostArt.skill_icon(i),36)
		_label(heading,"%s  %d/2" % [Tour.BRANCHES[i],tour.skills[i]],"CardTitle")
	var paths := SkillPaths.new()
	parent.add_child(paths)
	paths.setup(tour.skills,can_choose)
	if can_choose:
		var choices := HBoxContainer.new()
		choices.add_theme_constant_override("separation",10)
		parent.add_child(choices)
		for i in 3:
			var tier: int = tour.skills[i]
			var branch := _button(choices,BENEFITS[i][tier] if tier<2 else "Mastered",_confirm.bind(i))
			branch.add_theme_font_size_override("font_size",16)
			branch.disabled = tier == 2

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var theme := ThemeKit.build()
	for node: Control in [hud,overlay]:
		layer.add_child(node)
		node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		node.theme = theme
	hud.add_child(skill_reveal)
	skill_reveal.attach(hud.toasts)
	for i in 3:
		var key: String = ShiftHud.RELICS[i][0]
		hud.relic_slots[key].icon.hide()
		var badge := TextureRect.new()
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		(hud.relic_panel as Art.Plate).place(badge, ShiftHud.WELLS[i].grow(-0.009))
		badges.append(badge)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation",6)
	var shelf := hud.lane_panel.get_parent()
	shelf.add_child(strip)
	shelf.move_child(strip,1)
	strip.alignment = BoxContainer.ALIGNMENT_END
	for title in ["FLOW","BURST"]:
		var label := _label(strip,title,"HudLabel")
		if title == "BURST":
			burst_label = label
			label.custom_minimum_size.x = 54
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.add_theme_font_size_override("font_size",12)
		label.add_theme_color_override("font_outline_color",Color("101821"))
		label.add_theme_constant_override("outline_size",5)
		var meter := ProgressBar.new()
		meter.show_percentage = false
		meter.custom_minimum_size = Vector2(64,8)
		meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for layer_name in ["background","fill"]:
			var bar := StyleBoxFlat.new()
			bar.set_corner_radius_all(3)
			bar.bg_color = Color("16202a") if layer_name=="background" else (ThemeKit.AMBER if title=="FLOW" else ThemeKit.TEAL_LIGHT)
			meter.add_theme_stylebox_override(layer_name,bar)
		strip.add_child(meter)
		meters.append(meter)
	hud.bag_value.add_theme_font_size_override("font_size", 14)
	hud.cleaned_value.add_theme_font_size_override("font_size", 14)
	hud.add_child(reticle)
	hud.add_child(locator)
	reticle.set_anchors_preset(Control.PRESET_CENTER)
	# Beside the aim point: the sweep ring slides up and down below it.
	reticle.offset_left = 34
	reticle.offset_right = 314
	reticle.offset_top = -17
	reticle.offset_bottom = 17
	reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	reticle.theme_type_variation = "CardTitle"
	reticle.add_theme_constant_override("outline_size",6)
	reticle.add_theme_color_override("font_outline_color",ThemeKit.GRAPHITE_DEEP)
	# The white pip is the aim point even when the cab has no sweep
	# ring. Keep its original 6 px face and add a two-pixel backing.
	var socket := aim_socket
	socket.name = "AimSocket"
	socket.mouse_filter = Control.MOUSE_FILTER_IGNORE
	socket.color = Color("081821")
	hud.add_child(socket)
	socket.set_anchors_preset(Control.PRESET_CENTER)
	socket.offset_left = -5
	socket.offset_top = -5
	socket.offset_right = 5
	socket.offset_bottom = 5
	var dot := ColorRect.new()
	dot.name = "AimPip"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	socket.add_child(dot)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.offset_left = -3
	dot.offset_top = -3
	dot.offset_right = 3
	dot.offset_bottom = 3

func _panel(allow_speech := false, report := false) -> VBoxContainer:
	_finish_sale_sound()
	locator.clear()
	skill_reveal.dismiss()
	shopping = false
	_reset_suction_input()
	playing = false
	_audio.pause(allow_speech, report, gallery_foley, organ)
	hud.hide()
	overlay.show()
	if not automated:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for c in overlay.get_children():
		overlay.remove_child(c)
		c.queue_free()
	var shade := ColorRect.new()
	shade.color = Color(0.02,0.05,0.08,0.43)
	overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var plate := PanelContainer.new()
	plate.theme_type_variation = "Dialog"
	plate.custom_minimum_size.x = 902
	center.add_child(plate)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation",12)
	plate.add_child(v)
	return v

func _error(reason: String) -> void:
	var v := _panel()
	_label(v,reason,"Body")
	if express_playtest:
		Controls.focus(_button(v,"Exit playtest",get_tree().quit))
		return
	Controls.focus(_button(v,"Return to title",_leave))

func _achievements() -> void:
	confirming = true
	var v := _panel()
	_label(v,"GRAND TOUR    /    FIELD NOTES","Eyebrow")
	_label(v,"Achievements","Heading")
	for i in Feats.NAMES.size():
		var status := "Earned" if tour.feats & (1<<i) else "Open"
		_label(v,"%s    ·    %s" % [Feats.NAMES[i],status],"CardTitle")
		_label(v,Feats.DESCRIPTIONS[i],"Body")
	Controls.focus(_button(v,"Back",_return_to_menu,true))

func _mastery() -> void:
	var v := _panel()
	confirming = true
	_label(v,"MASTER WORKSHOP    /    %d %s AVAILABLE" % [tour.stars(),"POINT" if tour.stars()==1 else "POINTS"],"Eyebrow")
	_label(v,"Perfect clears","Heading")
	_label(v,"Clear every scrap in a room to earn one permanent point. Each room pays once.","Body")
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation",14)
	v.add_child(columns)
	for i in 3:
		var stack := VBoxContainer.new()
		stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stack.add_theme_constant_override("separation",6)
		columns.add_child(stack)
		var title := HBoxContainer.new()
		stack.add_child(title)
		_badge(title,BoostArt.icon([1,3,5][i]),48)
		_label(title,Tour.ELITE[i],"CardTitle")
		for j in 3:
			var earned: bool = tour.elite[i]>j
			var tag := _label(stack,("✓   " if earned else "%02d   " % (j+1))+Tour.TRAITS[i][j],"CardTitle")
			if earned:
				tag.add_theme_color_override("font_color",ThemeKit.TEAL_LIGHT)
			var detail := _label(stack,Tour.EFFECTS[i][j],"Muted")
			detail.add_theme_font_size_override("font_size",15)
		var tier: int = tour.elite[i]
		var upgrade := _button(stack,"Learn "+Tour.TRAITS[i][tier] if tier<3 else "Complete",_learn.bind(i))
		upgrade.add_theme_font_size_override("font_size",16)
		upgrade.disabled = tier>=3 or tour.stars()<=0
	_label(v,"Perfect rooms    " + medal_text(),"Body")
	Controls.focus(_button(v,"Back",_return_to_menu))

func _learn(i: int) -> void:
	if not _checkpoint():
		_menu()
		return
	var next := Tour.new()
	if not next.restore(origin_path) or not next.specialize(i) or not next.save(_room_snapshot()):
		_message("Could not save mastery")
		_menu()
		return
	tour = next
	_refresh_kit()
	_mastery()
	encore.hit(2)

func _return_to_menu() -> void:
	_menu(menu_at_exit)

func _menu(at_door := false) -> void:
	if journey:
		link.page("pause")
		return
	menu_at_exit = at_door
	confirming = false
	var v := _panel()
	var ok := _checkpoint()
	if express_playtest:
		_label(v,"PLAYTEST    /    PROGRESS IS TEMPORARY","Eyebrow")
		_label(v,"Midnight Express","Heading")
		_label(v,"WASD to move   ·   Left mouse to vacuum   ·   Right mouse to sprint   ·   Esc to pause","Body")
		Controls.focus(_button(v,"Resume" if express_started else "Watch the train",_resume,true))
		if express_started:
			_button(v,"Reset with a clear view of the train",_start_express.bind(true))
		_button(v,"Start with 100 million scraps",_start_express.bind(false))
		_button(v,"Exit playtest",get_tree().quit)
		return
	_label(v,"GRAND TOUR     /     CONTRACT  %02d  OF  09      ·      PRESTIGE  %d / 5" % [tour.stage+1,tour.rank],"Eyebrow")
	_label(v,Tour.NAMES[tour.stage],"Heading")
	var goal := "Clear every scrap" if tour.full_clear_only() else "Reach 70% to advance"
	if tour.removed >= tour.quota():
		goal = "Perfect clear" if tour.removed == tour.total() else "Next room unlocked"
	_label(v,"%s of %s collected    ·    %s" % [num(tour.removed),num(tour.total()),goal],"Body")
	_equipment(v,tour.machine(),"$%s   ·   Bag %s / %s   ·   %s per pulse" % [num(tour.cash),num(tour.bin),num(tour.capacity()),num(tour.power())])
	if not ok:
		_label(v,"Save failed. Retry before leaving.","Body")
	var row := HBoxContainer.new()
	v.add_child(row)
	var start := _button(row,"Resume",_resume,true)
	_button(row,"Mastery   ·   %d" % tour.stars(),_mastery)
	_button(row,"Achievements",_achievements)
	_button(row,"Title",_leave)
	if at_door and _at_gate() and tour.removed >= tour.quota():
		# An Aurora catch-up clear can show both the new-lap button and the
		# complete prestige tree. Keep that combination inside 720p.
		v.add_theme_constant_override("separation",6)
		if tour.stage == Tour.LAST:
			_label(v,"Midnight Express clear   ·   End of the line","Heading")
			_label(v,"Perfect rooms   ·   " + medal_text(),"Body")
		else:
			if tour.can_prestige():
				_label(v,"PRESTIGE    /    " + Tour.TITLES[_next_machine()].to_upper() + "   +   ONE PERMANENT SKILL","Eyebrow")
				_label(v,"Take a skill below. Start with $0, an empty bag and Motor 0/4.","Body")
				_skills(v,true)
			elif tour.rank < 5:
				_label(v,Prestige.objective(tour,num),"CardTitle")
			if tour.bin > 0:
				_button(v,"Return to station   ·   Unload for ordinary travel" if tour.can_prestige() else "Return to station   ·   Unload before leaving",_face_station)
			else:
				_button(v,Prestige.entry(tour,num),_confirm.bind(-1))
		if tour.full_clear_only():
			_button(v,"New tour   ·   Keep permanent skills and medals",_confirm.bind(-2))
	else:
		if tour.removed >= tour.quota():
			_label(v,"Walk to the lit doors and press E to leave.","Body")
		else:
			_label(v,"Hold left mouse to sweep   ·   Q clears a wide circle   ·   F finds the nearest scrap","Body")
		if tour.rank < 5:
			_label(v,Prestige.objective(tour,num),"Eyebrow")
		else:
			_label(v,"PERMANENT SKILLS","Eyebrow")
		_skills(v,false)
	Controls.focus(start)

func medal_text() -> String:
	var result := ""
	for i in Tour.TOTALS.size():
		result += "  %02d" % (i+1) if tour.medals & (1<<i) else "  —"
	return result

func _next_machine() -> int:
	return tour.stage + 1 if tour.rank == 4 and tour.stage >= 5 else tour.rank + 1

func _face_station() -> void:
	_resume()
	eye.look_at(station.slot)
	_message("E  Unload at the station before leaving" if tour.bin else "B  Open the shop at the station")

# Run the actual branch transition on a detached loadout. Never copy the save
# path or field, and keep mutable fitting and skill data out of the live run.
func _preview_promotion(i: int) -> Tour:
	var preview := Tour.new()
	preview.stage = tour.stage
	preview.removed = tour.removed
	preview.skills = tour.skills.duplicate()
	preview.elite = tour.elite.duplicate()
	preview.upgrades = tour.upgrades.duplicate()
	preview.rank = tour.rank
	preview.motor = tour.motor
	return preview if preview.advance(i) else null

func _confirm(i: int) -> void:
	if i == -1 and tour.bin > 0:
		_face_station()
		return
	if not _at_gate() or tour.removed < tour.quota():
		return
	confirming = true
	var v := _panel()
	if i == -2:
		_label(v,"NEW TOUR     /     FRESH PILES","Eyebrow")
		_label(v,"Return to Sunrise Ballroom?","Heading")
		_label(v,"Keep medals and skills. Reset cash, motor and bag contents.","Body")
		if tour.rank == 5 and tour.skills.min() < 2:
			var branch := tour.skills.find(1)
			_label(v,"Mastery unlock   ·   " + Tour.PERKS[branch][1],"CardTitle")
		_button(v,"Start a new tour",_advance.bind(i),true)
		Controls.focus(_button(v,"Back",_return_to_menu))
		return
	_label(v,"LEAVE THIS ROOM     /     PROGRESS IS FINAL","Eyebrow")
	_label(v,Tour.NAMES[tour.stage+1],"Heading")
	if i < 0 and tour.rank == 5 and tour.stage >= 5:
		_equipment(v,tour.stage+1,ABILITIES[tour.stage+1])
		_label(v,Prestige.travel(tour,num),"Body")
	elif i >= 0:
		var preview := _preview_promotion(i)
		if preview == null:
			_return_to_menu()
			return
		_equipment(v,preview.machine(),ABILITIES[preview.machine()])
		_label(v,Tour.BRANCHES[i] + "   ·   " + Tour.PERKS[i][tour.skills[i]] + "   ·   " + BENEFITS[i][tour.skills[i]],"CardTitle")
		_label(v,"Per pull   %s → %s      ·      Radius   %.2f → %.2f m" % [num(tour.power()),num(preview.power()),tour.radius(),preview.radius()],"Body")
		_label(v,"Bag   %s → %s      ·      Next motor   $%s" % [num(tour.capacity()),num(preview.capacity()),num(preview.cost())],"Body")
		_label(v,Prestige.reset_cost(tour,num),"Body")
		for id in tour.upgrades:
			var price := tour.upgrade_cost(id)
			if price > 0 and price <= tour.cash + tour.pending_cash():
				_button(v,"Return to station   ·   Buy permanent upgrades",_face_station)
				break
	else:
		_label(v,Prestige.travel(tour,num),"Body")
	if i < 0 and tour.removed < tour.total():
		_label(v,"Leave %s scraps behind. Permanent skills and medals stay." % num(tour.total()-tour.removed),"Body")
	_button(v,"Confirm prestige" if i >= 0 else "Continue",_advance.bind(i),true)
	Controls.focus(_button(v,"Back",_return_to_menu))

func _advance(i: int) -> void:
	if not _at_gate() or (i == -1 and tour.bin > 0):
		return
	if not _checkpoint():
		_menu()
		return
	var next := Tour.new()
	if not next.restore(origin_path) or not (next.new_lap() if i == -2 else next.advance(i)) or not next.save({}):
		_error("Could not commit the transfer. The current shift is preserved.")
		return
	tour = next
	_load_stage()
	sound.play_door(&"door_open",1)
	if i >= 0 and playing and ready_to_save:
		# Only a successful, persisted promotion earns a mark. Ordinary
		# travel and the encore lap retain their existing rebuild cue.
		var tier := int(tour.skills[i])
		skill_reveal.award(i,tier,BENEFITS[i][tier-1],tour.claim_ticket.stamped())
		sound.play_upgrade(2 + tier)
	elif i < 0:
		encore.hit(2)

func _resume() -> void:
	if pages:
		pages.close()
		pages.watch_passives(_on_passive_fired)
		_sync_stowed()
	shopping = false
	express_started = express_playtest
	overlay.hide()
	hud.show()
	playing = true
	if not automated and LookMotion.can_capture():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_audio.resume()
	if _vacuum_owned() and (not journey or not link.equipped):
		tool.equip_vacuum()
		if link:
			link.equipped = true

func _leave() -> void:
	if not _checkpoint():
		_menu()
		return
	sound.stop_all()
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")

static func num(n: int) -> String:
	return ThemeKit.count(n)

func _message(s: String) -> void:
	notice = s
	notice_time = ThemeKit.notice_seconds(s)

func _input(event: InputEvent) -> void:
	if arcade and arcade.active():
		arcade.handle(event)
		get_viewport().set_input_as_handled()
		return
	if afterglow_age >= 0.0 and event is InputEventKey and event.keycode == _shock_key() and not event.pressed:
		afterglow_age = -1.0
	if (journey or afterglow_age >= 0.0) and event is InputEventMouseButton and not event.pressed \
			and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT] and not _suction_down(event.button_index):
		afterglow_age = -1.0
		if journey:
			sweeping_last_tick = false
	if finds.current:
		return
	if playing and event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		_audio.skip_narration()
		return
	if automated or not ready_to_save:
		return
	if playing and arcade and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and (_inside_service() or not aim_indicator.visible) and arcade.reading() and arcade.try_enter():
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E and _at_works_door():
			_enter_confetti_works()
			get_viewport().set_input_as_handled()
			return
		if link and link.key(event.keycode):
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE or (shopping and event.keycode == KEY_B):
			if shopping:
				_resume()
			elif playing:
				_menu()
			elif confirming:
				_return_to_menu()
			else:
				_resume()
			get_viewport().set_input_as_handled()
			return
		if not playing:
			return
		if _collector_hall() and not _inside_service() and not _on_ice():
			if event.keycode == KEY_V:
				_toggle_ride()
				return
			if ride.mounted:
				if event.keycode == KEY_Q:
					_discharge()
				elif event.keycode == KEY_E and _near_station():
					_unload()
				elif event.keycode in [KEY_G,KEY_B,KEY_I,KEY_E,KEY_F,KEY_R]:
					_message("V  Step off" if ride.step_off_point().is_finite() else "Brake where there is room to step off")
				return
		if _inside_service():
			_service_action(event.keycode)
			return
		if _on_ice():
			match event.keycode:
				KEY_E:
					if polar.collect(eye.position):
						void_synth.wind()
						iris.fire(eye,polar.ORIGIN+Vector3(polar.WEATHER.x,1.55,polar.WEATHER.y),low,true)
						_message("Polar wind stored   ·   R to find the gate")
					elif polar.at_door(eye.position):
						_polar_crossing()
					else:
						polar.guide(eye,polar.charged or polar.seconds > 0.0)
				KEY_G:
					_polar_crossing()
				KEY_R, KEY_B:
					polar.guide(eye,true)
				KEY_F:
					polar.guide(eye,polar.charged or polar.seconds > 0.0)
			return
		if event.keycode == KEY_I:
			if field.furnished and field.lost_key:
				_inspect_key(true)
			elif _room101_available():
				if lost_key.show_clue(field):
					_message("Room 101   ·   Dig under the gold spark")
				else:
					_message("Room 101   ·   Walk over the key")
			elif annex_retired and service.claimed:
				_inspect_service(true)
			else:
				_message("No finds yet · Sweep for a lost room key")
			return
		if _in_gallery():
			if event.keycode == KEY_E:
				var exhibit := gallery.facing(eye)
				if exhibit >= 0:
					_inspect_portrait(exhibit)
				else:
					_guide_exit()
			elif event.keycode == KEY_G and gallery.inspected != 7:
				_guide_gallery()
			elif event.keycode in [KEY_R, KEY_F, KEY_B, KEY_Q, KEY_G]:
				_guide_exit()
			return
		match event.keycode:
			KEY_G:
				locator.clear()
				if gallery and gallery.inspected != 7 and (field.lost_key or gallery.inspected):
					_guide_gallery()
				elif polar:
					_polar_crossing()
				elif port_dispatch:
					_unload(false,true)
				elif service:
					_cross_service()
				elif forge:
					_guide_forge()
				else:
					_garden_crossing()
			KEY_Q:
				if _afterglow_available() and _suction_down() and tour.bin < tour.capacity():
					afterglow_age = 0.0
				_discharge()
			KEY_E:
				if not _try_gate():
					_unload()
			KEY_B:
				_workbench()
			KEY_R:
				locator.clear()
				if garden_pass:
					garden_pass.clear_guide()
				if port_dispatch:
					port_dispatch.clear_guide()
				eye.look_at(station.slot)
				_message("Cleanup station   ·   %.1f m" % _station_distance())
			KEY_F:
				if tour.bin >= tour.capacity():
					locator.clear()
					_message("%s   ·   R to find it" % SkillCast.BAG_FULL)
					return
				if garden_pass:
					garden_pass.clear_guide()
				if port_dispatch:
					port_dispatch.clear_guide()
				var target := field.nearest(eye.position)
				locator.focus(field,target,low)
				if target.is_finite():
					if Vector2(target.x-eye.position.x,target.z-eye.position.z).length() < 0.001:
						target.z -= 0.001
					eye.look_at(target)
					eye.rotation.z = 0
					_message("Nearest scrap   ·   %.1f m" % eye.position.distance_to(target))
				elif forge and field.live_count:
					_message("G   ·   Find the next seal")
	# Input can deliver both edges between two physics ticks. Preserve one
	# press for the next tick without queuing extra pulses during cooldown.
	if playing and not _on_ice() and event is InputEventMouseButton and event.pressed and _can_draw_paper():
		if event.button_index == MOUSE_BUTTON_LEFT or (event.button_index == MOUSE_BUTTON_RIGHT and _vacuum_owned() and tour.rank >= 2 and not ride.mounted):
			if hunt and _in_gallery():
				# The open tiled bays can be swept. Only the velvet gallery is quiet.
				# Don't displace a placement prompt or a message still being read.
				if field.live_count and notice_time <= 0.0 and hunt.prompt(eye).is_empty():
					_message(GALLERY_FLOOR)
				return
			tap_button = event.button_index
	if playing and not ride.mounted and event is InputEventMouseMotion:
		var turn := LookMotion.angles(event, sensitivity)
		eye.rotation.y -= turn.x
		eye.rotation.x = clampf(eye.rotation.x - turn.y,-1.56,1.4)

# Maintenance paper repairs a machine, never enters the salable bag.
func _can_draw_paper() -> bool:
	if _inside_service() and service.instruments:
		return false
	return (journey != null and _inside_service()) or (tour.bin < tour.capacity() and not _unloading())

## No skill works in the carriage. Its sockets would look ready there.
func _stow_skills() -> void:
	# No paper in the carriage either, so no bag.
	var games: bool = _inside_service() and service.instruments
	hud.bag_panel.visible = not games
	if games:
		pages.hud.relic_panel.hide()
		hud.gate_panel.visible = hud.gate_label.text != ""

func _inside_service() -> bool:
	return service != null and service.inside

func _service_dock() -> bool:
	if service_beacon and not service_beacon.visible:
		return false
	var reach := 3.2 if tour != null and tour.stage == 8 else 2.3
	# The Express has its sign beside the counter. E is written on it, so E works there.
	if tour != null and tour.stage == 8 and not annex_retired and service_beacon and service_beacon.facing(eye):
		var sign: Vector3 = service_beacon.aim_point()
		if Vector2(eye.position.x-sign.x,eye.position.z-sign.z).length() < 3.2:
			return true
	return not annex_retired and Vector2(eye.position.x,eye.position.z-8.0).length() < reach

## Retired annexes hand over the relic once the third in-room game is won.
## The record must hold all three wins before it can accept the claim.
func _award_annex_relic() -> void:
	if not annex_retired or not playing or save_failed:
		return
	var done := service.completed()
	if done != _annex_done:
		_annex_done = done
		if _riptide_powered():
			upgrades.configure(tour.machine(),tour.motor,tour.skills,true,low)
		elif not service.claimed and tour.pumps_ready(done):
			_message(_riptide_offer())
	if service.claimed or done != 3:
		return
	dirty = true
	if not _checkpoint() or not service.claim_direct():
		return
	if orbital_clock:
		orbital_clock.link(field,service.claimed)
		_message("Clock linked   ·   Aimed skills +1 m" if orbital_clock.awake else "Lens fitted   ·   Sweep the gold stars")
	else:
		_message(service.reward)
	dirty = true
	_checkpoint()
	_inspect_service(false)

# A donation also
# posts the gallery's baggage claim, which mail sales did there.
func _tend_donation_desk() -> void:
	if journey.donated > _donated_seen:
		_donated_seen = journey.donated
		if tour.claim_ticket.send(tour.stage):
			save_beside()
			_message(tour.claim_ticket.MAIL_SENT)

func _campaign_goal(goal: String) -> String:
	return "Enter "+Passage.WORKS_TITLE if goal == "Visit Last Stop" else goal

func _at_works_door() -> bool:
	if not playing or not journey or not journey.collection or not doors or link.changing:
		return false
	if ride.mounted or _inside_service() or _on_ice() or _in_gallery() or journey.unloading():
		return false
	return doors.facing(eye) == doors.forward and doors.target(doors.forward) == Journey.Identity.END \
			and doors.forward.unlocked

## Aurora's north door leads straight into the factory. The exit still records
## the finished route, and the factory reopens this campaign from its folder.
func _enter_confetti_works() -> void:
	dirty = true
	# The card moves while the save is written, as between two halls.
	var behind := Card.comes(get_tree())
	if journey.can_travel(Journey.Identity.END):
		if not journey.travel(Journey.Identity.END,_room_snapshot(),behind):
			_message("Could not save. The room is still open.")
			return
		dirty = false
	elif not _checkpoint(behind):
		_message("Unsaved   ·   Esc to retry")
		return
	link.changing = true
	ready_to_save = false
	sound.stop_all()
	var settings: Dictionary = journey.hotel.settings
	get_tree().set_meta("factory_launch", {
		"mode": "valley",
		"low": bool(settings.get("low_graphics",low)),
		"reduced": bool(settings.get("reduce_motion",false)),
		"volume": float(settings.get("volume",0.75)),
		"sensitivity": float(settings.get("sensitivity",1.0)),
		"cleaner_gain": float(settings.get("cleaner_gain",1.2)),
		"narrator_gain": float(settings.get("narrator_gain",1.5)),
		"subtitles": bool(settings.get("subtitles",true)),
		"confetti": 0,
		"save_dir": journey.profile.root,
		"journey": journey,
		"jets": _riptide_powered(),
		"campaign_return": true,
	})
	Card.go(get_tree(),Card.FACTORY,Card.WORKS,journey.travel_saved,link._stay_here)

func _on_story_line(id: StringName) -> void:
	_audio.on_story_line(id)

var _platform_heading := Basis()

func _cross_service() -> void:
	if annex_retired:
		return
	if service.instruments and not arcade and not service.inside:
		_message("Activity unavailable   ·   Hall stays open")
		return
	if not service.inside and not _service_dock():
		if journey:
			return
		if orbital_clock and orbital_clock.bearing < 0 and tour.bin < tour.capacity():
			var star := orbital_clock.live_star(field,eye.position)
			if star.is_finite():
				if Vector2(star.x-eye.position.x,star.z-eye.position.z).length_squared() < 0.000001:
					star.z -= 0.001
				eye.look_at(star)
				eye.rotation.z = 0
				_message("Sweep the gold stars to wind the clock")
				return
		eye.look_at(Vector3(0,1.4,8))
		eye.rotation.z = 0
		_message("Return to the entrance   ·   G to board")
		return
	view.animate(1.0,flight_target())
	_clear_passives()
	skill_reveal.dismiss()
	sound.set_vacuum_intent(false)
	iris.hide()
	_reset_suction_input()
	pulse_time = 0
	fall_speed = 0
	aim_indicator.hide()
	var heading := eye.basis
	if service.inside:
		service.leave(eye)
		# On later laps the same fitting re-engages when the lane opens.
		if _riptide_powered():
			upgrades.configure(tour.machine(),tour.motor,tour.skills,true,low)
		_sync_parked()
		service_beacon.show()
		if orbital_clock and service.claimed:
			_message("Clock linked   ·   Aimed skills +1 m" if orbital_clock.awake else "Lens fitted   ·   Sweep the gold stars")
		elif not service.claimed and tour.pumps_ready(service.completed()):
			if journey:
				var offer := _riptide_offer()
				_message("Riptide   ·   RMB reach %s m" % tour.riptide_metres() if tour.riptide else offer)
			else:
				_message("Riptide   ·   RMB reach +2 m" if tour.riptide else "B   ·   Riptide in Big Sweep")
		else:
			_message(service.reward if service.claimed else Tour.NAMES[tour.stage])
		save_beside()
	else:
		service_beacon.hide()
		if arcade and service.instruments:
			service.game_names = arcade.NAMES[tour.stage+2]
		service.enter(eye,low)
		# The greeting belongs to the hall. It does not follow into the carriage.
		_audio.leave_hall()
		# In the carriage the goal line and the bar say it, and a notice would cover the signs.
		if not (journey and service.instruments):
			_message(service.title+"   ·   "+_service_hint())
	_audio.board(service.inside and tour.stage == 8)
	# Inside, the carriage says where to look. On the way out the platform is as he left it.
	if journey:
		if service.inside:
			_platform_heading = heading
		elif _platform_heading != Basis():
			eye.basis = _platform_heading
	sound.play_door(&"door_open",1)
	hud_key = ""
	_update_hud()

func _service_hint() -> String:
	if not journey:
		return "F to track"
	if service.claimed:
		return service.reward
	if service.instruments and service.completed()<3:
		return "Three games for the "+service.prize
	return "Find "+service.prize if service.completed()==3 else service.clue

func _inspect_service(replay: bool) -> void:
	_begin_inspection()
	var detail: String
	match tour.stage:
		4:
			detail = "Aimed skills sweep a wider circle in the Pavilion." if orbital_clock.awake else "Clear the gold stars in the Pavilion to wake the clock."
		7:
			detail = "You sweep a wider path in the Observatory."
		8:
			detail = "Each pull picks up half as much paper again on the Express."
	detail = tour.claim_ticket.card(tour.stage,tour.machine(),detail)
	finds.service_part(service.prize_model(), service.prize, service.reward, detail, volume, _audio.speaking(), replay)

func _service_action(code: int) -> void:
	match code:
		KEY_I:
			if service.claimed:
				_inspect_service(true)
		KEY_G, KEY_R:
			_cross_service()
		KEY_E:
			if (service.facing_prize(eye) if journey else service.can_claim(eye.position)):
				service.collect()
				if orbital_clock:
					orbital_clock.link(field,service.claimed)
				save_beside()
				service_beacon.set_claimed(true)
				_inspect_service(false)
			elif service.local_point(eye.position).length()<1.8:
				_cross_service()
			elif not journey:
				service.guide(eye)
		KEY_B:
			_message("G to return   ·   B at the station")
		KEY_F:
			service.guide(eye)
		KEY_Q:
			_discharge()

func _maintenance_power() -> int:
	if not _vacuum_owned():
		return 1
	return 32 + tour.motor*8 + tour.upgrade_level("wide")*6

func _maintenance_hint() -> String:
	if service.completed()==3:
		return "Upgrade fitted" if service.claimed else "Passage open"
	if service.instruments:
		return "" # The counter above it says how many are won.
	if not journey.kit.level("shock"):
		return "Hold LMB to sweep   ·   No bag space needed"
	var cap := mini(_maintenance_power()*tour.shock_multiplier(),maxi(service.live[0],maxi(service.live[1],service.live[2])))
	return "Q   ·   Up to %d from one pile" % cap

func _service_pull(alt: bool, burst: bool) -> int:
	var site := service.target(eye,_brush_reach(alt))
	if site<0:
		return 0
	var amount := _maintenance_power()
	var strike := alt and not burst and (tour.machine()==8 if journey else tour.stage==8) and boost<=0
	if alt:
		amount *= 4 if strike else 2
	if burst:
		amount *= tour.shock_multiplier()
	var n := service.pull(site,amount)
	if n>0:
		if journey:
			journey.commit_service_pickup(service.live[0]+service.live[1]+service.live[2])
		if strike:
			boost = 0.5 if _has_cam() else 0.7
			upgrades.strike_piston(low)
		dirty = true
		_intake_pose(service.point(site))
		if journey and void_ring.active:
			void_ring.load_level = float(n)/amount
			void_synth.collect(n,amount)
		if _vacuum_owned():
			upgrades.take_load(n,amount)
			sound.vacuum_pickup(n,amount,alt,burst or strike,-1.0,strike)
		if journey:
			journey.kit.belt.record_pull(n,burst)
			if burst:
				# This cast was spent here. Mark it at the paused main-floor time.
				journey.pace().record_shock(n)
				pages.show_cast(n,0)
		elif not burst:
			charge = mini(_charge_cost()*(2 if tour.elite[2]>=2 else 1),charge+1)
		reticle.text = "+%d" % n
		if service.live[site]==0:
			save_beside()
			sound.play_effect("money")
			var opened := service.live.count(0)==3
			var result: String
			match tour.stage:
				4: result = "Bridge docked" if opened else "Lab online"
				7: result = "Impeller ready" if opened else ("Current lane open" if service.live.count(0)==2 else "Pump running")
				8: result = "Coach unlocked" if opened else "Luggage cleared"
			_message(result+"   ·   "+_service_hint())
	return n

func _on_ice() -> bool:
	return polar != null and polar.outside

func _polar_crossing() -> void:
	iris.hide()
	if not polar or ride.mounted:
		return
	if not polar.at_door(eye.position):
		if journey:
			return
		polar.guide(eye,true)
		_message("Walk to the beacon   ·   G to cross")
		return
	# Finish transient visual flights before shifting the camera across the horizon.
	view.animate(1.0,flight_target())
	_clear_passives()
	skill_reveal.dismiss()
	sound.set_vacuum_intent(false)
	_reset_suction_input()
	pulse_time = 0.0
	fall_speed = 0.0
	aim_indicator.hide()
	var heading := eye.basis
	if polar.outside:
		var stored := polar.charged
		polar.leave(eye,field.footing(Vector2(0,8)))
		if parked_collector:
			_sync_parked()
		_message("Polar wind   ·   +50% suction for 60s" if stored else "Aurora Grand Finale")
	else:
		_platform_heading = heading
		polar.enter(eye)
		if not journey: # The goal line leads there in the campaign.
			_message("Arctic shelf   ·   F to face the wind station")
	# On the way in the shelf turns him to the wind mast. On the way out the
	# terrace is as he left it.
	if journey and not polar.outside and _platform_heading != Basis():
		eye.basis = _platform_heading
	sound.play_door(&"door_open",1)
	_update_hud()

func _closest_arch() -> int:
	var p := Vector2(eye.position.x,eye.position.z)
	return 0 if p.distance_squared_to(GardenPass.STOPS[0]) < p.distance_squared_to(GardenPass.STOPS[1]) else 1

func _garden_crossing() -> void:
	if not garden_pass:
		return
	var side := garden_pass.endpoint(eye.position)
	if side < 0:
		if journey:
			return
		# G can reveal an entrance, but the ride still needs a second press
		# within reach. R always points directly at the original station.
		side = _closest_arch()
		var stop: Vector2 = GardenPass.STOPS[side]
		eye.look_at(Vector3(stop.x,1.88,stop.y))
		garden_pass.guide(side)
		# The plaque names the destination, not the platform. Only the
		# action bar should tell the player when G will actually board.
		var route := "To the station" if side == 0 else "To North Garden"
		_message(route if garden_pass.discovered else route+"   ·   First ride charges Q")
		_update_hud()
		return
	garden_pass.clear_guide()
	skill_reveal.dismiss()
	# The first ride can reset Shockwave before its last name has faded.
	_clear_passives()
	# Retire committed flights at the old nozzle before moving the camera.
	view.animate(1.0,flight_target())
	_reset_suction_input()
	var dest: Vector2 = GardenPass.LANDINGS[1-side]
	fall_speed = 0.0
	eye.position = Vector3(dest.x,1.64+field.footing(dest),dest.y)
	if not journey:
		eye.look_at(station.slot if side == 0 else Vector3(-4.0,0.6,-2.0))
	aim_indicator.hide()
	sound.play_door(&"door_open",1)
	if not garden_pass.discovered:
		garden_pass.discovered = true
		var granted := true
		if journey:
			# This still consumes the one crossing, but a full tank did not
			# receive any Q. Only announce a real charge or a reservation.
			var before := charge
			var belt := journey.kit.belt
			var resting := not belt.ready("shock")
			granted = belt.grant_garden() and (resting and belt.ready("shock") if belt.ring else (not journey.kit.level("shock") or charge>before))
		else:
			charge = mini(_charge_cost() * (2 if tour.elite[2] >= 2 else 1),charge+_charge_cost())
		encore.hit(1)
		hud._flash(badges[0])
		if not granted or journey and not journey.kit.level("shock"):
			_message(GARDEN_FOUND)
		else:
			_message("Glasshouse Express   ·   Shockwave ready" if journey and journey.kit.belt.ring else GARDEN_READY)
		save_beside()
	elif not journey:
		# The connected counter already labels its current action on arrival.
		_message("Station stop   ·   E to unload" if side == 0 and tour.bin else ("Station stop" if side == 0 else "North garden"))
	_update_hud()

func _charge_cost() -> int:
	if journey:
		return journey.kit.belt.charge_cost()
	return (16 if tour.elite[2] else 32) - tour.charge_discount()

func _seal_reach() -> float:
	if foundry_bays:
		return forge.count_lit()/3.0
	return 1.0 if forge and forge.mask==7 else 0.0

func _shot_context() -> Dictionary:
	return {"chain":chain, "wind":polar!=null and polar.seconds>0.0, "rollers":ride.mounted,
		"coach":service!=null and service.claimed and tour.stage==8, "seals":_seal_reach()}

func _shock_radius() -> float:
	var extra := _seal_reach()
	if journey:
		return journey.kit.shock_reach(extra)
	if service and service.claimed and tour.stage==4:
		extra += 1.0
	return (5.0 if tour.elite[2]>=3 else 3.6) + tour.shock_radius_bonus() + extra

func _station_distance() -> float:
	return Vector2(eye.position.x,eye.position.z).distance_to(Station.CENTER)

func _has_cam() -> bool:
	return journey.kit.items.has("cam") if journey else service != null and service.claimed and tour.stage == 8

func _near_station() -> bool:
	return Station.in_reach(Vector2(eye.position.x,eye.position.z))

func _workbench() -> void:
	if journey:
		link.page("shop")
		return
	if not _near_station():
		_message("R  Find the cleanup station")
		return
	var v := _panel(true)
	shopping = true
	preload("res://game/scale/tour_shop.gd").build(self,v)

func _riptide_powered() -> bool:
	return tour.riptide and service != null and tour.pumps_ready(service.completed())

func _fit_riptide() -> void:
	if not shopping or not _near_station() or not service or service.inside or not tour.fit_riptide(service.live):
		return
	upgrades.configure(7,tour.motor,tour.skills,true,low)
	dirty = true
	sound.play_upgrade(4)
	var saved := _checkpoint()
	_resume()
	if saved:
		_message("Riptide   ·   RMB reach +2 m")

func _buy_motor() -> void:
	_buy_upgrade("motor")

# Separate action from buying tier IV. A stale row, pending sale, or second
# click can never debit the wallet twice. Match workshop checkpoint policy.
func _fit_temper() -> void:
	if not shopping or not _near_station() or not tour.fit_temper():
		return
	_sunfire_pending = false
	iris.mat.set_shader_parameter("tempered",true)
	dirty = true
	sound.play_upgrade(4)
	var saved := _checkpoint()
	_resume()
	if saved:
		_message("Sunfire   ·   Gilded Q rings fitted")

func _buy_upgrade(id: String) -> void:
	if not shopping or not _near_station():
		return
	if not tour.buy_upgrade(id):
		sound.play_ui(&"shop_denied")
		return
	charge = mini(charge,_charge_cost() * (2 if tour.elite[2]>=2 else 1))
	_refresh_kit()
	hud_key = ""
	hud._flash(badges[1] if id=="motor" else meters[1] if id=="shock" else badges[0])
	dirty = true
	sound.play_upgrade(tour.upgrade_level(id))
	var saved := _checkpoint()
	_resume()
	if saved:
		if id=="motor" and tour.motor == 1 and _room101_available() and field.remaining[lost_key.cell] > 0:
			_message("Motor fitted   ·   I for a guest’s clue")
		elif id=="shock":
			_message("Shockwave %d   ·   %d× power   ·   %d pulls" % [tour.upgrade_level(id),tour.shock_multiplier(),_charge_cost()])
		else:
			var names := {"motor":"Motor","wide":"Big Sweep","speed":"Fast Motor","bag":"Roomy Bag","tips":"Tip Jar","empty":"Easy Empty"}
			_message("%s   ·   Level %d" % [names[id],tour.upgrade_level(id)])

func _shock_key() -> Key:
	return journey.kit.belt.key_for("shock") if journey else KEY_Q

func _relay_hint() -> String:
	if journey and journey.kit.belt.ring:
		return "Aurora Relay   ·   Shockwave sweeps dense piles automatically" if journey.kit.level("shock") else "Aurora Relay   ·   Link Typhoon and Annihilator for Shockwave"
	if journey and not journey.kit.level("shock"):
		return "Aurora Relay   ·   Unlock Shockwave in Supplies"
	if _shock_key() == KEY_NONE:
		return "Aurora Relay   ·   Equip Shockwave in Supplies"
	var binding := journey.kit.belt.key_label("shock") if journey else "Q"
	return "Aurora Relay   ·   %s repeats while held" % binding

func _afterglow_available() -> bool:
	if journey and journey.kit.belt.ring:
		return false
	if express_playtest or ride.mounted or _inside_service() or _on_ice():
		return false
	# Re-earn the relay each lap. Medals survive a restart, so only
	# consult the Aurora medal in rooms beyond its mandatory full clear.
	if tour.stage == 5:
		return tour.removed >= AuroraShow.STEPS[1]
	# A retained medal cannot substitute for this run's Aurora clear.
	if journey and journey.collection and not journey.cleared_aurora_this_run():
		return false
	return tour.stage > 5 and (tour.medals & (1 << 5)) != 0

func _reset_suction_input() -> void:
	afterglow_age = -1.0
	tap_button = 0
	if paper_hint:
		paper_hint.clear()
	if material_pull:
		material_pull.tick(0.0,false)
	if journey:
		sweeping_last_tick = false

func _suction_down(released := MOUSE_BUTTON_NONE) -> bool:
	# Ignore the released edge even if the device poll hasn't caught up.
	return (released != MOUSE_BUTTON_LEFT and Controls.mouse(MOUSE_BUTTON_LEFT)) or (
		released != MOUSE_BUTTON_RIGHT and tour.rank >= 2 and Controls.mouse(MOUSE_BUTTON_RIGHT))

func _key_notice() -> String:
	if not journey:
		return KEY_FORGED
	return "Night Key   ·   Aimed skills reach 1 m farther here"

func _sunfire_notice() -> String:
	return "Sunfire   ·   Gold %s rings $%s in B › %s"%[journey.kit.belt.key_label("shock","Shockwave"),num(Tour.TEMPER_PRICE),_room_upgrade_tab()] if journey else SUNFIRE_EARNED


func _room_upgrade_tab() -> String:
	return "Upgrades" if journey and journey.collection else "Skills"


func _riptide_offer() -> String:
	return "B   ·   %s   ·   Riptide $%s" % [_room_upgrade_tab(),num(Tour.RIPTIDE_PRICE)]

# Routine charge and sweep feedback may arrive every 600 ms. Let the
# two discovery receipts finish. A full bin, sale or failed save still wins.
func _shock_feedback(text: String) -> void:
	if _sunfire_pending or (notice_time > 0 and (notice == _sunfire_notice() or notice == _key_notice())):
		return
	_message(text)

func _cast_plugin_skill(id: String) -> bool:
	if journey == null:
		return false
	if _on_ice() or _in_gallery() or _inside_service():
		_message("Use %s on the main floor" % SkillRegistry.display_name(id))
		return false
	var kit := journey.kit
	var belt := kit.belt
	var tier := kit.level(id)
	var refusal := SkillCast.refusal(kit, id, not _can_draw_paper())
	if not refusal.is_empty():
		_message(refusal)
		return false
	var extra := (1.0 if forge and forge.mask == 7 else 0.0) + (1.0 if orbital_clock and orbital_clock.awake else 0.0)
	var radius := kit.skill_radius(id, extra)
	var power := kit.skill_power(id, _shot_context())
	var space := tour.capacity() - tour.bin
	var held_value := kit.pending()
	var direction := -eye.global_basis.z
	var mechanic := SkillRegistry.mechanic(id)
	if mechanic == "swarm":
		return _deploy_swarm_tour(id, tier, radius)
	var result := {}
	if mechanic == "chain" or mechanic == "corridor":
		if not SkillRegistry.behavior_has(id, "execute_tour"):
			_message("%s   ·   Unavailable" % SkillRegistry.display_name(id))
			return false
		var raw = SkillRegistry.behavior_script(id).call("execute_tour",
				field, eye.position, direction, tier, power, space, gallery_bonus)
		result = raw if raw is Dictionary else {}
	else:
		result = AnnihilatorBehavior.execute_tour(field, eye.position, direction, power, space, radius, gallery_bonus)
	if not bool(result.get("ok", false)):
		_message(SkillCast.miss(result))
		return false
	var taken := int(result.get("taken", 0))
	if not tour.collect(taken):
		push_error("Invalid %s collection" % SkillRegistry.display_name(id))
		return false
	journey.commit_main_pickup()
	belt.activate_skill(id)
	if gallery_bonus and field.live_count == 0:
		gallery_bonus = false
	dirty = true
	var cast_radius := float(result.get("radius", radius))
	pull_radius = cast_radius
	view.apply_pull(true, false, false, false, false, false, -1.0)
	if hunt:
		hunt.struck()
	if updraft:
		updraft.refresh()
	if link:
		link.refresh()
	var hit = result.get("hit", Vector3.INF)
	if not (hit is Vector3) or not hit.is_finite():
		result["hit"] = result.get("start", eye.position + direction * 2.0)
	pulse_time = 0.45
	encore.flash = 0.85
	hud._flash(badges[0])
	pages.show_cast(taken, kit.pending() - held_value, id)
	SkillCast.present(self, id, tier, result, cast_radius, _skill_bag(), _calm_effects(), sound, pages.receipt, eye)
	_shock_feedback(SkillCast.receipt(id, tier, result))
	_after_skill_pickup()
	_update_hud()
	# Like the vacuum and drone pulses, this pickup is dirty. Coalesce it
	# into the regular autosave or the next pause, shop, exit or transfer.
	return true

func _skill_bag() -> Vector3:
	return eye.position + Vector3(0.0, -0.35, 0.0)

func _calm_effects() -> bool:
	return low or bool(journey.hotel.settings.get("reduce_motion", false))

## Typhoon Servitors: drones roam the main floor for several seconds and pulse
## every 0.36 s, each pulse a separate, bin-checked collection.
func _deploy_swarm_tour(id: String, tier: int, radius: float) -> bool:
	if field.live_count <= 0:
		_message("Room clear")
		return false
	if not (SkillRegistry.behavior_has(id, "pulse_tour") and SkillRegistry.behavior_has(id, "find_swarm_targets_tour")):
		_message("%s   ·   Unavailable" % SkillRegistry.display_name(id))
		return false
	var beh := SkillRegistry.behavior_script(id)
	var fwd := Vector3(-eye.global_basis.z.x, 0.0, -eye.global_basis.z.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var spawn_pos := Vector3(eye.position.x, eye.position.y - 1.64, eye.position.z) + fwd * 4.2
	var target_finder := func(count: int) -> Array:
		if not is_inside_tree() or journey == null:
			return []
		var found = beh.call("find_swarm_targets_tour", field, eye.position, count, 60.0)
		return found if found is Array else []
	var pulse_cb := func(point: Vector3) -> Dictionary:
		return _swarm_pulse_tour(id, tier, beh, point)
	var bag_provider := func() -> Vector3:
		return _skill_bag() if is_inside_tree() else Vector3.INF
	if not SkillCast.deploy(self, id, tier, radius, spawn_pos, _calm_effects(), sound,
			pulse_cb, target_finder, bag_provider, func() -> bool: return playing):
		_message("%s   ·   Unavailable" % SkillRegistry.display_name(id))
		return false
	journey.kit.belt.activate_skill(id)
	dirty = true
	pulse_time = 0.45
	hud._flash(badges[0])
	_shock_feedback(SkillRegistry.swarm_caption(id, tier))
	_update_hud()
	return true

## One drone pulse. Returns {taken, stop}; stop ends the swarm early.
func _swarm_pulse_tour(id: String, tier: int, beh: Script, point: Vector3) -> Dictionary:
	var halt := {"taken": 0, "stop": true}
	if not is_inside_tree() or journey == null or not playing:
		return halt
	if _on_ice() or _in_gallery() or _inside_service() or shopping:
		return {"taken": 0, "stop": false}
	if field.live_count <= 0 or not _can_draw_paper():
		return halt
	var kit := journey.kit
	var space := tour.capacity() - tour.bin
	if space <= 0:
		return halt
	var held_value := kit.pending()
	var raw = beh.call("pulse_tour", field, point, kit.skill_power(id, _shot_context()), space, kit.skill_radius(id), gallery_bonus)
	if not raw is Dictionary:
		return halt
	var taken := mini(int(raw.get("taken", 0)), space)
	if taken <= 0:
		return {"taken": 0, "stop": false}
	if not tour.collect(taken):
		push_error("Invalid %s collection" % SkillRegistry.display_name(id))
		return halt
	journey.commit_main_pickup()
	if gallery_bonus and field.live_count == 0:
		gallery_bonus = false
	dirty = true
	view.apply_pull(true, false, false, false, false, false, -1.0)
	if updraft:
		updraft.refresh()
	if link:
		link.refresh()
	pages.show_cast(taken, kit.pending() - held_value, id)
	var full := tour.bin >= tour.capacity()
	_after_skill_pickup()
	_update_hud()
	return {"taken": taken, "stop": full or field.live_count <= 0}

func _scan_paper() -> bool:
	var kit := journey.kit
	var phase := kit.belt.find_phase()
	if scan.scan_field(field,_calm_effects(),phase,kit.level("luck")) == 0:
		return false
	if phase == 3 and _smart_sweep(0,true):
		scan.advance(0.0)
	return true

func _clear_passives() -> void:
	sound.stop_passives()
	if pages:
		pages.bar.clear_passives()

func _on_passive_fired(id: String) -> void:
	if not playing or not ready_to_save or link.changing or journey.current != tour.stage + Plan.Identity.HOTEL_COUNT \
			or pages.bar.belt != journey.kit.belt or (arcade and arcade.active()) or not pages.mode.is_empty():
		return
	pages.bar.notify_passive(id, _calm_effects())
	sound.play_passive(id)

func _passive_pulse(point: Vector3, radius: float, limit: int) -> int:
	var taken := Cleaning.field_pulse(point,radius,limit,field,eye.position,gallery_bonus)
	if taken > 0:
		# Each hop has a distinct dirty range. Submit it before the next
		# contact resets the field's pickup buffer.
		if not tour.collect(taken):
			push_error("Invalid automatic pickup")
			return 0
		view.apply_pull(true,false,false,false,false,false,-1.0)
	return taken

func _smart_sweep(amount: int, finding := false) -> int:
	if not journey or not journey.kit.belt.ring or field.live_count <= 0 or not _can_draw_paper() \
			or _inside_service() or _on_ice() or _in_gallery():
		return 0
	var kit := journey.kit
	var held := kit.pending()
	var origin := eye.position
	origin.y = field.height(Vector2(origin.x,origin.z))
	var space := mini(tour.capacity()-tour.bin,tour.total()-tour.removed)
	var result := Cleaning.sweep(kit,origin,amount,space,Cleaning.field_targets.bind(field,eye.position),
			_passive_pulse,finding,_shot_context(),_shock_radius())
	if result.is_empty():
		return 0
	journey.commit_main_pickup()
	if result.id == "shock":
		journey.pace().record_shock(result.taken)
		gallery_bonus = false
		if material_pull:
			material_pull.shock(origin,result.radius)
	if field.live_count == 0:
		gallery_bonus = false
	dirty = true
	if hunt:
		hunt.struck()
	if updraft:
		updraft.refresh()
	if link:
		link.refresh()
	Flash.new().play(self,result,_calm_effects(),pages.receipt,kit.pending()-held,tour.tempered())
	_after_skill_pickup(result.id == "shock")
	_update_hud()
	return result.taken

# The vacuum, an aimed cast, and each accepted drone pulse can all
# uncover a landmark or take the last piece. Only the vacuum builds
# suction-specific streaks, charges and wind/void feats.
func _after_skill_pickup(shock := false) -> void:
	var perfect := field.live_count == 0
	if not perfect and tour.bin >= tour.capacity():
		sound.play_effect("full")
	var sky_changed := _advance_room_show(false, false)
	var forged := forge != null and forge.refresh(field)
	if forged:
		_reveal_seals(true)
	var stamped := shock and not arcade and forge != null and tour.stamp_temper(forge.mask)
	if stamped:
		_message(_sunfire_notice())
	if perfect:
		score_fx.collect(chain, false, true)
		encore.pickup(field.last_hit, view.ground_material, chain, true)
	if perfect:
		_checkpoint()
	elif stamped or forged or sky_changed:
		_save_during_play()

var _chain_told := false
var _chain_line: Control
var _chain_full := 1.2

## The time left to reach fresh paper drains under the goal that counts the chain.
func _show_chain_time() -> void:
	if _chain_line == null:
		_chain_line = Control.new()
		_chain_line.name = "ChainTime"
		_chain_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_chain_line.draw.connect(func() -> void:
			var wide := _chain_line.size.x-24.0
			var y := _chain_line.size.y+3.0
			_chain_line.draw_rect(Rect2(14,y,wide,3),Color(ThemeKit.STEEL_LIGHT,0.22))
			_chain_line.draw_rect(Rect2(14,y,wide*clampf(grace/_chain_full,0.0,1.0),3),ThemeKit.TEAL_LIGHT))
		hud.objective_panel.add_child(_chain_line)
	_chain_line.visible = not arena_show.discovered and arena_show.hits > 0 and link != null and link.goal().begins_with("Chain")
	if _chain_line.visible:
		_chain_full = maxf(_chain_full if arena_show.hits > 1 else 0.6,grace)
		_chain_line.queue_redraw()

func _advance_room_show(manual: bool, void_pull: bool) -> bool:
	if arena_show and not arena_show.discovered:
		if not manual:
			grace = maxf(grace,1.2)
		if arena_show.collect(field.last_hit):
			arena_chime.celebrate()
			_message("Encore   ·   24 sweeps lit the arena")
			_save_during_play()
	elif arena_show and manual:
		arena_show.collect(field.last_hit)
	if orbital_clock:
		var woke := orbital_clock.refresh(field)
		if service:
			orbital_clock.link(field,service.claimed)
		if woke:
			_message("The clock wakes   ·   Planets in motion")
			_save_during_play()
	var sky_changed := aurora_show != null and aurora_show.collect(tour.removed,field.last_hit)
	var earned := feats.collect(tour.feats,manual and polar != null and polar.seconds>0.0,aurora_show.tier if aurora_show else 0,void_pull)
	tour.feats |= earned
	feat_queue |= earned
	if sky_changed:
		var news := _relay_hint() if aurora_show.tier == 2 else aurora_show.news()
		if news:
			_message(news)
		else:
			notice_time = 0.0
	return sky_changed

func _reveal_seals(burst: bool) -> void:
	forge_show.reveal(forge.mask)
	if foundry_bays:
		foundry_bays.sync(forge.mask)
	var plates := forge.count_lit()
	if seal_arc:
		# The same pressure seal that lights on the pile launches the arc.
		seal_arc.fire(forge_show.engraving_position(plates-1),flight_target(),plates)
	sound.play_forge(plates)
	if foundry_bays and plates == 3:
		night_key_hint = true
		if not burst:
			charge = maxi(charge,_charge_cost())
	_message(_key_notice() if plates == 3 else deliveries.show_node.seal_line(plates) if deliveries else "Foundry seals   ·   %d/3" % plates)
	if foundry_bays and plates < 3:
		sound.play_shutter()
		var key := "Shockwave" if journey and journey.kit.belt.ring else "Q"
		_message("Shutter lifting   ·   %s +%.2f m" % [key,plates / 3.0])

func _discharge() -> void:
	# Repeated presses during recovery must not erase the successful cast receipt.
	if pulse_time > 0:
		return
	if journey and not journey.kit.belt.ready("shock"):
		_message(SkillCast.resting("Shockwave",journey.kit.belt.slot("shock")))
		return
	if charge < _charge_cost():
		_message(CHARGE_HINT)
		return
	if not _can_draw_paper():
		_message(SkillCast.BAG_FULL)
		return
	var reach := _shock_radius()
	var seals := forge.mask if forge else 0
	# Only a paid, productive discharge qualifies, including held Relay Q.
	_temper_cast = not arcade and forge != null and tour.temper == Tour.Temper.NONE and tour.upgrades.shock >= Tour.MAX_LEVEL
	var taken := _sweep(false,true)
	var stamped := _temper_cast and tour.temper == Tour.Temper.STAMPED
	_temper_cast = false
	if taken > 0:
		if notice == GARDEN_READY:
			# Don't leave "charged" above the empty Q well. A pickup or
			# milestone just raised by the sweep keeps its own notice.
			notice_time = 0.0
			notice = ""
		if not journey:
			charge -= _charge_cost()
		elif not _inside_service():
			reach = cast.radius
		if seals == 7:
			night_key_hint = false
		if foundry_bays and seals != 7 and forge.mask == 7:
			charge = maxi(charge,_charge_cost())
		var tier := tour.upgrade_level("shock")
		# Leave the motor low through the fourth seal's 300 ms crown strike.
		sound.shockwave(void_synth.enabled or tier == 4)
		void_synth.blast(tier,tour.tempered())
		if _inside_service():
			iris.fire(eye,service.point(service.last_site),low,false,tier)
		else:
			iris.fire(eye,field.last_hit,low,false,tier,ride.mounted)
			encore.shockwave(field.last_hit, view.ground_material,reach)
		pulse_time = 0.6
		encore.flash = 1.0
		hud._flash(badges[0])
		var just_earned := tour.stage == 5 and tour.removed - taken < AuroraShow.STEPS[1] and tour.removed >= AuroraShow.STEPS[1]
		if stamped and not save_failed and not field.live_count:
			_message("Perfect clear   ·   Sunfire at B")
		elif stamped and not save_failed:
			# Allow the Night Key or gate receipt to finish before advertising the optional finish.
			_sunfire_pending = forge.mask != seals or (notice_time > 0 and notice == _key_notice())
			if not _sunfire_pending:
				_message(_sunfire_notice())
		elif not just_earned and not _inside_service() and (not forge or forge.mask == seals):
			if not journey:
				_shock_feedback("Shockwave   ·   %s swept" % num(taken))
			elif not cast.reason.is_empty() and notice_time <= 0.0:
				_shock_feedback(cast.reason)
	else:
		_message("Aim at paper")

# Only an already paid bag can leave a chime waiting for its toss to land.
# Opening a menu must never ring for a transfer still on the timer.
func _finish_sale_sound() -> void:
	if dock_paid:
		dock_paid = false
		sound.play_effect("money")
	if port_dispatch and port_dispatch.paid:
		port_dispatch.paid = false
		sound.play_effect("money")

func _unloading() -> bool:
	return journey != null and journey.unloading()

func _unload(automatic := false, dispatch := false, relay_earned := false) -> void:
	if _unloading():
		return
	if dispatch and port_dispatch is DonationDesk:
		_message("Sell at the cleanup station")
		return
	var side := -1
	if dispatch:
		if not port_dispatch or (not journey and port_dispatch.bag.elapsed >= 0):
			return
		side = port_dispatch.endpoint(eye.position)
		if side < 0:
			if journey:
				return
			side = port_dispatch.closest(eye.position)
			eye.look_at(port_dispatch.target(side))
			port_dispatch.guide(side)
			_message("Port mail   ·   G at the chute to sell" if tour.bin else "Port mail   ·   Fill your bag first")
			return
	elif not automatic and not _near_station():
		_message("Unload at the cleanup station" if journey else "R  Find the cleanup station")
		return
	if tour.bin == 0:
		var inspect := journey != null and not automatic and not dispatch and not ride.mounted \
				and field.furnished and field.lost_key
		_message("Bin empty   ·   I to inspect the key" if inspect else "Bin empty")
		return
	_finish_sale_sound()
	# The hotel ledger owns the same kit as the Tour. Start one timer for
	# manual Collection sales, including the collector and paid mail chutes.
	# Donations have their own no-cash action. Legacy auto-transfer stays automatic.
	var manual := journey != null and journey.kit.collection and not automatic
	if manual:
		if not journey.hotel.begin_unload():
			return
		_unload_chute = side
		_reset_suction_input()
		sound.set_vacuum_intent(false)
		if notice == Journey.Ledger.CANCELLED:
			notice_time = 0.0
	if not automatic:
		if dispatch:
			if port_dispatch.bag.elapsed >= 0:
				port_dispatch.tick(Station.THROW)
			port_dispatch.send(side,eye,false)
		else:
			station.bag.toss(eye)
		sound.play_effect("unload")
	if manual:
		if journey.hotel.unload_duration == 0.0:
			_advance_unload(0.0)
		return
	_finish_unload(tour.unload(),side,automatic,relay_earned)

func _advance_unload(delta: float) -> void:
	var side := _unload_chute
	var in_range := _near_station() if side < 0 else port_dispatch.endpoint(eye.position) == side
	var paid := journey.hotel.step_unload(delta,in_range)
	if _unloading():
		return
	_unload_chute = -1
	if not in_range:
		if side >= 0:
			port_dispatch.tick(Station.THROW)
		else:
			station.bag.cancel()
		_message(Journey.Ledger.CANCELLED)
		return
	_finish_unload(paid,side,false,false)

func _finish_unload(paid: int, side: int, automatic: bool, relay_earned: bool) -> void:
	var dispatch := side >= 0
	if journey and paid>0:
		journey.pace().record_sale(paid)
	if port_dispatch:
		port_dispatch.clear_guide()
	if paid > 0 and not journey:
		transfer_boost = tour.quick_bonus()
		transfer_armed = transfer_boost > 0.0
	dirty = true
	var action := "Bag unloaded"
	if automatic:
		action = _relay_hint() if relay_earned else "Auto-transfer"
	elif dispatch:
		action = tour.claim_ticket.MAIL_SENT if tour.claim_ticket.send(tour.stage) else "Port mail sent"
	if paid > 0:
		if dispatch and port_dispatch.bag.elapsed >= 0:
			port_dispatch.paid = true
		elif not automatic and not dispatch and station.bag.elapsed >= 0:
			dock_paid = true
		else:
			sound.play_effect("money")
	if journey and paid>0:
		# A sale already creates one exact receipt below the wallet.
		if dispatch or automatic:
			_message(action)
		elif not garden_pass or notice not in [GARDEN_READY, GARDEN_FOUND]:
			# An immediate E at the landing can beat the ride message's fade-in.
			# Its original timer keeps running while the wallet shows the sale.
			notice_time = 0.0
	else:
		_message(action + ("   ·   +$%s" % num(paid) if paid else "   ·   Credit carried"))
	save_beside()

func _room101_available() -> bool:
	return tour.stage == 0 and tour.motor > 0 and field.furnished and not field.lost_key and not _in_gallery()

func _key_bearing() -> String:
	var offset := lost_key.site - Vector2(eye.position.x,eye.position.z)
	if offset.length_squared() < 1.44:
		return "Room 101   ·   Look down"
	var turn := wrapf(atan2(-offset.x,-offset.y) - eye.rotation.y,-PI,PI)
	if absf(turn) > 0.35:
		return "Room 101   ·   Turn left" if turn > 0 else "Room 101   ·   Turn right"
	return "Gold spark   ·   %d m" % ceili(offset.length())

func _begin_inspection() -> void:
	sound.stop_passives()
	if journey:
		finds.reduced_motion = journey.hotel.settings.get("reduce_motion", false)
		pages.update_strip(false)
		scan.clear()
	locator.clear()
	skill_reveal.dismiss()
	playing = false
	if ride.mounted:
		ride.park()
		cab.hide()
	_reset_suction_input()
	_audio.pause_tools()
	void_ring.hide()
	hud.hide()
	mount.hide()
	if not automated and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _inspect_key(replay := false, new_slot := false) -> void:
	_begin_inspection()
	# The Room 101 guest is the middle portrait. The player may have
	# picked it up or hung it before ever returning the key.
	const GUEST := 1 << 1
	var on_floor := hunt != null and (hunt.found & GUEST) == 0
	var gain := ""
	if not _pending_key_upgrade.is_empty():
		pages._ensure_shop()
		var item: Dictionary = pages.shop.prize(journey,_pending_key_upgrade.id)
		gain = "Worth %s%s\n%s"%[item.price," · +1 bag slot" if new_slot else "",item.gain]
	finds.guest_key(lost_key.inspection_model(), tour.stage, lost_key.value, volume,
			_audio.speaking(), replay, on_floor, new_slot, _pending_key_upgrade.get("text",""),
			_key_grants_upgrade(),gain)

func _finish_inspection() -> void:
	var pick := _pending_key_upgrade
	_pending_key_upgrade = {}
	if not pick.is_empty():
		# A tune or partial fitting can change the offer without changing the tier.
		if journey.kit.grant_free_upgrade(pick.id,pick.step):
			_refresh_kit()
			if pages.shop:
				pages.shop.refresh()
			save_beside()
		else:
			# Leave the uncovered key available for a fresh offer.
			field.lost_key = false
			lost_key.model.transform = Transform3D.IDENTITY
	mount.visible = not ride.mounted
	if ride.mounted:
		cab.show()
	_resume()
	if not pick.is_empty():
		_update_hud()

func _key_tip() -> int:
	return 25 << tour.rank

func _key_grants_upgrade() -> bool:
	# The collection replaces the cash tip with a fitting. Existing campaigns
	# and standalone Tours still use the original payout and portrait clue.
	return journey != null and journey.collection

const KEY_SEEN := "A guest’s lost key turns up"
var _key_news := false

func _check_key(delta: float) -> void:
	if not field.furnished or field.lost_key:
		_key_news = false
		return
	var found := lost_key.discovered
	if lost_key.advance(delta,field,eye.position):
		if _audio.has_method("on_key_found"):
			_audio.call("on_key_found")
		var new_slot := false
		if _key_grants_upgrade():
			new_slot = not journey.kit.items.has(Journey.Identity.guest_key(journey.current))
			_pending_key_upgrade = journey.kit.pick_random_free_upgrade()
		else:
			tour.cash += lost_key.value
		dirty = true
		if _checkpoint():
			if not hunt:
				_message("Guest 101   ·   G for east gallery" if gallery and gallery.inspected != 7 else "Key returned   ·   I to inspect")
			elif notice==KEY_SEEN:
				# The objective already shows the portrait count.
				notice_time = 0.0
		_inspect_key(false,new_slot)
	elif not found and lost_key.discovered:
		_key_news = true
	# The marker over the key says what to do with it. The message waits while
	# a portrait has the word.
	if _key_news and not (hunt and hunt.has_portrait_lead()):
		_key_news = false
		_message(KEY_SEEN)

const TidalLife = preload("res://game/scale/marine_life.gd")

func _on_boost_started(id: StringName) -> void:
	boost_fx.burst_for(journey.boosts, id)
	if _audio.has_method("on_boost_picked"):
		_audio.call("on_boost_picked")

func _process(delta: float) -> void:
	if journey and journey.autosave_ready() and not _finish_autosave() and not playing and pages and pages.mode:
		pages.failure("Could not save. Your current game is still open.")
	if arcade and arcade.active():
		# Let the sentence in progress finish. The floor stays paused,
		# so no new commentary starts over the activity.
		_audio.finish_line(delta, pages.subtitles, true)
	elif not playing and pages and pages.mode in ["door","shop"]:
		_audio.finish_line(delta, pages.subtitles, pages.mode == "door")
	if boost_fx:
		var reduced := bool(journey.hotel.settings.get("reduce_motion", false))
		var on_floor := playing and not _inside_service() and not _on_ice() and not _in_gallery() \
				and not (arcade and arcade.active())
		hud.boost_hud.reduced_motion = reduced
		boost_fx.update_room(delta, journey.boosts, eye, on_floor, _move_ratio, reduced)
		upgrades.set_boost_visual(boost_fx.strength, boost_fx.active_tag, reduced or low)
	if is_instance_valid(lost_key) and lost_key.discovered and not field.lost_key:
		lost_key.modest = hunt != null and hunt.placed != 7
		lost_key.sync_hint(eye,field,locator,not playing or ride.mounted or _inside_service() or _on_ice() or _in_gallery())
	if port_dispatch is DonationDesk:
		_tend_donation_desk()
	if not room or not room.reef:
		return
	var source := room.reef
	var inside := _inside_service()
	room.reef.orbit_paused = not playing or inside
	if inside:
		source = service.space.get_node("OuterReef") as TidalLife
	var crossing := playing and source.take_pass()
	room.reef.mix_call(delta,source.whales,eye.global_position,crossing,playing,volume,
		_audio.speaking())

# A machine belongs to a venue, independently of where that venue sits
# in a route. Reuse the Express controller and the same sale transaction.
func _collector_hall() -> bool:
	if express_playtest:
		return false
	var venue := tour.stage + Plan.Identity.HOTEL_COUNT
	return venue==Plan.Identity.EXPRESS or (journey!=null and journey.collection and venue==Plan.Identity.FINAL)

func _ride_space(point: Vector2) -> bool:
	return room.contains_player(point) and not Station.reserved(point) and station.can_walk(point) \
		and (not service_beacon or not service_beacon.visible or point.distance_squared_to(Plan.service(tour.stage))>=0.46*0.46)

func _sync_parked() -> void:
	if not parked_collector:
		if not _collector_hall():
			return
		parked_collector = ParkedCollector.new()
		await Card.aside(parked_collector.setup.bind(low))
		room.add_child(parked_collector)
	parked_collector.sync(ride.pos,ride.yaw,field.footing(ride.pos),ride.mounted,eye.position,field)

func _toggle_ride() -> void:
	if not _collector_hall() or _inside_service() or _on_ice() or _unloading():
		return
	afterglow_age = -1.0
	if ride.mounted:
		var step := ride.dismount()
		if not step.is_finite():
			_message("Brake to a stop with space beside you")
			return
		eye.position = Vector3(step.x,1.64+field.footing(step),step.y)
		cab.hide()
		collector_audio.pause()
		mount.show()
		if _vacuum_owned():
			tool.equip_vacuum()
		_message("V  Board here or call at the station")
	else:
		var foot := Vector2(eye.position.x,eye.position.z)
		# Board here when close. A station call brings a distant vehicle
		# to the clear launch apron, even from the other side of the till.
		if not ride.mount(foot):
			if not _near_station() or not ride.setup(Vector2(0,8),0,_ride_space) or not ride.mount(ride.pos):
				_message("V  Board at the cleanup station")
				return
		if not cab:
			cab = Cockpit.new()
			eye.add_child(cab)
			cab.setup(low)
		mount.hide()
		cab.show()
		_drive_step(0,0,0,true)
		locator.clear()
		_show_target(false,false)
		_message("W/S  Drive   ·   A/D  Steer   ·   Space  Brake   ·   LMB  Sweep")
	iris.hide()
	_sync_parked()
	hud_key = ""
	_reset_suction_input()
	_sync_stowed()

func _drive_step(delta: float, throttle: float, steer: float, brake: bool) -> void:
	if not playing or not ride.mounted:
		return
	ride.tick(delta,throttle,steer,brake,false,field,tour)
	_follow_surface(ride.pos,delta)
	eye.rotation = Vector3(-0.32,ride.yaw,0)

## A load that is on its way always ends. Its last paper can be swept up before
## the wave or the train is through, and then nothing may stand still in the hall.
func _advance_deliveries(delta: float) -> void:
	if deliveries and (field.live_count or deliveries.active()):
		deliveries.tick(delta)

func _physics_process(delta: float) -> void:
	if arcade and arcade.active():
		if not automated:
			arcade.advance(delta)
		return
	if not playing or automated:
		return
	if link:
		link.tick(delta)
	if station.bag.tick(delta) and dock_paid:
		_finish_sale_sound()
	if port_dispatch and port_dispatch.tick(delta) and port_dispatch.paid:
		_finish_sale_sound()
	var wish := Controls.wish()
	var fast := tour.rank >= 1 and Controls.down(KEY_SHIFT)
	var speed := 5.4 if fast else 3.4
	if tour.elite[0] >= 1:
		speed *= 1.2
	if journey:
		speed = journey.kit.step(delta,not wish.is_zero_approx() and not ride.mounted,Controls.down(KEY_SHIFT))
		fast = journey.kit.stride.active
	var tap := tap_button
	tap_button = 0
	if foundry_bays:
		_advance_bays(delta)
	if polar:
		polar.tick(delta)
	if garden_pass:
		garden_pass.tick(delta)
	if port_dispatch:
		port_dispatch.advance_guide(delta)
	var alt := not _unloading() and _vacuum_owned() and not ride.mounted and not _on_ice() and not _in_gallery() and tour.rank >= 2 and Controls.mouse(MOUSE_BUTTON_RIGHT)
	var machine := tour.machine()
	if alt and not _inside_service() and machine >= 4 and machine != 7 and tour.bin < tour.capacity() and field.live_count:
		# Keep normal sprint bonuses. Opposed keys deliberately brake.
		speed = maxf(speed,7.0 if machine == 8 else 4.2)
		if wish.is_zero_approx() and not Controls.down(KEY_S) and not Controls.down(KEY_A):
			wish = Vector2.UP*0.55
	var step := wish.rotated(-eye.rotation.y)*delta*speed
	var p := Vector2(eye.position.x,eye.position.z)
	if ride.mounted:
		_drive_step(delta,-signf(snappedf(wish.y,0.5)),signf(snappedf(wish.x,0.5)),Controls.down(KEY_SPACE))
	elif _inside_service():
		eye.position = service.move_player(eye.position,step)
	elif _on_ice():
		var dest := polar.move(p,step)
		eye.position = Vector3(dest.x,1.64,dest.y)
		if not journey and polar.crossed(eye.position):
			_polar_crossing()
			_tick_autosave(delta)
			return
	else:
		_follow_surface(_step_position(p,step),delta)
	if journey:
		var distance := p.distance_to(Vector2(eye.position.x, eye.position.z))
		_move_ratio = distance / maxf(delta * journey.kit.sprint_mps(), 0.001)
	# Check range after movement, including on the last payment tick.
	if _unloading():
		_advance_unload(delta)
	_stow_tool(delta)
	if parked_collector and not ride.mounted and not _inside_service() and not _on_ice():
		_sync_parked()
	if not _on_ice():
		_check_key(delta)
	_award_annex_relic()

	if not playing:
		return
	var held := not _on_ice() and not _in_gallery() and (tap != 0 or alt or Controls.mouse(MOUSE_BUTTON_LEFT)) and _can_draw_paper()
	if material_pull:
		material_pull.tick(delta,held and not ride.mounted and not _inside_service())
	feats.tick(polar != null and polar.seconds>0.0,void_ring.active and held)
	sound.set_vacuum_intent(_vacuum_owned() and held and not ride.mounted)
	var dialogue := _audio.tick(delta, tour, int(arcade._mask) if arcade else 0, field.live_count == 0, volume, organ, eye)
	cooldown -= delta
	if not journey and not transfer_armed:
		transfer_boost = maxf(0.0,transfer_boost-delta)
	_tick_drive(delta)
	# Whoever watches the stage call the next encore keeps the streak.
	if not (arena_show and deliveries and deliveries.active()):
		grace = maxf(0,grace-delta)
	if grace <= 0:
		chain = 0
		tide_phase = 0.0
		if arena_show:
			if arena_show.hits >= 4 and not arena_show.discovered and not _chain_told:
				_chain_told = true
				_message("Chain lost   ·   Keep pulling fresh paper before the line runs out")
			arena_show.reset_streak()
	if arena_show:
		arena_show.tick(delta)
		_show_chain_time()
	if updraft:
		updraft.tick(delta,eye.global_position)
	if orbital_clock:
		orbital_clock.point_out(eye,playing and not _inside_service() and not _on_ice() and tour.bin < tour.capacity())
		orbital_clock.tick(delta)
	if aurora_show:
		aurora_show.tick(delta)
	if forge_show:
		forge_show.step(delta,eye.position)
	pulse_time = maxf(0,pulse_time-delta)
	upgrades.animate(delta,held or pulse_time>0,(alt and held) or fast or pulse_time>0)
	if afterglow_age >= 0.0:
		var key := _shock_key()
		if not held or not _afterglow_available() or not _suction_down() or key == KEY_NONE or not Controls.down(key):
			afterglow_age = -1.0
		else:
			afterglow_age += delta
	# Six 60 Hz deltas can leave a positive floating-point residue.
	var due := held and cooldown <= 0.000001
	# Try only on a scheduled pull over live paper. A held miss stays
	# quiet and never redirects a burst to a nearby pile.
	if due and afterglow_age >= 0.25 and pulse_time <= 0.0 and charge >= _charge_cost() and field.live_count:
		if field.aim(eye.position,-eye.basis.z,_brush_reach(false)).is_finite():
			_discharge()
			held = field.live_count > 0 and tour.bin < tour.capacity()
	var continuous := journey != null and held and (_vacuum_owned() or ride.mounted) and (alt or Controls.mouse(MOUSE_BUTTON_LEFT))
	if continuous and not due and material_pull and material_pull.straining:
		due = material_pull.release_due(eye.position,-eye.basis.z,_brush_reach(alt))
	if journey and not continuous:
		sweeping_last_tick = false
	if due and held:
		var taken := _sweep(not ride.mounted and (alt or tap == MOUSE_BUTTON_RIGHT))
		# A connected vacuum preserves the fractional tick only between
		# productive pulses. Keep the separate legacy timing policy.
		var interval := tour.sweep_interval()
		var carry := sweeping_last_tick and (taken > 0 if journey else interval < 0.10)
		cooldown = interval + (clampf(cooldown,-delta,0.0) if carry else 0.0)
		if journey:
			sweeping_last_tick = continuous and taken > 0 and playing
	if not journey:
		sweeping_last_tick = held
	_gather_scraps(delta,held)
	_advance_deliveries(delta)
	if ride.mounted:
		collector_audio.tick(delta,ride.speed,-signf(wish.y),ride.brake_light,held,dialogue,pulse_time>0.0)
		cab.tick(delta,ride.speed,ride.steering/0.6,ride.brake_light,held and tool.sweep_time>0)
	tool.set_suction_active(_vacuum_owned() and not ride.mounted and (held or pulse_time>0.22))
	var cast_weight := 0.0
	# A rig change clears the seal but deliberately keeps the Q cooldown.
	# A pulse fired from the cab should never kick a newly equipped wrist.
	if not low and not ride.mounted and iris.visible and pulse_time > 0.42:
		cast_weight = Tool.cast_load(0.6 - pulse_time, tour.upgrade_level("shock"))
	if _vacuum_owned():
		tool.animate_sweep(delta,eye.rotation.y,wish.x,low,cast_weight)
		tool.animate_airflow(delta,eye.global_position,low)
	else:
		tool.animate_pickup(delta,eye.rotation.y,low)
	iris.tick(delta)
	void_synth.tick(delta, held and not ride.mounted, dialogue, _audio.entry_playing())
	void_ring.advance(delta,cab.intake.global_position if ride.mounted else tool.intake.global_position,held or pulse_time>0.22,low)
	var mouth := flight_target()
	if seal_arc and seal_arc.active():
		seal_arc.advance(delta,mouth)
		forge_show.clear_intake(eye,mouth)
	if _inside_service():
		service.tick(delta,mouth)
	if material_pull:
		var calm := _calm_effects()
		view.animate_finishes(delta,material_pull,calm)
		paper_response.advance(delta,mouth,calm,material_pull)
	view.animate(delta,mouth)
	_show_target(held,alt,delta)
	_tick_autosave(delta)
	notice_time -= delta
	if notice_time <= 0 and _sunfire_pending:
		_sunfire_pending = false
		_message(_sunfire_notice())
	# The names of the returning halls stand where a notice would.
	if notice_time<=0 and feat_queue and not (aurora_show and aurora_show.farewell and aurora_show.farewell.busy()):
		for i in Feats.NAMES.size():
			if feat_queue & (1<<i):
				feat_queue &= ~(1<<i)
				_message("Achievement   ·   "+Feats.NAMES[i])
				encore.hit(1)
				break
	if link and garden_pass:
		link.arch_look(delta,held or tap != 0 or _suction_down())
	_update_hud()
	if locator.column >= 0:
		if _inside_service() or _in_gallery() or _on_ice() or ride.mounted or tour.bin >= tour.capacity():
			locator.clear()
		else:
			locator.advance(delta,field,eye,_brush_reach(alt),aim_indicator,forge_show._markers if forge_show else [],reticle)

# Hunting the last one percent is not cleaning. While the vacuum runs, the
# remaining scraps come to it from anywhere on the floor.
const LAST_SCRAPS := 0.01
var _scrap_wait := 0.0
var _scrap_step := 0
var _scraps_called := false

func _gather_scraps(delta: float, held: bool) -> void:
	_scrap_wait = maxf(0.0,_scrap_wait-delta)
	if not journey or not journey.collection or not held or not _vacuum_owned() or _scrap_wait > 0.0 \
			or field.held_count > 0 or field.live_count <= 0 or field.live_count > int(field.total*LAST_SCRAPS):
		return
	if _inside_service() or _in_gallery() or _on_ice() or shopping or not _can_draw_paper():
		return
	if not _scraps_called:
		_scraps_called = true
		_scrap_step = maxi(1,ceili(field.live_count/16.0))
		_message("Last scraps   ·   They come to you")
	_scrap_wait = 0.16
	var count := field.gather(eye.position,mini(_scrap_step,tour.capacity()-tour.bin))
	if count <= 0:
		return
	if not tour.collect(count):
		push_error("Invalid scrap collection")
		return
	journey.commit_main_pickup()
	dirty = true
	view.apply_pull(false,false,true)
	if updraft:
		updraft.refresh()
	if link:
		link.refresh()
	_after_skill_pickup()
	if field.live_count == 0 and not aurora_show:
		_message(_all_clean())

## The Ballroom's door also asks for its three portraits.
func _all_clean() -> String:
	return "Room clean" if journey.can_leave() or journey.current != 2 else "Floor clean"

func _advance_bays(delta: float) -> void:
	foundry_bays.advance(delta)
	if not foundry_bays.is_open(0):
		field.open_min_z = Plan.SHUTTERS[0]
	elif not foundry_bays.is_open(1):
		field.open_min_z = Plan.SHUTTERS[1]
	else:
		field.open_min_z = field.min_z

func _step_position(p: Vector2, step: Vector2) -> Vector2:
	if tidal_crossing:
		var outside := tidal_crossing.walk(p,step)
		if outside.is_finite():
			return outside
	# At each open arch the gallery walk extends 40 cm farther along
	# the glazing. Slide a blocked westward step back along this lip.
	# Spend only the requested distance. Never widen the collision box.
	if hunt and step.x < 0.0 and p.x >= Plan.JAMB and p.x+step.x <= Plan.JAMB and absf(p.y) > Plan.WALK_END:
		if absf(step.y) < -step.x:
			step = Vector2(0.0,move_toward(p.y,signf(p.y)*(Plan.WALK_END-0.01),step.length())-p.y)
	for shift in [Vector2(step.x,0),Vector2(0,step.y)]:
		var dest: Vector2 = p+shift
		if room.floor_area:
			dest = room.floor_area.slide_axis(p,dest,0 if shift.x!=0 else 1)
		if foundry_bays and field.open_min_z > field.min_z:
			dest.y = maxf(dest.y,field.open_min_z + 0.30)
		if press and press.blocks(dest):
			continue
		if parked_collector and parked_collector.blocks(dest):
			continue
		if room.floor_area and room.floor_area.shaped() and not room.floor_area.same_area(p,dest):
			continue
		# The service totem is a real post. Its enamel head overhangs
		# the base, so leave standing clearance when passing the sign.
		if service_beacon and service_beacon.visible and dest.distance_squared_to(Plan.service(tour.stage))<minf(0.46*0.46,p.distance_squared_to(Plan.service(tour.stage))):
			continue
		if room.contains_player(dest) and ((gallery and dest.x > Plan.JAMB) or station.can_walk(dest)):
			p = dest
	return p

const SIGN_REST := -0.34
var _sign_seconds := 0.0

func low_motion() -> bool:
	return journey != null and journey.hotel.settings.get("reduce_motion",false)

func _stow_tool(delta: float) -> void:
	# Move the entire rig so the hand and nozzle stay attached.
	var lowered := _in_gallery() or _on_ice() or (_inside_service() and service.instruments)
	var reading := false
	# The bar's name stands behind the hand while its press is ready or worked.
	var pressing: bool = press != null and press.works != null and not press.works.prompt(eye.position).is_empty()
	if journey and not lowered and not _inside_service() and not ride.mounted and not _suction_down():
		# Idle glass and plaque views get the same clearance as real
		# interactions. Keep the pip full strength over reachable paper.
		reading = doors.reading(eye) and not aim_indicator.visible
		# A cabinet's sign keeps the tool down a moment longer, so a small
		# turn of the head does not make it bob.
		_sign_seconds = 0.7 if arcade and arcade.reading() else maxf(0.0,_sign_seconds-delta)
		# The nozzle makes way for a look at the sky, sooner while the goal asks for one.
		var sky: bool = deliveries != null and deliveries.show_node.has_method("sky_cue") and deliveries.show_node.sky_cue()
		lowered = reading or _sign_seconds>0.0 or doors.facing(eye)!=null or _near_station() or pressing or -eye.global_basis.z.y > (0.2 if sky else 0.51)
	aim_socket.modulate.a = move_toward(aim_socket.modulate.a,0.12,8.0*delta) if reading else 1.0
	var rest := 0.0 if not lowered else SIGN_REST if _sign_seconds>0.0 else -0.21
	# Reduced motion: straight to its place, with no travel through the view.
	mount.position.y = rest if low_motion() else move_toward(mount.position.y,rest,0.78*delta)

func _in_gallery() -> bool:
	return gallery != null and eye.position.x > (Hunt.RUNNER_X if hunt else 11.45)

func _inspect_portrait(exhibit: int) -> void:
	gallery_foley.play_exhibit(exhibit,volume,_audio.speaking())
	_message(Gallery.CAPTIONS[exhibit])
	var before := gallery.inspected
	if gallery.inspect(exhibit):
		tour.claim_ticket.stamp(tour.stage,gallery.inspected)
		if field.live_count:
			gallery_bonus = true
			charge = mini(_charge_cost() * (2 if tour.elite[2] >= 2 else 1),charge + _charge_cost())
		encore.hit(1)
	if before != gallery.inspected:
		save_beside()

func _guide_forge() -> void:
	var target := ForgeShow.KEY_AT
	var closest := INF
	for i in Forge.SITES.size():
		if forge.mask & (1 << i):
			continue
		var site := Forge.SITES[i]
		if site.y < field.open_min_z:
			continue
		var point := forge_show.beacon(i)
		var distance := eye.position.distance_squared_to(point)
		if distance < closest:
			target = point
			closest = distance
	if foundry_bays and closest == INF and forge.mask != 7:
		_message("Shutter lifting…")
		return
	var offset := target - eye.position
	var flat := Vector2(offset.x, offset.z).length()
	if flat > 0.001:
		eye.rotation.y = atan2(-offset.x, -offset.z)
	eye.rotation.x = clampf(atan2(offset.y,flat),-1.35,1.35)
	_message("Sweep around the brass diamond" if forge.mask != 7 else KEY_INSPECTED)

func _guide_gallery() -> void:
	# Face the next leg of the route. Both arches lead to the same aisle.
	var pos := eye.position
	var side := -1.0 if pos.z < 0 else 1.0
	var target := Vector3(16.25,pos.y,side*8.85)
	var hint := "East gallery   ·   Through the arch"
	if not _in_gallery():
		if absf(pos.z) < 8.2:
			target.x = minf(10.5,pos.x+8.5)
			hint = "East gallery   ·   Follow the wall"
	elif pos.x >= 13.65:
		var closest := INF
		var next := 0
		for i in 3:
			if gallery.inspected & (1 << i):
				continue
			var distance := absf(gallery.panels[i].position.z-pos.z)
			if distance < closest:
				next = i
				closest = distance
		if closest < 1.25 and pos.x >= 14.35:
			target = gallery.panels[next].global_position
			hint = "E   ·   Inspect the portrait"
		else:
			target.z = gallery.panels[next].position.z
			if absf(pos.x-16.25) > 1.1:
				target.z = pos.z
			hint = "Gallery   ·   Follow the aisle"
	eye.look_at(target)
	_message(hint)

func _guide_exit() -> bool:
	if not _in_gallery():
		return false
	var side := -1.0 if eye.position.z < 0 else 1.0
	var waypoint := Vector3(10,1.64,side*8.85)
	if absf(eye.position.z) < 8.0:
		waypoint.x = 16.25
		if absf(eye.position.z) < 2.65 and absf(eye.position.x-16.25) > 1.20:
			waypoint.z = side*2.45
	eye.look_at(waypoint)
	_message("Back to the ballroom   ·   Follow the arches")
	return true

func _follow_surface(pos: Vector2, delta: float) -> void:
	var target := 1.64 + field.footing(pos)
	if tidal_crossing and tidal_crossing.inside(pos):
		target = 1.64 + tidal_crossing.deck(pos)
	var y := eye.position.y
	if target >= y:
		fall_speed = 0.0
		# Keep the eye clear even sprinting up the side of a freshly cut bank.
		y = maxf(target-0.40,lerpf(y,target,1.0-exp(-23.0*delta)))
	else:
		fall_speed = minf(6.0,fall_speed+delta*19.0)
		y = move_toward(y,target,fall_speed*delta)
		if y == target:
			fall_speed = 0.0
	eye.position = Vector3(pos.x,y,pos.y)

func _tick_drive(delta: float) -> void:
	boost = maxf(0,boost-delta)

# Preview and collection share the same upgraded brush. Flow is sampled
# before the pickup so the next successful pull can increase its width.
func _brush_radius(alt: bool) -> float:
	var radius := journey.kit.floor_radius(tour.removed,tour.total()) if journey else tour.radius()
	radius += mini(4,int(chain/6.0))*0.10
	if journey:
		radius += journey.kit.belt.radius_bonus()
		if _vacuum_owned():
			radius += journey.boosts.reach_bonus()
		if press and not alt:
			radius += press.radius_bonus()
	elif service and service.claimed and tour.stage==7 and tour.machine()!=7:
		radius += 0.8
	if not alt:
		return radius
	radius *= 1.5
	match tour.machine():
		5:
			if boost <= 0:
				radius += 0.65
		7:
			radius += 0.60 + 0.45*sin(tide_phase)
			if not journey and service and service.claimed:
				radius += 0.8
	return radius

func _base_reach(alt: bool) -> float:
	var magnet := journey.kit.belt.radius_bonus() if journey and journey.kit.belt.ring else 0.0
	return tour.reach() + magnet + (Tour.NAUTILUS_REACH if alt and tour.machine() == 7 else 0.0)

func _brush_reach(alt: bool) -> float:
	return tour.riptide_reach() if alt and _riptide_powered() and not _inside_service() else _base_reach(alt)

# Preserve the ordinary ray's exact sample spacing. Extending its endpoint
# can otherwise shift short hits between neighbouring columns.
func _riptide_aim(direction: Vector3, ordinary: float) -> Vector3:
	var at := field.aim(eye.position,direction,tour.riptide_reach())
	return at if at.is_finite() and at.distance_to(eye.position)>ordinary else Vector3.INF

# A held primary and Crosswind use the same brush on spent tiles.
# Taps, bursts, automatic retargeting and rollers keep their original aim.
func _held_floor_brush(alt: bool) -> bool:
	if not playing or ride.mounted or tour.elite[1]>=3:
		return false
	if alt:
		return tour.machine()==2 and Controls.mouse(MOUSE_BUTTON_RIGHT)
	return Controls.mouse(MOUSE_BUTTON_LEFT) and not Controls.mouse(MOUSE_BUTTON_RIGHT)

func _show_target(held: bool, alt: bool, delta := 0.0) -> void:
	if ride.mounted or _unloading():
		aim_indicator.hide()
		if paper_hint:
			paper_hint.clear()
		_project_brush(Vector4.ZERO)
		return
	var hit := Vector3.INF
	var radius := _brush_radius(alt)
	if _inside_service():
		var site := service.target(eye,_brush_reach(alt))
		if site>=0:
			hit = service.point(site)
	elif not _on_ice() and not _in_gallery() and tour.bin < tour.capacity() and field.live_count:
		# While a pulse is in flight show its real epicentre, including
		# auto-aim, wide sweeps and the variable tidal nozzle.
		if held and tool.sweep_time > 0.0 and field.pulse > 0:
			hit = field.last_hit
			radius = pull_radius
		else:
			var ordinary := _base_reach(alt)
			hit = field.aim(eye.position,-eye.basis.z,ordinary,material_pull!=null and _vacuum_owned())
			if not hit.is_finite() and alt and _riptide_powered():
				hit = _riptide_aim(-eye.basis.z,ordinary)
			if material_pull and _vacuum_owned():
				if not hit.is_finite():
					hit = material_pull.air_aim(eye.position,-eye.basis.z,ordinary)
				radius = material_pull.footprint(field.finish_at(hit),radius,alt and _riptide_powered())
			if not hit.is_finite() and held and _held_floor_brush(alt):
				hit = field.floor_preview(eye.position,-eye.basis.z,radius,_brush_reach(alt))
			if not hit.is_finite() and not alt and field.fringe and _vacuum_owned():
				var shorter := view.fringe_reach(eye.position,-eye.basis.z,ordinary)
				if shorter>0.0:
					hit = field.aim(eye.position,-eye.basis.z,shorter)
	aim_indicator.visible = hit.is_finite()
	if paper_hint and material_pull:
		if _inside_service() or _on_ice() or _in_gallery() or not _vacuum_owned():
			paper_hint.clear()
		else:
			paper_hint.aim(delta,field.finish_at(hit),material_pull,alt and _riptide_powered())
	var brush := Vector4.ZERO
	if aim_indicator.visible:
		aim_indicator.position = hit
		aim_indicator.quaternion = Quaternion(Vector3.UP,hit.direction_to(eye.position))
		aim_indicator.scale = Vector3.ONE * minf(5.0,hit.distance_to(eye.position))
		brush = Vector4(hit.x,hit.z,radius,0.95 if held else 0.58)
	_project_brush(brush)

func _project_brush(brush: Vector4) -> void:
	# The ring can rotate when the camera moves without changing the
	# projected circle on the paper and floor materials.
	if last_brush == brush:
		return
	last_brush = brush
	_set_brush(view.ground_material,brush)
	for deck in encore.paving:
		_set_brush(deck,brush)

func _set_brush(material: ShaderMaterial, brush: Vector4) -> void:
	material.set_shader_parameter("brush",brush)

func flight_target() -> Vector3:
	if ride.mounted:
		return eye.global_position + (cab.intake.global_position-eye.global_position)/0.23
	if not _vacuum_owned():
		var fingers := tool.hand.to_global(Tool.PICKUP_FINGERTIPS)
		return eye.global_position+(fingers-eye.global_position)/mount.scale.x
	# Finish at the apparent mouth without ballooning the incoming scraps near the lens.
	return eye.global_position + (tool.intake.global_position-eye.global_position)/0.23

static func short_count(n: int) -> String:
	return ThemeKit.short_count(n)

func _approach(label: String, stop: Vector2, reach: float) -> String:
	# Count down to the edge of the trigger, not to the wall behind it.
	# The objective can update without replaying the notice fade every step.
	var remaining := Vector2(eye.position.x,eye.position.z).distance_to(stop) - reach
	return "%s   ·   %.1f m" % [label,maxf(0.1,ceilf(remaining*10.0)/10.0)]

# The cab cannot use R to turn its camera towards the counter. Give the
# bearing relative to its nose, and count down to the unload trigger.
func _collector_goal() -> String:
	if tour.bin and _near_station():
		return "At station   ·   Unload"
	if tour.bin == tour.capacity() or (tour.bin and not field.live_count):
		if absf(ride.speed) > 0.05 and Station.in_reach(ride.braking_point()):
			return "Brake for station"
		var local := (Station.CENTER - ride.pos).rotated(ride.yaw)
		var turn := "left" if local.x < 0 else "right"
		if absf(local.x) < absf(local.y)*0.4:
			turn = "ahead" if local.y < 0 else "behind"
		return _approach("Station "+turn,Station.CENTER,Station.RANGE)
	if not field.live_count:
		return "Walk to the exit"
	if absf(ride.speed)<0.05:
		return "Collector parked"
	return "%s   ·   %.1f m/s" % ["Reverse" if ride.speed < 0 else "Collector",absf(ride.speed)]

func _sync_stowed() -> void:
	if link:
		pages.bar.set_stowed(_inside_service() or _on_ice() or _in_gallery() or journey.intake_blocked(),ride.mounted)

# On the expanded decks the exit can be behind a planter or across open
# water. Keep the usual objective priorities, but turn at the next bend.
func _hall_bearing(goal: String) -> Vector2:
	var direct: Vector2 = link.guidance()
	if arcade and arcade.guiding():
		return direct
	if not field.paths or _inside_service() or _on_ice() or ride.mounted:
		return direct
	var unload := goal=="Unload at the station"
	if not unload and (field.live_count or direct==Vector2.ZERO or direct!=doors.guidance(eye)):
		return direct
	var p := Vector2(eye.position.x,eye.position.z)
	return Passage.Door.bearing(eye,field.paths.next_step(p,unload))

func _update_hud() -> void:
	var local_job := _inside_service()
	# The E prompt replaces the redundant status while facing a discovery.
	# Keep the same state on cached frames and after HUD.update resets the plates.
	var prize_in_view: bool = link != null and local_job and service.facing_prize(eye)
	if link:
		_sync_stowed()
		pages.update_strip(playing,scan.visible,local_job,prize_in_view)
		_stow_skills()
		# The gold stars lie where captions usually stand.
		pages.subtitles.set_aside(orbital_clock != null and not orbital_clock.awake)
		_audio.caption_voices(pages.subtitles, playing)
	if _on_ice():
		polar.position_sign(eye)
	reticle.modulate.a = clampf(tool.sweep_time * 40,0,1) if _vacuum_owned() or ride.mounted else 1.0-smoothstep(0.22,0.42,tool.pickup_time)
	var streak := mini(4, int(chain / 6.0))
	var ready := tour.removed >= tour.quota()
	var cost := _charge_cost()
	var recovering := pulse_time > 0.0
	var recovery_tenths := clampi(ceili(pulse_time * 10.0 - 0.00001),1,6) if recovering else 0
	var can_cast := not recovering and charge >= cost and field.live_count > 0 and tour.bin < tour.capacity()
	var repeating := can_cast and afterglow_age >= 0.25
	var prompt := "R  Station    F  Find paper"
	if can_cast:
		prompt = "Q  Hold while sweeping    R  Station" if _afterglow_available() else "Q  Clear a wide circle    R  Station"
		if repeating:
			prompt = "Q  Aim at paper to repeat    R  Station"
	if tour.bin == tour.capacity():
		prompt = "R  Find station   ·   Bag full"
	if _near_station():
		prompt = "E  Unload    B  Workshop" if tour.bin else "B  Workshop    F  Find paper"
		if can_cast:
			var action_hint := "Q  Hold while sweeping    " if _afterglow_available() else "Q  Shockwave    "
			prompt = ("Q  Aim at paper    " if repeating else action_hint) + prompt
	if express_playtest:
		prompt = "ESC  Playtest menu"
	var exit_hint := _gate_hint(prompt)
	if not _near_station() or (ready and not tour.bin):
		prompt = exit_hint
	if _in_gallery():
		var exhibit := gallery.facing(eye)
		prompt = "E  " + Gallery.TITLES[exhibit] if exhibit >= 0 else "Look at a portrait   ·   R  Return route"
	elif gallery != null and eye.position.x > 7.0 and absf(eye.position.z) > 7.7 and not ready:
		prompt = "East gallery   ·   Case closed" if gallery.inspected == 7 else "East gallery   ·   The night of the gala"
	var boarding := garden_pass.endpoint(eye.position) if garden_pass else -1
	if boarding >= 0:
		prompt = "G  Ride to station" if boarding == 0 else "G  Ride to north garden"
	var progress := station.bag.elapsed/Station.THROW if station.bag.elapsed >= 0 else -1.0
	if port_dispatch:
		if port_dispatch.bag.elapsed >= 0:
			progress = port_dispatch.bag.elapsed/Station.THROW
		elif port_dispatch.endpoint(eye.position) >= 0 and (tour.bin or not ready):
			prompt = "G  Send bag by port mail" if tour.bin else "Port mail   ·   Bag empty"
	var goal := "Clear every scrap" if tour.full_clear_only() else "Clear 70% to advance"
	if boarding >= 0 and not ready:
		goal = "Glasshouse Express"
	elif garden_pass and garden_pass.guide_side >= 0 and boarding < 0:
		var side := garden_pass.guide_side
		prompt = "W  Walk to the lit arch"
		goal = _approach("Station arch" if side == 0 else "Garden arch",GardenPass.STOPS[side],GardenPass.REACH)
	elif port_dispatch and port_dispatch.guide_side >= 0 and port_dispatch.endpoint(eye.position) < 0:
		var side := port_dispatch.guide_side
		prompt = "W  Follow the envelope"
		goal = _approach("Port mail",PortDispatch.STOPS[side],PortDispatch.REACH)
	elif foundry_bays and forge.mask != 7 and tour.bin < tour.capacity():
		goal = ["G  East seal · Open forge","G  West seal · Open vault","G  Night Key · Q +1 m"][forge.count_lit()]
	elif ready:
		goal = "Perfect clear" if field.live_count == 0 else "Next room unlocked"
	elif port_dispatch and tour.bin and not _near_station() and port_dispatch.endpoint(eye.position) < 0:
		var stop: Vector2 = PortDispatch.STOPS[port_dispatch.closest(eye.position)]
		if Vector2(eye.position.x,eye.position.z).distance_to(stop) < _station_distance():
			goal = "G   ·   Find port mail"
			if tour.bin == tour.capacity():
				prompt = "G  Port mail    R  Station"
	elif garden_pass:
		var stop := _closest_arch()
		var walk := Vector2(eye.position.x,eye.position.z).distance_to(GardenPass.STOPS[stop])
		# Keep the first discovery clue. After the ride let an empty-bag
		# arrival use its free Q rather than immediately suggesting a return.
		if stop == 0 and walk + 3.0 < _station_distance() and (tour.bin or (not garden_pass.discovered and walk < 6.0)):
			goal = "G   ·   Find station arch"
		elif stop == 1 and not tour.bin and walk < 5.0:
			goal = "G   ·   Find garden arch"
	elif forge and forge.mask != 7 and tour.bin < tour.capacity():
		goal = "G   ·   Find brass seals   %d/3" % forge.count_lit()
	elif orbital_clock and not orbital_clock.awake and tour.bin < tour.capacity():
		if Vector2(eye.position.x,eye.position.z).distance_squared_to(OrbitalClock.SITE) < 12.25:
			goal = "Sweep gold stars   %d%%" % mini(99,int(orbital_clock.progress*100.0))
	elif aurora_show and aurora_show.tier == 0 and tour.bin < tour.capacity():
		goal = "Light the sky   %d%%" % int(tour.removed / 10000.0)
	if _in_gallery():
		var seen := gallery.inspected
		if seen == 7:
			goal = "Case closed · 3/3"
			if can_cast:
				goal = "Case closed · Q ready outside"
			if tour.claim_ticket.stamped():
				goal = "Claim 101 stamped · Q ready outside" if can_cast else tour.claim_ticket.GALLERY_HINT
		else:
			goal = "G   ·   Portraits   %d/3" % ((seen&1)+((seen>>1)&1)+((seen>>2)&1))
	if port_dispatch and tour.bin and port_dispatch.endpoint(eye.position) >= 0 and tour.claim_ticket.stamped():
		goal = tour.claim_ticket.MAIL_HINT
	if _on_ice():
		goal = polar.objective(eye.position)
		prompt = polar.hint(eye.position)
	elif polar:
		if polar.at_door(eye.position):
			prompt = "G  Arctic passage"
		elif eye.position.distance_to(Vector3(0,1.64,8)) < 1.25 and not tour.bin:
			prompt = "G  Find Arctic passage"
		if polar.seconds > 0.0 and not ready:
			goal = "Polar wind +50%%   %ds" % ceili(polar.seconds)
	if gallery and not _in_gallery() and gallery.inspected != 7 and (field.lost_key or gallery.inspected) and not ready and tour.bin < tour.capacity() and _near_station():
		goal = "G   ·   East gallery" if not gallery.inspected else "G   ·   Resume the case"
	if _room101_available() and not ready and tour.bin < tour.capacity():
		if lost_key.clue.visible:
			goal = _key_bearing()
		elif _near_station() and not tour.bin and field.remaining[lost_key.cell] > 0:
			goal = "I   ·   Room 101 lost a key"
	var key_ready := night_key_hint and can_cast and not seal_arc.active()
	const KEY_HINT := "Q while moving   ·   +1 m"
	# Easy Empty owns the timer chip. Move the first cast reminder to
	# the objective while it runs, leaving the exit and station keys alone.
	if key_ready and transfer_boost>0.0:
		goal = KEY_HINT
	if _inside_service():
		var cleared := service.completed()
		goal = service.clue if service.instruments else service.clue+"   %d/3"%cleared
		prompt = "F  Track    G  Return"
		if cleared==3:
			goal = "Find "+service.prize
		if service.claimed:
			goal = service.reward
			prompt = "I  Inspect    G  Return"
		elif service.can_claim(eye.position):
			prompt = "E  Take "+service.prize
		if tour.bin>=tour.capacity():
			prompt = "Bag full   ·   G to return"
	# Keep the exit objective after quota except at the dock, where G is actionable.
	elif orbital_clock and orbital_clock.bearing and (not ready or _service_dock()) and tour.bin < tour.capacity():
		if orbital_clock.bearing > 0:
			goal = "G   ·   Board Orrery Annex" if _service_dock() else "G   ·   Find Orrery Annex"
		elif _service_dock() or Vector2(eye.position.x,eye.position.z).distance_squared_to(OrbitalClock.SITE) < 12.25:
			goal = "Sweep gold stars   %d%%" % mini(99,int(orbital_clock.progress*100.0))
		else:
			goal = "G   ·   Find gold stars"
	elif service and _service_dock() and not service.claimed and not tour.bin and (not orbital_clock or not ready):
		goal = "G   ·   "+service.title
	if ride.mounted:
		prompt = "Space  Brake"
		if ride.step_off_point().is_finite():
			prompt += "    V  Step off"
		if _near_station() and tour.bin:
			prompt = "E  Unload    " + prompt
		elif can_cast:
			prompt += "    Q  Blast"
		goal = _collector_goal()
	elif _collector_hall() and not _inside_service() and not _on_ice() and _near_station() and not tour.bin and not ready:
		prompt = "V  Ride collector    B  Workshop"
	elif parked_collector and not _inside_service() and not _near_station() and not _at_gate() and ride.can_board(Vector2(eye.position.x,eye.position.z)):
		prompt = "V  Board Rail Collector"
	if link:
		prompt = link.prompt()
		if _at_works_door():
			prompt = "E  Enter Confetti Works"
		if port_dispatch is DonationDesk and prompt == "E  Port Mail":
			prompt = "E  Load the Mail Ship" if journey.donated < Journey.Ship.GOAL else "E  Mail Ship   ·   Sailed"
		goal = _campaign_goal(link.goal())
		if polar:
			polar.entry_label.visible = not polar.outside
		if notice==GALLERY_FLOOR and (not _in_gallery() or not prompt.is_empty() or not field.live_count):
			notice_time = 0.0
		if prompt.begins_with("E  Hang ") and prompt!=hud._prompt_text:
			pages.subtitles.dismiss_gallery(voices)
		var requested_route := arcade != null and (arcade.guiding() or arcade.guiding_passage())
		var show_route := playing and (prompt.is_empty() or requested_route)
		pages.arrow.indicate(_hall_bearing(goal) if show_route else Vector2.ZERO,
				requested_route or (hunt!=null and (hunt.placed!=7 or _in_gallery())))
		if prompt.is_empty():
			prompt = link.way_hint(goal)
		# A message that only says the goal or the prompt again is no news.
		if notice_time>0.0 and (OneTask.repeats(goal,notice) or OneTask.repeats(prompt,notice)):
			notice_time = 0.0
		if notice==KEY_SEEN and (not prompt.is_empty() or _in_gallery() or (not lost_key.hint.visible and eye.global_position.distance_to(lost_key.global_position)>3.0)):
			notice_time=0.0
		progress = journey.hotel.unload_progress()
	if save_failed:
		goal = "Save changed   ·   Esc" if journey and journey.records.superseded else "Unsaved   ·   Esc to retry"
	var jet := upgrades.riptide_time>0.0 and not _inside_service()
	var state := str([jet,service.live if _inside_service() else null,goal,tour.removed,tour.bin,tour.cash,streak,notice if notice_time > 0 else "",ceili(boost),ceili(transfer_boost),transfer_armed,charge,cost,recovery_tenths,repeating,key_ready,prompt,progress])
	if hud_key == state:
		return
	hud_key = state
	var total := 3*Service.SIZE if local_job else tour.total()
	var cleaned := total-service.live[0]-service.live[1]-service.live[2] if local_job else tour.removed
	if local_job and service.instruments:
		total = 3
		cleaned = service.completed()
	var tool_name: String = "Rail Collector" if ride.mounted else ("Void Vacuum" if void_ring.active else Tour.TITLES[tour.machine()])
	var motor_line := "%d/4" % tour.motor
	if journey:
		var k := journey.kit
		motor_line = "%d%s/%d" % [k.level("motor"),"½" if k.part_index("motor") else "",k.max_level("motor")]
		if not k.level("motor") and k.motor_steps:
			motor_line = "Tune %d/%d" % [k.motor_steps,k.Trial.TUNE_COST.size()]
		if not ride.mounted:
			tool_name = journey.kit.title()
	var room_index := tour.stage + 2 if journey else tour.stage
	if journey and journey.collection:
		var order_index := Journey.Identity.ORDER.find(journey.current)
		if order_index >= 0:
			room_index = order_index
	var hud_notice := notice if notice_time>0 else ""
	if journey and hud_notice == GARDEN_READY:
		hud_notice = hud_notice.replace("Q",journey.kit.belt.key_label("shock","Shockwave"))
	hud.update({"room_index":room_index, "room":service.title if _inside_service() else ("Arctic Shelf" if _on_ice() else Tour.NAMES[tour.stage]), "objective":goal,
		"foil_earned":journey.kit.foil_earned if journey else 0,
		"cleaned":cleaned, "total":total, "gate_target":0 if local_job else tour.quota(),
		"timed_unload":_unloading(), "unload_progress":progress, "cash":tour.cash,
		"bag":tour.bin,"capacity":tour.capacity(),"tool":"%s   ·   Motor %s" % [tool_name,motor_line],
		"relic":true,"remote":tour.motor>0,"fan":tour.rank>0,"prompt":prompt,"notice":hud_notice})
	hud.says_relics = false
	hud.relic_hint.hide()
	if cleaned > 0 and cleaned * 100 < total:
		hud.progress_pct.text = "<1%"
	hud.cleaned_value.text = short_count(cleaned) + " / " + short_count(total)
	hud.bag_value.text = "FULL" if tour.bin == tour.capacity() else short_count(tour.bin) + " / " + short_count(tour.capacity())
	hud.gate_label.text = "%s left" % num(field.live_count) if field.live_count else "Perfect clear · Mastery"
	if (field.live_count > 0 and field.live_count <= 100 and tour.bin < tour.capacity()
			and not (local_job or _in_gallery() or _on_ice() or ride.mounted) and "F  " not in prompt):
		hud.gate_label.text = Controls.say("%d left   ·   F to find" % field.live_count)
	if _inside_service():
		hud.gate_label.text = "Service job" if cleaned<total else ("Upgrade fitted" if service.claimed else "Passage open")
	elif express_playtest and not field.live_count:
		hud.gate_label.text = "Perfect clear"
	if journey:
		if local_job:
			hud.gate_label.text = Controls.say(_maintenance_hint())
		else:
			hud.gate_label.text = "%s left" % num(field.live_count) if field.live_count else "Floor clean"
		ShiftCounts.apply(hud,cleaned,total,tour.bin,tour.capacity())
		if local_job and service.instruments:
			hud.progress_caption.text = "SOLVED"
			hud.progress_panel.accessibility_name = "%d of 3 activities solved" % cleaned
		hud.lane_panel.hide()
		hud.relic_hint.hide()
		pages.update_strip(playing,scan.visible,local_job,prize_in_view)
		_stow_skills()
		return
	meters[0].value = streak * 25
	meters[1].value = 100.0 * charge / (cost * (2 if tour.elite[2]>=2 else 1))
	burst_label.text = Controls.say("Q %d/%d" % [charge,cost])
	if charge >= cost:
		burst_label.text = Controls.say("Q ×2" if charge >= 2*cost else "Q ×1")
	if repeating:
		burst_label.text = Controls.say("Q HELD")
	elif recovering:
		burst_label.text = Controls.say("Q 0.%ds" % recovery_tenths)
	burst_label.modulate = ThemeKit.TEAL_LIGHT if can_cast else Color.WHITE
	hud.lane_panel.show()
	if ride.mounted and (tour.bin == tour.capacity() or not field.live_count):
		hud.lane_label.text = "Rollers off   ·   Bag full" if tour.bin == tour.capacity() else "Platform clear"
		hud.lane_label.add_theme_color_override("font_color",ThemeKit.AMBER)
		return
	if transfer_boost > 0.0 and not _on_ice():
		hud.lane_label.text = "Easy Empty   +50%   ·   Ready" if transfer_armed else "Easy Empty   +50%%   ·   %ds" % ceili(transfer_boost)
		hud.lane_label.add_theme_color_override("font_color",ThemeKit.AMBER)
		return
	if jet:
		hud.lane_label.text = "Riptide   ·   Reach %s m"%tour.riptide_metres() if journey and journey.collection else "Riptide   ·   Reach +2 m"
		hud.lane_label.add_theme_color_override("font_color",ThemeKit.TEAL_LIGHT)
		return
	if forge and forge.mask == 7:
		# The notice names the discovery. Use the chip for its benefit
		# until the notice expires or is replaced by a different event.
		if key_ready:
			hud.lane_label.text = Controls.say(KEY_HINT)
		elif notice_time>0.0 and (notice==KEY_FORGED or notice==KEY_INSPECTED):
			hud.lane_label.text = "Aimed skills   ·   +1 m"
		else:
			hud.lane_label.text = Controls.say("G   Night Key   ·   Q +1 m")
		hud.lane_label.add_theme_color_override("font_color",ThemeKit.AMBER)
		return
	if ride.mounted:
		hud.lane_label.text = Controls.say("LMB  ·  Rollers ×3" + ("   +%d%%" % (streak*25) if streak else ""))
		hud.lane_label.add_theme_color_override("font_color",ThemeKit.AMBER if streak else ThemeKit.TEAL_LIGHT)
		return
	var action := ["Prestige %d/5" % tour.rank, "Shift  ·  Sprint", "RMB  ·  Wide sweep", "RMB  ·  Vortex", "RMB  ·  Harvest", "RMB  ·  Surge" if boost <= 0 else "Recharging…","RMB  ·  Bellows","RMB  ·  Tide","RMB  ·  Piston ×4" if boost <= 0 else "RMB  ·  Recharge"]
	if _on_ice():
		hud.lane_label.text = "Wind stored" if polar.charged else ("Wind active" if polar.seconds > 0.0 else "Polar expedition")
		return
	if tour.machine() == 2:
		hud.lane_label.text = Controls.say("RMB  ·  Wide +%d%%" % (streak*10) if streak else "RMB  ·  Wide sweep")
	else:
		hud.lane_label.text = Controls.say(action[tour.machine()] + ("   +%d%%" % (streak*25) if streak else ""))
	hud.lane_label.add_theme_color_override("font_color",ThemeKit.AMBER if streak else ThemeKit.TEAL_LIGHT)

func _intake_pose(point: Vector3) -> void:
	if _vacuum_owned() or ride.mounted:
		tool.sweep(0.10)
	else:
		tool.pickup(eye.to_local(point))
		sound.play_effect("paper")

func _sweep(alt: bool, burst := false) -> int:
	if _unloading():
		return 0
	if _inside_service():
		return _service_pull(alt,burst) if _can_draw_paper() else 0
	if _on_ice() or _in_gallery():
		return 0
	var reach := _base_reach(alt)
	var radius := _brush_radius(alt)
	var power := tour.power(chain)
	var was_ready := boost <= 0
	var machine := tour.machine()
	var aurora := alt and machine == 5 and not burst
	var piston_strike := alt and machine == 8 and not burst and was_ready
	var flow := mini(4, int(chain / 6.0))
	var bellows := 0.0
	var direction := -eye.basis.z
	if alt:
		if tour.rank >= 4:
			power *= 2
		match machine:
			2:
				# Crosswind carries more paper as the brush widens. Keep
				# single-target casts and the other machines independent.
				power += power * flow / 10
			5:
				if aurora and was_ready:
					power *= 3
			6:
				# The bellows feed on continuous collection.
				power += int(power * flow * 0.35)
				if not burst:
					bellows = (flow+1)*0.2
			8:
				if piston_strike:
					power *= 4
	# Overdrive increases ordinary intake. The Q card quotes the independent shock cap.
	if journey and not burst:
		power = journey.kit.ordinary_limit(power)
		if press and not alt:
			power = press.pull_limit(power)
	if burst:
		radius = _shock_radius()
	if journey and burst:
		power = journey.kit.shock_power(_shot_context())
	else:
		if burst:
			power *= tour.shock_multiplier()
		# The Conductor's Cam pays back the visit while the hall is still full.
		if service and service.claimed and tour.stage==8:
			power += power/2
		if not journey and transfer_boost > 0.0:
			power += int(power*0.5)
		if polar and polar.seconds > 0.0:
			power += int(power*0.5)
	# The light that has come down in the Aurora hall pulls along.
	if deliveries and not burst and deliveries.show_node.has_method("suction"):
		power *= deliveries.show_node.suction()
		radius = maxf(radius,deliveries.show_node.brush())
	if ride.mounted and not burst:
		power *= 3
		radius = minf(2.25,0.88+tour.radius()*0.44)
	var limit := mini(power,tour.capacity()-tour.bin)
	var core := burst and gallery_bonus
	var count := 0
	var long_pull := false
	var by_material := material_pull!=null and not burst and not ride.mounted and _vacuum_owned()
	if journey and burst:
		var room_left := tour.capacity()-tour.bin
		if ride.mounted:
			count = cast.rollers(field,ride,power,room_left,radius,core)
		else:
			count = cast.pull(field,eye.position,direction,power,room_left,radius,reach,core)
		radius = cast.radius
		if count>0 and material_pull and not ride.mounted:
			material_pull.shock(field.last_hit,radius)
	elif by_material:
		var jet := alt and _riptide_powered()
		count = material_pull.pull(eye.position,direction,power,tour.capacity()-tour.bin,radius,reach,
			jet,tour.riptide_reach() if jet else 0.0)
		if count>0:
			radius = material_pull.radius
			limit = maxi(count,material_pull.limit)
			long_pull = material_pull.far
	else:
		count = ride.pull(field,limit,radius) if ride.mounted else field.pull(eye.position,direction,limit,radius,reach,core)
	# Only a direct hit beyond the ordinary ray can use Riptide. Wild sweep's
	# nearest-piece fallback below keeps its old reach and original rules.
	if count==0 and not by_material and alt and not burst and limit>0 and _riptide_powered() and _riptide_aim(direction,reach).is_finite():
		count = field.pull(eye.position,direction,limit,radius,tour.riptide_reach())
		long_pull = count>0
	if count==0 and not burst and limit>0 and _held_floor_brush(alt):
		count = field.pull_floor(eye.position,direction,limit,radius,reach)
	# Directional tools track the reticle first. Only seek a loose scrap when the ray misses.
	var vortex := alt and machine == 3 and not burst
	var harvest := alt and machine == 4 and not burst
	if count == 0 and not (journey and burst) and not ride.mounted and ((alt and machine >= 3 and not burst) or tour.elite[1] >= 3) and field.live_count and limit > 0:
		var near := field.nearest(eye.position)
		if near.is_finite() and eye.position.distance_to(near)<=reach:
			count = field.pull(eye.position,eye.position.direction_to(near),limit,radius,reach,core)
	if count==0 and limit>0 and not (alt or burst or ride.mounted) and field.fringe and _vacuum_owned():
		var shorter := view.fringe_reach(eye.position,direction,reach)
		if shorter>0.0:
			count = field.pull(eye.position,direction,limit,radius,shorter)
	# Retry a missed brush once. Magnet starts only if the wider pull takes paper.
	var widened := false
	if count == 0 and limit > 0 and not burst and not ride.mounted and journey and Cleaning.can_magnet(journey.kit):
		var belt := journey.kit.belt
		var extended := reach+belt.Passives.EXTRA_REACH
		var wider := radius+belt.Passives.EXTRA_REACH
		if by_material:
			count = material_pull.pull(eye.position,direction,power,tour.capacity()-tour.bin,wider,extended)
		else:
			count = field.pull(eye.position,direction,limit,wider,extended)
		if not count:
			count = field.pull_floor(eye.position,direction,limit,wider,extended)
		if count > 0:
			widened = true
			radius = wider
	if count > 0:
		if not journey:
			transfer_armed = false
		var crossed := tour.removed < tour.quota()
		var held_value := journey.kit.pending() if journey and burst else 0
		if not tour.collect(count):
			push_error("Invalid collection")
			return 0
		if widened:
			journey.kit.belt.effects.fire("magnet",journey.kit.belt.training)
		if journey:
			journey.commit_main_pickup()
		# Flow caps at 24, but the Nautilus keeps breathing with each
		# productive stroke. The incoming scraps use the current width.
		var tide := -1.0
		if long_pull and (machine==7 or (journey and journey.collection)):
			upgrades.jet()
		if alt and machine == 7 and not burst:
			tide = 0.5 + 0.5*sin(tide_phase)
			tide_phase = fposmod(tide_phase + 0.45, TAU)
		if aurora and was_ready:
			boost = 1.2
			sound.aurora_surge()
		elif piston_strike:
			boost = 0.5 if _has_cam() else 0.7
			upgrades.strike_piston(low)
		# Save the spent reward together with the changed columns, including
		# when the same pull crosses quota and checkpoints inside this call.
		var spent_bonus := gallery_bonus and (burst or field.live_count == 0)
		if spent_bonus:
			gallery_bonus = false
		dirty = true
		chain = mini(24, chain + (2 if tour.elite[0]>=2 else 1))
		var before_charge := charge
		if journey:
			journey.kit.record_intake(count,burst)
			if burst:
				journey.pace().record_shock(count)
				pages.show_cast(count,journey.kit.pending()-held_value)
			if press and not alt and not burst:
				press.consume_primary(count)
			link.refresh()
		elif not burst:
			charge = mini(_charge_cost() * (2 if tour.elite[2]>=2 else 1), charge+1)
		grace = 4.0 if tour.elite[0]>=3 else 1.2
		pull_radius = radius
		# Start reserving visual slots before Q becomes available, accounting for Fast Motor.
		# Older 336 ms flights then finish naturally before the first charged shot.
		var finish := material_pull.kind if by_material and not _calm_effects() else Field.Finish.PLAIN
		view.apply_pull(burst,charge >= _charge_cost()-floori(0.336/tour.sweep_interval()),vortex,harvest,aurora and was_ready,bellows,tide,finish)
		if material_pull and not ride.mounted and (by_material or burst):
			paper_response.strike(material_pull)
			paper_hint.receipt(material_pull)
			if material_pull.straining or material_pull.released or material_pull.started \
					or not material_pull.paths.is_empty() or Field.Finish.airborne(material_pull.kind):
				sound.paper_contact(material_pull.kind,material_pull.straining)
		if updraft:
			updraft.refresh()
		if _vacuum_owned():
			upgrades.take_load(count,limit)
		var perfect := tour.removed == tour.total()
		var charged := charge > before_charge and charge % _charge_cost() == 0
		if charged and notice == CHARGE_HINT:
			notice_time = 0.0
		if not journey and charged and afterglow_age < 0.0 and not (ride.mounted and (perfect or tour.bin >= tour.capacity())):
			_shock_feedback("Tap Q   ·   Hold to repeat while sweeping" if _afterglow_available() else "Q   Shockwave ready   ·   Clear a wide circle")
		var sky_changed := _advance_room_show(true, void_ring.active and not burst and playing)
		if sky_changed and not perfect and not (crossed and tour.removed >= tour.quota()):
			_save_during_play()
		score_fx.collect(chain,charged,perfect)
		encore.pickup(field.last_hit,view.ground_material,chain,perfect)
		_intake_pose(field.last_hit)
		reticle.text = "+" + num(count)
		_audio.on_collection(tour, burst, perfect)
		if void_ring.active:
			void_ring.load_level = clampf(float(count)/maxi(1,limit),0.0,1.0)
		_audio.collect_effects(count, limit, ride.mounted, burst, void_ring.active)
		if _vacuum_owned():
			sound.vacuum_pickup(count,limit,alt,burst or (was_ready and boost > 0),tide,piston_strike)
		# Resolve the seal and stamp before automatic transfer checkpoints the
		# winning pull. Never charge the player for discovering the recipe.
		var forged := forge != null and forge.refresh(field)
		var stamped := _temper_cast and burst and tour.stamp_temper(forge.mask)
		if tour.skills[2] == 2 and (perfect or tour.bin == tour.capacity() or (crossed and tour.removed >= tour.quota())):
			_unload(true, false, sky_changed and aurora_show.tier == 2)
		# Match the hotel chime on the pickup that stops work. A paid
		# transfer, a clear, or a held trigger on a full bin has its own feedback.
		if journey and not perfect and tour.bin == tour.capacity():
			sound.play_effect("full")
		if perfect or tour.bin >= tour.capacity():
			afterglow_age = -1.0
		var milestone := (crossed and tour.removed >= tour.quota()) or perfect
		if forged:
			_reveal_seals(burst)
		if journey and not burst and not perfect and journey.kit.belt.ring:
			_smart_sweep(count)
		if (spent_bonus or forged or stamped) and not milestone:
			_save_during_play()
		if milestone and _checkpoint():
			if journey and aurora_show:
				return count
			if journey:
				_message(_all_clean())
				return count
			if not express_playtest:
				gate.refresh(true,tour.full_clear_only())
			_message("Perfect clear   ·   Visit the exit" if perfect else "Door open   ·   Keep sweeping for prestige" if tour.can_earn_prestige_here() else "Door open   ·   Walk to the exit")
	return count
