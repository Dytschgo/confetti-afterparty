extends SceneTree
## THE PROPRIETOR fight in isolation, headless, with all audio silenced.
## Boots the arena, checks the Curtain Call mount and its three signals, the
## manual Light Blast and its click/hold rhythms, ADS, the four-beat reload and
## reserve accounting, free movement, optional lock-on, Shift tap/hold,
## the eight-way roll (no slide) and its i-frames against a real shockwave, a
## Space jump vaulting a real shockwave and a tidal crest, one riposte per
## stagger, all attack states, the phase-two transition, Sun Tonics, the
## punish window, defeat -> Try Again, pause -> lobby and the victory hand-off.
## The scene is stepped manually at 60 Hz so every check is deterministic.

const Fixture = preload("res://verify/focused/fixture.gd")
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const Attacks = preload("res://game/factory/boss/boss_projectiles.gd")
const Arena = preload("res://game/factory/boss/boss_arena.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const Hud = preload("res://game/factory/boss/boss_hud.gd")
const Cleaner = preload("res://game/factory/boss/cleaner_rig.gd")
const DT := 1.0 / 60.0
const BILLION := 1000000000

var t := Fixture.new("factory-boss")
var blooms: Array[bool] = []
var seals := 0
var defeated: Array[Dictionary] = []
var lobby := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _on_bloom(origin: Transform3D, finale: bool) -> void:
	t.check(origin.is_finite(), "Curtain Call paper socket is finite")
	blooms.append(finale)

func _on_sealed() -> void:
	seals += 1

func _on_defeated(summary: Dictionary) -> void:
	defeated.append(summary)

func _on_lobby() -> void:
	lobby += 1

func _make(ammo: int, low: bool, reduced: bool) -> BossScene:
	var scene := BossScene.new()
	scene.configure(ammo, low, reduced)
	scene.set_effects_volume(0.0)
	scene.boss_defeated.connect(_on_defeated)
	scene.exit_to_lobby.connect(_on_lobby)
	root.add_child(scene)
	scene.set_process(false)
	scene.ai_enabled = false
	return scene

func _advance(scene: BossScene, seconds: float) -> void:
	for i in int(ceil(seconds / DT)):
		scene.step(DT)

func _advance_until(scene: BossScene, seconds: float, done: Callable) -> bool:
	for i in int(ceil(seconds / DT)):
		if bool(done.call()):
			return true
		scene.step(DT)
	return bool(done.call())

func _hp(scene: BossScene) -> float:
	return float(scene.get_state()["player_hp"])

## A real key press through the scene's own input handler.
func _key(scene: BossScene, keycode: Key, pressed := true) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = keycode
	key.keycode = keycode
	key.pressed = pressed
	scene._unhandled_input(key)

func _mouse(scene: BossScene, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	scene._unhandled_input(event)

func _orbit(scene: BossScene, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	scene._unhandled_input(event)
	scene.step(DT)

func _check_sensitivity(scene: BossScene) -> void:
	var motion := Vector2(100.0, -30.0)
	var start := Vector2(scene._yaw, scene._pitch)
	scene._look(motion)
	var hip := Vector2(scene._yaw, scene._pitch) - start
	t.check(hip.is_equal_approx(-motion * BossScene.MOUSE_SENSITIVITY), "hip look uses full mouse sensitivity")
	scene._look(-motion)
	_mouse(scene, MOUSE_BUTTON_RIGHT, true)
	scene.step(DT)
	var blend := scene._ads_blend
	scene._look(motion)
	var partial := Vector2(scene._yaw, scene._pitch) - start
	t.check(blend > 0.0 and blend < 1.0 and partial.is_equal_approx(hip * lerpf(1.0, 0.58, blend)),
		"the shoulder blend eases both axes into ADS sensitivity")
	scene._look(-motion)
	scene._update_camera(0.0)
	scene._look(motion)
	var ads := Vector2(scene._yaw, scene._pitch) - start
	t.check(ads.is_equal_approx(hip * 0.58), "full ADS uses 0.58x mouse sensitivity")
	scene._look(-motion)
	_mouse(scene, MOUSE_BUTTON_RIGHT, false)
	scene._update_camera(0.0)

func _check_cranes(scene: BossScene) -> void:
	var lens := scene.camera()
	var attacks := scene.attacks()
	# The second pass clips a wing outside the old 0.65 m sphere.
	for lateral: float in [0.0, 0.88]:
		var center := lens.global_position - lens.global_basis.z * 9.0
		var crane_pos := center + lens.global_basis.x * lateral
		var velocity := crane_pos.direction_to(scene._player.global_position + Vector3.UP) * 16.0
		attacks._cranes.append({"mode": Attacks.FLYING, "pos": crane_pos, "vel": velocity,
			"angle": 0.0, "flap": 0.0, "life": 0.0, "lift": 0.0})
		scene.press_action(&"burst")
		t.check(attacks._cranes.is_empty() and is_equal_approx(float(scene.get_state()["boss_hp"]), BossScene.BOSS_MAX_HP),
			"free aim intercepts the incoming crane and stops before the boss")
		t.check(scene.hud()._hit > 0.0 and int(attacks.hazard_counts()["confetti"]) > Attacks.LIGHT_PELLETS,
			"the crane breaks into paper with immediate hit confirmation")
		if attacks.reduced_motion:
			t.check(attacks._tracers.is_empty(), "reduced motion suppresses light interception tracers")
		elif t.check(not attacks._tracers.is_empty(), "interception leaves a tracer"):
			var impact: Vector3 = attacks._tracers.back()["to"]
			t.check(impact.distance_to(center) < 0.001, "the tracer stops at crane depth on the sight ray")
		_advance(scene, 1.0)

func _check_free_controls(scene: BossScene) -> void:
	t.check(bool(scene.get_state()["locked_on"]), "a retry locks on again")
	_key(scene, KEY_TAB)
	_check_sensitivity(scene)
	_check_cranes(scene)
	_orbit(scene, Vector2(3600, -600))
	t.check(scene._yaw < -TAU and is_equal_approx(scene._pitch, 0.58), "free orbit crosses a full turn and clamps up")
	_orbit(scene, Vector2(0, 600))
	t.check(is_equal_approx(scene._pitch, -0.48), "mouse look clamps down")
	_orbit(scene, Vector2(0, -240))
	var yaw := scene._yaw
	var start_hp := float(scene.get_state()["boss_hp"])
	var start_mag := int(scene.get_state()["magazine"])
	_mouse(scene, MOUSE_BUTTON_RIGHT, true)
	_mouse(scene, MOUSE_BUTTON_LEFT, true)
	t.check(int(scene.get_state()["magazine"]) == start_mag - 1 and scene._aim_stance_timer > 0.0, "aimed fire starts on mouse down")
	_advance(scene, 0.18)
	t.check(int(scene.get_state()["magazine"]) == start_mag - 1, "held fire waits longer than a single click")
	scene.step(DT)
	t.check(int(scene.get_state()["magazine"]) == start_mag - 2, "held fire repeats at 0.20 s")
	_mouse(scene, MOUSE_BUTTON_LEFT, false)
	_mouse(scene, MOUSE_BUTTON_RIGHT, false)
	scene.set_test_move(Vector2(0, -1))
	_key(scene, KEY_CTRL)
	scene.set_test_move(Vector2.ZERO)
	t.check(bool(scene.get_state()["rolling"]), "a roll cancels the shot on its first frame")
	t.check(scene._dodge_dir.dot(Vector3.FORWARD.rotated(Vector3.UP, yaw)) > 0.999,
		"an unlocked roll follows the camera")
	_advance(scene, 2.1)
	t.check(is_equal_approx(scene._yaw, yaw) and is_equal_approx(float(scene.get_state()["boss_hp"]), start_hp),
		"unlocked shots aimed away miss and the camera stays where the player left it")
	t.check(int(scene.get_state()["magazine"]) == start_mag - 2, "release stops automatic fire")
	scene.set_test_move(Vector2.LEFT)
	_key(scene, KEY_SHIFT)
	_advance(scene, 0.1)
	t.check(not scene._sprinting and not bool(scene.get_state()["dodging"]) and scene._vel.length() > 1.4
		and scene._vel.length() < 3.2, "Shift waits for tap or hold while the run accelerates")
	_advance(scene, 0.42)
	t.check(scene._sprinting and is_equal_approx(scene._vel.length(), BossScene.SPRINT_SPEED)
		and absf(angle_difference(scene._facing, yaw + PI * 0.5)) < 0.01, "free sprint turns Nick toward actual velocity")
	_key(scene, KEY_SHIFT, false)
	t.check(not bool(scene.get_state()["dodging"]), "releasing a held sprint never rolls")
	var velocity := scene._vel
	scene.set_test_move(Vector2.ZERO)
	scene.press_action(&"burst")
	_key(scene, KEY_SPACE)
	scene.step(DT)
	t.check(bool(scene.get_state()["airborne"]) and scene._vel.is_equal_approx(velocity),
		"Space on the firing frame carries sprint momentum without held movement")
	_advance(scene, 1.5)
	t.check(scene._vel.is_zero_approx(), "ground friction brings Nick to rest")
	_key(scene, KEY_TAB)
	_advance(scene, 1.0)
	var locked_yaw := scene._yaw
	_orbit(scene, Vector2(45, 0))
	t.check(bool(scene.get_state()["locked_on"]) and absf(angle_difference(locked_yaw, scene._yaw)) > 0.05,
		"mouse input can nudge a live lock")
	var away := scene.rig().global_position.direction_to(scene._player.global_position)
	_key(scene, KEY_ALT)
	t.check(scene._dodge_dir.dot(away) > 0.999, "with no direction held Nick hops back from the boss")
	_advance(scene, 0.5)
	_mouse(scene, MOUSE_BUTTON_MIDDLE, true)
	t.check(not bool(scene.get_state()["locked_on"]), "middle click releases the lock")

func _top_up(scene: BossScene) -> void:
	if _hp(scene) < 60.0 and int(scene.get_state()["flasks"]) > 0:
		scene.press_action(&"flask")
		_advance(scene, 1.4)

func _check_ultra_view(scene: BossScene) -> void:
	var lens := scene.camera()
	var before := lens.global_transform
	lens.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 2, 23))
	var mgr := scene._ultras
	if t.check(mgr.launch("annihilator", Vector3.ZERO), "launch the default Ultra on the opening sightline"):
		mgr.step(2.5)
		var effect := mgr.active_vfx
		var pillar := effect.get("_stones")[6] as Node3D
		t.check(not pillar.visible, "a summoned pillar cannot enclose the opening camera")
		t.check(effect.get("_stones")[3].visible, "the side of the ring stays intact")
		lens.global_position.x = 8.0
		mgr.step(0.01)
		t.check(pillar.visible, "a clear pillar grows back as the camera moves away")
		var mat: ShaderMaterial = effect.get("_beam").material_override
		mgr.step(0.8)
		var distant := float(mat.get_shader_parameter("u_alpha"))
		lens.global_position = Vector3(0, 2, 8)
		mgr.step(0.01)
		t.check(distant > 0.95 and float(mat.get_shader_parameter("u_alpha")) < 0.35,
			"the beam clears the core at melee range without dimming a distant cast")
		mgr.cancel()
	lens.global_transform = before
	t.check(not Hud.prompt(scene.get_state()).is_empty(), "first entry introduces the change to combat controls")
	t.check(Hud.prompt({"state":"intro", "attempts":2}).is_empty(), "retry skips the opening lesson")
	for attack: StringName in Rig.MOVES:
		t.check(Hud.prompt({"state":"fight", "attack":String(attack), "attack_stage":"telegraph"}).is_empty(), "the screen does not give away the answer to " + String(attack))
	for hint in ["X / C Ultra / Next", "V Gun or blade", "Ctrl / Alt Roll"]:
		t.check(hint in Hud.hint_text(), "pause legend includes " + hint)

## The three skills bound in the campaign are the three Ultras in the fight.
func _check_loadout() -> void:
	const Mgr = preload("res://game/factory/boss/boss_ultra_manager.gd")
	var belt = preload("res://game/campaign/ability_belt.gd").new()
	t.check(Mgr.loadout(belt).is_empty(), "an empty belt never grants an Ultra")
	belt.set_skill_level("typhoon_drones", 1)
	belt.set_skill_level("phantom_express", 2)
	belt.set_skill_level("prism_ricochet", 1)
	belt.set_skill_level("solar_guillotine", 1)
	belt.equip(0, "phantom_express")
	belt.equip(1, "solar_guillotine")
	belt.equip(2, "typhoon_drones")
	var picked := Mgr.loadout(belt)
	t.check(picked == ["phantom_express", "solar_guillotine", "typhoon_drones"],
		"the fight takes Q, C and X in order and leaves the unbound skill behind")
	var b := BossScene.new()
	t.check(b._ultra_list.size() == 6, "a quick launch offers all six")
	b.set_ultras(picked)
	b.configure(0, true, true)
	b.set_effects_volume(0.0)
	root.add_child(b)
	b.set_process(false)
	b.ai_enabled = false
	_advance_until(b, 12.0, func() -> bool: return b.get_state()["state"] == "fight")
	var seen: Array[String] = [b._hud_view()["ultra_id"]]
	for i in 3:
		seen.append(b.cycle_ultra())
	t.check(seen == ["phantom_express", "solar_guillotine", "typhoon_drones", "phantom_express"], "C goes round the three")
	t.check(not b.cast_ultra(), "an empty bar has to be fought for")
	b._ultra_charge = 100.0
	t.check(b.cast_ultra() and b._hud_view()["ultra_id"] == "phantom_express", "X unleashes the selected skill")
	b.queue_free()

func _run() -> void:
	_check_loadout()
	var scene := _make(0, true, false)
	var s := scene.get_state()
	for key in ["boss_hp", "boss_max_hp", "phase", "player_hp", "player_max_hp", "stamina", "magazine", "reserve_ammo", "state", "dodging"]:
		t.check(s.has(key), "get_state exposes " + key)
	t.check(s["state"] == "intro" and is_equal_approx(float(s["boss_hp"]), 9000.0) and int(s["phase"]) == 1, "boots into the intro at 9000 HP")
	t.check(is_equal_approx(float(s["boss_max_hp"]), 9000.0) and is_equal_approx(float(s["player_max_hp"]), 100.0), "Souls balance: 9000 boss HP, 100 player HP")
	t.check(int(s["reserve_ammo"]) == BILLION, "non-positive ammo falls back to a billion-piece reserve")
	t.check(int(s["magazine"]) == 18 and int(s["flasks"]) == 5, "18-ticket magazine and five Sun Tonics")
	var cc := scene.curtain_call()
	if not t.check(cc != null and bool(s["curtain_ready"]), "Curtain Call loaded with its clips and release socket"):
		scene.queue_free()
		t.finish(self)
		return
	var camera := scene.get_viewport().get_camera_3d()
	t.check(camera != null and camera.current and scene.cleaner() != null and scene.cleaner().is_ancestor_of(cc),
		"third-person camera is active and Curtain Call rides Nick's right-hand mount")
	t.check(not cc.is_processing(), "the arena drives Curtain Call so pause freezes it")
	t.check(scene.hud().banner_text().to_upper() == "THE PROPRIETOR", "intro banner names the boss")
	var mix := scene._audio
	scene.set_audio_preferences(0.75, 1.2, 1.5, true)
	mix.callout(&"boss_intro")
	t.check(not mix._speech.playing and mix._lines.is_empty(), "nobody talks over the boss entrance")
	mix.callout(&"boss_hit")
	mix.play_ultra_sfx("annihilator")
	mix.play(&"blast", -2.0)
	scene.step(0.1)
	t.check(mix._speech.playing and mix._ultra.playing and mix._ultra.volume_db < -8.0,
		"live commentary ducks an already playing Ultra")
	t.check(cc.effects_volume < 0.22 and mix.combat_level() < 0.3,
		"shot, hit and Curtain Call tails leave room for speech")
	mix.play(&"crit", -3.0)
	t.check(mix._voices[mix._cursor - 1].volume_db < -13.0, "new impacts respect commentary")
	scene._on_cue(&"telegraph", Vector3.ZERO)
	t.check(mix.last.volume_db > -13.0, "the attack warning stays above the weapon tails under speech")
	var speaking: AudioStream = mix._speech.stream
	mix.callout(&"boss_hit")
	mix.callout(&"boss_danger")
	t.check(mix._speech.stream == speaking and mix._speech.playing and mix._lines.is_empty(),
			"a warning during speech leaves the current line alone and drops stale chatter")
	mix.callout(&"boss_phase2")
	t.check(mix._lines.is_empty(), "nobody talks over the wings opening")
	mix.set_voice_gains(0.0, 0.0)
	_advance(scene, 0.5)
	t.check(is_equal_approx(cc.effects_volume, 0.75 * 0.65) and is_equal_approx(mix.combat_level(), 0.75),
		"silent commentary restores full weapon and combat levels")
	scene.set_audio_preferences(0.0, 1.2, 1.5, true)
	t.check(not mix._ultra.playing and not mix._speech.playing, "muting stops Ultra and speech")
	_check_ultra_view(scene)
	t.check(scene.rig() != null and scene.get_node_or_null(^"Arena") != null, "arena and Proprietor rig are built")
	cc.paper_bloom.connect(_on_bloom)
	cc.paper_sealed.connect(_on_sealed)
	t.check(not scene.press_action(&"flask") and scene._flasks == 5, "F keeps every tonic at full health")
	t.check(not scene.press_action(&"heavy") and scene._reserve == BILLION, "the intro cannot waste Rift Tear")
	# Boss must be invulnerable during INTRO.
	scene.apply_test_damage_boss(50.0)
	t.check(is_equal_approx(float(scene.get_state()["boss_hp"]), 9000.0), "boss is invulnerable during intro")

	_advance(scene, 3.05)
	t.check(scene.get_state()["state"] == "fight", "the intro hands over to the fight")

	# --- Free aim and zero-lag Light Blast --------------------------------------
	t.check(bool(scene.get_state()["locked_on"]), "the duel starts locked on")
	_key(scene, KEY_TAB)
	t.check(not bool(scene.get_state()["locked_on"]), "Tab frees the camera")
	for hint in ["WASD Move", "Mouse Camera", "LMB Attack", "Hold LMB Strong attack", "RMB + LMB Aim and shoot", "Q Rift Tear",
			"Shift Tap Roll / Hold Sprint", "Space Jump", "R Reload", "F Sun Tonic", "Tab / MMB Lock on or free camera", "E Riposte"]:
		t.check(Hud.hint_text().contains(hint), "pause legend shows " + hint)
	_mouse(scene, MOUSE_BUTTON_RIGHT, true)
	_advance(scene, 0.5)
	s = scene.get_state()
	t.check(bool(s["ads"]) and not bool(s["charging"]) and int(s["magazine"]) == 18, "holding RMB aims without spending tickets")
	t.check(absf(camera.fov - 50.0) < 0.1 and absf(float(s["camera_distance"]) - 2.65) < 0.01,
		"ADS tightens FOV and shoulder distance")
	var chest := camera.global_position.direction_to(scene._rig.core_position())
	scene._yaw = atan2(-chest.x, -chest.z)
	scene._pitch = asin(chest.y)
	scene._update_camera(0.0)
	var ray := camera.global_position.direction_to(scene._aim_target_point())
	t.check(ray.dot(-camera.global_basis.z) > 0.99999, "unlocked aim lies exactly along the optical axis")
	var boss_before := float(scene.get_state()["boss_hp"])
	_mouse(scene, MOUSE_BUTTON_LEFT, true)
	_mouse(scene, MOUSE_BUTTON_LEFT, false)
	t.check(is_equal_approx(scene._recoil_pitch, BossScene.LIGHT_RECOIL * 0.6), "ADS reduces recoil")
	t.check(scene.hud()._bloom > 0.0 and scene.hud()._hit > 0.0, "the crosshair blooms and confirms the hit")
	var tracers := scene.attacks()._tracers
	if t.check(not tracers.is_empty(), "the manual shot leaves a tracer"):
		var impact: Vector3 = tracers.back()["to"]
		t.check(camera.global_position.direction_to(impact).dot(ray) > 0.99999, "the tracer ends on the camera ray")
	_mouse(scene, MOUSE_BUTTON_RIGHT, false)
	t.check(blooms.size() == 1 and not blooms[0], "the slug leaves the bell on the click itself (paper_bloom before any frame passes)")
	t.check(int(scene.attacks().hazard_counts()["confetti"]) > 0, "the bloom launches a dense confetti cone")
	t.check(float(scene.get_state()["boss_hp"]) < boss_before, "the slug lands on the click: the Proprietor is already hit")
	t.check(not scene.press_action(&"burst"), "an early second click is buffered")
	s = scene.get_state()
	t.check(int(s["magazine"]) == 17 and int(s["reserve_ammo"]) == BILLION - 500000, "a blast costs one ticket and 500,000 confetti")
	_advance(scene, 0.16)
	t.check(blooms.size() == 1, "no second click before 0.17 s")
	scene.step(DT)
	t.check(blooms.size() == 2, "the buffered click fires on the first frame after 0.17 s")
	_advance(scene, 0.6)
	t.check(not cc.busy(), "the blast returns to idle")
	t.check(absf(camera.fov - BossScene.FOV) < 0.1 and scene.hud()._bloom < 0.01 and not scene.cleaner().aiming,
		"RMB release and trigger recovery restore free running and hip FOV")

	# --- Rift Tear Heavy Attack -----------------------------------------------
	_advance(scene, 1.0)
	var mag := int(scene.get_state()["magazine"])
	_key(scene, KEY_TAB)
	t.check(bool(scene.get_state()["locked_on"]) and not bool(scene.get_state()["ads"]), "Tab enables optional lock-on")
	_key(scene, KEY_Q)
	s = scene.get_state()
	t.check(int(s["magazine"]) == mag - 4 and int(s["reserve_ammo"]) == BILLION - 2 * 500000 - 2000000, "the heavy costs four tickets and 2 million confetti")
	t.check(bool(s["charging"]), "Q starts the Rift Tear wind-up")
	_advance(scene, 0.45)
	t.check(blooms.size() == 2, "no release during the 0.52 s braced wind-up")
	_advance(scene, 0.15)
	t.check(blooms.size() == 3 and blooms[2], "paper_bloom(finale=true) releases the vortex")
	t.check(int(scene.attacks().hazard_counts()["beams"]) == 1, "the violet-gold vortex beam appears")
	_advance(scene, 1.5)
	t.check(not cc.busy() and not bool(scene.get_state()["charging"]), "the finale settles to idle")

	# --- Four-beat reload ------------------------------------------------------
	t.check(scene.press_action(&"lock") and not bool(scene.get_state()["locked_on"]), "Tab releases lock-on")
	mag = int(scene.get_state()["magazine"])
	t.check(scene.press_action(&"reload"), "R plays the Curtain Call reload")
	t.check(bool(scene.get_state()["reloading"]), "reloading flag set")
	_advance(scene, 0.55)
	s = scene.get_state()
	t.check(int(s["reload_beat"]) == 2 and int(s["magazine"]) == mag, "latch (0.05 s) and eject (0.28 s) beats fire; tickets wait for the slam")
	_advance(scene, 0.12)
	s = scene.get_state()
	t.check(int(s["reload_beat"]) == 3 and int(s["magazine"]) == 18 and seals == 0, "the slam at 0.62 s refills all 18 tickets")
	_advance(scene, 0.3)
	t.check(int(scene.get_state()["reload_beat"]) == 4 and seals == 1, "the rack beat (0.88 s) and the clip's seal follow")
	_advance(scene, 0.3)
	t.check(not cc.busy() and not bool(scene.get_state()["reloading"]), "the 1.15 s reload returns to idle")
	t.check(not scene.press_action(&"reload"), "a full magazine does not reload")

	# Strafe clear of the boss (unlocked) so the next magazine does not end phase one.
	scene.set_test_move(Vector2(1, 0))
	_advance(scene, 2.0)
	scene.set_test_move(Vector2.ZERO)
	boss_before = float(scene.get_state()["boss_hp"])
	var fired := 0
	for i in 18:
		if scene.press_action(&"burst"):
			fired += 1
		_advance(scene, 0.3 if i == 17 else 0.6)
	t.check(fired == 18 and blooms.size() == 21, "eighteen blasts empty the magazine")
	t.check(int(scene.get_state()["magazine"]) == 0 and bool(scene.get_state()["reloading"]), "an empty magazine reloads automatically")
	t.check(not scene.press_action(&"burst"), "no blast while reloading")
	var spare: int = scene._spare
	_advance(scene, 1.0)
	t.check(int(scene.get_state()["magazine"]) == mini(18, spare) and scene._spare == spare - mini(18, spare) and seals == 2, "the 0.80 s empty reload loads what he still carries")
	t.check(int(scene.get_state()["reserve_ammo"]) == BILLION - 20 * 500000 - 2000000, "the reserve tracks every ticket spent")
	t.check(is_equal_approx(float(scene.get_state()["boss_hp"]), boss_before), "shots wide of the boss deal nothing")

	# --- Dodge Roll & Stamina Discipline --------------------------------------
	t.check(not scene.cleaner().get_script().get_script_constant_map().has("SLIDE"), "the crouch-slide is gone from Nick's rig")
	_advance(scene, 1.5)
	scene.set_test_move(Vector2(0, -1))
	_key(scene, KEY_SHIFT)
	_advance(scene, 0.08)
	_key(scene, KEY_SHIFT, false)
	scene.set_test_move(Vector2.ZERO)
	s = scene.get_state()
	t.check(bool(s["dodging"]) and String(s["dodge_kind"]) == "roll", "Shift dodge-rolls")
	t.check(bool(s["invulnerable"]) and is_equal_approx(float(s["stamina"]), 80.0), "the roll grants i-frames and costs 20 stamina")
	var hp := _hp(scene)
	scene.apply_test_damage_player(20.0)
	t.check(is_equal_approx(_hp(scene), hp), "i-frames block a boss hit")
	_advance(scene, 0.22)
	var tumbling := scene.cleaner().get_node(^"Body") as Node3D
	t.check(tumbling.global_basis.y.y < -0.8, "Nick inverts through a full shoulder roll")
	_advance(scene, 0.06)
	t.check(bool(scene.get_state()["invulnerable"]), "i-frames still cover the roll at 0.28 s")
	_advance(scene, 0.09)
	t.check(bool(scene.get_state()["invulnerable"]), "the shoulder still clears the blow at 0.37 s")
	_advance(scene, 0.05)
	t.check(not bool(scene.get_state()["invulnerable"]) and bool(scene.get_state()["dodging"]),
		"the end of the roll can be punished after 0.42 s")
	_advance(scene, 0.24)
	t.check(not bool(scene.get_state()["invulnerable"]) and not bool(scene.get_state()["dodging"]), "the 0.60 s roll finishes cleanly")
	scene.apply_test_damage_player(20.0)
	t.check(is_equal_approx(_hp(scene), hp - 20.0), "outside the i-frames the hit lands")
	_advance(scene, 3.0)
	t.check(float(scene.get_state()["stamina"]) >= 99.9, "stamina recharges after a short delay")
	# Locked on: side, back and back-left rolls turn the body, not the lock.
	t.check(scene.press_action(&"lock") and bool(scene.get_state()["locked_on"]), "Tab re-engages lock-on")
	for dir: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(-0.7071, 0.7071)]:
		scene.set_test_move(dir)
		var rolled := scene.press_action(&"dodge")
		s = scene.get_state()
		t.check(rolled and String(s["dodge_kind"]) == "roll" and scene.cleaner().action() == Cleaner.ROLL,
			"a %s dodge is the same full-body roll, never a slide" % str(dir))
		_advance(scene, 0.65)
		scene.set_test_move(Vector2.ZERO)
		_advance(scene, 0.05)
		var body := scene.cleaner().get_node(^"Body") as Node3D
		t.check(not bool(scene.get_state()["dodging"]) and body.transform.basis.is_equal_approx(Basis()),
			"Nick finishes the %s roll upright" % str(dir))
		_advance(scene, 1.4)
	t.check(scene.press_action(&"lock") and not bool(scene.get_state()["locked_on"]), "Tab releases lock-on again")
	_key(scene, KEY_CTRL)
	t.check(bool(scene.get_state()["dodging"]), "Ctrl also rolls")
	_advance(scene, 1.9)
	_key(scene, KEY_ALT)
	t.check(bool(scene.get_state()["dodging"]), "Alt also rolls")
	_advance(scene, 1.9)

	var fwd := -camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	hp = _hp(scene)
	var pos: Vector3 = scene.get_state()["position"]
	scene.set_test_move(Vector2(0, -1))
	scene.attacks()._spawn_shockwave(pos + fwd * 5.0)
	t.check(scene.press_action(&"dodge"), "dodge into the golden shockwave")
	_advance(scene, 0.5)
	scene.set_test_move(Vector2.ZERO)
	_advance(scene, 2.5)
	t.check(is_equal_approx(_hp(scene), hp) and int(scene.attacks().hazard_counts()["shockwaves"]) == 0, "dashing through the crest with i-frames takes no damage")
	pos = scene.get_state()["position"]
	scene.attacks()._spawn_shockwave(pos + fwd * 5.0)
	_advance(scene, 0.6)
	t.check(is_equal_approx(_hp(scene), hp - 18.0), "standing in the shockwave's path costs 18 HP")

	# --- Space Jump over a real shockwave ------------------------------------------
	_advance(scene, 0.6)
	hp = _hp(scene)
	pos = scene.get_state()["position"]
	var vaults := int(scene.get_state()["vaults"])
	scene.attacks()._spawn_shockwave(pos + fwd * 5.0)
	_key(scene, KEY_SPACE)
	s = scene.get_state()
	t.check(bool(s["airborne"]) and not bool(s["dodging"]) and not bool(s["invulnerable"]), "Space jumps (no roll, no i-frames)")
	var apex := 0.0
	var air := 0.0
	while bool(scene.get_state()["airborne"]) and air < 2.0:
		scene.step(DT)
		air += DT
		apex = maxf(apex, float(scene.get_state()["jump_height"]))
	t.check(apex > 1.0 and apex < 1.15, "the jump peaks near 1.09 m (%.2f m)" % apex)
	t.check(air > 0.5 and air < 0.62, "about 0.56 s of hang time (%.2f s)" % air)
	t.check(is_equal_approx(_hp(scene), hp) and int(scene.get_state()["vaults"]) == vaults + 1, "Space vaults the golden shockwave for zero damage")
	_advance(scene, 2.5)
	t.check(int(scene.attacks().hazard_counts()["shockwaves"]) == 0, "the vaulted ring expands away")
	_advance(scene, 1.0)

	# --- Stagger: one Overpressure Riposte per stagger -------------------------------
	scene._player.position = scene._rig.position + Vector3(0, 0, 3)
	_advance(scene, 0.1)
	var boss_now := float(scene.get_state()["boss_hp"])
	scene._damage_boss(1.0, false, 500.0)
	s = scene.get_state()
	t.check(bool(s["staggered"]) and bool(s["riposte_ready"]), "breaking his poise kneels the Proprietor, riposte ready")
	t.check(scene.press_action(&"riposte"), "E fires the Overpressure Riposte")
	_advance(scene, 1.3)
	s = scene.get_state()
	t.check(float(s["boss_hp"]) <= boss_now - 1.0 - 209.0, "the riposte surge lands its chunk")
	t.check(bool(s["staggered"]) and not bool(s["riposte_ready"]) and not scene.press_action(&"riposte"), "only one riposte per stagger")
	_advance(scene, 1.0)
	t.check(not bool(scene.get_state()["staggered"]), "he rises soon after the surge")
	scene._player.position = Vector3(0, 0, 18)
	_advance(scene, 0.2)

	# --- Sun Tonic ---------------------------------------------------------------
	if _hp(scene) >= BossScene.PLAYER_MAX_HP:
		scene.apply_test_damage_player(50.0)
		_advance(scene, 0.3)
	hp = _hp(scene)
	_advance(scene, 1.0)
	t.check(scene.press_action(&"flask"), "F drinks a Sun Tonic")
	t.check(int(scene.get_state()["flasks"]) == 4 and not scene.press_action(&"flask"), "one tonic at a time, four left")
	_advance(scene, 1.4)
	t.check(is_equal_approx(_hp(scene), minf(100.0, hp + 45.0)), "a tonic heals 45 HP")

	# --- Phase one attacks ---------------------------------------------------------
	for kind: StringName in [Attacks.CRANES, &"leap", &"cleave"]:
		scene.force_attack(kind)
		s = scene.get_state()
		t.check(s["attack"] == String(kind) and s["attack_stage"] == "telegraph", String(kind) + " opens with a telegraph")
		if kind == Attacks.CRANES:
			t.check(int(scene.attacks().hazard_counts()["orbiting"]) == 6, "a halo of six cranes gathers overhead")
		_advance(scene, float(Attacks.TELEGRAPH[kind] if kind == Attacks.CRANES else Rig.MOVES[kind].tell) + 0.05)
		t.check(scene.attacks().stage == &"active", String(kind) + " releases after its telegraph")
		var counts := scene.attacks().hazard_counts()
		match kind:
			Attacks.CRANES:
				t.check(int(counts["cranes"]) > int(counts["orbiting"]), "crane volleys launch toward the player")
			&"leap":
				_advance(scene, 0.28)
				t.check((scene.rig().blade_segment()[1] as Vector3).y < 1.0, "the leap ends with his blade in the floor")
			&"cleave":
				t.check(scene.attacks().is_move(), "the cleave is his own arm at work")
		var finished := _advance_until(scene, 8.0, func() -> bool: return scene.attacks().attack == &"")
		t.check(finished and scene.get_state()["state"] == "fight", String(kind) + " recovers and finishes")
		_top_up(scene)
	t.check(scene.get_state()["state"] == "fight", "the player survives phase one attacks")

	# --- Phase two ------------------------------------------------------------------
	scene.apply_test_damage_boss(float(scene.get_state()["boss_hp"]) - 4359.0)
	s = scene.get_state()
	t.check(is_equal_approx(float(s["boss_hp"]), 4359.0) and s["state"] == "transition", "the wing reveal keeps all 141 damage past half health")
	t.check(scene.rig().in_transition(), "the Proprietor staggers and roars")
	scene.apply_test_damage_boss(100.0)
	t.check(is_equal_approx(float(scene.get_state()["boss_hp"]), 4359.0), "the transition is invulnerable")
	var phase_ammo := scene._reserve
	_mouse(scene, MOUSE_BUTTON_RIGHT, true)
	_mouse(scene, MOUSE_BUTTON_LEFT, true)
	_advance(scene, 1.0)
	t.check(scene.hud().banner_text() != "", "the phase-two banner shows while the wings unfold")
	_advance(scene, 0.95)
	t.check(scene._reserve == phase_ammo, "held fire conserves confetti while the wings unfold")
	_advance(scene, 0.15)
	_mouse(scene, MOUSE_BUTTON_LEFT, false)
	_mouse(scene, MOUSE_BUTTON_RIGHT, false)
	t.check(scene._reserve == phase_ammo - BossScene.TICKET_PIECES, "held fire resumes when hits count again")
	s = scene.get_state()
	t.check(s["state"] == "fight" and int(s["phase"]) == 2, "phase two begins after two seconds")
	t.check(is_equal_approx(scene.rig().wings_open(), 1.0) and scene.rig().is_phase_two(), "black origami wings fully unfurled")
	t.check(scene.hud().banner_text() == "", "the banner is gone before he fights on")

	_top_up(scene)
	scene._rig.position = Vector3.ZERO
	scene._player.position = Vector3(0, 0, 16)
	_advance(scene, 0.6)
	scene.force_attack(Attacks.TIDAL)
	t.check(scene.attacks().attack == Attacks.TIDAL and scene.attacks().stage == &"telegraph", "origami tidal rush telegraphs in phase two")
	_advance(scene, float(Attacks.TELEGRAPH[Attacks.TIDAL]) + 0.38)
	t.check(int(scene.attacks().hazard_counts()["waves"]) == 1, "the first crane wave rolls across the cobbles")
	var tidal := scene.attacks()
	var wave: Dictionary = tidal._waves[0]
	var gap_clear := true
	var crest_vertices := 0
	for vertex: Vector3 in tidal._dv:
		var offset: Vector3 = vertex - wave.center
		if vertex.y < 0.049 or absf(offset.length() - wave.r) > 0.9:
			continue
		crest_vertices += 1
		for lane: float in wave.gaps:
			if absf(angle_difference(lane, atan2(offset.z, offset.x))) < Attacks.LANE_HALF - 0.001:
				gap_clear = false
	t.check(crest_vertices > 0 and gap_clear, "neither the tidal floor band nor the crest crosses a safe lane")
	# Jump the first crest as it arrives.
	var origin := scene.attacks().attack_origin()
	var me: Vector3 = scene.get_state()["position"]
	var reach := Vector2(me.x - origin.x, me.z - origin.z).length()
	var in_lane := scene.attacks()._in_gap(atan2(me.z - origin.z, me.x - origin.x), scene.attacks()._lanes_a)
	hp = _hp(scene)
	vaults = int(scene.get_state()["vaults"])
	t.check(reach > 8.0, "Nick stands well clear of the tidal origin (%.1f m)" % reach)
	_advance_until(scene, 3.0, func() -> bool: return scene.attacks()._waves.is_empty() or float(scene.attacks()._waves[0]["r"]) >= reach - 2.6)
	t.check(scene.press_action(&"jump"), "jump as the tidal crest arrives")
	_advance(scene, 0.6)
	t.check(is_equal_approx(_hp(scene), hp) and (in_lane or int(scene.get_state()["vaults"]) == vaults + 1),
		"Space vaults the origami tidal crest for zero damage")
	_advance(scene, 0.4)
	t.check(wave.cleared and is_zero_approx(wave.strength), "a vaulted wave dissolves before it reaches the lens")
	var punished := _advance_until(scene, 6.0, func() -> bool: return bool(scene.get_state()["open"]))
	t.check(punished and scene.attacks().stage == &"recover", "the tidal rush leaves him open")
	var boss_hp := float(scene.get_state()["boss_hp"])
	scene.apply_test_damage_boss(10.0)
	t.check(is_equal_approx(float(scene.get_state()["boss_hp"]), boss_hp - 10.0), "damage is what the blow says, whatever he is doing")
	var closed := _advance_until(scene, 4.0, func() -> bool: return scene.attacks().attack == &"")
	t.check(closed and not bool(scene.get_state()["open"]), "he closes up again")
	t.check(scene.get_state()["state"] == "fight", "the player survives the tidal rush")

	# --- Victory ----------------------------------------------------------------------
	scene.set_audio_settings(0.75, 0.6, 0.9)
	mix._pace.observe(0.0,false)
	mix._pace.observe(91.0,false)
	mix.callout(&"boss_hit")
	var last_line := mix._speech.stream
	t.check(scene.cast_ultra("solar_guillotine") and mix._ultra.playing, "an Ultra is live before victory")
	scene.apply_test_damage_boss(5000.0)
	t.check(mix._speech.stream == last_line and mix._speech.playing and mix._lines.front()[2] == &"boss_victory",
		"victory keeps the spoken sentence and drops queued combat dialogue")
	s = scene.get_state()
	t.check(s["state"] == "victory" and float(s["boss_hp"]) <= 0.0, "defeating the Proprietor enters victory")
	t.check(scene.rig().is_shattered(), "the Proprietor shatters into a confetti sunrise")
	_advance(scene, 0.4)
	t.check(not scene._ultras.active and not mix._ultra.playing and not mix._music.playing,
		"the battle score and Ultra end together before the victory menu")
	_advance(scene, 7.1)
	t.check(String(scene.get_state()["menu"]) == "victory", "the victory menu follows the celebration")
	t.check(defeated.is_empty() and lobby == 0, "no hand-off before the player chooses")
	scene.menu_action(&"continue")
	t.check(defeated.size() == 1 and bool(defeated[0]["victory"]) and lobby == 0, "Return to Lobby emits boss_defeated with a victory summary")
	if defeated.size() == 1:
		t.check(int(defeated[0]["confetti_spent"]) == BILLION - int(scene.get_state()["reserve_ammo"]), "the summary accounts for spent confetti")
	scene.step(DT)
	scene.menu_action(&"lobby")
	t.check(defeated.size() == 1 and lobby == 0, "the hand-off fires exactly once")
	scene.queue_free()

	# A fatal sweep used to draw its blades again after the death callback.
	var fatal := _make(0, true, true)
	fatal.skip_intro()
	fatal._player_hp = 1.0
	fatal._player.position = fatal._rig.position + Vector3(0, 0, 3)
	fatal.force_attack(&"cleave")
	_advance(fatal, 1.8)
	t.check(fatal.get_state()["state"] == "defeat" and not fatal.attacks().is_busy(),
		"a lethal cut ends his attack")
	fatal.queue_free()

	# --- Defeat, Try Again, pause and lobby --------------------------------------------
	var b := _make(5000000, true, true)
	t.check(int(b.get_state()["reserve_ammo"]) == 5000000, "a configured reserve is used as given")
	b.skip_intro()
	t.check(b.press_action(&"burst") and int(b.get_state()["reserve_ammo"]) == 4500000, "bursts draw from the configured reserve")
	_advance(b, 0.6)
	var arena := b.get_node(^"Arena") as Arena
	arena.flash_lightning()
	t.check(arena._bolt_time == 0.0, "reduced motion mutes the lightning")
	b.apply_test_damage_player(60.0)
	b.apply_test_damage_player(60.0)
	s = b.get_state()
	t.check(s["state"] == "defeat" and float(s["player_hp"]) <= 0.0, "zero HP means defeat")
	t.check(not b.press_action(&"burst") and not b.press_action(&"pause"), "no firing or pausing while swept away")
	t.check(b.hud().banner_text() == "SWEPT AWAY" or b.hud()._banner_length > 0.0, "death gets the screen to itself")
	_advance(b, 2.9)
	t.check(String(b.get_state()["menu"]) == "defeat", "the SWEPT AWAY menu appears")
	b.menu_action(&"retry")
	s = b.get_state()
	t.check(s["state"] == "intro" and is_equal_approx(float(s["player_hp"]), 100.0) and is_equal_approx(float(s["boss_hp"]), 9000.0), "Try Again restores both health bars")
	t.check(int(s["magazine"]) == 18 and int(s["reserve_ammo"]) == 20000000 and int(s["flasks"]) == 5 and int(s["phase"]) == 1 and int(s["attempts"]) == 2, "Try Again resets tonics and phase, and thirty shots join the ten")
	t.check(String(s["menu"]) == "" and not b.rig().is_shattered(), "the menu closes on a fresh Proprietor")
	_advance(b, 1.3)
	t.check(b.get_state()["state"] == "fight", "the retry intro is short")
	_check_free_controls(b)
	t.check(b.press_action(&"pause") and bool(b.get_state()["paused"]) and String(b.get_state()["menu"]) == "pause", "Esc pauses")
	_advance(b, 1.0)
	t.check(not b.press_action(&"burst") and not b.press_action(&"dodge") and not b.curtain_call().busy(), "a paused fight ignores actions")
	b.menu_action(&"resume")
	t.check(not bool(b.get_state()["paused"]) and String(b.get_state()["menu"]) == "", "Resume closes the pause menu")
	t.check(b.press_action(&"pause"), "pause again")
	var heard: Array = []
	b.setting_changed.connect(func(id: String, value: Variant) -> void: heard.append([id, value]))
	b.settings = {"volume": 0.6}
	b.menu_action(&"settings")
	var card = b._hud._settings
	t.check(card.page == "settings" and is_equal_approx(card.find_child("SettingsPanel", true, false).volume.value, 0.6),
		"the fight opens the hotel's own settings card")
	card.find_child("SettingsPanel", true, false).volume.value = 0.4
	t.check(heard == [["volume", 0.4]] and is_equal_approx(b.settings.volume, 0.4), "a change reaches the host once")
	card.back()
	t.check(card.page.is_empty() and b._hud.menu_kind() == &"pause" and b._hud._menu_root.visible and bool(b.get_state()["paused"]),
		"Back returns to the fight's pause menu")
	b.menu_action(&"lobby")
	t.check(lobby == 1 and defeated.size() == 1, "Return to Lobby without a win emits exit_to_lobby")
	b.queue_free()
	t.finish(self)
