extends Node
## Connected venue controls. No room moves the camera to suggest an action.
const Journey = preload("res://game/campaign/journey.gd")
const SkillRegistry = preload("res://game/campaign/skill_registry.gd")
const Gallery = preload("res://game/scale/incident_gallery.gd")
const Tour = preload("res://game/scale/tour.gd")
const Door = preload("res://game/campaign/passage_doors.gd")
const Forge = preload("res://game/scale/forge.gd")
const Garden = preload("res://game/scale/garden_pass.gd")
const Station = preload("res://game/scale/service_station.gd")
const PassUI = preload("res://ui/journey_overlay.gd")
const ARCH_DWELL := 0.2
## With one twentieth left the next room is read while the player cleans on.
const NEARLY_CLEAN := 20
const FindOffer = preload("res://game/campaign/find_offer.gd")
var _last_paper := FindOffer.new()
const Scene = "res://main.tscn"
const Card = preload("res://ui/room_card.gd")
const OneTask = preload("res://game/campaign/one_task.gd")
const Options = preload("res://game/options.gd")
const Show = preload("res://game/scale/sunrise_show.gd")
var g
var j: Journey
var equipped := false
var changing := false
var _arch_focus := -1
var _arch_dwell := 0.0

func setup(host, profile: Journey) -> void:
	g = host
	j = profile
	_audio()
	for badge in g.badges:
		badge.hide()
	for meter in g.meters:
		meter.get_parent().hide()

func _audio() -> void:
	var settings := j.hotel.settings
	g.volume = settings.volume
	g.sensitivity = settings.sensitivity
	g.sound.set_level(g.volume)
	g.music.set_level(g.volume)
	g.encore.set_level(g.volume)
	g.score_fx.set_level(g.volume)
	g.arena_chime.set_level(g.volume)
	g.collector_audio.set_level(g.volume)
	g.void_synth.set_level(g.volume)
	g.cleaner.set_level(g.volume * settings.cleaner_gain)
	g.commentator.volume_db = linear_to_db(maxf(0.0001,g.volume * settings.narrator_gain * 0.86))
	g.voices.set_level(g.volume,settings.cleaner_gain,settings.narrator_gain)

func arrive() -> void:
	refresh()
	g._resume()
	j.audio.arrive(g.sound)
	g.dirty = true
	# The way here was saved before the old room went. Behind the card this
	# second save goes to the writer: 0.12 s in one picture otherwise.
	g._checkpoint(Card.live != null)
	g._update_hud()

func refresh() -> void:
	if g.hunt:
		g.hunt.sync()
	if g.press:
		g.press.refresh(g.field)
	g.doors.refresh(j.tour.removed,j.tour.total(),g.hunt!=null and g.hunt.placed==7, g.hunt.hung_count() if g.hunt else 0)
	if j.collection and g.playing and g.notice_time<=0 and not g.ride.mounted and j.kit.count<j.kit.capacity():
		var hint: String = j.fitting_notice()
		if hint:
			g._message(hint)

const ANSWERS := [["Look round: the curtains open",Vector2(-13,0)],["Look round: the chandeliers light up",Vector2.ZERO],
	["Look round: the organ wakes",Vector2(-3.7,-10.8)]]

func placement(id: int) -> void:
	g.voices.place(id)
	g.notice_time = 0.0
	g.gallery_foley.play_exhibit(id,g.volume,true)
	if g.hunt.placed==7 and j.tour.claim_ticket.stamp(j.tour.stage,7):
		g.gallery_bonus = g.field.live_count>0
		j.kit.belt.grant_shock()
		g.encore.hit(1)

# One short reminder on the last 0.05% of a big room. A close action,
# a full bag, a visible scan and an actual portrait lead all win.
func _searchable() -> bool:
	return (g.playing and not changing and not g.save_failed and not g.scan.visible and g.notice_time<=0.0
		and not g.ride.mounted and not g._inside_service() and not g._on_ice() and not g._in_gallery()
		and j.kit.count<j.kit.capacity() and not (g.hunt and g.hunt.has_portrait_lead())
		and not (g.garden_pass and not _arch_goal().is_empty()))

func tick(delta: float) -> void:
	j.tick(delta,not (g._inside_service() or g._on_ice()),g._in_gallery(),g.ride.mounted)
	g.scan.advance(delta)
	var left: int = g.field.live_count
	if left*NEARLY_CLEAN <= j.tour.total():
		var next: int = j.next_room()
		if next <= Journey.LAST:
			Card.prepare(get_tree(),next)
		elif next == Journey.Identity.END:
			Card.prepare(get_tree(),Card.WORKS)
	var limit := floori(j.tour.total()/2000.0)
	var available := left>0 and left<=limit and _searchable() and _context_prompt().is_empty()
	_last_paper.advance_near_end(delta,j.kit,left,available,limit)
	if g.hunt:
		g.hunt.advance(delta,not g.scan.visible and j.kit.count<j.kit.capacity())
	if g.press:
		var opened: bool = g.press.opened
		g.press.tick(delta,g.eye.position)
		if opened != g.press.opened:
			g.dirty = true
	if g.ship:
		g.ship.tick(delta)
	if g.sailing:
		g.sailing.tick(delta)

