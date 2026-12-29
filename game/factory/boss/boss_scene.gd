extends Node3D
## THE PROPRIETOR: the third-person Souls-like finale of the Confetti Works.
##
## Self-building arena controller. Add the node (or boss_scene.tscn) to the
## tree, optionally after configure(), and it builds the arena, the boss, Nick
## the Cleaner (cleaner_rig.gd) with Curtain Call in his right hand, the
## over-the-shoulder camera and the HUD. It emits exactly one of
## `boss_defeated` or `exit_to_lobby` when the player leaves; the host frees it.
##
## Controls: WASD move (camera-relative), mouse orbit, Space jump (vaults the
## shockwave rings and tidal waves), Shift tap = Souls dodge roll and Shift
## hold = sprint (Ctrl or Alt also roll), LMB Light Blast (hold for repeat),
## hold RMB to aim, Q Rift Tear, R reload, E Overpressure Riposte,
## F Sun Tonic, Tab / middle click toggle lock-on, Esc pause.
##
## Determinism: everything advances in step(delta). _process calls it; a test
## can set_process(false) and call step() with a fixed delta. Curtain Call and
## the cleaner rig are driven from step() too, so pausing freezes them.

## Checkpoint while the victory sequence plays. The window can close during
## the result screen or a rematch without a trip back to the lobby.
signal victory_reached(summary: Dictionary)
## Nick was swept away. The host keeps the count between visits.
signal fight_lost()
## The player left the victory screen, or left later after a rematch.
signal boss_defeated(summary: Dictionary)
## Final, immutable-by-convention numbers for a win, loss, restart or exit.
signal attempt_finished(stats: Dictionary)
## The player quit from pause or defeat without ever winning.
signal exit_to_lobby()
## Main menu or Quit game, from the pause menu. "hall" is the last hall.
signal leave_requested(id: String)
## One shared Settings control changed. The host stores and applies it.
signal setting_changed(id: String, value: Variant)

