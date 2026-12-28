extends Control
## One read-only caption lane for hotel and connected venues. The audio
## players own timing. An already queued line must never caption the current one.
const Controls = preload("res://game/controls.gd")
const Options = preload("res://game/options.gd")
const Metal = preload("res://ui/ui_theme.gd")
const Cleaner = preload("res://game/cleaner_voice.gd")
const Narration = preload("res://game/narrator_voice.gd")
const Gallery = preload("res://game/campaign/gallery_voice.gd")

# Transcripts in assets/audio/night_shift and assets/audio/narrator.
const CLEANER := {
	&"start":"One room, they said. Sure.",
	&"dance":"What happened in here?",
	&"vacuum":"Small vacuum. Big hotel. Great.",
	&"skate":"A disco skate. Of course.",
	&"remote":"Fan remote. Better work.",
	&"fan":"There we go. Finally some help.",
	&"ending":"Floor's clean. Nobody touch anything.",
	&"bark_shoes":"It's in my shoes.",
	&"bark_foil":"Who buys this much foil?",
	&"bark_more":"Still finding more.",
	&"bark_invoice":"Not on my invoice.",
	&"bark_glitter":"Yeah, sure, leave the glitter.",
	&"bark_moving":"Just keep moving.",
	&"bark_confetti_tip":"They tip in confetti now. Cute.",
	&"bark_cheap_gin":"Smells like cheap gin and bad decisions.",
	&"bark_champagne":"Champagne budget. Zero common sense.",
	&"bark_touch_up":"Management called this a light touch-up.",
	&"bark_overtime":"Overtime doesn't cover whatever this sticky stuff is.",
	&"bark_sparkle":"I'm billing them by the sparkle.",
}
const INTROS := [
	"The Sunrise Ballroom. One million pieces. Our cleaner, alas, has only one pair of hands.",
	"In the Winter Garden, the confetti is evergreen. His patience is deciduous.",
	"Ocean Terminal. The last ship is waiting. Sadly, he's loading it.",
	"The Neon Arena. A capacity crowd has left him a little something.",
	"The Orbital Pavilion. Even here, he cannot escape the night shift.",
	"The Aurora Grand Finale. He seems to think that means he can go home.",
	"The Ember Foundry. Watch closely as his last shred of patience evaporates.",
	"The Tidal Observatory. The tide goes out. The overtime rolls in.",
	"Midnight Express. A hundred million pieces. And there goes his train.",
]
const BODY_WIDTH := 520
# Fixed: larger letters take more lines, or they would reach the centre panel.
const SIDE_WIDTH := 275.0
const FONT_SIZE := 18
const HUD_CLEARANCE := 86
# The vacuum is held right of the centre, so a caption in play ends left of it.
const TOOL_GAP := 10
const EDGE := 22
# The gallery paintings, left to right in Gallery.ORDER. Loaded on the first
# gallery caption only, so no other venue or startup path depends on it.
const PAINTINGS := "res://assets/scale/incident.png"
const PICTURE := 25
const SUBJECTS := [
	"Goose bellhop holding a gold party popper",
	"Startled cat losing a monocle in the confetti",
	"Bulldog cleaner in a party hat holding a broom",
]

var _lane := VBoxContainer.new()
var _report := false
var _indent := 0
var _width := SIDE_WIDTH
var _activity := false
var _guide: Control
var _aside := false
var _clearance := HUD_CLEARANCE

var plate := PanelContainer.new()
var picture := PanelContainer.new()
var speaker := Label.new()
var line := Label.new()
var _canvas := TextureRect.new()
var _paintings: Texture2D
var _stream: AudioStream
var _dismissed := ""

## The line as it was given, before the keys of the player went in.
var _given := ""

