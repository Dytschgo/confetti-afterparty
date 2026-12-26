extends Node3D
## Grand Tour wall connections. The host owns E, transition, save and audio.
## Room numbers are campaign IDs, distinct from the zero-based stage index.
const Door = preload("res://game/campaign/passage_doors.gd")
const Tour = preload("res://game/scale/tour.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Identity = Tour.Identity
const Plan = preload("res://game/campaign/hall_plan.gd")
## After Aurora the story continues into the factory, not to a last stop.
const WORKS_TITLE := "Confetti Works"
const WORKS_GOLD := Color("ffc04d")
var forward: Door
var back: Door
var lobby: Door
var _room: int
var _journey: Journey
var _next: int
var _prior: int

func setup(stage: int, low: bool, journey: Journey = null) -> void:
	assert(stage >= 0 and stage <= Tour.LAST and not forward)
	_room = stage + 2
	_journey = journey
	var aurora := journey != null and journey.collection
	_next = Identity.successor(_room,aurora)
	_prior = Identity.predecessor(_room,aurora)
	forward = Door.new()
	back = Door.new()
	lobby = Door.new()
	forward.setup(_room, false, low)
	back.setup(_room, true, low)
	if aurora:
		_retarget(forward,_next,WORKS_TITLE if _next == Identity.END else "")
		_retarget(back,_prior)
		if not journey.can_travel(_prior):
			_access_label(back,false,"LOCKED")
	# The hotel return has the right inscription, palette and unlock policy.
	# Seat it in the deeper Tour wall, with the wider Tidal surround.
	lobby.setup(1, true, low)
	lobby.name = "LobbyDoor"
	lobby.position = Plan.HOTEL_DOOR
	# Pilaster collars reach 10.628. Stand the backing just proud of
	# those collars while still seating 20 mm into the rail at 11 m.
	forward.position = Plan.forward_door(stage)
	back.position = Plan.BACK_DOOR
	lobby.fit(_room, 0, true)
	add_child(forward)
	add_child(back)
	add_child(lobby)


func _retarget(door: Door, room: int, title := "") -> void:
	if title.is_empty():
		title = _journey.title(room)
	if title == door.destination:
		return
	door.destination = title
	# A return bay keeps its south fanlight when the new room has a higher ID.
	var works := room == Identity.END or title == WORKS_TITLE
	door.fit(_room, Door.Joinery.WORKS if works else room, door == back)
	var label := door.get_node("SlidingLeaf/Destination") as Label3D
	label.text = title.to_upper()
	var width := label.font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.font_size).x
	label.pixel_size = minf(0.22/label.font_size,1.68/maxf(width,1.0))


func _access_label(door: Door, allowed: bool, text: String, tint := Door.OPEN) -> bool:
	var status := door.get_node("SlidingLeaf/Indicator") as Label3D
	if door.unlocked != allowed or status.text != text:
		door.unlocked = allowed
		status.text = text
		status.modulate = tint if allowed else Door.WAIT
		var leaf := door.get_node("SlidingLeaf") as MeshInstance3D
		var finish := leaf.material_override as ShaderMaterial
		finish.set_shader_parameter("signal_color",status.modulate)
		finish.set_shader_parameter("progress",1.0 if allowed else 0.0)
	return allowed


func refresh(cleaned: int, total: int, exhibits_ready := false, hung := -1) -> bool:
	if _journey and _journey.collection and _next == Identity.END:
		return _works_door(cleaned, total)
	if _journey and _journey.collection:
		var allowed := _journey.can_travel(_next)
		if allowed and (cleaned != total or (_room == 2 and not exhibits_ready)):
			return _access_label(forward,true,"OPEN")
		if not allowed and cleaned == total and _room != 2:
			if _room == Journey.Activities.ORBIT:
				return _access_label(forward,false,"CLEAR EMBER")
	return forward.refresh(cleaned, total, exhibits_ready, hung)


# The factory opens on an Aurora clear and stays open. It asks nothing of
# the other rooms, so the plaque states only the Aurora requirement.
func _works_door(cleaned: int, total: int) -> bool:
	if _journey.can_enter_factory():
		return _access_label(forward,true,"OPEN",WORKS_GOLD)
	@warning_ignore("integer_division")
	var percent := clampi(100 * cleaned / maxi(total, 1), 0, 99)
	return _access_label(forward,false,"CLEAR AURORA   %d%%" % percent)


func guidance(eye: Camera3D) -> Vector2:
	if not forward.unlocked or facing(eye):
		return Vector2.ZERO
	var target := forward.global_position
	return Door.bearing(eye,Vector2(target.x,target.z))


## Locked doors still have a destination for the HUD. Check unlocked before E.
func target(door: Door) -> int:
	if not is_instance_valid(door):
		return -1
	if door == forward:
		return _next
	if door == back:
		return _prior
	return 0 if door == lobby else -1


# Make room for the destination title on approach, including oblique
# views. This larger visual range never changes E, collision or travel.
func reading(eye: Camera3D) -> bool:
	var at := to_local(eye.global_position)
	if absf(at.z) < 6.3:
		return false
	var direction := global_basis.transposed() * -eye.global_basis.z
	if at.z > 0:
		return _reads(back,at,direction) or _reads(lobby,at,direction)
	return _reads(forward,at,direction)


func _reads(door: Door, at: Vector3, direction: Vector3) -> bool:
	var inverse := door.basis.transposed()
	var ray := inverse * direction
	if ray.z >= -0.001:
		return false
	var origin := inverse * (at-door.position)
	var t := (0.155-origin.z)/ray.z
	if t <= 0.0 or t > 4.0:
		return false
	var hit := origin + ray*t
	return absf(hit.x)<=1.05 and hit.y>=1.46 and hit.y<=2.14


## Require both proximity and actual sight of the leaf. Looking at a scrap at
## the player's feet, or walking backwards into a bay, must never steal E.
func facing(eye: Camera3D) -> Door:
	var at := to_local(eye.global_position)
	for door: Door in [forward, back, lobby]:
		if not door.near(at):
			continue
		var here := door.to_local(eye.global_position)
		var ray := door.global_basis.inverse() * -eye.global_basis.z
		if door.aimed(here,ray):
			return door
	return null


## Room-local floor point just beyond the activation strip, facing inward.
## Caller adds the field's current footing and eye height after restoring it.
func arrival(from_room: int) -> Vector3:
	if from_room == _next:
		return Vector3(forward.position.x - 1.33, 0, -9.3)
	if from_room == _prior:
		return Vector3(back.position.x - 1.33, 0, 9.3)
	if from_room == 0:
		return Vector3(lobby.position.x + 1.33, 0, 9.3)
	return Vector3(0, 0, 8)


const LOOK_IN := 0.42

func arrival_yaw(from_room: int) -> float:
	# Past the bench beside the door, to the middle of the hall.
	return PI if from_room == _next else -LOOK_IN if from_room == _prior else LOOK_IN if from_room == 0 else 0.0
