extends "res://verify/focused/boss_melee.gd"
## Play one pair to completion and one gunner per control scheme.
## The full melee gate measures win rates across all five pairs.


func _run() -> void:
	t.case_name = "boss-matchups"
	var good := _duel(100, 0.08)
	var bad := _duel(200, 0.75)
	_check_pair(good, bad)
	t.check(good.won and good.hp > 0.0 and good.boss == 0.0 and good.swings > 0 and good.dodges > 0,
			"the careful player rolls, swings and wins with the blade")
	t.check(bad.lost and bad.hp == 0.0 and bad.boss > 0.0 and bad.swings > 0 and bad.taken > 0.0,
			"the careless player fights and falls to the Proprietor")
	_check_turret(_turret(300, false, false))
	_check_turret(_turret(301, true, false))
	_check_turret(_turret(304, false, true))
	t.finish(self)
