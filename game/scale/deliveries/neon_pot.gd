extends Node3D
## The tip pot of an encore. It comes down beside the sign when the crowd calls,
## takes the coins of every clean section of the floor, and pours them all out
## to the player when the whole figure is clean.
const MODEL := preload("res://assets/props/rebuild/neon_tip_pot.glb")
const FINISH := preload("res://game/scale/maps/neon/finish.gdshader")
const ThemeKit = preload("res://ui/ui_theme.gd")
# In front of the golden wing of the microphone and the speakers behind it.
const PLACE := Vector3(5.8,7.4,-7.2)
const SIZE := 1.35
const HOIST := 9.0
const FULL := 1.45
const MOUTH := Vector3(0,2.5,0)*SIZE
const ROWS := 18
const ROUND := 17
const FLYING := 84
const POUR := 2.6
## Seconds the empty pot stays after it has paid.
const REST := 3.0
# Clear in front, dark behind, bright round the rim: the gold stands out against
# the lights of the city.
const GLASS := """
shader_type spatial;
render_mode CULL, unshaded, depth_draw_never;
uniform bool back;
uniform float glow;
void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.2);
	vec3 rim = mix(vec3(0.55, 0.93, 1.0), vec3(1.0, 0.80, 0.36), glow);
	vec3 paint = !back ? rim : mix(vec3(0.035, 0.045, 0.14), rim, 0.35 * edge);
	ALBEDO = OUTPUT_IS_SRGB ? paint : pow(paint, vec3(2.2));
	ALPHA = back ? 0.82 : 0.05 + 0.70 * edge + 0.10 * glow;
}
"""

var host: Node3D
var calm := false
var level := 0.0
var _want := 0.0
var _down := 0.0        # 0 up in the roof, 1 in place.
var _lower := false
var _pour := 0.0
var _rest := 0.0
var _glow := 0.0
var _core: MeshInstance3D
var _crown: MeshInstance3D
var _wall := MultiMeshInstance3D.new()
var _air := MultiMeshInstance3D.new()
var _glass: Array[ShaderMaterial] = []
var _title := Label3D.new()
var _sum := Label3D.new()
var _from := PackedVector3Array()
var _to := PackedVector3Array()
var _wait := PackedFloat32Array()   # Seconds to its start, then how long it flies.
var _time := PackedFloat32Array()
var _into := PackedByteArray()
var _next := 0
var _busy := 0
var _luck := RandomNumberGenerator.new()

func setup(hall: Node3D, low: bool, reduced: bool) -> void:
	host = hall
	calm = reduced
	name = "TipPot"
	_luck.seed = 11
	var paint := ShaderMaterial.new()
	paint.shader = FINISH
	paint.set_shader_parameter(&"simple",low)
	var art := MODEL.instantiate()
	_part(art,"Frame",paint)
	_core = _part(art,"Core",paint)
	_crown = _part(art,"Crown",paint)
	for back in [true,false]:
		var pane := ShaderMaterial.new()
		pane.shader = Shader.new()
		pane.shader.code = GLASS.replace("CULL","cull_front" if back else "cull_back")
		pane.set_shader_parameter(&"back",back)
		pane.render_priority = -1 if back else 1
		_part(art,"Glass",pane)
		_glass.append(pane)
	var coin: Mesh = (art.find_child("Coin",true,false) as MeshInstance3D).mesh
	art.free()
	# The coins against the glass, from the bottom up.
	var rows := MultiMesh.new()
	rows.transform_format = MultiMesh.TRANSFORM_3D
	rows.mesh = coin
	rows.instance_count = ROWS*ROUND
	for i in rows.instance_count:
		var row := i/ROUND
		var a := TAU*(i%ROUND+0.5*(row%2)+_luck.randf()*0.3)/ROUND
		var lean := Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,_luck.randf_range(0.95,1.5))
		rows.set_instance_transform(i,Transform3D(lean,Vector3(sin(a)*0.75,(row+0.5)*FULL/ROWS,cos(a)*0.75)))
	_wall.multimesh = rows
	_wall.material_override = paint
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall)
	var air := MultiMesh.new()
	air.transform_format = MultiMesh.TRANSFORM_3D
	air.mesh = coin
	air.instance_count = FLYING
	for i in FLYING:
		air.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
	_air.multimesh = air
	_air.material_override = paint
	_air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_air.custom_aabb = AABB(Vector3(-40,-2,-30),Vector3(80,20,60))
	_air.top_level = true
	_air.hide()
	add_child(_air)
	_from.resize(FLYING)
	_to.resize(FLYING)
	_wait.resize(FLYING)
	_time.resize(FLYING)
	_into.resize(FLYING)
	_label(_title,-0.49,0.24,Color("70faff"))
	_title.text = "TIP POT"
	_label(_sum,-0.85,0.38,Color("ffdf85"))
	_sum.text = "$0"
	position = PLACE
	scale = Vector3.ONE*SIZE
	hide()
	_fill()

