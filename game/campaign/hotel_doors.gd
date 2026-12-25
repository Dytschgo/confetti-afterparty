extends Node3D
## Room-local doors. The caller owns E, statistics, sounds and level changes.
const Door = preload("res://game/campaign/passage_doors.gd")

var forward: Door
var back: Door

func setup(room: int, low: bool, furniture: Array[Rect2]) -> void:
	assert(room in [0, 1] and not forward)
	name = "HotelDoors"
	for returning in range(room + 1):
		var door := Door.new()
		add_child(door)
		door.setup(room, returning == 1, low)
		door.hotel_wall()
		furniture.append(door.footprint())
		if returning:
			back = door
		else:
			forward = door

func refresh(cleaned: int, total: int) -> bool:
	return forward.refresh(cleaned, total)

func set_low(low: bool) -> void:
	for door: Door in [forward, back]:
		if not door or door._reduced == low:
			continue
		door._reduced = low
		if low:
			door.reset()
			if door._release and door._release.is_valid():
				door._release.kill()
			door._sweep(-1.0)

## Return the actual door under the reticle, including locked exits for stats.
## Project onto the inset sign plane, so looking down for a scrap by the sill
## does not take over the player's action. Never steer the camera.
func facing(eye: Vector3, direction: Vector3) -> Door:
	if _aimed_at(forward, eye, direction):
		return forward
	if back and _aimed_at(back, eye, direction):
		return back
	return null

func _aimed_at(door: Door, eye: Vector3, direction: Vector3) -> bool:
	if not door.near(eye):
		return false
	var basis_inverse := door.basis.transposed()
	return door.aimed(basis_inverse*(eye-door.position), basis_inverse*direction)

func approaching(eye: Vector3, direction: Vector3) -> Door:
	if forward.approaching(eye,direction):
		return forward
	if back and back.approaching(eye,direction):
		return back
	return null
