extends Node3D
## One guest key under the paper per contract. A found key stays on the worktop.
const Plan = preload("res://game/campaign/hall_plan.gd")
const KeyLore = preload("res://game/campaign/key_lore.gd")
const SITES := Plan.GUEST_KEYS
var site: Vector2
var model := Node3D.new()
var hint := Label3D.new()
var clock := 0.0
var discovered := false
var value := 0
var shelf: Vector3
var cell := 0
const CLUE_SECONDS := 9.0
const GLINT := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float age;
uniform float opacity;
void vertex() {
	vec3 center = (VIEW_MATRIX*MODEL_MATRIX)[3].xyz;
	POSITION = PROJECTION_MATRIX*vec4(center+VERTEX,1.0);
}
float flare(vec2 p, float scale) {
	vec2 q = abs(p)/scale;
	return max(q.x,q.y)+3.1*min(q.x,q.y);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float pulse = 0.5+0.5*cos(age*4.5);
	float star = flare(vec2(p.x*1.23,p.y),0.49+0.17*pulse);
	star = min(star,flare(p-vec2(0.43,-0.38+0.09*sin(age*2.8)),0.11+0.11*(1.0-pulse)));
	star = min(star,flare(p-vec2(-0.49,0.24+0.07*sin(age*3.2)),0.09+0.10*pulse));
	float halo = 1.0-smoothstep(0.0,0.85,length(p));
	float rays = 1.0-smoothstep(0.95,1.09,star);
	vec3 brass = mix(vec3(1.0,0.91,0.58),vec3(1.0,0.47,0.035),smoothstep(0.14,0.59,star));
	brass = mix(brass,vec3(0.17,0.057,0.008),smoothstep(0.69,0.88,star));
	ALBEDO = mix(vec3(1.0,0.58,0.11),brass,rays);
	ALPHA = opacity*max(rays,halo*halo*(0.52+0.36*pulse));
}
"""
var clue := MeshInstance3D.new()
var clue_time := 0.0
var _glint := ShaderMaterial.new()

# The original numbered brass key remains available before GLB import.
const SEGMENTS := [0x3f,0x06,0x5b,0x4f,0x66,0x6d,0x7d,0x07,0x7f,0x6f]
const BOW := Vector3(0,0.135,0)
const FACE := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)

func inspection_model() -> Node3D:
	# Keep the fitted child and its materials, dropping only the shelf pose.
	var upright := model.duplicate(0) as Node3D
	upright.transform = Transform3D.IDENTITY
	upright.show()
	return upright

func _bar(batch: SurfaceTool, size: Vector3, at: Vector3, spin := 0.0) -> void:
	var box := BoxMesh.new()
	box.size = size
	batch.append_from(box,0,Transform3D(Basis(Vector3.BACK,spin),at))

func _round(batch: SurfaceTool, radius: float, height: float, at: Vector3, face := false) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = 48 if face else 20
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	batch.append_from(cylinder,0,Transform3D(FACE if face else Basis.IDENTITY,at))

func _rim(batch: SurfaceTool, radius: float, thickness: float, z: float) -> void:
	var hoop := TorusMesh.new()
	hoop.rings = 48
	hoop.ring_segments = 10
	hoop.inner_radius = radius-thickness
	hoop.outer_radius = radius+thickness
	batch.append_from(hoop,0,Transform3D(FACE,BOW+Vector3.BACK*z))

func _number(batch: SurfaceTool, room_number: int) -> void:
	var offsets := [Vector2(0,2),Vector2(1,1),Vector2(1,-1),Vector2(0,-2),
		Vector2(-1,-1),Vector2(-1,1),Vector2.ZERO]
	var digits := str(room_number)
	for i in 3:
		var bits: int = SEGMENTS[int(digits[i])]
		for j in 7:
			if (bits & (1 << j)) == 0:
				continue
			var d: Vector2 = offsets[j]
			var center := BOW + Vector3((i-1)*0.039+d.x*0.012,d.y*0.012,0.0115)
			_bar(batch,Vector3(0.023,0.006,0.004),center,0.0 if d.x == 0 else PI/2)

func _make_key(stage: int) -> void:
	var artwork := KeyLore.load_model(stage)
	if artwork != null:
		# Each export is a single upright, centred mesh. Match the original
		# bow-to-tip height without scaling the pickup or its caption.
		var mesh := artwork as MeshInstance3D
		if mesh == null:
			var meshes := artwork.find_children("*","MeshInstance3D",true,false)
			if not meshes.is_empty():
				mesh = meshes[0] as MeshInstance3D
		if mesh != null and mesh.get_aabb().size.y > 0.0:
			artwork.scale = Vector3.ONE * (0.476 / mesh.get_aabb().size.y)
			model.add_child(artwork)
			return
		artwork.free()
	var room_number := 101+stage
	var brass := SurfaceTool.new()
	var enamel := SurfaceTool.new()
	var gilt := SurfaceTool.new()
	for batch in [brass,enamel,gilt]:
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	_round(brass,0.019,0.274,Vector3.DOWN*0.093)
	_round(brass,0.025,0.034,Vector3.UP*0.022)
	for y in [0.035,0.006,-0.009,-0.135,-0.147]:
		_round(gilt,0.028,0.007,Vector3.UP*y)
	for j in 3:
		var width: float = [0.063,0.040,0.055][j]
		var tooth := Vector3(0.01+width/2,-0.212+0.026*j,0)
		_bar(brass,Vector3(width,0.018,0.024),tooth)
		_bar(gilt,Vector3(0.009,0.022,0.027),tooth+Vector3.RIGHT*(width/2-0.005))
	_rim(brass,0.094,0.017,0)
	_round(enamel,0.087,0.020,BOW,true)
	for side in [-1,1]:
		_rim(gilt,0.076,0.0025,0.011*side)
	_number(gilt,room_number)
	for j in 5:
		_bar(gilt,Vector3(0.004,0.021-0.005*absf(j-2),0.004),BOW+Vector3((j-2)*0.009,0.048,0.011))
	_bar(gilt,Vector3(0.060,0.003,0.004),BOW+Vector3(0,-0.041,0.011))
	_bar(gilt,Vector3(0.010,0.010,0.004),BOW+Vector3(0,-0.054,0.011),PI/4)
	# A gold sunburst on the reverse gives the turntable a second face to discover.
	for j in 16:
		var angle := j*TAU/16
		var ray := Vector3(cos(angle),sin(angle),0)
		_bar(gilt,Vector3(0.035 if j%2 == 0 else 0.022,0.006,0.004),
			BOW+ray*0.047+Vector3.FORWARD*0.011,angle)
	_round(gilt,0.023,0.006,BOW+Vector3.FORWARD*0.011,true)
	var assembly := ArrayMesh.new()
	for layer in [[brass,"edab46",0.62,0.26,0.28],[enamel,"094448",0.18,0.20,0.10],
			[gilt,"ffe094",0.44,0.24,0.44]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(layer[1])
		mat.metallic = layer[2]
		mat.roughness = layer[3]
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = layer[4]
		layer[0].set_material(mat)
		layer[0].commit(assembly)
	var key := MeshInstance3D.new()
	key.mesh = assembly
	key.name = "Room%d" % room_number
	model.add_child(key)

# Keep the 3D text depth-tested at the real key. Work in viewport height
# units so expand-mode ultrawide screens gain space on both sides.
const EM := 16.0
var _full := ""
## While other work still gates the exit the key only gives its name.
var modest := false
var _short := ""
var _full_size := Vector2.ZERO
var _short_size := Vector2.ZERO

func _size_for(line: String) -> Vector2:
	var size := hint.font.get_string_size(line,HORIZONTAL_ALIGNMENT_CENTER,-1,hint.font_size)
	return (size+Vector2.ONE*2.0*hint.outline_size)*(EM/hint.font_size)+Vector2(10,6)

func _fits(at: Vector2, size: Vector2, canvas: Vector2, marker: Rect2) -> bool:
	var box := Rect2(at-size*0.5,size)
	var center := canvas*0.5
	# Top notice, bottom shelf, reticle and positive pickup amount.
	if not Rect2(18,181,canvas.x-36,canvas.y-341).encloses(box):
		return false
	if box.intersects(Rect2(center-Vector2(32,32),Vector2(64,64))) \
			or box.intersects(Rect2(center+Vector2(-150,10),Vector2(300,58))):
		return false
	# Right hand and nozzle in the lower-right quadrant.
	if box.end.y>center.y+20 and box.end.x>center.x-12:
		return false
	return not marker.has_area() or not box.intersects(marker)

func sync_hint(eye: Camera3D, field, locator: Node2D, blocked: bool) -> void:
	var line := "" if blocked else _caption(eye,field,locator)
	hint.visible = not line.is_empty()
	if hint.visible and hint.text != line:
		hint.text = line

func _caption(eye: Camera3D, field, locator: Node2D) -> String:
	if not discovered or field.lost_key or not is_visible_in_tree():
		return ""
	var at := hint.global_position
	var offset := global_position-eye.global_position
	if offset.length_squared()>36.0 or eye.is_position_behind(at) or eye.is_position_behind(global_position):
		return ""
	var rect := eye.get_viewport().get_visible_rect()
	if rect.size.y<=0:
		return ""
	var unit := rect.size.y/720.0
	var canvas := rect.size/unit
	var key := (eye.unproject_position(global_position)-rect.position)/unit
	if not Rect2(14,14,canvas.x-28,692).has_point(key):
		return ""
	var marker := Rect2()
	if locator and locator.is_visible_in_tree():
		marker = Rect2((locator.position-rect.position)/unit-Vector2(66,77),Vector2(132,110))
	var anchor := eye.unproject_position(at)
	var point := (anchor-rect.position)/unit
	var line := _full
	if modest or not _fits(point,_full_size,canvas,marker):
		if not _fits(point,_short_size,canvas,marker):
			return ""
		line = _short
	# A bank can hide the bow while the higher caption is still visible.
	if field.live_count and field.aim(eye.global_position,offset,offset.length()).is_finite():
		return ""
	var ppm := anchor.distance_to(eye.unproject_position(at+eye.global_basis.y))/unit
	if ppm<=0.0:
		return ""
	hint.scale = Vector3.ONE*(EM/(hint.font_size*hint.pixel_size*ppm))
	return line

func setup(i: int, field, station, amount: int) -> void:
	site = SITES[i]
	cell = field.grid_at(site.x,site.y) if field.has_method("grid_at") else field.cell_at(site.x,site.y)
	value = amount
	name = "LostKey"
	shelf = station.slot + Vector3(0.46,0.345,0.34)
	add_child(model)
	_make_key(i)
	add_child(hint)
	hint.font = ThemeDB.fallback_font
	hint.hide()
	hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hint.pixel_size = 0.002
	hint.font_size = 48
	hint.outline_size = 14
	# A hill beside the key must not cut the line. A covered key shows none.
	hint.no_depth_test = true
	hint.render_priority = 4
	hint.outline_render_priority = 3
	hint.modulate = Color("ffe5ad")
	hint.position.y = 0.46
	_full = "ROOM %03d   ·   WALK TO CLAIM" % (101+i)
	_short = "KEY %03d" % (101+i)
	_full_size = _size_for(_full)
	_short_size = _size_for(_short)
	hint.text = _full
	clue.name = "BrassGlint"
	clue.hide()
	add_child(clue)
	hide()
	if field.lost_key:
		display()

func show_clue(field) -> bool:
	if site != SITES[0] or discovered or field.lost_key or not field.remaining[cell]:
		return false
	if clue.mesh == null:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE*0.86
		_glint.shader = Shader.new()
		_glint.shader.code = GLINT
		quad.material = _glint
		clue.mesh = quad
		clue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		clue.extra_cull_margin = 0.45
	model.hide()
	hint.hide()
	clue_time = 0.0
	_update_clue(field)
	clue.show()
	show()
	return true

func _update_clue(field) -> void:
	var top: float = field.remaining[cell]*field.rise
	clue.position = Vector3(site.x,top+0.40+0.045*sin(clue_time*2.6),site.y)
	_glint.set_shader_parameter("age",clue_time)
	_glint.set_shader_parameter("opacity",1.0-smoothstep(CLUE_SECONDS-1.35,CLUE_SECONDS,clue_time))

func display() -> void:
	clue.hide()
	model.show()
	position = shelf
	hint.hide()
	model.rotation = Vector3(PI/2,0.22,0)
	model.scale = Vector3.ONE*0.72
	show()

func advance(delta: float, field, player: Vector3) -> bool:
	if clue.visible:
		clue_time = minf(CLUE_SECONDS,clue_time+delta)
		if field.lost_key or not field.remaining[cell] or clue_time >= CLUE_SECONDS:
			clue.hide()
			hide()
		else:
			_update_clue(field)
	if field.lost_key or field.remaining[cell]:
		return false
	# Physics reveals the label once. The render pass owns visibility
	# from here until the claim, including the first frame.
	if not discovered:
		discovered = true
		hint.show()
	model.show()
	show()
	clock += delta
	position = Vector3(site.x,0.72 + 0.05*sin(3.5*clock),site.y)
	model.rotation.y = clock*1.9
	if Vector2(player.x,player.z).distance_to(site) > 1.15:
		return false
	field.lost_key = true
	display()
	return true