func checkpoint(background := false) -> bool:
	g.dirty = true
	if g._checkpoint(background):
		return true
	g.pages.failure("Could not save. Your current game is still open.")
	return false

func page(id: String, target := -1) -> void:
	if changing or not g.ready_to_save:
		return
	var suggest := id=="shop" and _last_paper.buying(j.kit,g.field.live_count) and _searchable() and _context_prompt().is_empty()
	if id=="shop":
		_last_paper.dismiss()
	g.scan.clear()
	if g.garden_pass:
		arch_look(0.0,true)
	g._panel(id=="shop",id=="door")
	# Supplies hides the caption and its picture. Preserve the rest of
	# this unique line for the player who requested subtitles.
	g.voices.set_active(id=="shop" and not j.hotel.settings.get("subtitles",true))
	g.overlay.hide()
	g.shopping = id=="shop"
	g.pages.update_strip(false)
	# Written beside the picture: in one go it held the page back by 40 ms.
	var saved := checkpoint(not g.automated)
	var context: Dictionary = g._shot_context() if id=="shop" else {}
	if id=="shop":
		context.cast_radius_bonus = (1.0 if g.forge and g.forge.mask == 7 else 0.0) + (1.0 if g.orbital_clock and g.orbital_clock.awake else 0.0)
	g.pages.show_page(id,target,context,suggest)
	if not saved:
		g.pages.failure("Could not save. Your current game is still open.")

func action(id: String, value: Variant = null) -> void:
	if changing or g.playing:
		return
	match id:
		"resume":
			g._resume()
		"focus":
			g.sound.play_ui(&"ui_focus")
		"back":
			g.sound.play_ui(&"ui_back")
			if g.pages.mode=="settings":
				page("pause")
			else:
				g._resume()
		"settings":
			page(id)
		"buy":
			if g.pages.mode=="shop":
				_buy(value)
		"kit_changed":
			g._refresh_kit()
			refresh()
		"equip_skill":
			g.sound.play_ui(&"ui_focus")
			checkpoint()
			refresh()
		"return_away":
			if g.pages.mode=="pause" and j.can_teleport(int(value)):
				travel(int(value))
		"travel":
			if g.pages.mode=="door" and value==g.pages.target:
				travel(int(value))
		"find_game":
			if g.pages.mode in ["door","pause"] and g.arcade:
				g._resume()
				g.arcade.find_game(true)
		"factory":
			if j.can_enter_factory():
				g.dirty = true
				if not g._checkpoint(Card.comes(get_tree())):
					g.pages.failure("Could not save. The room is still open.")
					return
				changing = true
				g.ready_to_save = false
				g.sound.stop_all()
				var fight: bool = value == Journey.FIGHT and j.can_reach(Journey.FIGHT)
				var settings: Dictionary = j.hotel.settings
				get_tree().set_meta("factory_launch", {
					"mode": "boss" if fight else "valley",
					# Changed in this hall's settings, it counts from the next place on.
					"low": bool(settings.get("low_graphics", g.low)),
					"reduced": bool(settings.get("reduce_motion", false)),
					"volume": float(settings.get("volume", 0.75)),
					"sensitivity": float(settings.get("sensitivity", 1.0)),
					"cleaner_gain": float(settings.get("cleaner_gain", 1.2)),
					"narrator_gain": float(settings.get("narrator_gain", 1.5)),
					"subtitles": bool(settings.get("subtitles", true)),
					"confetti": 0,
					"save_dir": j.profile.root,
					"journey": j,
					"jets": g._riptide_powered(),
					"campaign_return": true,
				})
				Card.go(get_tree(),Card.FACTORY,Card.FIGHT if fight else Card.WORKS,j.travel_saved,_stay_here)
		"donate":
			if g.pages.mode=="freight" and g.ship and g.port_dispatch.endpoint(g.eye.position)==1:
				_send(int(value))
		"title","quit":
			var acknowledged: bool = g.pages.warned_exit(id)
			if g.pages.warned_retired() or checkpoint() or acknowledged:
				if id=="quit":
					g.shutdown()
				else:
					_load_hotel()
			else:
				g.pages.warn_exit(id)
		_:
			if Options.DEFAULTS.has(id) and g.pages.mode=="settings":
				Options.change(get_tree(),j.hotel.settings,id,value)
				_audio()
				g.dirty = true
				if id=="low_graphics":
					g.pages.failure("Light and edges change now, the rest in the next room.")

func _load_hotel(room := 0) -> void:
	changing = true
	g.ready_to_save = false
	g.sound.stop_all()
	Card.go(get_tree(),Scene,room,j.travel_saved,_stay_here)

