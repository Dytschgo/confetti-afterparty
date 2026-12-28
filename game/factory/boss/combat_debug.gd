extends Control
## Debug builds only. Draw the actual simulation poses through the fight camera.
var fight

func setup(scene) -> void:
	fight = scene
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _capsule(a: Vector3, b: Vector3, radius: float, ink: Color) -> void:
	var camera: Camera3D = fight._camera
	if camera.is_position_behind(a) or camera.is_position_behind(b):
		return
	var start := camera.unproject_position(a)
	var end := camera.unproject_position(b)
	var r := start.distance_to(camera.unproject_position(a + camera.global_basis.x*radius))
	draw_line(start,end,Color(ink,0.35),maxf(1.0,r*2))
	for point in [start,end]:
		draw_arc(point,maxf(1,r),0,TAU,28,ink,1.5)

func _draw() -> void:
	if not is_instance_valid(fight):
		return
	var attacks = fight._attacks
	var player: Vector3 = fight._player.global_position + Vector3.UP*fight._hop
	var safe: bool = fight._iframes>0.0
	_capsule(player+Vector3.UP*0.28,player+Vector3.UP*1.45,0.25,Color.CYAN if safe else Color.WHITE)
	for body: Array in fight._rig.hurt_capsules():
		_capsule(body[0],body[1],body[2],Color.SKY_BLUE)
	for i in attacks.armor.caps.size():
		var cap: Node3D = attacks.armor.caps[i]
		if cap.is_visible_in_tree():
			_capsule(cap.global_position,cap.global_position,attacks.armor.RADII[i],Color.GOLD)
	if fight._melee.cutting():
		var blade: Array = fight._cleaner.blade_segment()
		_capsule(blade[0],blade[1],0.10,Color.LIME)
	var window := ""
	if attacks.is_move():
		var edge: Array = attacks.weapon_segments()
		var spec: Dictionary = fight._rig.MOVES[attacks.attack]
		var hot: bool = attacks.stage==&"active" and attacks._struck_at<0.0
		var color := Color.TOMATO if hot else Color.LIGHT_GRAY
		_capsule(edge[0],edge[1],0.37 if edge.size()==2 else attacks.BLADE_REACH-0.25,color)
		if edge.size()==3:
			_capsule(edge[2],edge[0],attacks.ARM_REACH-0.25,color)
		window = "   %.2f s   live %.2f–%.2f" % [fight._rig.move_clock(),spec.tell,spec.hit]
	var label := "%s  %s%s   invulnerable %.2f s" % [attacks.attack,attacks.stage,window,fight._iframes]
	draw_string(ThemeDB.fallback_font,Vector2(24,140),label,HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color.WHITE)
