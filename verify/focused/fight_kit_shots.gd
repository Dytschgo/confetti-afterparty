extends "res://verify/focused/works_shots.gd"
## Real Works entrance and the player's two ways to prepare, on an isolated profile.
func _run() -> void:
	await _enter()
	valley.set_physics_process(false)
	var journey = host._campaign_journey
	# Solar completes both pairs, unlocking and fitting the two passives.
	var active := ["annihilator", "prism_ricochet", "solar_guillotine"]
	var ranks := {}
	for id in active:
		ranks[id] = Staged.Ring.PAIR_LEVEL
	if not Staged.prepare(journey, ranks) or journey.kit.belt.equipped_ids() != active \
			or journey.kit.belt.boss_passives() != ["supernova", "disco_ball"]:
		push_error("Could not prepare all five fight kit slots")
		quit(1)
		return
	valley._refresh_kit()
	var stand: Vector3 = valley.Layout.STAND
	valley._update_hud()
	await _view("bench", stand + Vector3(0, 0, 4.1), stand + Vector3(0, 1.82, 0), true)
	valley.player_pos = stand + Vector3(0, 0, 2.32)
	valley._update_hud()
	await _view("stand", valley.player_pos, stand + Vector3(0, 1.55, 0))
	valley._interact()
	await _shot("offers")
	valley.hud._shop_panel.find_child("OpenFightKit", true, false).pressed.emit()
	await _shot("kit")
	valley._resume()
	_finish_workshops(4)
	valley.collected_confetti = 34000000
	valley.player_pos = valley.Layout.SQUARE + Vector3(0, 0, 2.7)
	valley._update_hud()
	await _view("ready", valley.player_pos, valley.Layout.SQUARE + Vector3(0, 1.8, 0))
	_key(KEY_B)
	await _shot("detonator")
	_key(KEY_ESCAPE)
	host.queue_free()
	await process_frame
	quit()