const NOT_SAVED := "Travel could not be saved. The room is still open."

## The save behind the card failed: the hall goes on, with the reason on screen.
func _stay_here() -> void:
	changing = false
	g.ready_to_save = true
	g.dirty = true
	j.audio.opening = false
	get_tree().remove_meta("journey_session")
	page("door")
	g.pages.failure(NOT_SAVED)

func travel(target: int) -> void:
	if not j.travel(target,g._room_snapshot(),target != Journey.LAST+1 and Card.comes(get_tree())):
		g.pages.failure(NOT_SAVED)
		return
	g.dirty = false
	if target==Journey.LAST+1:
		page("pause")
		g.sound.play_door(&"door_open",1)
		return
	j.audio.opening = true
	g.pages.close()
	g.scan.clear()
	if target<2:
		get_tree().set_meta("journey_session",j)
		_load_hotel(target)
		return
	# New scene lifetime also disposes flyers, glass, optional routes and timers.
	changing = true
	g.ready_to_save = false
	g.sound.stop_all()
	get_tree().set_meta("journey_session",j)
	Card.go(get_tree(),Card.HALL,target,j.travel_saved,_stay_here)

func _buy(id: String) -> void:
	var equipped := j.kit.level("vacuum") > 0
	var accepted := false
	match id:
		"service": accepted = j.kit.claim_service(j.hotel_clean())
		"temper": accepted = j.tour.fit_temper()
		"riptide":
			if g.service and j.tour.stage==7:
				accepted = j.tour.fit_with_pumps(g.service.completed())
		_: accepted = j.buy(id)
	if accepted:
		g._refresh_kit()
		if not equipped and j.kit.level("vacuum"):
			g.sound.play_ui(&"shop_vac_buy")
		elif id=="motor" and (not j.kit.level(id) or j.kit.half(id)):
			g.sound.play_upgrade(4 if j.kit.half(id) else mini(j.kit.motor_steps,4))
		elif id=="motor":
			g.sound.machine_cue(&"motor",j.kit.level(id))
		else:
			var tier := 4 if id in ["temper","riptide"] else clampi(j.kit.level(id),1,4)
			g.sound.play_upgrade(tier)
		var save_started := Time.get_ticks_usec()
		checkpoint()
		g.pages.shop.last_purchase_save_usec = Time.get_ticks_usec() - save_started
	else:
		g.sound.play_ui(&"shop_denied")
	g.pages.shop.refresh()

func _send(requested: int) -> void:
	# The achievement survives a new run. Each ship starts empty.
	var already_earned := j.ship_award
	var accepted := j.contribute(g.ship,requested)
	if not accepted:
		g.pages.port.open_counter(j)
		return
	g.sound.play_effect("unload")
	if not checkpoint():
		g.pages.port.open_counter(j)
		return
	# The counter shows the paper go aboard and then resumes by itself.
	g.pages.port.loaded(accepted)
	if j.ship_award and not already_earned:
		g.encore.hit(1)
		g._message("Achievement   ·   "+Journey.Ship.ACHIEVEMENT)

func use_exit(door: Door) -> void:
	var target: int = g.doors.target(door)
	if not door.unlocked:
		g.sound.play_door(&"door_locked",1.0)
		# The plaque carries the tally. Keep the compass and the next action
		# visible instead of echoing that tally over the door after E.
		if g.field.live_count and not g.hunt:
			g._message("%s pieces left" % g.num(g.field.live_count))
	else:
		Card.prepare(get_tree(),target if target <= Journey.LAST else Card.WORKS)
		page("door",target)

# Once Ember is bare there is no paper left to charge or spend a Q on.
# Let players take an impression at the last seal with a mastered Shockwave.
# This is an optional recipe, never a cast, a payment or a door requirement.
func _cold_forge() -> bool:
	return not g.arcade and g.forge != null and not g.field.live_count and g.forge.mask == 7 \
			and j.tour.temper == Tour.Temper.NONE

func _at_die() -> bool:
	if not _cold_forge():
		return false
	var site := Forge.SITES[2]
	var p: Vector3 = g.eye.global_position
	var aim := Vector3(site.x,0.025,site.y)
	return Vector2(p.x,p.z).distance_to(site)<=2.35 and (-g.eye.global_basis.z).dot(p.direction_to(aim))>0.78

