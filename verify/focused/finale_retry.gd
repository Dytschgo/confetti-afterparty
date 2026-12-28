extends "res://verify/focused/finale_saves.gd"
## Refuse both checkpoints in one campaign, then retry a faster win in the same arena.

func _run() -> void:
	t.case_name = "finale-retry"
	await _run_scenarios(["retry"])