func _part(art: Node, title: String, paint: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = (art.find_child(title,true,false) as MeshInstance3D).mesh
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part

func _label(label: Label3D, y: float, size: float, tint: Color) -> void:
	label.font = ThemeKit.font(700,true,1)
	label.font_size = 96
	label.pixel_size = size/96.0
	label.outline_size = 0
	label.modulate = tint
	label.position = Vector3(0,y,0.845)
	add_child(label)

## The sum on the plate, always inside it.
func write(words: String) -> void:
	_sum.text = words
	var width: float = _sum.font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,_sum.font_size).x
	_sum.pixel_size = minf(0.38/96.0,1.5/maxf(1.0,width))

## The crowd calls: the empty pot comes down from the roof.
func lower() -> void:
	_lower = true
	_rest = 0.0
	_pour = 0.0
	_want = 0.0
	level = 0.0
	write("$0")
	_fill()
	show()
	if calm:
		_down = 1.0

## A loaded save: the pot already hangs there with this much in it.
func restore(share: float, words: String) -> void:
	lower()
	_down = 1.0
	_want = share
	level = share
	write(words)
	_fill()
	_hang()

## A clean section pays in: its coins fly from the floor into the jar.
func add(spots: PackedVector2Array, share: float, words: String) -> void:
	if not visible:
		restore(level,_sum.text)
	_lower = true
	_want = share
	write(words)
	_glow = 1.0
	if calm or spots.is_empty():
		return
	for i in 28:
		var p := spots[_luck.randi()%spots.size()]
		_send(Vector3(p.x,0.15,p.y),PLACE+MOUTH+Vector3(_luck.randf_range(-0.4,0.4),0,_luck.randf_range(-0.4,0.4)),
			_luck.randf()*0.7,_luck.randf_range(0.9,1.25),true)

## Everything in the pot goes to the player.
func pay() -> void:
	_want = 0.0
	_pour = POUR
	_glow = 1.0
	if calm:
		return
	var eye: Vector3 = host.eye.global_position
	for i in FLYING:
		var spread := Vector3(_luck.randf_range(-1.1,1.1),_luck.randf_range(-0.9,0.1),_luck.randf_range(-1.1,1.1))
		_send(PLACE+MOUTH,eye+spread,0.35+POUR*0.75*i/FLYING,_luck.randf_range(0.8,1.15),false)

func paying() -> bool:
	return _pour > 0.0 or _rest > 0.0

func _send(from: Vector3, to: Vector3, wait: float, time: float, into: bool) -> void:
	_from[_next] = from
	_to[_next] = to
	_wait[_next] = wait
	_time[_next] = time
	_into[_next] = int(into)
	_next = (_next+1)%FLYING
	_busy = FLYING
	_air.show()

func tick(delta: float) -> void:
	if not visible and _busy == 0:
		return
	var goal := float(_lower)
	if _down != goal:
		_down = goal if calm else move_toward(_down,goal,delta/1.5)
		if _down == 0.0:
			hide()
		_hang()
	_glow = maxf(0.0,_glow-delta*0.9)
	for pane in _glass:
		pane.set_shader_parameter(&"glow",_glow)
	if _pour > 0.0:
		_pour -= delta
		if _pour <= 0.0:
			_rest = REST
	elif _rest > 0.0:
		_rest -= delta
		if _rest <= 0.0:
			_lower = false
	# The heap rises as the coins drop in and sinks as they pour out.
	if level != _want:
		level = move_toward(level,_want,delta*(0.55 if _want < level else 0.16))
		_fill()
	if _busy:
		_fly(delta)

func _hang() -> void:
	# Fast at first, then it settles into place on its rod.
	var ease := 1.0-pow(1.0-_down,3.0)
	position = PLACE+Vector3.UP*HOIST*(1.0-ease)

func _fill() -> void:
	var high := FULL*clampf(level,0.0,1.0)
	_core.visible = high > 0.02
	_crown.visible = _core.visible
	_core.scale = Vector3(1,maxf(0.01,high),1)
	_crown.position.y = high
	_wall.multimesh.visible_instance_count = int(high/FULL*ROWS+0.3)*ROUND

func _fly(delta: float) -> void:
	_busy = 0
	for i in FLYING:
		if _time[i] <= 0.0:
			continue
		_wait[i] -= delta
		var t := -_wait[i]/_time[i]
		if t < 0.0:
			_busy += 1
			continue
		if t >= 1.0:
			_time[i] = 0.0
			_air.multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
			continue
		_busy += 1
		# A lob: up out of the light and down into the mouth, or the other way.
		var p := _from[i].lerp(_to[i],t)
		p.y += (3.2 if _into[i] else 1.6)*4.0*t*(1.0-t)
		var turn := Basis(Vector3(sin(i*2.4),0.3,cos(i*2.4)).normalized(),t*9.0+i)
		var size := 1.25*minf(1.0,t*8.0)*(1.0 if _into[i] else minf(1.0,(1.0-t)*5.0))
		_air.multimesh.set_instance_transform(i,Transform3D(turn.scaled(Vector3.ONE*size),p))
	if _busy == 0:
		_air.hide()
