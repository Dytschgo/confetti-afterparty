extends Control
## The three active skills on the lower right shelf, as the medallions of the
## Skills page. A lit ring is ready, a gold one is running, and a grey one fills
## while the skill rests. The passives that run right now stand beside them.
const Belt = preload("res://game/campaign/ability_belt.gd")
const HUD = preload("res://ui/hud.gd")
const Ring = preload("res://game/campaign/skill_ring.gd")
const Controls = preload("res://game/controls.gd")
const Options = preload("res://game/options.gd")
const P = preload("res://ui/ui_theme.gd")
const Glow = preload("res://ui/afterglow.gd")
## Measured from the middle of a medallion.
const RADIUS := 25.0
const KEY_AT := Vector2(18,18)
const TIME_AT := Vector2(0,10)
const PAUSE_BARS := [Rect2(-5,-13,4,12),Rect2(1,-13,4,12)]
## Passives stand left of the shelf, clear of the prompt in the middle.
const SMALL := 16.0
const PER_ROW := 3
## A passive that works in one stroke stays in view this long.
const SHOWN := 2.5
var belt: Belt
var cues := preload("res://ui/passive_cues.gd").new()
var _state := []
var _passives := []
var _strokes := {}
var _elapsed := 0.0
var _stow_c := false
var _stow_x := false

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
	add_child(cues)
	_refresh()

## An activation comes from the committed pickup or timer, never from reading
## the saved cooldowns. A passive may have just woken an empty shelf.
func notify_passive(id: String, quiet := false) -> void:
	if not belt or not belt.ring or id not in Ring.PASSIVES:
		return
	if not Ring.DURATION.has(id):
		_strokes[id] = true
	_refresh()
	cues.play(id, quiet)

func clear_passives() -> void:
	cues.clear()
	if not _strokes.is_empty():
		_strokes.clear()
		_refresh()

static func _key(i: int) -> String:
	return Controls.label(Belt.SOCKET_KEYS[i])

func controls_changed() -> void:
	# The spoken name carries the keys too.
	_state.clear()
	_refresh()
	queue_redraw()

func _process(delta: float) -> void:
	# Empty sockets hide the shelf between passive triggers. Keep the
	# carriage's stowed shelf hidden even if a timer is still running.
	if not belt or (not is_visible_in_tree() and (not belt.ring or _stow_c or belt.effects.waits.is_empty())):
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
	var running := _running()
	get_parent().visible = not running.is_empty() or _state.any(func(s): return s.level > 0)
	if running != _passives:
		_passives = running
		changed = true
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
		for passive: Array in _passives:
			summary.append(Glow.skill_name(passive[0]) + " active")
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

## Passives at work now: [id, part left, seconds left]. The last is 0 for a stroke.
func _running() -> Array:
	var out := []
	if not belt.ring:
		return out
	for id: String in Ring.PASSIVES:
		var s := belt.passive_status(id)
		if not s.level or s.ready:
			_strokes.erase(id)
			continue
		if s.active_seconds > 0.0:
			out.append([id,s.active_seconds/float(Ring.DURATION[id]),ceili(s.active_seconds)])
		elif _strokes.has(id):
			# A stroke has no ongoing effect. Restoring its wait or changing
			# rank must not make a fresh mark appear on the shelf.
			if Ring.CLEAN_WAIT[s.level]-s.seconds < SHOWN:
				out.append([id,1.0,0])
			else:
				_strokes.erase(id)
	return out

## The text setting counts here too, as far as a word fits its medallion.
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
	draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,5,P.SHADE)
	draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

func center(i: int) -> Vector2:
	return ((HUD.WELLS[i] as Rect2).get_center()*size).round()

func _ring(at: Vector2, r: float, part: float, color: Color, wide: float) -> void:
	draw_arc(at,r,0,TAU,56,Color("33646a"),wide,true)
	if part > 0.0:
		draw_arc(at,r,-PI*0.5,-PI*0.5+TAU*minf(part,1.0),56,color,wide,true)

func _draw() -> void:
	for i in _state.size():
		_medal(i,_state[i])
	for i in _passives.size():
		var passive: Array = _passives[i]
		# A second row lets all three timers stay visible through a chain.
		var at := Vector2(-SMALL-8.0-(i%PER_ROW)*(SMALL*2.0+5.0),size.y-SMALL-3.0)
		if i >= PER_ROW:
			at.y -= SMALL*2.0+4.0
		Glow.glow(self,at,SMALL*1.7,Color(P.AMBER,0.3))
		Glow.face(self,at,SMALL-1.0,passive[0])
		_ring(at,SMALL,passive[1],P.AMBER,2.0)
		if passive[2]:
			_text(at+Vector2(0,SMALL-6.0),str(passive[2]),14,P.GOLD)

func _medal(i: int, s: Dictionary) -> void:
	var at := center(i)
	if not s.level:
		draw_circle(at,RADIUS,Color(P.GRAPHITE_DEEP,0.6),true,-1.0,true)
		for n in 18:
			draw_arc(at,RADIUS,TAU*n/18.0,TAU*(n+0.55)/18.0,5,Color(P.HINT,0.6),1.3,true)
		return
	var id := str(s.get("id",Belt.IDS[i]))
	var lit: bool = s.ready or s.active
	var tone := P.AMBER if s.active else (P.TEAL_LIGHT if s.ready else P.STEEL)
	if lit:
		Glow.glow(self,at,RADIUS*1.5,Color(tone,0.34))
	Glow.face(self,at,RADIUS-1.5,id,lit)
	if not lit or s.paused:
		draw_circle(at,RADIUS-1.5,Color(P.SHADE,0.62),true,-1.0,true)
	_ring(at,RADIUS,1.0 if s.ready and not s.active else float(s.fraction),tone,2.6)
	var words := readout(s)
	if s.paused:
		# The frozen ring and the seconds stay; only the picture gives way.
		for bar: Rect2 in PAUSE_BARS:
			draw_rect(Rect2(at+bar.position,bar.size),P.AMBER)
		_text(at+TIME_AT,words,14,P.GOLD)
	elif lit:
		if words:
			_text(at+TIME_AT,words,15,P.GOLD if s.active else P.TEAL_LIGHT)
	elif s.pulls_needed:
		_text(at+Vector2(0,-6),words,18,P.IVORY)
		# The ring is narrow this far down: one short word has room.
		_text(at+TIME_AT,"pull" if s.pulls_needed==1 else "pulls",11,P.STEEL_LIGHT,32.0)
	else:
		_text(at+Vector2(0,-1),words,19,P.IVORY)
	var key := _key(i)
	Glow.key(self,at+KEY_AT,key,11 if key.length()<3 else 9,tone)