func interact() -> void:
	var p: Vector3 = g.eye.position
	if g.ride.mounted:
		g._unload()
		return
	if g._inside_service():
		if g.service.facing_prize(g.eye) or g.service.at_exit(g.eye):
			g._service_action(KEY_E)
		elif g.arcade:
			g.arcade.try_enter()
		return
	if g._on_ice():
		if g.polar.collect(p):
			g.void_synth.wind()
			g.iris.fire(g.eye,g.polar.ORIGIN+Vector3(g.polar.WEATHER.x,1.55,g.polar.WEATHER.y),g.low,true)
			g._message("Wind stored   ·   Return to the beacon")
		elif g.polar.at_door(p):
			g._polar_crossing()
		return
	if g.hunt and g.hunt.interact(g.eye):
		refresh()
		g.save_beside()
		return
	if g.tidal_crossing and g.tidal_crossing.interact(g.eye):
		return
	if g._in_gallery():
		return
	var door: Door = g.doors.facing(g.eye)
	if door:
		use_exit(door)
	elif _selling_at_station():
		g._unload()
	elif g.arcade and g.arcade.try_enter():
		return
	elif _at_die():
		if j.tour.stamp_temper(g.forge.mask):
			if checkpoint():
				g.forge_show.strike_die()
				g.sound.play_forge(3)
				g._message(g._sunfire_notice())
	elif g.press and g.press.interact(p,-g.eye.global_basis.z):
		g.sound.play_upgrade(1)
		g._message(g.press.notice())
		g.save_beside()
	elif g.port_dispatch and g.port_dispatch.endpoint(p)>=0:
		if g.port_dispatch.endpoint(p)==1:
			page("freight")
		else:
			g._unload(false,true)
	elif g.garden_pass and g.garden_pass.endpoint(p)>=0:
		g._garden_crossing()
	elif g.polar and g.polar.at_door(p):
		g._polar_crossing()
	elif _boarding():
		if g.arcade:
			g.arcade.clear_route()
		g._cross_service()
	elif g._near_station():
		g._unload()
	elif _finale():
		g.aurora_show.farewell.skip()

func key(code: int) -> bool:
	if changing:
		return true
	if code==KEY_ESCAPE or (g.shopping and code==KEY_B):
		if g.playing:
			page("pause")
		else:
			g.pages.back()
		return true
	if not g.playing:
		return false
	# Menus freeze a transfer. Walking away cancels it. Repeated E,
	# equipment actions and abilities cannot replace the pending sale.
	if j.unloading() and code != KEY_B:
		return true
	match code:
		KEY_E:
			interact()
		KEY_B:
			if not g._inside_service() and not g._on_ice() and not g.ride.mounted:
				page("shop")
		KEY_F:
			if not j.kit.level("find"):
				g._message(g.Cleaning.FIND_LOCKED if j.collection else "Find Paper   ·   Available in Supplies")
			elif g._inside_service() or g._on_ice() or g._in_gallery():
				g._message("Use Find on the main floor")
			elif not g._scan_paper():
				g._message("No paper left")
			else:
				_last_paper.dismiss()
				g.sound.play_ui(&"ui_focus")
		KEY_Q,KEY_C,KEY_X:
			var slot_idx := 0 if code == KEY_Q else (1 if code == KEY_C else 2)
			var id := j.kit.belt.equipped_id(slot_idx)
			if id.is_empty() and j.kit.belt.ring:
				g._message(g.Cleaning.EMPTY)
				return true
			if id.is_empty():
				id = "shock" if code == KEY_Q else ("overdrive" if code == KEY_C else "magnet")
			if SkillRegistry.is_plugin(id):
				g._cast_plugin_skill(id)
			elif id == "shock":
				if g._inside_service() and g.service.instruments:
					g._message("Walk to a game   ·   E to play")
				elif not j.kit.level("shock"):
					g._message("Shockwave   ·   Unlock in Supplies")
				elif not g._on_ice() and not g._in_gallery():
					if g._afterglow_available() and g._suction_down() and j.kit.count<j.kit.capacity():
						g.afterglow_age = 0.0
					g._discharge()
			else:
				if g._on_ice() or g._in_gallery() or g._inside_service():
					g._message("Use "+j.kit.LABELS[id]+" on the main floor")
				elif g.ride.mounted and id=="magnet":
					g._message("Step off to use "+j.kit.LABELS[id])
				elif j.kit.level(id) and j.intake_blocked():
					g._message(g.SkillCast.BAG_FULL)
				elif j.kit.belt.activate(id):
					g.sound.machine_cue(StringName(id), mini(j.kit.level(id), 4))
					# Written beside the game: a whole hall takes two frames to save.
					g.dirty = true
					g._save_during_play()
				elif not j.kit.level(id):
					g._message("%s   ·   Unlock in Supplies" % j.kit.LABELS[id])
				elif not j.kit.belt.slot(id).active:
					g._message(g.SkillCast.resting(j.kit.LABELS[id],j.kit.belt.slot(id)))
		KEY_G:
			if g.arcade:
				g.arcade.take_shortcut()
		KEY_J:
			if g.arcade:
				g.arcade.find_game()
				if g.arcade.guiding() and Options.learn(j.hotel.settings,"games"):
					g.dirty = true
		KEY_R:
			pass
		_:
			return false
	return true

# At a shared dock the same E press must have a single predictable result.
func _boarding() -> bool:
	return g.service != null and g._service_dock() and g.service_beacon.facing(g.eye)