const BossCameraRig = preload("res://game/factory/boss/boss_camera_rig.gd")
const Controls = preload("res://game/controls.gd")
const Options = preload("res://game/options.gd")
const Arena = preload("res://game/factory/boss/boss_arena.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const Director = preload("res://game/factory/boss/proprietor_director.gd")
const Attempt = preload("res://game/factory/boss/boss_attempt.gd")
const Attacks = preload("res://game/factory/boss/boss_projectiles.gd")
const LookMotion = preload("res://game/look_motion.gd")
const Hud = preload("res://game/factory/boss/boss_hud.gd")
const BossAudio = preload("res://game/factory/boss/boss_audio.gd")
const BossMeshes = preload("res://game/factory/boss/boss_meshes.gd")
const Cleaner = preload("res://game/factory/boss/cleaner_rig.gd")
const CurtainCallScene = preload("res://game/curtain_call/curtain_call.tscn")
const CurtainCall = preload("res://game/curtain_call/curtain_call.gd")
const UltraMgr = preload("res://game/factory/boss/boss_ultra_manager.gd")
const Build = preload("res://game/campaign/boss_build.gd")

const Melee = preload("res://game/factory/boss/boss_melee.gd")
const Ending = preload("res://game/factory/boss/boss_ending.gd")
const Book = preload("res://game/factory/boss/boss_book.gd")

const SightedAttacks = Attacks

const INTRO := &"intro"
const FIGHT := &"fight"
const TRANSITION := &"transition"
const VICTORY := &"victory"
const DEFEAT := &"defeat"

const DEFAULT_AMMO := 1000000000
## Tickets he carries besides the loaded ones, and what a blow wins back.
const SPARE_TICKETS := 18
const EARN_LIGHT := 1
const EARN_HEAVY := 3
const EARN_RIPOSTE := 8
## One Curtain Call ticket is half a million pieces of confetti.
const TICKET_PIECES := 500000
## Full encounter budget. The split and assisted start always follow it.
const BOSS_MAX_HP := 9000.0
const PHASE_RATIO := 0.5
const PHASE_TWO_HP := BOSS_MAX_HP * PHASE_RATIO
@export_range(1.0, 100000.0, 1.0, "or_greater") var maximum_health := BOSS_MAX_HP:
	set(value):
		if _attempts == 0 and is_finite(value) and value >= 1.0:
			maximum_health = value
			_boss_hp = value

var phase_two_health: float:
	get: return maximum_health * PHASE_RATIO
const PLAYER_MAX_HP := 100.0

const STAMINA_MAX := 100.0
const STAMINA_REGEN := 36.0
const STAMINA_DELAY := 0.5
## An empty bar takes this long to start coming back.
const STAMINA_SPENT_DELAY := 0.36
## Any stamina at all allows an action. Overspending leaves a debt to recover.
const STAMINA_DEBT := -8.0
## A swing asked for while he was spent waits until this much is back.
const BREATH := 19.0
const SPRINT_DRAIN := 18.0
## After sprinting the gauge dry, Shift works again from this much stamina.
const SPRINT_RESUME := 20.0

## A weighty roll in any of eight directions: 0.44 s of travel, untouchable for
## the first 0.30 s, then feet-planted recovery. A jump cancels the recovery.
## With no direction held Nick hops back instead: cheaper, shorter, less safe.
const DODGE_COST := 20.0
const DODGE_BUFFER := 0.15
const DODGE_TIME := 0.44
const DODGE_RECOVERY := 0.16
const DODGE_TOTAL := DODGE_TIME + DODGE_RECOVERY
const DODGE_IFRAMES := 0.40
const DODGE_SPEED := 11.2
const BACKSTEP_COST := 12.0
const BACKSTEP_TIME := 0.30
const BACKSTEP_TOTAL := 0.46
const BACKSTEP_IFRAMES := 0.18
const BACKSTEP_SPEED := 11.0
## A press during another move is kept this long and runs as soon as it can.
const INPUT_QUEUE := 0.40

const UNFOLD_BEFORE := 1.1
## Folding the weapon over takes this long. Mid-attack it is an attack itself.
const SWITCH_TIME := 0.34
const SWITCH_BLAST := 18.0
## The bell throws him this fast off the Proprietor: about a metre and a half.
const SWITCH_SHOVE := 14.0
const SWITCH_POISE := 14.0

const RUN_SPEED := 5.8
## Nobody jokes when the next blow could bring the danger line.
const BANTER_HP := 55.0
const SPRINT_SPEED := 9.0
const SPRINT_HOLD := 0.18
const ACCELERATION := 18.0
const BRAKING := 20.0
const AIR_CONTROL := 12.0
const STRAFE_SPEED := 4.5
const TURN_RATE := 8.0
## Space jump: ~1.09 m apex and ~0.56 s in the air, limited air control. Above
## Attacks.GROUND_CLEAR (0.45 m, about 0.42 s of the arc) Nick's boots clear
## every shockwave ring and tidal crest. It costs a little stamina but never
## needs any, so a shockwave can always be jumped.
const JUMP_SPEED := 7.8
const GRAVITY := 28.0
const JUMP_COST := 10.0
## A Space press during a roll's travel or a hit-stun jumps as soon as it can.
const JUMP_BUFFER := 0.2

## One mistake should never cascade into several hits while Nick is stunned.
const HIT_GRACE := 0.90
const HIT_STUN := 0.40
const KNOCKBACK_SPEED := 10.0
## The heaviest blows put Nick on his back. He cannot be hit until he is up.
const KNOCKDOWNS := [&"overhead", &"leap", &"dash", &"impale", &"plummet"]
const KNOCKDOWN_STUN := 1.15
const KNOCKDOWN_SPEED := 24.0

## The world holds its breath for this long when the blade bites.
const HIT_STOP := 0.065
const HIT_STOP_HEAVY := 0.12
const HIT_STOP_SPEED := 0.05

## Light Blast (LMB): fires on the click (the confetti slug leaves the bell
## the same frame). Holding the trigger repeats at a slightly slower pace.
const LIGHT_COST := 7.0
const LIGHT_TIME := 0.17
const LIGHT_REPEAT := 0.20
const LIGHT_SLOW := 0.92
const ADS_SLOW := 0.72
const AIM_STANCE_TIME := 0.50
## Per-shot camera kick: pitch bump (rad) and FOV punch (deg), recovering at
## RECOIL_RECOVERY per second.
const LIGHT_RECOIL := 0.018
const LIGHT_FOV_PUNCH := -1.5
const HEAVY_RECOIL := 0.06
const HEAVY_FOV_PUNCH := -4.5
const RECOIL_RECOVERY := BossCameraRig.RECOIL_RECOVERY
const LIGHT_TICKETS := 1
const COMBO_WINDOW := 0.6
const COMBO_BUFFER := 0.2
## Heavy Rift Tear (Q): braced wind-up, dodge-cancelable in its first 40%.
const HEAVY_COST := 30.0
const HEAVY_TICKETS := 4
const HEAVY_WINDUP := 0.52
const HEAVY_CANCEL := 0.4
const HEAVY_SLOW := 0.35
const HEAVY_FOLLOW := 0.6
## Curtain Call's authored Charge (60 frames) plus the six-frame release.
const CURTAIN_HEAVY_AUTHORED := 1.1
const HEAVY_RATE := CURTAIN_HEAVY_AUTHORED / HEAVY_WINDUP
## Legacy names for hosts and tests written against the first-person fight.
const BURST_TICKETS := LIGHT_TICKETS
const FINALE_TICKETS := HEAVY_TICKETS
const BURST_PIECES := TICKET_PIECES
const FINALE_PIECES := HEAVY_TICKETS * TICKET_PIECES
const FINALE_WINDUP := HEAVY_WINDUP
const MAGAZINE_SIZE := 18
## Four-beat mechanical reload: 1.15 s manual, 0.80 s from an empty magazine.
const ACTIVE_RELOAD := 0.80
const MANUAL_RELOAD := 1.15
## [time on the manual clock, audio cue]. The empty reload scales the same
## beats; the magazine refills on the slam.
const RELOAD_BEATS := [[0.05, &"reload_latch"], [0.28, &"reload_eject"], [0.62, &"reload_slam"], [0.88, &"reload_rack"]]

const FLASKS := 5
const FLASK_HEAL := 45.0
const FLASK_TIME := 1.25
## A roll can leave the last of the tonic, once it has gone down.
const FLASK_ROLL := 0.35
const CAST_TIME := 1.05
const CAST_AT := 0.62
const CAST_COST := 25.0
const FLASK_HEAL_AT := 0.72

## Poise: 100 points of stagger damage break the Proprietor to his knees.
const POISE_MAX := 100.0
const POISE_RESIST := 1.6
const POISE_REGEN := 3.0
const POISE_REGEN_DELAY := 5.0
var _resist := 0.0
var _director := Director.new()
var _seen_actions := Vector3i.ZERO
var _collision_view: Control
const STAGGER_TIME := 3.4
const STAGGER_MULT := 1.2
## Overpressure Riposte: attack (or E) within reach of the kneeling Proprietor.
const RIPOSTE_RANGE := 3.2
const RIPOSTE_TIME := 1.35
const RIPOSTE_FRONT := 1.3
## He is dragged round this far at most. Nick walks the rest.
const RIPOSTE_DRAG := 0.4
const RIPOSTE_REACH := 1.75
const RIPOSTE_ALIGN := 0.26
const RIPOSTE_FIRE := 0.50
const RIPOSTE_TEAR := 0.98

## In this fight an Ultra is one earned blow: over quickly, and worth a few
## good swings instead of half his life.
const ULTRA_RATE := Build.RATE
const ULTRA_SHARE := 0.68
const ULTRA_GAIN := 1.12
const CHRONO_RATE := 0.35
## Like every skill in the hotel it rests half a minute at least. The charge
## waits one good blow below full until then.
const ULTRA_REST := 30.0
const ULTRA_HELD := 96.0

## Losses before the fight offers to begin where his wings open.
const HALF_AFTER := 3
## The bought second try puts Nick back on his feet once, with this much health.
const SECOND_TRY_HP := 50.0
const SECOND_TRY_GRACE := 2.4

const INTRO_TIME := 3.0
const RETRY_INTRO_TIME := 1.2
const TRANSITION_TIME := 2.0
const VICTORY_FADE := 0.36
## The morning, the mask, then the menu. A press asks for the menu at once.
const VICTORY_MENU_DELAY := 7.4
const VICTORY_SKIP_AFTER := 1.6
const VICTORY_TITLE_TIME := 4.2
## He comes apart slowly at first.
const VICTORY_SLOW := 0.35
const VICTORY_SLOW_TIME := 1.1
const DEFEAT_MENU_DELAY := 2.8
const SPAWN := Vector3(0, 0, 12.5)

## Two bodies cannot share this much ground.
const BOSS_CLEARANCE := 1.6
## How fast he turns: on guard, and while a blow is drawn back.
const BOSS_TURN := 1.9
## He steps round once Nick is this far off his nose (32 degrees).
const BOSS_PIVOT_FROM := 0.56
const BOSS_AIM_TURN := 2.4

## Public tuning constants retained for arena hosts and scripted demos.
const FOV := BossCameraRig.FOV
const CAM_PIVOT := BossCameraRig.CAM_PIVOT
const CAM_SHOULDER := BossCameraRig.CAM_SHOULDER
const CAM_DISTANCE := BossCameraRig.CAM_DISTANCE
const ADS_DISTANCE := BossCameraRig.ADS_DISTANCE
const ADS_SHOULDER := BossCameraRig.ADS_SHOULDER
const ADS_FOV := BossCameraRig.ADS_FOV
const AIM_RANGE := BossCameraRig.AIM_RANGE
const CAM_PULLBACK := BossCameraRig.CAM_PULLBACK
const CAM_RIPOSTE := BossCameraRig.CAM_RIPOSTE
const CAM_MIN_Y := BossCameraRig.CAM_MIN_Y
const CAM_MAX_RADIUS := BossCameraRig.CAM_MAX_RADIUS
const CAM_BOSS_RADIUS := BossCameraRig.CAM_BOSS_RADIUS
const CAM_BOSS_TOP := BossCameraRig.CAM_BOSS_TOP
const HERO_PITCH := BossCameraRig.HERO_PITCH
const PITCH_MIN := BossCameraRig.PITCH_MIN
const PITCH_MAX := BossCameraRig.PITCH_MAX
const MOUSE_SENSITIVITY := BossCameraRig.MOUSE_SENSITIVITY
## Render layer 20 carries Nick and Curtain Call, so the hero fill lights
## touch them and never spill onto the arena.
const HERO_LAYER := 1 << 19
const WEAPON_LAYER := HERO_LAYER

## The boss picks its own attacks and glides. Tests and scripted demos can
## hold it and use force_attack() instead.
var ai_enabled := true

var _start_ammo := DEFAULT_AMMO
var _reserve := DEFAULT_AMMO
var _spare := SPARE_TICKETS
var _low := false
var _reduced := false
## Fights lost against him so far. The host sets it from the save.
var losses := 0
## The paper the last lost try brought for the next one.
var _paper_won := 0
## Shows for a moment what the paper left is too little for.
var _short_time := 0.0
## Runs after an [X] that came before the charge was full.
var _early_time := 0.0
## Help bought in the Works, `boss_help` in the campaign's kit:
## {"tonic": bool, "second_try": bool}. Missing means none.
var help := {}
## The host keeps a trophy for a first win; the victory card says so.
var crown_waits := false
## The player's stored settings, shown by the shared card.
var settings: Dictionary = {}
## The Works can be opened again from here: for more paper, or the Help Stand.
var from_works := false
var _effects_volume := 1.0
var _music_volume := 1.0
var _voice_volume := 1.0
var _cleaner_gain := 1.0
var _narrator_gain := 1.0
var _subtitles := true

var _built := false
var staged := false
## Metres. The Proprietor is over four metres tall.
const SHADOW_FROM := 0.35
var _build_jobs: Array[Callable] = []
var _asset_job := -1
var _prepared_assets: Array[Resource] = []
var _exited := false
var _rng := RandomNumberGenerator.new()
var _arena: Arena
var _rig: Rig
var _attacks: SightedAttacks
var _hud: Hud
var _audio: BossAudio
var _player: Node3D
var _cleaner: Cleaner
var _weapon_mount: Node3D
var _hero_fill: OmniLight3D
var _hero_rim: OmniLight3D
var _weapon_voices: Array[AudioStreamPlayer] = []
var _curtain: CurtainCall
var _curtain_ok := false
var _ultras: UltraMgr
var _ultra_charge := 0.0
var _ultra_rest := 0.0
var _ultra_list: Array[String] = UltraMgr.ids()
var _ultra_index := 0
var _ultra_slow := false
var _campaign_belt: RefCounted
var _maxed_practice := false
var _journey: RefCounted
var _loadout := Build.new()
var _ticket_fraction := 0
var _regen := STAMINA_REGEN

## This attempt began at the second half.
var _half := false
## The bought second try is still there, and whether this attempt used it.
var _second_try := false
var _second_try_used := false
var _ending: Ending

var _state: StringName = INTRO
var _state_time := 0.0
var _intro_length := INTRO_TIME
var _paused := false
var _menu_shown := false
var _time := 0.0

var _boss_hp := BOSS_MAX_HP
var _phase := 1
var _poise := POISE_MAX
var _poise_idle := 0.0
var _stagger := 0.0
var _stagger_riposted := false
var _ai_cooldown := 0.0
## Where Nick's blade was a frame ago.
var _blade_was: Array = []
var _combo_queue: Array[Dictionary] = []
var _boss_vel := Vector3.ZERO
var _boss_was := Vector3.ZERO
var _circle := 1.0
var _pivot_time := 0.0
var _pivot_length := 0.4
var _pivot_by := 0.0
var _pivot_done := 0.0
var _stance_time := 0.0

var _player_hp := PLAYER_MAX_HP
var _stamina := STAMINA_MAX
var _stamina_wait := 0.0
## The whole wait since the bar ran dry, for the countdown on the HUD.
var _breath_from := 0.0
var _sprinting := false
var _sprint_spent := false
var _test_sprint := false
var _flasks := FLASKS
var _drink := 0.0
var _casting := 0.0
var _cast_id := ""
var _drink_healed := false
var _dodge := 0.0
var _dodge_total := 0.0
var _dash_wait := 0.0
var _jump_velocity := 0.0
var _stride := 0.0
var _foot := 0
var _dry := false
var _boot_at := -1.0
var _jump_buffer := 0.0
var _jumps := 0
var _vaults := 0
var _dodge_dir := Vector3.ZERO
var _iframes := 0.0
var _grace := 0.0
var _hit_stun := 0.0
var _knock := Vector3.ZERO
var _hop := 0.0
var _facing := 0.0
var _melee := Melee.new()
var _strike_held := false
var _hit_stop := 0.0
var _backstep := false
var _roll_follow := 0.0
var _queued: StringName = &""
## Where the stick pointed when that press was made.
var _queued_dir := Vector3.ZERO
var _queue_time := 0.0
var _swings := 0

## Keep a single writable camera state for gameplay, scripted demos and tests.
var _camera_rig := BossCameraRig.new()
var _camera: Camera3D:
	get: return _camera_rig.camera
	set(value): _camera_rig.camera = value
var _yaw: float:
	get: return _camera_rig.yaw
	set(value): _camera_rig.yaw = value
var _pitch: float:
	get: return _camera_rig.pitch
	set(value): _camera_rig.pitch = value
var _cam_dist: float:
	get: return _camera_rig.cam_dist
	set(value): _camera_rig.cam_dist = value
var _cam_extra: float:
	get: return _camera_rig.cam_extra
	set(value): _camera_rig.cam_extra = value
var _sprint_pull: float:
	get: return _camera_rig.sprint_pull
	set(value): _camera_rig.sprint_pull = value
var _death: float:
	get: return _camera_rig.death
	set(value): _camera_rig.death = value
var _shake: float:
	get: return _camera_rig.shake
	set(value): _camera_rig.shake = value
var _recoil_pitch: float:
	get: return _camera_rig.recoil_pitch
	set(value): _camera_rig.recoil_pitch = value
var _fov_punch: float:
	get: return _camera_rig.fov_punch
	set(value): _camera_rig.fov_punch = value
var _fov_base: float:
	get: return _camera_rig.fov_base
	set(value): _camera_rig.fov_base = value
var _lock_offset: Vector2:
	get: return _camera_rig.lock_offset
	set(value): _camera_rig.lock_offset = value
var _ads_blend: float:
	get: return _camera_rig.ads_blend
	set(value): _camera_rig.ads_blend = value
var _cam_pivot: Vector3:
	get: return _camera_rig.cam_pivot
	set(value): _camera_rig.cam_pivot = value
var _cam_shoulder: float:
	get: return _camera_rig.cam_shoulder
	set(value): _camera_rig.cam_shoulder = value

var _move_speed := 0.0
var _vel := Vector3.ZERO
var _bank := 0.0
var _shift_held := false
var _shift_time := 0.0
var _locked := false
## The last blow and how Nick stood when it landed, and how often each one has:
## the defeat card explains them.
var _last_blow := {}
var _hits := {}
var _since_roll := INF
var _ads := false
var _aim_stance_timer := 0.0
## Curtain Call has two shapes: the gun, and the paper blade that folds out of
## its bell. [V] or the wheel turns one into the other.
var _gun_form := true
var _switching := 0.0
## A change that was knocked out of his hands, for the panel to show.
var _form_lost := 0.0
## Seconds left of the slide back from the bell's own blast.
var _shoved := 0.0
var _unfolded := false
var _form_known := false
var _switches := 0
var _repeat_time := 0.0
var _test_move := Vector2.ZERO
## LMB is down: keep firing on the light rhythm.
var _trigger_held := false

var _magazine := MAGAZINE_SIZE
var _reloading := false
var _reload_time := 0.0
var _reload_length := MANUAL_RELOAD
var _reload_queued := false
var _reload_beat := 0
var _charging := false
var _charge_time := 0.0
var _heavy_active := false
var _heavy_time := 0.0
var _light_time := 0.0
var _combo := 0
var _combo_window := 0.0
var _light_buffered := false
var _buffer_time := 0.0
var _riposting := false
var _riposte_time := 0.0
var _riposte_fired := false
var _riposte_from := Vector3.ZERO
var _riposte_turn := 0.0
var _riposte_by := 0.0
var _riposte_torn := false
## Shown the key once; after that the open works say enough.
static var _riposte_known := false
var _first_hit := false
var _danger := false
var _last_finale_cost := 0

var _sensitivity := 1.0
var _attempts := 0
var _deaths := 0
var _victories := 0
var _attempt := Attempt.new()
var _fight_time: float:
	get: return _attempt.elapsed
var attempt_reports: Array[Dictionary] = []
var _flasks_used := 0
var _damage_taken := 0.0
var _damage_dealt := 0.0
var _ultra_damage := 0.0
## What did how much of it, for the last page: blade, gun, riposte or an Ultra.
var _tally := {}
var _bursts := 0
var _finales := 0
var _ripostes := 0
var _dodges := 0
var _staggers := 0
var _spent := 0
var _victory_summary := {}

# --- public API -------------------------------------------------------------

## Call before adding to the tree for full effect. Ammo <= 0 means the
## default billion-piece reserve. Quality and motion settings also apply live.
func configure(confetti_ammo: int, low_graphics: bool, reduced_motion: bool) -> void:
	_start_ammo = confetti_ammo if confetti_ammo > 0 else DEFAULT_AMMO
	_reserve = _start_ammo
	_magazine = 0
	_spare = SPARE_TICKETS + MAGAZINE_SIZE
	_fill()
	_low = low_graphics
	_reduced = reduced_motion
	if not _built:
		return
	_arena.set_quality(_low, _reduced)
	_rig.reduced_motion = _reduced
	_rig.low_graphics = _low
	_attacks.low_graphics = _low
	_attacks.reduced_motion = _reduced
	_hud.reduced_motion = _reduced
	_cleaner.reduced_motion = _reduced
	if _curtain != null:
		_curtain.reduced_motion = _reduced

## The Ultras this fight offers, in switching order. Without a campaign belt
## (quick launch) all six stay available.
func set_ultras(ids: Array[String]) -> void:
	if _campaign_belt or _maxed_practice:
		return
	_ultra_list = ids.duplicate()
	_ultra_index = 0

## Standalone practice never creates or edits a campaign belt.
func equip_maxed_practice() -> void:
	if _built or _campaign_belt or _journey:
		return
	_maxed_practice = true
	help = {"tonic": true, "second_try": true}
	_read_belt()

## Read the campaign before staging assets, then again only at a new attempt.
## Changing keys at the bench cannot change a cast already in flight.
func bring_belt(belt: RefCounted, journey: RefCounted = null) -> void:
	if _built or _maxed_practice:
		return
	_campaign_belt = belt
	_journey = journey
	_read_belt()

func _read_belt() -> void:
	if _loadout.fired.is_connected(_on_passive_fired):
		_loadout.fired.disconnect(_on_passive_fired)
	_loadout = Build.new(_campaign_belt, _maxed_practice)
	_loadout.fired.connect(_on_passive_fired)
	_ultra_list = _loadout.ultras
	_ultra_index = 0
	_regen = STAMINA_REGEN * _loadout.stamina_multiplier

func _on_passive_fired(id: String) -> void:
	if not _built or _state != FIGHT or _paused or _exited:
		return
	_hud.notify_passive(id, _low or _reduced)
	_audio.play_passive(id)

## Legacy single level for every boss sound, including zero.
func set_effects_volume(value: float) -> void:
	set_audio_settings(value, value, value)

func set_audio_settings(effects: float, music: float, voice: float) -> void:
	_effects_volume = clampf(effects, 0.0, 1.0)
	_music_volume = clampf(music, 0.0, 1.0)
	_voice_volume = clampf(voice, 0.0, 1.0)
	_apply_audio()

## Campaign settings: one overall level, per-speaker commentary gains (the
## Cleaner and the Narrator) and whether captions are shown.
func set_reduced_motion(value: bool) -> void:
	_reduced = value
	for part in [_rig, _attacks, _hud, _cleaner, _curtain, _arena]:
		if part != null:
			part.reduced_motion = value

func set_audio_preferences(volume: float, cleaner_gain: float, narrator_gain: float, subtitles_enabled: bool) -> void:
	var level := clampf(volume, 0.0, 1.0)
	_effects_volume = level
	_music_volume = level
	_voice_volume = level
	_cleaner_gain = clampf(cleaner_gain, 0.0, 2.0)
	_narrator_gain = clampf(narrator_gain, 0.0, 2.0)
	_subtitles = subtitles_enabled
	_apply_audio()

func _apply_audio() -> void:
	if _audio != null:
		_audio.set_levels(_effects_volume, _music_volume, _voice_volume)
		_audio.set_voice_gains(_cleaner_gain, _narrator_gain)
	if _hud != null:
		_hud.subtitles_enabled = _subtitles
	if _curtain != null:
		_curtain.effects_volume = _effects_volume * 0.65

func set_sensitivity(value: float) -> void:
	_sensitivity = clampf(value, 0.1, 4.0)

func get_state() -> Dictionary:
	return {
		"boss_hp": _boss_hp,
		"boss_max_hp": maximum_health,
		# The health boundary applies immediately, including the beat
		# between the two halves of a riposte. Only the animation waits.
		"phase": 2 if _boss_hp <= phase_two_health else 1,
		"pressure": Director.pressure(_boss_hp / maximum_health),
		"follow_up": not _combo_queue.is_empty() or (_attacks != null and _attacks._chained),
		"combo_depth": _director.depth if _attacks != null and _attacks.is_busy() else 0,
		"signature_beat": _attacks.signature_beat if _attacks != null else 0,
		"player_hp": _player_hp,
		"player_max_hp": PLAYER_MAX_HP,
		"stamina": _stamina,
		"magazine": _magazine,
		"reserve_ammo": _reserve,
		"state": String(_state),
		"dodging": _dodge_total > 0.0,
		"rolling": _dodge > 0.0,
		"swing": String(_melee.move),
		"swing_cut": _melee.cutting(),
		"queued": String(_queued),
		"dodge_kind": String(Cleaner.BACKSTEP if _backstep else Cleaner.ROLL) if _dodge_total > 0.0 else "",
		"dash_cooldown": _dash_wait,
		"jump_height": _hop,
		"airborne": _hop > 0.0 or _jump_velocity > 0.0,
		"jumps": _jumps,
		"vaults": _vaults,
		"invulnerable": _iframes > 0.0,
		"hit_stun": _hit_stun > 0.0,
		"paused": _paused,
		"flasks": _flasks,
		"second_try": _second_try,
		"from_half": _half,
		"attack": String(_attacks.attack) if _attacks != null else "",
		"attack_stage": String(_attacks.stage) if _attacks != null else "",
		"staggered": _stagger > 0.0,
		"poise": _poise,
		"poise_max": _poise_full(),
		"open": _attacks != null and _attacks.open(),
		"riposte_ready": _riposte_ready(),
		"riposting": _riposting,
		"reloading": _reloading,
		"reload_beat": _reload_beat,
		"charging": _charging,
		"combo": _combo,
		"sprinting": _sprinting,
		"locked_on": _locked,
		"ads": _ads,
		"gun": _gun_form,
		"ads_blend": _ads_blend,
		"velocity": _vel,
		"curtain_ready": _curtain_ok,
		"menu": String(_hud.menu_kind()) if _hud != null else "",
		"victories": _victories,
		"attempts": _attempts,
		"position": _player.position if _player != null else Vector3.ZERO,
		"facing": _facing,
		"boss_position": _rig.position if _rig != null else Vector3.ZERO,
		"camera_distance": _cam_dist,
	}

func apply_test_damage_boss(amount: float) -> void:
	_damage_boss(amount, false, 0.0)

## Respects dodge i-frames (that is what the hook is for) but not the short
## post-hit grace, so consecutive test hits all land.
func apply_test_damage_player(amount: float) -> void:
	_hurt(amount, &"test", true)

## Same entry point the keyboard and mouse use: light (or burst), heavy (or
## finale), riposte, reload, dodge, jump, flask, lock, pause.
func press_action(action: StringName) -> bool:
	var done := _perform(action)
	# Remember a press made during another move, and run it when that ends.
	if not done and action in [&"light", &"strong", &"dodge", &"flask", &"heavy", &"riposte", &"ultra", &"switch"] and _is_live() and (_mid_move() or _breath_left() > 0.0):
		_queued = action
		_queued_dir = _move_vector()
		# The last thing asked for comes out of whatever he is caught in.
		_queue_time = clampf(_free_in(action) + 0.15 + (BREATH / _regen if _stamina <= 0.0 else 0.0), INPUT_QUEUE, 1.25)
		if action == &"dodge":
			_queue_time = DODGE_BUFFER
	elif done:
		_queued = &""
	return done

## Seconds until a spent bar allows anything again, once that is close.
func _breath_left() -> float:
	if _stamina > 0.0:
		return 0.0
	var left := _breath()
	return left if left < 0.25 else 0.0

## The honest wait: nothing comes back while a swing or a roll still runs.
func _breath() -> float:
	var busy := _dodge_total
	if _melee.busy():
		busy = float(_melee.spec().windup) + float(_melee.spec().cut) + float(_melee.spec().recover) - _melee.time
	return maxf(maxf(_stamina_wait, busy), 0.0) - minf(_stamina, 0.0) / _regen

func _mid_move() -> bool:
	return _melee.busy() or _dodge_total > 0.0 or _hit_stun > 0.0 or _drink > 0.0 or _riposting or _casting > 0.0 \
		or _heavy_active or _switching > 0.0 or _light_time > 0.0 or _hop > 0.0 or _jump_velocity > 0.0

## Seconds until the move he is in lets go of him.
func _free_in(action: StringName) -> float:
	if _drink > 0.0:
		return _drink - (FLASK_ROLL if action == &"dodge" else 0.0)
	if _melee.busy():
		var out: StringName = &"roll" if action == &"dodge" else &"chain"
		return float(_melee.spec().get(out, 0.0)) - _melee.recovered()
	return maxf(maxf(maxf(_dodge_total, _hit_stun), _casting), _breath_left())

func _service_queue(delta: float) -> void:
	if _queued == &"":
		return
	_queue_time -= delta
	if _queue_time <= 0.0 or not _is_live():
		_queued = &""
	elif _stamina < BREATH and _breath_from > 0.0 and _queued != &"dodge" and _queued != &"flask":
		# Out of breath: a roll may still save him, a swing waits until he can pay for it.
		pass
	elif _perform(_queued):
		_queued = &""

func _perform(action: StringName) -> bool:
	match action:
		&"light":
			if _gun_form and not _ads and _can_riposte():
				return _try_riposte()
			return _try_light() if _shoots() else _try_strike()
		&"switch":
			return _try_switch()
		&"strong":
			return _try_strike(true)
		&"burst":
			return _try_light()
		&"heavy", &"finale":
			return _try_heavy()
		&"riposte":
			return _try_riposte()
		&"ultra":
			return cast_ultra()
		&"reload":
			return _try_reload()
		&"dodge":
			return _try_dodge()
		&"jump":
			return _try_jump()
		&"flask":
			return _try_flask()
		&"lock":
			if not _is_live():
				return false
			_locked = not _locked
			_lock_offset = Vector2.ZERO
			_audio.play(&"lock", -8.0, 1.0 if _locked else 0.72)
			return true
		&"pause":
			return _toggle_pause()
	return false

## Menu buttons route here: resume, restart, retry, half, fight_again, lobby, continue.
func menu_action(action: StringName) -> void:
	_on_menu_action(action)

## Movement override for tests and scripted demos (x strafe, y back),
## relative to the camera like the keyboard.
func set_test_move(direction: Vector2, sprint := false) -> void:
	_test_move = direction
	_test_sprint = sprint

func skip_intro() -> void:
	if _state == INTRO:
		_enter_fight()

## Options as for Attacks.begin_attack: hand, hold, tempo, lunge, feint,
## passes and ender.
func force_attack(kind: StringName, options := {}) -> void:
	if _state != FIGHT:
		return
	_attempt.close()
	_combo_queue.clear()
	_director.interrupt()
	_attacks.begin_attack(kind, _phase, _player.global_position, options)

func retry() -> void:
	_on_menu_action(&"retry")

func attacks() -> Attacks:
	return _attacks

func rig() -> Rig:
	return _rig

func cleaner() -> Cleaner:
	return _cleaner

func camera() -> Camera3D:
	return _camera

func curtain_call() -> CurtainCall:
	return _curtain

func hud() -> Hud:
	return _hud

# --- lifecycle --------------------------------------------------------------

func _ready() -> void:
	_rng.seed = 1212
	if staged:
		_request_assets()
	_build_jobs = [_build_arena, _build_proprietor, _build_projectiles, _build_player,
		_build_weapon, _build_audio, _build_hud, _build_ending]
	for id: String in _ultra_list:
		_build_jobs.append(_build_ultra.bind(id))
	# The GPU only needs one cast at a time. Put it away before drawing
	# the next one's solid, fading and near-camera versions. With an empty
	# belt the wing and HUD still need their own pass.
	var separate := staged and DisplayServer.get_name() != "headless" and not _ultra_list.is_empty()
	for slot in (_ultra_list.size() if separate else 1):
		var only := _ultra_list[slot] if separate else ""
		for frame: Array in [[0.2, 0.0], [0.45, 0.4], [0.7, 0.92], [0.85, 0.4], [-1.0, -1.0]]:
			_build_jobs.append(_rehearse.bind(frame[0], frame[1], only))
	if not staged:
		start_encounter()


## Start disk reads before the arena is assembled. Keep strong references so
## the ordinary loaders can reuse the resources during construction and play.
func _request_assets() -> void:
	var paths: Array[String] = []
	# The dummy renderer cannot allocate meshes concurrently with the arena.
	if DisplayServer.get_name() != "headless":
		paths.append(Cleaner.AVATAR_PATH)
		Hud.request_art(paths, _ultra_list + _loadout.passives)
		# Usually already resident after the Works. Cold starts and direct
		# arena launches can read these while the room is being assembled.
		for id: String in _ultra_list:
			var model: String = Build.Skills.CAST_MODELS.get(id, "")
			if not model.is_empty() and not ResourceLoader.has_cached(model):
				paths.append(model)
	if _effects_volume > 0.0:
		for cue: StringName in BossAudio.CUES:
			if not BossAudio._cache.has(cue):
				paths.append(BossAudio.SFX_DIR + String(cue) + ".wav")
		for id: String in _ultra_list:
			paths.append("res://assets/audio/skills/ultra_%s.wav" % id)
	if _music_volume > 0.0:
		for phase in [1, 2]:
			paths.append(BossAudio.MUSIC_DIR + "boss_phase%d.ogg" % phase)
			paths.append(BossAudio.STINGERS[phase])
	if _voice_volume > 0.0:
		for line: String in BossAudio.BANTER.data:
			var folder: String = BossAudio.SPEAKERS[BossAudio.BANTER.data[line].speaker]
			paths.append("res://assets/audio/%s/%s.mp3" % [folder,line])
	if not paths.is_empty():
		_asset_job = WorkerThreadPool.add_task(_read_assets.bind(paths, _prepared_assets), false, "Arena assets")


## One reader owns the result until joined. Polling dozens of separate
## requests while they finished left loader references at shutdown.
## Only load resources here. The main thread builds and draws the scene.
static func _read_assets(paths: Array[String], result: Array[Resource]) -> void:
	for path in paths:
		if ResourceLoader.exists(path):
			var asset := ResourceLoader.load(path)
			if asset:
				result.append(asset)


func _collect_assets(wait: bool) -> bool:
	if _asset_job == -1:
		return true
	if not wait and not WorkerThreadPool.is_task_completed(_asset_job):
		return false
	WorkerThreadPool.wait_for_task_completion(_asset_job)
	_asset_job = -1
	return true

## The host advances one job per frame under the Valley's opaque blackout.
## Keep input, simulation, the HUD and all playback off until the checkpoint.
func prepare_next() -> void:
	if _build_jobs.is_empty():
		return
	if not _collect_assets(false) and _build_jobs.front() == _build_player:
		return
	var job: Callable = _build_jobs.pop_front()
	job.call()

func prepared() -> bool:
	return _build_jobs.is_empty()

## Its heap of paper takes longer than a frame: not on the last blow.
func _build_ending() -> void:
	_ending = Ending.new()
	_ending.name = "Ending"
	_ending.landed = _on_mask_landed
	add_child(_ending)
	_ending.prepare(_low)

func _rehearse(share: float, fade: float, only: String) -> void:
	_ultras.rehearse(share, fade, only)
	if not only.is_empty() and only != _ultra_list.front():
		return
	_rig.rehearse_wings(fade)
	if staged and DisplayServer.get_name() != "headless":
		if share < 0.0:
			_hud.rehearse_intro({})
		elif not _hud.visible:
			_hud.rehearse_intro(_hud_view())

func _build_ultra(id: String) -> void:
	_ultras.prepare(id, _reduced)
	_audio.prepare_ultra(id)

func start_encounter() -> void:
	if _built:
		return
	# Direct launches and fast-forwarded finales can have no staging frames.
	_collect_assets(true)
	while not _build_jobs.is_empty():
		prepare_next()
	staged = false
	_built = true
	_hud.show()
	_camera.make_current()
	_start_attempt(true)

func _exit_tree() -> void:
	_record_attempt("exit")
	if _loadout.fired.is_connected(_on_passive_fired):
		_loadout.fired.disconnect(_on_passive_fired)
	_collect_assets(true)
	_set_mouse_captured(false)
	BossMeshes.clear_cache()
	BossAudio.clear_cache()

func _process(delta: float) -> void:
	step(delta)

func _build_arena() -> void:
	_arena = Arena.new()
	_arena.name = "Arena"
	_arena.low_graphics = _low
	_arena.reduced_motion = _reduced
	if staged:
		_build_jobs = _arena.build_steps() + _build_jobs
	add_child(_arena)

func _build_proprietor() -> void:
	_rig = _spawn_rig()

func _build_projectiles() -> void:
	_attacks = SightedAttacks.new()
	_attacks.name = "Projectiles"
	_attacks.low_graphics = _low
	_attacks.reduced_motion = _reduced
	add_child(_attacks)
	_attacks.rig = _rig
	_attacks.hurt_player = _hurt_from_attack
	_attacks.rolling = func() -> bool: return _dodge_total > 0.0 and _iframes > 0.0
	_attacks.boss_hit.connect(_on_boss_hit)
	_attacks.cap_broken.connect(_cap_broken)
	_attacks.cue.connect(_on_cue)
	_attacks.attack_finished.connect(_on_attack_finished)
	_attacks.ground_cleared.connect(_on_ground_cleared)

func _build_player() -> void:
	_player = Node3D.new()
	_player.name = "Player"
	_player.position = SPAWN
	add_child(_player)
	_cleaner = Cleaner.new()
	_cleaner.name = "Nick"
	_cleaner.low_graphics = _low
	_cleaner.reduced_motion = _reduced
	_player.add_child(_cleaner)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = BossCameraRig.lens()
	_camera.near = 0.05
	_camera.far = 1400.0
	add_child(_camera)
	# Render through the final lens behind the blackout to warm the draw paths.
	_camera.make_current()
	_update_camera(0.0)

func _build_weapon() -> void:
	_weapon_mount = _cleaner.weapon_mount()
	_curtain = CurtainCallScene.instantiate() as CurtainCall
	_curtain.reduced_motion = _reduced
	_curtain.burst_interval = LIGHT_TIME
	_curtain.effects_volume = _effects_volume * 0.65
	_cleaner.mount_weapon(_curtain)
	for child in _curtain.get_children():
		if child is AudioStreamPlayer:
			_weapon_voices.append(child as AudioStreamPlayer)
	# Its _ready leaves processing on only when the artwork, clips and socket
	# were all found. We drive it from step() from here on.
	_curtain_ok = _curtain.is_processing()
	_curtain.set_process(false)
	_curtain.paper_bloom.connect(_on_paper_bloom)
	_curtain.paper_sealed.connect(_on_paper_sealed)
	_curtain.sequence_ended.connect(_on_sequence_ended)
	_tag_hero_layer(_cleaner)
	_large_shadows(_cleaner)
	_build_hero_lights()

func _build_audio() -> void:
	_audio = BossAudio.new()
	_audio.name = "BossAudio"
	_audio.effects_volume = _effects_volume
	add_child(_audio)
	if _music_volume > 0.0:
		_audio.prepare_music()

func _build_hud() -> void:
	_ultras = UltraMgr.new()
	_ultras.name = "BossUltraManager"
	add_child(_ultras)
	_hud = Hud.new()
	_hud.name = "BossHud"
	_hud.reduced_motion = _reduced
	_hud.hide()
	add_child(_hud)
	if staged or DisplayServer.get_name() != "headless":
		Hud.prepare_art(_ultra_list, _loadout.passives)
	_hud.menu_action.connect(_on_menu_action)
	_hud.campaign = _journey if from_works else null
	_hud.maxed_practice = _maxed_practice
	_hud.kit_enabled = _journey != null and _journey.collection
	_hud.kit_changed.connect(_prepare_next_kit)
	_hud.shop_cue.connect(_shop_sound)
	_hud.setting_changed.connect(func(id: String, value: Variant) -> void:
		settings[id] = value
		setting_changed.emit(id, value))
	_audio.subtitle.connect(_hud.show_subtitle)
	_apply_audio()

func _tag_hero_layer(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers |= HERO_LAYER
	for child in node.get_children():
		_tag_hero_layer(child)

## The storm backlights the arena from behind the Proprietor, so the camera
## sees Nick's back in shadow. A soft champagne fill from the lens and a warm
## gold rim above his shoulder bring out the teal, brass and glass.
func _build_hero_lights() -> void:
	_hero_fill = OmniLight3D.new()
	_hero_fill.name = "HeroFill"
	_hero_fill.light_color = Color(1.0, 0.9, 0.76)
	_hero_fill.light_energy = 1.25
	_hero_fill.light_specular = 0.6
	_hero_fill.omni_range = 9.0
	_hero_fill.omni_attenuation = 0.9
	_hero_fill.shadow_enabled = false
	_hero_fill.light_cull_mask = HERO_LAYER
	_hero_fill.position = Vector3(-0.6, 0.5, 0.4)
	_camera.add_child(_hero_fill)
	_hero_rim = OmniLight3D.new()
	_hero_rim.name = "HeroRim"
	_hero_rim.light_color = Color(1.0, 0.74, 0.46)
	_hero_rim.light_energy = 1.6
	_hero_rim.light_specular = 1.2
	_hero_rim.omni_range = 4.0
	_hero_rim.omni_attenuation = 1.0
	_hero_rim.shadow_enabled = false
	_hero_rim.light_cull_mask = HERO_LAYER
	_hero_rim.position = Vector3(1.1, 2.6, -1.4)
	_player.add_child(_hero_rim)

func _spawn_rig() -> Rig:
	var r := Rig.new()
	r.name = "Proprietor"
	r.low_graphics = _low
	r.reduced_motion = _reduced
	if staged:
		var parts := r.build_steps()
		parts.append(_large_shadows.bind(r))
		_build_jobs = parts + _build_jobs
	add_child(r)
	r.on_step = _on_boss_step
	if not staged:
		_large_shadows(r)
	return r

## Every part that casts a shadow is drawn twice more. Buttons, bolts and brass
## trim lie inside the shadow of the coat anyway: only the large parts cast.
func _large_shadows(model: Node3D) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var extent := (part.global_transform * part.get_aabb()).size
		if maxf(extent.x, maxf(extent.y, extent.z)) < SHADOW_FROM:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## A boot of his comes down: felt more than heard, and more so up close.
func _on_boss_step(at: Vector3, weight: float) -> void:
	var near := clampf(1.0 - _player.global_position.distance_to(at) / 16.0, 0.0, 1.0)
	_shake = maxf(_shake, 0.16 * weight * near)
	var pitch := _rng.randf_range(0.9, 1.08)
	# Shuffling feet make one sound, a stamp always its own.
	if _time - _boot_at < (0.12 if weight >= 1.0 else 0.26):
		return
	_boot_at = _time
	_audio.play(&"boot", linear_to_db(maxf(0.05, near * weight)) - 7.0, pitch, at)

func _tonics() -> int:
	return FLASKS + int(is_same(help.get("tonic"), true))

## After enough losses the fight may begin where his wings open.
func half_offered() -> bool:
	return losses >= HALF_AFTER

func _start_attempt(first: bool, half := false) -> void:
	_record_attempt("restart")
	_attempt = Attempt.new()
	if _campaign_belt or _maxed_practice:
		_read_belt()
	_ticket_fraction = 0
	_attacks.loadout = _loadout
	_attacks.rift_stagger = _loadout.rift_stagger
	_attacks.prism_bonus = 0.0
	_half = half
	_second_try = is_same(help.get("second_try"), true)
	_second_try_used = false
	if _ending != null:
		_ending.clear()
	_attempts += 1
	_state = INTRO
	_state_time = 0.0
	_intro_length = INTRO_TIME if first else RETRY_INTRO_TIME
	_paused = false
	_menu_shown = false
	_boss_hp = maximum_health
	_phase = 1
	_poise = POISE_MAX
	_poise_idle = 0.0
	_resist = 0.0
	_director = Director.new()
	_seen_actions = Vector3i.ZERO
	_pivot_time = 0.0
	_circle = 1.0
	_boss_was = Vector3.ZERO
	_stagger = 0.0
	_ai_cooldown = 0.0
	_combo_queue.clear()
	_boss_vel = Vector3.ZERO
	_stance_time = 0.0
	_player_hp = PLAYER_MAX_HP
	_stamina = STAMINA_MAX
	_stamina_wait = 0.0
	_sprinting = false
	_sprint_spent = false
	_flasks = _tonics()
	_drink = 0.0
	_drink_healed = false
	_dodge = 0.0
	_dodge_total = 0.0
	_dash_wait = 0.0
	_jump_velocity = 0.0
	_jump_buffer = 0.0
	_jumps = 0
	_vaults = 0
	_clear_held_input()
	_camera_rig.reset()
	_iframes = 0.0
	_grace = 0.0
	_hit_stun = 0.0
	_knock = Vector3.ZERO
	_hop = 0.0
	_move_speed = 0.0
	_vel = Vector3.ZERO
	_bank = 0.0
	# A duel is eye to eye from its first moment. Tab frees the camera.
	_locked = true
	_last_blow = {}
	_hits = {}
	_since_roll = INF
	_aim_stance_timer = 0.0
	_repeat_time = 0.0
	_ultra_charge = 100.0 if _maxed_practice else 0.0
	_ultra_rest = 0.0
	_ultra_slow = false
	_early_time = 0.0
	if _ultras != null:
		_ultras.cancel()
	# Each attempt starts from the campaign's confetti, never a drained reserve.
	_reserve = _start_ammo
	_spent = 0
	_magazine = 0
	_spare = SPARE_TICKETS + MAGAZINE_SIZE
	_fill()
	_reloading = false
	_reload_time = 0.0
	_reload_queued = false
	_reload_beat = 0
	_charging = false
	_charge_time = 0.0
	_heavy_active = false
	_heavy_time = 0.0
	_light_time = 0.0
	_combo = 0
	_combo_window = 0.0
	_light_buffered = false
	_melee.cancel()
	_hit_stop = 0.0
	_roll_follow = 0.0
	_queued = &""
	_swings = 0
	_riposting = false
	_riposte_time = 0.0
	_riposte_fired = false
	_riposte_torn = false
	_first_hit = false
	_danger = false
	_flasks_used = 0
	_damage_taken = 0.0
	_damage_dealt = 0.0
	_ultra_damage = 0.0
	_tally = {}
	_bursts = 0
	_finales = 0
	_ripostes = 0
	_dodges = 0
	_casting = 0.0
	# The first time he shows what the gun can do. After that Nick brings the
	# shape he likes.
	_unfolded = _form_known and _gun_form
	_gun_form = _form_known
	_switching = 0.0
	_shoved = 0.0
	_staggers = 0
	_facing = 0.0
	_player.position = SPAWN
	_player.rotation = Vector3.ZERO
	_weapon_mount.visible = true
	_cleaner.reset_pose()
	if not first:
		_attacks.reset_all()
		remove_child(_rig)
		_rig.queue_free()
		_rig = _spawn_rig()
		_attacks.rig = _rig
		_arena.set_sunrise(0.0, true)
		_arena.set_storm(1.0)
	if _attacks.armor:
		_attacks.armor.free()
	_attacks.armor = Attacks.Armor.new()
	add_child(_attacks.armor)
	_rig.position = Vector3.ZERO
	_rig.rotation.y = 0.0
	_rig.set_pose(&"roar")
	_attacks.armor.follow(_rig,false,0.0)
	if _curtain_ok:
		_curtain.reset_to_idle()
	_hud.hide_menu()
	_hud.reset_feedback()
	_hud.set_hud_visible(true)
	_audio.stop_all()
	_audio.set_paused(false)
	_pause_weapon_audio(false)
	if half:
		_start_half()
		return
	_hud.show_intro(_intro_length)
	# A retry has no time for ceremony.
	var announced := first and _audio.announce(1)
	if not announced:
		_audio.play_music(1)
	# A heavy footfall anchors the downbeat. Leave a little space before the
	# voice so the roar and the opening chord each have their own attack.
	if first:
		_audio.play(&"boot", -4.0, 0.76)
		_audio.later(0.22, &"roar", -2.0, 0.94)
	else:
		_audio.play(&"roar", -4.0, 0.9)
	# The first word waits until the entrance has struck.
	_audio.remark("boss_arrival" if first else ("nick_return" if _attempts%2==0 else "desk_return"),1.35 if announced else 0.45,true)
	_set_mouse_captured(true)
	_update_camera(0.0)
	_update_cleaner(0.0)

## He opens his wings at once. Everything from here on is the ordinary second
## half: the same blows, the same health, a full set of tonics.
func _start_half() -> void:
	_boss_hp = phase_two_health
	_gun_form = _unfolded
	_unfolded = true
	_form_known = true
	_hud.start_boss_at(PHASE_RATIO)
	_locked = true
	_begin_transition()
	_set_mouse_captured(true)
	_update_camera(0.0)
	_update_cleaner(0.0)

func _enter_fight() -> void:
	if not _unfolded:
		_unfolded = true
		_gun_form = false
	_form_known = true
	_state = FIGHT
	_state_time = 0.0
	_audio.play_music(1)
	_ai_cooldown = 1.0
	_stance_time = 0.6
	_rig.set_pose(&"idle")
	_hud.clear_banner()

# --- per-frame ----------------------------------------------------------------

func step(delta: float) -> void:
	if _exited or not _built:
		return
	delta = clampf(delta, 0.0, 0.1)
	if _paused:
		_hud.update_view(_hud_view(), 0.0)
		return
	if _state == FIGHT or _state == TRANSITION:
		_attempt.tick(delta, _boss_hp <= phase_two_health, _state == TRANSITION)
		if _attacks.is_busy():
			if _attacks.open() and not _attacks._chained:
				_attempt.opening()
			else:
				_attempt.close()
	if _hit_stop > 0.0:
		_hit_stop -= delta
		delta *= HIT_STOP_SPEED
	_time += delta
	_state_time += delta
	_audio.critical = _player_hp <= 25.0
	_audio.step(delta)
	var weapon_level := _audio.weapon_level() * 0.65
	if not is_equal_approx(_curtain.effects_volume, weapon_level):
		_curtain.effects_volume = weapon_level
	match _state:
		INTRO:
			# He answers the drawn sword: the gun folds out into a blade.
			if not _unfolded and _state_time >= _intro_length - UNFOLD_BEFORE:
				_unfolded = true
				_fold(false)
			if _state_time >= _intro_length:
				_enter_fight()
		FIGHT:
			_loadout.tick(delta)
			_regen = STAMINA_REGEN * _loadout.stamina_rate()
		TRANSITION:
			if _state_time >= TRANSITION_TIME:
				_state = FIGHT
				_state_time = 0.0
				_ai_cooldown = 0.8
				_poise = _poise_full()
				_audio.play_music(2)
		VICTORY:
			if _state_time - delta < VICTORY_FADE:
				var fade := smoothstep(0.0, VICTORY_FADE, _state_time)
				_audio.fade_battle(fade)
				_ultras.fade_out(fade)
			_ending.step(delta)
			if not _menu_shown and _state_time >= VICTORY_MENU_DELAY:
				_show_victory_menu()
		DEFEAT:
			if not _menu_shown and _state_time >= DEFEAT_MENU_DELAY:
				_menu_shown = true
				_hud.show_defeat(_summary(false), half_offered())
				_set_mouse_captured(false)
	_switching = maxf(0.0, _switching - delta)
	_form_lost = maxf(0.0, _form_lost - delta)
	_short_time = maxf(0.0, _short_time - delta)
	_early_time = maxf(0.0, _early_time - delta)
	_shoved = maxf(0.0, _shoved - delta)
	_since_roll += delta
	_update_player(delta)
	_update_cast(delta)
	_update_ultra(delta)
	var boss_rate := CHRONO_RATE if _ultra_slow else 1.0
	if _state == VICTORY and _state_time < VICTORY_SLOW_TIME and not _reduced:
		boss_rate = VICTORY_SLOW
	_update_boss(delta * boss_rate)
	_update_camera(delta)
	_update_facing(delta)
	_update_cleaner(delta)
	_attacks.view_basis = _camera.global_transform.basis
	_attacks.boss_vulnerable = _boss_vulnerable()
	_update_weapon(delta)
	_update_riposte(delta)
	_service_queue(delta)
	_service_buffer(delta)
	_service_trigger()
	_attacks.step(delta, _player.global_position, _hop, boss_rate)
	if _collision_view and _collision_view.visible:
		_collision_view.queue_redraw()
	_arena.step(delta)
	_hud.update_view(_hud_view(), delta)

func _show_victory_menu() -> void:
	_menu_shown = true
	_hud.show_victory(_victory_summary, crown_waits)
	_set_mouse_captured(false)

func _is_live() -> bool:
	return not _paused and not _exited and (_state == INTRO or _state == FIGHT or _state == TRANSITION)

## Only the live round accepts new attacks. Released Ultras can finish
## during the wing reveal via the in_flight path in _damage_boss.
func _boss_vulnerable() -> bool:
	return _state == FIGHT and _rig != null and not _rig.is_shattered()

## True while Nick is locked into an animation that blocks rolls and tonics.
func _committed() -> bool:
	if _riposting or _casting > 0.0 or _hit_stun > 0.0 or _dodge_total > 0.0 or not _melee.can_roll():
		return true
	return _charging and _charge_time > HEAVY_WINDUP * HEAVY_CANCEL

func _move_input() -> Vector2:
	if _paused or _state == DEFEAT or _state == VICTORY or _exited:
		return Vector2.ZERO
	var input := _test_move
	if input == Vector2.ZERO:
		input.x = float(Controls.down(KEY_D) or Controls.down(KEY_RIGHT)) \
			- float(Controls.down(KEY_A) or Controls.down(KEY_LEFT))
		input.y = float(Controls.down(KEY_S) or Controls.down(KEY_DOWN)) \
			- float(Controls.down(KEY_W) or Controls.down(KEY_UP))
		input += Controls.stick()
	if input.length() > 1.0:
		input = input.normalized()
	return input

## Camera-relative world direction (W is always "away from the lens").
func _move_vector() -> Vector3:
	var input := _move_input()
	return Basis(Vector3.UP, _yaw) * Vector3(input.x, 0.0, input.y)

func _wants_sprint() -> bool:
	return _test_sprint or (_shift_held and _shift_time >= SPRINT_HOLD)

func _aiming() -> bool:
	return _ads or _aim_stance_timer > 0.0 or _charging or _heavy_active or _riposting

func _update_player(delta: float) -> void:
	if _shift_held:
		_shift_time += delta
	_aim_stance_timer = maxf(0.0, _aim_stance_timer - delta)
	_repeat_time = maxf(0.0, _repeat_time - delta)
	_iframes = maxf(0.0, _iframes - delta)
	_dash_wait = maxf(0.0, _dash_wait - delta)
	_grace = maxf(0.0, _grace - delta)
	_hit_stun = maxf(0.0, _hit_stun - delta)
	_combo_window = maxf(0.0, _combo_window - delta)
	_knock *= exp(-10.0 * delta)
	if _light_time > 0.0:
		_light_time -= delta
		if _light_time <= 0.0:
			_light_time = 0.0
			_combo_window = COMBO_WINDOW
	if _heavy_active:
		_heavy_time += delta
	if _state == DEFEAT or _state == VICTORY:
		_hop = 0.0
		_move_speed = 0.0
		_vel = Vector3.ZERO
		_sprinting = false
		return
	var move := _move_vector()
	# Sprint drains 18 stamina/s; running dry stops it until the gauge recovers.
	if _stamina <= 0.0:
		_sprint_spent = true
	elif _sprint_spent and _stamina >= SPRINT_RESUME:
		_sprint_spent = false
	_sprinting = _wants_sprint() and move.length() > 0.1 and not _sprint_spent and _stamina > 0.0 \
		and not _committed() and not _melee.busy() and _drink <= 0.0 and not _ads and _aim_stance_timer <= 0.0 and not _heavy_active
	if _sprinting:
		_stamina = maxf(0.0, _stamina - SPRINT_DRAIN * delta)
		_stamina_wait = maxf(_stamina_wait, STAMINA_DELAY * 0.5)
	elif _stamina_wait > 0.0:
		_stamina_wait -= delta
	elif _dodge_total <= 0.0 and not _melee.busy():
		# Start the five seconds when recovery can actually take place.
		if _state == FIGHT and _stamina < STAMINA_MAX*0.25 and _loadout.trigger("overdrive"):
			_regen = STAMINA_REGEN * _loadout.stamina_rate()
		_stamina = minf(STAMINA_MAX, _stamina + _regen * delta)
	if _drink > 0.0:
		_drink -= delta
		if not _drink_healed and FLASK_TIME - _drink >= FLASK_HEAL_AT:
			_drink_healed = true
			_player_hp = minf(PLAYER_MAX_HP, _player_hp + FLASK_HEAL)
			_attacks.heal_glow(_player.global_position)
			_audio.play(&"seal", -7.0, 1.3)
	if _hop > 0.0 or _jump_velocity > 0.0:
		# Exact ballistic arc, so the apex and hang time match the constants.
		_hop = maxf(0.0, _hop + (_jump_velocity - GRAVITY * delta * 0.5) * delta)
		if _hop <= 0.0:
			_audio.play(&"land", clampf(-7.0 - _jump_velocity * 0.5, -7.0, -2.0), randf_range(0.95, 1.05))
			_stride = 0.0
		_jump_velocity = _jump_velocity - GRAVITY * delta if _hop > 0.0 else 0.0
	var speed := RUN_SPEED
	if _sprinting:
		speed = SPRINT_SPEED
	elif _locked and not _ads:
		speed = STRAFE_SPEED
	if _drink > 0.0:
		speed *= 0.3
	if _ads:
		speed *= ADS_SLOW
	elif _aim_stance_timer > 0.0:
		speed *= LIGHT_SLOW
	if _charging:
		speed *= HEAVY_SLOW
	elif _heavy_active:
		speed *= 0.5
	var displacement := Vector3.ZERO
	_roll_follow = maxf(0.0, _roll_follow - delta)
	var filling := _melee.charge
	var swing := _melee.step(delta, _strike_held, _hop > 0.45 or _jump_velocity > 0.0)
	if swing.gathered:
		# A tap that became a strong attack pays the difference.
		_spend_stamina(float(Melee.MOVES[Melee.HEAVY].stamina) - float(Melee.MOVES[Melee.SLASH].stamina))
	if _melee.charge > filling and _melee.charge < 1.0 and int(_melee.charge * 12.0) > int(filling * 12.0):
		_attacks.gather_paper(_cleaner.blade_tip().lerp(_cleaner.bell_position(), 0.35), _melee.charge)
	if filling < 1.0 and _melee.charge >= 1.0:
		# Full: a glint, a click and a small tightening of the frame.
		_attacks.blade_impact(_cleaner.blade_tip(), Vector3.UP, 0.7)
		_audio.play(&"click", -6.0, 1.5)
		_camera_rig.kick(0.0, -2.0, _reduced)
	if swing.cut:
		_audio.play(&"swing", -3.0, _rng.randf_range(0.94, 1.06) * (0.8 if _melee.damage() > 45.0 else 1.0))
	if _melee.cutting() and not _melee.struck:
		_strike()
	if _melee.busy() and _hop <= 0.0:
		_vel = Vector3.ZERO
		displacement = Basis(Vector3.UP, _facing) * Vector3.FORWARD * float(swing.advance)
	elif _dodge_total > 0.0 or _riposting or _casting > 0.0 or _hit_stun > 0.0:
		_vel = Vector3.ZERO
		if _dodge > 0.0:
			# Integrate only the travel part of this frame, then plant the feet.
			var span := minf(_dodge, delta)
			var progress := 1.0 - (_dodge - span * 0.5) / (BACKSTEP_TIME if _backstep else DODGE_TIME)
			displacement = _dodge_dir * (BACKSTEP_SPEED if _backstep else DODGE_SPEED) * (1.0 - progress * 0.55) * span
			_dodge -= span
		if _dodge_total > 0.0:
			_dodge_total = maxf(0.0, _dodge_total - delta)
			if _dodge_total <= 0.0:
				_roll_follow = 0.18
	else:
		var accel := ACCELERATION if move != Vector3.ZERO else BRAKING
		if _hop > 0.0:
			# Carry takeoff speed even when Shift or the movement keys are released.
			accel = AIR_CONTROL if move != Vector3.ZERO else 0.0
			speed = maxf(speed, _vel.length())
		elif move.dot(_vel) < -0.1:
			accel *= 1.15
		var previous := _vel
		_vel = _vel.move_toward(move * speed, accel * delta)
		displacement = (previous + _vel) * (0.5 * delta)
	var next := _player.position + displacement + _knock * delta
	_player.position = _confine(next)
	var correction := _player.position - next
	if correction.length_squared() > 0.00000001 and correction.dot(_vel) < 0.0:
		_vel = _vel.slide(correction.normalized())
	_move_speed = _vel.length()
	_step_sound(delta)
	if _jump_buffer > 0.0:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)
		_try_jump(true)

## Boots on the factory floor, by distance covered.
func _step_sound(delta: float) -> void:
	if _hop > 0.0 or _jump_velocity > 0.0 or _dodge_total > 0.0 or _hit_stun > 0.0 or _move_speed < 0.8 or not _is_live():
		return
	_stride += _move_speed * delta
	if _stride < (2.5 if _sprinting else 1.9):
		return
	_stride = 0.0
	_foot = _foot % 3 + 1
	_audio.play(StringName("step_%d" % _foot), -6.0 if _sprinting else -9.0, randf_range(0.94, 1.06))

func _update_facing(delta: float) -> void:
	var bank_target := 0.0
	if _state == VICTORY and _state_time > 0.5:
		# He turns to the morning, and to what falls out of it.
		_facing = rotate_toward(_facing, Ending.view_yaw(), 2.4 * delta)
	if _dodge_total <= 0.0 and _hit_stun <= 0.0 and _is_live():
		if _riposting:
			_facing = _yaw_toward_boss()
		elif _melee.busy():
			# A swing tracks the target while it winds up, then it is thrown.
			if _melee.time < float(_melee.spec().windup) and _strikes_boss():
				_facing = rotate_toward(_facing, _yaw_toward_boss(), (26.0 if _melee.time < 0.13 else 7.0) * delta)
		elif _locked and not _ads and not _sprinting:
			_facing = rotate_toward(_facing, _yaw_toward_boss(), TURN_RATE * delta)
		elif _aiming():
			_facing = _yaw
		elif _move_speed > 0.1:
			var desired := _yaw_of(_vel)
			var turn := angle_difference(_facing, desired)
			bank_target = clampf(turn * 1.8, -1.0, 1.0) * minf(_move_speed / RUN_SPEED, 1.0)
			_facing = rotate_toward(_facing, desired, TURN_RATE * delta)
	_bank = lerpf(_bank, bank_target, 1.0 - exp(-12.0 * delta))

func _yaw_of(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)

func _yaw_toward_boss() -> float:
	if _rig == null:
		return _facing
	var d := _rig.global_position - _player.global_position
	if Vector2(d.x, d.z).length() < 0.01:
		return _facing
	return atan2(-d.x, -d.z)

func _confine(pos: Vector3) -> Vector3:
	var flat := Vector2(pos.x, pos.z)
	var r := flat.length()
	if r > Arena.WALK_RADIUS:
		flat = flat / r * Arena.WALK_RADIUS
	if _rig != null and not _rig.is_shattered():
		var boss := Vector2(_rig.position.x, _rig.position.z)
		var away := flat - boss
		var d := away.length()
		if d < BOSS_CLEARANCE:
			flat = boss + (away / d if d > 0.001 else Vector2(0, 1)) * BOSS_CLEARANCE
			if flat.length() > Arena.WALK_RADIUS:
				flat = flat.normalized() * Arena.WALK_RADIUS
	return Vector3(flat.x, 0.0, flat.y)

func _update_cleaner(delta: float) -> void:
	_player.rotation = Vector3(0.0, _facing, 0.0)
	var local := Basis(Vector3.UP, _facing).inverse() * _vel
	_cleaner.move_local = Vector2(local.x, -local.z) / RUN_SPEED
	_cleaner.speed = _move_speed
	_cleaner.sprinting = _sprinting
	_cleaner.airborne = _hop
	_cleaner.air_velocity = _jump_velocity if _hop > 0.0 else 0.0
	_cleaner.aiming = _aiming() and not _riposting and _is_live() and _dodge_total <= 0.0
	_cleaner.bank = _bank
	_cleaner.swing = _melee.move
	_cleaner.swing_progress = _melee.progress()
	_cleaner.swing_charge = _melee.charge
	_cleaner.swing_raise = _melee.raised() if _melee.busy() else 1.0
	if _riposting:
		_cleaner.swing = &"riposte"
		_cleaner.stab_target = _rig.core_position()
		_cleaner.swing_progress = Vector3(clampf(_riposte_time / (RIPOSTE_FIRE - 0.09), 0.0, 1.0),
			clampf((_riposte_time - RIPOSTE_FIRE + 0.09) / 0.09, 0.0, 1.0), clampf((_riposte_time - RIPOSTE_TEAR) / 0.37, 0.0, 1.0))
	elif _casting > 0.0:
		var at := CAST_TIME - _casting
		_cleaner.swing = &"cast"
		_cleaner.swing_progress = Vector3(clampf(at / 0.45, 0.0, 1.0), clampf((at - CAST_AT + 0.10) / 0.10, 0.0, 1.0), clampf((at - CAST_AT) / (CAST_TIME - CAST_AT), 0.0, 1.0))
		_cleaner.swing_charge = clampf(at / CAST_AT, 0.0, 1.0)
	_cleaner.gun_out = _is_live() and _gun_form and _drink <= 0.0 and not _reloading
	_cleaner.fold = _switching / SWITCH_TIME
	_cleaner.shoved = _shoved / 0.34 if _dodge_total <= 0.0 and _hit_stun <= 0.0 else 0.0
	_cleaner.blade_out = _is_live() and not _gun_form and not _ads and _aim_stance_timer <= 0.0 and not _reloading \
		and not _heavy_active and _hit_stun < 0.5
	_cleaner.tank_level = float(_magazine) / float(MAGAZINE_SIZE)
	if _cleaner.aiming:
		var target := _aim_target_point()
		_cleaner.aim_target = target
		var d := target - (_player.global_position + Vector3(0, 1.43 + _hop, 0))
		_cleaner.aim_pitch = atan2(d.y, maxf(Vector2(d.x, d.z).length(), 0.5))
	_cleaner.step(delta)

func _update_weapon(delta: float) -> void:
	if _curtain_ok:
		# The braced Rift Tear plays Curtain Call's charge fast enough to
		# release at the end of the braced wind-up.
		_curtain._process(delta * (HEAVY_RATE if _heavy_active else 1.0))
	if _charging:
		_charge_time += delta
		if _curtain_ok and _charging:
			# The vortex core gathers in the bell; the frame tightens with it.
			var k := clampf(_charge_time / HEAVY_WINDUP, 0.0, 1.0)
			var bell := _cleaner.bell_position()
			var to := _aim_target_point() - bell
			_attacks.charge_glow(bell, to.normalized() if to.length() > 0.01 else -_camera.global_transform.basis.z, k)
			_shake = maxf(_shake, 0.07 * k * k)
	# A roll can cancel the final shot's recovery before its empty reload starts.
	if _reload_queued and _can_attack():
		_try_reload()
	if _reloading:
		_reload_time += delta
		_service_reload_beats()

## Fire each reload beat's cue as its time passes; the slam refills the
## magazine (paper_sealed lands a little later and changes nothing).
func _service_reload_beats() -> void:
	var beat_scale := _reload_length / MANUAL_RELOAD
	while _reload_beat < RELOAD_BEATS.size():
		var beat: Array = RELOAD_BEATS[_reload_beat]
		if _reload_time < float(beat[0]) * beat_scale:
			break
		_reload_beat += 1
		var cue_id: StringName = beat[1]
		_audio.play(cue_id, -2.0 if cue_id == &"reload_slam" else -4.0)
		if cue_id == &"reload_slam":
			_fill()
			_reload_queued = false
			_kick_camera(0.012, -0.8)
			_shake = maxf(_shake, 0.1)
		elif cue_id == &"reload_rack":
			_kick_camera(0.008, -0.5)

func _update_boss(delta: float) -> void:
	if _rig == null:
		return
	_rig.look_target = _cleaner.head_position() if _cleaner != null else _player.global_position + Vector3(0, 1.7, 0)
	var finale := _state == FIGHT and Director.pressure(_boss_hp / maximum_health) == Director.Band.LAST_CHIME
	_rig.last_chime = move_toward(_rig.last_chime, 1.0 if finale else 0.0, delta * 0.8)
	if ai_enabled and _state == FIGHT and _stagger <= 0.0:
		_observe(delta)
	elif _stagger > 0.0 or _state != FIGHT:
		_seen_actions = Vector3i(_swings, _bursts, _dodges)
	if not _rig.is_shattered() and _stagger <= 0.0 and _state != TRANSITION and not _attacks.facing_locked():
		var to_player := _player.global_position - _rig.global_position
		if _attacks.stage == &"telegraph":
			to_player += _attacks.aim_offset
		_turn_boss(atan2(to_player.x, to_player.z), delta)
	else:
		_pivot_time = 0.0
		_rig.pivoting = false
		_rig.heading_error = 0.0
	if _stagger > 0.0:
		_stagger -= delta
		if _stagger <= 0.0:
			_stagger = 0.0
			_rig.set_pose(&"idle")
			_rig.core_pulse = false
			_resist = POISE_RESIST
			_ai_cooldown = 0.65
	elif _state == FIGHT:
		_resist = maxf(0.0,_resist-delta)
		_poise_idle += delta
		if _poise_idle > POISE_REGEN_DELAY:
			_poise = minf(_poise_full(), _poise + POISE_REGEN * delta)
	if ai_enabled and _state == FIGHT and _stagger <= 0.0:
		_branch_attack()
	_update_boss_motion(delta)
	if ai_enabled and _state == FIGHT and _stagger <= 0.0 and not _attacks.is_busy():
		_ai_cooldown -= delta
		if _ai_cooldown <= 0.0:
			_next_attack()
	_rig.step(delta)


func _branch_attack() -> void:
	if _attacks.stage == &"telegraph" and _attacks.is_move() and not _attacks.facing_locked() \
			and _director.slip_from_windup(_rig.move_clock()):
		_attacks.cancel_attack()
		_combo_queue.clear()
		_ai_cooldown = _director.sidestep_until - _time
		_stance_time = _ai_cooldown
		return
	if not _attacks.open() or not _attacks._chained:
		return
	# A missed edge can link exactly once. If Nick moves behind us before
	# the next windup, the opening becomes a full recovery again.
	if _combo_queue.is_empty():
		var next := _director.follow_up()
		if not next.is_empty():
			_combo_queue.append(next)
	if _combo_queue.is_empty() or not _director.can_follow(_combo_queue[0].kind):
		_combo_queue.clear()
		_attacks.finish_string()

## On his feet he turns like a man in armour: small errors are followed by the
## shoulders alone, larger ones take a planted step round.
func _turn_boss(desired: float, delta: float) -> void:
	var off := angle_difference(_rig.rotation.y, desired)
	_rig.heading_error = off
	if _attacks.is_busy() or _boss_vel.length() > 3.0:
		_pivot_time = 0.0
		_rig.pivoting = _attacks.is_busy() and absf(off) > 0.25
		# His feet are set before the blow comes: walking round him pays.
		var rate := BOSS_AIM_TURN * (0.8 if _attacks.settling() else 1.0) if _attacks.is_busy() else BOSS_TURN * 1.6
		if _attacks.attack in [&"cleave", &"backhand"]:
			rate = 2.75
		_rig.rotation.y = rotate_toward(_rig.rotation.y, desired, rate * delta)
		return
	if _pivot_time <= 0.0:
		_rig.pivoting = false
		if absf(off) < BOSS_PIVOT_FROM:
			return
		_pivot_by = clampf(off * 1.1, -1.7, 1.7)
		_pivot_length = 0.34 + 0.16 * absf(_pivot_by)
		_pivot_time = _pivot_length
		_pivot_done = 0.0
	_rig.pivoting = true
	_pivot_time = maxf(0.0, _pivot_time - delta)
	var k := smoothstep(0.12, 1.0, 1.0 - _pivot_time / _pivot_length)
	_rig.rotation.y += _pivot_by * (k - _pivot_done)
	_pivot_done = k

## Between blows he stalks Nick on foot: closing in when far, circling with the
## sword low when near. His moves carry him while they last.
func _update_boss_motion(delta: float) -> void:
	var before := _rig.position
	var want := Vector3.ZERO
	if _state == FIGHT and ai_enabled and _stagger <= 0.0 and not _rig.is_shattered() and not _attacks.is_busy():
		_stance_time -= delta
		if _stance_time <= 0.0:
			_stance_time = _director.rng.randf_range(0.95, 1.75)
			_circle = 1.0 if _director.rng.randf() < 0.5 else -1.0
		want = _director.footwork(_rig.position, _circle)
	var acceleration := 14.0 if _time < _director.sidestep_until or _attacks.is_busy() else 7.2
	_boss_vel = _boss_vel.lerp(want, 1.0 - exp(-acceleration * delta))
	var pos := _rig.position + _boss_vel * delta
	pos.y = 0.0
	_rig.position = pos.limit_length(Arena.BOSS_RADIUS)
	var speed := _boss_vel
	if _attacks.is_move() and delta > 0.0:
		# The feet follow the ground a blow really covered.
		speed = (_rig.position - _boss_was) / delta
	_boss_was = before
	_rig.glide_velocity = Basis(Vector3.UP, _rig.rotation.y).inverse() * speed.limit_length(14.0)

## Only the visible start of an action counts. During an attack, even a
## very long wind-up or recovery, no new reactive answer can be reserved.
func _observe(delta: float) -> void:
	_director.stride = _attacks.armor.stride()
	_director.glove = _attacks.armor.health[Attacks.Armor.GLOVE] > 0
	_director.survey(_time, delta, _boss_hp / maximum_health, _phase == 2, _rig.global_position,
			_rig.global_basis.z.normalized(), _player.global_position, _vel)
	var now := Vector3i(_swings, _bursts, _dodges)
	var action := &""
	if _drink > 0.0:
		action = &"drink"
	elif _reloading:
		action = &"reload"
	elif _charging or _casting > CAST_TIME - CAST_AT or (_melee.move == Melee.HEAVY and _melee.time < Melee.MOVES[Melee.HEAVY].windup):
		action = &"charge"
	var roll := _dodge_dir if now.z != _seen_actions.z and _dodge > 0.0 else Vector3.ZERO
	var back := roll.dot(_director.ahead) > 0.70
	var busy := _attacks.is_busy() or not _combo_queue.is_empty() or _hit_stun > 0.0 or _time < _director.sidestep_until
	_director.observe(action, now.x != _seen_actions.x, now.y != _seen_actions.y, back,
			INF if busy else _ai_cooldown, roll, _attacks.stage == &"telegraph" and _attacks.windup() < 0.78)
	_seen_actions = now


func _next_attack() -> void:
	var follow := not _combo_queue.is_empty()
	if follow and not _director.can_follow(_combo_queue[0].kind):
		_combo_queue.clear()
		_ai_cooldown = _director.rest()
		return
	if not follow:
		_combo_queue = _director.plan()
		if _combo_queue.is_empty():
			if _time < _director.sidestep_until:
				_ai_cooldown = _director.sidestep_until - _time
				_stance_time = _ai_cooldown
			elif not is_finite(_director.answer_at):
				_ai_cooldown = 0.13
			return
	var beat: Dictionary = _combo_queue.pop_front()
	var opts: Dictionary = beat.opts
	opts.chained = opts.get("link", false)
	opts.blind = opts.get("signature", 0) > 0 and not _director.visible
	opts.lead = _director.prediction(beat.kind)
	_director.started(beat.kind, follow, opts.chime, opts.get("wake", false), opts)
	_attempt.close()
	_boss_vel *= 0.20
	_attacks.begin_attack(beat.kind, _phase, _player.global_position, opts)


## The centre of a perspective camera projects along local -Z. Resolve the
## closest surface here once, so a second, offset ray cannot shift the tracer.
func _aim_target_point() -> Vector3:
	var cam := _camera.global_transform
	var dir: Vector3 = -cam.basis.z.normalized()
	if _locked and not _rig.is_shattered():
		var core_dir := cam.origin.direction_to(_rig.core_position())
		# Floor framing lowers the optical axis. Keep horizontal lock error
		# and the manual nudge, even during the full pullback.
		var yaw_error := absf(Vector2(dir.x, dir.z).angle_to(Vector2(core_dir.x, core_dir.z)))
		var error := lerpf(dir.angle_to(core_dir), yaw_error, 1.0 - _ads_blend)
		var assist := 1.0 - smoothstep(0.16, 0.55, error)
		assist *= 1.0 - smoothstep(0.0, 0.14, _lock_offset.length())
		dir = dir.lerp(core_dir, assist).normalized()
	var reach := AIM_RANGE
	if dir.y < -0.001:
		reach = minf(reach, -cam.origin.y / dir.y)
	return _attacks.aim_point(cam.origin, dir, reach)

func _update_camera(delta: float) -> void:
	var live := _is_live()
	_camera_rig.aiming = _ads and live and _hit_stun <= 0.0 and _dodge_total <= 0.0 and not _riposting
	_camera_rig.tracking = _locked and live
	_camera_rig.leaping = live and _attacks.attack in [&"leap", &"dash", &"wing_cut", &"plummet"]
	_camera_rig.wide = _state == TRANSITION or _attacks.attack in [Attacks.TIDAL, Attacks.GUST, &"wing_cut", &"plummet"]
	_camera_rig.defeated = _state == DEFEAT
	_camera_rig.ending = clampf((_state_time - 0.5) / 2.6, 0.0, 1.0) if _state == VICTORY else 0.0
	_camera_rig.ending_yaw = Ending.view_yaw()
	_camera_rig.sprinting = _sprinting
	_camera_rig.rolling = _dodge > 0.0
	_camera_rig.riposting = _riposting
	_camera_rig.hop = _hop
	_camera_rig.update(delta, _player.global_position, _rig, _rng, _reduced)
	_rig.fade_near(_camera.global_position, _reduced)

## His body, or enough of it to follow what he does, is in the picture.
func _boss_in_view() -> bool:
	var at := _camera.to_local(_rig.core_position())
	var half := tan(deg_to_rad(_camera.fov) * 0.5) * _camera.get_viewport().get_visible_rect().size.aspect()
	return at.z < -0.1 and absf(at.x) < -at.z * half * 0.94

func _kick_camera(pitch: float, fov_punch: float) -> void:
	_camera_rig.kick(pitch, fov_punch, _reduced)

func _hud_view() -> Dictionary:
	var view := get_state()
	view["stamina_max"] = STAMINA_MAX
	view["passives"] = _loadout.passives
	view["passive_cooldowns"] = _loadout.cooldowns
	view["form_gun"] = _gun_form != (_switching > SWITCH_TIME * 0.5)
	view["form_lost"] = _form_lost / 0.6
	view["phase_at"] = PHASE_RATIO
	# One even countdown from the moment the bar ran dry.
	_breath_from = maxf(_breath_from, _breath()) if _stamina <= 0.0 else (_breath_from if _stamina < BREATH else 0.0)
	view["spent_left"] = clampf(_breath() / maxf(_breath_from, 0.01), 0.0, 1.0) if _stamina <= 0.0 else 0.0
	view["flasks_max"] = _tonics()
	view["magazine_max"] = MAGAZINE_SIZE
	view["drinking"] = _drink > 0.0
	view["dash"] = _dodge / DODGE_TIME if _dodge > 0.0 else 0.0
	view["reload_progress"] = clampf(_reload_time / _reload_length, 0.0, 1.0) if _reloading else 0.0
	view["charging"] = clampf(_charge_time / HEAVY_WINDUP, 0.0, 1.0) if _charging else 0.0
	view["boss_visible"] = _state != VICTORY
	# The wing reveal restarts the state clock. Keep the weapon lesson in
	# the opening, and out of the sight while Nick is already aiming.
	view["teach_switch"] = _state == FIGHT and _phase == 1 and _fight_time < 6.0 \
			and _stagger <= 0.0 and not _attacks.is_busy() and _combo_queue.is_empty() \
			and not _ads and not view.form_gun and not Options.learned(settings, "switch")
	view["shooting"] = _ads or _gun_form or _aim_stance_timer > 0.0 or _light_time > 0.0 or _heavy_active or _reloading
	view["stagger_left"] = clampf(_stagger / STAGGER_TIME, 0.0, 1.0)
	if _stagger > 0.0 and not _stagger_riposted and not _riposting and _is_live():
		view["riposte_gap"] = _riposte_distance() - RIPOSTE_RANGE
		view["riposte_front"] = absf(_riposte_side()) < RIPOSTE_FRONT
		view["stagger_seconds"] = _stagger
		view["riposte_ready"] = _can_riposte()
		view["riposte_known"] = _riposte_known
	view["spare"] = mini(_spare, _reserve / TICKET_PIECES - _magazine)
	view["shots_left"] = _reserve / TICKET_PIECES
	view["reserve_empty"] = _spare <= 0 or _reserve < TICKET_PIECES
	# Nothing the blade could win back: the paper itself is used up.
	view["paper_last"] = _reserve / TICKET_PIECES <= _magazine
	view["paper_out"] = _reserve < TICKET_PIECES
	view["paper_short"] = _short_time > 0.0
	view["ultra_early"] = _early_time > 0.0
	view["aiming"] = _ads
	var u_id := _ultra_list[_ultra_index] if not _ultra_list.is_empty() else ""
	var u_cfg := UltraMgr.spec(_ultras.active_id if (_ultras != null and _ultras.active) else u_id)
	view["ultra_charge"] = clampf(_ultra_charge / 100.0, 0.0, 1.0)
	view["ultra_ready"] = not u_id.is_empty() and _ultra_charge >= 100.0 and (_ultras == null or not _ultras.active)
	view["ultra_active"] = _ultras != null and _ultras.active
	if view["ultra_active"]:
		view["ultra_left"] = clampf(1.0 - _ultras.elapsed / _ultras.duration, 0.0, 1.0)
	view["ultra_id"] = _ultras.active_id if (_ultras != null and _ultras.active) else u_id
	view["ultra_list"] = _ultra_list
	view["ultra_build"] = _loadout.skills.get(view.ultra_id, {})
	view["ring_build"] = _maxed_practice or (_campaign_belt != null and _campaign_belt.ring)
	view["ultra_name"] = str(u_cfg.get("short", ""))
	if not view.ultra_build.is_empty():
		view["ultra_name"] = Build.Skills.display_name(view.ultra_id)
		if view.ultra_build.mastered:
			view["ultra_name"] += "  ·  GIGA ULTRA"
	view["ultra_title"] = str(u_cfg.get("title", ""))
	view["ultra_accent"] = u_cfg.get("accent", Color("ffd147"))
	var lock_visible := false
	var windup := _attacks.windup()
	if (_locked or windup > 0.0) and _rig != null and not _rig.is_shattered() and _camera.is_inside_tree():
		var target := _rig.core_position()
		if not _camera.is_position_behind(target):
			lock_visible = _locked
			view["lock_pos"] = _camera.unproject_position(target)
			if windup > 0.0:
				view["windup"] = windup
				view["planted"] = _attacks.facing_locked()
				view["chime"] = _attacks._chime
	view["lock_visible"] = lock_visible
	if not _locked and _is_live() and _camera.is_inside_tree() and not _boss_in_view():
		# Which way to turn: right or left of the view, whatever the height.
		view["boss_away"] = signf(_camera.to_local(_rig.core_position()).x + 0.0001)
	if view["riposte_ready"] and _camera.is_inside_tree() and not _camera.is_position_behind(_rig.core_position()):
		view["riposte_pos"] = _camera.unproject_position(_rig.core_position())
	return view

# --- player actions -------------------------------------------------------------

## Tickets the reserve can still load (the magazine is paid for as it fires).
func _loadable() -> int:
	return mini(mini(MAGAZINE_SIZE, _magazine + _spare), _reserve / TICKET_PIECES)

func _fill() -> void:
	var full := maxi(_magazine, _loadable())
	_spare -= full - _magazine
	_magazine = full

## The gun helps out, it does not fight for him: every ticket past the first
## two loads is won back with the blade.
func _earn_tickets(count: int) -> void:
	# Carry fractional earnings across blade hits, never across attempts.
	if _spare < SPARE_TICKETS:
		# A blade earns tickets, never ammunition paper. If even an ordinary
		# refill would exhaust the reserve, keep Magnet for a later opening.
		var held := _magazine + _spare
		if count > 0 and held <= (MAGAZINE_SIZE+SPARE_TICKETS)/4 and held+count < _reserve/TICKET_PIECES \
				and _loadout.trigger("magnet"):
			count += Build.MAGNET_TICKETS
		_ticket_fraction += count * _loadout.ticket_bonus
		count += _ticket_fraction / 100
		_ticket_fraction %= 100
	_spare = mini(SPARE_TICKETS, _spare + count)

func _can_attack() -> bool:
	return _switching <= 0.0 and _state == FIGHT and _is_live() and _curtain_ok and _drink <= 0.0 and not _reloading and _dodge_total <= 0.0 \
		and _hit_stun <= 0.0 and not _riposting and _casting <= 0.0 and not _melee.busy() and _light_time <= 0.0 and not _heavy_active \
		and not _charging and not _curtain.busy()

func _spend(pieces: int) -> int:
	var cost := mini(pieces, _reserve)
	_reserve -= cost
	_spent += cost
	return cost

func _spend_stamina(cost: float) -> void:
	if _stamina > 0.0 and _stamina <= cost:
		_audio.play(&"breath", -5.0, randf_range(0.96, 1.04))
	_stamina = maxf(STAMINA_DEBT, _stamina - cost)
	_stamina_wait = STAMINA_DELAY if _stamina > 0.0 else STAMINA_SPENT_DELAY

## The blade. What comes out depends on what Nick is doing: running, rolling,
## falling and chaining each have their own swing.
func _try_strike(strong := false) -> bool:
	if not _is_live() or _state == TRANSITION or _drink > 0.0 or _casting > 0.0 or _dodge_total > 0.0 or _hit_stun > 0.0 \
			or _charging or _heavy_active or _light_time > 0.0 or _switching > 0.0:
		return false
	if _can_riposte():
		return _try_riposte()
	if _riposting or (_melee.busy() and not _melee.can_chain()):
		return false
	if _stamina <= 0.0:
		_audio.play(&"click", -12.0)
		return false
	var kind := Melee.SLASH
	if _hop > 0.0 or _jump_velocity > 0.0:
		kind = Melee.PLUNGE
	elif strong:
		kind = Melee.HEAVY
	elif _melee.busy():
		kind = _melee.spec().next
	elif _sprinting:
		kind = Melee.THRUST
	elif _roll_follow > 0.0:
		kind = Melee.RISING
	if _reloading:
		_curtain.reset_to_idle()
		_reloading = false
	_reload_queued = false
	_sprinting = false
	_aim_stance_timer = 0.0
	# Without a lock the swing goes where Nick is pushed, or to a boss in reach.
	var move := _move_vector()
	if not _strikes_boss() and move.length() > 0.1:
		_facing = _yaw_of(move)
	_melee.start(kind)
	_blade_was.clear()
	_swings += 1
	_spend_stamina(float(_melee.spec().stamina))
	_cleaner.play(Cleaner.IDLE, 0.01)
	return true

func _strikes_boss() -> bool:
	if _rig == null or _rig.is_shattered():
		return false
	return (_locked and _riposte_distance() < 12.0) or (_riposte_distance() < 5.0 and absf(angle_difference(_facing, _yaw_toward_boss())) < 1.2)

## The cut is live: sweep the real blade through him, a frame at a time.
func _strike() -> void:
	var now := _cleaner.blade_segment()
	var was := _blade_was if not _blade_was.is_empty() else now
	_blade_was = now
	var forward := Basis(Vector3.UP, _facing) * Vector3.FORWARD
	if _attacks.cut_cranes(_player.global_position + Vector3(0, 1.2 + _hop, 0), forward, 3.0) > 0:
		_audio.play(&"hit_confirm", -6.0)
	if not _boss_vulnerable():
		return
	var bodies := _rig.hurt_capsules()
	for i in range(1, 7):
		var hilt := (was[0] as Vector3).lerp(now[0], i / 6.0)
		var tip := (was[1] as Vector3).lerp(now[1], i / 6.0)
		if _melee.move in [Melee.SLASH, Melee.BACKSLASH, Melee.RISING] and _attacks.binds(hilt, tip):
			_melee.struck = true
			_hit_stop = HIT_STOP
			_shake = maxf(_shake, 0.16)
			return
		for body: Array in bodies:
			if Attacks.seg_seg_distance(hilt, tip, body[0], body[1]) > float(body[2]) + 0.10:
				continue
			var pair := Geometry3D.get_closest_points_between_segments(hilt, tip, body[0], body[1])
			var out: Vector3 = (pair[0] - pair[1]).normalized() * float(body[2])
			var travel := (now[1] as Vector3) - (was[1] as Vector3)
			_bite(pair[1] + out, travel.normalized() if travel.length() > 0.01 else forward)
			return

func _bite(spot: Vector3, along: Vector3) -> void:
	_melee.struck = true
	var big := _melee.damage() > 55.0
	# The blow drives him the way it was swung, and away from Nick.
	var off := _rig.global_position - _player.global_position
	var push := (Vector3(along.x, 0, along.z) * 0.8 + Vector3(off.x, 0, off.z).normalized() * 0.9).normalized()
	_rig.take_hit(push, 1.25 if big else 0.7, spot)
	if _attacks.stage != &"active":
		_boss_vel += push * (2.0 if big else 0.7)
	if big and not _attacks.is_busy():
		# A heavy blow stops him in his tracks for a moment.
		_ai_cooldown = maxf(_ai_cooldown, 0.30)
	_damage_boss(_melee.damage(), big, _melee.poise(), false, "blade")
	_charge_ultra(8.0 if big else 4.0)
	_earn_tickets(EARN_HEAVY if big else EARN_LIGHT)
	_attacks.blade_impact(spot, (along * 0.8 + _camera.global_basis.z * 0.5).normalized(), 1.0 if big else 0.4)
	_audio.play(&"bite", -1.0, _rng.randf_range(0.92, 1.06) * (0.8 if big else 1.0))
	if big:
		_audio.play(&"crit", -7.0)
	_shake = maxf(_shake, 0.30 if big else 0.14)
	_hit_stop = HIT_STOP_HEAVY if big else HIT_STOP
	if not _first_hit and _state == FIGHT and _player_hp > BANTER_HP:
		_first_hit = true
		_audio.callout(&"boss_hit")

func _try_light(from_buffer := false) -> bool:
	if not _can_attack():
		# Tapping late in a beat queues the next one of the combo.
		if not from_buffer and _is_live() and _light_time > 0.0 and _light_time <= COMBO_BUFFER:
			_light_buffered = true
			_buffer_time = COMBO_BUFFER + 0.1
		return false
	if _stamina <= 0.0:
		_audio.play(&"click", -12.0)
		return false
	if _magazine < LIGHT_TICKETS:
		_audio.play(&"click", -10.0)
		_try_reload()
		return false
	if not _curtain.play_burst():
		return false
	_combo = (_combo + 1) % 3 if _combo_window > 0.0 else 0
	_combo_window = 0.0
	_light_time = LIGHT_TIME
	_repeat_time = LIGHT_REPEAT
	_aim_stance_timer = AIM_STANCE_TIME
	_sprinting = false
	_facing = _yaw
	_player.rotation.y = _facing
	_magazine -= LIGHT_TICKETS
	_spend(TICKET_PIECES)
	_spend_stamina(LIGHT_COST)
	_bursts += 1
	_cleaner.play(Cleaner.LIGHT, LIGHT_TIME, Vector2.ZERO, _combo)
	# Zero-lag trigger: run Curtain Call straight to its paper_bloom marker so
	# the slug leaves the bell on the frame of the click.
	_curtain._process(_burst_lead())
	return true

## Real seconds from the start of a Burst to its paper_bloom marker at the
## arena's light cadence (Curtain Call's three authored frames, sped up).
func _burst_lead() -> float:
	return float(CurtainCall.BEATS[&"Burst"]) / maxf(_curtain._rate, 0.001) + 0.0001

func _shoots() -> bool:
	return _ads or _gun_form

## Turn the gun into the blade or back. Pressed during a swing the bell snaps
## open into a blast; pressed as a shot leaves, the blade comes out cutting.
func _try_switch() -> bool:
	if not _is_live() or _state == TRANSITION or _drink > 0.0 or _casting > 0.0 or _dodge_total > 0.0 or _hit_stun > 0.0 \
			or _riposting or _charging or _heavy_active or _reloading or _switching > 0.0:
		return false
	var attacking := _melee.busy() or _light_time > 0.0
	if _melee.busy() and not _melee.can_chain():
		return false
	_melee.cancel()
	_light_time = 0.0
	_fold(not _gun_form)
	_switches += 1
	if Options.learn(settings, "switch"):
		setting_changed.emit("learned", settings["learned"])
	if attacking and _stamina > 0.0:
		_switching = 0.0
		if _gun_form:
			if _try_light() and _riposte_distance() < 4.4 and absf(angle_difference(_facing, _yaw_toward_boss())) < 1.0:
				# The bell snaps open against him: the trick is worth learning.
				_attacks.blade_impact(_cleaner.bell_position(), Basis(Vector3.UP, _facing) * Vector3.FORWARD, 1.2)
				_audio.play(&"boss_hit", -4.0, 1.2)
				_hud.flash_hit(false, false)
				_damage_boss(SWITCH_BLAST, false, SWITCH_POISE, false, "gun")
				_knock = Basis(Vector3.UP, _facing) * Vector3.BACK * SWITCH_SHOVE
				_shoved = 0.34
		else:
			_ads = false
			_roll_follow = 0.1
			_try_strike()
	return true

func _fold(to_gun: bool) -> void:
	_gun_form = to_gun
	_switching = SWITCH_TIME
	_aim_stance_timer = 0.0
	_light_buffered = false
	_audio.play(&"click", -2.0, 0.8)
	_audio.play(&"swing", -5.0, 0.75 if to_gun else 1.35)
	_attacks.blade_impact(_cleaner.bell_position(), Basis(Vector3.UP, _facing) * (Vector3.FORWARD + Vector3.UP * 0.6).normalized(), 0.2 if to_gun else 0.5)

## Held LMB keeps firing on the light rhythm (never clicking on an empty
## magazine or an empty stamina gauge every frame).
func _service_trigger() -> void:
	# Nothing left to load: one dry click tells him to go and win some paper.
	var dry := _trigger_held and _shoots() and _magazine < LIGHT_TICKETS and _loadable() <= _magazine and not _reloading
	if dry and not _dry and _light_time <= 0.0:
		_audio.later(0.12, &"reload_latch", 3.0, 0.9)
		_dry = true
	elif not dry:
		_dry = false
	if not _trigger_held or _light_buffered or _repeat_time > 0.00001:
		return
	if _magazine < LIGHT_TICKETS or _stamina <= 0.0 or (_breath_from > 0.0 and _stamina < BREATH) or not _shoots():
		return
	if _can_attack():
		_try_light(true)

func _service_buffer(delta: float) -> void:
	if not _light_buffered:
		return
	_buffer_time -= delta
	if _buffer_time <= 0.0 and _light_time <= 0.0 and not _can_attack():
		_light_buffered = false
		return
	if _can_attack():
		_light_buffered = false
		_try_light(true)

func _try_heavy() -> bool:
	if not _can_attack():
		return false
	if _stamina <= 0.0:
		_audio.play(&"click", -12.0)
		return false
	if _magazine < HEAVY_TICKETS:
		_audio.play(&"click", -10.0)
		_short_time = 2.0 if _reserve < HEAVY_TICKETS * TICKET_PIECES else 0.0
		if _magazine <= 0:
			_try_reload()
		return false
	if not _curtain.play_finale():
		return false
	_magazine -= HEAVY_TICKETS
	_last_finale_cost = _spend(HEAVY_TICKETS * TICKET_PIECES)
	_spend_stamina(HEAVY_COST)
	_finales += 1
	_charging = true
	_charge_time = 0.0
	_heavy_active = true
	_heavy_time = 0.0
	_cleaner.play(Cleaner.HEAVY, HEAVY_WINDUP + HEAVY_FOLLOW, Vector2.ZERO, 0, HEAVY_WINDUP)
	return true

func _riposte_ready() -> bool:
	if _stagger <= 0.0 or _stagger_riposted or _riposting or not _is_live() or _rig == null or _rig.is_shattered():
		return false
	return _riposte_distance() <= RIPOSTE_RANGE and absf(_riposte_side()) < RIPOSTE_FRONT

## How far round from his front Nick stands. The works are only open there.
func _riposte_side() -> float:
	var d := _player.global_position - _rig.global_position
	return angle_difference(_rig.rotation.y, atan2(d.x, d.z))

func _riposte_distance() -> float:
	var d := _rig.global_position - _player.global_position
	return Vector2(d.x, d.z).length()

func _can_riposte() -> bool:
	return _riposte_ready() and not (_melee.busy() and not _melee.can_chain()) and _dodge_total <= 0.0 and _hit_stun <= 0.0 and _drink <= 0.0

func _try_riposte() -> bool:
	if not _can_riposte():
		return false
	if _charging and _curtain.cancel_charge():
		_refund_heavy()
	_melee.cancel()
	_stagger_riposted = true
	_riposting = true
	_riposte_time = 0.0
	_riposte_fired = false
	_riposte_torn = false
	_light_time = 0.0
	_light_buffered = false
	_iframes = maxf(_iframes, RIPOSTE_TIME)
	# Keep him on his knees until the surge lands.
	_stagger = maxf(_stagger, RIPOSTE_TEAR + 0.3)
	_facing = _yaw_toward_boss()
	_riposte_from = _player.position
	_riposte_turn = _rig.rotation.y
	_riposte_by = _riposte_side()
	_cleaner.play(Cleaner.IDLE, 0.01)
	_audio.play(&"lock", -4.0, 0.7)
	_shake = maxf(_shake, 0.2)
	return true

func _update_riposte(delta: float) -> void:
	if not _riposting:
		return
	_riposte_time += delta
	# He is dragged round by the collar while Nick steps in front of the works,
	# so the blade always goes where the light is.
	if _riposte_time - delta < RIPOSTE_FIRE:
		var k := smoothstep(0.0, RIPOSTE_ALIGN, _riposte_time)
		_rig.rotation.y = _riposte_turn + clampf(_riposte_by * 0.5, -RIPOSTE_DRAG, RIPOSTE_DRAG) * k
		var heart := _rig.core_position()
		var front := _rig.global_basis.z
		var stand := Vector3(heart.x, 0, heart.z) + Vector3(front.x, 0, front.z).normalized() * RIPOSTE_REACH
		_player.position = _confine(_riposte_from.lerp(stand, k))
		var to := heart - _player.global_position
		_facing = atan2(-to.x, -to.z)
	elif _riposte_time > RIPOSTE_TEAR:
		# Hauled back out with his whole weight.
		var back := _player.global_position - _rig.global_position
		_player.position = _confine(_player.position + Vector3(back.x, 0, back.z).normalized() * 3.4 * delta * (1.0 - smoothstep(RIPOSTE_TEAR, RIPOSTE_TEAR + 0.3, _riposte_time)))
	if not _riposte_fired and _riposte_time >= RIPOSTE_FIRE:
		_riposte_fired = true
		_ripostes += 1
		_riposte_blow(Attacks.RIPOSTE_DAMAGE * 0.4, false)
		_riposte_known = true
	elif _riposte_fired and not _riposte_torn and _riposte_time >= RIPOSTE_TEAR:
		_riposte_torn = true
		_riposte_blow(Attacks.RIPOSTE_DAMAGE * 0.6, true)
		_charge_ultra(22.0)
		_earn_tickets(EARN_RIPOSTE)
		if _stagger > 0.0:
			# Torn loose, he staggers up shortly after.
			_stagger = minf(_stagger, 0.6)
	if _riposte_time >= RIPOSTE_TIME:
		_riposting = false
		if _phase == 1 and _state == FIGHT and _boss_hp <= phase_two_health:
			_begin_transition()

## The blade goes into his heart, waits there a breath, and comes out again.
func _riposte_blow(amount: float, tear: bool) -> void:
	if tear:
		_audio.remark("nick_critical")
	var forward := Basis(Vector3.UP, _facing) * Vector3.FORWARD
	_attacks.blade_impact(_rig.core_position(), (-forward + Vector3.UP * 0.4).normalized(), 3.0 if tear else 0.6)
	_audio.play(&"bite", 1.0, 0.7)
	_audio.play(&"crit" if tear else &"boss_hit", -3.0, 0.8)
	_rig.take_hit(-forward if tear else forward, 1.4)
	_shake = maxf(_shake, 0.7 if tear else 0.4)
	_hud.flash_hit(true, true)
	_hit_stop = HIT_STOP_HEAVY * (1.5 if tear else 1.0)
	# Only a lethal tear makes the bonus unnecessary. A phase change never does.
	if tear and _boss_vulnerable() and _boss_hp > amount and _loadout.trigger("supernova"):
		amount += Build.SUPERNOVA_DAMAGE
		_attacks.blade_impact(_rig.core_position(),Vector3.UP,3.0)
	_damage_boss(amount, true, 0.0, true, "riposte")

func _refund_heavy() -> void:
	# Rolling out of the wind-up refunds the four tickets (not the stamina).
	_charging = false
	_magazine += HEAVY_TICKETS
	_reserve += _last_finale_cost
	_spent -= _last_finale_cost
	_finales -= 1

func _try_reload() -> bool:
	if not _is_live() or not _curtain_ok or _reloading or _magazine >= MAGAZINE_SIZE:
		return false
	# An empty reserve has nothing left to load.
	if _loadable() <= _magazine:
		return false
	if _riposting or _dodge_total > 0.0 or _drink > 0.0 or _melee.busy():
		return false
	if _curtain.busy():
		_reload_queued = true
		return false
	_reload_length = ACTIVE_RELOAD if _magazine == 0 else MANUAL_RELOAD
	_curtain.active_reload_time = _reload_length
	if not _curtain.play_reload():
		return false
	_reloading = true
	_reload_time = 0.0
	_reload_beat = 0
	_reload_queued = false
	_cleaner.play(Cleaner.RELOAD, _reload_length)
	return true

func _try_dodge() -> bool:
	if not _is_live() or _dash_wait > 0.0 or _drink > FLASK_ROLL or _stamina <= 0.0:
		return false
	if _hop > 0.0 or _jump_velocity > 0.0:
		return false
	# A light shot has already left the bell, so rolling cancels its recovery.
	if _committed():
		return false
	if _charging:
		# Only the first 40% of the Rift Tear wind-up can be rolled out of.
		if not _curtain.cancel_charge():
			return false
		_refund_heavy()
	_melee.cancel()
	var dir := _move_vector()
	# A roll asked for early keeps its direction, even if the key is up by now.
	if dir.length() < 0.1 and _queued == &"dodge":
		dir = _queued_dir
	_backstep = dir.length() < 0.1
	if _backstep:
		dir = Vector3.BACK.rotated(Vector3.UP, _yaw_toward_boss() if _locked else _facing)
	dir = dir.normalized()
	if not _locked and not _backstep:
		_facing = _yaw_of(dir)
	_vel = Vector3.ZERO
	_sprinting = false
	_aim_stance_timer = 0.0
	var local := Basis(Vector3.UP, _facing).inverse() * dir
	_light_time = 0.0
	_drink = 0.0
	_dodge_dir = dir
	_since_roll = 0.0
	_dodge = BACKSTEP_TIME if _backstep else DODGE_TIME
	_dodge_total = BACKSTEP_TOTAL if _backstep else DODGE_TOTAL
	_dash_wait = _dodge_total
	_iframes = BACKSTEP_IFRAMES if _backstep else DODGE_IFRAMES
	_light_buffered = false
	_jump_buffer = 0.0
	_spend_stamina(BACKSTEP_COST if _backstep else DODGE_COST)
	_dodges += 1
	_cleaner.play(Cleaner.BACKSTEP if _backstep else Cleaner.ROLL, _dodge_total, Vector2(local.x, -local.z), 0, _dodge)
	_audio.play(&"roll", -2.0, _rng.randf_range(0.96, 1.04))
	return true

## Space: jump out of idle, running, strafing, sprinting, firing or a roll's
## end-lag. Blocked mid-roll, mid-riposte, in hit-stun or while drinking
## (a press there is buffered briefly). It never needs stamina.
func _try_jump(from_buffer := false) -> bool:
	if not _is_live() or _hop > 0.0 or _jump_velocity > 0.0:
		return false
	var heavy_locked := _charging and _charge_time > HEAVY_WINDUP * HEAVY_CANCEL
	if _dodge > 0.0 or _riposting or _casting > 0.0 or _hit_stun > 0.0 or _drink > 0.0 or heavy_locked or not _melee.can_roll():
		if not from_buffer:
			_jump_buffer = JUMP_BUFFER
		return false
	if _charging:
		if not _curtain.cancel_charge():
			return false
		_refund_heavy()
	if _dodge_total > 0.0:
		# Jump-cancel the roll's feet-planted recovery.
		_dodge_total = 0.0
		_dash_wait = 0.0
		_cleaner.play(Cleaner.IDLE, 0.01)
	_melee.cancel()
	_jump_buffer = 0.0
	_jump_velocity = JUMP_SPEED
	if _stamina > 0.0:
		_spend_stamina(minf(JUMP_COST, _stamina))
	_jumps += 1
	_cleaner.burst_dust()
	_audio.play(&"jump", -3.0, _rng.randf_range(0.96, 1.04))
	return true

func _try_flask() -> bool:
	if _player_hp >= PLAYER_MAX_HP or not _is_live() or _flasks <= 0 or _drink > 0.0 or _dodge_total > 0.0 or _committed() or _charging or _melee.busy():
		return false
	if _hop > 0.0 or _jump_velocity > 0.0:
		return false
	_flasks -= 1
	_flasks_used += 1
	_drink = FLASK_TIME
	_drink_healed = false
	_cleaner.play(Cleaner.DRINK, FLASK_TIME)
	_audio.play(&"flask", -4.0)
	return true

func _toggle_pause() -> bool:
	if _exited:
		return false
	if _paused:
		_resume()
		return true
	if _hud.menu_open() or _state == VICTORY or _state == DEFEAT:
		return false
	_paused = true
	_light_buffered = false
	_clear_held_input()
	_jump_buffer = 0.0
	_audio.set_paused(true)
	_pause_weapon_audio(true)
	_hud.show_pause(half_offered())
	_set_mouse_captured(false)
	return true

func _resume() -> void:
	if not _paused:
		return
	_paused = false
	_audio.set_paused(false)
	_pause_weapon_audio(false)
	_hud.hide_menu()
	_set_mouse_captured(true)

func _pause_weapon_audio(paused: bool) -> void:
	for player in _weapon_voices:
		player.stream_paused = paused

func _on_menu_action(action: StringName) -> void:
	if _exited or _hud.fitting():
		return
	match action:
		&"resume":
			_resume()
		&"settings":
			_hud.open_settings(settings)
		&"controls":
			_hud.open_settings(settings, "Controls")
		&"kit":
			if _hud.kit_enabled and _hud.menu_open():
				_hud.open_kit(_journey)
		&"restart", &"retry", &"fight_again":
			_paused = false
			_start_attempt(false)
		&"half":
			_paused = false
			_start_attempt(false, true)
		&"lobby":
			_leave(false)
		&"places":
			_hud.open_places()
		&"title", &"quit":
			_close_encounter()
			leave_requested.emit(String(action))
		&"continue":
			_leave(true)
		_:
			if String(action).begins_with("place"):
				_close_encounter()
				leave_requested.emit(String(action))

func _shop_sound(cue: StringName) -> void:
	match cue:
		&"shop_upgrade": _audio.play(&"seal", -9.0, 1.2)
		&"shop_denied": _audio.play(&"click", -5.0, 0.7)
		_: _audio.play(&"click", -10.0)

func _prepare_next_kit() -> void:
	# Do the cold work under the shop. Never scrub an effect in progress
	# behind the pause menu or replace the loadout of the suspended attempt.
	var next := Build.new(_campaign_belt)
	Hud.prepare_art(next.ultras, next.passives)
	for id: String in next.ultras:
		if not _ultras.prepared(id):
			_build_ultra(id)
			if DisplayServer.get_name() != "headless":
				_warm_new_ultra(id)

func _warm_new_ultra(id: String) -> void:
	for share: float in [0.45, 0.8, -1.0]:
		if not is_inside_tree() or _ultras.active_id == id:
			return
		_ultras.rehearse(share if _hud.fitting() else -1.0, 0.98 if _hud.fitting() and share >= 0.0 else 0.0, id)
		if not _hud.fitting() or share < 0.0:
			return
		await RenderingServer.frame_post_draw

func _leave(from_victory: bool) -> void:
	if _exited:
		return
	_close_encounter()
	if from_victory or _victories > 0:
		boss_defeated.emit(_victory_summary)
	else:
		exit_to_lobby.emit()

func _close_encounter() -> void:
	_record_attempt("exit")
	_exited = true
	_paused = false
	_hud.hide_menu()
	_set_mouse_captured(false)
	if _curtain_ok:
		_curtain.reset_to_idle()
	_audio.stop_all()

func _set_mouse_captured(on: bool) -> void:
	if not LookMotion.can_capture():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_held_input()
		if _built and _is_live() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_toggle_pause()

func _clear_held_input() -> void:
	_strike_held = false
	_queued = &""
	_trigger_held = false
	_ads = false
	_shift_held = false
	_shift_time = 0.0

func _look(relative: Vector2) -> void:
	_camera_rig.look_at_mouse(relative, _sensitivity, _locked)

func _unhandled_input(event: InputEvent) -> void:
	if _exited or not _built or _hud.fitting():
		return
	if OS.is_debug_build() and event is InputEventKey and event.keycode==KEY_F8 and event.pressed and not event.echo:
		if not _collision_view:
			_collision_view = preload("res://game/factory/boss/combat_debug.gd").new()
			_hud.add_child(_collision_view)
			_collision_view.setup(self)
		else:
			_collision_view.visible = not _collision_view.visible
		get_viewport().set_input_as_handled()
		return
	if _state == VICTORY and not _menu_shown and _state_time > VICTORY_SKIP_AFTER and event.is_pressed() and not event.is_echo() \
			and (event is InputEventKey or event is InputEventMouseButton):
		_show_victory_menu()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if _is_live() and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"):
			_look(LookMotion.pixels(event))
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not _is_live():
			return
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				_trigger_held = mb.pressed
				_strike_held = mb.pressed
				if not mb.pressed:
					_melee.let_go()
				if mb.pressed:
					if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
						_set_mouse_captured(true)
					press_action(&"light")
			MOUSE_BUTTON_RIGHT:
				_ads = mb.pressed
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				# One notch, one change: a spun wheel does not flutter.
				if mb.pressed and _switching <= 0.0 and _queued != &"switch":
					press_action(&"switch")
			MOUSE_BUTTON_MIDDLE:
				# A wheel turned to change the weapon is easily pressed as well.
				if mb.pressed and _switching <= 0.0:
					press_action(&"lock")
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.echo:
			return
		if key.physical_keycode == KEY_SHIFT and _is_live():
			if key.pressed:
				_shift_held = true
				_shift_time = 0.0
			elif _shift_held:
				_shift_held = false
				if _shift_time < SPRINT_HOLD:
					press_action(&"dodge")
			get_viewport().set_input_as_handled()
			return
		if not key.pressed:
			return
		var handled := true
		match key.physical_keycode:
			KEY_SPACE:
				press_action(&"jump")
			KEY_CTRL, KEY_ALT:
				press_action(&"dodge")
			KEY_Q:
				press_action(&"heavy")
			KEY_R:
				press_action(&"reload")
			KEY_F:
				press_action(&"flask")
			KEY_E:
				press_action(&"riposte")
			KEY_X:
				press_action(&"ultra")
			KEY_C:
				cycle_ultra()
			KEY_V:
				press_action(&"switch")
			KEY_TAB:
				press_action(&"lock")
			KEY_ESCAPE:
				press_action(&"pause")
			_:
				handled = false
		if handled:
			get_viewport().set_input_as_handled()

# --- combat events -----------------------------------------------------------------

## Curtain Call's paper_bloom marker: the blast leaves Nick's world-space bell
## toward the lock-on point (or the camera's aim ray when unlocked).
func _on_paper_bloom(origin: Transform3D, finale: bool) -> void:
	if not _built:
		return
	var muzzle := origin.origin
	var aim := _aim_target_point()
	var recoil := 0.6 if _ads else 1.0
	_hud.flash_shot(finale)
	_attacks.boss_vulnerable = _boss_vulnerable()
	if _attacks.fire_sighted(_camera, muzzle, aim, finale, _combo):
		_hud.flash_hit(false, finale)
		_audio.play(&"hit_confirm", -5.0)
	if finale:
		_charging = false
		_audio.play(&"rift", -1.0)
		_cleaner.kick(3.0 * recoil)
		_shake = maxf(_shake, 0.65)
		_kick_camera(HEAVY_RECOIL * recoil, HEAVY_FOV_PUNCH * recoil)
	else:
		_audio.play(&"blast", -2.0, _rng.randf_range(0.95, 1.05) * (0.92 if _combo == 2 else 1.0))
		_cleaner.kick((1.2 if _combo < 2 else 1.5) * recoil)
		_shake = maxf(_shake, 0.1 if _combo < 2 else 0.16)
		_kick_camera(LIGHT_RECOIL * recoil * (1.0 if _combo < 2 else 1.3), LIGHT_FOV_PUNCH * recoil)

## The slam beat already refilled the magazine and played its cue; the clip's
## own seal marker only confirms it.
func _on_paper_sealed() -> void:
	_fill()
	_reload_queued = false

func _on_sequence_ended() -> void:
	_charging = false
	_heavy_active = false
	_reloading = false
	if not _is_live():
		return
	if _reload_queued or (_magazine <= 0 and _loadable() > 0):
		_reload_queued = _dodge_total > 0.0 or _drink > 0.0 or _riposting
		if not _reload_queued:
			_try_reload()

func cast_ultra(id := "") -> bool:
	if not _is_live() or _state != FIGHT or _ultras == null or _ultras.active or _ultra_list.is_empty():
		return false
	# Direct launches are for standalone rehearsals only.
	if not id.is_empty():
		return not _campaign_belt and not _maxed_practice and _release_ultra(id)
	if _ultra_charge < 100.0:
		_early_time = 2.2
		return false
	if _committed() or _stamina <= 0.0 or _drink > 0.0 or (_melee.busy() and not _melee.can_chain()) or _charging or _heavy_active or _hop > 0.0:
		return false
	_melee.cancel()
	# He drives the blade into the floor. Struck before that, he keeps the
	# charge and loses only the moment.
	_casting = CAST_TIME
	_cast_id = _ultra_list[_ultra_index]
	_sprinting = false
	_vel = Vector3.ZERO
	_spend_stamina(CAST_COST)
	_audio.play(&"swing", -2.0, 0.6)
	_cleaner.play(Cleaner.IDLE, 0.01)
	return true

func _release_ultra(chosen: String) -> bool:
	if not _is_live() or _state != FIGHT or _ultras.active or chosen not in _ultra_list:
		return false
	var effect: Dictionary = _loadout.skills.get(chosen, {})
	if (_campaign_belt or _maxed_practice) and (effect.is_empty() or _ultra_charge < 100.0):
		return false
	var boss_pos := Vector3(_rig.global_position.x, 0.0, _rig.global_position.z) if _rig != null else Vector3.ZERO
	if not _ultras.launch(chosen, boss_pos, Vector3.ZERO, _reduced, effect):
		return false
	_attempt.cast()
	_attacks.prism_bonus = float(effect.get("precision", 0)) * 0.01
	_ultra_charge = 0.0
	_ultra_rest = ULTRA_REST
	_audio.play_ultra_sfx(chosen, effect)
	_shake = maxf(_shake, 0.35)
	return true

func _update_cast(delta: float) -> void:
	if _casting <= 0.0:
		return
	var due := CAST_TIME - CAST_AT
	if _casting > due and _casting - delta <= due:
		if _release_ultra(_cast_id):
			_hit_stop = HIT_STOP_HEAVY
			_cleaner.burst_dust()
	_casting = maxf(0.0, _casting - delta)

func cycle_ultra() -> String:
	if not _is_live() or _ultra_list.is_empty() or _casting > 0.0 or (_ultras and _ultras.active):
		return ""
	if _ultra_list.size() == 1:
		return _ultra_list[0]
	_ultra_index = (_ultra_index + 1) % _ultra_list.size()
	_audio.play(&"click", -6.0)
	return _ultra_list[_ultra_index]

## An Ultra never refills its own gauge.
func _charge_ultra(amount: float) -> void:
	if not _ultra_list.is_empty() and _ultras != null and not _ultras.active:
		_ultra_charge = minf(ULTRA_HELD if _ultra_rest > 0.0 else 100.0, _ultra_charge + amount * ULTRA_GAIN)

func _update_ultra(delta: float) -> void:
	_ultra_slow = false
	_ultra_rest = maxf(0.0, _ultra_rest - delta)
	if _ultras == null or _state == VICTORY:
		return
	if not _ultras.active:
		_attacks.prism_bonus = 0.0
		return
	# The light is Nick's, but the fight goes on under it.
	_ultras.protect_floor = true
	var loose := _attacks.hazard_counts()
	_ultras.threat = (_attacks.is_busy() and not _attacks.open()) or int(loose.shockwaves) + int(loose.waves) > 0
	var effect: Dictionary = _loadout.skills.get(_ultras.active_id, {})
	var source := _ultras.active_id
	var ev := _ultras.step(delta * ULTRA_RATE)
	if ev.finished:
		_attacks.prism_bonus = 0.0
	_ultra_slow = bool(ev.get("slow_boss", false))
	var shake := float(ev.get("shake", 0.0))
	if shake > 0.0:
		_shake = maxf(_shake, shake * 1.3)
	if bool(ev.get("clear_hazards", false)) and _attacks != null:
		_attacks.clear_hazards()
	var rest := float(ev.get("restore_stamina", 0.0))
	if rest > 0.0:
		_stamina = minf(STAMINA_MAX, _stamina + rest)
	# A launched Ultra owns its entire volley, even if the wings open
	# between projectiles. No new casts can start during the reveal.
	for hit in ev.get("hits", []):
		if _boss_vulnerable() or _state == TRANSITION:
			var amount := float(hit[1]) * ULTRA_SHARE
			var poise := 0.0 if effect.is_empty() else float(hit[2])
			if _attacks.open() or _stagger > 0.0:
				poise *= 2.0
				if hit[3] and effect.has("finish"):
					amount *= 1.0 + effect.finish * 0.01
			var dealt := _damage_boss(amount, bool(hit[3]), poise, true, source, true)
			_ultra_damage += dealt
			if dealt > 0.0:
				_hud.flash_hit(bool(hit[3]), true)
				_audio.play(&"crit" if bool(hit[3]) else &"boss_hit", -3.0)

func _cap_broken(at: Vector3) -> void:
	var along := _player.global_position.direction_to(at)
	_rig.take_hit(along,1.1,at)
	_attacks.blade_impact(at,Vector3.UP,2.0)
	_audio.play(&"seal",-1.0,0.82,at)
	_audio.remark("nick_plate" if _attempts%2 else "desk_plate")
	_shake = maxf(_shake,0.23)

func _on_boss_hit(amount: float, crit: bool, _at: Vector3, poise: float) -> void:
	if _damage_boss(amount, crit, poise, false, "gun") <= 0.0:
		return
	var heavy := amount >= Attacks.HEAVY_DAMAGE
	_charge_ultra(5.0 if heavy else 1.0)
	_hud.flash_hit(crit, heavy)
	_audio.play(&"hit_confirm", -4.0 if heavy or crit else -7.0, _rng.randf_range(0.97, 1.05))
	_audio.play(&"crit" if crit else &"boss_hit", -3.0 if heavy or crit else -6.0, _rng.randf_range(0.94, 1.08))
	if not _first_hit and (heavy or _damage_dealt >= 80.0) and _state == FIGHT and _player_hp > BANTER_HP:
		_first_hit = true
		_audio.callout(&"boss_hit")

## `flat` skips the stagger multiplier (the riposte's chunk).
func _damage_boss(amount: float, crit: bool, poise: float, flat := false, source := "", in_flight := false) -> float:
	if not (_boss_vulnerable() or (in_flight and _state == TRANSITION)) or not is_finite(amount) or amount <= 0.0:
		return 0.0
	var mult := 1.0
	if not flat:
		if _stagger > 0.0:
			mult *= STAGGER_MULT
	var before := _boss_hp
	_boss_hp = maxf(0.0, _boss_hp - amount * mult)
	var dealt := before - _boss_hp
	_damage_dealt += dealt
	# Victory publishes a snapshot below. Credit the final hit before that copy.
	if not source.is_empty() and dealt > 0.0:
		_attempt.landed(source, _riposte_torn)
		_tally[source] = float(_tally.get(source, 0.0)) + dealt
	_hud.count_damage(dealt)
	_rig.flash_hit(dealt, crit)
	if _state == FIGHT and _stagger <= 0.0 and poise > 0.0:
		_poise -= poise * (0.35 if _resist>0.0 else 1.0)
		_poise_idle = 0.0
		if _poise <= 0.0:
			_begin_stagger()
	if _boss_hp <= 0.0:
		_enter_victory()
	elif _phase == 1 and _boss_hp <= phase_two_health and not _riposting:
		_begin_transition()
	return dealt

func _poise_full() -> float:
	return POISE_MAX

## Poise break: the Proprietor kneels for 3.4 s with his furnace core blazing,
## open to the Overpressure Riposte.
func _begin_stagger() -> void:
	_attempt.close()
	_attempt.opening()
	_stagger = STAGGER_TIME
	_stagger_riposted = false
	_staggers += 1
	_poise = _poise_full()
	_director.interrupt()
	_combo_queue.clear()
	_boss_vel = Vector3.ZERO
	_attacks.cancel_attack()
	_rig.set_pose(&"stagger")
	_rig.core_pulse = true
	_rig.core_hit()
	_audio.play(&"stagger", -3.0)
	_audio.remark("boss_kneel")
	_shake = maxf(_shake, 0.35)

func _begin_transition() -> void:
	_attempt.close()
	_phase = 2
	_state = TRANSITION
	_state_time = 0.0
	_stagger = 0.0
	_riposting = false
	_director.interrupt()
	_combo_queue.clear()
	_boss_vel = Vector3.ZERO
	_attacks.cancel_attack()
	_attacks.clear_hazards()
	_rig.core_pulse = false
	_rig.begin_transition()
	_arena.set_storm(1.8)
	_arena.flash_lightning()
	# Two full halves: whoever gets this far, or starts here, has every tonic.
	_hud.show_phase_two(_flasks < _tonics())
	_flasks = _tonics()
	if not _audio.announce(2):
		_audio.play_music(2)
	_audio.remark("boss_wings" if _attempts%2 else "desk_rise",1.0,true)
	_audio.play(&"roar", 0.0)
	# The wings open 0.7 s in and catch 1.1 s later.
	_audio.later(0.8, &"wing_unfold", -2.0)
	_shake = maxf(_shake, 0.8)

func _enter_victory() -> void:
	_state = VICTORY
	_state_time = 0.0
	_menu_shown = false
	_locked = false
	_dodge = 0.0
	_dodge_total = 0.0
	_clear_held_input()
	_jump_buffer = 0.0
	_stagger = 0.0
	_riposting = false
	_director.interrupt()
	_combo_queue.clear()
	_attacks.cancel_attack()
	_attacks.clear_hazards()
	_melee.cancel()
	_hit_stop = 0.0
	_hud.show_end("THE PROPRIETOR FELLED", true, VICTORY_TITLE_TIME)
	if _ending == null:
		_build_ending()
	_ending.begin(_player.global_position, _low, _reduced)
	_rig.shatter()
	_arena.set_storm(1.0)
	_arena.set_sunrise(1.0)
	_cleaner.play(Cleaner.VICTORY, 1.0)
	# An Ultra can win during a reload or before a charged shot releases.
	if _charging or _reloading:
		if _charging:
			_refund_heavy()
		_curtain.reset_to_idle()
		_reloading = false
		_heavy_active = false
	_reload_queued = false
	_audio.play(&"victory", -2.0)
	_audio.later(0.35, &"paper_cascade", -3.0)
	_audio.play_ending(4.4)
	_audio.callout(&"boss_victory")
	_shake = maxf(_shake, 0.6)
	_victories += 1
	_victory_summary = _summary(true)
	_record_attempt("victory")
	victory_reached.emit(_victory_summary)

## The mask is down: a last thud, dust, and it stays.
func _on_mask_landed(at: Vector3) -> void:
	_audio.play(&"boot", 1.0, 0.72, at)
	_audio.play(&"seal", -6.0, 0.8)
	_attacks.dust(at)
	_shake = maxf(_shake, 0.45)

## The second try he paid for: down, and up again where he fell. The Proprietor
## keeps every wound.
func _stand_up_again() -> void:
	_second_try = false
	_second_try_used = true
	_player_hp = SECOND_TRY_HP
	_director.interrupt()
	_combo_queue.clear()
	_ai_cooldown = 1.6
	_stamina = STAMINA_MAX
	_hud.show_second_try()
	_attacks.heal_glow(_player.global_position)
	_audio.later(0.25, &"seal", -3.0, 1.1)

func _enter_defeat() -> void:
	_state = DEFEAT
	_state_time = 0.0
	_menu_shown = false
	_locked = false
	_dodge = 0.0
	_dodge_total = 0.0
	_riposting = false
	_light_buffered = false
	_clear_held_input()
	_jump_buffer = 0.0
	_melee.cancel()
	_hit_stop = 0.0
	_hud.show_end("SWEPT AWAY", false, DEFEAT_MENU_DELAY)
	_hud.set_hud_visible(false)
	_deaths += 1
	losses += 1
	_record_attempt("defeat")
	# The summary of this try is read later, with the paper it began with.
	_paper_won = Book.after_loss(_start_ammo) - _start_ammo
	_start_ammo += _paper_won
	fight_lost.emit()
	_director.interrupt()
	_combo_queue.clear()
	_attacks.cancel_attack()
	_attacks.clear_hazards()
	_rig.set_pose(&"idle")
	_cleaner.play(Cleaner.DEATH, 1.3)
	if _curtain_ok:
		_curtain.reset_to_idle()
	_charging = false
	_heavy_active = false
	_reloading = false
	_reload_queued = false
	_ultra_slow = false
	if _ultras != null:
		_ultras.cancel()
	_audio.stop_all()
	# The last blow is still heard, then it goes quiet.
	_audio.play(&"hurt", -2.0)
	_audio.later(0.09, &"defeat", -3.0)
	_audio.remark("boss_fall",0.7,true)

func _hurt_from_attack(amount: float, source: StringName) -> bool:
	if _iframes>0.0 and _dodge>0.0 and Rig.MOVES.has(source) and not _backstep:
		_audio.remark("nick_dodge" if _dodges%2 else "desk_dodge")
	var already_revived := _second_try_used
	var hit := _hurt(amount, source, false)
	if hit:
		_director.landed(source)
		_director.forget_answer()
		if _attacks.signature_beat == 0 or _second_try_used != already_revived:
			_combo_queue.clear()
			_attacks.finish_string()
	return hit

func _hurt(amount: float, source: StringName, ignore_grace: bool) -> bool:
	if _paused or _exited or not (_state == INTRO or _state == FIGHT or _state == TRANSITION):
		return false
	if _iframes > 0.0 or (_grace > 0.0 and not ignore_grace):
		return false
	_note_blow(source)
	_player_hp = maxf(0.0, _player_hp - amount)
	_grace = HIT_GRACE
	_damage_taken += amount
	_hud.flash_damage(amount)
	_shake = maxf(_shake, 0.35 + amount * 0.01)
	_audio.play(&"hurt", -3.0)
	var saved := _player_hp <= 0.0 and _second_try
	if saved:
		_stand_up_again()
	elif _player_hp <= 0.0:
		_enter_defeat()
		return true
	# Hit-stagger: a short stun and a shove away from the blow.
	var from := _attacks.hit_origin if source != &"test" else _rig.global_position
	var away := _player.global_position - from
	away.y = 0.0
	if away.length() < 0.01:
		away = Basis(Vector3.UP, _facing) * Vector3.BACK
	away = away.normalized()
	# A blow in mid-air always brings him down.
	var floored: bool = source in KNOCKDOWNS or _hop > 0.15 or saved
	_jump_velocity = minf(_jump_velocity, 0.0)
	_knock = away * (KNOCKDOWN_SPEED if floored else KNOCKBACK_SPEED)
	if source == &"snatch" and not floored:
		# Hook Nick back toward the palm during normal hit-stun. No
		# teleport, second damage packet, extra stun or guaranteed follow-up.
		_knock = (_rig.global_position - _player.global_position).slide(Vector3.UP).normalized() * 11.0
	_hit_stun = KNOCKDOWN_STUN if floored else HIT_STUN
	if floored:
		_iframes = SECOND_TRY_GRACE if saved else KNOCKDOWN_STUN + 0.2
		_facing = _yaw_of(-away)
	_hit_stop = maxf(_hit_stop, HIT_STOP)
	_casting = 0.0
	if _switching > SWITCH_TIME * 0.5:
		# Struck before the paper had caught: it stays what it was.
		_gun_form = not _gun_form
		_form_lost = 0.6
		_audio.play(&"click", -4.0, 0.6)
	_switching = 0.0
	_melee.cancel()
	_queued = &""
	_light_time = 0.0
	_light_buffered = false
	if _drink > 0.0 and not _drink_healed:
		_drink = 0.0
	if _charging and _curtain.cancel_charge():
		_refund_heavy()
	var local := Basis(Vector3.UP, _facing).inverse() * away
	_cleaner.play(Cleaner.KNOCKDOWN if floored else Cleaner.HIT, _hit_stun if floored else HIT_STUN + 0.2, Vector2(local.x, -local.z))
	if _player_hp <= 30.0 and not _danger:
		_danger = true
		_audio.callout(&"boss_danger")
	return true

func _note_blow(source: StringName) -> void:
	_hits[source] = int(_hits.get(source, 0)) + 1
	_last_blow = {"source": source, "drinking": _drink > 0.0 and not _drink_healed, "locked": _locked,
		"signature": _attacks.signature_beat if source == _director.last_attack else 0,
		"chime": source == &"overhead" and _attacks._chime,
		"follow": source == _director.last_attack and _director.second_beat,
		"seen": not _camera.is_inside_tree() or _boss_in_view(), "since_roll": _since_roll, "iframes": DODGE_IFRAMES,
		"breathless": _stamina <= 0.0, "swinging": not _gun_form and (_melee.busy() or _light_time > 0.0 or _heavy_active),
		"firing": _gun_form and (_light_time > 0.0 or _heavy_active), "tonics": _flasks}

func _on_cue(cue_name: StringName, at: Vector3) -> void:
	var dist := _player.global_position.distance_to(at)
	var near := clampf(1.0 - dist / 40.0, 0.2, 1.0)
	# Warnings keep their level. Everything else gives way a little with distance.
	var far := -5.0 * smoothstep(5.0, 26.0, dist)
	match cue_name:
		&"slam":
			if _phase == 2:
				_arena.flash_lightning()
			_shake = maxf(_shake, 0.9 * near)
			_audio.play(&"slam", -6.0 + far, 1.0, at)
		&"heave":
			_audio.play(&"swing", 2.0 + far, _rng.randf_range(0.52, 0.60), at)
		&"telegraph":
			# Keep the warning audible under commentary without a loud solo chirp.
			_audio.play(&"telegraph", -6.0, 1.0, at)
		&"shockwave":
			_shake = maxf(_shake, 0.4 * near)
			_audio.play(&"shockwave", -3.0, 1.0, at)
		&"gust":
			_arena.flash_lightning()
			_shake = maxf(_shake, 0.5)
			_audio.play(&"gust", -2.0 + far, 1.0, at)
		&"wind_claw":
			_audio.play(cue_name, 8.0, 1.0, at)
		&"chime_high", &"chime_low":
			_audio.play(&"last_chime", -9.0, 1.14 if cue_name == &"chime_high" else 0.86)
		_:
			_audio.play(cue_name, -2.0 + (0.0 if cue_name in BossAudio.WARNINGS else far), 1.0, at)

## Nick's boots cleared a shockwave ring or tidal crest: a bright air-clear
## whoosh and a gentle lift of the frame.
## Suppressed if Nick simultaneously took direct slam/hit damage on the same beat.
func _on_ground_cleared(_source: StringName, _at: Vector3) -> void:
	_vaults += 1
	if _grace > 0.0 or _hit_stun > 0.0:
		return
	# Use the same gain and post-cast ceiling as a hit. An active Ultra,
	# empty belt or full gauge cannot spend a ready Time Warp.
	if _state == FIGHT and _loadout.ready("time_warp"):
		var before := _ultra_charge
		_charge_ultra(Build.WARP_CHARGE)
		if _ultra_charge > before:
			_loadout.trigger("time_warp")
	_audio.play(&"jump", -6.0, 1.35)
	_shake = maxf(_shake, 0.06)
	_kick_camera(0.01, 0.0)

func _on_attack_finished(kind: StringName) -> void:
	_director.finished(kind)
	var rest := _director.rest() if _combo_queue.is_empty() else _director.link_pause()
	_ai_cooldown = maxf(_ai_cooldown, rest)
	_stance_time = 0.0

func attempt_stats() -> Dictionary:
	var stats := _attempt.report(_damage_dealt, _boss_hp, _staggers, _ripostes)
	stats.merge({"attempt": _attempts, "half": _half, "boss_max_hp": maximum_health,
			"boss_hp_at_death": _boss_hp if _state == DEFEAT else null})
	return stats


func _record_attempt(outcome: String) -> void:
	if _attempts == 0 or _attempt.finished:
		return
	if _fight_time <= 0.0 and outcome in ["exit", "restart"]:
		return
	_attempt.finished = true
	var stats := attempt_stats()
	stats.outcome = outcome
	attempt_reports.append(stats)
	print("PROPRIETOR_ATTEMPT ", JSON.stringify(stats))
	attempt_finished.emit(stats.duplicate())


func _summary(victory: bool) -> Dictionary:
	var summary := attempt_stats()
	summary.merge({
		"victory": victory,
		"boss": "the_proprietor",
		"attempts": _attempts,
		"deaths": _deaths,
		"victories": _victories,
		"flasks_used": _flasks_used,
		"damage_taken": _damage_taken,
		"damage_by": _tally.duplicate(),
		"bursts": _bursts,
		"finales": _finales,
		"dodges": _dodges,
		"confetti_start": _start_ammo - (0 if victory else _paper_won),
		"shots_won": _paper_won / TICKET_PIECES,
		"shots_next": _start_ammo / TICKET_PIECES,
		"confetti_spent": _spent,
		"reserve_remaining": _reserve,
		"player_hp": _player_hp,
		"boss_hp_ratio": _boss_hp / maximum_health,
		"second_try": _second_try_used,
		"last_blow": _last_blow,
		"hits": _hits,
		"tries": losses + int(victory),
	})
	return summary
