extends Control
## A short tool readout below the sight. Never takes focus, changes the
## objective or writes to the queue used for story and collection awards.
const Finish = preload("res://game/campaign/paper_finish.gd")
const Pull = preload("res://game/scale/material_pull.gd")
const ThemeKit = preload("res://ui/ui_theme.gd")
const INK := Color(0.033,0.065,0.096,0.88)
var _face := ThemeKit.font(620,true)
var _last := Finish.PLAIN
var _target := Finish.PLAIN
var _dwell := 0.0
var _hold := 0.0
var _text := ""
var _amount := 0.0
var _accent := Color.WHITE

func _ready() -> void:
	name = "PaperFinishHint"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func clear() -> void:
	_hold = 0.0
	_target = Finish.PLAIN
	_last = Finish.PLAIN
	_dwell = 0.0
	hide()

func _set_line(kind: int, line: String, seconds: float, value := 0.0) -> void:
	_hold = seconds
	modulate.a = 1.0
	if not visible or _last!=kind or _text!=line or _amount!=value:
		_last = kind
		_text = line
		_amount = value
		_accent = Finish.INK[kind]
		show()
		queue_redraw()

func age(delta: float) -> void:
	if not visible:
		return
	_hold = maxf(_hold-delta,0.0)
	modulate.a = minf(1.0,_hold*6.5)
	if _hold==0.0:
		hide()

func cluster(count: int) -> void:
	_set_line(Finish.STATIC_CLING,"Static lift   ×%d" % count,0.72)

func receipt(pull: Pull) -> void:
	var k := pull.kind
	if pull.released:
		_set_line(k,"Ice cracked" if k==Finish.FROST else "Sheet lifted",0.62)
	elif k==Finish.ARC and not pull.paths.is_empty():
		_set_line(k,"%d piles linked" % (pull.paths.size()+1),0.58)
	elif k==Finish.DRAFT and not pull.paths.is_empty():
		_set_line(k,"Train wake" if pull.rush>0.0 else "Slipstream",0.48)

func aim(delta: float, kind: int, pull: Pull, jet: bool) -> void:
	age(delta)
	if kind!=_target:
		_target = kind
		_dwell = 0.0
	_dwell += delta
	if pull.straining:
		_set_line(pull.kind,Finish.HINTS[pull.kind],0.18,pull.pressure())
	elif pull.gold>0.0 and (kind in [Finish.GOLD,Finish.PLAIN] or _hold<0.18):
		_set_line(Finish.GOLD,"Sunburst   +%d%% pull" % Pull.GOLD_PERCENT,0.18,pull.gold/Pull.GOLD_TIME)
	elif kind!=Finish.PLAIN and not pull.opened(kind) and _dwell>0.13 and _dwell<1.45 and _hold<0.19:
		var tip: String = Finish.HINTS[kind]
		if Finish.stuck(kind) and pull.kit.belt.overdriving():
			tip = "Overdrive"
		elif kind==Finish.TIDE and jet:
			tip = "Riptide"
		elif Finish.airborne(kind) and pull.kit.belt.radius_bonus()>0.0:
			tip = "Magnet"
		_set_line(kind,Finish.NAMES[kind]+"   ·   "+tip,0.19)

func _draw() -> void:
	if _text.is_empty():
		return
	var extent := _face.get_string_size(_text,HORIZONTAL_ALIGNMENT_LEFT,-1,16)
	var centre := (size*0.5).round()+Vector2(0,56)
	var left := -roundf(extent.x/2.0)-24.0
	var right := -left
	var bottom := 20.0 if _amount>0.0 else 14.0
	var plate := PackedVector2Array([Vector2(left,-8),Vector2(left+6,-14),Vector2(right-6,-14),
		Vector2(right,-8),Vector2(right,bottom-6),Vector2(right-6,bottom),Vector2(left+6,bottom),Vector2(left,bottom-6)])
	draw_set_transform(centre)
	draw_colored_polygon(plate,INK)
	plate.append(plate[0])
	draw_polyline(plate,Color(_accent,0.64),1.2,true)
	_glyph(Vector2(left+15,0))
	draw_string(_face,Vector2(left+28,5),_text,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("fff8e8"))
	if _amount>0.0:
		var a := Vector2(left+10,13)
		var b := Vector2(right-10,13)
		var fill := a.lerp(b,_amount)
		draw_line(a,b,Color(1,1,1,0.22),3.6,true)
		draw_line(a,fill,_accent,3.6,true)
		draw_circle(fill,2.35,Color("fffae4"),true,-1,true)

func _glyph(p: Vector2) -> void:
	match _last:
		Finish.DAMP,Finish.TIDE:
			draw_circle(p+Vector2.DOWN*2,4.8,_accent,true,-1,true)
			draw_colored_polygon(PackedVector2Array([p+Vector2(-4.6,1),p+Vector2(0,-7),p+Vector2(4.6,1)]),_accent)
			draw_circle(p+Vector2(-1.5,2),1.2,INK)
		Finish.FROST,Finish.GOLD:
			for i in (3 if _last==Finish.FROST else 4):
				var ray := Vector2.UP.rotated(PI*i/(3.0 if _last==Finish.FROST else 4.0))
				ray *= 7.2 if _last==Finish.FROST or i%2==0 else 4.0
				draw_line(p-ray,p+ray,_accent,2.0,true)
		Finish.DRAFT:
			for i in 3:
				var at := p+Vector2.RIGHT*(5*i-6)
				draw_polyline(PackedVector2Array([at+Vector2(0,-5),at+Vector2(4,0),at+Vector2(0,5)]),_accent,1.8,true)
		Finish.ORBIT:
			draw_circle(p,5,_accent,true,-1,true)
			draw_line(p+Vector2(-8,3),p+Vector2(8,-3),_accent,2.2,true)
		Finish.HEAT:
			for i in 3:
				var at := p+Vector2(4*i-4,6)
				draw_line(at,at+Vector2(1,-9-4*(i%2)),_accent,2.0,true)
		_:
			draw_polyline(PackedVector2Array([p+Vector2(4,-7),p+Vector2(-4,1),p+Vector2(3,0),p+Vector2(-3,7)]),_accent,2.4,true)
