class_name BoostFxOverlay
extends Control
## Both floor cameras share one response. The manager owns the timed envelope.
const Manager = preload("res://game/campaign/boost_manager.gd")
const Options = preload("res://game/options.gd")
const BASE_FOV := Options.BASE_FOV
const BURST_SECONDS := 0.45
const GOLD := Color("ffe177")
const OPAL := Color("b9fff4")
const STREAKS := 52

var strength := 0.0
var active_tag := &""
var _motion := 0.0
var _phase := 0.0
var _quiet := false
var _burst_left := 0.0
var _burst_color := GOLD
var _kick := 0.0


func _init() -> void:
	name = "BoostFxOverlay"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()


static func color_for(tag: StringName) -> Color:
	match tag:
		&"speed": return Color("ffab35")
		&"reach": return Color("71e7a2")
		&"power": return Color("39f4ce")
		&"venue": return Color("49deff")
		_: return GOLD


# Use the granted color, including overrides, even if a stronger boost
# already owns the persistent edge glow.
func burst_for(boosts: Manager, id: StringName) -> void:
	for entry in boosts.active_list():
		if entry.id == id:
			trigger_burst(entry.color)
			return


func trigger_burst(color: Color) -> void:
	_burst_color = color
	_burst_left = BURST_SECONDS


func update_room(delta: float, boosts: Manager, camera: Camera3D, playing: bool,
		moving_ratio: float, reduced_motion: bool) -> void:
	var active := playing and boosts.is_boosted()
	if not active:
		_burst_left = 0.0
	update_fx(delta, boosts.boost_intensity() if active else 0.0,
			boosts.primary_vfx_tag() if active else &"", moving_ratio, reduced_motion)
	# Keep damping with the HUD hidden. Never integrate from a rounded FOV.
	var target := 0.0
	if not _quiet and _motion > 0.0:
		target = 5.5 * strength * (0.35 + 0.65 * _motion)
	if target == 0.0 and _kick == 0.0:
		return
	_kick = lerpf(_kick, target, 1.0 - exp(-9.0 * delta))
	if target == 0.0 and _kick < 0.001:
		_kick = 0.0
	camera.fov = Options.fov + _kick


func update_fx(delta: float, intensity: float, tag: StringName,
		moving_ratio: float, reduced_motion: bool) -> void:
	var unchanged := _quiet and reduced_motion and active_tag == tag and strength == intensity
	strength = clampf(intensity, 0.0, 1.0)
	active_tag = tag
	_motion = clampf(moving_ratio, 0.0, 1.0)
	_quiet = reduced_motion
	_burst_left = 0.0 if _quiet else maxf(0.0, _burst_left - delta)
	visible = strength > 0.0 or _burst_left > 0.0
	if not visible or unchanged:
		return
	if not _quiet:
		_phase = fposmod(_phase + delta * (0.55 + 1.4 * _motion), 1.0)
	queue_redraw()


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var ink := color_for(active_tag)
	var trim := ink.lightened(0.4)
	if active_tag == &"all":
		trim = OPAL
	elif active_tag == &"venue":
		trim = GOLD
	var unit := minf(size.x, size.y)
	var center := size * 0.5
	var pulse := 1.0 if _quiet else 0.92 + 0.08 * sin(TAU * _phase)
	var glow := Color(ink, strength * pulse * (0.18 if _quiet else 0.32))
	var clear := Color(ink, 0.0)
	for direction: Vector2 in [Vector2.ONE, Vector2(-1, 1), -Vector2.ONE, Vector2(1, -1)]:
		var corner := center - center * direction
		var x := Vector2.RIGHT * direction.x
		var y := Vector2.DOWN * direction.y
		draw_polygon(PackedVector2Array([corner, corner + x * unit * 0.36, corner + y * unit * 0.36]),
				PackedColorArray([glow, clear, clear]))
		if _quiet:
			continue
		# One soft band per edge. The two-tone bevels sit above the wash.
		var along := x * size.x if direction.x == direction.y else y * size.y
		var inward := (y if direction.x == direction.y else x) * unit * 0.085
		var rim := Color(ink, strength * pulse * 0.13)
		draw_polygon(PackedVector2Array([corner, corner + along, corner + along + inward, corner + inward]),
				PackedColorArray([rim, rim, clear, clear]))
		for rail in 2:
			var inset := corner + direction * unit * (0.009 + rail * 0.006)
			var span := unit * (0.105 - rail * 0.044)
			var bevel := unit * 0.024
			draw_polyline(PackedVector2Array([inset + x * span, inset + x * bevel,
					inset + y * bevel, inset + y * span]), Color(trim, strength * 0.56), 1.4, true)
	if _quiet:
		return
	# Project onto the rectangle, so even ultrawide corners get streaks.
	# At 0.64 of a half-extent the tail is exactly 18% in from the edge.
	for i in STREAKS:
		var ray := Vector2.from_angle(TAU * (i + 0.32 * sin(i * 7.7)) / STREAKS)
		var edge := center * ray / maxf(absf(ray.x), absf(ray.y))
		var t := fposmod(_phase + i * 0.618034, 1.0)
		var tail := 0.64 + 0.36 * t
		var head := minf(1.0, tail + (0.045 + 0.05 * _motion) * (1.0 + 0.38 * sin(i * 4.3)))
		var alpha := strength * pulse * sin(PI * t) * (0.30 + 0.38 * _motion)
		draw_line(center + edge * tail, center + edge * head,
				Color(trim if i % 4 == 0 else ink, alpha), 2.0 if i % 3 == 0 else 1.0, true)
	if _burst_left > 0.0:
		var fade := pow(_burst_left / BURST_SECONDS, 2.0)
		var radius := unit * (0.10 + 0.57 * (1.0 - fade))
		draw_arc(center, radius, 0.0, TAU, 96, Color(_burst_color, 0.13 * fade), unit * 0.022, true)
		draw_arc(center, radius, 0.0, TAU, 96, Color(_burst_color, 0.74 * fade), 2.0, true)