func _selling_at_station() -> bool:
	return j.kit.count > 0 and g._near_station() and not _boarding()

func prompt() -> String:
	var action := _context_prompt()
	if not action.is_empty():
		return action
	var hint := _last_paper.hint(j.kit,g.field.live_count)
	if not hint.is_empty() and _searchable():
		# The bottom plate draws keycaps for B and F.
		return hint.replace("  ·  ","  ")
	return ""

func _context_prompt() -> String:
	if j.unloading():
		return Journey.Ledger.UNLOADING
	var p: Vector3 = g.eye.position
	if g.ride.mounted:
		if g._near_station() and j.kit.count:
			return PassUI.sale_prompt(j,true,false) if j.collection else "E  Unload"
		if g.arcade and g.ride.step_off_point().is_finite():
			var mounted_hint: String = g.arcade.mounted_console_prompt()
			if not mounted_hint.is_empty():
				return mounted_hint
		return "V  Step off" if g.ride.step_off_point().is_finite() else "Space  Brake"
	if g._inside_service():
		if g.service.facing_prize(g.eye):
			return "E  Take " + g.service.prize
		if g.service.at_exit(g.eye):
			return "E  Return to the hall"
		return g.arcade.prompt() if g.arcade else ""
	if g._on_ice():
		if g.polar.at_door(p):
			return "E  Return inside"
		if g.polar.at_station(p) and not g.polar.charged and g.polar.seconds<=0:
			return "E  Collect the wind"
		return ""
	var door: Door = g.doors.facing(g.eye)
	if door:
		if door.unlocked:
			return "E  "+door.destination
		if g.hunt:
			# Explain both outstanding conditions where the player tries
			# the door. Once the floor is clear leave room for the compass.
			var scraps: int = g.field.live_count
			if not scraps:
				return ""
			var works: int = 3-g.hunt.hung_count()
			var paper := "1 scrap" if scraps==1 else "%s scraps" % g.num(scraps)
			if works>0:
				return "Clean %s and hang %s" % [paper,"1 portrait" if works==1 else "%d portraits" % works]
			return "Clean %s for %s" % [paper,door.destination]
		if not g.field.live_count:
			return "Clean Ember Foundry first" if _ember_first() else ""
		return "%s left for %s" % [g.short_count(g.field.live_count),door.destination]
	if g.tidal_crossing:
		var sea: String = g.tidal_crossing.prompt(g.eye)
		if sea:
			return sea
	if _selling_at_station():
		var sale: String = PassUI.sale_prompt(j,true) if j.collection else "E  Unload"
		return "V  Collector    "+sale if j.collection and g.parked_collector else sale
	if g.arcade:
		var action: String = g.arcade.prompt()
		if not action.is_empty():
			return action
	if _at_die():
		if j.tour.shock_mastered():
			return "E  Stamp Sunfire   ·   Gold %s rings"%j.kit.belt.key_label("shock","Shockwave")
		return "B  Optional gold rings need Shockwave III" if j.kit.belt.ring else "B  Optional gold rings need Shockwave IV"
	if g.press:
		var text: String = g.press.prompt(p,-g.eye.global_basis.z)
		if text:
			return text
	if g.garden_pass and g.garden_pass.endpoint(p)>=0:
		return "E  Ride to station" if g.garden_pass.endpoint(p)==0 else "E  Ride to North Garden"
	if g.port_dispatch:
		var side: int = g.port_dispatch.endpoint(p)
		if side>=0:
			return "E  Port Mail" if side==1 else ("E  Sell at chute" if j.kit.count else "Bag empty")
	if _boarding():
		return "E  "+g.service.title
	if g.polar and g.polar.at_door(p):
		return "E  Enter Arctic Shelf"
	if g.parked_collector and g.ride.can_board(Vector2(p.x,p.z)):
		return "V  Board Rail Collector"
	if g._near_station():
		if j.collection and g.parked_collector:
			return "V  Call Collector   ·   "+g.pages.supplies_prompt(j)
		return g.pages.supplies_prompt(j)
	if g.hunt:
		var portrait: String = g.hunt.prompt(g.eye)
		if portrait:
			return portrait
	if j.collection and j.kit.count and PassUI.approaching_station(p,-g.eye.global_basis.z,Station.CENTER):
		return PassUI.sale_prompt(j,false)
	if _finale():
		return "E  Skip"
	return ""

# Catch the player's glance at the enamel sign. A short look lights the
# original arch once. The player still walks there and decides whether to ride.
func _has_first_ride() -> bool:
	if j.kit.belt.ring:
		return not g.garden_pass.discovered and not j.kit.belt.garden_claimed and not j.kit.belt.ready("shock")
	return not g.garden_pass.discovered and not j.kit.belt.garden_claimed and (
			not j.kit.level("shock") or j.kit.belt.charge < j.kit.belt.max_charge())

