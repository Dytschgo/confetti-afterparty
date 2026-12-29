extends Node3D
## The Proprietor's attacks and everything that flies in the fight, including
## Nick's Curtain Call confetti. Deterministic: the arena calls step() with a
## delta, or a test does.
##
## His moves live in proprietor_duelist.gd. This file carries him through them
## and sweeps his real weapon through the space it crosses each frame, so what
## touches Nick is what hurts him. Spells (cranes, gust, tidal) fly on their own.
##
## Every hazard asks `hurt_player` before it counts as a hit (that callable
## returns false during a roll) and sets `hit_origin` first, so the arena can
## throw Nick away from the blow.
##
## Ground waves stand at most GROUND_HAZARD_HEIGHT tall. When a crest reaches
## Nick while he is at least GROUND_CLEAR above the cobbles, he clears it for
## no damage and `ground_cleared` fires once for that wave.

const Meshes = preload("res://game/factory/boss/boss_meshes.gd")
const BLADE_SCENE := preload("res://game/factory/boss/assets/boss_hazard_blade.glb")
const BEAM_SCENE := preload("res://game/factory/boss/assets/boss_hazard_beam.glb")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const Arena = preload("res://game/factory/boss/boss_arena.gd")
const Armor = preload("res://game/factory/boss/winding_armor.gd")
var armor: Armor
const Build = preload("res://game/campaign/boss_build.gd")
var loadout: Build
var rift_stagger := 0.0
var prism_bonus := 0.0
signal cap_broken(at: Vector3)

## One impact per trigger beat. The coloured paper trails are visual only.
signal boss_hit(amount: float, crit: bool, at: Vector3, poise: float)
## Audio / camera cue at a world point.
signal cue(name: StringName, at: Vector3)
signal attack_started(kind: StringName)
signal attack_released(kind: StringName)
signal attack_finished(kind: StringName)
## Nick jumped clean over a ground wave (source: shockwave or tidal).
signal ground_cleared(source: StringName, at: Vector3)

const CRANES := &"cranes"
const TIDAL := &"tidal"
const GUST := &"gust"
## What the arena may ask for: his own moves, and what he does with the paper.
const SPELLS := [&"cranes", &"tidal", &"gust"]
const TELEGRAPH := {&"cranes": 0.9, &"tidal": 1.2, &"gust": 0.8}

const CRANE_DAMAGE := 12.0
## A flying crane spans 1.6 m. Include the wing tips and a little lead room.
const CRANE_INTERCEPT_RADIUS := 1.0
const SHOCKWAVE_DAMAGE := 18.0
const TIDAL_DAMAGE := 24.0
const GUST_DAMAGE := 12.0
## Shockwave and tidal crests are drawn no taller than this.
const GROUND_HAZARD_HEIGHT := 0.6
## Jump height at which Nick's boots clear a ground crest.
const GROUND_CLEAR := 0.45
## 14 degrees either side of each lane centre.
const LANE_HALF := 0.2443461

## Light Blast: one ticket, a near-hitscan confetti slug. The gun chips from
## afar; the blade is what brings the Proprietor down.
const LIGHT_PELLETS := 16
const LIGHT_DAMAGE := 5.0
const LIGHT_CORE := 7.0
const LIGHT_POISE := 0.85
const CORE_POISE := 4.0
const LIGHT_SPEED := 110.0
## The slug's gold-and-crimson tracer streak (visual only; the hit is instant).
const TRACER_LIFE := 0.07
const TRACER_GOLD := Color(1.0, 0.86, 0.42, 1.0)
const TRACER_CRIMSON := Color(1.0, 0.18, 0.3, 1.0)
## Rift Tear: four tickets, a braced violet-gold beam.
const HEAVY_PELLETS := 44
const HEAVY_DAMAGE := 30.0
const HEAVY_CORE := 40.0
const HEAVY_POISE := 12.0
const HEAVY_SPEED := 140.0
## Overpressure Riposte: a golden-rainbow surge into the staggered core.
const RIPOSTE_PELLETS := 64
const RIPOSTE_DAMAGE := 210.0
## Legacy names kept for hosts and tools built against the first-person fight.
const BURST_PELLETS := LIGHT_PELLETS
const BURST_DAMAGE := LIGHT_DAMAGE
const BURST_POISE := LIGHT_POISE
const BURST_SPEED := LIGHT_SPEED
const FINALE_PELLETS := HEAVY_PELLETS
const FINALE_DAMAGE := HEAVY_DAMAGE
const FINALE_POISE := HEAVY_POISE
const FINALE_SPEED := HEAVY_SPEED
const MAX_CONFETTI := 420
const CONFETTI_LIFE := 0.4
const MAX_CRANES := 640

enum { ORBIT, FLYING }

var rig: Rig
## Callable(amount: float, source: StringName) -> bool
var hurt_player: Callable
var boss_vulnerable := true
var low_graphics := false
var reduced_motion := false
## Camera basis, so confetti flakes face the viewer.
var view_basis := Basis()
## Where the last hazard that asked hurt_player came from (for knockback).
var hit_origin := Vector3.ZERO

var attack: StringName = &""
var stage: StringName = &""
var phase := 1

var _t := 0.0
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _player := Vector3.ZERO
var _hop := 0.0

var _cranes: Array[Dictionary] = []
var _shockwaves: Array[Dictionary] = []
var _waves: Array[Dictionary] = []
var _beams: Array[Dictionary] = []

var _volley := 0
var _next_volley := 0.0
var _lanes_a := PackedFloat32Array()
var _lanes_b := PackedFloat32Array()
var _waves_launched := 0
## Where his weapon was a frame ago, and what it has done on this blow.
var _edge_was: Array = []
var _struck_at := -1.0
## A roll carried Nick through this blow.
var _player_was := Vector3.ZERO
## Says whether Nick is rolling right now.
var rolling := Callable()
## Steel that passes this close to a rolling man has passed him.
const ROLL_BRUSH := 0.35
var _landed := false
var _chained := false
var _chime := false
var _wake := false
var _withdraw := 0.0
var _blind := false
var _slip := Vector3.ZERO
var signature_beat := 0
var parried := false
## One small, fallible guess made before the wind-up, never recalculated.
var aim_offset := Vector3.ZERO
## Combo options of the current attack (see begin_attack).
var _origin := Vector3.ZERO
var _hold := 0.0
var _tscale := 1.0
var _gust_fired := false

var _c_pos := PackedVector3Array()
var _c_vel := PackedVector3Array()
var _c_life := PackedFloat32Array()
var _c_size := PackedFloat32Array()
var _c_spin := PackedFloat32Array()
var _c_color := PackedColorArray()

var _confetti_mm: MultiMeshInstance3D
var _crane_mm: MultiMeshInstance3D
var _decal_mesh: ImmediateMesh
var _decals: MeshInstance3D
var _dv := PackedVector3Array()
var _dc := PackedColorArray()
var _sparks: Array[CPUParticles3D] = []
var _spark_cursor := 0
var _spark_cooldown := 0.0
var _dust: CPUParticles3D
var _ring_mesh: Mesh
var _ring_shader: Shader
var _beam_mesh: Mesh
var _beam_shader: Shader
## Muzzle glow at the bell mouth: [burst, finale] flash sprites and spark sprays.
var _flashes: Array[Dictionary] = []
var _muzzle_sparks: Array[CPUParticles3D] = []
## Live slug tracers: {from, to, life, heavy}.
var _tracers: Array[Dictionary] = []
## Warm muzzle light that pops on every shot.
var _muzzle_light: OmniLight3D
var _muzzle_light_life := 0.0
var _muzzle_light_span := 0.1
var _muzzle_light_energy := 0.0

