extends SceneTree
## The prepared models in assets/props/melted belong to the models of today.
## If this fails, run scripts/melt_models.gd again.
const Fixture = preload("res://verify/focused/fixture.gd")
const Melt = preload("res://scripts/melt_models.gd")
const Pour = preload("res://game/scale/maps/pour.gd")

var t := Fixture.new("melted_models")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var faults := Melt.faults_in(root)
	t.check(faults.is_empty(), "every model that is melted at build time is prepared and up to date: %s" % ", ".join(faults.slice(0, 5)))
	t.check(DirAccess.get_files_at(Pour.STORE).size() > 50, "the prepared models are there")
	t.finish(self)