func _visible_arch() -> int:
	if not g.field.live_count or g.scan.visible or g.save_failed:
		return -1
	var side: int = g._closest_arch()
	var stop: Vector2 = Garden.STOPS[side]
	var p: Vector3 = g.eye.position
	var offset := stop - Vector2(p.x,p.z)
	var d := offset.length()
	if d <= Garden.REACH or d > 6.0 or absf(offset.y) < d*0.60:
		return -1
	var faster: bool = side==0 and j.kit.count>0 and d-Garden.REACH+3.0 < g._station_distance()-Station.RANGE
	if not faster and (j.kit.count==j.kit.capacity() or not _has_first_ride()):
		return -1
	var sign := Vector3(stop.x,1.85,stop.y+(0.2 if side==0 else -0.2))
	var ray := sign-p
	var forward: Vector3 = -g.eye.basis.z
	if forward.dot(ray.normalized()) < 0.975 or not prompt().is_empty():
		return -1
	if g.field.obstructed(p,sign) or g.field.aim(p,ray,ray.length()).is_finite():
		return -1
	return side

func arch_look(delta: float, busy: bool) -> void:
	var side := -1 if busy else _visible_arch()
	if side != _arch_focus:
		_arch_focus = side
		_arch_dwell = 0.0
		g.garden_pass.clear_guide()
	if side < 0 or _arch_dwell >= ARCH_DWELL:
		return
	_arch_dwell += delta
	if _arch_dwell >= ARCH_DWELL or is_equal_approx(_arch_dwell,ARCH_DWELL):
		_arch_dwell = ARCH_DWELL
		g.garden_pass.guide(side)

func _arch_goal() -> String:
	var near: int = g.garden_pass.endpoint(g.eye.position)
	var lit: int = g.garden_pass.guide_side
	if near < 0 and lit < 0:
		return ""
	# The loaded counter has priority in the small overlap at the south stop.
	if _selling_at_station() or g.doors.facing(g.eye):
		return ""
	if near < 0 and lit==0 and j.kit.count:
		return g._approach("Station arch",Garden.STOPS[0],Garden.REACH)
	# In a live garden the ride is a way home. The charge comes as a surprise.
	if g.press and g.press.works:
		return ""
	if _has_first_ride() and (near!=1 or j.kit.count<j.kit.capacity()):
		if j.kit.level("shock"):
			return "First ride recharges Shockwave" if j.kit.belt.ring else "First ride charges "+j.kit.belt.key_label("shock","Shockwave")
		return "Ride the arch: a shortcut home"
	return ""

# With a full bag, is the north arch clearly the shorter way to the station?
func _arch_home() -> bool:
	if not g.garden_pass or not g.press or not g.press.works or j.kit.count<j.kit.capacity():
		return false
	var p := Vector2(g.eye.position.x,g.eye.position.z)
	return p.distance_to(Garden.STOPS[0])-Garden.REACH+3.0 < g._station_distance()-Station.RANGE

# The halls return in the sky. Whoever stands at the open door may go.
func _finale() -> bool:
	return g.aurora_show != null and g.aurora_show.farewell and g.aurora_show.farewell.calling() and not g.doors.facing(g.eye)

func guidance() -> Vector2:
	var job := _job()
	# In the Ballroom the way in and out of the gallery comes before the rest.
	if g.hunt and job[2]:
		var direction: Vector2 = g.hunt.guidance(g.eye,not g.scan.visible and j.kit.count<j.kit.capacity())
		if direction != Vector2.ZERO:
			return direction
	return job[1].call() if job[1].is_valid() else Vector2.ZERO

func goal() -> String:
	return _job()[0]

# ---------------------------------------------------------------- One goal
## The one list behind the goal line AND its arrow, so they cannot disagree.
## First the places with rules of their own, then: a running event, a ready
## prize, a full bag, the current job, the exit. See docs/ui-contract.md.
##
## A show joins the list with goal() and, when it has a place to point at,
## waypoint(). It may add rank(): OneTask.Rank.EVENT while something is going
## on that the player should watch or join, PRIZE while something won is ready
## to be taken, else JOB. An empty goal() passes the word on.
##
## Every entry is [words, arrow, on the hall floor].
var _turned := false # Away from the exit since a game was picked.

