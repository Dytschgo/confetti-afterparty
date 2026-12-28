extends SceneTree
## Wave 11 hard gate: Swappable Skill Registry, 3-slot AbilityBelt swapping &
## persistence, Annihilator 6-stage escalation (radius/power/cooldown/bag deposit),
## AnnihilatorVfx 6-stage construction & reduced-motion stepping, Shop swap UI,
## and custom Art-Deco skill PNG + 6 ElevenLabs SFX WAV assets.

const Fixture = preload("res://verify/focused/fixture.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const Belt = preload("res://game/campaign/ability_belt.gd")
const Kit = preload("res://game/campaign/supplies.gd")
const Journey = preload("res://game/campaign/journey.gd")
const PaperField = preload("res://game/paper_field.gd")
const AnnihilatorBehavior = preload("res://game/campaign/skills/annihilator_behavior.gd")
const AnnihilatorVfx = preload("res://game/campaign/skills/annihilator_vfx.gd")
const Shop = preload("res://ui/campaign_shop.gd")
const Strip = preload("res://ui/ability_strip.gd")
const HUD = preload("res://ui/hud.gd")
const BossUltraMgr = preload("res://game/factory/boss/boss_ultra_manager.gd")
const Sounds = preload("res://game/sounds.gd")

var t := Fixture.new("wave11-swappable-skills-annihilator")

class Practice extends Journey:
	func checkpoint(_snap: Dictionary = {}, _background := false, _urgent := false) -> bool:
		return true

func _training_profile() -> Practice:
	var j := Practice.new()
	j.collection = true
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819,"")
	j.kit = Kit.new(true)
	j.tour.kit = j.kit
	j.tour.upgrades = j.kit.levels
	j.kit.cash = 100000
	j.kit.buy("vacuum")
	for room in Journey.Identity.ORDER:
		j.clocks[room].commit(Journey.TOTALS[room])
	j.rooms["2"] = {"gallery_mask":7}
	var games = Journey.Activities
	for room in games.DIRECT+games.PARTS.keys():
		j.rooms[str(room)] = {games.field(room):games.ALL}
	j.race_gold = true
	t.check(j.train_skill("find"),"training profile unlocks Find")
	return j

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	_test_registry()
	_test_belt_swapping_and_persistence()
	_test_relay_binding()
	_test_supplies_and_annihilator_progression()
	_test_behavior_hotel_bag_deposit()
	_test_mapped_drone_targets()
	_test_sparse_prism()
	await _test_vfx_six_stages()
	await _test_epic_blender_skills()
	_test_prism_sightline()
	_test_cast_clearance()
	await _test_boss_giga_ultras()
	await _test_shop_and_strip_ui()
	await _test_skill_offers()
	_test_cast_preparation()
	await _test_interrupted_prefetch()
	_test_shared_cast_rules()
	await _test_shop_stage()
	_test_assets()
	await _test_cast_mix()
	t.finish(self)

func _test_mapped_drone_targets() -> void:
	const Drones = preload("res://game/campaign/skills/typhoon_drones_behavior.gd")
	var field := Journey.Field.new()
	if not t.check(field.setup_hall(5,0,{},true,true), "build the 100M Aurora field for a swarm"):
		return
	var eye := Vector3(-0.3,3.2,4.6)
	var center := Vector2(eye.x,eye.z)
	for reach: float in [4.9,60.0]:
		var expected := {}
		for i in field.remaining.size():
			var point := field.centers[i]
			if field.remaining[i] > 0 and point.y >= field.open_min_z and center.distance_squared_to(point) <= reach*reach:
				Drones._record(expected,point,field.remaining[i] * field.rise,field.remaining[i])
		var targets := Drones.find_swarm_targets_tour(field,eye,6,reach)
		t.check(not targets.is_empty() and targets == Drones._choose(expected,6,field),
			"row scans preserve exact crest positions, tie order, range and shutter limits")
		field.open_min_z = -1.7
		for i in range(0,field.remaining.size(),3):
			field.live_count -= field.remaining[i]
			field.remaining[i] = 0

func _test_sparse_prism() -> void:
	const Prism = preload("res://game/campaign/skills/prism_ricochet_behavior.gd")
	var field := Journey.Field.new()
	if not t.check(field.setup_hall(0,0,{},true,true), "build the Ballroom for sparse Ricochet"):
		return
	var target := Vector2(3.7,3.7)
	for c in field.remaining.size():
		if c % 347 != 0 and field.centers[c].distance_to(target) > 0.6:
			field.live_count -= field.remaining[c]
			field.remaining[c] = 0
	var eye := Vector3(0,1.64,8)
	var aim := Vector3(target.x,maxf(field.height(target)-0.08,0.02),target.y)
	var before := field.live_count
	var result := Prism.execute_tour(field,eye,eye.direction_to(aim),6,375000,1000000)
	var paid := 0
	for i in range(2,field.taken.size(),3):
		paid += field.taken[i]
	t.check(result.chain.size() == 14 and paid == result.taken and paid == before-field.live_count
			and field.live_count > 0, "a sparse chain counts each collected range exactly once across all fourteen hits")
	# The visible tile can be empty while paper from a displaced stack remains.
	var host := -1
	for slot in field.links.size():
		if field.links[slot] > 0 and field.centers[slot].length() > 2.0:
			host = slot
			break
	if not t.check(host >= 0, "Ballroom has a receiving tile beyond minimum hop range"):
		return
	var source := field.links[host]-1
	field.remaining.fill(0)
	field.remaining[source] = 1
	field.live_count = 1
	var slots := Prism._occupied_slots(field)
	var chain: Array[Vector3] = [Vector3.ZERO]
	var hop := Prism._tour_target(field,chain,18.0,eye,slots)
	t.check(slots.has(host) and hop.is_finite() and Vector2(hop.x,hop.z) == field.centers[source],
			"an empty host still resolves its displaced paper")
	field.remaining[source] = 0
	field.live_count = 0
	t.check(not Prism._tour_target(field,chain,18.0,eye,slots).is_finite(),
			"an earlier hop can empty a tile without leaving a phantom target")

