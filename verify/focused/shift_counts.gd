extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Counts = preload("res://ui/shift_counts.gd")
const HUD = preload("res://ui/hud.gd")
var t := Fixture.new("shift-counts")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _fits(hud: HUD) -> bool:
	for label: Label in [hud.progress_pct,hud.cleaned_value,hud.progress_caption,hud.bag_value]:
		var font := label.get_theme_font("font")
		var size := label.get_theme_font_size("font_size")
		var width := font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		if width > label.size.x or label.get_line_count()!=1:
			print("Overflow ",label.text," ",width," inside ",label.size)
			return false
	# The label used to fit but crossed onto the teal tag. On the 660x116
	# source plate the common light band across glyph rows spans x 322..565.
	var base := hud.bag_panel.get_global_rect()
	var tag := hud.bag_value.get_global_rect()
	if tag.position.x<base.position.x+base.size.x*0.497-1.0 or tag.end.x>base.position.x+base.size.x*0.849+1.0:
		print("Outside ivory inset ",tag," / ",base)
		return false
	var plate := hud.progress_panel
	var count_end := hud.cleaned_value.global_position.x+hud.cleaned_value.size.x
	var pct_end := hud.progress_pct.global_position.x+hud.progress_pct.size.x
	return count_end<=plate.global_position.x+plate.size.x*0.883+1 and pct_end<hud.progress_caption.global_position.x

func _run() -> void:
	var screen := Control.new()
	screen.theme = Counts.Metal.build()
	root.add_child(screen)
	var hud := HUD.new()
	screen.add_child(hud)
	t.check(Counts.percent(1,520)=="<1%" and Counts.percent(1,100000000)=="<1%"
		and Counts.percent(0,520)=="0%" and Counts.percent(99999999,100000000)=="99%"
		and Counts.percent(100000000,100000000)=="100%","no false zero or early clear")
	t.check(Counts.pair(10000000,100000015)=="10M / 100M" and Counts.pair(51199999,51200000)=="51.1M / 51.2M"
		and Counts.pair(51200014,51200015,true)=="51.2M / 51.2M","large loads stay distinct below capacity")
	t.check(Counts.pair(7,1920)=="7 / 1,920","service progress uses its local goal")
	t.check(Counts.pair(2_999_999,3_000_000)=="2,999,999 / 3M" and Counts.pair(99_999_999,100_000_000)=="99,999,999 / 100M","last scrap has an exact numerator")
	t.check(Counts.pair(51_199_999,51_200_000,true)=="1 FREE" and Counts.pair(51_199_999,51_200_015,true)=="1 FREE"
		and Counts.pair(0,20_000_001,true)=="0 / 20,000,000" and Counts.pair(606_274,20_000_001,true)=="606,274 / 20M"
		and Counts.pair(51_100_000,51_200_015,true)=="51.1M / 51.2M","near-full across compact bucket and earned extra slots")
	for size in [Vector2(1280,720),Vector2(1920,1080)]:
		screen.size = size
		for total: int in Journey.TOTALS:
			var fits := true
			for amount in [0,1,total-1,total]:
				var s := {"total":total,"cleaned":amount,"bag":42,"capacity":100015}
				if total < 2000:
					s.mode = "play"
				hud.update(s)
				Counts.apply(hud,amount,total,42,100015)
				for i in 3:
					await process_frame
				fits = fits and hud.size==size and _fits(hud) and hud.bag_value.text=="42 / 100,015" \
					and hud.progress_caption.text==("1 LEFT" if amount==total-1 else "CLEANED") \
					and hud.cleaned_value.text.contains(" / ") and hud.progress_pct.text==Counts.percent(amount,total)
			t.check(fits,"%s plate bounds and one remaining at %d" % [size,total])
		for remaining in [1,2,999,1000,99_999,100_000]:
			var total := 100_000_000
			var clean: int = total-remaining
			var cap := 102_400_000
			Counts.apply(hud,clean,total,cap-remaining,cap)
			for i in 3:
				await process_frame
			t.check(_fits(hud) and hud.progress_pct.text=="99%" and hud.cleaned_value.text==Counts.Metal.count(clean)+" / 100M"
				and hud.progress_caption.text==("%d LEFT" % remaining if remaining < 1000 else "CLEANED")
				and hud.bag_value.text==(Counts.Metal.count(remaining)+" FREE" if remaining<100_000 else "102.3M / 102.4M")
				and hud.progress_panel.accessibility_name.ends_with(Counts.Metal.count(remaining)+" left"),
				"%s exact near clear and almost-full %d"%[size,remaining])
		# Include an observed in-play bag and the widest exact and compact cases.
		for pair in [[270779,275015,"270,779 / 275,015"],[888888,888889,"888,888 / 888,889"],
				[999998,999999,"999,998 / 999,999"],[275015,275015,"FULL 275,015"],
				[102400024,102400024,"FULL 102,400,000"],[888888,102400024,"888,888 / 102.4M"],
				[99999999,102400024,"99.9M / 102.4M"],[51200014,51200015,"51.2M / 51.2M"]]:
			hud.update({"total":100000000,"cleaned":99999999,"bag":pair[0],"capacity":pair[1]})
			Counts.apply(hud,99999999,100000000,pair[0],pair[1])
			await process_frame
			await process_frame
			t.check(_fits(hud) and hud.bag_value.text==pair[2] and hud.bag_value.get_theme_font_size("font_size")==14
					and hud.bag_value.horizontal_alignment==HORIZONTAL_ALIGNMENT_CENTER,
					"%s bag stays inside both bevels at full size %s"%[size,hud.bag_value.text])
		for data in [[8888,100000000],[88888,10000000],[888888,1000000],[100014,100015],[999999,1000000],[999999,999999],[88888888,100000000],[100000000,100000000],[51200014,51200015]]:
			Counts.apply(hud,data[0],data[1],data[0],data[1])
			for i in 3:
				await process_frame
			t.check(_fits(hud) and hud.bag_value.text.begins_with("FULL")== (data[0]==data[1])
				and hud.bag_panel.accessibility_name.ends_with(Counts.Metal.count(data[1])),
				"%s  %s / %s" % [size,hud.cleaned_value.text,hud.bag_value.text])
	screen.free()
	t.finish(self)
