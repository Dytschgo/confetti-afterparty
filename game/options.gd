extends RefCounted
## Every setting the player can change that is not owned by one room: its
## default, its allowed range and how it reaches the window, the camera and the
## sound buses. All four hosts (hotel, halls, Works, boss) call `apply` once and
## `change` on each edit, so a setting works the same way everywhere.
const Controls = preload("res://game/controls.gd")
const Look = preload("res://game/look_motion.gd")
const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const DEFAULTS := {
	"volume": 0.75, "music_gain": 1.0, "effects_gain": 1.0, "voice_gain": 1.0,
	"narrator_gain": 1.5, "cleaner_gain": 1.2, "subtitles": true,
	"window": "window", "render_scale": 1.0, "fov": 77.0, "vsync": true, "max_fps": 0, "text_size": 1.0,
	"low_graphics": false, "reduce_motion": false, "sensitivity": 1.0,
	"stick_speed": 1.0, "invert_y": false, "keys": {}, "learned": [],
}
const RANGES := {
	"music_gain": Vector2(0, 1), "effects_gain": Vector2(0, 1), "voice_gain": Vector2(0, 1),
	"render_scale": Vector2(0.5, 1), "fov": Vector2(65, 100), "stick_speed": Vector2(0.25, 2), "text_size": Vector2(1, 1.3),
}
## The rooms set these themselves. A damaged save must not leave them unusable.
const LEVELS := {
	"volume": Vector2(0, 1), "narrator_gain": Vector2(0, 2), "cleaner_gain": Vector2(0, 2), "sensitivity": Vector2(0.25, 2),
}
const WINDOWS := {
	"window": DisplayServer.WINDOW_MODE_WINDOWED,
	"borderless": DisplayServer.WINDOW_MODE_FULLSCREEN,
	"fullscreen": DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
}
const FRAME_LIMITS := [0, 30, 60, 90, 120, 144, 165, 240]
## The mix gives each kind of sound its own bus; every player already uses one.
const BUSES := {
	"music_gain": [&"Music"], "effects_gain": [&"World", &"UI", &"Ambience"], "voice_gain": [&"Voice"],
}
const EYES := &"player_eye"
const BASE_FOV := 77.0

## The player's field of view. Cameras add their own short kicks to it.
static var fov := BASE_FOV
## Benchmarks and recordings keep their own window and pacing.
static var hold_display := false
static var _limit := 0
static var reduced := false
## How much larger the player wants goals, prompts, messages and captions.
static var text := 1.0


static func handles(id: String) -> bool:
	return id in ["window", "vsync", "max_fps", "keys", "invert_y"] or RANGES.has(id)


## A saved value of the wrong type or outside its range becomes a valid one.
static func clean(id: String, value: Variant) -> Variant:
	var fallback: Variant = DEFAULTS[id]
	match id:
		"window":
			return value if value is String and WINDOWS.has(value) else fallback
		"max_fps":
			return int(value) if (value is int or value is float) and int(value) in FRAME_LIMITS else fallback
		"keys":
			return Controls.clean(value)
		"learned":
			return value.filter(func(name: Variant) -> bool: return name is String) if value is Array else []
	if fallback is bool:
		return value if value is bool else fallback
	if not (value is float or value is int) or not is_finite(value):
		return fallback
	var span: Vector2 = RANGES.get(id, LEVELS.get(id, Vector2(-INF, INF)))
	return clampf(value, span.x, span.y)


static func read(settings: Dictionary, id: String) -> Variant:
	return clean(id, settings.get(id, DEFAULTS[id]))


## A first-use hint stays away for good once the player has done what it says.
static func learned(settings: Dictionary, hint: String) -> bool:
	return hint in read(settings, "learned")


## True the first time, so that the caller can save.
static func learn(settings: Dictionary, hint: String) -> bool:
	if learned(settings, hint):
		return false
	settings["learned"] = read(settings, "learned") + [hint]
	return true


static func apply(tree: SceneTree, settings: Dictionary) -> void:
	Controls.mouse_scale = read(settings, "sensitivity")
	reduced = read(settings, "reduce_motion")
	for id: String in DEFAULTS:
		if handles(id):
			_put(tree, id, read(settings, id))


## Stores one edit and makes it visible or audible at once.
static func change(tree: SceneTree, settings: Dictionary, id: String, value: Variant) -> void:
	settings[id] = clean(id, value)
	if id == "reduce_motion":
		reduced = settings[id]
	if id == "sensitivity":
		Controls.mouse_scale = settings[id]
	if id == "low_graphics":
		_soften(tree.root, settings[id])
	if handles(id):
		_put(tree, id, settings[id])


## Smooth edges and the light effects cost the most, so they change at once.
## Models and paper follow when the next room is built.
static func _soften(window: Window, low: bool) -> void:
	window.msaa_3d = Viewport.MSAA_2X if low else Viewport.MSAA_4X
	var world := window.find_world_3d()
	if world and world.environment:
		Vfx.set_venue_quality(world.environment, low)


## Gives a label its own size again, made larger as the player asked.
static func sized(label: Label) -> void:
	label.remove_theme_font_size_override("font_size")
	if text > 1.0:
		label.add_theme_font_size_override("font_size", roundi(label.get_theme_font_size("font_size") * text))


## Marks the camera the player looks through in a room.
static func eye(camera: Camera3D) -> void:
	camera.add_to_group(EYES)
	camera.fov = fov


static func _put(tree: SceneTree, id: String, value: Variant) -> void:
	if BUSES.has(id):
		for bus: StringName in BUSES[id]:
			var index := AudioServer.get_bus_index(bus)
			if index >= 0:
				AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.0001, value)))
				AudioServer.set_bus_mute(index, value <= 0.0)
		return
	match id:
		"keys":
			Controls.use(value)
			return
		"invert_y":
			Look.invert_y = value
			return
		"stick_speed":
			Controls.stick_speed = value
			return
		"text_size":
			text = value
			tree.call_group(Controls.PROMPTS, "controls_changed")
			return
		"fov":
			fov = value
			tree.set_group(EYES, "fov", fov)
			return
		"render_scale":
			tree.root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if value < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
			tree.root.scaling_3d_scale = value
			return
	if hold_display or DisplayServer.get_name() == "headless":
		return
	match id:
		"window":
			var mode: DisplayServer.WindowMode = WINDOWS[value]
			var now := DisplayServer.window_get_mode()
			# A maximised window is still a window.
			if now != mode and not (value == "window" and now in [DisplayServer.WINDOW_MODE_MAXIMIZED, DisplayServer.WINDOW_MODE_MINIMIZED]):
				DisplayServer.window_set_mode(mode)
		"vsync":
			var target := DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED
			if DisplayServer.window_get_vsync_mode() != target:
				DisplayServer.window_set_vsync_mode(target)
		"max_fps":
			# Leave a limit alone that somebody else set, unless the player changes it.
			if value != _limit:
				_limit = value
				Engine.max_fps = value
