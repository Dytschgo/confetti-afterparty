extends "res://verify/focused/works_shots.gd"
## The four locks as the player sees them, the plate with the shots, and the
## question at the detonator, at 1920x1080 and 3440x1440.
##   [--only=<label part>] [--big] (largest text) [--reduced] (assisted timing)
const Lock = preload("res://game/factory/valley/lock.gd")


func _run() -> void:
	await _enter()
	valley.set_physics_process(false)
	valley.spoken = false
	if "--big" in OS.get_cmdline_user_args():
		Options.change(self, host._settings, "text_size", 1.3)
	for i in 4:
		await _lock_at(i)
	valley.collected_confetti = 49_000_000
	await _place("price", valley.Layout.SQUARE + Vector3(0, 0, 2.6))
	valley._interact()
	await _place("said", valley.player_pos)
	valley.collected_confetti = 100_000_000
	valley._notice = ""
	await _place("full", valley.Layout.STAND + Vector3(0, 0, 8))
	quit()


func _both(label: String) -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(3440, 1440)]:
		DisplayServer.window_set_size(size)
		await create_timer(0.25).timeout
		valley._update_hud()
		await _shot("%s_%d" % [label, size.x], 0.1)


func _place(label: String, at: Vector3) -> void:
	if not only.is_empty() and not label.contains(only):
		return
	valley.player_pos = at
	valley._yaw = 0.0
	valley._pitch = -0.02
	valley._velocity = Vector3.ZERO
	valley._look()
	valley._update_hud()
	await _both(label)


func _lock_at(i: int) -> void:
	valley.phase = "explore"
	var site = valley.world.factories[i]
	valley.player_pos = site.position + valley.Mill.TRUNK
	valley._interact()
	valley.player_pos = site.position + valley.Mill.CORE + Vector3(0.6, 0, 1.9)
	valley._yaw = 0.3
	valley._pitch = -0.2
	valley._dial = -1
	valley._interact()
	for n in 45:
		valley._physics_process(1.0 / 60.0)
	# One pin in, the second under way.
	valley._lock.hits = 1
	valley._keys[KEY_E] = i < 2
	if i == 1:
		valley._lock._base = 4.0
		valley._lock._hand = 4.0
		valley._press_lock()
	for n in (75 if i == 0 else 50):
		valley._physics_process(1.0 / 60.0)
		if i == 0:
			valley._keys[KEY_E] = valley._lock._flow < 0.68
	await _both("lock%d" % i)
	valley._keys.erase(KEY_E)
	valley._arm(site)