func _test_cast_mix() -> void:
	var sound := Sounds.new()
	root.add_child(sound)
	sound.set_process(false)
	sound.set_active(true)
	for id: String in Sounds.CAST_ACCENTS:
		for tier in range(1, 7):
			sound.play_skill_sfx(id, tier)
			var voice: AudioStreamPlayer = sound._world.back()
			var layers := voice.stream as AudioStreamSynchronized
			var synced := false
			if layers and layers.stream_count == 2 and layers.get_sync_stream(0) == Sounds.CAST_ACCENTS[id]:
				var duration := layers.get_sync_stream(0).get_length() / voice.pitch_scale
				synced = is_equal_approx(voice.pitch_scale, 1.0) if id == "typhoon_drones" \
					else absf(duration - Skills.cast_duration(id, tier)) < 0.01
			t.check(synced and voice.playing and layers.get_sync_stream(1) == load("res://assets/audio/skills/%s_t%d.wav" % [id, tier])
					and layers.get_sync_stream_volume(1) <= -18.0, "%s tier %d uses one synchronized impact and original texture" % [id, tier])
	var current: AudioStreamPlayer = sound._world.back()
	var plain := current.volume_db
	sound.set_voice_active(true)
	sound._process(0.1)
	t.check(current.volume_db < plain - 8.0, "dialogue ducks both cast layers")
	sound.set_active(false)
	t.check(current.stream_paused, "pause freezes the cast sound")
	sound.set_active(true)
	t.check(not current.stream_paused, "the same cast resumes without restarting")
	sound.set_level(0.0)
	t.check(current.volume_db < -75.0 and sound._world.size() == Sounds.WORLD_VOICE_CAP, "mute covers both layers without growing the pool")
	sound.stop_all()
	sound.set_process(false)
	await Sounds.drain(self)
	sound.queue_free()
	await process_frame

func _test_registry() -> void:
	Skills.reset_defaults()
	Skills.Vfx.prepare_shaders()
	for id in Skills.plugin_ids():
		var model := str(Skills.CAST_MODELS.get(id, ""))
		var script := load(Skills.spec(id).vfx_script) as Script
		t.check(model in script.get_script_constant_map().values() and ResourceLoader.exists(model, "PackedScene"),
			"%s prepares the same model its live cast instantiates" % id)
		if script.has_method("prepare_shaders"):
			script.call("prepare_shaders")
	var drone := preload("res://game/campaign/skills/typhoon_drones_vfx.gd")
	var train := preload("res://game/campaign/skills/phantom_express_vfx.gd")
	for source: String in [Skills.Vfx.BEAM, Skills.Vfx.REFRACTION, drone.EYE, train.CLIP, train._glass]:
		var cached := Skills.Vfx._programs.get(source) as Shader
		var prefix := Skills.Vfx.COMMON if source == Skills.Vfx.BEAM else ""
		var a := Skills.Vfx.make_material(source, prefix)
		var b := Skills.Vfx.make_material(source, prefix)
		t.check(cached != null and a.shader == cached and b.shader == cached and a != b,
				"prepared programs survive repeated casts without sharing material uniforms")
	t.check(Skills.has_skill("shock") and Skills.has_skill("overdrive") and Skills.has_skill("magnet"),
		"built-in skills registered")
	t.check(Skills.has_skill("annihilator") and Skills.is_plugin("annihilator"),
		"annihilator registered as plugin skill")
	t.check(Skills.max_stage("annihilator") == 6, "annihilator has 6 stages")
	var prev_r := 0.0
	var prev_m := 0
	var prev_cd := 999.0
	for stage in range(1, 7):
		var r := Skills.stage_radius("annihilator", stage)
		var m := Skills.stage_multiplier("annihilator", stage)
		var cd := Skills.stage_cooldown("annihilator", stage)
		var nm := Skills.stage_name("annihilator", stage)
		t.check(r > prev_r, "annihilator stage %d radius escalates (%.1f > %.1f)" % [stage, r, prev_r])
		t.check(m > prev_m, "annihilator stage %d multiplier escalates (%d > %d)" % [stage, m, prev_m])
		t.check(cd < prev_cd and cd >= Skills.MIN_COOLDOWN, "annihilator stage %d cooldown improves (%.1f < %.1f)" % [stage, cd, prev_cd])
		t.check(not nm.is_empty(), "annihilator stage %d has name: %s" % [stage, nm])
		prev_r = r
		prev_m = m
		prev_cd = cd
	# Dynamic drop-in / drop-out skill test
	var ok := Skills.register({
		"id": "temp_comet",
		"plugin": true,
		"name": "Comet",
		"max_stage": 2,
		"costs": [100, 500],
		"cooldowns": [0.0, 8.0, 6.0],
		"radii": [0.0, 3.0, 5.0],
		"multipliers": [0, 10, 20],
		"stage_names": ["", "Spark", "Meteor"],
	})
	t.check(ok and Skills.has_skill("temp_comet") and Skills.is_plugin("temp_comet"), "custom drop-in skill registers cleanly")
	t.check(Skills.unregister("temp_comet") and not Skills.has_skill("temp_comet"), "custom skill unregisters cleanly")
	t.check(not Skills.unregister("shock"), "built-in skill refuses casual unregister")
	Skills.reset_defaults()

