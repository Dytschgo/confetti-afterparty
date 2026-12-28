extends RefCounted
## Keys are physical hall indices. Reordering the itinerary cannot swap a
## saved room's atmosphere, collision contour, interaction sites or paper.
const Surface = preload("res://game/campaign/room_surface.gd")
const Pour = preload("res://game/scale/maps/pour.gd")
const LAYOUTS := {
	1: "res://game/scale/maps/winter/layout.gd",
	2: "res://game/scale/maps/ocean/layout.gd",
	3: "res://game/scale/maps/neon/layout.gd",
	4: "res://game/scale/maps/orbital/layout.gd",
	5: "res://game/scale/maps/aurora/layout.gd",
	6: "res://game/scale/maps/foundry/layout.gd",
	7: "res://game/scale/maps/tidal/layout.gd",
	8: "res://game/scale/maps/express/layout.gd"
}
const GAMES := [2,3,4,6,7,8]

## The journey overlay holds these scripts in the resource cache during play.
## A field on its own only needs the layout of the hall it opens.
static func layout(stage: int) -> Script:
	return load(LAYOUTS[stage]) as Script

static func configure(stage: int, area: Surface) -> void:
	var blueprint = layout(stage)
	blueprint.shape(area)
	area.hall = stage
	area.landmarks = blueprint.landmarks()
	if stage in GAMES:
		area.targets.assign(blueprint.targets())
	area.index_edges()

static func furnish(parent: Node3D, stage: int, low: bool, reduced: bool) -> Node3D:
	var scene = layout(stage).new()
	parent.add_child(scene)
	scene.build(low,reduced)
	Pour.over(scene)
	return scene

