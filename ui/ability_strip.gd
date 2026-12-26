extends Control
## One shared lower-right shelf. The existing metal plate supplies the wells.
const Belt = preload("res://game/campaign/ability_belt.gd")
const HUD = preload("res://ui/hud.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const ROMAN := ["","I","II","III","IV","V","VI","VII","VIII","IX","X"]
const Controls = preload("res://game/controls.gd")
const Options = preload("res://game/options.gd")
const Cyan := Color("69f4de")
const Gold := Color("ffcc6b")
const White := Color("fff3df")
const Waiting := Color("a9bdbb")
const Shade := Color("111b1e")
var belt: Belt
var _state := []
var _elapsed := 0.0
var _stow_c := false
var _stow_x := false
const PAUSE_BARS := [Rect2(-4,-11,3,9),Rect2(1,-11,3,9)]

# Region is transient. A resumed scene always derives it from the new pose,
# including when the saved timers came from a different attachment.
func set_stowed(away: bool, mounted: bool) -> void:
	if _stow_c == away and _stow_x == (away or mounted):
		return
	_stow_c = away
	_stow_x = away or mounted
	_refresh()

# Overdrive and Easy Empty share intake time. Mounted rollers can
# still use both, even though Magnet is stowed.
func intake_paused() -> bool:
	return _stow_c

func setup(hud: HUD, model: Belt) -> void:
	belt = model
	name = "SkillWells"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(Controls.PROMPTS)
	for child in hud.relic_panel.get_children():
		if child is Control:
			child.hide()
	hud.relic_panel.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_refresh()

static func _key(i: int) -> String:
	return Controls.label(Belt.SOCKET_KEYS[i])

func controls_changed() -> void:
	# The spoken name carries the keys too.
	_state.clear()
	_refresh()
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_elapsed += delta
	if _elapsed >= 0.05:
		_elapsed = 0.0
		_refresh()

func _refresh() -> void:
	var changed := false
	for i in 3:
		# Each well shows whatever is bound to its key, built-in or plug-in.
		var id := belt.equipped_id(i)
		var status := belt.slot_at(i)
		# While Shockwave rests its ring shows the wait, as for every skill.
		if id=="shock" and status.level and status.seconds>1.0:
			status.fraction = 1.0-status.seconds/belt.shock_rest()
		status.paused = status.active and ((id=="overdrive" and _stow_c) or (id=="magnet" and _stow_x))
		if i >= _state.size():
			_state.append(status)
			changed = true
		elif _state[i] != status:
			_state[i] = status
			changed = true
	get_parent().visible = _state.any(func(s): return s.level > 0)
	if changed:
		var summary := PackedStringArray()
		for i in _state.size():
			var s: Dictionary = _state[i]
			if s.level:
				var status := readout(s)
				if s.pulls_needed:
					# Both have to be over: the seconds and the pulls.
					if s.seconds > 1.0:
						status += " and %d" % s.pulls_needed
					status += " pull" if s.pulls_needed==1 else " pulls"
				elif s.active:
					status += " paused" if s.paused else " active"
				elif s.ready:
					status = "ready" if status.is_empty() else status+" ready"
				else:
					status += " cooldown"
				summary.append(_key(i) + " " + status)
		accessibility_name = ", ".join(summary)
		queue_redraw()

# A spent Q can have both a short inter-shot lockout and missing pulls.
# Show the pulls while any are missing, since waiting alone won't charge it.
static func readout(s: Dictionary) -> String:
	if s.pulls_needed:
		return str(s.pulls_needed)
	if s.active or s.seconds > 0:
		var remaining: float = s.active_seconds if s.active else s.seconds
		return str(maxi(1,ceili(remaining-Belt.EPS)))+"s"
	return "×2" if s.charges > 1 else ""

## The text setting counts here too, as far as a word fits its well.
func _px(value: String, font_size: int, room := 44.0) -> int:
	var font := get_theme_font("font","HudKey")
	var px := roundi(font_size*Options.text)
	while px > font_size and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > room:
		px -= 1
	return px

func _text(center: Vector2, value: String, font_size: int, color: Color, room := 44.0) -> void:
	var font := get_theme_font("font","HudKey")
	font_size = _px(value,font_size,room)
	var w := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var baseline := (font.get_ascent(font_size)-font.get_descent(font_size))*0.5
	var at := (center+Vector2(-w*0.5,baseline)).round()
	draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,3,Shade)
	draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

func _skill(i: int) -> String:
	return str(_state[i].get("id",Belt.IDS[i])) if i < _state.size() else Belt.IDS[i]