func _test_belt_swapping_and_persistence() -> void:
	var b := Belt.new()
	b.collection = true
	var default_snap := b.snapshot()
	t.check(not default_snap.has("equipped") and not default_snap.has("skill_levels"),
		"default belt snapshot stays byte-compatible with legacy tests")
	t.check(b.equipped_ids() == ["shock", "overdrive", "magnet"], "default slots are Q=shock C=overdrive X=magnet")
	t.check(not b.equip(0, "annihilator"), "cannot equip unowned plugin skill")
	t.check(b.set_skill_level("annihilator", 1), "unlocking annihilator stage 1 succeeds")
	t.check(b.equipped_id(0) == "annihilator" and b.slot_for("annihilator") == 0,
		"first plugin unlock auto-equips into first unowned slot (Q)")
	# Swap to C (slot 1), then X (slot 2), ensuring no duplicate bindings
	t.check(b.equip(1, "annihilator") and b.equipped_id(1) == "annihilator" and b.equipped_id(0) == "overdrive",
		"swapping annihilator into C swaps existing occupants cleanly")
	t.check(b.equip(2, "annihilator") and b.equipped_id(2) == "annihilator" and b.equipped_id(1) == "magnet",
		"swapping annihilator into X preserves unique 3 slots")
	t.check(b.ready("annihilator") and b.activate_skill("annihilator"), "ready plugin skill activates cleanly")
	t.check(not b.ready("annihilator") and b.slot("annihilator").seconds > 69.0, "plugin skill enters cooldown")
	b.tick(4.0)
	t.check(absf(b.slot("annihilator").seconds - 66.0) < 0.05, "plugin skill cooldown ticks accurately")
	var snap := b.snapshot()
	t.check(snap.has("equipped") and snap.has("skill_levels") and snap.has("skill_timers"),
		"modified belt snapshot includes plugin state")
	var restored := Belt.new()
	restored.collection = true
	t.check(restored.restore(snap), "belt restores modified plugin snapshot cleanly")
	t.check(restored.equipped_ids() == b.equipped_ids() and restored.skill_level("annihilator") == 1,
		"restored belt preserves slots and stage")
	t.check(absf(restored.slot("annihilator").seconds - 66.0) < 0.05, "restored belt preserves live cooldown")
	restored.tick(66.5)
	t.check(restored.ready("annihilator"), "cooldown finishes cleanly to ready")

func _test_relay_binding() -> void:
	const Hall = preload("res://game/scale/grand_tour.gd")
	var hall := Hall.new()
	hall.automated = true
	hall.origin_path = t.work_dir("relay")
	root.add_child(hall)
	t.check(hall._shock_key() == KEY_Q and "Q repeats" in hall._relay_hint(), "standalone Tour keeps Q")
	hall.journey = Journey.new()
	hall.journey.kit = Kit.new(true)
	t.check(not hall._afterglow_available() and "Link Typhoon" in hall._relay_hint(),"the ring never recommends manual Shockwave")
	hall.journey.kit = Kit.new()
	var kit := hall.journey.kit
	kit.cash = 100000
	t.check("Unlock Shockwave" in hall._relay_hint() and kit.buy("vacuum") and kit.buy("shock"), "relay explains the missing unlock")
	for slot in [1,2,0]:
		var key: String = ["Q","C","X"][slot]
		t.check(kit.belt.equip(slot,"shock") and hall._shock_key() == [KEY_Q,KEY_C,KEY_X][slot]
				and (key+" repeats") in hall._relay_hint() and "Aimed skills reach" in hall._key_notice(),
				"relay uses the current "+key+" binding, the Night Key names every aimed skill")
		var up := InputEventKey.new()
		up.keycode = KEY_Q if slot != 0 else KEY_X
		hall.afterglow_age = 0.4
		hall._input(up)
		t.check(hall.afterglow_age > 0.0,"an unrelated key release cannot cancel the relay")
		up.keycode = hall._shock_key()
		hall._input(up)
		t.check(hall.afterglow_age < 0.0,"releasing "+key+" ends a remapped hold")
	t.check(kit.buy("overdrive") and kit.buy("magnet") and kit.belt.set_skill_level("annihilator",1)
			and kit.belt.equip(0,"annihilator"),"replace Shockwave on a full belt")
	t.check(hall._shock_key() == KEY_NONE and "Equip Shockwave" in hall._relay_hint(),
			"an unequipped Shockwave never suggests holding a plug-in key")
	hall.journey = null
	hall.free()

