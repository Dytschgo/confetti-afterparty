extends SceneTree
## Exports logical instance records of several view layouts for offline occlusion checks.
## godot --headless --audio-driver Dummy --path . --script res://verify/focused/packed_pile_export.gd -- <out-dir> [count]

const Pile = preload("res://game/buried/packed_pile.gd")
const PileView = preload("res://game/buried/packed_pile_view.gd")
const Route = preload("res://verify/focused/packed_pile_route.gd")
const SHELLS := [0.5, 0.7, 1.0, 1.3]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var count := int(args[1]) if args.size() > 1 else 100000
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scenario := RenderingServer.scenario_create()
	var pile := Pile.new()
	pile.setup(4819, count)
	var views := {}
	var dense := PileView.new()
	dense.keep_uploads = true
	dense.setup(pile, scenario, PileView.Layout.ALL_LIVE)
	views["all-live"] = dense
	for meters: float in SHELLS:
		var view := PileView.new()
		view.keep_uploads = true
		view.shell_meters = meters
		view.setup(pile, scenario, PileView.Layout.SHELL)
		views["shell-%dcm" % roundi(meters * 100)] = view
	var summary := {}
	_write(views, out_dir, "initial", summary)
	Route.cut_strip(pile, null, 6)
	for view: PileView in views.values():
		view.flush()
	_write(views, out_dir, "cut", summary)
	print(JSON.stringify(summary))
	for view: PileView in views.values():
		view.free()
	RenderingServer.free_rid(scenario)
	quit(0)

func _write(views: Dictionary, out_dir: String, state: String, summary: Dictionary) -> void:
	for name: String in views:
		var view: PileView = views[name]
		var file := FileAccess.open(out_dir.path_join("%s-%s.f32" % [name, state]), FileAccess.WRITE)
		file.store_buffer(view.uploaded_records().to_byte_array())
		file.close()
		summary["%s-%s" % [name, state]] = view.instanced_count()
