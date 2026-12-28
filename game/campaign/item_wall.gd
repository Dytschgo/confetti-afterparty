extends Node3D
## Lobby Lost & Found. The campaign owns the permanent flags and applies the
## rewards. Looking at a slot never awards an item or changes a gameplay slot.
const Discoveries = preload("res://game/discoveries.gd")
const KeyLore = preload("res://game/campaign/key_lore.gd")
const Case: MeshLibrary = preload("res://assets/props/item_wall.res")
const IDS := ["skate","remote","lens","impeller","cam",
	"key101","key102","key103","key104","key105","key106","key107","key108","key109"]
const CROWN := "proprietor_crown"
const CROWN_AT := Vector3(0,3.79,0.20)
const CROWN_MODEL := "res://game/factory/boss/assets/proprietor_head.glb"
const PARTS := [4,7,8]
const BENEFITS := ["10% faster on foot, +15 bag","Stage fan unlocked","Aimed skills +1 m",
	"Sweep +0.8 m","Piston every 0.5 s on Void Vacuum"]
const DETAILS := [
	"Found in The After Hours. Take 15 more pieces on every trip.",
	"Clear the striped runway in The After Hours, then use the fan. You keep the remote after a restart.",
	"From the Orrery Annex. Each shockwave reaches one metre farther.",
	"From the Glass Undertow. Each sweep covers a wider path.",
	"From the Velvet Limited. The Void Vacuum delivers two piston strokes per second."
]
const GOLD := Color("ffe1a0")
const MINT := Color("91fff1")
const DORMANT := Color("c4ab86")
const REACH := 3.1

var _low := false
var _models: Dictionary[String,Node3D] = {}
var _tags: Dictionary[String,Label3D] = {}
var _heading: Label3D
var _caption: Label3D
var _pointer: MeshInstance3D
var _focus := ""
var _count := 0
var _crowned := false
## How the Proprietor was beaten, for the Crown's plaque.
var crown_words := ""
var _travel := 0.0

func footprint() -> Rect2:
	return Rect2(0.39,9.52,3.52,0.32)

func set_low(low: bool) -> void:
	_low = low
	# Finish an in-progress highlight now, even with gameplay paused.
	# Returning to Normal only animates the next change of focus.
	if _low and not _focus.is_empty():
		tick(0.0,_focus)

func setup(low: bool) -> void:
	set_low(low)
	name = "LostAndFound"
	# Rear face flush with LobbyWallModules between the x=0 and x=4.30 posts.
	position = Vector3(2.15,0,9.84)
	rotation.y = PI
	add_child(_mesh(0))
	_heading = _label(Vector3(0,2.994,0.269),GOLD)
	_caption = _label(Vector3(0,2.879,0.269),MINT)
	_pointer = MeshInstance3D.new()
	var marker := BoxMesh.new()
	marker.size = Vector3(1,0.007,0.004)
	var opal := StandardMaterial3D.new()
	opal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	opal.albedo_color = MINT
	marker.material = opal
	_pointer.mesh = marker
	_pointer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pointer.hide()
	add_child(_pointer)
	for i in IDS.size():
		var id: String = IDS[i]
		var x := (i-2)*0.64 if i<5 else (i-9)*0.35
		var model: Node3D
		if i == 0:
			model = Discoveries.SKATE.instantiate()
			model.rotation.y = -PI/2
			model.scale = Vector3.ONE*0.565
			model.position = Vector3(x-0.034,2.33,0.181)
		elif i == 1:
			model = Discoveries.REMOTE.instantiate()
			model.rotation.x = PI/2
			model.scale = Vector3.ONE*0.775
			model.position = Vector3(x+0.043,2.33+0.226*0.775,0.076)
		elif i < 5:
			model = _mesh(PARTS[i-2])
			model.scale = Vector3.ONE*[0.675,0.49,0.68][i-2]
			model.position = Vector3(x,2.562,0.182)
		else:
			var stage := i-5
			model = KeyLore.load_model(stage)
			if model == null:
				model = _mesh(101+stage)
			else:
				# The widest key is 188 mm across in a 310 mm bay.
				model.scale = Vector3.ONE*1.5
			model.position = Vector3(x,1.86,0.115)
		model.name = id
		add_child(model)
		_models[id] = model
		var tag := _label(Vector3(x,2.25 if i<5 else 1.535,0.31),GOLD)
		_fit(tag,_title(i).to_upper() if i<5 else str(101+i-5),0.46 if i<5 else 0.16,0.068)
		_tags[id] = tag
	refresh({})

