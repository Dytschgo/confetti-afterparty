class_name BossUltraManager
extends Node3D
## Manages the 6 map-wide Boss Fight GIGA ULTRA ultimates inside the 52 m
## Proprietor arena. Deterministic step(delta) drives both visual scrubbing and
## timed multi-hit boss damage, poise break, hazard clearing, and camera shake.

signal climax_impact(id: String, accent: Color, strength: float)

const Meshes = preload("res://game/factory/boss/boss_meshes.gd")

const IMPACT_DURATION := 0.42
const IMPACT_SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 u_accent : source_color = vec4(1.0);
uniform float u_impulse = 0.0;
uniform float u_time = 0.0;
uniform float u_alpha = 1.0;
uniform bool u_reduced_motion = false;

void fragment() {
	float power = u_reduced_motion ? 0.0 : clamp(u_impulse, 0.0, 1.0);
	vec2 centered = UV * 2.0 - 1.0;
	vec2 p = centered * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float r = length(p);
	float angle = atan(p.y, p.x + 0.00001);
	// Vary streak length and taper per sector, leaving the reticle clear.
	float sector = (angle / TAU + 0.5) * 236.0;
	float seed = fract(sin(floor(sector) * 71.13) * 891.17);
	float start = 0.44 + 0.69 * seed + 0.6 * u_time;
	float reach = smoothstep(start, start + 0.49, r);
	float line = 1.0 - smoothstep(0.0, 0.03 + 0.22 * reach, abs(fract(sector) - 0.5));
	float streak = line * reach * (0.54 + 0.46 * seed);
	float ring = 1.0 - smoothstep(0.0, 0.115, abs(r - (0.28 + 3.9 * u_time)));
	vec3 scene = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	if (ring > 0.0) {
		vec2 split_uv = centered * (0.009 * ring * power);
		scene.r = textureLod(screen_tex, SCREEN_UV + split_uv, 0.0).r;
		scene.b = textureLod(screen_tex, SCREEN_UV - split_uv, 0.0).b;
	}
	float vignette = smoothstep(0.48, 1.34, length(centered));
	vec3 warm = mix(u_accent.rgb, vec3(1.0, 0.62, 0.29), 0.26);
	vec3 edge = mix(scene, warm, 0.22 * vignette);
	vec3 flare = mix(u_accent.rgb, vec3(1.0), 0.55) * (0.62 * streak + 0.13 * ring);
	COLOR = vec4(edge + flare, power * u_alpha);
}
"""

const Build = preload("res://game/campaign/boss_build.gd")
const ORDER := Build.ULTRAS

const ULTRAS := {
	"annihilator": {
		"title": "Heaven's Sevenfold Judgment",
		"short": "GIGA ANNIHILATOR",
		"script": "res://game/factory/boss/ultras/ultra_annihilator.gd",
		"sfx": "annihilator",
		"climaxes": [2.90],
		"duration": 6.8,
		"accent": Color("ff6ef7"),
		"clears_hazards_at": 2.95,
		"restore_stamina": 0.0,
		"slow_window": [],
		"hits": [
			[2.95, 55.0, 10.0, false],
			[3.55, 55.0, 10.0, false],
			[4.15, 55.0, 10.0, false],
			[4.75, 55.0, 10.0, false],
			[5.30, 180.0, 30.0, true],
		],
	},
	"solar_guillotine": {
		"title": "Twelve Suns of Babylon",
		"short": "GIGA GUILLOTINE",
		"script": "res://game/factory/boss/ultras/ultra_solar_guillotine.gd",
		"sfx": "solar_guillotine",
		"climaxes": [3.55],
		"duration": 6.8,
		"accent": Color("ff9e3b"),
		"clears_hazards_at": 3.75,
		"restore_stamina": 0.0,
		"slow_window": [],
		"hits": [
			[2.00, 45.0, 8.0, false],
			[2.45, 45.0, 8.0, false],
			[2.90, 45.0, 8.0, false],
			[3.25, 45.0, 8.0, false],
			[3.75, 260.0, 52.0, true],
		],
	},
	"chrono_singularity": {
		"title": "Zero-Hour Eclipse",
		"short": "GIGA SINGULARITY",
		"script": "res://game/factory/boss/ultras/ultra_chrono_singularity.gd",
		"sfx": "chrono_singularity",
		"climaxes": [2.02, 5.58],
		"duration": 7.0,
		"accent": Color("6ce8ff"),
		"clears_hazards_at": 2.90,
		"restore_stamina": 0.0,
		"slow_window": [2.85, 5.60],
		"hits": [
			[2.90, 60.0, 25.0, false],
			[4.10, 80.0, 20.0, false],
			[5.62, 280.0, 50.0, true],
		],
	},
	"typhoon_drones": {
		"title": "Category-6 Maelstrom",
		"short": "GIGA TYPHOON",
		"script": "res://game/factory/boss/ultras/ultra_typhoon_drones.gd",
		"sfx": "typhoon_drones",
		"climaxes": [5.52],
		"duration": 7.2,
		"accent": Color("3bf2a8"),
		"clears_hazards_at": 1.90,
		"restore_stamina": 30.0,
		"slow_window": [],
		"hits": [
			[1.90, 55.0, 8.0, false],
			[2.60, 55.0, 8.0, false],
			[3.30, 55.0, 8.0, false],
			[4.00, 55.0, 8.0, false],
			[4.70, 55.0, 8.0, false],
			[5.58, 170.0, 25.0, true],
		],
	},
	"prism_ricochet": {
		"title": "Hyper-Lattice Cage",
		"short": "GIGA RICOCHET",
		"script": "res://game/factory/boss/ultras/ultra_prism_ricochet.gd",
		"sfx": "prism_ricochet",
		"climaxes": [4.70],
		"duration": 6.8,
		"accent": Color("ff4fd8"),
		"clears_hazards_at": 4.75,
		"restore_stamina": 0.0,
		"slow_window": [],
		"hits": [
			[2.10, 48.0, 8.0, false],
			[2.60, 48.0, 8.0, false],
			[3.10, 48.0, 8.0, false],
			[3.60, 48.0, 8.0, false],
			[4.10, 48.0, 8.0, false],
			[4.75, 220.0, 35.0, true],
		],
	},
	"phantom_express": {
		"title": "Omega Transcontinental",
		"short": "GIGA EXPRESS",
		"script": "res://game/factory/boss/ultras/ultra_phantom_express.gd",
		"sfx": "phantom_express",
		"climaxes": [5.30],
		"duration": 7.2,
		"accent": Color("ffd147"),
		"clears_hazards_at": 5.38,
		"restore_stamina": 0.0,
		"slow_window": [],
		"hits": [
			[1.95, 80.0, 15.0, false],
			[2.55, 80.0, 15.0, false],
			[3.15, 80.0, 15.0, false],
			[5.38, 245.0, 50.0, true],
		],
	},
}

static var _script_cache := {}

var active := false
var active_id := ""
var elapsed := 0.0
var duration := 0.0
var active_vfx: Node3D = null
## Built once and kept: the first cast must not stop the fight.
var _pool := {}
var _paint := Meshes.FadedSurfaces.new()
var protect_floor := false
## He is winding up or swinging: nothing of the Ultra may stand in front of that.
var threat := false
## The parts that add light on top of everything behind them.
var _glare: Array[Node] = []
var _threat := 0.0
var _floor_fade := 0.0
var _geometry: Array[Node] = []
var _lights: Array[Node] = []
var _dimmed := {}
var impact_reduced_motion := false:
	set(value):
		impact_reduced_motion = value
		_sync_impact_overlay()

var _impact_overlay: ColorRect
var _climax_cursor := 0
var _climax_at := 0.0
var _hit_cursor := 0
var _effect := {}
var _hazards_cleared := false
var _stamina_granted := false


static func ids() -> Array[String]:
	return ORDER.duplicate()


## Only equipped Ultras, in socket order. A utility belt may have none.
static func loadout(belt: RefCounted) -> Array[String]:
	return Build.new(belt).ultras


static func spec(id: String) -> Dictionary:
	return ULTRAS.get(id, {})


static func _load_script(path: String) -> Script:
	if _script_cache.has(path):
		return _script_cache[path] as Script
	var loaded: Script = null
	if ResourceLoader.exists(path):
		loaded = ResourceLoader.load(path) as Script
	_script_cache[path] = loaded
	return loaded


func get_climax_impulse() -> float:
	if not active or _climax_cursor == 0:
		return 0.0
	return 1.0 - smoothstep(0.0, IMPACT_DURATION, elapsed - _climax_at)


func build_impact_overlay(parent: Node) -> ColorRect:
	if is_instance_valid(_impact_overlay):
		return _impact_overlay
	var shader := Shader.new()
	shader.code = IMPACT_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_impact_overlay = ColorRect.new()
	_impact_overlay.name = "ClimaxImpact"
	_impact_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impact_overlay.material = mat
	_impact_overlay.hide()
	parent.add_child(_impact_overlay)
	_impact_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sync_impact_overlay()
	return _impact_overlay


func _sync_impact_overlay() -> void:
	if not is_instance_valid(_impact_overlay):
		return
	# During the duel the screen flash is a blink at the edge, not a curtain.
	var impulse := (0.0 if impact_reduced_motion else get_climax_impulse()) * lerpf(1.0, lerpf(0.3, 0.08, _threat), _floor_fade)
	if impulse <= 0.0 and not _impact_overlay.visible:
		return
	var mat := _impact_overlay.material as ShaderMaterial
	mat.set_shader_parameter(&"u_impulse", impulse)
	mat.set_shader_parameter(&"u_reduced_motion", impact_reduced_motion)
	_impact_overlay.visible = impulse > 0.0
	if _impact_overlay.visible:
		mat.set_shader_parameter(&"u_accent", ULTRAS[active_id]["accent"])
		mat.set_shader_parameter(&"u_time", maxf(0.0, elapsed - _climax_at))


## Builds the effect of an Ultra ahead of its first cast.
func prepared(id: String) -> bool:
	return _pool.has(id) and is_instance_valid(_pool[id])

func prepare(id: String, reduced_motion := false) -> bool:
	if prepared(id):
		return true
	var vfx_script := _load_script(str(spec(id).get("script", "")))
	var spawned = vfx_script.call("spawn", self, Vector3.ZERO, Vector3.ZERO, reduced_motion) if vfx_script else null
	if not spawned is Node3D:
		return false
	spawned.set("auto_free", false)
	spawned.set_process(false)
	spawned.hide()
	_paint.prepare(spawned)
	_pool[id] = spawned
	return true


## Shows everything built so far at one point of its run, wherever the camera
## looks, so that it is drawn once behind the loading card. Below 0 puts it away.
func rehearse(share: float, fade := 0.0, only := "") -> void:
	# The impact overlay stays hidden. Draw its zero-impulse shader on
	# one pixel of the world canvas so the first impact doesn't compile it.
	if share >= 0.0 and fade == 0.0 and _impact_overlay and DisplayServer.get_name() != "headless":
		var sample := ColorRect.new()
		sample.size = Vector2.ONE
		sample.material = _impact_overlay.material
		sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(sample)
		RenderingServer.frame_post_draw.connect(sample.queue_free, CONNECT_ONE_SHOT)
	for id: String in _pool:
		if not only.is_empty() and only != id:
			continue
		var vfx: Node3D = _pool[id]
		vfx.call("step_visual", maxf(0.0, share) * float(spec(id).duration))
		vfx.visible = share >= 0.0
		for part: GeometryInstance3D in vfx.find_children("*", "GeometryInstance3D", true, false):
			part.transparency = maxf(0.0, fade)
			_paint.update(part)
			if share < 0.0:
				part.extra_cull_margin = part.get_meta(&"margin", 0.0)
			elif not part.has_meta(&"margin"):
				part.set_meta(&"margin", part.extra_cull_margin)
				part.extra_cull_margin = 400.0


func launch(id: String, boss_pos: Vector3, arena_center: Vector3 = Vector3.ZERO,
		reduced_motion := false, effect := {}) -> bool:
	var cfg: Dictionary = ULTRAS.get(id, {})
	if cfg.is_empty():
		return false
	cancel()
	_effect = effect
	impact_reduced_motion = reduced_motion
	if prepare(id, reduced_motion):
		active_vfx = _pool[id]
		if active_vfx:
			# Scale around the impact point, even at the perimeter of the arena.
			var tier := int(effect.get("tier", 6))
			var span := 0.76 if tier <= 2 else 0.89 if tier <= 4 else 1.0
			active_vfx.scale = Vector3.ONE * span
			active_vfx.call("setup", boss_pos, arena_center, reduced_motion)
			active_vfx.global_position += (boss_pos - arena_center) * (1.0 - span)
			active_vfx.get("_impact").fit(tier, effect.get("mastered", false))
			active_vfx.show()
			_geometry = active_vfx.find_children("*", "GeometryInstance3D", true, false)
			_lights = active_vfx.find_children("*", "Light3D", true, false)
			_glare = _geometry.filter(_adds_light)
	active = true
	active_id = id
	elapsed = 0.0
	duration = float(cfg.get("duration", 6.8))
	_hit_cursor = 0
	_hazards_cleared = false
	_stamina_granted = false
	return true


func step(delta: float) -> Dictionary:
	var out := {
		"hits": [],
		"clear_hazards": false,
		"slow_boss": false,
		"shake": 0.0,
		"finished": false,
		"restore_stamina": 0.0,
	}
	if not active:
		return out
	elapsed += maxf(0.0, delta)
	var cfg: Dictionary = ULTRAS.get(active_id, {})
	if active_vfx != null and is_instance_valid(active_vfx):
		if active_vfx.has_method("step_visual"):
			active_vfx.call("step_visual", minf(elapsed, duration))
		_fade_foreground(delta)
		if active_vfx.has_method("camera_shake_intensity"):
			out["shake"] = float(active_vfx.call("camera_shake_intensity"))
	var hits: Array = cfg.get("hits", [])
	while _hit_cursor < hits.size() and elapsed >= float(hits[_hit_cursor][0]):
		var hit: Array = hits[_hit_cursor]
		if not _effect.is_empty():
			# Never modify the authored hits, shared across casts and retries.
			hit = hit.duplicate()
			hit[1] *= _effect.power * 0.01
			hit[2] = 0.0
			match active_id:
				"annihilator":
					hit[2] = float(_effect.stagger) / hits.size()
				"phantom_express":
					hit[1] *= 1.0 + 0.01 * _effect.per_hit * _hit_cursor
					if _hit_cursor >= hits.size() - _effect.clears:
						out["clear_hazards"] = true
				"typhoon_drones":
					out["restore_stamina"] += float(_effect.restore) / hits.size()
		out["hits"].append(hit)
		_hit_cursor += 1
	var clear_at := float(cfg.get("clears_hazards_at", -1.0))
	if not _hazards_cleared and clear_at >= 0.0 and elapsed >= clear_at:
		_hazards_cleared = true
		out["clear_hazards"] = true
	var restore_s := float(cfg.get("restore_stamina", 0.0))
	if _effect.is_empty() and not _stamina_granted and restore_s > 0.0 and elapsed >= 1.5:
		_stamina_granted = true
		out["restore_stamina"] = restore_s
	var slow: Array = cfg.get("slow_window", [])
	if slow.size() == 2:
		var start: float = float(slow[1]) - _effect.slow * Build.RATE if _effect.has("slow") else float(slow[0])
		out["slow_boss"] = elapsed >= start and elapsed <= float(slow[1])
	# Use the replay clock so a long frame emits every crossing, in order,
	# without delaying the decay or changing the combat hit schedule.
	var climaxes: Array = cfg["climaxes"]
	while _climax_cursor < climaxes.size() and elapsed + 0.000001 >= float(climaxes[_climax_cursor]):
		_climax_at = float(climaxes[_climax_cursor])
		_climax_cursor += 1
		climax_impact.emit(active_id, cfg["accent"], 1.0)
	_sync_impact_overlay()
	if elapsed >= duration:
		out["finished"] = true
		cancel()
	return out


## Use the closest point on each effect's bounds. A seal, chain or beam can
## cross the floor in front of Nick even when its origin is far overhead.
func _fade_foreground(delta: float) -> void:
	if not protect_floor and _floor_fade <= 0.0 and _dimmed.is_empty():
		return
	_floor_fade = move_toward(_floor_fade, float(protect_floor), delta / (0.14 if protect_floor else 0.35))
	_threat = move_toward(_threat, float(threat), delta / (0.10 if threat else 0.40))
	_dim_lights()
	if "hush" in active_vfx:
		active_vfx.set("hush", lerpf(1.0, lerpf(0.30, 0.12, _threat), _floor_fade))
	var lens := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not lens:
		return
	var eye := lens.global_position
	var near := lerpf(0.95, 0.99, _threat) * smoothstep(0.0, 1.0, _floor_fade)
	var far := lerpf(0.30, 0.82, _threat) * _floor_fade
	for part: GeometryInstance3D in _geometry:
		if not is_instance_valid(part):
			continue
		var bounds := part.global_transform * part.get_aabb()
		var distance := eye.distance_to(eye.clamp(bounds.position, bounds.end))
		part.transparency = lerpf(near, far, smoothstep(14.0, 26.0, distance))
		_paint.update(part)
		part.set_instance_shader_parameter(&"seen", maxf(1.0 - part.transparency, lerpf(0.14, 0.07, _threat)))
		if part in _glare:
			# Additive light shines through any fade: between the two of them it
			# may only flash, and never while he attacks.
			RenderingServer.instance_set_visible(part.get_instance(), part.is_visible_in_tree() and not (part.transparency > 0.6 and (_threat > 0.6 or elapsed - _climax_at > 0.16)))


static func _adds_light(node: Node) -> bool:
	var part := node as GeometryInstance3D
	var mat := part.material_override
	if mat == null and part is MeshInstance3D and (part as MeshInstance3D).mesh != null and (part as MeshInstance3D).mesh.get_surface_count() > 0:
		mat = (part as MeshInstance3D).get_active_material(0)
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
		return "blend_add" in (mat as ShaderMaterial).shader.code
	return mat is BaseMaterial3D and (mat as BaseMaterial3D).blend_mode == BaseMaterial3D.BLEND_MODE_ADD


## An Ultra may light the hall, not bleach the floor the two of them fight on.
func _dim_lights() -> void:
	for node: Node in _lights:
		var light := node as Light3D
		if not is_instance_valid(light):
			continue
		var was: Array = _dimmed.get(light, [])
		var full := light.light_energy if was.is_empty() or not is_equal_approx(light.light_energy, was[1]) else float(was[0])
		light.light_energy = full * lerpf(1.0, lerpf(0.25, 0.08, _threat), _floor_fade)
		_dimmed[light] = [full, light.light_energy]


## Freeze at the winning hit, then dissolve it into the sunrise. Do not
## advance to another damage beat or flash a later climax over the menu.
func fade_out(progress: float) -> void:
	if not active:
		return
	if progress >= 1.0:
		cancel()
		return
	if is_instance_valid(_impact_overlay):
		_impact_overlay.hide()
	for part: GeometryInstance3D in _geometry:
		if is_instance_valid(part):
			part.transparency = maxf(part.transparency, progress)


func cancel() -> void:
	# Back to how it was built, for the next cast.
	for light: Node in _dimmed:
		if is_instance_valid(light):
			light.light_energy = _dimmed[light][0]
	for part: Node in _geometry:
		if is_instance_valid(part):
			part.transparency = 0.0
			_paint.update(part)
			part.set_instance_shader_parameter(&"seen", 1.0)
			# step_visual can already have hidden the root. Forcing its children
			# on here would leave them drawing until this Ultra was cast again.
			RenderingServer.instance_set_visible(part.get_instance(), false)
	_geometry.clear()
	_glare.clear()
	_lights.clear()
	_dimmed.clear()
	_floor_fade = 0.0
	_threat = 0.0
	threat = false
	protect_floor = false
	if active_vfx != null and is_instance_valid(active_vfx):
		if "hush" in active_vfx:
			active_vfx.set("hush", 1.0)
		active_vfx.hide()
	active_vfx = null
	_effect = {}
	active = false
	active_id = ""
	elapsed = 0.0
	duration = 0.0
	_climax_cursor = 0
	_climax_at = 0.0
	_sync_impact_overlay()
	_hit_cursor = 0
	_hazards_cleared = false
	_stamina_granted = false
