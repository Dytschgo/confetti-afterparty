extends RefCounted
## Survey in Valley local metres. The Blender exporter reads these same control points.
const SITES := [Vector3(-48, 0, -16), Vector3(-16, 0, -26), Vector3(16, 0, -16), Vector3(48, 9, -71)]
const BRIDGES := [-44.0, 0.0, 44.0]
const ROAD_HALF := 3.3
const GATE_Z := 9.0
const OUTFALL_Z := 15.0
const CANAL_HALF := 1.8
const RIVER_HALF := 3.6
const ARCADE_Z := 4.0
const BAY := 16.0
const SQUARE := Vector3(0, 0, 13)
const SERVICE := Vector3(-8, 0, 10)
## Help for the fight, on the other side of the detonator from the Service.
const STAND := Vector3(8, 0, 10)
## The player comes in at the south end of the avenue. The collector waits beside it.
const ARRIVAL := Vector3(0, 0, 47)
const PARKING := Vector3(-6.4, 0, 45.4)
const RAMP_FOOT := -36.0
const RAMP_HEAD := -54.0
## Where a player can walk, as wide as the paving. Neighbours overlap, so
## nobody catches on a seam. The workshops add their own walls.
const WALKS := [
	Rect2(-54.2, 7.8, 108.4, 10.4), Rect2(-5.75, 9.0, 11.5, 37.0), Rect2(-14.6, 38.0, 29.2, 12.2),
	Rect2(-51.4, -12.0, 6.8, 28.0), Rect2(-19.4, -22.0, 6.8, 38.0), Rect2(12.6, -12.0, 6.8, 28.0), Rect2(44.6, -68.0, 6.8, 84.0),
	Rect2(-60, -25, 24, 18), Rect2(-28, -35, 24, 18), Rect2(4, -25, 24, 18), Rect2(36, -80, 24, 18),
]
const CITADEL := Vector3(0, 17, -116)
## The citadel towers over the clock works, so the valley leads the eye to it.
const CITADEL_SIZE := 1.35


static func outfall(i: int) -> Vector3:
	var p: Vector3 = SITES[i]
	return p + Vector3(-signf(p.x) * 8, 0, OUTFALL_Z)


static func walkable(p: Vector3, radius: float) -> bool:
	for walk: Rect2 in WALKS:
		var inside := walk.size * 0.5 - (Vector2(p.x, p.z) - walk.get_center()).abs()
		if minf(inside.x, inside.y) >= radius:
			return true
	return false


static func elevation(z: float) -> float:
	return clampf((-z - 36.0) * 0.5, 0.0, 9.0)