func _init() -> void:
	name = "ShiftSubtitles"
	add_to_group(Controls.PROMPTS)
	add_to_group(&"shift_subtitles")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_lane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lane.alignment = BoxContainer.ALIGNMENT_END
	add_child(_lane)
	_lane.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lane.offset_bottom = -HUD_CLEARANCE
	_side()
	var ink := Metal.A.glass("tool_plate",[11,4,11,4])
	ink.top.a = 0.76
	ink.bottom.a = 0.76
	ink.line_top.a = 0.3
	ink.line_bottom.a = 0.2
	plate.name = "SubtitlePlate"
	plate.add_theme_stylebox_override("panel",ink)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lane.add_child(plate)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",9)
	plate.add_child(row)
	# A gallery line shows a small framed copy of the painting it is about, so
	# a queued line never reads as a caption for the one just hung.
	var frame := StyleBoxFlat.new()
	frame.bg_color = Metal.SHADE
	frame.set_border_width_all(1)
	frame.border_color = Metal.AMBER
	frame.set_content_margin_all(1)
	picture.name = "Painting"
	picture.add_theme_stylebox_override("panel",frame)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.hide()
	row.add_child(picture)
	_canvas.name = "Canvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_canvas.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_canvas.custom_minimum_size = Vector2(PICTURE,PICTURE)
	picture.add_child(_canvas)
	speaker.name = "Speaker"
	line.name = "Dialogue"
	for label: Label in [speaker,line]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font",Metal.font(700 if label==speaker else 500))
		label.add_theme_font_size_override("font_size",FONT_SIZE)
		label.add_theme_color_override("font_color",Metal.AMBER if label==speaker else Metal.IVORY)
		row.add_child(label)
	line.add_theme_constant_override("line_spacing",-1)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hide()

func _ready() -> void:
	# The overlay and HUD share logical canvas units on separate layers.
	# Keep the caption low until the station meter or a tall prompt needs room.
	var parent := get_parent()
	var overlay := parent.get_parent()
	var hud: Node = overlay.hud if overlay is CanvasLayer and "hud" in overlay else parent
	if not hud:
		return
	var cluster := hud.find_child("PromptCluster",true,false) as Control
	if cluster:
		cluster.resized.connect(_fit_above.bind(cluster))
		_fit_above(cluster)

func _fit_above(cluster: Control) -> void:
	# The HUD reserves 20 px below this stack. Keep 14 px between the plates.
	_clearance = maxi(HUD_CLEARANCE,ceili(cluster.size.y)+34)
	if not _report and not _activity:
		_lane.offset_bottom = -_clearance

## The Works have a second row under the bag: the shots for the fight.
func lift(clearance: int) -> void:
	_clearance = clearance
	_lane.offset_bottom = -_clearance

# A game has its goal at the top centre, its board in the middle and its
# controls below. Only the space under its name plate at the left is free.
## `top` is where the space under the name plate begins, `indent` what a game
## keeps for itself at the left edge.
## `width` is the longest line there.
func set_activity(enabled: bool, top := 96, indent := 0, width := SIDE_WIDTH) -> void:
	if enabled==_activity:
		return
	_activity = enabled
	_indent = indent if enabled else 0
	_width = width if enabled else SIDE_WIDTH
	clear()
	_lane.alignment = BoxContainer.ALIGNMENT_BEGIN if enabled else BoxContainer.ALIGNMENT_END
	_lane.offset_top = top if enabled else 0
	_lane.offset_bottom = 0 if enabled else -_clearance
	_side()

## Above the playfield the whole left half is free. Rewrap any sentence
## still playing when the scope opens, keeping its font size and timing.
func fit_above_playfield(viewport: Viewport, top: int) -> void:
	if not _activity or get_viewport() != viewport:
		return
	_lane.offset_top = top
	_width = BODY_WIDTH
	controls_changed()

