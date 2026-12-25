extends SceneTree
## Run with --headless --audio-driver Dummy --script res://verify/focused/gallery_foley.gd
const Foley := preload("res://game/scale/gallery_foley.gd")
const Gallery := preload("res://game/scale/incident_gallery.gd")
var failed := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		printerr(message)

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	run.call_deferred()

func run() -> void:
	var player := Foley.new()
	root.add_child(player)
	check(player._clips.size()==Gallery.CAPTIONS.size(),"one cue per painting")
	check(player.bus==&"World","world bus")
	var seen := {}
	for i in player._clips.size():
		var clip := player._clips[i]
		var data := clip.data
		var peak := 0
		for j in int(data.size()/2):
			peak = maxi(peak,absi(data.decode_s16(j*2)))
		check(clip.get_length()<0.9 and clip.loop_mode==AudioStreamWAV.LOOP_DISABLED,"bounded one-shot")
		check(peak>4500 and peak<32767,"audible, never clipped")
		check(data.decode_s16(0)==0 and data.decode_s16(data.size()-2)==0,"clean endpoints")
		check(not seen.has(hash(data)) and data==player._record(i).data,"distinct deterministic audio")
		seen[hash(data)] = true
		player.play_exhibit(i,0.75,false)
		check(player.stream==clip and player.playing,"inspection starts the matching cue")
		var loud := player.volume_db
		player.play_exhibit(i,0.75,true)
		check(player.volume_db < loud-9.0,"duck under commentary")
		player.play_exhibit(i,0.0,false)
		check(not player.playing,"mute")
		print("Gallery ", i," samples=",data.size()/2," peak=",peak)
	player.play_exhibit(-1,1.0,false)
	player.play_exhibit(Gallery.CAPTIONS.size(),1.0,false)
	check(not player.playing,"invalid painting stays silent")
	player.free()
	await create_timer(0.4).timeout
	print("Gallery foley failures=",failed)
	quit(1 if failed else 0)
