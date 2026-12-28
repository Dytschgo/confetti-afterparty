extends "res://verify/focused/boss_build.gd"
## Spread the six tiers across the six Ultras. The shared combat pass also
## casts Annihilator and Solar Guillotine outside a recovery opening.


func _initialize() -> void:
	t.case_name = "boss-loadouts"
	frame_rates = [60]
	super._initialize()


func _opening_trials(b: Boss, belt: Belt, id: String, fps: int) -> void:
	var tier := Build.ULTRAS.find(id) + 1
	var rank: int = [0, 0, 1, 1, 1, 2][tier - 1]
	_trial(b, belt, id, tier, rank, fps, true)
