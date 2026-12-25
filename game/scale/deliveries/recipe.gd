extends RefCounted
## What a hall holds back at the start and brings in later. The pieces belong
## to the hall's total from the first second: a delivery only decides when
## they reach the floor. Pure arithmetic, no nodes. The same stage and point
## must always give the same answer, because saves store only how many
## deliveries have started.
const HALLS := {
	3: preload("res://game/scale/deliveries/neon_recipe.gd"),
	4: preload("res://game/scale/deliveries/orbital_recipe.gd"),
	5: preload("res://game/scale/deliveries/aurora_recipe.gd"),
	6: preload("res://game/scale/deliveries/foundry_recipe.gd"),
	7: preload("res://game/scale/deliveries/tidal_recipe.gd"),
	8: preload("res://game/scale/deliveries/express_recipe.gd"),
}

static func of(stage: int) -> RefCounted:
	return HALLS[stage].new() if HALLS.has(stage) else null

## Deliveries in this hall.
func count() -> int:
	return 2

## Share of the column at p that waits for this delivery, 0 to 1. The shares
## of all deliveries at one point must not add up to more than 1.
func share(_wave: int, _p: Vector2) -> float:
	return 0.30

## When the paper at p lands within the delivery, 0 = first, 1 = last.
func front(_wave: int, p: Vector2) -> float:
	return clampf((p.y + 10.0) / 20.0, 0.0, 1.0)

## The delivery starts once this share of the hall's total is left lying on
## the floor.
func trigger(_wave: int) -> float:
	return 0.10
