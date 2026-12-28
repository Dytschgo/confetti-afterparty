extends SceneTree
## Prepares the melted models of the halls (game/scale/maps/pour.gd), so that no
## hall has to do it behind the room card. Run it after a model has changed:
##   <godot> --headless --path . --script res://scripts/melt_models.gd
## With --check it writes nothing and says what is missing or out of date.
## After adding a model, run python scripts/room_assets.py to preload it too.
const Pour = preload("res://game/scale/maps/pour.gd")
const Maps = preload("res://game/scale/maps/catalog.gd")
const Mould = preload("res://game/scale/maps/mould.gd")
const Works = preload("res://game/factory/valley/valley_architecture.gd")
const LIST := Pour.STORE+"sources.json"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var faults := check() if OS.get_cmdline_user_args().has("--check") else _melt()
	for fault in faults:
		print("MELT ",fault)
	print("MELT done, %d faults" % faults.size())
	quit(1 if faults else 0)


## Every job of every hall whose model comes from a file: file name to job.
static func jobs(host: Node) -> Dictionary:
	var found := {}
	for low: bool in [false,true]:
		for stage: int in Maps.LAYOUTS.keys()+[-1]:
			var hall: Node3D = (Works if stage < 0 else Maps.layout(stage)).new()
			host.add_child(hall)
			hall.set_meta(Pour.PLAIN_BUILD,true)
			hall.build(low,false)
			for key: String in _of(hall):
				found[key] = _of_hall[key]
			hall.free()
	return found

static var _of_hall := {}

static func _of(hall: Node3D) -> Dictionary:
	_of_hall = {}
	var pour := Pour.new()
	for part: MeshInstance3D in hall.find_children("*","MeshInstance3D",true,false):
		pour._list(part)
	for key in pour._jobs:
		var job: Pour.Job = pour._jobs[key]
		if job and Pour.store(job):
			_of_hall[Pour.store(job)] = job
	return _of_hall


func _melt() -> Array[String]:
	var faults: Array[String] = []
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Pour.STORE))
	var found := jobs(root)
	for old in DirAccess.get_files_at(Pour.STORE):
		if old.ends_with(".res") and not found.has(Pour.STORE+old):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Pour.STORE+old))
	for file: String in found:
		var whole := _bake(found[file])
		if _matches(file,whole):
			continue
		if ResourceSaver.save(whole,file,ResourceSaver.FLAG_COMPRESS) != OK:
			faults.append("could not write "+file)
	if faults:
		return faults
	var sources := _sources(found)
	var out := FileAccess.open(LIST,FileAccess.WRITE)
	if not out:
		return ["could not write "+LIST]
	out.store_string(JSON.stringify(sources,"\t",true)+"\n")
	print("MELT %d models from %d files" % [found.size(),sources.size()])
	return faults


static func _sources(found: Dictionary) -> Dictionary:
	var sources := {}
	for job: Pour.Job in found.values():
		var home := job.mesh.resource_path.get_slice("::",0)
		if not sources.has(home):
			sources[home] = FileAccess.get_md5(home)
	return sources


static func _bake(job: Pour.Job) -> ArrayMesh:
	job.mould = Mould.of(job.mesh,true)
	for side: int in job.bins:
		job.made[side] = Pour._pour(job.coats,job.mould,job.bins[side])
	var whole := Pour._cast(job,Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	for i in whole.get_surface_count():
		whole.surface_set_material(i,null)
	return whole


## A file name and surface count can survive a complete rebuild of the model.
## Compare the packed geometry, paints and distance levels before play adds materials.
static func _matches(file: String, whole: ArrayMesh) -> bool:
	if not ResourceLoader.exists(file):
		return false
	var stored := ResourceLoader.load(file,"",ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
	if not stored or stored.resource_name != whole.resource_name \
			or stored.get_surface_count() != whole.get_surface_count():
		return false
	for i in whole.get_surface_count():
		var surface := RenderingServer.mesh_get_surface(stored.get_rid(),i)
		if surface != RenderingServer.mesh_get_surface(whole.get_rid(),i):
			return false
	return true


## Used by verify/focused/melted_models.gd as well.
func check() -> Array[String]:
	return faults_in(root)

static func faults_in(host: Node) -> Array[String]:
	var faults: Array[String] = []
	var sources: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	if not sources is Dictionary:
		return ["no "+LIST]
	var found := jobs(host)
	var current := _sources(found)
	for home: String in current:
		if not sources.has(home):
			faults.append(home+" is missing from "+LIST)
		elif sources[home] != current[home]:
			faults.append(home+" has changed since the last melt")
	for file: String in found:
		var job: Pour.Job = found[file]
		if not _matches(file,_bake(job)):
			faults.append("%s is missing or stale: %s" % [job.mesh.resource_name,file])
	return faults
