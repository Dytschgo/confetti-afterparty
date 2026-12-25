extends SceneTree
## Deterministic player-height route. No overhead shots, teleport or synthetic credit.
const Field = preload("res://game/scale/field.gd")
const Station = preload("res://game/scale/service_station.gd")
const Tour = preload("res://game/scale/tour.gd")

func _initialize() -> void:
	var tour := Tour.new()
	for i in Tour.TOTALS.size():
		if not run_room(tour):
			printerr("Failed room ",i," remaining ",tour.total()-tour.removed)
			quit(1)
			return
		if i < Tour.LAST and not tour.advance([2,2,0,0,1,-1,-1,-1][i]):
			quit(1)
			return
	print("STANDING ROUTE PASS")
	quit()

func run_room(tour: Tour) -> bool:
	var entry_cash := tour.cash
	var field := Field.new()
	if not field.setup(tour.total(),tour.seed_value(),{},true):
		return false
	var pos := Vector2(0,8)
	var walks := 0
	var pulses := 0
	var transfers := 0
	var spent := 0
	for tick in 20000:
		var full := tour.capacity() == tour.bin
		if full or (not field.live_count and tour.bin):
			if not (full and tour.skills[2] == 2) and not Station.in_reach(pos):
				pos = pos.move_toward(Vector2(0,8),0.34)
				if not Station.accessible(pos,true):
					return false
				walks += 1
				continue
			tour.unload()
			transfers += 1
			var price := tour.cost()
			if Station.in_reach(pos) and tour.upgrade():
				spent += price
		if not field.live_count:
			print("Room %d   %d collected   %d pulses   %d walk steps   %d transfers   %d upgrades   %.1f modeled seconds" % [
				tour.stage+1,tour.removed,pulses,walks,transfers,tour.motor,(walks+pulses)*7.0/60 + transfers + tour.motor])
			return tour.removed == tour.total() and tour.cash + spent == entry_cash + int(tour.total()/1000.0)
		var eye := Vector3(pos.x,1.64+field.footing(pos),pos.y)
		var target := field.nearest(eye)
		var dest := Vector2(target.x,target.z)
		dest = dest.clamp(Vector2(-9.7,-9.45), Vector2(9.7,9.45))
		if pos.distance_to(dest)>0.5:
			var next := pos.move_toward(dest,0.34)
			if not Station.accessible(next,true):
				return false
			walks += 1
			pos = next
			continue
		var before := field.live_count
		var n := field.pull(eye,eye.direction_to(target),mini(tour.capacity()-tour.bin,tour.power()),tour.radius(),4.5)
		if not tour.collect(n) or before-field.live_count!=n:
			return false
		pulses += 1
	return false
