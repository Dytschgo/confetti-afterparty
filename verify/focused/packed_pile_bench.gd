extends SceneTree
## Headless CPU workload for the packed pile at 50k and 100k pieces, in both view layouts.
## godot --headless --audio-driver Dummy --path . --script res://verify/focused/packed_pile_bench.gd -- <out-dir>
## Writes bench.json and, for offline renders, logical instance records from the upload audit.
## The Dummy renderer accepts uploads without drawing. These timings cover the CPU side only.

const Pile = preload("res://game/buried/packed_pile.gd")
const PileView = preload("res://game/buried/packed_pile_view.gd")
const Route = preload("res://verify/focused/packed_pile_route.gd")

const SEED := 4819
const FOV := 77.0
const CAMERAS := {
	"doorway": [Vector3(0.0, 1.64, 7.9), 0.0, -0.08],
	"closeup": [Vector3(-2.6, 1.64, 5.85), 0.35, -0.22],
	"cut": [Vector3(0.0, 1.64, 6.0), 0.0, -0.18],
}

var out_dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if not args.is_empty() else ProjectSettings.globalize_path("user://packed-pile-bench")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scenario := RenderingServer.scenario_create()
	var results := {"renderer": RenderingServer.get_current_rendering_driver_name(), "display": DisplayServer.get_name(),
		"audio": AudioServer.get_driver_name(), "engine": Engine.get_version_info().string,
		"processor": OS.get_processor_name(), "cores": OS.get_processor_count(), "workloads": {}, "cameras": {}}
	for name: String in CAMERAS:
		var pose: Array = CAMERAS[name]
		results.cameras[name] = {"position": [pose[0].x, pose[0].y, pose[0].z], "yaw": pose[1], "pitch": pose[2], "fov_v": FOV}
	for count in [50000, 100000]:
		for layout in [PileView.Layout.SHELL, PileView.Layout.ALL_LIVE]:
			var key := "%dk-%s" % [count / 1000, "shell" if layout == PileView.Layout.SHELL else "all-live"]
			results.workloads[key] = _workload(count, layout, scenario, key)
			print("%s done" % key)
	RenderingServer.free_rid(scenario)
	var file := FileAccess.open(out_dir.path_join("bench.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(results, "  "))
	file.close()
	print(JSON.stringify(results))
	quit(0)

func _workload(count: int, layout: int, scenario: RID, key: String) -> Dictionary:
	var result := {}
	var memory_start := OS.get_static_memory_usage()
	var started := Time.get_ticks_usec()
	var pile := Pile.new()
	pile.setup(SEED, count)
	result.recipe_ms = (Time.get_ticks_usec() - started) / 1000.0
	var memory_model := OS.get_static_memory_usage()
	var view := PileView.new()
	view.keep_uploads = true
	started = Time.get_ticks_usec()
	view.setup(pile, scenario, layout)
	result.view_setup_ms = (Time.get_ticks_usec() - started) / 1000.0
	var memory_view := OS.get_static_memory_usage()
	result.terrain = Route.terrain(pile)
	result.memory = {
		"model_static_delta_bytes": memory_model - memory_start,
		"view_static_delta_bytes_including_kept_uploads": memory_view - memory_model,
		"model": pile.memory_report(),
		"pose_cache_bytes": view.pose_cache_bytes(),
		"instance_buffer_bytes": view.gpu_instance_bytes(),
		"bytes_per_piece_persistent": float(pile.spent_mask().size()) / count,
	}
	result.chunks = {"total": view.chunk_count(), "occupied": view.occupied_chunks()}
	result.initial = {"live": pile.live_count, "instanced": view.instanced_count(), "uploaded_bytes": view.stats.uploaded_bytes}
	result.views = {}
	for name in ["doorway", "closeup"]:
		result.views[name] = _frustum(view, name)
	_export(view, "%s-initial" % key)

	var cut := Route.cut_strip(pile, view, 6)
	result.cut = Route.summary(cut)
	result.cut.pulse_total_usec = _pulse_totals(cut)
	result.views.cut = _frustum(view, "cut")
	result.after_cut = {"live": pile.live_count, "instanced": view.instanced_count()}
	_export(view, "%s-cut" % key)

	# Broad sweep: pulses from the corridor across the whole front at varied aim.
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var take := PackedInt64Array()
	var flush := PackedInt64Array()
	var totals := PackedInt64Array()
	var rebuilt := PackedInt32Array()
	var bytes := PackedInt64Array()
	var swept := 0
	for pulse in 600:
		var eye := Vector3(rng.randf_range(-10.5, 3.5), 1.64, rng.randf_range(5.9, 6.4))
		var yaw := rng.randf_range(-0.7, 0.7)
		var pitch := rng.randf_range(-0.6, 0.35)
		var forward := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var hits := []
		for offset in [Vector2.ZERO, Vector2(-0.12, 0), Vector2(0.12, 0), Vector2(0, -0.1), Vector2(0, 0.1)]:
			var hit := pile.aim(eye, forward + right * offset.x + Vector3.UP * offset.y, Route.REACH)
			if hit.id >= 0:
				hits.append(hit)
		var t0 := Time.get_ticks_usec()
		swept += pile.take_hits(hits, 6).size()
		var t1 := Time.get_ticks_usec()
		var before: int = view.stats.uploaded_bytes
		rebuilt.append(view.flush())
		var t2 := Time.get_ticks_usec()
		take.append(t1 - t0)
		flush.append(t2 - t1)
		totals.append(t2 - t0)
		bytes.append(view.stats.uploaded_bytes - before)
	result.sweep = Route.summary({"pulses": 600, "taken": swept, "take_usec": take, "flush_usec": flush,
		"chunks_rebuilt": rebuilt, "uploaded_bytes": bytes})
	result.sweep.pulse_total_usec = _stats(Array(totals))
	result.final = {"live": pile.live_count, "instanced": view.instanced_count(), "spent": count - pile.live_count,
		"reallocations": view.stats.allocations}
	view.free()
	return result

func _pulse_totals(route: Dictionary) -> Dictionary:
	var totals := []
	for index in route.take_usec.size():
		totals.append(route.take_usec[index] + (route.flush_usec[index] if index < route.flush_usec.size() else 0))
	return _stats(totals)

func _stats(samples: Array) -> Dictionary:
	return {"p50": Route.percentile(samples, 0.5), "p95": Route.percentile(samples, 0.95),
		"p99": Route.percentile(samples, 0.99), "max": Route.percentile(samples, 1.0), "n": samples.size()}

func _frustum(view: PileView, name: String) -> Dictionary:
	var pose: Array = CAMERAS[name]
	var camera := Camera3D.new()
	camera.fov = FOV
	camera.near = 0.05
	camera.far = 60.0
	root.add_child(camera)
	camera.global_transform = Transform3D(Basis.from_euler(Vector3(pose[2], pose[1], 0.0)), pose[0])
	var planes: Array[Plane] = []
	for plane in camera.get_frustum():
		planes.append(plane)
	camera.free()
	var load := view.frustum_load(planes)
	return {"chunk_draws_per_pass": load.x, "instances": load.y, "triangles": load.y * view.mesh_triangles(),
		"vertices": load.y * view.mesh_vertices()}

func _export(view: PileView, name: String) -> void:
	var file := FileAccess.open(out_dir.path_join(name + ".f32"), FileAccess.WRITE)
	file.store_buffer(view.uploaded_records().to_byte_array())
	file.close()