func _test_supplies_and_annihilator_progression() -> void:
	var j := _training_profile()
	var k := j.kit
	t.check(k.max_level("annihilator")==6,"kit reports 6 annihilator stages")
	t.check(k.price("annihilator")==-1 and not k.buy("annihilator"),"a rich player cannot buy a cash stage")
	var cash := k.cash
	for stage in range(1,7):
		var sp := j.skill_points()
		t.check(j.train_skill("annihilator") and k.level("annihilator")==stage and k.cash==cash and j.skill_points()==sp-stage,
				"can train annihilator stage %d"%stage)
	t.check(k.price("annihilator") == -1 and not k.buy("annihilator"), "annihilator maxes cleanly at stage 6")
	t.check(absf(k.skill_radius("annihilator") - 9.8) < 0.01, "stage 6 radius is 9.8 m")
	k.items["lens"] = true
	t.check(absf(k.skill_radius("annihilator") - 10.8) < 0.01, "lens adds +1.0 m to skill radius")
	var snap := k.snapshot()
	var k2 := Kit.new(true)
	k2.items = k.items.duplicate()
	t.check(k2.restore(snap) and k2.level("annihilator") == 6 and k2.belt.slot_for("annihilator") == 0,
		"full kit round-trip preserves annihilator stage 6 & Q slot")

func _test_behavior_hotel_bag_deposit() -> void:
	var j := Journey.new()
	j.collection = true
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819, "")
	j.kit = Kit.new(true)
	j.tour.kit = j.kit
	j.tour.upgrades = j.kit.levels
	j.hotel.kit = j.kit
	var field = j.hotel.fields[0]
	var before: int = field.left
	t.check(before > 50, "hotel lobby field populated with confetti (%d)" % before)
	var p: Vector2 = field.points[0]
	var hit := Vector3(p.x, 0.02, p.y)
	var r1 := AnnihilatorBehavior.execute_hotel(field, hit, 16, j.kit.capacity() - j.kit.count, 2.6, j.hotel, Vector3(p.x, 1.6, p.y + 2.0))
	t.check(r1.ok and r1.taken > 0 and r1.taken <= 16 and field.left == before - r1.taken and j.kit.count == r1.taken,
		"stage 1 annihilator removes confetti & deposits directly into bag (%d taken, bag=%d)" % [r1.taken, j.kit.count])
	var r_full := AnnihilatorBehavior.execute_hotel(field, hit, 100, 0, 9.8, j.hotel, Vector3(p.x, 1.6, p.y + 2.0))
	t.check(not r_full.ok and r_full.reason == "Bag full", "respects full bag")

func _test_vfx_six_stages() -> void:
	var root_3d := Node3D.new()
	root.add_child(root_3d)
	var prev_nodes := 0
	for tier in range(1, 7):
		var r := Skills.stage_radius("annihilator", tier)
		var vfx := AnnihilatorVfx.spawn(root_3d, Vector3(0, 0.02, 0), tier, r, Vector3(0, 1.5, 4.0), false)
		vfx.auto_free = false
		vfx.set_process(false)
		vfx.step_visual(vfx.duration * 0.35)
		var n := vfx.active_node_count()
		t.check(n >= prev_nodes and n > 0, "tier %d VFX builds escalating geometry (%d nodes)" % [tier, n])
		prev_nodes = n
		vfx.queue_free()
	# Reduced motion check
	var rm := AnnihilatorVfx.spawn(root_3d, Vector3.ZERO, 6, 9.8, Vector3(0, 1.5, 4.0), true)
	rm.auto_free = false
	rm.set_process(false)
	rm.step_visual(rm.duration * 0.4)
	t.check(rm.reduced_motion and rm.camera_shake_intensity() == 0.0, "reduced motion suppresses shake cleanly")
	rm.queue_free()
	root_3d.queue_free()
	await process_frame

func _test_prism_sightline() -> void:
	const Prism = preload("res://game/campaign/skills/prism_ricochet_vfx.gd")
	var room := Node3D.new()
	root.add_child(room)
	var eye := Camera3D.new()
	room.add_child(eye)
	eye.make_current()
	var hit := Vector3(-2.45, 0.6, 7.95)
	var single: Array[Vector3] = [hit]
	for calm in [false, true]:
		eye.position = Vector3(0, 1.64, 8)
		var beam := Prism.spawn(room, hit, 6, 4.0, eye.position - Vector3.UP * 0.35, calm)
		beam.set_chain_points(single)
		beam.step_visual(0.34)
		t.check(beam._relays.size() == 1 and beam._points == [Vector3.ZERO]
				and beam._relays.front().global_position.is_equal_approx(hit),
				"filling a bag on the first hit never invents a spiral of extra targets")
		t.check(beam._relays.front().visible and beam._relays.front().scale.y < 0.64
				and beam._sparks.visible_instance_count <= 28,
				"close prism stays below the eye and only emits one relay's sparks")
		eye.position = hit + Vector3.UP
		beam.step_visual(0.42)
		t.check(not beam._relays.front().visible and beam._tips[0].is_zero_approx(),
				"walking through a lens cannot put the camera inside it")
		eye.position += Vector3.BACK * 7.0
		beam.step_visual(0.48)
		t.check(beam._relays.front().visible and beam._relays.front().scale.y > 1.0,
				"distant crystals retain full size even with reduced motion")
		beam.free()
	room.free()

