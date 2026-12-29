extends SceneTree
## Seconds from the press at a door to the open room, and the longest frame on
## the way, through the game's own doors and card.
##   python scripts/gpu_run.py --exclusive --seconds 90 -- --script res://verify/focused/doors_bench.gd -- \
##     --save-dir=<dir> --way=0,1,0,1,3,0 [--bought] [--over=60]
## An empty folder is a first run with the Lobby just cleaned; --bought gives it
## the machine and six skills of a later lap. A folder that holds
## a collection06-v3 is played as it is. Without a window the graphics cost nothing.
const Staged = preload("res://verify/fixtures/staged_skills.gd")
const Card = preload("res://ui/room_card.gd")
const Journey = preload("res://game/campaign/journey.gd")
var opts := {}
var last := 0
var frames := []
var counting := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opts[a.trim_prefix("--").get_slice("=",0)] = a.get_slice("=",1) if "=" in a else "1"
	if not opts.has("save-dir") or not opts.has("way"):
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH,true)
	last = Time.get_ticks_usec()
	process_frame.connect(func() -> void:
		var now := Time.get_ticks_usec()
		if counting:
			frames.append([last,now])
		last = now)
	_run.call_deferred()

func _journey() -> Journey:
	var profile = load("res://game/campaign.gd").new()
	profile.open(opts["save-dir"],true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819,profile.hotel_path)
	profile.check_hotel(hotel)
	var j := Journey.new()
	j.collection = true
	j.open(profile,hotel)
	var saved: bool = j.records.generation > 0
	j.begin()
	hotel.settings.volume = 0.0
	if saved:
		print("DOORS save room=%d belt=%s left=%d" % [j.current,j.kit.belt.equipped_ids(),hotel.fields[1].left])
	else:
		var lobby = hotel.fields[0]
		var all := PackedInt32Array(range(lobby.points.size()))
		for id in all:
			lobby.alive[id] = 0
		lobby.left = 0
		j.visited = 2047
		if opts.has("bought"):
			j.kit.cash = 700000000
			if not Staged.equipment(j,{"vacuum":1,"motor":11,"bag":13}):
				return null
			var levels := {}
			for id: String in Journey.Kit.Skills.plugin_ids():
				levels[id] = 1
			if not Staged.prepare(j,levels):
				push_error("Could not stage the six skills for the door benchmark")
				return null
		print("DOORS new belt=%s" % [j.kit.belt.equipped_ids()])
	return j

func _open() -> bool:
	return Card.live == null and current_scene != null and current_scene.is_inside_tree() and current_scene.is_node_ready()

func _run() -> void:
	var way := Array(String(opts.way).split(",")).map(func(s: String) -> int: return int(s))
	var j := _journey()
	if not j:
		quit(1)
		return
	set_meta("journey_session",j)
	j._select(way[0])
	set_meta("room_card",true)
	counting = true
	var from := Time.get_ticks_usec()
	Card.marks.clear()
	change_scene_to_file("res://main.tscn" if way[0] < 2 else "res://game/scale/grand_tour.tscn")
	await process_frame
	while not _open():
		await process_frame
	_tell("start %d" % way[0],from,Time.get_ticks_usec())
	for i in range(1,way.size()):
		await create_timer(1.0 if i > 1 else 3.0,true,false,true).timeout
		var g = current_scene
		frames.clear()
		Card.marks.clear()
		from = Time.get_ticks_usec()
		if not g.journey.can_travel(way[i]):
			print("DOORS %d to %d: the door is shut" % [way[i-1],way[i]])
			break
		if way[i-1] < 2:
			g._travel(way[i])
		else:
			g.link.travel(way[i])
		await process_frame
		var stop := Time.get_ticks_msec()+15000
		while (not _open() or current_scene.journey.current != way[i]) and Time.get_ticks_msec() < stop:
			await process_frame
		_tell("%d to %d" % [way[i-1],way[i]],from,Time.get_ticks_usec())
	quit()

func _tell(title: String, from: int, to: int) -> void:
	var worst := 0.0
	var long := PackedStringArray()
	for f in frames:
		var ms: float = (f[1]-f[0])/1000.0
		worst = maxf(worst,ms)
		if ms > float(opts.get("over","60")):
			var inside := PackedStringArray()
			var before := ""
			for m in Card.marks:
				if m[1] <= f[0]: before = m[0]
				elif m[1] <= f[1]: inside.append(m[0])
			long.append("%.0f after %s [%s]" % [ms,before,"+".join(inside)])
	print("DOORS %s: %.2f s, longest frame %.0f ms" % [title,(to-from)/1e6,worst])
	var line := PackedStringArray()
	var was := from
	for m in Card.marks:
		if m[1]-was > 30000:
			line.append("%s %.0f" % [m[0],(m[1]-was)/1000.0])
		was = m[1]
	line.append("open %.0f" % ((to-was)/1000.0))
	print("   steps: ",", ".join(line))
	print("   long: ","; ".join(long))
