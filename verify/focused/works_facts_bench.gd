extends SceneTree
## How much paper lies in the Works, and how long its heaps take to pile up.
const Architecture = preload("res://game/factory/valley/valley_architecture.gd")
const Banks = preload("res://game/factory/valley/banks.gd")


func _initialize() -> void:
	var world := Architecture.new()
	var at := Time.get_ticks_usec()
	world.build(false, false)
	print("WALLS ms=%.0f" % ((Time.get_ticks_usec() - at) / 1000.0))
	var banks := Banks.new()
	at = Time.get_ticks_usec()
	banks.build(world, false, false)
	print("HEAPS ms=%.0f" % ((Time.get_ticks_usec() - at) / 1000.0))
	var columns := 0
	var pieces := 0
	var volume := 0.0
	var tallest := 0.0
	for bank in banks.banks:
		columns += bank.live
		pieces += bank.capacity * banks.PAPER_PER_LOAD
		volume += bank.capacity * bank.step * bank.pitch * bank.pitch
		for units in bank.loads:
			tallest = maxf(tallest, units * bank.step)
	print("PAPER heaps=%d columns=%d pieces=%d volume=%.1f m3 tallest=%.2f m" % [banks.banks.size(), columns, pieces, volume, tallest])
	banks.free()
	world.free()
	quit()