func _test_cast_clearance() -> void:
	var room := Node3D.new()
	root.add_child(room)
	var camera := Camera3D.new()
	room.add_child(camera)
	camera.make_current()
	var floor_point := Vector3(-4, 0.5, 7)
	for calm in [false, true]:
		for id in ["chrono_singularity", "solar_guillotine", "annihilator", "typhoon_drones"]:
			camera.position = floor_point + Vector3(0, 1.64, 0.5)
			var cast := Skills.spawn_vfx(id, room, floor_point, 6, 9.0, camera.position, calm)
			var at_peak: float = cast.duration * 0.4
			cast.step_visual(0.06 if id == "typhoon_drones" else at_peak)
			var light: float = 0.0
			match id:
				"chrono_singularity":
					var core: MeshInstance3D = cast._parts.front()
					t.check(core.scale.x * 4.4 < core.global_position.distance_to(camera.position),
							"the camera stays outside the cage and its orbiting pylons")
				"solar_guillotine":
					t.check(cast._blade.scale.x < 0.2, "the descending blade clears a walking camera")
				"annihilator":
					light = cast._light.light_energy
				"typhoon_drones":
					t.check(is_zero_approx(cast._cone.get_shader_parameter("u_alpha")),
							"six overlapping launch cones do not flash at the viewer")
			camera.position += Vector3.BACK * 14.0
			cast.step_visual(0.42 if id == "typhoon_drones" else at_peak)
			match id:
				"chrono_singularity":
					t.check(cast._parts.front().scale.x > 1.0, "the distant clock is fully deployed")
				"solar_guillotine":
					t.check(cast._blade.scale.x > 1.0, "the distant sword retains its full size")
				"annihilator":
					t.check(light > 0.0 and cast._light.light_energy > 3.0 * light,
							"the laser softens only at close range")
				"typhoon_drones":
					t.check(cast._cone.get_shader_parameter("u_alpha") > 0.3,
							"collection beams light up once the drones spread out")
			cast.free()
	room.free()

func _test_fleet_clock(fleet: TyphoonDronesVfx) -> void:
	var targets: Array[Vector3] = []
	for i in fleet.tier:
		targets.append(Vector3(i * 2.0,1.0,0.0))
	var received: Array[Vector3] = []
	var state := {"active":true,"searches":0}
	var finder := func():
		state.searches += 1
		return targets
	var hit := func(point: Vector3):
		received.append(point)
		return {"taken":1,"stop":false}
	fleet.step_visual(0.0)
	fleet.attach_live_collector(hit, finder, Callable(), func(): return state.active)
	fleet._process(0.37)
	t.check(received.size() == 1 and received[0].is_equal_approx(targets[0]),
			"one intake starts each tier without a six-drone frame")
	state.active = false
	fleet._process(2.0)
	state.active = true
	fleet._process(0.12)
	t.check(received.size() == fleet.tier and state.searches == 1 and is_equal_approx(fleet.elapsed,0.49),
			"pause preserves the exact next drone and its targets")
	fleet._process(fleet.duration)
	var complete := received.size() == fleet.tier * floori(fleet.duration / fleet.PERIOD)
	for i in received.size():
		complete = complete and received[i].is_equal_approx(targets[i % fleet.tier])
	t.check(complete, "every tier %d pulse lands in order through expiry" % fleet.tier)
	if fleet.tier == 6:
		fleet.step_visual(0.0)
		received.clear()
		state.searches = 0
		fleet.attach_live_collector(func(point: Vector3):
			received.append(point)
			return {"taken":0 if received.size() == 1 else 1}, finder)
		fleet._process(0.37)
		targets[0] += Vector3.FORWARD * 3.0
		t.check(state.searches == 1, "a depleted pile waits until the rest of this volley lands")
		fleet._process(0.48)
		t.check(state.searches == 2 and received.size() == 12 and received.slice(6) == targets,
				"one new search retasks just the empty intake on the next pass")
		fleet.step_visual(0.0)
		received.clear()
		fleet.attach_live_collector(func(point:Vector3):
			received.append(point)
			return {"taken":1,"stop":received.size() == 3}, finder)
		fleet._process(0.41)
		fleet._process(0.5)
		t.check(received.size() == 3, "a full bag stops the remaining three drones immediately")