func _mesh(index: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = Case.get_item_name(index)
	node.mesh = Case.get_item_mesh(index)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

static var _lettering: Font = preload("res://ui/ui_theme.gd").font(700,false,1)

func _label(at: Vector3, color: Color) -> Label3D:
	var tag := Label3D.new()
	tag.font = _lettering
	tag.font_size = 64
	tag.outline_size = 0
	tag.double_sided = false
	tag.modulate = color
	tag.position = at
	add_child(tag)
	return tag

func _fit(label: Label3D, text: String, width: float, height: float) -> void:
	label.text = text
	var size := label.font.get_string_size(text,HORIZONTAL_ALIGNMENT_CENTER,-1,label.font_size)
	label.pixel_size = minf(width/size.x,height/label.font_size)

func _title(i: int) -> String:
	if i < 2:
		return "Disco Skate" if i == 0 else "Stage Remote"
	if i < 5:
		return Case.get_item_name(PARTS[i-2])
	return KeyLore.title(i-5)

func refresh(items: Dictionary) -> void:
	# The boss trophy is a surprise above the cabinet. Keep all fourteen
	# original bays and their aim targets unchanged on every playthrough.
	_crowned = items.get(CROWN,false) == true
	if _crowned and not _models.has(CROWN):
		var trophy := (load(CROWN_MODEL) as PackedScene).instantiate() as Node3D
		trophy.name = CROWN
		trophy.position = CROWN_AT
		# The cabinet holds a shallow relief. Inspect still shows the full head.
		trophy.scale = Vector3(0.15,0.15,0.11)
		add_child(trophy)
		_models[CROWN] = trophy
	if _models.has(CROWN):
		_models[CROWN].visible = _crowned
	if not _crowned and _focus == CROWN:
		_focus = ""
	_count = int(_crowned)
	for id: String in IDS:
		var earned: bool = items.get(id,false) == true
		_models[id].visible = earned
		_tags[id].modulate = GOLD if earned else DORMANT
		_count += int(earned)
	_sign()

func prompt(id: String) -> String:
	var item := inspect(id)
	if item.is_empty():
		return ""
	if id.begins_with("key"):
		return "E  Inspect Room %s key" % id.trim_prefix("key") if item.earned else "E  Read key tag "+id.trim_prefix("key")
	return "E  "+item.title

func inspect(id: String) -> Dictionary:
	if id == CROWN and _crowned:
		return {"id":id,"title":"Proprietor’s Crown","earned":true,
			"benefit":"Factory trophy","detail":(crown_words+" " if crown_words else "")+"He left that grin behind. You get to keep it, even in a new run."}
	var i := IDS.find(id)
	if i < 0:
		return {}
	var detail: String = DETAILS[i] if i<5 else KeyLore.hint(i-5)
	if i>=5 and not _models[id].visible:
		detail = KeyLore.entry(i-5).wall_missing
	return {"id":id,"title":_title(i),"earned":_models[id].visible,
		"benefit":BENEFITS[i] if i<5 else Discoveries.KEY_BENEFIT,"detail":detail}

## The caller can pass this detached model to the existing discovery turntable.
func inspection_model(id: String) -> Node3D:
	if not _models.has(id) or not _models[id].visible:
		return null
	var copy := _models[id].duplicate(0) as Node3D
	copy.transform = Transform3D.IDENTITY
	return copy

func inspect_target(camera: Camera3D) -> String:
	if not is_visible_in_tree():
		return ""
	var eye := to_local(camera.global_position)
	var ray := global_basis.inverse()*-camera.global_basis.z
	if eye.z <= 0.32 or ray.z > -0.43:
		return ""
	if _crowned:
		# Let players read the high trophy from the same standing area
		# as the keys. Measuring to its top penalizes looking upwards.
		var mask := eye + ray * ((CROWN_AT.z-eye.z)/ray.z)
		var span := Vector2(mask.x-eye.x, mask.z-eye.z)
		if span.length_squared() <= REACH*REACH and mask.distance_squared_to(CROWN_AT) <= 0.55*0.55:
			return CROWN
	# The brass tags sit in front of their exhibits. Test the projecting
	# shelf first, then intersect the sight line at the depth of the pins.
	var front := eye+ray*((0.31-eye.z)/ray.z)
	var hit := eye+ray*((0.16-eye.z)/ray.z)
	if absf(front.y-2.25) <= 0.08 or absf(front.y-1.535) <= 0.08:
		hit = front
	if hit.distance_squared_to(eye)>REACH*REACH:
		return ""
	if hit.y>=2.17 and hit.y<=2.794 and absf(hit.x)<1.59:
		return IDS[roundi(hit.x/0.64)+2]
	if hit.y>=1.455 and hit.y<2.17 and absf(hit.x)<1.575:
		return IDS[roundi(hit.x/0.35)+9]
	return ""

func tick(delta: float, id: String) -> void:
	if not _models.has(id) or (id == CROWN and not _crowned):
		id = ""
	if id != _focus:
		_focus = id
		_travel = 0.0
		_sign()
	if _focus.is_empty() or _travel >= 1.0:
		return
	_travel = 1.0 if _low else minf(1.0,_travel+maxf(delta,0.0)*6.0)
	_pointer.scale.x = (0.41 if IDS.find(id)<5 else 0.15)*lerpf(0.1,1.0,smoothstep(0,1,_travel))

func _sign() -> void:
	_pointer.visible = not _focus.is_empty()
	if _focus.is_empty():
		_fit(_heading,"LOST & FOUND",1.88,0.133)
		_fit(_caption,"%02d  /  %02d     DISCOVERIES" % [_count,IDS.size()+int(_crowned)],1.85,0.067)
	else:
		var item := inspect(_focus)
		_pointer.position = Vector3(0,3.19,0.32) if _focus == CROWN else _tags[_focus].position+Vector3(0,-0.034,0.002)
		_fit(_heading,item.title.to_upper(),1.88,0.113)
		_fit(_caption,("" if item.earned else "Missing   ·   ")+item.benefit,1.85,0.074)