func _job() -> Array:
	if j.unloading():
		return ["",Callable(),false]
	if g._inside_service():
		return _service_job()
	if g.ride.mounted:
		# An arrival goes on while the player drives. A full bag still comes first.
		var show = g.deliveries.show_node if g.deliveries else null
		if show and show.has_method("riding_goal") and g.field.live_count and j.kit.count<j.kit.capacity():
			var words: String = show.riding_goal()
			if words:
				return _to(words,show.waypoint())
		return [g._collector_goal(),Callable(),false]
	if g._on_ice():
		if g.polar.charged:
			return ["Go back inside: +50% suction",_shelf_way(g.polar.HOME),false]
		if g.polar.seconds>0:
			return ["Return to the beacon",_shelf_way(g.polar.HOME),false]
		return ["Wind gauge between the lamps: +50% suction",_shelf_way(g.polar.WEATHER),false]
	# The stand faces the wall, and the hall answers behind the player. The goal
	# and its arrow lead there, unless the next frame is already in reach.
	var show: Show = g.hunt.ballroom if g.hunt else null
	var answer := show.answering() if show else -1
	if answer >= 0 and not g.hunt.at_frame(g.eye):
		if answer == Show.BULLDOG and show.organ_hidden():
			return ["Step to the opening: the organ wakes",Door.bearing.bind(g.eye,show.organ_spot()),false]
		# Whoever looks into the hall sees two of the chandeliers. An arrow to the
		# middle would only point into the pier between them.
		if answer == 1 and -g.eye.global_basis.z.x < -0.7:
			return [ANSWERS[answer][0],Callable(),false]
		return [ANSWERS[answer][0],Door.bearing.bind(g.eye,ANSWERS[answer][1]),false]
	# The player asked for this way with J. It stays until they are there, and
	# gives way when they come back to the open exit. Asked for at the exit
	# itself, it first has to be seen there.
	var leaving: bool = g.doors.forward.unlocked and g.doors.facing(g.eye) == g.doors.forward
	var guided: bool = g.arcade and g.arcade.guiding()
	_turned = guided and (_turned or not leaving)
	if guided and not (leaving and _turned):
		return _to(g.arcade.guide_goal(),g.arcade.waypoint())
	var sea = g.tidal_crossing
	if sea and sea.leads(g.eye) and not sea.wanted():
		return [sea.goal(),sea.guidance.bind(g.eye),false]
	var bare: bool = not g.field.live_count
	# Whoever stands at the open door has chosen the way out.
	if leaving:
		return ["Go to the lit door: "+_next_title(),Callable(),true]
	var event := _ask(OneTask.Rank.EVENT)
	if event:
		return event
	# Something won takes no bag space.
	if sea and sea.wanted():
		return [sea.goal(),sea.guidance.bind(g.eye),false]
	if g.arcade and g.arcade.prize_goal():
		return _to(g.arcade.prize_goal(),g.arcade.prize_place())
	var prize := _ask(OneTask.Rank.PRIZE)
	if prize:
		return prize
	if not bare:
		if g.garden_pass:
			var ride := _arch_goal()
			if ride:
				return [ride,Callable(),true]
		# Hanging a carried portrait takes no bag space. In the gallery
		# the arrow keeps leading to the stand until both hands are free.
		if j.kit.count==j.kit.capacity() and not (g.hunt and g.hunt.carrying_inside(g.eye)):
			if _arch_home():
				return _to("Ride the arch: short way to the station",Garden.STOPS[0])
			return ["Unload at the station",Callable(),true]
	if g.hunt and g.hunt.placed!=7:
		# The door plaque counts hung works. Keep the job in step with
		# the compass, even when the player turns away from the door.
		return [g.hunt.objective(g.eye),g.doors.guidance.bind(g.eye) if bare else Callable(),true]
	if bare:
		if _cold_forge() and j.tour.shock_mastered() and not g.doors.facing(g.eye):
			return ["Stamp Shockwave at III: gold rings",
				Callable() if _at_die() else Door.bearing.bind(g.eye,Forge.SITES[2]),true]
		if _ember_first():
			return ["Clean Ember Foundry: it opens this door",Callable(),true]
		return ["Go to the lit door: "+_next_title(),g.doors.guidance.bind(g.eye),true]
	return _floor_job()

## An old save can have a clean Pavilion and a Foundry still full of paper.
func _ember_first() -> bool:
	return j.collection and j.current == Journey.Activities.ORBIT and not g.doors.forward.unlocked

## The shelf is a place of its own, far from the hall's origin.
func _shelf_way(place: Vector2) -> Callable:
	return Door.bearing.bind(g.eye,Vector2(g.polar.ORIGIN.x,g.polar.ORIGIN.z)+place)

func _to(text: String, place: Vector2) -> Array:
	return [text,Door.bearing.bind(g.eye,place) if place.is_finite() else Callable(),true]

## A star in plain view needs no arrow. Up in the picture the arrow would only
## point at the sun, which is gold too.
static func _star_way(eye: Camera3D, field, star: Vector3) -> Vector2:
	if not eye.is_position_behind(star):
		var view := eye.get_viewport().get_visible_rect().size
		var spot := eye.unproject_position(star)/view
		var way := (star-eye.global_position)*0.96
		if Rect2(0.06,0.10,0.88,0.80).has_point(spot) \
				and not field.aim(eye.global_position,way,way.length()).is_finite():
			return Vector2.ZERO
	return Door.bearing(eye,Vector2(star.x,star.z))

