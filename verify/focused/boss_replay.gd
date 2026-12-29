extends "res://verify/focused/boss_play.gd"
## The partial-belt recording and its replay first disagreed at 4.00 s.
## Drive the input files through the same fixed-step loop as play_boss.py.
const COMMANDS := [
	"wait 3.35; hold rmb; wait 0.15; tap lmb; wait 0.3; release rmb",
	"hold rmb; tap lmb; wait 0.18; tap lmb; wait 0.18; tap lmb; wait 0.12; release rmb",
	"hold d; wait 0.16; tap ctrl; wait 0.48; release d; wait 0.24; hold w; wait 0.29; release w; "
			+ "tap lmb; wait 0.37; tap lmb; wait 0.43",
	"wait 0.95",
	"hold w; restart; wait 2.5",
]
var t := Fixture.new("boss-replay")


func _run() -> void:
	var folder := t.work_dir("recording")
	if folder.is_empty():
		t.finish(self)
		return
	for i in COMMANDS.size() + 1:
		var input := FileAccess.open(folder.path_join("in_%d.json" % i), FileAccess.WRITE)
		input.store_string(JSON.stringify({"do": COMMANDS[i]} if i < COMMANDS.size() else {"quit": true}))
		input.close()
	var original := await _trace(folder, "average", 0)
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("session.json")))
	t.check(session.profile == "average" and session.seed == 0, "the recording preserves the profile and seed zero")
	var repeat := await _trace(t.work_dir("repeat"), session.profile, int(session.seed), folder)
	var control := await _trace(t.work_dir("control"), session.profile, 4, folder)
	t.check(original[1].ammo == 14 and original[1].boss_hp < original[0].boss_hp
			and original[2].distance < 3.0 and original[2].stamina < original[1].stamina,
			"aimed shots hit and the keyboard roll closes the gap")
	t.check("4.00 boss_attack:  -> leap" in original[1].events
			and "4.00 boss_attack:  -> impale" in control[1].events,
			"identical inputs at 4.00 s give a leap for seed 0 and a charging point for seed 4")
	t.check(original[1].attempt_seed == 0 and original[4].attempt_seed == 10000
			and control[1].attempt_seed == 4 and control[4].attempt_seed == 10004,
			"the live director follows the recorded seed sequence across restart")
	t.check(original[3].boss_attack != "" and original[4].boss_attack != ""
			and original[4].held.is_empty() and original[4].boss_hp > original[3].boss_hp,
			"a second decision and a fresh attack after restart are both observable")
	t.check(original == repeat, "replaying the recording reproduces every combat snapshot and timed event, including retry")
	t.finish(self)


func _trace(folder: String, profile: String, seed_value: int, source := "") -> Array:
	dir = folder
	if not source.is_empty():
		for i in COMMANDS.size() + 1:
			var name := "in_%d.json" % i
			DirAccess.copy_absolute(source.path_join(name), dir.path_join(name))
	clock = 0.0
	before.clear()
	await _play(profile, seed_value)
	var turns := []
	for i in COMMANDS.size():
		turns.append(JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("out_%d.json" % i))))
	print("REPLAY seed ", seed_value, " attacks ", turns.map(func(turn): return turn.boss_attack))
	b.free()
	return turns
