extends SceneTree
## Writes the saves of an older build. Run it inside a copy of THAT build
## (copy verify/fixtures/ into it), never on a real save folder:
##   Godot --headless --path <old copy> --script res://verify/fixtures/make_old_saves.gd
##     -- --save-dir=<new folder> --out=<file.json.gz>
## The old build's own writer makes every file: one on arrival in each hall and
## one in the middle of it, then before the Works, after the valley and after
## the Proprietor.
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = Facts.Journey
var saves := {}
var folder := ""

func _initialize() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--save-dir="):
			folder = a.trim_prefix("--save-dir=")
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	if out.is_empty() or not folder.is_absolute_path() or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	var done := _run()
	if done:
		Facts.pack(saves,out)
		print("PASS ",saves.size()," saves")
	quit(0 if done else 1)

func _need(ok: bool, what: String) -> bool:
	if not ok:
		printerr("FAIL ",what)
	return ok

func _run() -> bool:
	var j := Facts.open(folder)
	if not _need(j != null and j.begin(),"new game"):
		return false
	var order: Array = Journey.Identity.ORDER
	for place in order.size():
		var room: int = order[place]
		j = Facts.open(folder)
		if not _need(j != null and j.current == room,"arrive in %d" % room) or not _keep(j,"%02d-%s-start" % [place,Journey.Identity.key(room)]):
			return false
		# This build could not read a save whose skill was upgraded while it
		# still recovered. Wait first, except for the one save that shows it.
		j.kit.belt.tick(100.0)
		_shop(j,place)
		if not _need(Facts.clean(j,room,0.5),"half of %d" % room):
			return false
		_cast(j)
		if not _need(j.checkpoint(),"save half of %d" % room) or not _keep(j,"%02d-%s-middle" % [place,Journey.Identity.key(room)]):
			return false
		if not _need(Facts.clean(j,room,1.0) and j.checkpoint(),"rest of %d" % room):
			return false
		j.kit.unload()
		if place+1 < order.size() and not _need(j.travel(order[place+1]),"leave %d" % room):
			return false
	if not _need(j.checkpoint(),"before the Works") or not _keep(j,"11-works-start"):
		return false
	if not _need(j.record_valley_cleared(),"valley") or not _keep(j,"12-proprietor-start"):
		return false
	if not _need(j.record_proprietor_victory({"victory":true}),"victory") or not _keep(j,"13-after-the-end"):
		return false
	return _upgraded_while_recovering()

func _upgraded_while_recovering() -> bool:
	folder += "-upgrade"
	var j := Facts.open(folder)
	if not _need(j != null and j.begin(),"second game"):
		return false
	j.kit.cash = 50000000
	for id in ["vacuum","shock","annihilator"]:
		j.buy(id)
	j.kit.belt.activate("annihilator")
	j.buy("annihilator")
	return _need(j.checkpoint() and j.kit.belt.skill_level("annihilator") == 2,"upgrade") and _keep(j,"14-upgraded-while-recovering")

func _keep(j: Journey, name: String) -> bool:
	var file: String = j.records.path(j.records.generation % 2).get_file()
	var text := FileAccess.get_file_as_string(j.records.folder.path_join(file))
	saves[name] = {"file":file,"text":text,"facts":Facts.of(j)}
	return _need(text.length() > 100,"kept "+name)

## Money for this hall, spent the way a player would, with some left over.
func _shop(j: Journey, place: int) -> void:
	j.kit.cash += [900,9000,60000,900000,4000000,9000000,20000000,40000000,70000000,90000000,120000000][place]
	for i in 3:
		for id in ["vacuum","motor","bag","wide","walk","sprint","shock","overdrive","magnet","tips","empty"] + Journey.Kit.Skills.plugin_ids():
			j.buy(id)
	# From the fourth hall on a bought skill sits on a key of its own.
	var bought: Array = []
	for id in Journey.Kit.Skills.plugin_ids():
		if j.kit.belt.skill_level(id):
			bought.append(id)
	if place >= 3 and not bought.is_empty():
		j.kit.belt.equip(place % 3,bought[place % bought.size()])

## Every bought skill has just been used: its longest wait goes into the save.
func _cast(j: Journey) -> void:
	for id in ["overdrive","magnet"] + Journey.Kit.Skills.plugin_ids():
		j.kit.belt.activate(id)
	j.kit.belt.charge = j.kit.belt.max_charge()
	j.kit.belt.record_pull(1,true)
