extends Node3D
## The incident report is told in three paintings, in either walking direction.
const CAPTIONS := [
	"A   ·   Room 101 ordered one party popper.",
	"B   ·   Room 101 reported a flying monocle.",
	"C   ·   Room 101 left a tip. A broom.",
]
const TITLES := ["The Procurement", "The Annual General Meeting", "The Consequences"]
# Gilt nameplates, reliefs, velvet ropes and stanchions from
# scripts/blender/campaign_props_rebuild.py.
const MODEL := preload("res://assets/props/rebuild/campaign_exhibit_plaque.glb")
# The wall plate beside each picture: scripts/blender/ballroom_morning.py. It
# tells this picture's part of the night once the picture is back.
const PLATES := preload("res://assets/props/rebuild/hotel_ballroom_morning.glb")
const STORY := [
	"Room 101 ordered\none party popper.\nThe goose signed for\none million pieces.",
	"It went off during\nthe minutes. The\nmonocle left before\nthe vote.",
	"Everybody went home.\nThe confetti stayed.\nSo did the broom.",
]
const MISSING := "Missing since\nthe party.\nLook under\nthe paper."
## While the player carries it.
const HERE := ["Hang the\ngoose here.","Hang the\ncat here.","Hang the\nbulldog here."]
const PLATE_LINES := ["THE\nPROCUREMENT","THE ANNUAL\nGENERAL MEETING","THE\nCONSEQUENCES"]
const PLATE_AT := Vector3(-0.105,1.62,-1.80)
var inspected := 0
var stories: Array[Label3D] = []
var panels: Array[MeshInstance3D] = []
var markers: Array[MeshInstance3D] = []

func _ready() -> void:
	var model := MODEL.instantiate()
	var posts := _finish(Color("ffc06b"),0.46,0.28)
	var art := load("res://assets/scale/incident.png") as Texture2D
	for i in 3:
		var panel := MeshInstance3D.new()
		var canvas := QuadMesh.new()
		canvas.size = Vector2(2.2,2.2)
		var paint := StandardMaterial3D.new()
		paint.albedo_texture = art
		paint.uv1_scale = Vector3(0.33,0.99,1)
		paint.uv1_offset = Vector3(i/3.0 + 0.00166,0.005,0)
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = Color(0.93,0.90,0.86)
		canvas.material = paint
		panel.mesh = canvas
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		panel.position = Vector3(19.24,2.05,(i-1)*6.55)
		panel.rotation.y = -PI/2
		add_child(panel)
		panels.append(panel)
		var marker := _plaque(model,i)
		panel.add_child(marker)
		markers.append(marker)
		# The posts stand clear of the floor print consoles and never move
		# with a carried painting. The rope belongs to the inspection label.
		var stand := _prop(model,"Stanchion",[posts])
		stand.name = "Stanchion" + "ABC"[i]
		stand.position = Vector3(19.135,0,panel.position.z)
		stand.rotation.y = -PI/2
		add_child(stand)
	model.free()
	_plates()
	restore(inspected)

func _plates() -> void:
	var source := PLATES.instantiate()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _part_mesh(source,"Plate")
	many.instance_count = 3
	source.free()
	var brass := ShaderMaterial.new()
	brass.shader = preload("res://game/scale/drive_fittings.gdshader")
	var facing_room := Basis(Vector3.UP,-PI/2)
	for i in 3:
		var at := Vector3(19.485,0,(i-1)*6.55)+PLATE_AT
		many.set_instance_transform(i,Transform3D(facing_room,at))
		var title := _engrave(PLATE_LINES[i],700,0.046)
		title.transform = Transform3D(facing_room,at+Vector3(-0.026,0.266,0))
		var story := _engrave("",600,0.060)
		story.line_spacing = 10
		story.transform = Transform3D(facing_room,at+Vector3(-0.026,-0.085,0))
		stories.append(story)
	var view := MultiMeshInstance3D.new()
	view.name = "Plates"
	view.multimesh = many
	view.material_override = brass
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)

# Letters of the given height in metres, at most 0.58 m to a line.
func _engrave(text: String, weight: int, height: float) -> Label3D:
	var label := Label3D.new()
	label.font = preload("res://ui/ui_theme.gd").font(weight,false,1)
	label.font_size = 64
	label.outline_size = 0
	label.line_spacing = 6
	label.text = text
	label.modulate = Color("ffe0a6")
	label.pixel_size = height/64.0
	var wide := label.font.get_multiline_string_size(text,HORIZONTAL_ALIGNMENT_CENTER,-1,64).x
	if wide*label.pixel_size > 0.58:
		label.pixel_size = 0.58/wide
	add_child(label)
	return label