const GOLD := Color(1.0, 0.74, 0.3, 1.0)
const VIOLET := Color(0.68, 0.4, 1.0, 1.0)
## Half the width of a ring that hurts: what is drawn, and no more.
const WAVE_EDGE := 0.45
const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float radius = 1.0;
uniform float fade = 1.0;
uniform vec2 feet;
varying float radial_offset;
varying float height;
varying float clearance;
void vertex() {
	// Expand the 10 m reference ring without stretching its cross section.
	radial_offset = length(VERTEX.xz) - 10.0;
	VERTEX.xz = normalize(VERTEX.xz) * (radius + radial_offset);
	clearance = mix(0.55, 1.0, smoothstep(1.4, 3.6, distance(VERTEX.xz, feet)));
	height = (VERTEX.y - 0.05) / 0.9;
	// The crest tops out at 0.6 m, low enough to jump.
	VERTEX.y = 0.05 + 0.55 * height * mix(0.35, 1.0, clearance);
}
void fragment() {
	float foot = (1.0 - smoothstep(0.0, 0.6, abs(radial_offset))) * (1.0 - smoothstep(0.0, 0.16, height));
	float crest = clearance * (1.0 - smoothstep(0.0, 1.0, height))
		* (1.0 - smoothstep(0.1, 0.32, abs(radial_offset)));
	float edge = 1.0 - smoothstep(0.0, 0.038, abs(radial_offset));
	// A bright gold-violet lip marks the top of the wave so its height reads.
	float lip = clearance * smoothstep(0.62, 0.9, height) * (1.0 - smoothstep(0.9, 1.06, height))
		* (1.0 - smoothstep(0.06, 0.24, abs(radial_offset)));
	vec3 gold = mix(vec3(1.0, 0.43, 0.065), vec3(1.0, 0.88, 0.48), edge);
	ALBEDO = mix(gold, vec3(0.86, 0.58, 1.0), lip * 0.6) * 1.45;
	ALPHA = max(max(foot * (0.9 * fade + 0.1), crest * 0.56 * fade), lip * 0.85 * fade);
}
"""
const BEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float fade = 1.0;
uniform float scroll = 14.0;
void fragment() {
	// U tags crystal, luminous bevel and gold filigree respectively.
	float gilt = step(0.75, UV.x);
	float rim = step(0.25, UV.x) - gilt;
	float pulse = sin(UV.y * 27.0 + TIME * scroll) * 0.5 + 0.5;
	vec3 spectrum = 0.55 + 0.45 * cos(UV.y * 16.0 - TIME * scroll + vec3(0.0, 2.09, 4.19));
	vec3 col = mix(spectrum, vec3(1.0, 0.94, 0.86), rim * 0.8 + 0.16);
	ALBEDO = mix(col, vec3(1.0, 0.65, 0.14), gilt) * (1.4 + 0.65 * pulse);
	ALPHA = fade * (0.21 + 0.1 * pulse + 0.22 * rim + 0.48 * gilt);
}
"""
## Camera-facing starburst: a soft radial glow with thin rays.
const FLASH_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.86, 0.55, 1.0);
uniform float fade = 0.0;
uniform float rays = 10.0;
uniform float twist = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float core = exp(-r * r * 16.0);
	float halo = exp(-r * r * 3.5) * 0.35;
	float ray = pow(abs(cos(a * rays * 0.5 + twist)), 40.0) * (1.0 - smoothstep(0.05, 1.0, r));
	vec3 col = mix(tint.rgb, vec3(1.0, 0.97, 0.9), core);
	ALBEDO = col * 1.6;
	ALPHA = clamp((core * 1.4 + halo + ray * 0.9) * fade, 0.0, 1.0);
}
"""
## How near a blow must pass: Nick's own girth and the width of the steel.
## A blade that is seen to fall short falls short.
const BLADE_REACH := 0.30
const ARM_REACH := 0.42
## The floor glows this long before the ring leaves the planted blade.
const RING_WAIT := 0.46
const BURST_FLASH := {"size": 0.55, "life": 0.11, "tint": Color(1.0, 0.82, 0.5)}
const FINALE_FLASH := {"size": 0.95, "life": 0.26, "tint": Color(0.9, 0.62, 1.0)}

func _ready() -> void:
	_rng.seed = 1906
	_build_render()

# --- queries --------------------------------------------------------------

func is_busy() -> bool:
	return attack != &""

## He turns with Nick through a wind-up, then the blow is thrown where it was aimed.
func facing_locked() -> bool:
	return is_move() and (_blind or rig.move_clock() >= _plant_at())


func _plant_at() -> float:
	var spec: Dictionary = Rig.MOVES[attack]
	# Telegraph scaling lengthens the draw, never the turn after the
	# feet plant. Both hands stop tracking the same real time before a cut.
	var plant := 0.32 if spec.get("reach", false) else 0.22 if spec.has("lunge") else 0.16 / maxf(1.0, _tscale)
	return float(spec.tell) - plant

## Restore the entire recovery when the second blow is no longer appropriate.
func finish_string() -> void:
	_chained = false

## The same clock drives the mask-side cue and the marks on the floor,
## including the extra time he holds a blow. He can only commit once.
func windup() -> float:
	if stage != &"telegraph" or not is_move():
		return 0.0
	return clampf(rig.move_time / (float(Rig.MOVES[attack].tell) + _hold), 0.0, 1.0)

func settling() -> bool:
	return is_move() and rig.move_clock() > float(Rig.MOVES[attack].tell) - 0.34

func is_move() -> bool:
	return Rig.MOVES.has(attack)

## True once he has begun to recover: the time to hit him.
func open() -> bool:
	return stage == &"recover"

## Where the current attack's floor hazards are centred.
func attack_origin() -> Vector3:
	return _origin

func hazard_counts() -> Dictionary:
	var orbit := 0
	for c in _cranes:
		if int(c["mode"]) == ORBIT:
			orbit += 1
	return {"cranes": _cranes.size(), "orbiting": orbit, "shockwaves": _shockwaves.size(),
		"waves": _waves.size(), "confetti": _c_pos.size(), "beams": _beams.size()}

# --- boss attacks -----------------------------------------------------------

## Options: hold (seconds the blow is kept back, to catch early rolls), tempo
## (wind-up scale) and chained (another move follows, so cut the recovery).
func begin_attack(kind: StringName, boss_phase: int, player_pos: Vector3, options := {}) -> void:
	cancel_attack()
	if rig == null or not (Rig.MOVES.has(kind) or kind in SPELLS):
		return
	attack = kind
	phase = boss_phase
	stage = &"telegraph"
	_t = 0.0
	_player = player_pos
	_origin = _flat(rig.global_position)
	_hold = maxf(0.0, float(options.get("hold", 0.0)))
	if kind == &"dash":
		# Nobody can answer this one once it is moving. He leans into it first.
		_hold = maxf(_hold, 0.24)
	_tscale = clampf(float(options.get("tempo", 1.0)), 0.4, 2.0)
	_chained = bool(options.get("chained", false))
	parried = false
	signature_beat = int(options.get("signature", 0))
	_slip = Vector3.ZERO
	_chime = bool(options.get("chime", false))
	_wake = kind == &"leap" and phase == 1 and bool(options.get("wake", false))
	_withdraw = float(options.get("withdraw", 0.0))
	_blind = bool(options.get("blind", false))
	aim_offset = options.get("lead", Vector3.ZERO)
	var phi := atan2(player_pos.z - _origin.z, player_pos.x - _origin.x)
	match kind:
		CRANES:
			rig.set_pose(&"conduct")
			_spawn_halo(6 if phase == 1 else 9)
		GUST:
			rig.set_pose(&"gather")
			_gust_fired = false
		TIDAL:
			rig.set_pose(&"raise")
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			var g0 := phi + side * deg_to_rad(_rng.randf_range(40.0, 62.0))
			_lanes_a = PackedFloat32Array([g0, g0 + TAU / 3.0, g0 + TAU * 2.0 / 3.0])
			var shift := deg_to_rad(20.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
			_lanes_b = PackedFloat32Array([g0 + shift, g0 + TAU / 3.0 + shift, g0 + TAU * 2.0 / 3.0 + shift])
			_waves_launched = 0
		_:
			_edge_was.clear()
			_struck_at = -1.0
			_landed = false
			rig.set_pose(&"idle")
			if Rig.MOVES[kind].has("slip"):
				var side := _flat(rig.global_basis.x).normalized() * signf(float(options.get("side", 1.0)))
				_slip = side * float(Rig.MOVES[kind].slip)
				if (_origin + _slip).length() > Arena.BOSS_RADIUS:
					_slip *= -1.0
			var reach := 1.0 if _blind else clampf(_flat(_player + aim_offset - _origin).length() - 2.7, 1.0, 26.0)
			rig.start_move(kind, _hold, _tscale, reach)
	attack_started.emit(kind)
	if WIND_UPS.has(kind):
		cue.emit(WIND_UPS[kind], rig.hand_position(1 if kind in [&"claw", &"snatch"] else 0))
	if signature_beat > 0:
		cue.emit(&"chime_low" if signature_beat == 2 else &"chime_high", rig.head_position())
	if _chime:
		cue.emit(&"chime_high", rig.head_position())
	if kind in SPELLS:
		cue.emit(&"telegraph", rig.head_position())

## Each family of blows draws back with its own sound.
const WIND_UPS := {&"thrust": &"wind_thrust", &"dash": &"wind_thrust", &"overhead": &"wind_heavy", &"leap": &"wind_heavy",
	&"cleave": &"wind_sweep", &"backhand": &"wind_sweep", &"spin": &"wind_sweep", &"claw": &"wind_claw",
	&"retreat": &"wind_sweep", &"flick": &"wind_sweep", &"needle": &"wind_thrust",
	&"lift": &"wind_sweep", &"kick": &"wind_claw", &"snatch": &"wind_claw",
	&"traverse": &"wind_sweep", &"false_hour": &"wind_heavy", &"stutter": &"wind_thrust", &"intercept": &"wind_thrust",
	&"reap": &"wind_sweep", &"impale": &"wind_thrust", &"wing_cut": &"wind_sweep", &"plummet": &"wind_heavy"}

func _gap() -> float:
	return _flat(_player - rig.global_position).length()

# --- his sword --------------------------------------------------------------

## One frame of a move: carry him, sweep the weapon through the air it really
## crossed, and hurt whoever stood in it.
func _step_move(delta: float) -> void:
	var spec: Dictionary = Rig.MOVES[attack]
	# Aim and distance plant together. Sidestepping or reversing after
	# that point beats the guess even during a held blow.
	if not facing_locked():
		if spec.get("reach", false) or spec.has("lunge"):
			# The spring is measured from takeoff, even when already airborne.
			rig.reach = clampf(_flat(_player + aim_offset - _origin).length() - 2.7, 1.0, 26.0)
		# A planted chop lands close enough to cover the front foot even
		# when Nick steps forward during the last part of the descent.
		var space := 3.90 if attack == &"snatch" else 3.65 if attack == &"overhead" else 2.7
		rig.tuck = lerpf(rig.tuck, clampf(space - _gap(), 0.0, 1.1), 1.0 - exp(-12.0 * delta))
	var prior := rig.move_clock()
	var moved: Dictionary = rig.step_move(delta)
	rig.rotation.y += float(moved.turn)
	if not _slip.is_zero_approx():
		var slide := smoothstep(0.16, 0.54, rig.move_clock()) - smoothstep(0.16, 0.54, prior)
		rig.position = _clamp_radius(rig.position + _slip * slide, Arena.BOSS_RADIUS)
	if _withdraw > 0.0 and stage == &"telegraph":
		var plant := _plant_at()
		var drawn := smoothstep(0.0, plant, rig.move_clock()) - smoothstep(0.0, plant, prior)
		_carry(-_withdraw * drawn)
	var stride := armor.stride() if armor and attack in [&"dash",&"thrust",&"stutter",&"impale",&"intercept"] else 1.0
	_carry(float(moved.advance)*stride)
	var at: float = rig.move_clock()
	if spec.has("turn_at") and prior < spec.turn_at and at >= spec.turn_at:
		cue.emit(&"wind_sweep" if attack == &"false_hour" else &"boot", rig.hand_position(0))
	# Tie the lower note to the animation so a stagger silences it.
	if _chime and prior < 0.36 and at >= 0.36:
		cue.emit(&"chime_low", rig.head_position())
	if stage == &"telegraph" and at >= float(spec.tell):
		_set_stage(&"active")
		attack_released.emit(attack)
		cue.emit(&"heave", rig.hand_position(0))
	elif stage == &"telegraph":
		_draw_windup(stride)
	# The first-half answer to prolonged retreat has the same violet blade
	# as a winged slam. It pulses sooner and leaves more time to jump.
	var ring := _wake or (phase >= 2 and attack in [&"leap", &"overhead", &"plummet"])
	var warning := 0.85 if _wake else 0.50
	rig.omen = smoothstep(float(spec.hit) - warning, float(spec.hit) - 0.25, at) if ring and stage != &"recover" else 0.0
	if stage == &"active":
		_sweep_weapon(spec, at, prior)
		if attack == &"":
			return # The blow ended the fight.
		if bool(spec.get("floor", false)) and not _landed and at >= float(spec.hit) - 0.05:
			_landed = true
			var tip := _flat(rig.blade_segment()[1])
			_burst_dust(tip)
			cue.emit(&"slam", tip)
			if ring and (not _wake or _struck_at < 0.0):
				_spawn_shockwave(tip, 11.0, SHOCKWAVE_DAMAGE, 0.4, RING_WAIT + (0.20 if _wake else 0.0))
		if at >= float(spec.hit):
			_set_stage(&"recover")
	elif stage == &"telegraph":
		_edge_was = weapon_segments()
	elif stage == &"recover" and at >= (minf(float(spec.chain), float(spec.end)) if _chained else float(spec.end)):
		_finish()

## A clock hand points along the committed heading. It is a direction cue,
## not a damage area. The real weapon still owns every contact. Use the same
## floor mesh as the paper waves so no extra draw or effect nodes are needed.
func _draw_windup(stride: float) -> void:
	var spec: Dictionary = Rig.MOVES[attack]
	var straight := spec.has("lunge") or spec.has("reach") or spec.has("line") or attack == &"overhead" \
			or (attack == &"false_hour" and rig.move_clock() < float(spec.turn_at))
	if not straight and not _chained:
		return
	var center := (_flat(rig.global_position) if _withdraw > 0.0 or not _slip.is_zero_approx() else _origin) + Vector3.UP * 0.075
	var forward := _flat(rig.global_basis.z).normalized()
	var side := forward.cross(Vector3.UP)
	var k := windup()
	var locked := facing_locked()
	var ink := Color(1.0, 0.24, 0.065, smoothstep(0.0, 0.18, k) * (1.0 if locked else 0.65))
	var tip := Color(1.0, 0.84, 0.46, ink.a)
	# A pair of bright hour marks announces the possibility of a second cut.
	if _chained:
		for sign_x in [-1.0, 1.0]:
			var dial := center + forward * 1.6 + side * (1.6 * float(sign_x))
			for tick in 2:
				var p := dial + side * (0.40 * tick * float(sign_x))
				_quad(p - forward * 0.60, p + side * 0.17, p + forward * 0.60, p - side * 0.17, ink, tip, tip, ink)
	if not straight:
		return
	var length := 3.4
	if spec.has("lunge") or spec.has("reach"):
		var travel := clampf(rig.reach, 3.0, 6.8) if spec.has("lunge") else rig.reach
		length = clampf(travel * stride + 2.7, 3.4, 16.0)
	var point := center + forward * length
	var shoulder := point - forward * 0.95
	var stem := center + forward * 1.3
	var width := side * (0.105 if locked else 0.055)
	_quad(stem - width, shoulder - width, shoulder + width, stem + width, ink, tip, tip, ink)
	# The pack can hide the hand in a straight-on view. Split the fletching
	# around Nick's silhouette so the direction still reads over the shoulder.
	for edge: Vector3 in [side, -side]:
		for i in (3 if length > 5.0 else 1):
			var p := point - forward * (1.36 * i)
			var h := p + edge * 0.38
			var tail := p - forward * 1.04 + edge * 1.34
			_quad(h, h - forward * 0.33, tail - forward * 0.22, tail, tip, ink, ink, tip)
	if _chime:
		# The last overhead counts down twelve hours through the held pose.
		var violet := Color(0.68, 0.39, 1.0, ink.a)
		_band(point, 1.28, 0.17, 0.0, violet, 36)
		for hour in 12:
			var angle := TAU * hour / 12.0
			var bright := tip if k * 12.0 > hour else violet
			_tri(_polar(angle, 0.94, 0.0, point), _polar(angle - 0.05, 1.47, 0.0, point),
					_polar(angle + 0.05, 1.47, 0.0, point), bright, bright, bright)

## He walks through nobody: his step ends where Nick stands.
func _carry(advance: float) -> void:
	if absf(advance) < 0.0001:
		return
	var ahead := _flat(rig.global_basis.z).normalized()
	var to := _flat(_player - rig.global_position)
	if advance > 0.0 and to.dot(ahead) > 0.0 and to.slide(ahead).length() < 1.1:
		var close := attack in [&"claw", &"snatch", &"kick"]
		advance = minf(advance, maxf(0.0, to.dot(ahead) - (1.8 if close else 2.5)))
	rig.position += ahead * advance
	rig.position = _clamp_radius(rig.position, Arena.BOSS_RADIUS)

func weapon_segments() -> Array:
	if attack == &"kick":
		return rig.boot_segment()
	if attack in [&"claw", &"snatch"]:
		return [rig.glove_position(),rig.glove_position()+rig.glove_reach()]
	return rig.blade_segment()+[rig.elbow(0)]


## Steel must actually meet steel during the short crossguard pose. A
## strike outside the guard, a heavy blow, a shot or an Ultra still lands.
func binds(hilt: Vector3, tip: Vector3) -> bool:
	if attack != &"traverse" or stage != &"telegraph" or parried:
		return false
	var at := rig.move_clock()
	if at < 0.18 or at > 0.43:
		return false
	var edge := rig.blade_segment()
	if seg_seg_distance(edge[0], edge[1], hilt, tip) > 0.23:
		return false
	var contact := Geometry3D.get_closest_points_between_segments(edge[0], edge[1], hilt, tip)
	parried = true
	_spark(contact[0], true)
	cue.emit(&"seal", contact[0])
	return true


func _sweep_weapon(spec: Dictionary, at: float, prior: float) -> void:
	var glove := bool(spec.get("glove", false))
	var boot := bool(spec.get("boot", false))
	var spinning := attack in [&"spin", &"reap"]
	var now := weapon_segments()
	var was := _edge_was if not _edge_was.is_empty() else now
	_edge_was = now
	if not hurt_player.is_valid():
		return
	if _struck_at >= 0.0:
		return
	# Clip at both animation boundaries, even if one slow frame straddles
	# release. Sample in Nick's frame so sprinting and rolling move his capsule.
	var span := maxf(0.00001,at-prior)
	var start := clampf((float(spec.tell)-prior)/span,0.0,1.0)
	var end := clampf((float(spec.hit)-prior)/span,0.0,1.0)
	var player_now := _player + Vector3.UP*_hop
	var relative := player_now-_player_was
	var travel_max := 0.0
	for j in now.size():
		travel_max = maxf(travel_max,((now[j] as Vector3)-was[j]-relative).length())
	var steps := clampi(ceili(travel_max*(end-start)/0.10),1,160)
	for i in range(steps+1):
		var k := lerpf(start,end,float(i)/steps)
		var center := _player_was.lerp(player_now,k)
		var feet := center + Vector3.UP*0.28
		var head := center + Vector3.UP*1.45
		var hilt := (was[0] as Vector3).lerp(now[0], k)
		var tip := (was[1] as Vector3).lerp(now[1], k)
		var gap := seg_seg_distance(hilt, tip, feet, head) - (0.62 if glove else 0.47 if boot else BLADE_REACH)
		if not glove and not boot:
			gap = minf(gap, seg_seg_distance((was[2] as Vector3).lerp(now[2], k), hilt, feet, head) - ARM_REACH)
		if gap > 0.0:
			if gap < ROLL_BRUSH and not spinning and rolling.is_valid() and bool(rolling.call()):
				_struck_at = at
				return
			continue
		# Thrown the way the weapon was travelling.
		var travel := _flat((now[1] as Vector3) - (was[1] as Vector3))
		if travel.length() < 0.01:
			travel = _flat(_player - rig.global_position)
		hit_origin = _flat(_player) - (travel.normalized() + _flat(_player - rig.global_position).normalized() * 0.8)
		var weakened: bool = glove and armor != null and armor.health[Armor.GLOVE] == 0
		if bool(hurt_player.call(float(spec.damage)*(0.65 if weakened else 1.0), attack)):
			_struck_at = at
			_spark(_player + Vector3(0, 1.1 + _hop, 0), true)
		else:
			if not spinning and rolling.is_valid() and bool(rolling.call()):
				# He rolled through the steel: this blow is settled. Its tail may
				# not catch him again as he comes up. Only the spin comes round.
				_struck_at = at
		return

## Stop the current attack (stagger, phase change, defeat). Hazards already
## in flight keep flying unless clear_hazards() is also called.
func cancel_attack() -> void:
	signature_beat = 0
	_blind = false
	_chained = false
	if attack == &"":
		return
	_drop_orbiting()
	if rig != null:
		rig.stop_move()
		rig.clear_hand_goals()
		rig.omen = 0.0
		rig.eye_flare = 0.0
		rig.wing_flare = 0.0
		rig.core_pulse = false
		rig.claw_charge = 0.0
	attack = &""
	stage = &""
	_t = 0.0

func clear_hazards() -> void:
	_cranes.clear()
	for wave in _shockwaves:
		(wave["node"] as MeshInstance3D).queue_free()
	_shockwaves.clear()
	_waves.clear()
	_render_cranes()

func clear_confetti() -> void:
	_c_pos.resize(0)
	_c_vel.resize(0)
	_c_life.resize(0)
	_c_size.resize(0)
	_c_spin.resize(0)
	_c_color.resize(0)
	for b in _beams:
		var node: Variant = b["node"]
		if is_instance_valid(node):
			(node as Node).queue_free()
	_beams.clear()
	for f in _flashes:
		f["life"] = 0.0
		(f["node"] as MeshInstance3D).visible = false
	_tracers.clear()
	if _muzzle_light != null:
		_muzzle_light.visible = false
	_render_confetti()

func reset_all() -> void:
	cancel_attack()
	clear_hazards()
	clear_confetti()
	_dv.resize(0)
	_dc.resize(0)
	_flush_decals()

func step(delta: float, player_pos: Vector3, player_hop: float, boss_rate := 1.0) -> void:
	# Chrono slows the hand, its warning and its hazards together. Nick's
	# bullets, impacts and other player effects retain their normal speed.
	var boss_delta := delta * boss_rate
	_time += delta
	_player_was = _player + Vector3.UP*_hop
	_player = player_pos
	_hop = player_hop
	_spark_cooldown = maxf(0.0, _spark_cooldown - delta)
	_dv.resize(0)
	_dc.resize(0)
	if attack != &"":
		_t += boss_delta
		match attack:
			CRANES:
				_step_crane_attack()
			TIDAL:
				_step_tidal()
			GUST:
				_step_gust()
			_:
				_step_move(boss_delta)
	if armor:
		armor.follow(rig,open() or rig.core_pulse,delta)
	_step_cranes(boss_delta)
	_step_shockwaves(boss_delta)
	_step_waves(boss_delta)
	_step_confetti(delta)
	_step_beams(delta)
	_step_flashes(delta)
	_step_tracers(delta)
	_render_cranes()
	_render_confetti()
	_flush_decals()

func _set_stage(next: StringName) -> void:
	stage = next
	_t = 0.0

func _finish() -> void:
	var kind := attack
	signature_beat = 0
	_blind = false
	_chained = false
	attack = &""
	stage = &""
	_t = 0.0
	if rig != null:
		rig.stop_move()
		rig.eye_flare = 0.0
		rig.wing_flare = 0.0
		rig.set_pose(&"idle")
	attack_finished.emit(kind)

# Origami Crane Spiral -------------------------------------------------------

func _spawn_halo(count: int) -> void:
	for i in count:
		_cranes.append({"mode": ORBIT, "angle": TAU * float(i) / float(count), "pos": rig.head_position(),
			"vel": Vector3.ZERO, "flap": _rng.randf() * TAU, "life": 0.0, "lift": _rng.randf_range(-0.4, 0.4)})

func _halo_center() -> Vector3:
	return rig.head_position() + Vector3(0, 1.5, 0)

func _step_crane_attack() -> void:
	var volleys := 2 if phase == 1 else 3
	var per := 3
	var interval := 0.5 if phase == 1 else 0.42
	var tele := float(TELEGRAPH[CRANES]) * _tscale
	if stage == &"telegraph":
		if _t >= tele:
			_set_stage(&"active")
			_volley = 0
			_next_volley = 0.0
			attack_released.emit(CRANES)
	elif stage == &"active":
		if _volley < volleys and _t >= _next_volley:
			_launch_volley(per)
			_volley += 1
			_next_volley += interval
		elif _volley >= volleys and _t >= _next_volley:
			_drop_orbiting()
			rig.set_pose(&"idle")
			_set_stage(&"recover")
	elif stage == &"recover":
		if _t >= 0.55:
			_finish()

func _launch_volley(count: int) -> void:
	var target := _player + Vector3(0, 1.0, 0)
	var speed := 18.0 if phase == 1 else 21.0
	var spread := deg_to_rad(13.0)
	var jitter := _rng.randf_range(-0.04, 0.04)
	var launched := 0
	for c in _cranes:
		if launched >= count:
			break
		if int(c["mode"]) != ORBIT:
			continue
		var from: Vector3 = c["pos"]
		var offset := jitter + (0.0 if count <= 1 else lerpf(-spread, spread, float(launched) / float(count - 1)))
		var dir := (target - from).normalized().rotated(Vector3.UP, offset)
		c["mode"] = FLYING
		c["vel"] = dir * speed
		c["life"] = 0.0
		launched += 1
	while launched < count:
		var from := _halo_center()
		var offset := lerpf(-spread, spread, float(launched) / float(maxi(count - 1, 1)))
		var dir := (target - from).normalized().rotated(Vector3.UP, offset)
		_cranes.append({"mode": FLYING, "angle": 0.0, "pos": from, "vel": dir * speed, "flap": 0.0, "life": 0.0, "lift": 0.0})
		launched += 1
	cue.emit(&"crane", _halo_center())

func _drop_orbiting() -> void:
	var i := 0
	while i < _cranes.size():
		if int(_cranes[i]["mode"]) == ORBIT:
			_cranes.remove_at(i)
		else:
			i += 1

func _step_cranes(delta: float) -> void:
	var center := _halo_center() if rig != null else Vector3(0, 15, 0)
	var chest := _player + Vector3(0, 1.0 + _hop, 0)
	var i := 0
	while i < _cranes.size():
		var c := _cranes[i]
		c["flap"] = float(c["flap"]) + delta * 14.0
		if int(c["mode"]) == ORBIT:
			var a := float(c["angle"]) + delta * 2.4
			c["angle"] = a
			c["pos"] = center + Vector3(cos(a) * 2.2, sin(a * 2.0) * 0.3 + float(c["lift"]), sin(a) * 2.2)
			c["vel"] = Vector3(-sin(a), 0.0, cos(a))
			i += 1
			continue
		var from: Vector3 = c["pos"]
		var vel: Vector3 = c["vel"]
		var to := from + vel * delta
		c["pos"] = to
		c["life"] = float(c["life"]) + delta
		hit_origin = from - vel.normalized() * 2.0
		if seg_point_distance(from, to, chest) < 0.95 and hurt_player.is_valid() and bool(hurt_player.call(CRANE_DAMAGE, &"crane")):
			if _cranes.is_empty():
				return # A lethal hit cleared all hazards inside the callback.
			_spark(to, false)
			_cranes.remove_at(i)
			continue
		var horizontal := Vector2(to.x, to.z).length()
		if to.y < 0.15 or horizontal > 34.0 or float(c["life"]) > 4.5:
			if to.y < 0.15 and horizontal < 27.0:
				_spark(Vector3(to.x, 0.1, to.z), false)
			_cranes.remove_at(i)
			continue
		i += 1

# Golden Palm Slam & Shockwave ---------------------------------------------------

func _spawn_shockwave(center: Vector3, speed := 12.5, damage := SHOCKWAVE_DAMAGE, start := 1.0, wait := 0.0) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader
	mat.set_shader_parameter("radius", start)
	var node := MeshInstance3D.new()
	node.mesh = _ring_mesh
	node.material_override = mat
	node.position = center
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The crest moves in the vertex shader, beyond the imported bounds.
	node.custom_aabb = AABB(Vector3(-35, 0, -35), Vector3(70, 1, 70))
	add_child(node)
	_shockwaves.append({"center": center, "r": start, "prev": start, "speed": speed, "max": 34.0, "hit": false,
		"cleared": false, "wait": wait, "warning": wait, "damage": damage, "node": node, "mat": mat})

func center_of(wave: Dictionary) -> Vector3:
	return wave["center"]

func _step_shockwaves(delta: float) -> void:
	var i := 0
	while i < _shockwaves.size():
		var w := _shockwaves[i]
		if float(w["wait"]) > 0.0:
			# The floor cracks and glows first, then the ring runs out of it.
			w["wait"] = float(w["wait"]) - delta
			# A violet circle closes on the blade, flares, and then it runs.
			var left := clampf(float(w["wait"]) / float(w["warning"]), 0.0, 1.0)
			var flare := 1.0 - smoothstep(0.0, 0.42, left)
			_band(_flat(w["center"]), lerpf(1.5, 4.4, left), 0.22 + 0.30 * flare, 0.06, Color(0.66, 0.22, 1.0, 0.55 + 0.45 * flare))
			(w["mat"] as ShaderMaterial).set_shader_parameter("fade", 1.0)
			(w["mat"] as ShaderMaterial).set_shader_parameter("radius", lerpf(1.5, float(w["r"]), left))
			if float(w["wait"]) > 0.0:
				i += 1
				continue
			w["r"] = 1.5
			cue.emit(&"shockwave", center_of(w))
		var r := float(w["r"])
		var next := r + float(w["speed"]) * delta
		w["prev"] = r
		w["r"] = next
		var center: Vector3 = w["center"]
		var d := _flat(_player).distance_to(center)
		if not bool(w["hit"]) and not bool(w["cleared"]) and d >= r - WAVE_EDGE and d <= next + WAVE_EDGE:
			if _hop >= GROUND_CLEAR:
				# Boots above the crest: a clean vault, and this ring is spent.
				w["cleared"] = true
				ground_cleared.emit(&"shockwave", _flat(_player))
			elif hurt_player.is_valid():
				hit_origin = center
				if bool(hurt_player.call(float(w["damage"]), &"shockwave")):
					w["hit"] = true
		if next > float(w["max"]):
			(w["node"] as MeshInstance3D).queue_free()
			_shockwaves.remove_at(i)
			continue
		var mat := w["mat"] as ShaderMaterial
		mat.set_shader_parameter("radius", next)
		mat.set_shader_parameter("fade", 1.0 - next / float(w["max"]))
		mat.set_shader_parameter("feet", Vector2(_player.x - center.x, _player.z - center.z))
		i += 1

# Eclipse Sweep ------------------------------------------------------------------

# Glove Swipe ----------------------------------------------------------------------

# Nick's blade -------------------------------------------------------------------

## Cut every crane in front of the blade. Returns how many fell.
func cut_cranes(at: Vector3, forward: Vector3, reach: float) -> int:
	var cut := 0
	var hit := Vector3.ZERO
	for i in range(_cranes.size() - 1, -1, -1):
		var off: Vector3 = _cranes[i]["pos"] - at
		if int(_cranes[i]["mode"]) == FLYING and off.length() < reach and off.normalized().dot(forward) > 0.2:
			hit = _cranes[i]["pos"]
			_spark(hit, true)
			_cranes.remove_at(i)
			cut += 1
	if cut:
		_reflect_cranes(hit)
	return cut

## A shot or blade must actually destroy a crane, with another airborne
## target left. Orbiting birds and unrelated hazards survive the reflection.
func _reflect_cranes(origin: Vector3) -> void:
	if not loadout or not loadout.ready("disco_ball"):
		return
	var lit := false
	for i in range(_cranes.size()-1,-1,-1):
		if _cranes[i].mode != FLYING:
			continue
		if not lit:
			lit = loadout.trigger("disco_ball")
		var point: Vector3 = _cranes[i].pos
		_tracer(origin,point,true)
		_spark(point,true)
		_cranes.remove_at(i)

## Paper torn out of the Proprietor where the blade bites.
func blade_impact(at: Vector3, along: Vector3, weight: float) -> void:
	_spark(at, true)
	for i in int(10 + 16 * weight):
		_add_confetti(at, _cone(along, 0.7) * _rng.randf_range(4.0, 11.0) + Vector3.UP * 2.0, 1.8 + weight, i)

## Scraps drawn in to the blade while a heavy gathers.
func gather_paper(at: Vector3, k: float) -> void:
	for i in 4:
		var off := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 1), _rng.randf_range(-1, 1)).normalized() * lerpf(1.5, 0.9, k)
		_add_confetti(at + off, -off * 4.5 + Vector3.UP * 1.2, 1.1, i)

# Wing Gust -------------------------------------------------------------------------

## The wings snap wide and blast a fast violet ring out from the Proprietor.
func _step_gust() -> void:
	var tele := float(TELEGRAPH[GUST]) * _tscale + _hold
	if stage == &"telegraph":
		var k := clampf(_t / tele, 0.0, 1.0)
		rig.wing_flare = k
		rig.eye_flare = k * 0.6
		var pulse := 0.5 + 0.5 * sin(_t * (5.0 if reduced_motion else 18.0))
		_band(_origin, lerpf(1.6, 3.4, k), 0.35, 0.04, Color(VIOLET.r, VIOLET.g, VIOLET.b, 0.3 + 0.4 * pulse * k))
		_band(_origin, 1.8, 0.2, 0.035, Color(1.0, 0.9, 1.0, 0.25 + 0.5 * k))
		if _t >= tele:
			_set_stage(&"active")
			_gust_fired = true
			_spawn_shockwave(_origin, 17.0, GUST_DAMAGE, 1.2, 0.31)
			attack_released.emit(GUST)
			cue.emit(&"gust", rig.head_position())
	elif stage == &"active":
		# One last heave inwards, then everything opens as the ring leaves him.
		rig.wing_flare = lerpf(1.0, -0.9, smoothstep(0.0, 0.20, _t)) if _t < 0.22 else lerpf(-0.9, 1.6, smoothstep(0.22, 0.31, _t))
		if _t >= 0.22:
			rig.set_pose(&"burst")
		if _t >= 0.50:
			rig.wing_flare = 0.0
			rig.eye_flare = 0.0
			rig.set_pose(&"idle")
			_set_stage(&"recover")
	elif stage == &"recover":
		if _t >= 0.30:
			_finish()

# Origami Tidal Rush --------------------------------------------------------------

func _step_tidal() -> void:
	var tele := float(TELEGRAPH[TIDAL]) * _tscale
	if stage == &"telegraph":
		var k := clampf(_t / tele, 0.0, 1.0)
		rig.wing_flare = k
		_gather_wave(_lanes_a, smoothstep(0.25, 1.0, k))
		if _t >= tele:
			_set_stage(&"active")
			_plant()
			_launch_wave(_lanes_a)
			attack_released.emit(TIDAL)
			cue.emit(&"tidal", rig.head_position())
	elif stage == &"active":
		if _waves_launched == 1:
			_gather_wave(_lanes_b, smoothstep(0.35, 1.15, _t))
		if _waves_launched == 1 and _t >= 0.45 and _t < 1.2:
			rig.set_pose(&"raise")
		if _waves_launched == 1 and _t >= 1.2:
			_plant()
			_launch_wave(_lanes_b)
			cue.emit(&"tidal", rig.head_position())
		# The paper runs on without him. He is spent, and stays open.
		if _waves_launched >= 2 and _t >= 1.75:
			rig.wing_flare = 0.0
			rig.set_pose(&"exhausted")
			_set_stage(&"recover")
	elif stage == &"recover" and _t >= 1.5:
		_finish()

## Each wave starts from his blade going into the floor.
func _plant() -> void:
	rig.set_pose(&"plant")
	_burst_dust(_flat(rig.global_position + rig.global_basis.z.normalized() * 1.6))
	cue.emit(&"slam", _flat(rig.global_position))

func _launch_wave(gaps: PackedFloat32Array) -> void:
	_waves.append({"r": 0.9, "prev": 0.9, "speed": 9.5, "wait": 0.31, "strength": 1.0, "gaps": gaps, "hit": false, "cleared": false,
		"offset": _rng.randf() * TAU, "center": _origin})
	_waves_launched += 1

func _step_waves(delta: float) -> void:
	var i := 0
	while i < _waves.size():
		var w := _waves[i]
		var r := float(w["r"])
		# The crest stands up where the blade went in, then it runs.
		w["wait"] = float(w["wait"]) - delta
		if float(w["wait"]) > 0.0:
			w["prev"] = r
			i += 1
			continue
		var next := r + float(w["speed"]) * delta
		w["prev"] = r
		w["r"] = next
		var center: Vector3 = w["center"]
		var rel := _flat(_player) - center
		var d := Vector2(rel.x, rel.z).length()
		var phi := atan2(rel.z, rel.x)
		if not bool(w["hit"]) and not bool(w["cleared"]) and d >= r - 0.55 and d <= next + 0.55 and not _in_gap(phi, w["gaps"]):
			if _hop >= GROUND_CLEAR:
				w["cleared"] = true
				ground_cleared.emit(&"tidal", _flat(_player))
			elif hurt_player.is_valid():
				hit_origin = center
				if bool(hurt_player.call(TIDAL_DAMAGE, &"tidal")):
					w["hit"] = true
		# Reach the far wall from anywhere the Proprietor can glide.
		if next > 41.0:
			_waves.remove_at(i)
			continue
		# After contact this crest cannot hit again. Dissolve it before
		# it crosses the camera, keeping the original recovery timing.
		if w.hit or w.cleared:
			w.strength = move_toward(w.strength, 0.0, delta / 0.30)
			if w.strength <= 0.0:
				i += 1
				continue
		# The three lanes are equally spaced. Start and end each solid arc
		# exactly at its collision edges, including the band on the floor.
		for gap: float in w["gaps"]:
			var start := gap + LANE_HALF
			var end := gap + TAU / 3.0 - LANE_HALF
			var segments := 13 if low_graphics else 25
			_band(center, next, 1.6, 0.05, Color(0.75, 0.6, 1.0, 0.28 * w.strength), segments, start, end)
			_crest_wall(center, next, start, end, segments, w.strength)
		i += 1

## The wave's standing crest: a violet curtain rising to a bright gold lip at
## GROUND_HAZARD_HEIGHT, open in the safe lanes, so its jumpable height reads.
func _crest_wall(center: Vector3, r: float, start: float, end: float, segs: int, strength: float) -> void:
	var low := Color(0.62, 0.4, 1.0, 0.34 * strength)
	var mid := Color(0.86, 0.6, 1.0, 0.16 * strength)
	var lip := Color(1.0, 0.84, 0.42, 0.85 * strength)
	var clear := Color(1.0, 0.84, 0.42, 0.0)
	var top := GROUND_HAZARD_HEIGHT
	for i in segs:
		var a0 := lerpf(start, end, float(i) / segs)
		var a1 := lerpf(start, end, float(i + 1) / segs)
		var p0 := _polar(a0, r, 0.05, center)
		var p1 := _polar(a1, r, 0.05, center)
		if Vector2(p0.x, p0.z).length() > 26.5:
			continue # the wave breaks on the arena rim
		var u0 := p0 + Vector3(0, top - 0.13, 0)
		var u1 := p1 + Vector3(0, top - 0.13, 0)
		var t0 := p0 + Vector3(0, top, 0)
		var t1 := p1 + Vector3(0, top, 0)
		_quad(p0, p1, u1, u0, low, low, mid, mid)
		_quad(u0, u1, t1, t0, lip, lip, clear, clear)

func _in_gap(phi: float, gaps: PackedFloat32Array) -> bool:
	for g in gaps:
		if absf(angle_difference(g, phi)) < LANE_HALF:
			return true
	return false

## Before it runs, the wave stands up round his feet with its gaps already in
## it. What will hurt is drawn, and only that.
func _gather_wave(gaps: PackedFloat32Array, k: float) -> void:
	if k <= 0.0:
		return
	var r := lerpf(3.6, 1.9, k)
	for gap: float in gaps:
		var start := gap + LANE_HALF
		var end := gap + TAU / 3.0 - LANE_HALF
		_band(_origin, r, 1.2, 0.05, Color(0.75, 0.6, 1.0, 0.45 * k), 16, start, end)
		_crest_wall(_origin, r, start, end, 16, k)

# --- player confetti ---------------------------------------------------------

## Keep the tracer anchored to the bell, but test the same ray that picked
## the target. A crane consumes the entire shot before it can hit the boss.
func fire_sighted(camera: Camera3D, muzzle: Vector3, target: Vector3, finale: bool, combo: int) -> bool:
	var eye := camera.global_position
	var intercept := _intercept_crane(eye, muzzle, target)
	var caught := intercept.is_finite()
	var aim := intercept if caught else target
	if finale:
		_launch_heavy(muzzle, aim)
		if not caught:
			_impact(eye, aim, HEAVY_DAMAGE, HEAVY_CORE, HEAVY_POISE, 1)
	else:
		_launch_light(muzzle, aim, combo)
		if not caught:
			_impact(eye, aim, LIGHT_DAMAGE, LIGHT_CORE, LIGHT_POISE, 0)
	return caught

## Finite sight cylinder from the muzzle plane to the first solid surface.
## Pick by depth, independent of spawn order, and leave orbiting cranes alone.
func _intercept_crane(eye: Vector3, muzzle: Vector3, target: Vector3) -> Vector3:
	var ray := eye.direction_to(target)
	var start := maxf(0.0, (muzzle - eye).dot(ray))
	var depth := eye.distance_to(target)
	var nearest := -1
	for i in _cranes.size():
		var crane := _cranes[i]
		if int(crane["mode"]) != FLYING:
			continue
		var center: Vector3 = crane["pos"]
		var offset := center - eye
		var along := offset.dot(ray)
		if along <= start or along >= depth:
			continue
		if (offset - ray * along).length_squared() <= CRANE_INTERCEPT_RADIUS * CRANE_INTERCEPT_RADIUS:
			nearest = i
			depth = along
	if nearest < 0:
		return Vector3.INF
	var at: Vector3 = _cranes[nearest]["pos"]
	_cranes.remove_at(nearest)
	_spark(at, true)
	_reflect_cranes(at)
	# Fan the torn paper out across the camera plane.
	for i in 10:
		var spoke := view_basis.x.rotated(view_basis.z, TAU * float(i) / 10.0)
		_add_confetti(at, spoke * (4.0 + float(i % 3)) + Vector3.UP, 1.6, i)
	return eye + ray * depth

func fire_light(origin: Vector3, aim: Vector3, combo := 0) -> void:
	_launch_light(origin, aim, combo)
	_impact(origin, aim, LIGHT_DAMAGE, LIGHT_CORE, LIGHT_POISE, 0)

func fire_heavy(origin: Vector3, aim: Vector3) -> void:
	_launch_heavy(origin, aim)
	_impact(origin, aim, HEAVY_DAMAGE, HEAVY_CORE, HEAVY_POISE, 1)

## Light Blast: a chunky cone of rainbow paper; one sight-line hit at `aim`.
func _launch_light(origin: Vector3, aim: Vector3, combo: int) -> void:
	var dir := _aim_dir(origin, aim)
	var spread := deg_to_rad(2.4 + 1.0 * float(combo % 3))
	for i in LIGHT_PELLETS:
		var d := dir if i == 0 else _cone(dir, spread)
		_add_confetti(origin + d * 0.12, d * LIGHT_SPEED * _rng.randf_range(0.9, 1.06), 2.6 if i % 3 == 0 else 2.0, i + combo)
	_tracer(origin, aim, false)
	_muzzle(origin, dir, false)

## Rift Tear: a braced violet-gold beam ringed with paper.
func _launch_heavy(origin: Vector3, aim: Vector3) -> void:
	var dir := _aim_dir(origin, aim)
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(dir).normalized()
	for i in HEAVY_PELLETS:
		var a := TAU * float(i) / float(HEAVY_PELLETS)
		var ring := (side * cos(a) + up * sin(a)) * 0.4
		var d := _cone(dir, deg_to_rad(3.6))
		_add_confetti(origin + ring, d * HEAVY_SPEED * _rng.randf_range(0.9, 1.1) + ring * 3.0, 2.4, i)
	_spawn_beam(origin, aim, 1.45)
	_tracer(origin, aim, true)
	_muzzle(origin, dir, true)

## The Rift Tear's vortex core gathering in the bell while Nick braces:
## the finale flash held small and growing, `k` from 0 to 1.
func charge_glow(origin: Vector3, dir: Vector3, k: float) -> void:
	if _flashes.size() < 2 or not is_inside_tree():
		return
	var f := _flashes[1]
	var pulse := 1.0 if reduced_motion else 0.8 + 0.2 * sin(_time * 46.0)
	f["pos"] = origin + dir * 0.18
	f["span"] = 1.0
	f["life"] = clampf(0.25 + 0.6 * k, 0.0, 1.0) * pulse
	f["size"] = lerpf(0.25, 0.7, k)
	(f["node"] as MeshInstance3D).visible = true
	_place_flash(f)

## Overpressure Riposte: twin beams and a golden paper storm into the kneeling
## Proprietor's core. Visual only; the arena applies the chunk damage.
func fire_riposte(origin: Vector3, aim: Vector3) -> void:
	var dir := _aim_dir(origin, aim)
	for i in RIPOSTE_PELLETS:
		var d := _cone(dir, deg_to_rad(6.0))
		_add_confetti(origin + d * 0.2, d * HEAVY_SPEED * _rng.randf_range(0.7, 1.15), 2.8, i)
	_spawn_beam(origin, aim)
	_spawn_beam(origin + Vector3(0, 0.18, 0), aim)
	_muzzle(origin, dir, true)
	_spark(aim, true)
	for i in 5:
		_spark(aim + view_basis.x.rotated(view_basis.z, TAU * float(i) / 5.0) * 1.1, true)
	if rig != null:
		rig.core_hit()

func _aim_dir(origin: Vector3, aim: Vector3) -> Vector3:
	var dir := aim - origin
	return dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD

## One hit per blast, resolved from the sight origin to the aim point:
## 0 miss, body for `base`, furnace core for `core`.
func _impact(origin: Vector3, aim: Vector3, base: float, core: float, poise: float, weight: int) -> void:
	if not boss_vulnerable:
		return
	var dir := origin.direction_to(aim)
	var end := origin + dir * 60.0
	var plate := armor.ray(origin,end) if armor else {}
	var on_cap := not plate.is_empty() and origin.distance_to(plate.point) <= origin.distance_to(aim_point(origin,dir,60.0))+0.01
	var hit := 1 if on_cap else _confetti_hit(origin,end)
	if hit == 0:
		return
	if on_cap:
		aim = plate.point
		poise = armor.strike(plate.index,weight>0)
		if armor.health[plate.index] == 0:
			cap_broken.emit(aim)
	elif hit == 2:
		poise = maxf(poise,CORE_POISE)
	if weight > 0:
		poise += rift_stagger
		if open() and loadout and loadout.trigger("shock"):
			poise += Build.SHOCK_POISE
	_spark(aim, true)
	var rings := 2 if weight == 0 else 4
	for i in rings:
		_spark(aim + view_basis.x.rotated(view_basis.z, TAU * float(i) / float(rings)) * (0.5 + 0.3 * float(weight)), true)
	# Paper loses its bite in the air. Past nine metres the gun only teases him.
	var bite := lerpf(1.0, 0.3, smoothstep(9.0, 17.0, _gap()))
	var damage := (core if hit == 2 else base) * bite
	if on_cap or hit == 2:
		damage *= 1.0 + prism_bonus
	boss_hit.emit(damage, on_cap or (hit == 2 and bite > 0.6), aim, poise if on_cap else poise * bite)

## The tonic takes: warm glints rise around him.
func heal_glow(feet: Vector3) -> void:
	for i in 6:
		_spark(feet + Vector3(0, 0.4 + 0.28 * i, 0) + Vector3(0.45, 0, 0).rotated(Vector3.UP, i * 2.4), true)

## Crisp radial glow and a spray of glints at the bell mouth.
func _muzzle(origin: Vector3, dir: Vector3, finale: bool) -> void:
	if _flashes.size() < 2 or not is_inside_tree():
		return
	var f := _flashes[1 if finale else 0]
	var spec: Dictionary = FINALE_FLASH if finale else BURST_FLASH
	# Just past the bell lip, so the flower itself never hides the glow.
	f["pos"] = origin + dir * (0.3 if finale else 0.22)
	f["life"] = float(spec["life"])
	f["span"] = float(spec["life"])
	f["size"] = float(spec["size"])
	(f["node"] as MeshInstance3D).visible = true
	_place_flash(f)
	var sparks := _muzzle_sparks[1 if finale else 0]
	sparks.global_position = origin + dir * 0.05
	sparks.direction = dir
	sparks.restart()
	if _muzzle_light != null:
		_muzzle_light.global_position = origin + dir * 0.35
		_muzzle_light.light_color = Color(0.86, 0.62, 1.0) if finale else Color(1.0, 0.78, 0.45)
		_muzzle_light_energy = 7.0 if finale else 3.2
		_muzzle_light_span = 0.16 if finale else 0.06
		_muzzle_light_life = _muzzle_light_span
		_muzzle_light.light_energy = _muzzle_light_energy
		_muzzle_light.visible = true

## A bright slug streak from the bell to the impact point: gold core, crimson
## edges, gone in a few frames.
func _tracer(origin: Vector3, aim: Vector3, heavy: bool) -> void:
	if reduced_motion and not heavy:
		return
	_tracers.append({"from": origin, "to": aim, "life": TRACER_LIFE * (1.6 if heavy else 1.0),
		"span": TRACER_LIFE * (1.6 if heavy else 1.0), "heavy": heavy})
	while _tracers.size() > 8:
		_tracers.pop_front()

func _step_tracers(delta: float) -> void:
	if _muzzle_light != null and _muzzle_light.visible:
		_muzzle_light_life -= delta
		if _muzzle_light_life <= 0.0:
			_muzzle_light.visible = false
		else:
			var k := _muzzle_light_life / maxf(_muzzle_light_span, 0.001)
			_muzzle_light.light_energy = _muzzle_light_energy * k * k
	var i := 0
	while i < _tracers.size():
		var streak := _tracers[i]
		streak["life"] = float(streak["life"]) - delta
		if float(streak["life"]) <= 0.0:
			_tracers.remove_at(i)
			continue
		var k := float(streak["life"]) / maxf(float(streak["span"]), 0.001)
		var from: Vector3 = streak["from"]
		var to: Vector3 = streak["to"]
		var heavy := bool(streak["heavy"])
		# The streak runs ahead of the bell and its tail catches up as it fades.
		var tail := from.lerp(to, (1.0 - k) * 0.7)
		var side := (to - from).cross(view_basis.z)
		if side.length() < 0.001:
			side = view_basis.x
		side = side.normalized() * ((0.07 if heavy else 0.035) * (0.5 + 0.5 * k))
		var core := Color(TRACER_GOLD, 0.95 * k)
		var edge := Color(TRACER_CRIMSON, 0.0)
		var rim := Color(TRACER_CRIMSON, 0.7 * k)
		_quad(tail - side * 2.2, to - side * 2.2, to - side, tail - side, edge, edge, rim, rim)
		_quad(tail - side, to - side, to + side, tail + side, rim, core, core, rim)
		_quad(tail + side, to + side, to + side * 2.2, tail + side * 2.2, rim, rim, edge, edge)
		i += 1

func _place_flash(f: Dictionary) -> void:
	var node := f["node"] as MeshInstance3D
	var span := maxf(float(f["span"]), 0.001)
	var k := clampf(float(f["life"]) / span, 0.0, 1.0)
	var grow := lerpf(1.25, 0.8, k)
	node.global_transform = Transform3D(view_basis.orthonormalized().scaled(Vector3.ONE * float(f["size"]) * grow), f["pos"])
	var mat := node.material_override as ShaderMaterial
	mat.set_shader_parameter("fade", k * k * (0.35 if reduced_motion else 1.0))
	mat.set_shader_parameter("twist", 0.0 if reduced_motion else _time * 3.0)

func _step_flashes(delta: float) -> void:
	for f in _flashes:
		var node := f["node"] as MeshInstance3D
		if not node.visible:
			continue
		f["life"] = float(f["life"]) - delta
		if float(f["life"]) <= 0.0:
			node.visible = false
			continue
		_place_flash(f)

func _add_confetti(pos: Vector3, vel: Vector3, size: float, index: int) -> void:
	if _c_pos.size() >= MAX_CONFETTI:
		return
	_c_pos.append(pos)
	_c_vel.append(vel)
	_c_life.append(CONFETTI_LIFE)
	_c_size.append(size)
	_c_spin.append(_rng.randf() * TAU)
	_c_color.append(GOLD if index % 3 == 0 else Meshes.FESTIVAL[index % Meshes.FESTIVAL.size()])

func _remove_confetti(i: int) -> void:
	var last := _c_pos.size() - 1
	if i != last:
		_c_pos[i] = _c_pos[last]
		_c_vel[i] = _c_vel[last]
		_c_life[i] = _c_life[last]
		_c_size[i] = _c_size[last]
		_c_spin[i] = _c_spin[last]
		_c_color[i] = _c_color[last]
	_c_pos.resize(last)
	_c_vel.resize(last)
	_c_life.resize(last)
	_c_size.resize(last)
	_c_spin.resize(last)
	_c_color.resize(last)

func _step_confetti(delta: float) -> void:
	var i := 0
	while i < _c_pos.size():
		var from := _c_pos[i]
		var vel := _c_vel[i]
		vel.y -= 2.5 * delta
		var to := from + vel * delta
		_c_vel[i] = vel
		_c_pos[i] = to
		_c_life[i] = _c_life[i] - delta
		_c_spin[i] = _c_spin[i] + delta * 9.0
		if _c_life[i] <= 0.0 or to.y < 0.02 or _confetti_hit(from, to) != 0:
			_remove_confetti(i)
			continue
		if not reduced_motion and (not low_graphics or i % 2 == 0):
			var side := vel.cross(view_basis.z).normalized() * (0.022 * _c_size[i])
			var tail := to - vel * minf(0.032, CONFETTI_LIFE - _c_life[i])
			var tint := _c_color[i]
			var clear := Color(tint, 0.0)
			_quad(tail - side, tail + side, to + side, to - side, clear, clear, tint, tint)
		i += 1

## 0 = miss, 1 = body, 2 = confetti core (critical).
func _confetti_hit(a: Vector3, b: Vector3) -> int:
	if rig == null or rig.is_shattered():
		return 0
	if seg_point_distance(a, b, rig.core_position()) < Rig.CORE_RADIUS * Rig.SIZE:
		return 2
	if seg_point_distance(a, b, rig.head_position()) < Rig.HEAD_RADIUS * Rig.SIZE:
		return 1
	var axis := rig.body_axis()
	if seg_seg_distance(a, b, axis[0], axis[1]) < Rig.BODY_RADIUS * Rig.SIZE:
		return 1
	for side in 2:
		if seg_point_distance(a, b, rig.hand_position(side)) < Rig.HAND_RADIUS * Rig.SIZE:
			return 1
	return 0

## `width` thickens the crystal across the beam (the Rift Tear uses 1.45).
func _spawn_beam(origin: Vector3, aim: Vector3, width := 1.0) -> void:
	var span := aim - origin
	var length := clampf(span.length(), 2.0, 60.0)
	var up := span.normalized() if span.length() > 0.01 else Vector3.FORWARD
	var ref := Vector3.UP if absf(up.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(up).normalized()
	var z := x.cross(up).normalized()
	var mat := ShaderMaterial.new()
	mat.shader = _beam_shader
	mat.set_shader_parameter("scroll", 4.0 if reduced_motion else 14.0)
	var node := MeshInstance3D.new()
	node.mesh = _beam_mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_transform = Transform3D(Basis(x * width, up * length, z * width), origin + up * length * 0.5)
	# Point-blank it would be a wall of light between Nick and the next blow.
	var near := 1.0 - smoothstep(4.0, 12.0, length)
	node.scale *= Vector3(lerpf(1.0, 0.35, near), 1.0, lerpf(1.0, 0.35, near))
	_beams.append({"node": node, "mat": mat, "near": near, "life": lerpf(0.6, 0.3, near), "impact": aim})

func _step_beams(delta: float) -> void:
	var i := 0
	while i < _beams.size():
		var b := _beams[i]
		var life := float(b["life"]) - delta
		b["life"] = life
		var node: Variant = b["node"]
		if life <= 0.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				(node as Node).queue_free()
			_beams.remove_at(i)
			continue
		(b["mat"] as ShaderMaterial).set_shader_parameter("fade", clampf(life / 0.6, 0.0, 1.0) * lerpf(1.0, 0.6, float(b["near"])))
		if not reduced_motion:
			var center: Vector3 = b["impact"]
			var radius := 0.25 + (0.6 - life) * 8.0
			for j in 24:
				var a := view_basis.x.rotated(view_basis.z, TAU * j / 24.0)
				var end := view_basis.x.rotated(view_basis.z, TAU * (j + 1) / 24.0)
				var col := Color.from_hsv(float(j) / 24.0, 0.68, 1.0, life * lerpf(1.5, 0.7, float(b["near"])))
				var edge := Color(col, 0.0)
				_quad(center + a * radius, center + end * radius, center + end * (radius + 0.32), center + a * (radius + 0.32), col, col, edge, edge)
		i += 1

# --- rendering ---------------------------------------------------------------

func _build_render() -> void:
	var flake := QuadMesh.new()
	flake.size = Vector2(0.15, 0.1)
	var cmm := MultiMesh.new()
	cmm.transform_format = MultiMesh.TRANSFORM_3D
	cmm.use_colors = true
	cmm.mesh = flake
	cmm.instance_count = MAX_CONFETTI
	cmm.visible_instance_count = 0
	_confetti_mm = MultiMeshInstance3D.new()
	_confetti_mm.name = "CurtainCallConfetti"
	_confetti_mm.multimesh = cmm
	_confetti_mm.material_override = Meshes.flake()
	_confetti_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_confetti_mm)
	var kmm := MultiMesh.new()
	kmm.transform_format = MultiMesh.TRANSFORM_3D
	# The Blender-sculpted crane (origami_crane.glb), black paper with a gilt
	# leading edge; its surface materials come with the mesh.
	kmm.mesh = Rig.crane_mesh()
	kmm.instance_count = MAX_CRANES
	kmm.visible_instance_count = 0
	_crane_mm = MultiMeshInstance3D.new()
	_crane_mm.name = "OrigamiCranes"
	_crane_mm.multimesh = kmm
	_crane_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crane_mm)
	var blades := BLADE_SCENE.instantiate()
	_ring_mesh = (blades.find_child("Shockwave", true, false) as MeshInstance3D).mesh
	blades.free()
	_ring_shader = Shader.new()
	_ring_shader.code = RING_SHADER
	_decal_mesh = ImmediateMesh.new()
	_decals = MeshInstance3D.new()
	_decals.name = "Telegraphs"
	_decals.mesh = _decal_mesh
	_decals.material_override = Meshes.additive()
	_decals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_decals)
	for i in 6:
		var p := CPUParticles3D.new()
		p.amount = 14
		p.one_shot = true
		p.emitting = false
		p.explosiveness = 1.0
		p.lifetime = 0.45
		p.local_coords = false
		p.spread = 180.0
		p.initial_velocity_min = 2.5
		p.initial_velocity_max = 7.0
		p.gravity = Vector3(0, -6, 0)
		p.angle_min = -180.0
		p.angle_max = 180.0
		p.angular_velocity_min = -720.0
		p.angular_velocity_max = 720.0
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.2
		p.scale_amount_curve = Meshes.fade_curve()
		var q := QuadMesh.new()
		q.size = Vector2(0.11, 0.075)
		q.material = Meshes.additive(Color(1.0, 0.97, 0.86), true)
		p.mesh = q
		p.color_initial_ramp = Meshes.festival_gradient()
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_sparks.append(p)
	_dust = CPUParticles3D.new()
	_dust.amount = 40 if low_graphics else 90
	_dust.one_shot = true
	_dust.emitting = false
	_dust.explosiveness = 0.95
	_dust.lifetime = 1.0
	_dust.local_coords = false
	_dust.direction = Vector3.UP
	_dust.spread = 80.0
	_dust.initial_velocity_min = 4.0
	_dust.initial_velocity_max = 12.0
	_dust.gravity = Vector3(0, -9, 0)
	# Round festival glints (not hard squares) that shrink as they fall, so
	# a slam beside the player never fills the view with blank tiles.
	_dust.scale_amount_min = 0.6
	_dust.scale_amount_max = 1.2
	_dust.scale_amount_curve = Meshes.fade_curve()
	_dust.color_initial_ramp = Meshes.festival_gradient()
	var dq := QuadMesh.new()
	dq.size = Vector2(0.1, 0.1)
	var dust_mat := Meshes.additive(Color(0.85, 0.85, 0.85), true)
	dust_mat.albedo_texture = Meshes.soft_dot()
	dq.material = dust_mat
	_dust.mesh = dq
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)
	var beam := BEAM_SCENE.instantiate()
	var crystal := beam as MeshInstance3D
	if crystal == null:
		crystal = beam.find_child("RiftTear", true, false) as MeshInstance3D
	_beam_mesh = crystal.mesh
	beam.free()
	_beam_shader = Shader.new()
	_beam_shader.code = BEAM_SHADER
	_build_muzzle()

func _build_muzzle() -> void:
	var shader := Shader.new()
	shader.code = FLASH_SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	for finale: bool in [false, true]:
		var spec: Dictionary = FINALE_FLASH if finale else BURST_FLASH
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("tint", spec["tint"])
		mat.set_shader_parameter("rays", 12.0 if finale else 8.0)
		var node := MeshInstance3D.new()
		node.name = "MuzzleFlash"
		node.mesh = quad
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		_flashes.append({"node": node, "life": 0.0, "span": 1.0, "size": 0.1, "pos": Vector3.ZERO})
	var glint := Meshes.additive(Color(0.9, 0.9, 0.9), true)
	glint.albedo_texture = Meshes.soft_dot()
	for finale: bool in [false, true]:
		var p := CPUParticles3D.new()
		p.name = "MuzzleSparks"
		p.amount = (14 if finale else 8) if low_graphics else (36 if finale else 20)
		p.one_shot = true
		p.emitting = false
		p.explosiveness = 1.0
		p.lifetime = 0.3 if finale else 0.18
		p.local_coords = false
		p.spread = 24.0 if finale else 14.0
		p.initial_velocity_min = 5.0
		p.initial_velocity_max = 14.0 if finale else 10.0
		p.gravity = Vector3.ZERO
		p.damping_min = 8.0
		p.damping_max = 14.0
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.2
		p.scale_amount_curve = Meshes.fade_curve()
		p.color_initial_ramp = Meshes.festival_gradient()
		var q := QuadMesh.new()
		q.size = Vector2(0.035, 0.035) if not finale else Vector2(0.05, 0.05)
		q.material = glint
		p.mesh = q
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_muzzle_sparks.append(p)
	if not low_graphics:
		_muzzle_light = OmniLight3D.new()
		_muzzle_light.name = "MuzzleLight"
		_muzzle_light.omni_range = 6.0
		_muzzle_light.omni_attenuation = 1.1
		_muzzle_light.shadow_enabled = false
		_muzzle_light.light_energy = 0.0
		_muzzle_light.visible = false
		add_child(_muzzle_light)

func _render_confetti() -> void:
	if _confetti_mm == null:
		return
	var mm := _confetti_mm.multimesh
	var n := mini(_c_pos.size(), MAX_CONFETTI)
	var facing := view_basis.z.normalized()
	for i in n:
		# Spin in the view plane and flutter about the flake's long axis so
		# each piece tumbles instead of sliding flat.
		var spun := view_basis.rotated(facing, _c_spin[i])
		var flutter := sin(_c_spin[i] * 0.7 + float(i)) * 1.1
		# Fresh flakes start small at the muzzle and reach full size a few
		# metres out, so none fills the view right in front of the camera.
		var grow := clampf(0.3 + (CONFETTI_LIFE - _c_life[i]) * 9.0, 0.3, 1.0)
		var b := spun.rotated(spun.x.normalized(), flutter).scaled(Vector3.ONE * _c_size[i] * grow)
		mm.set_instance_transform(i, Transform3D(b, _c_pos[i]))
		mm.set_instance_color(i, _c_color[i])
	mm.visible_instance_count = n

func _render_cranes() -> void:
	if _crane_mm == null:
		return
	var mm := _crane_mm.multimesh
	var n := 0
	for c in _cranes:
		if n >= MAX_CRANES:
			break
		var size := 1.25 if int(c["mode"]) == ORBIT else 1.6
		mm.set_instance_transform(n, _crane_xform(c["pos"], c["vel"], float(c["flap"]), size))
		n += 1
	# Stagger the rows within the actual damage band. Reserve space for
	# both waves, even when the outer wave reaches its maximum radius.
	var spacing := 2.1 if low_graphics else 1.28
	var rows := 1 if low_graphics else 3
	for w in _waves:
		if w.strength <= 0.0:
			continue
		var r := float(w["r"])
		var count := int(TAU * r / spacing)
		var gaps: PackedFloat32Array = w["gaps"]
		var offset := float(w["offset"])
		var center: Vector3 = w["center"]
		for row in rows:
			for k in count:
				var a := TAU * (float(k) + float(row) * 0.43) / float(count) + offset
				if _in_gap(a, gaps) or n >= MAX_CRANES:
					continue
				var phase_offset := float(k) * 7.31 + float(row) * 1.73
				var jitter := sin(phase_offset) * 0.16 + (0.5 - float(row)) * 0.39
				var bob := 0.0 if reduced_motion else absf(sin(_time * 8.0 + phase_offset)) * 0.16
				var pos := _polar(a, r + jitter, 0.29 + float(row) * 0.21 + bob, center)
				if Vector2(pos.x, pos.z).length() > 26.5:
					continue # beyond the cobbles: the wave breaks on the arena rim
				var size := (1.13 - float(row) * 0.18) * float(w.strength)
				var heading := Vector3(cos(a), 0.0, sin(a))
				mm.set_instance_transform(n, _crane_xform(pos, heading, _time * 10.0 + phase_offset, size))
				n += 1
	mm.visible_instance_count = n

func _crane_xform(pos: Vector3, dir: Vector3, flap: float, size: float) -> Transform3D:
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var up := Vector3.UP if absf(d.y) < 0.97 else Vector3.FORWARD
	var b := Basis.looking_at(d, up)
	var flap_y := 1.0 if reduced_motion else 0.78 + 0.32 * sin(flap)
	return Transform3D(b * Basis.from_scale(Vector3(size, size * flap_y, size)), pos)

func _flush_decals() -> void:
	if _decal_mesh == null:
		return
	_decal_mesh.clear_surfaces()
	if _dv.size() < 3:
		return
	_decal_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _dv.size():
		_decal_mesh.surface_set_color(_dc[i])
		_decal_mesh.surface_add_vertex(_dv[i])
	_decal_mesh.surface_end()

func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	_dv.append(a)
	_dc.append(ca)
	_dv.append(b)
	_dc.append(cb)
	_dv.append(c)
	_dc.append(cc)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	_tri(a, b, c, ca, cb, cc)
	_tri(a, c, d, ca, cc, cd)

## Soft ring on the floor: transparent edges, bright middle.
func _band(center: Vector3, r: float, width: float, y: float, color: Color, segs := 64,
		start := 0.0, end := TAU) -> void:
	var clear := Color(color.r, color.g, color.b, 0.0)
	var r0 := maxf(0.0, r - width * 0.5)
	var r1 := r + width * 0.5
	for i in segs:
		var a0 := lerpf(start, end, float(i) / segs)
		var a1 := lerpf(start, end, float(i + 1) / segs)
		var in0 := _polar(a0, r0, y, center)
		var in1 := _polar(a1, r0, y, center)
		var m0 := _polar(a0, r, y, center)
		var m1 := _polar(a1, r, y, center)
		var o0 := _polar(a0, r1, y, center)
		var o1 := _polar(a1, r1, y, center)
		_quad(in0, m0, m1, in1, clear, color, color, clear)
		_quad(m0, o0, o1, m1, color, clear, clear, color)

func _disc(center: Vector3, r: float, y: float, color: Color, segs := 40) -> void:
	var c := center + Vector3(0, y, 0)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		_tri(c, _polar(a0, r, y, center), _polar(a1, r, y, center), color, color, color)

func _spark(at: Vector3, big: bool) -> void:
	if _sparks.is_empty() or not is_inside_tree():
		return
	if _spark_cooldown > 0.0 and not big:
		return
	_spark_cooldown = 0.04
	var p := _sparks[_spark_cursor]
	_spark_cursor = (_spark_cursor + 1) % _sparks.size()
	p.global_position = at
	p.restart()

func dust(at: Vector3) -> void:
	_burst_dust(at)

func _burst_dust(at: Vector3) -> void:
	if _dust == null or not is_inside_tree():
		return
	_dust.global_position = at + Vector3(0, 0.2, 0)
	_dust.restart()

# --- math helpers -----------------------------------------------------------

func _polar(angle: float, r: float, y: float, center := Vector3.ZERO) -> Vector3:
	return Vector3(center.x + cos(angle) * r, center.y + y, center.z + sin(angle) * r)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _clamp_radius(v: Vector3, radius: float) -> Vector3:
	var flat := Vector2(v.x, v.z)
	if flat.length() > radius:
		flat = flat.normalized() * radius
	return Vector3(flat.x, v.y, flat.y)

func _cone(dir: Vector3, angle: float) -> Vector3:
	var axis := dir.cross(Vector3.UP)
	if axis.length() < 0.01:
		axis = dir.cross(Vector3.RIGHT)
	axis = axis.normalized().rotated(dir, _rng.randf() * TAU)
	return dir.rotated(axis, _rng.randf() * angle).normalized()

static func seg_point_distance(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.000001:
		return a.distance_to(p)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return (a + ab * t).distance_to(p)

## Closest distance between segments p1-q1 and p2-q2 (Ericson).
static func seg_seg_distance(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 0.000001 and e <= 0.000001:
		return r.length()
	if a <= 0.000001:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 0.000001:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denom := a * e - b * b
			s = clampf((b * f - c * e) / denom, 0.0, 1.0) if absf(denom) > 0.000001 else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return (p1 + d1 * s).distance_to(p2 + d2 * t)

## Where the crosshair ray first meets the Proprietor, or a far point.
func aim_point(origin: Vector3, dir: Vector3, far := 45.0) -> Vector3:
	var best := far
	if rig != null and not rig.is_shattered():
		var to := origin + dir * 90.0
		if armor:
			var plate := armor.ray(origin,to)
			if not plate.is_empty():
				best = minf(best,origin.distance_to(plate.point))
		var axis := rig.body_axis()
		for sphere: Array in [[rig.core_position(), Rig.CORE_RADIUS * Rig.SIZE], [rig.head_position(), Rig.HEAD_RADIUS * Rig.SIZE],
				[axis[0], Rig.BODY_RADIUS * Rig.SIZE], [axis[1], Rig.BODY_RADIUS * Rig.SIZE],
				[rig.hand_position(0), Rig.HAND_RADIUS * Rig.SIZE], [rig.hand_position(1), Rig.HAND_RADIUS * Rig.SIZE]]:
			var hit := Geometry3D.segment_intersects_sphere(origin, to, sphere[0], sphere[1])
			if hit.size() > 0:
				best = minf(best, origin.distance_to(hit[0]))
		# Enter the upright capsule at the near surface so body sparks and
		# the beam ring stay in front of the coat, even at steep angles.
		var ray := _flat(dir)
		var offset := _flat(origin - axis[0])
		var a := ray.length_squared()
		var b := offset.dot(ray)
		var disc := b * b - a * (offset.length_squared() - Rig.BODY_RADIUS * Rig.SIZE * Rig.BODY_RADIUS * Rig.SIZE)
		if a > 0.00001 and disc >= 0.0:
			var along := (-b - sqrt(disc)) / a
			var y := origin.y + dir.y * along
			if along > 0.0 and y >= axis[0].y and y <= axis[1].y:
				best = minf(best, along)
	return origin + dir * best
