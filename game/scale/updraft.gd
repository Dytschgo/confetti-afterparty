extends MultiMeshInstance3D
## A light current curls a few scraps above the highest surviving bank.
## These are a visual cue only, independent of the pickup and flight pools.
const View = preload("res://game/scale/view.gd")
const Field = preload("res://game/scale/field.gd")
const MIN_BANK := 0.30
const NEAR := 2.35
const NORMAL_COUNT := 9
const LOW_COUNT := 5
var source := -1
var phase := 0.0
var _view: View
var _rows := PackedInt32Array()
var _levels := PackedInt32Array()
var _height := 0
var _eye := Vector3.INF

func setup(view: View) -> void:
	name = "Updraft"
	_view = view
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	# Same folded tissue mesh, atlas, dye distribution and local light as
	# confirmed intake flights, with no secondary material or light pass.
	multimesh.mesh = view._flight_mesh
	multimesh.instance_count = LOW_COUNT if view.low else NORMAL_COUNT
	multimesh.custom_aabb = AABB(Vector3(-0.62,-0.2,-0.62),Vector3(1.24,1.52,1.24))
	_rows.resize(view.field.rows)
	_rows.fill(-1)
	_levels.resize(view.field.rows)
	refresh()

func refresh() -> void:
	var field := _view.field
	var depth := field.remaining
	# Columns only lose scraps. Recheck affected row winners when the
	# previous summit shrinks. Ties favour the bank nearest the entrance.
	if source >= 0 and depth[source] == _height:
		return
	var peak := -1
	var highest := 0
	for row in field.rows:
		var winner := _rows[row]
		if winner < 0 or depth[winner] != _levels[row]:
			var begin := row*field.cols
			winner = begin
			for c in range(begin+1,begin+field.cols):
				if depth[c] > depth[winner]:
					winner = c
			_rows[row] = winner
			_levels[row] = depth[winner]
		if depth[winner] >= highest:
			highest = depth[winner]
			peak = winner
	_height = highest
	if highest*field.rise < MIN_BANK:
		source = -1
		hide()
		return
	source = peak
	var pos := field.centers[source]
	# Beside a wall the scraps would seem to hang on it: a step into the room.
	var first := field.centers[0]
	var room := Rect2(first,Vector2.ZERO).expand(field.centers[-1]).grow(-1.8)
	pos = pos.clamp(room.position,room.end)
	position = Vector3(pos.x,highest*field.rise,pos.y)
	for i in multimesh.instance_count:
		multimesh.set_instance_custom_data(i,dye(i))
	tick(0.0,_eye)

func dye(i: int) -> Color:
	# The shader seed is decorative, outside the entire tour ID range.
	var dye_seed := Field.MAX_TOTAL + source * NORMAL_COUNT + i
	var packet := (_view._accents[source] << 4) | 1
	return Color((dye_seed & 4095)-2048,((dye_seed >> 12) & 4095)-2048,dye_seed >> 24,packet)

func tick(delta: float, eye: Vector3) -> void:
	_eye = eye
	if source < 0:
		return
	# Keep the current out of the player's face when climbing the peak.
	visible = eye.distance_squared_to(position) >= NEAR*NEAR
	if not visible:
		return
	phase = fposmod(phase+delta*(0.21 if _view.low else 0.34),1.0)
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i,pose(i))

func pose(i: int) -> Transform3D:
	var t := fposmod(phase+float(i)/multimesh.instance_count,1.0)
	var lift := sin(PI*t)
	var angle := i*2.4+t*TAU
	var radius := 0.10+0.26*lift
	var y := lift*(0.42+0.08*(i%4))-0.055
	var offset := Vector3(radius*cos(angle),y,radius*sin(angle))
	var twist := Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,TAU*t+0.38*sin(angle*2.0))
	return Transform3D(twist,offset)