func _test_epic_blender_skills() -> void:
	var root_3d := Node3D.new()
	root.add_child(root_3d)
	for skill_id: String in ["solar_guillotine", "chrono_singularity", "typhoon_drones", "prism_ricochet", "phantom_express"]:
		t.check(Skills.has_skill(skill_id) and Skills.is_plugin(skill_id), "%s registered as plugin skill" % skill_id)
		t.check(Skills.max_stage(skill_id) == 6, "%s has 6 stages" % skill_id)
		var prev_r := 0.0
		var prev_nodes := 0
		# Simulate a resident scene without depending on a GPU or threaded loading.
		var resident := load(Skills.CAST_MODELS[skill_id]) as PackedScene
		var overrides := {}
		for tier in range(1, 7):
			var r := Skills.stage_radius(skill_id, tier)
			t.check(r > prev_r, "%s stage %d radius escalates (%.1f)" % [skill_id, tier, r])
			prev_r = r
			var vfx := Skills.spawn_vfx(skill_id, root_3d, Vector3(0, 0.04, 0), tier, r, Vector3(0, 1.5, 5.0), false)
			t.check(vfx != null, "%s stage %d spawns via SkillRegistry.spawn_vfx" % [skill_id, tier])
			if vfx:
				vfx.auto_free = false
				vfx.set_process(false)
				vfx.step_visual(vfx.duration * 0.45)
				var cnt: int = vfx.active_node_count()
				t.check(cnt >= prev_nodes and cnt > 0, "%s stage %d active nodes escalate (%d)" % [skill_id, tier, cnt])
				prev_nodes = cnt
				if tier <= 2 and skill_id in ["chrono_singularity", "typhoon_drones", "prism_ricochet"]:
					var reused := 0
					for part: MeshInstance3D in vfx.find_children("*", "MeshInstance3D", true, false):
						if not part.mesh:
							continue
						for surface in part.mesh.get_surface_count():
							var base := part.mesh.surface_get_material(surface) as BaseMaterial3D
							var finish := part.get_surface_override_material(surface) as BaseMaterial3D
							if base and finish and base != finish:
								if tier == 1:
									overrides[base] = finish
								elif overrides.get(base) == finish:
									reused += 1
					if tier == 2:
						t.check(resident and reused > 0, "%s reuses polished finishes without modifying the source" % skill_id)
				if skill_id == "typhoon_drones":
					_test_fleet_clock(vfx)
				vfx.queue_free()
	# Verify all 3 new distinct behavior scripts execute cleanly against a live Hotel PaperField
	var j := Journey.new()
	j.collection = true
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819, "")
	j.kit = Kit.new(true)
	j.tour.kit = j.kit
	j.tour.upgrades = j.kit.levels
	j.hotel.kit = j.kit
	j.kit.cash = 5000000
	j.kit.buy("vacuum")
	j.kit.buy("bag")
	j.kit.buy("bag")
	var field = j.hotel.fields[0]
	var p0: Vector2 = field.points[0]
	var hit0 := Vector3(p0.x, 0.02, p0.y)
	var eye0 := Vector3(p0.x, 1.6, p0.y + 2.5)
	# 1. Typhoon Servitors: target finder + per-drone pulse
	var drone_beh := Skills.behavior_script("typhoon_drones")
	var targets: Array = drone_beh.call("find_swarm_targets_hotel", field, eye0, 4, 40.0, j.hotel)
	t.check(targets.size() > 0, "typhoon_drones finds real swarm confetti targets (%d)" % targets.size())
	var drone_res: Dictionary = drone_beh.call("pulse_hotel", field, targets[0], 18, j.kit.capacity() - j.kit.count, 2.2, j.hotel, eye0)
	t.check(drone_res.ok and drone_res.taken > 0, "typhoon_drones per-drone pulse deposits confetti (%d)" % drone_res.taken)
	var drone := Skills.spawn_vfx("typhoon_drones", root_3d, Vector3.ZERO, 1, 1.8, eye0, false)
	drone.set_process(false)
	var probe := {"playing": true, "calls": 0}
	var pulse := func(_point: Vector3):
		probe.calls += 1
		return {"taken": 1, "stop": false}
	drone.attach_live_collector(pulse, func(): return [Vector3.FORWARD], Callable(), func(): return probe.playing)
	drone._process(0.2)
	probe.playing = false
	drone._process(1.0)
	t.check(not drone.visible and is_equal_approx(drone.elapsed, 0.2) and probe.calls == 0,
		"pausing or inspecting a find suspends the fleet and preserves the next pulse")
	probe.playing = true
	drone._process(0.2)
	t.check(drone.visible and is_equal_approx(drone.elapsed, 0.4) and probe.calls == 1,
		"the fleet resumes from its partial pulse without catching up on paused time")
	# 2. Prism Ricochet: multi-bounce chain
	var prism_beh := Skills.behavior_script("prism_ricochet")
	var prism_res: Dictionary = prism_beh.call("execute_hotel", field, hit0, 3, 24, j.kit.capacity() - j.kit.count, j.hotel, eye0)
	t.check(prism_res.ok and prism_res.taken > 0 and prism_res.get("chain", []).size() >= 1,
		"prism_ricochet executes multi-bounce chain (%d taken, %d nodes)" % [prism_res.taken, prism_res.get("chain", []).size()])
	# 3. Juggernaut Express: forward corridor stampede
	var train_beh := Skills.behavior_script("phantom_express")
	var train_res: Dictionary = train_beh.call("execute_hotel", field, Vector3(0.0, 0.02, 5.0), Vector3(0.0, 0.0, -1.0), 3, 40, j.kit.capacity() - j.kit.count, j.hotel, Vector3(0.0, 1.6, 6.0))
	t.check(train_res.ok and train_res.taken > 0, "phantom_express sweeps forward corridor (%d taken)" % train_res.taken)
	root_3d.queue_free()
	await process_frame

func _test_boss_giga_ultras() -> void:
	var mgr := BossUltraMgr.new()
	root.add_child(mgr)
	for uid: String in BossUltraMgr.ids():
		var cfg := BossUltraMgr.spec(uid)
		t.check(not cfg.is_empty(), "boss ultra registered: " + uid)
		var wav: String = "res://assets/audio/skills/ultra_%s.wav" % uid
		t.check(FileAccess.file_exists(wav), "boss ultra SFX exists: " + wav)
		t.check(mgr.launch(uid, Vector3(0, 0, -4), Vector3.ZERO, false), "boss ultra launches: " + uid)
		t.check(mgr.active_vfx != null, "boss ultra spawns VFX node: " + uid)
		var total_dmg := 0.0
		var cleared := false
		var steps := ceili((mgr.duration + 0.2) / 0.1)
		for _i in steps:
			var ev := mgr.step(0.1)
			for h in ev.hits:
				total_dmg += float(h[1])
			if ev.clear_hazards:
				cleared = true
			if ev.finished:
				break
		t.check(total_dmg >= 350.0 and cleared and not mgr.active,
			"boss ultra %s delivers full damage (%.0f), clears hazards, finishes cleanly" % [uid, total_dmg])
	mgr.queue_free()
	await process_frame

