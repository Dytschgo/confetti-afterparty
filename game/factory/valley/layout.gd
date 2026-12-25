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
const CITADEL := Vector3(0, 17, -116)
## The citadel towers over the clock works, so the valley leads the eye to it.
const CITADEL_SIZE := 1.35


static func outfall(i: int) -> Vector3:
	var p: Vector3 = SITES[i]
	return p + Vector3(-signf(p.x) * 8, 0, OUTFALL_Z)


static func elevation(z: float) -> float:
	return clampf((-z - 36.0) * 0.5, 0.0, 9.0)
