extends SceneTree
## A purchase can resolve before suction exposes a pending payment in the same HUD.
const Fixture = preload("res://verify/focused/fixture.gd")
const HUD = preload("res://ui/hud.gd")
const Metal = preload("res://ui/ui_theme.gd")
var t := Fixture.new("cash-delta")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _settle() -> void:
	for i in 3:
		await process_frame

func _aligned(hud: HUD) -> bool:
	var chip := hud.delta_label.get_global_rect()
	var cash := hud.cash_panel.get_global_rect()
	var pending := hud.pending_panel.get_global_rect()
	return hud.get_global_rect().encloses(chip) and is_equal_approx(cash.end.x,chip.end.x) \
		and chip.position.y >= cash.end.y + 4 and not chip.intersects(hud.progress_panel.get_global_rect()) \
		and (not hud.pending_panel.visible or chip.position.y >= pending.end.y + 4)

func _run() -> void:
	var screen := Control.new()
	screen.theme = Metal.build()
	root.add_child(screen)
	var hud := HUD.new()
	screen.add_child(hud)
	var widths := [Vector2(1280,720),Vector2(1920,1080),Vector2(3440,1440)]
	for i in widths.size():
		screen.size = widths[i]
		hud.update({"cash":84430})
		hud.pending_panel.hide()
		await _settle()
		hud.update({"cash":11710})
		hud._delta_tween.pause()
		var first := hud.delta_label.position
		t.check(_aligned(hud) and hud.delta_label.text == "−$72,720", "purchase with empty bag at %s" % screen.size)
		hud.update({"cash":11710,"pending":73})
		hud.pending_panel.show()
		await _settle()
		t.check(hud.pending_label.text == "+$73 pending" and hud.delta_label.position == first and _aligned(hud),
			"first pickup leaves receipt still and pending unobscured at %s" % screen.size)
		hud._delta_tween.custom_step(0.4)
		t.check(_aligned(hud) and hud.delta_label.position.y > first.y, "drifting purchase chip at %s" % screen.size)
		hud.update({"cash":11783})
		hud._delta_tween.pause()
		t.check(_aligned(hud) and hud.delta_label.text == "+$73" and hud.delta_label.position.y == first.y,
			"new sale replaces purchase on the same baseline at %s" % screen.size)
		hud.pending_panel.hide()
		screen.size = widths[(i+1)%widths.size()]
		await _settle()
		t.check(_aligned(hud), "positive receipt follows resize to %s" % screen.size)
		hud.update({"cash":11783,"pending":9999999})
		hud.pending_panel.show()
		await _settle()
		t.check(_aligned(hud) and hud.delta_label.modulate.a == 1.0, "long pending plate below wallet at %s" % screen.size)
		hud._delta_tween.custom_step(1.25)
		t.check(is_zero_approx(hud.delta_label.modulate.a), "receipt fades at %s" % screen.size)
	# The campaign also stretches the 720p canvas to a 1080p viewport.
	screen.size = Vector2(1280,720)
	screen.scale = Vector2(1.5,1.5)
	hud.pending_panel.hide()
	hud.update({"cash":84430})
	await _settle()
	hud.update({"cash":11710})
	hud._delta_tween.pause()
	hud.update({"cash":11710,"pending":73})
	hud.pending_panel.show()
	await _settle()
	t.check(_aligned(hud) and hud.delta_label.get_global_rect().end.x == 1890.0,
		"1080p scaled canvas preserves the pending row and 30 px right inset")
	screen.free()
	t.finish(self)