func _test_shop_and_strip_ui() -> void:
	var j := _training_profile()
	var shop := Shop.new()
	root.add_child(shop)
	await process_frame
	shop.open_shop(j)
	shop.find_child("SkillTreeTab", true, false).pressed.emit()
	t.check(shop._tree.selected=="find" and shop._tree.nodes.size()==13,"Find opens the 13-node ring")
	for id in Skills.plugin_ids():
		t.check(shop._tree.nodes[id].visible and not shop._rows.has(id),id+" appears in the skill tree only")
	var changed := []
	shop.kit_changed.connect(func(): changed.append(j.kit.belt.equipped_ids()))
	for id in ["phantom_express","annihilator"]:
		shop._tree.select(id,true)
		shop._tree.train_button.pressed.emit()
	t.check(shop.equip(0,"annihilator") and j.kit.belt.equipped_ids()==["annihilator","phantom_express",""],
			"move Annihilator into Q and preserve the previous occupant")
	t.check(shop._tree.slots[0].id=="annihilator" and shop._tree.slots[1].id=="phantom_express"
			and shop._tree.slots[2].id=="","keycaps follow the equipped belt")
	t.check(shop.equip(2,"annihilator") and changed.size()==4 and changed.back()==["","phantom_express","annihilator"],
			"the X slot moves the skill and publishes exactly one change")
	t.check(shop.equip(0,"annihilator") and j.kit.belt.equipped_id(0)=="annihilator","and Q moves it back")
	var hud := HUD.new()
	root.add_child(hud)
	var strip := Strip.new()
	strip.setup(hud, j.kit.belt)
	await process_frame
	t.check(hud.relic_panel.visible, "HUD skill panel visible when annihilator equipped")
	t.check(strip.accessibility_name.contains("Q"), "HUD strip exposes Q accessibility status")
	var receipt := preload("res://ui/cast_receipt.gd").new()
	hud.add_child(receipt)
	receipt.show_cast(4, 4, Skills.display_name("phantom_express"))
	t.check(receipt.caption.text == "PIECES", "the pickup receipt stays a number")
	receipt.show_cast(1, 1)
	t.check(receipt.caption.text == "PIECE", "the next default cast restores its singular receipt")
	shop.queue_free()
	hud.queue_free()
	await process_frame

func _test_skill_offers() -> void:
	var j := _training_profile()
	var shop := Shop.new()
	root.add_child(shop)
	await process_frame
	shop.open_shop(j)
	shop.open_tree("shock")
	var tree = shop._tree
	for id in Belt.Ring.PASSIVES:
		tree.select(id,true)
		t.check(tree.state(id)=="locked" and tree.train_button.disabled and not tree.detail.equip_button.visible,
				"%s shows both parents without offering a key"%id)
	for id in Skills.plugin_ids():
		var row: Button = tree.nodes[id]
		var focused := root.gui_get_focus_owner()
		var cash := j.kit.cash
		var jobs := shop._preparing.size()
		row.mouse_entered.emit()
		row.mouse_exited.emit()
		t.check(focused==root.gui_get_focus_owner() and j.kit.cash==cash and shop._preparing.size()==jobs,
				"%s pointer pass preserves focus, wallet and preparation"%id)
		tree.select(id,true)
		t.check(tree.detail._title.text==Skills.display_name(id) and tree.state(id)=="ready"
				and not tree.detail.equip_button.visible,"%s previews the first stage before unlock"%id)
		for stage in range(1,Skills.max_stage(id)+1):
			var sp := j.skill_points()
			var label := "%s · Stage %d"%[Skills.display_name(id),stage]
			t.check(tree.node(id).cost==stage and ("%d SP"%stage) in tree.train_button.text,label+" quotes the upcoming cost")
			tree.train_button.pressed.emit()
			var node: Dictionary = tree.node(id)
			t.check(j.kit.cash==cash and j.skill_points()==sp-stage and j.kit.level(id)==stage and node.rank==stage
					and tree.detail.equip_button.visible,label+" applies exactly the quoted SP cost")
			var ready: bool = node.cooldown==Skills.stage_cooldown(id,stage)
			if stage < Skills.max_stage(id):
				ready = ready and node.next.ends_with("%d s"%int(Skills.stage_cooldown(id,stage+1))) and not tree.train_button.disabled
			else:
				ready = ready and tree.state(id)=="maxed" and tree.train_button.disabled
			t.check(ready,label+" retains stage and cooldown")
	t.check(Skills.swarm_caption("typhoon_drones",1) == "Typhoon Servitors · Bellhop Scout · 1 drone deployed"
			and Skills.swarm_caption("typhoon_drones",6).ends_with("6 drones deployed"),
			"both venues announce the deployed fleet with the correct count")
	shop.free()


