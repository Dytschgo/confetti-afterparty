extends Control
## The socket lights follow the actual prestige branches. Animate the reveal
## once per visit, then stop updating while the player considers the choices.
const ThemeKit = preload("res://ui/ui_theme.gd")
const Tour = preload("res://game/scale/tour.gd")
var levels: Array
var available := false
var reveal := 0.0

func setup(skills: Array, unlocked: bool) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size.y = 118
	levels = skills.duplicate()
	available = unlocked
	var pulse := create_tween()
	pulse.tween_method(_show_path,0.0,1.0,0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _show_path(amount: float) -> void:
	reveal = amount
	queue_redraw()

func _draw() -> void:
	var ink := Color("10191d")
	var off := Color("64747c")
	var live := ThemeKit.TEAL_LIGHT
	var font := get_theme_font("font","CardTitle")
	var width := (size.x - 20.0) / 3.0
	var hub := Vector2(size.x * 0.5,8)
	for i in 3:
		var left := (width + 10.0) * i
		var x := left + width * 0.5
		var wire := live if levels[i] > 0 else off
		var elbow := Vector2(x,8)
		draw_line(hub,elbow,off,2,true)
		draw_line(elbow,Vector2(x,91),off,2,true)
		var rise := clampf((reveal - 0.3)/0.7,0,1)
		var energy := ThemeKit.AMBER if available and levels[i] < 2 else wire
		draw_line(hub,hub.lerp(elbow,minf(1,reveal/0.3)),energy,2,true)
		draw_line(elbow,elbow.lerp(Vector2(x,91),rise),energy,3,true)
		for j in 2:
			var at := Vector2(x,40 + 49*j)
			var gained: bool = j < levels[i]
			var ready: bool = available and j == levels[i]
			var shade := live if gained else (ThemeKit.AMBER if ready else off)
			var box := Rect2(at - Vector2(102,17), Vector2(204,34))
			draw_rect(box,ink)
			draw_rect(box,shade,false,1.5,true)
			var socket := Vector2(box.position.x + 18, at.y)
			draw_circle(socket,6,shade,false,2,true)
			if gained or ready:
				var lit := smoothstep(0.20+0.46*j,0.54+0.46*j,rise)
				if lit > 0:
					draw_circle(socket,4*lit,shade,true,-1,true)
					if lit < 1:
						draw_circle(socket,7+6*lit,Color(shade,1.0-lit),false,2,true)
			draw_string(font,at + Vector2(-82,6),Tour.PERKS[i][j],HORIZONTAL_ALIGNMENT_CENTER,170,17,Color("fff4df") if gained or ready else Color("b6c5c8"))
	draw_circle(hub,7,ink)
	draw_circle(hub,5,ThemeKit.AMBER)
