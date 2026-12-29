extends SceneTree
## Exercise the timing tools' actual setup without running their long walks.
const Fixture = preload("res://verify/focused/fixture.gd")
const Foundry = preload("res://verify/focused/foundry_pace.gd")
const Aurora = preload("res://verify/focused/aurora_pace.gd")
var t := Fixture.new("pace-loadouts")

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not Foundry.create_save_dir(path):
		quit(2)
		return
	_run.call_deferred(path)

func _run(path: String) -> void:
	var reserved := path.path_join("reserved")
	t.check(DirAccess.make_dir_absolute(reserved) == OK and Foundry.stage(reserved,"11") == null
			and DirAccess.get_directories_at(reserved).is_empty(),"leave even an empty existing directory untouched")
	for motor in [11,8]:
		var label := "Foundry/Express motor %d" % motor
		var save := path.path_join(str(motor))
		var j := Foundry.stage(save,str(motor))
		if not t.check(j != null,label+" prepared"):
			continue
		var kit := j.kit
		t.check(kit.collection and kit.belt.ring and j.tour.kit == kit and kit.level("motor") == motor
				and kit.level("bag") == 13 and kit.Trial.EQUIPMENT.all(func(id): return kit.part_index(id) == 0),label+" has complete Collection tiers")
		for id in ["pull","speed","wide","walk","sprint","empty"]:
			t.check(kit.level(id) == 6,label+" has "+id+" VI")
		t.check(kit.level("find") == 1 and kit.level("magnet") == 2 and kit.level("overdrive") == 2
				and j.skill_rewards().spent == 29 and j.skill_points() == 0,label+" spent SP on the converted skills")
		t.check(kit.belt.equipped_ids() == ["","",""] and kit.belt.ready("magnet"),label+" uses passives only")
		t.check(not kit.record_intake(1,false) and not kit.record_intake(1,false)
				and kit.record_intake(1,false) and kit.ordinary_limit(10) == 20,label+" triggers Overdrive on the third pull")
		if motor == 8:
			var cash := kit.cash
			t.check(kit.price("motor") == 41850000 and j.buy("motor") and kit.cash == cash - 41850000
					and kit.level("motor") == 8 and kit.half("motor") and kit.price("motor") == 51150000,
					label+" can pay for the first part of Motor IX before entering the hall")
		t.check(Foundry.stage(save,str(motor)) == null,label+" refuses to reuse the save")
	for full in [false,true]:
		var options := Aurora.DEFAULTS.duplicate()
		options["save-dir"] = path.path_join("aurora-"+str(full))
		if full:
			options.merge({"full":"1","motor":"9","bag":"12","pull":"5"},true)
		var j := Aurora.stage(options)
		if not t.check(j != null,"Aurora prepared, full=%s" % full):
			continue
		var expected := {"vacuum":1,"motor":9,"bag":12,"pull":5} if full else {"vacuum":1,"motor":11,"bag":13,"pull":4}
		for id in j.kit.Trial.EQUIPMENT:
			var level := int(expected.get(id,j.kit.max_level(id) if full else 0))
			t.check(j.kit.level(id) == level and j.kit.part_index(id) == 0,"Aurora full=%s has %s %d" % [full,id,level])
		t.check(j.kit.belt.training.is_empty() and j.skill_rewards().spent == 0,"Aurora keeps skills off")
	t.finish(self)