func _finish(color: Color, metal: float, glow: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.34
	mat.metallic = metal
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = glow
	return mat

func _part_mesh(model: Node, part: String) -> Mesh:
	return (model.find_child(part,true,false) as MeshInstance3D).mesh

# A static dressing piece. Finishes follow the surface order in the file.
func _prop(model: Node, part: String, finishes: Array) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = _part_mesh(model,part)
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in finishes.size():
		item.set_surface_override_material(i,finishes[i])
	return item

func _stroke(batch: SurfaceTool, a: Vector2, b: Vector2, width: float, depth: float) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(a.distance_to(b),width,0.008)
	var center := a.lerp(b,0.5)
	batch.append_from(box,0,Transform3D(Basis(Vector3.BACK,(b-a).angle()),Vector3(center.x,center.y,depth)))

func _plaque(model: Node, i: int) -> MeshInstance3D:
	# The frame projects 27.5 mm beyond the canvas. Its bottom rail spans
	# y=0.737..0.948, with the original Roman numeral plaque below it.
	var marker := MeshInstance3D.new()
	marker.name = "Exhibit" + "ABC"[i]
	marker.position = Vector3(0,-1.244,0.0275)
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gold := SurfaceTool.new()
	var enamel := SurfaceTool.new()
	var check := SurfaceTool.new()
	for batch in [gold,enamel,check]:
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The plate, then the popper, monocle or broom from the painting above.
	var batches := {"gold":gold,"inlay":enamel}
	for part: String in ["Nameplate","Relief%d"%i]:
		var source := _part_mesh(model,part)
		for surface in source.get_surface_count():
			var batch: SurfaceTool = batches[source.surface_get_material(surface).resource_name]
			batch.append_from(source,surface,Transform3D.IDENTITY)
	_stroke(check,Vector2(0.419,0.003),Vector2(0.456,-0.033),0.023,0.032)
	_stroke(check,Vector2(0.448,-0.034),Vector2(0.515,0.042),0.023,0.033)
	var body := ArrayMesh.new()
	var tick := MeshInstance3D.new()
	tick.name = "Checked"
	tick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tick_mesh := ArrayMesh.new()
	for part in [[gold,body,"ffc06b",0.54],[enamel,body,"11272e",0.10],[check,tick_mesh,"65ffdf",1.0]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(part[2])
		mat.roughness = 0.34
		mat.metallic = 0.46 if part[0]==gold else 0.08
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = part[3]
		part[0].set_material(mat)
		part[0].commit(part[1])
	marker.mesh = body
	tick.mesh = tick_mesh
	marker.add_child(tick)
	var title := Label3D.new()
	title.name = "Inscription"
	title.text = "EXHIBIT " + "ABC"[i]
	title.font = preload("res://ui/ui_theme.gd").font(700,false,2)
	title.font_size = 96
	title.outline_size = 0
	title.pixel_size = 0.635/title.font.get_string_size(title.text,HORIZONTAL_ALIGNMENT_CENTER,-1,title.font_size).x
	title.position.z = 0.024
	marker.add_child(title)
	# Surface order in the file: velvet rope, then its brass hooks.
	var rope := _prop(model,"Rope",[_finish(Color("8d2740"),0.0,0.22),_finish(Color("ffc06b"),0.46,0.28)])
	rope.name = "Rope"
	marker.add_child(rope)
	return marker

func restore(mask: int, carried := 0) -> void:
	inspected = mask & 7
	for i in stories.size():
		var hung := (inspected & (1 << i)) != 0
		stories[i].text = STORY[i] if hung else (HERE[i] if carried & (1 << i) else MISSING)
		var wide := stories[i].font.get_multiline_string_size(stories[i].text,HORIZONTAL_ALIGNMENT_CENTER,-1,64).x
		stories[i].pixel_size = minf(0.060/64.0,0.58/wide)
		stories[i].modulate = Color("ffe9bf") if hung or carried & (1 << i) else Color("8fa3a0")
	for i in markers.size():
		var done := (inspected & (1 << i)) != 0
		var plate := markers[i]
		plate.get_node("Checked").visible = done
		plate.get_node("Inscription").modulate = Color("75ffdf") if done else Color("ffdb94")

func facing(eye: Camera3D) -> int:
	var ray := -eye.global_basis.z
	if ray.x <= 0.1:
		return -1
	var d := (19.24-eye.global_position.x)/ray.x
	if d <= 0 or d > 5.25:
		return -1
	var hit := eye.global_position + ray*d
	for i in 3:
		var offset := hit-panels[i].global_position
		if absf(offset.y) <= 1.2 and absf(offset.z) <= 1.2:
			return i
		if absf(offset.y+1.244) <= 0.16 and absf(offset.z) <= 0.66:
			return i
	return -1

func inspect(i: int) -> bool:
	var seen := inspected
	restore(inspected | (1 << i))
	var mat := panels[i].mesh.material as StandardMaterial3D
	mat.albedo_color = Color.WHITE
	create_tween().tween_property(mat,"albedo_color",Color(0.93,0.90,0.86),0.7)
	return seen != 7 and inspected == 7
