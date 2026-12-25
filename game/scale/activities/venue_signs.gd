extends Node3D
## Mounted in the north wall apron, outside the last row of paper.
## The sign the player sees and the point the interaction tests are one node.
const Record = preload("res://game/campaign/activity_record.gd")
const Kit = preload("res://ui/ui_theme.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const BAYS := [-8.7,-4.35,4.35]
const GOLD := Color("ffcf79")
const WIN := Color("97ffcf")
var _boards: Array[Node3D] = []
var _plates: Array[Label3D] = []
var _titles: Array[String] = []
var _accent: Color

func setup(room: int, names: Array, mask: int) -> void:
	var ocean := room==Record.OCEAN
	_accent = Color("72f6ea") if ocean else Color("ff8cc6")
	var enamel := Color("103342") if ocean else Color("28163c")
	var labels := ["DEPARTURES","FREIGHT YARD","LIGHTHOUSE"] if ocean else ["MAIN STAGE","KART TRACK","SKYLINE"]
	for site in 3:
		var board := Node3D.new()
		add_child(board)
		board.position = Vector3(BAYS[site],2.35,-Plan.HALF_Z-0.11)
		_boards.append(board)
		_box(board,Vector3(0,0,-0.03),Vector3(2.82,0.86,0.11),GOLD)
		_box(board,Vector3(0,0,0.023),Vector3(2.76,0.8,0.027),enamel)
		for side in [-1,1]:
			_box(board,Vector3(side*1.21,0.64,-0.05),Vector3(0.048,0.54,0.07),GOLD)
			_box(board,Vector3(side*1.21,0.91,-0.22),Vector3(0.048,0.07,0.41),GOLD)
			_box(board,Vector3(side*1.13,0.14,0.043),Vector3(0.3,0.018,0.01),_accent)
		_plates.append(_letter(board,0.15,0.122))
		var title := _letter(board,-0.105,0.206)
		title.text = names[site]
		title.modulate = Color("fff4d9")
		_plates[site].text = labels[site]
		_titles.append(labels[site])
	update_progress(mask)

func update_progress(mask: int) -> void:
	for i in 3:
		var done := (mask & (1<<i))!=0
		_plates[i].text = "COMPLETE   ·   REPLAY" if done else _titles[i]
		_plates[i].modulate = WIN if done else _accent

func facing(eye: Camera3D) -> int:
	var best := 0.80
	var found := -1
	for i in _boards.size():
		var delta := _boards[i].global_position-eye.global_position
		if delta.length_squared()>3.05*3.05:
			continue
		var aim := -eye.global_basis.z.dot(delta.normalized())
		if aim>best:
			best = aim
			found = i
	return found

func _box(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> void:
	var block := BoxMesh.new()
	block.size = size
	var ink := StandardMaterial3D.new()
	ink.albedo_color = tint
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	block.material = ink
	var part := MeshInstance3D.new()
	part.mesh = block
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)

func _letter(board: Node3D, y: float, height: float) -> Label3D:
	var label := Label3D.new()
	label.font = Kit.font(680)
	label.font_size = 72
	label.pixel_size = height/72.0
	label.position = Vector3(0,y,0.052)
	label.outline_size = 0
	label.double_sided = false
	board.add_child(label)
	return label
