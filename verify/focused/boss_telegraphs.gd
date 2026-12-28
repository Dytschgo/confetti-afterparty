extends "res://verify/focused/boss_fairness.gd"


func _initialize() -> void:
	t.case_name = "boss-telegraphs"
	frame_rates = [60]
	super._initialize()
