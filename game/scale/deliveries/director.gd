extends Node3D
## Runs the deliveries of one hall: waits for the floor to be nearly clean,
## announces the load, lands it column by column and tells the hall's show.
const Recipe = preload("res://game/scale/deliveries/recipe.gd")
const Show = preload("res://game/scale/deliveries/show.gd")
var host: Node3D
var show_node: Node3D
var wave := -1
var clock := 0.0

func setup(tour_host: Node3D, low: bool, calm: bool) -> void:
	host = tour_host
	show_node = Show.of(host.tour.stage)
	add_child(show_node)
	await show_node.setup(host, low, calm, host.field.released)

func active() -> bool:
	return wave >= 0

func tick(delta: float) -> void:
	var field = host.field
	if wave < 0:
		if field.released < field.waves and show_node.ready_for(field.released) and field.floor_left() <= int(field.total * field.recipe.trigger(field.released)):
			start()
		return
	clock += delta
	var length := maxf(0.1, show_node.seconds(wave))
	var t := clock / length
	if t > 0.0:
		var landed: PackedInt32Array = field.land(t)
		if not landed.is_empty():
			host.view.arrive(landed)
	show_node.advance(wave, clampf(t, -1.0, 1.0), delta)
	if t >= 1.0:
		show_node.finish(wave)
		wave = -1

## Also callable by a hall that starts its load from a lever or a machine.
func start() -> bool:
	if wave >= 0 or host.field.released >= host.field.waves:
		return false
	wave = host.field.released
	clock = -maxf(0.0, show_node.warning(wave))
	host.field.release_wave()
	host.dirty = true
	var words: String = show_node.line(wave)
	if words:
		host._message(words)
	show_node.begin(wave)
	return true