func _test_cast_preparation() -> void:
	# Exercise the real menu steps explicitly. Headless instances normally
	# skip preparation, and the default game never queues a preview on hover.
	var shop := Shop.new()
	root.add_child(shop)
	var job := Skills.CastPreparation.new("typhoon_drones")
	shop._preparing.append(job)
	shop.set_process(true)
	shop._prepare_cast(job.id)
	t.check(shop._preparing.size() == 1, "binding the newly purchased skill keeps a single preparation")
	shop._process(0.0)
	t.check(job.effect != null and job.model == null and shop.is_processing(),
			"first menu step resolves the effect before loading the mesh")
	shop._process(0.0)
	t.check(job.model != null and not get_meta(&"cast_resources", {}).has(job.path),
			"a partially prepared model cannot be reused by the first cast")
	shop.close_shop()
	var shared: Dictionary = get_meta(&"cast_resources", {})
	t.check(not shop.is_processing() and shop._preparing.is_empty() and shared.get(job.path) == job.model
			and not Skills.Vfx.model_finishes(job.model).is_empty(),
			"closing Supplies mid-preparation publishes the finished model and stops menu work")
	var repeat := Skills.CastPreparation.new(job.id)
	t.check(repeat.advance(self) and repeat.model == null and shared[job.path] == job.model,
			"a prepared model is reused without a second load")
	var other := Skills.CastPreparation.new("prism_ricochet")
	shop._preparing.append(other)
	shop.set_process(true)
	for frame in 5:
		shop._process(0.0)
	t.check(not shop.is_processing() and shop._preparing.is_empty() and shared.get(other.path) == other.model
			and not Skills.Vfx.model_finishes(other.model).is_empty(),
			"an idle shop retires the last preparation after its material pass")
	shop.free()

func _test_interrupted_prefetch() -> void:
	# The loader may finish between the last shop frame and tree_exiting.
	var path: String = Skills.CAST_MODELS.typhoon_drones
	if not t.check(Skills.read_aside(self,path,"PackedScene"),"a final model can start loading before quit"):
		return
	var start := Time.get_ticks_msec()
	while Skills.reading() and Time.get_ticks_msec()-start<5000:
		await process_frame
	t.check(ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_LOADED,
			"the pending model is ready but has not been collected by the shop")
	Skills._stop_reading()
	t.check(ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE,
			"shutdown collects a completed request even if the shop has gone away")

## Hotel, Tour and Valley all speak through SkillCast.
func _test_shared_cast_rules() -> void:
	const Cast = preload("res://game/campaign/skills/skill_cast.gd")
	var kit := Kit.new(true)
	kit.cash = 100000
	t.check(Cast.refusal(kit,"annihilator",false) == "Annihilator   ·   Unlock in Supplies", "an unowned skill says where to get it")
	t.check(kit.belt.train("find") and kit.belt.train("annihilator"),"train the shared cast fixture")
	t.check(Cast.refusal(kit,"annihilator",false).is_empty(), "an owned, rested skill may fire")
	t.check(Cast.refusal(kit,"annihilator",true) == Cast.BAG_FULL and Cast.miss({"reason":"Bag full"}) == Cast.BAG_FULL,
			"a full bag has one message everywhere")
	kit.belt.activate_skill("annihilator")
	t.check(Cast.refusal(kit,"annihilator",false) == "Annihilator ready in 70 s", "a resting skill names itself and its wait")
	t.check(Cast.receipt("annihilator",6) == "Annihilator   ·   OMEGA ANNIHILATOR",
			"the receipt groups digits")
	t.check(Cast.receipt("prism_ricochet",1,{"chain":[Vector3.ZERO]}).ends_with("·   1 hit"), "one bounce is one hit")
	for path: String in ["res://game/main.gd","res://game/scale/grand_tour.gd","res://game/factory/valley/valley_skills.gd"]:
		var code := FileAccess.get_file_as_string(path)
		t.check(code.contains("Cast.present(") and code.contains("Cast.deploy(") and not code.contains("spawn_vfx("),
				path + " casts through the shared module")


func _test_shop_stage() -> void:
	var stage = preload("res://ui/skill_preview_3d.gd").new()
	root.add_child(stage)
	for id: String in Skills.ids():
		for tier in range(1, Skills.max_stage(id) + 1):
			var live: bool = stage.display(id, tier, 2.0)
			var fx = stage._fx
			var half: float = stage._length * 0.5
			stage._pose(half)
			# Scrubbing back to the start is what makes the preview loop.
			stage._pose(0.0)
			stage._pose(half)
			t.check(live and (not Skills.is_plugin(id) or (fx != null and not fx.auto_free and not fx.is_processing()
					and is_equal_approx(fx.elapsed, half))), "%s stage %d loops on the shop stage" % [id, tier])
	stage.clear()
	t.check(stage._fx == null and not stage.visible, "closing the shop frees the effect")
	stage.free()
	await process_frame


func _test_assets() -> void:
	for icon_id: String in ["annihilator", "shock", "overdrive", "magnet", "solar_guillotine", "chrono_singularity", "typhoon_drones", "prism_ricochet", "phantom_express"]:
		var p: String = "res://assets/art/skills/skill_%s.png" % icon_id
		t.check(FileAccess.file_exists(p), "skill icon exists: " + p)
	for glb: String in ["skill_solar_guillotine.glb", "skill_chrono_singularity.glb", "skill_typhoon_drones.glb", "skill_prism_ricochet.glb", "skill_phantom_express.glb"]:
		var gp: String = "res://assets/props/skills/" + glb
		t.check(FileAccess.file_exists(gp), "Blender skill GLB exists: " + gp)
	for skill_id: String in ["annihilator", "solar_guillotine", "chrono_singularity", "typhoon_drones", "prism_ricochet", "phantom_express"]:
		for tier in range(1, 7):
			var wav: String = "res://assets/audio/skills/%s_t%d.wav" % [skill_id, tier]
			t.check(FileAccess.file_exists(wav), "skill SFX exists: " + wav)
