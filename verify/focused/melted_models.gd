extends SceneTree
## The prepared models in assets/props/melted belong to the models of today.
## If this fails, run scripts/melt_models.gd again.
const Fixture = preload("res://verify/focused/fixture.gd")
const Melt = preload("res://scripts/melt_models.gd")
const Pour = preload("res://game/scale/maps/pour.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const Card = preload("res://ui/room_card.gd")

var t := Fixture.new("melted_models")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var faults := Melt.faults_in(root)
	t.check(faults.is_empty(), "every prepared mesh matches its source" if faults.is_empty() else ", ".join(faults))
	t.check(DirAccess.get_files_at(Pour.STORE).size() > 50, "the prepared models are there")
	var rooms := Node3D.new()
	root.add_child(rooms)
	for low: bool in [false, true]:
		var express := Plan.Maps.furnish(rooms, Plan.EXPRESS, low, false)
		_check_room(express, Plan.Identity.EXPRESS, low, ["PlatformSignal"])
		express.free()
		var works := Melt.Works.new()
		rooms.add_child(works)
		works.build(low, false)
		_check_room(works, Card.WORKS, low, ["TreasureChest", "Pickup", "MasterPedestal", "Plunger", "FightRegister"])
		works.free()
	rooms.free()
	t.finish(self)


## The plain builds used by the generator skip Pour.over. A live hall must
## actually wear the listed resource, even when the on-demand fallback looks right.
func _check_room(hall: Node3D, room: int, low: bool, names: Array[String]) -> void:
	var listed: Array = Card.Assets.LIST.get(room, [])
	for part_name in names:
		var part := hall.find_child(part_name, true, false) as MeshInstance3D
		var source := part.get_meta(Pour.FROM) as ArrayMesh if part and part.has_meta(Pour.FROM) else null
		t.check(source != null and part.mesh != null and part.mesh.resource_name == source.resource_name
				and part.mesh.resource_path.begins_with(Pour.STORE) and part.mesh.resource_path in listed,
				"%s uses its prepared mesh from the room %d preload list (low=%s)" % [part_name, room, low])
