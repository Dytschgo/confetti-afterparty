extends RefCounted
## Shared rules state for the three optional Tidal Observatory activities.
## Pure simulation: no nodes, no disk, no host state. Each site script extends
## this and overrides reset(), step(), press() and release().

enum Site { WHALES, PEARL, WRECK }

const NAMES: Array[String] = ["Whale Gallery", "Pearl Current", "The Sunken Grand"]
const MAX_STEP := 1.0 / 30.0

var site := 0
var reduced := false
var won := false
var failed := false
var score := 0
var goal := 3
## Short status line shown by the HUD for a bounded time.
var feedback := ""
var feedback_left := 0.0
## Increments on every small tactile event (snap, bounce, pickup) for note(1).
var pulse := 0
## Bounded celebration/flash timers the views may read.
var flash := 0.0


func _init(which: int, quiet: bool) -> void:
	site = which
	reduced = quiet
	reset()


func reset() -> void:
	won = false
	failed = false
	score = 0
	feedback = ""
	feedback_left = 0.0
	flash = 0.0


## axis: held WASD/arrows; twist: held Q (-1) / E (+1), a keyboard fallback;
## hold: Space or the left mouse button held. The Whale Gallery's scroll-wheel
## zoom and mouse aim arrive between steps through zoom_step() and aim().
func advance(delta: float, axis: Vector2, twist: float, hold: bool) -> void:
	var left := clampf(delta, 0.0, 0.25)
	feedback_left = maxf(0.0, feedback_left - left)
	flash = maxf(0.0, flash - left)
	if won or failed:
		idle(left)
		return
	while left > 0.0:
		var dt := minf(left, MAX_STEP)
		step(dt, axis, twist, hold)
		left -= dt
		if won or failed:
			break


## Overridden: one bounded simulation slice.
func step(_dt: float, _axis: Vector2, _twist: float, _hold: bool) -> void:
	pass


## Overridden: decorative motion that may continue after win or fail.
func idle(_dt: float) -> void:
	pass


## Space or left click pressed (edge).
func press() -> void:
	pass


## Space or left click released (edge).
func release() -> void:
	pass


func say(text: String, seconds := 2.4) -> void:
	feedback = text
	feedback_left = seconds


func tick() -> void:
	pulse += 1


## Progress 0..1 for the HUD bar.
func progress() -> float:
	return 1.0 if won else clampf(float(score) / float(maxi(1, goal)), 0.0, 1.0)