## Only the plate changes canvas. The original lane keeps the exact placement
## for this game and the audio player keeps ownership of the current sentence.
func set_guide(guide: Control = null) -> void:
	if _guide == guide:
		return
	if _guide:
		_guide.tree_exiting.disconnect(set_guide)
		visibility_changed.disconnect(_sync_guide)
	_guide = guide
	if _guide:
		_guide.tree_exiting.connect(set_guide)
		visibility_changed.connect(_sync_guide)
		_sync_guide()
		plate.reparent(_guide.captions, false)
	else:
		plate.reparent(_lane, false)
	_side()
	controls_changed()

func _sync_guide() -> void:
	_guide.captions.visible = is_visible_in_tree()

## Something on the floor straight ahead wants to be seen: captions go left.
func set_aside(enabled: bool) -> void:
	if enabled==_aside:
		return
	_aside = enabled
	clear()
	_side()

func _side() -> void:
	var left := _activity or _aside
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if _report or _guide else Control.SIZE_SHRINK_BEGIN if left else Control.SIZE_SHRINK_END
	_lane.anchor_right = 1.0 if _report else 0.5
	_lane.offset_left = 0 if _report else EDGE+_indent+_beside()
	_lane.offset_right = 0 if _report else -TOOL_GAP

# On a very wide screen the left edge is far from what the player looks at.
func _beside() -> float:
	if _activity or not _aside:
		return 0.0
	return maxf(0.0,(size.x-size.y*16.0/9.0)*0.5)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_side()
		if _guide or (_activity and _width == BODY_WIDTH):
			controls_changed()

# On a room report, use the clear strip below the live travel buttons.
# Keep the current sentence on one line when the extra width allows it.
func set_report(enabled: bool) -> void:
	if enabled == _report:
		return
	_report = enabled
	clear()
	_lane.offset_bottom = -7 if enabled else -_clearance
	_side()
	z_index = 1 if enabled else 0

func clear() -> void:
	if not visible and _stream==null and speaker.text.is_empty() and line.text.is_empty():
		return
	_stream = null
	hide()
	speaker.text = ""
	line.text = ""
	_show_painting(-1)

func dismiss_gallery(gallery: Gallery) -> void:
	# A new prompt may retire a silent fallback, never a still-spoken line.
	if gallery and gallery.is_speaking():
		return
	_dismissed = gallery.caption() if gallery else ""
	if not _dismissed.is_empty() and line.text==Controls.say(_dismissed):
		clear()

func painting() -> int:
	return int(picture.get_meta("index",-1)) if picture.visible else -1

func _show_painting(index: int) -> void:
	if index>=0 and _paintings==null and ResourceLoader.exists(PAINTINGS):
		_paintings = load(PAINTINGS) as Texture2D
	if index<0 or _paintings==null:
		picture.hide()
		picture.remove_meta("index")
		_canvas.texture = null
		_canvas.accessibility_name = ""
		return
	var side := float(_paintings.get_height())
	var crop := AtlasTexture.new()
	crop.atlas = _paintings
	crop.filter_clip = true
	crop.region = Rect2(index*side,0,side,side)
	_canvas.texture = crop
	_canvas.accessibility_name = SUBJECTS[index]
	picture.set_meta("index",index)
	picture.show()

func _show_line(who: String, words: String, clip: AudioStream = null, painting_index := -1) -> void:
	_stream = clip
	_given = words
	words = Controls.say(words)
	if words==line.text and who==speaker.text and visible and painting_index==painting():
		return
	_show_painting(painting_index)
	speaker.text = who
	line.text = words
	var px := roundi(FONT_SIZE*Options.text)
	for label: Label in [speaker,line]:
		label.add_theme_font_size_override("font_size",px)
	var width := line.get_theme_font("font").get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var most := 1040.0 if _report or _guide else _width if _activity or _aside else BODY_WIDTH*Options.text
	if not _report:
		# Name, margins and picture share the lane with the words.
		var beside := speaker.get_minimum_size().x+9+22+(PICTURE+13 if picture.visible else 0)
		var available := size.x*0.5-EDGE-TOOL_GAP
		if _guide:
			available = size.x-2.0*maxf(EDGE,_guide.caption_inset)
		most = minf(most,maxf(160.0,available-beside))
	if width+3>most:
		# Even lines read better than one last word on its own.
		most = minf(most,maxf(width/ceilf(width/most)*1.14,most*0.6))
	line.custom_minimum_size.x = ceilf(minf(width+3,most))
	show()

