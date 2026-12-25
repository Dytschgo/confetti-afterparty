extends SceneTree
## Floor survey of the Aurora hall: paper, held paper, bare floor. Prints
## amounts per step and writes a top view. --out=<png>
const Field = preload("res://game/scale/field.gd")
func _initialize() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	var f := Field.new()
	f.setup_hall(5,0,{},true,true)
	print("grid %dx%d min %.1f %.1f rise %.8f total %d floor %d held %d" % [f.cols,f.rows,f.min_x,f.min_z,f.rise,f.total,f.floor_left(),f.held_count])
	var cols := 0
	var hi := 0.0
	var top := []
	for c in f.cell_count:
		if f.first[c+1] > f.first[c]: cols += 1
		hi = maxf(hi,f.remaining[c]*f.rise)
	print("columns %d highest now %.2f" % [cols,hi])
	for i in f.recipe.COLUMNS.size():
		print("column %d depth now %.2f, stand %s" % [i,f.height(f.recipe.COLUMNS[i]),f.paths.stance(f.recipe.COLUMNS[i])])
	for w in f.waves:
		var n := 0
		for v in f._held[w]: n += v
		print("wave %d %.2fM trigger %.3f" % [w,n/1e6,f.recipe.trigger(w)])
	for z in [8,7,6,5,4,3,2,1,0,-2,-4,-6,-8,-9]:
		var line := "z %3d: " % z
		for x in [-8,-6,-4,-2,-1,0,1,2,4,6,8]:
			line += "%5.2f" % f.height(Vector2(x,z))
		print(line)
	if out:
		var im := Image.create_empty(f.cols,f.rows*3,false,Image.FORMAT_RGB8)
		for w in 3:
			for c in f.cell_count:
				var v := Color(0.05,0.05,0.12) if f.first[c+1]==f.first[c] else Color.from_hsv(0.62-0.6*clampf(f.remaining[c]*f.rise/3.0,0,1),0.8,0.25+0.7*clampf(f.remaining[c]*f.rise/3.0,0,1))
				im.set_pixel(c%f.cols,c/f.cols+w*f.rows,v)
			if f.waves and w<2:
				var t := Time.get_ticks_usec()
				OS.delay_msec(400)
				t = Time.get_ticks_usec()
				# Clear, then drop the next load alone.
				for c in f.cell_count: f.remaining[c]=0
				f.release_wave()
				print("release %.1f ms" % ((Time.get_ticks_usec()-t)/1000.0))
				f.land(1.0)
		im.resize(f.cols*2,f.rows*6,Image.INTERPOLATE_NEAREST)
		im.save_png(out)
	quit()