func _icon(i: int, p: Vector2, color: Color) -> void:
	var id := _skill(i)
	var tex := Skills.icon_texture(id)
	if tex:
		draw_texture_rect(tex,Rect2(p-Vector2(12,12),Vector2(24,24)),false,color)
		return
	match id:
		"shock":
			draw_arc(p,8,-0.4,PI+0.8,18,color,1.8,true)
			draw_arc(p,8,PI+1.3,TAU-0.9,12,color,1.8,true)
			draw_circle(p,3.5,color,false,1.7,true)
		"overdrive":
			for x in [-7,0]:
				draw_polyline(PackedVector2Array([p+Vector2(x,-6),p+Vector2(x+6,0),p+Vector2(x,6)]),color,2.4,true)
		"magnet":
			draw_arc(p,7,0,PI,16,color,3.7,true)
			for x in [-7,7]:
				draw_line(p+Vector2(x,0),p+Vector2(x,-6),color,3.7,true)
		"annihilator":
			_sigil(p,color)
		_:
			draw_circle(p,7,color,false,1.8,true)
			draw_circle(p,2.5,color)

# Six-point star (two interlocked triangles) inside two arcane rings.
func _sigil(p: Vector2, color: Color) -> void:
	draw_circle(p,9.5,Color(color,0.55),false,1.2,true)
	draw_circle(p,7.5,color,false,1.4,true)
	for turn in [-PI*0.5,PI*0.5]:
		var tri := PackedVector2Array()
		for k in 4:
			tri.append(p+Vector2.from_angle(turn+k*TAU/3.0)*7.0)
		draw_polyline(tri,color,1.5,true)
	for k in 6:
		draw_circle(p+Vector2.from_angle(-PI*0.5+k*TAU/6.0)*9.5,1.1,color)
	draw_circle(p,1.6,color)

func _draw() -> void:
	for i in _state.size():
		var s: Dictionary = _state[i]
		var well: Rect2 = HUD.WELLS[i]
		var center := well.get_center()*size
		if not s.level:
			draw_arc(center+Vector2(0,-1),5,PI,TAU,14,Color("7c898a"),2,true)
			draw_rect(Rect2(center-Vector2(7,1),Vector2(14,9)),Color("7c898a"))
			continue
		# Inset to leave the upper left of the 50 x 48 well for the key.
		var key_at := center+Vector2(-18,-17)
		center += Vector2(2,1)
		var r := minf(size.x*well.size.x,size.y*well.size.y)*0.397
		var id := _skill(i)
		var plugin := Skills.is_plugin(id)
		var ready_tint: Color = Skills.spec(id).get("accent",Cyan) if plugin else Cyan
		var color := Gold if s.active else (ready_tint if s.ready else White)
		var end := -PI*0.5+TAU*float(s.fraction)
		var text := readout(s)
		draw_arc(center,r,0,TAU,48,Color("475254"),2.5,true)
		if s.ready or s.active:
			draw_circle(center,r,Color(color,0.08),true,-1,true)
			draw_arc(center,r,-PI*0.5,end,48,Color(color,0.16),7,true)
			if s.paused:
				# Replace only the attachment pictogram. Keep the hotkey,
				# frozen gold fraction and remaining seconds in place.
				for bar: Rect2 in PAUSE_BARS:
					draw_rect(Rect2(center.round()+bar.position,bar.size),Color(Gold,0.88))
			else:
				_icon(i,center if text.is_empty() else center+Vector2(0,-6),color)
			if text:
				_text(center+Vector2(0,9),text,12,color)
			elif plugin and s.ready and not s.paused:
				# Stage badge at the bottom of the well, clear of the sigil.
				var stage := int(s.get("stage",s.level))
				_text(center+Vector2(0,r-4),ROMAN[clampi(stage,0,ROMAN.size()-1)],9,color)
		elif s.pulls_needed:
			_icon(i,center+Vector2(0,-5),Color(White,0.2))
			_text(center+Vector2(0,-4),text,14,Color("d3dede"))
			var pulls := "pull" if s.pulls_needed==1 else "pulls"
			# The ring is narrow this far down: one short word has room.
			_text(center+Vector2(0,9),pulls,10,Color("b9cccc"),30.0)
		else:
			# Built like the running skill beside it: symbol above, seconds
			# below, and a ring that fills until it is ready again.
			_icon(i,center+Vector2(0,-6),Color(White,0.62))
			_text(center+Vector2(0,9),text,13,White)
		if s.fraction > 0.0:
			draw_arc(center,r,-PI*0.5,end,48,color if s.ready or s.active else Waiting,2.5,true)
		# A long key name is smaller and starts at the same edge, inside the frame.
		var key := _key(i)
		var px := 12 if key.length()<2 else 10
		var half := get_theme_font("font","HudKey").get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,_px(key,px)).x*0.5
		_text(Vector2(maxf(key_at.x,well.position.x*size.x+5.0+half),key_at.y),key,px,White)