func _service_job() -> Array:
	if g.arcade and g.service.instruments:
		return _to(g.arcade.passage_goal(),g.service.next_stop(g.eye.position))
	var way := Door.bearing.bind(g.eye,g.service.next_stop(g.eye.position)) if g.service.instruments else Callable()
	if g.service.claimed:
		return [g.service.reward,way,false]
	var n: int = g.service.completed()
	return ["Find "+g.service.prize if n==3 else g.service.clue if g.service.instruments else g.service.clue+"   %d/3" % n,way,false]

## The shows of this hall that speak through goal(), waypoint() and rank().
func _shows() -> Array:
	return [g.deliveries.show_node if g.deliveries else null,g.press if g.press and g.press.works else null,g.aurora_show,g.sailing]

func _ask(rank: int) -> Array:
	for show in _shows():
		if show and show.has_method("goal") and _rank(show) == rank and _open(show,rank):
			var entry := _entry(show)
			if entry:
				return entry
	return []

## A load asks for sweeping: not on a bare floor, and a full bag takes no more.
func _open(show, rank: int) -> bool:
	return rank != OneTask.Rank.EVENT or not g.deliveries or show != g.deliveries.show_node \
			or (g.field.live_count and j.kit.count < j.kit.capacity())

func _rank(show) -> int:
	if show.has_method("rank"):
		return show.rank()
	# A load on its way is an event without the show saying so.
	return OneTask.Rank.EVENT if g.deliveries and show == g.deliveries.show_node and g.deliveries.active() else OneTask.Rank.JOB

func _entry(show) -> Array:
	var text: String = show.goal()
	if text.is_empty():
		return []
	return _to(text,show.waypoint() if show.has_method("waypoint") else Vector2.INF)

## The work that is left on the floor, one after another.
func _floor_job() -> Array:
	if g.deliveries and g.deliveries.show_node.has_method("goal"):
		var job := _entry(g.deliveries.show_node)
		if job:
			return job
	if g.press:
		if g.press.works:
			var task := _entry(g.press)
			if task:
				return task
		elif g.press.pulls_left:
			return ["Juice: stronger pull   ·   %d left" % g.press.pulls_left,Callable(),true]
		elif not g.press.opened:
			return ["Uncover the juice bar: a stronger pull",Callable(),true]
	var text := ""
	if g.port_dispatch and j.donated and j.donated<Journey.Ship.GOAL:
		text = "Load the Mail Ship: it sails at 500k   ·   %s" % g.short_count(j.donated)
	elif g.arena_show and not g.arena_show.discovered:
		text = "Chain 24 pulls: light show   ·   %d/%d" % [g.arena_show.hits,g.arena_show.TARGET]
	elif g.orbital_clock and not g.orbital_clock.awake:
		var star: Vector3 = g.orbital_clock.live_star(g.field,g.eye.position)
		return ["Dig out the gold stars: wake the clock",
				_star_way.bind(g.eye,g.field,star) if star.is_finite() else Callable(),true]
	elif g.aurora_show and g.aurora_show.tier<g.aurora_show.STEPS.size():
		text = g.aurora_show.goal(g.field.waves > 0)
	elif g.forge and g.forge.mask != 7:
		text = "Clear the diamonds: aimed skills +1 m   ·   %d/3" % g.forge.count_lit()
	elif g.sailing and g.sailing.reporting() and g.sailing.goal():
		text = g.sailing.goal()
	elif g.arcade and g.arcade.forge_goal():
		text = g.arcade.forge_goal()
	elif g.arcade and g.arcade.game_goal():
		text = g.arcade.game_goal()
	elif g.service and not g.service.claimed:
		text = ("Claim the %s: %s" % [g.service.prize,g.service.reward] if g.annex_retired
			else "Enter %s: %s" % [g.service.title,g.service.reward])
	elif g.sailing and g.sailing.goal():
		text = g.sailing.goal()
	else:
		text = "Clean the floor: open "+_next_title()
	return [text,Callable(),true]

func _next_title() -> String:
	return "Confetti Works" if j.next_room()==Journey.Identity.END else j.title(j.next_room())

const GAMES_HINT := "J  Way to the games"
const WAY_HINT := "J  Show the way"
var _way_goal := ""
var _way_until := 0

## While the goal is a game, tell a new player once how to be led there.
func way_hint(goal_text: String) -> String:
	var beside := goal_text.begins_with("Clear the last")
	if not g.playing or not g.arcade or g.arcade.guiding() or not (beside or goal_text==g.arcade.game_goal()) \
			or goal_text.is_empty() or Options.learned(j.hotel.settings,"games"):
		return ""
	if beside:
		# The number in it counts down. The hint keeps its ten seconds.
		goal_text = "Clear the last"
	if goal_text!=_way_goal:
		_way_goal = goal_text
		_way_until = Time.get_ticks_msec()+10000
	return GAMES_HINT if beside and Time.get_ticks_msec()<_way_until else WAY_HINT if Time.get_ticks_msec()<_way_until else ""