## The player took up the controller or chose a text size while somebody speaks.
func controls_changed() -> void:
	if not visible or line.text.is_empty():
		return
	line.text = ""
	_show_line(speaker.text,_given,_stream,painting())

func _playing(player: AudioStreamPlayer) -> bool:
	return player!=null and player.playing and not player.stream_paused and player.stream!=null

func update_voices(enabled: bool, cleaner: Cleaner, narrator, gallery: Gallery = null) -> void:
	if not enabled:
		clear()
		return
	var caption := gallery.caption() if gallery else ""
	if caption!=_dismissed:
		_dismissed = ""
	# A muted gallery line holds its own caption for MISSING_HOLD without
	# setting current_id. The clip from a previous placement can still be loaded.
	if not caption.is_empty() and gallery.active and caption!=_dismissed and (gallery.is_speaking() or gallery.caption_left>0.0):
		for id in Gallery.ORDER:
			var entry: Dictionary = Gallery.LINES[id]
			if entry.text==caption:
				# The picture follows the sentence being spoken, not the last hung.
				_show_line("Cleaner" if entry.speaker==&"cleaner" else "Narrator",caption,null,Gallery.ORDER.find(id))
				return
	var voice: AudioStreamPlayer = narrator.speaker if narrator is Narration else narrator
	if _playing(voice):
		if voice.stream==_stream:
			return
		if narrator is Narration:
			for id in Narration.ORDER:
				if narrator.streams.get(id)==voice.stream:
					_show_line("Narrator",Narration.LINES[id].text,voice.stream)
					return
			var nstory: String = narrator.story_caption()
			if not nstory.is_empty():
				_show_line("Narrator",nstory,voice.stream)
				return
			var narrator_id := StringName(voice.stream.resource_path.get_file().get_basename())
			var extra_caption := Narration.caption_for(narrator_id)
			if not extra_caption.is_empty():
				_show_line("Narrator",extra_caption,voice.stream)
				return
		else:
			# Check the imported path only on a new intro. Avoid keeping all
			# nine recordings resident when the player visits a single venue.
			for i in INTROS.size():
				if voice.stream.resource_path==Narration.AUDIO_DIR+"tour_%d.mp3"%i:
					_show_line("Narrator",INTROS[i],voice.stream)
					return
	if narrator is Narration:
		var silent_nstory: String = narrator.story_caption()
		if not silent_nstory.is_empty():
			_show_line("Narrator",silent_nstory)
			return
	if cleaner and _playing(cleaner.speaker):
		var clip := cleaner.speaker.stream
		if clip==_stream:
			return
		for bank in [Cleaner.EVENTS,Cleaner.BARKS]:
			var id = bank.find_key(clip)
			if id!=null:
				var words: String = str(CLEANER.get(id, Cleaner.caption_for(id)))
				if not words.is_empty():
					_show_line("Cleaner",words,clip)
				return
		var cstory: String = cleaner.story_caption()
		if not cstory.is_empty():
			_show_line("Cleaner",cstory,clip)
			return
		var cleaner_id := StringName(clip.resource_path.get_file().get_basename())
		var extra_caption := Cleaner.caption_for(cleaner_id)
		if not extra_caption.is_empty():
			_show_line("Cleaner",extra_caption,clip)
			return
	if cleaner:
		var silent_cstory: String = cleaner.story_caption()
		if not silent_cstory.is_empty():
			_show_line("Cleaner",silent_cstory)
			return
	clear()
