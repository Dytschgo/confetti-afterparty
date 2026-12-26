extends Node3D
## What the player sees and hears of a delivery. The base version is a plain
## shower of paper. Each hall extends it with its own machine or weather.
const Card = preload("res://ui/room_card.gd")
const HALLS := {
	3: preload("res://game/scale/deliveries/neon_show.gd"),
	4: preload("res://game/scale/deliveries/orbital_show.gd"),
	5: preload("res://game/scale/deliveries/aurora_show.gd"),
	6: preload("res://game/scale/deliveries/foundry_show.gd"),
	7: preload("res://game/scale/deliveries/tidal_show.gd"),
	8: preload("res://game/scale/deliveries/express_show.gd"),
}
var host: Node3D
var low := false
var calm := false

static func of(stage: int) -> Node3D:
	return HALLS[stage].new() if HALLS.has(stage) else null

## Called once when the room is built. started = deliveries already done.
func setup(tour_host: Node3D, low_graphics: bool, reduced_motion: bool, _started: int) -> void:
	host = tour_host
	low = low_graphics
	calm = reduced_motion

## False while the last delivery still has something to show or to pay.
func ready_for(_wave: int) -> bool:
	return true

## Seconds from the first to the last landing.
func seconds(_wave: int) -> float:
	return 5.0

## Seconds of warning before the first paper lands.
func warning(_wave: int) -> float:
	return 1.5

## Shown when the delivery is announced. Say what is coming and from where.
func line(_wave: int) -> String:
	return "Another load is coming in"

func begin(_wave: int) -> void:
	pass

## t runs 0 to 1 over seconds(), after the warning. It is below 0 during it.
func advance(_wave: int, _t: float, _delta: float) -> void:
	pass

func finish(_wave: int) -> void:
	pass
