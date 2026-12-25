extends SceneTree
## How much paper lies in the Works, and how long it takes to pile up.
const Architecture = preload("res://game/factory/valley/valley_architecture.gd")
const Paper = preload("res://game/factory/valley/valley_paper.gd")


func _initialize() -> void:
	var world := Architecture.new()
	var at := Time.get_ticks_usec()
	world.build(false, false)
	print("WALLS ms=%.0f" % ((Time.get_ticks_usec() - at) / 1000.0))
	var paper := Paper.new()
	at = Time.get_ticks_usec()
	paper.build(false)
	print("PILES ms=%.0f" % ((Time.get_ticks_usec() - at) / 1000.0))
	for part in paper.floors:
		var columns := 0
		var volume := 0.0
		var tallest := 0.0
		for n in part.field.remaining:
			if n:
				columns += 1
				volume += n * part.field.rise * 0.01
				tallest = maxf(tallest, n * part.field.rise)
		print("PAPER up=%.0f columns=%d pieces=%d volume=%.1f m3 tallest=%.2f m" % [part.up, columns, part.field.live_count, volume, tallest])
	paper.free()
	world.free()
	quit()
