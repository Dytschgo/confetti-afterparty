extends SceneTree
## Rebuild after changes to the prize models with
## godot --headless --audio-driver Dummy --script scripts/item_wall_bake.gd
## Only the geometry travels to the Lobby. Never instantiate an annex in play.

const Passage = preload("res://game/scale/service_passage.gd")
const PRIZES := {
	4: preload("res://assets/props/rebuild/hotel_gravity_lens.glb"),
	7: preload("res://assets/props/rebuild/hotel_pearl_impeller.glb"),
	8: preload("res://assets/props/rebuild/hotel_conductors_cam.glb")
}
const OUTPUT := "res://assets/props/item_wall.res"

# The nine room keys load their own models. Their simple stand-ins (101 to 109)
# stay in the saved library as they are.
var library: MeshLibrary = load(OUTPUT)

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_bake.call_deferred()

func _bake() -> void:
	_cabinet()
	for stage: int in PRIZES:
		var prize: Node3D = PRIZES[stage].instantiate()
		_store(stage,Passage.ROOMS[stage].REWARD_NAME,(prize.get_child(0) as MeshInstance3D).mesh)
		prize.free()
	quit(ResourceSaver.save(library,OUTPUT,ResourceSaver.FLAG_COMPRESS))

func _store(id: int, title: String, mesh: Mesh) -> void:
	print(title," ",mesh.get_aabb())
	if id not in library.get_item_list():
		library.create_item(id)
	library.set_item_name(id,title)
	library.set_item_mesh(id,mesh)

# The cabinet is a single static mesh. All distances are metres from the plaster,
# with +Z facing the player. Each profile has a bevel and clipped or turned ends.
const WOOD := 0
const METAL := 1
const LINER := 2
const LIGHT := 3
const WALNUT := Color("93593c")
const ROOT := Color("553326")
const GOLD := Color("e2ac5e")
const RIM := Color("ffe1a0")
const BRONZE := Color("956135")
const INK := Color("102529")
const TEAL := Color("255455")
const MILK := Color("ffe5ab")
var layers: Array[SurfaceTool] = []

func _cabinet() -> void:
	for i in 4:
		var layer := SurfaceTool.new()
		layer.begin(Mesh.PRIMITIVE_TRIANGLES)
		layers.append(layer)
	# Rear carcase, splayed stiles and paired brass reeds.
	_plate(WOOD,ROOT,0,2.29,3.34,1.72,0,0.026)
	_plate(LINER,INK,0,2.18,3.24,1.29,0.026,0.032)
	for side: int in [-1,1]:
		var x := side*1.66
		_plate(WOOD,WALNUT,x,2.29,0.136,1.68,0,0.246,0.017)
		_plate(WOOD,ROOT,x,2.29,0.080,1.54,0.246,0.25)
		for offset: float in [-0.026,0,0.026]:
			_plate(METAL,GOLD if offset == 0 else BRONZE,x+offset,2.29,0.012,1.51,0.25,0.266)
		for y: float in [1.61,2.25,2.85,3.09]:
			_plate(METAL,GOLD,x,y,0.148,0.053,0.01,0.28)
			_rivet(x,y,0.28,side*y)
	# Stepped sill, shelf, fascia and cornice. Each shelf has a return
	# at the back and a fine polished edge along its full width.
	for y: float in [1.535,2.25]:
		_plate(WOOD,WALNUT,0,y,3.26,0.16,0.03,0.29,0.008)
		for s: int in [-1,1]:
			_plate(METAL,BRONZE,0,y+0.067*s,3.245,0.014,0.289,0.299)
	_plate(WOOD,ROOT,0,1.435,3.46,0.084,0,0.296,0.014)
	_plate(METAL,GOLD,0,1.4,3.38,0.04,0,0.266)
	_plate(WOOD,WALNUT,0,3.132,3.52,0.104,0,0.32,0.019)
	_plate(METAL,GOLD,0,3.17,3.50,0.022,0,0.319)
	_plate(WOOD,ROOT,0,3.196,3.42,0.032,0,0.29)
	_plate(METAL,GOLD,0,2.94,3.225,0.292,0.002,0.258,0.01)
	_plate(LINER,INK,0,2.94,3.19,0.263,0.258,0.265)
	_plate(LIGHT,MILK,0,2.799,3.12,0.016,0.186,0.255)
	for side: int in [-1,1]:
		# Winged sunrise marquetry flanking the sign.
		var x := side*1.413
		for i in 3:
			var length := 0.286-i*0.051
			_plate(METAL,GOLD,x-side*(0.105+length/2),2.977-i*0.037,length,0.012,0.265,0.272)
		for i in range(-3,4):
			var ray := Vector2.UP.rotated(i*0.39)*0.07
			_plate(METAL,GOLD,x+ray.x,2.908+ray.y,0.013,0.055,0.265,0.273,0.002,i*0.39)
		_round(METAL,GOLD,x,2.908,0.044,0.265,0.28)
		_round(METAL,RIM,x,2.908,0.028,0.28,0.287)
	for i in 5:
		var x := (i-2)*0.64
		_plate(LINER,TEAL,x,2.562,0.622,0.458,0.032,0.037)
		# Gilt dial and alternating hour marks are still visible before a find.
		_round(METAL,BRONZE,x,2.562,0.211,0.037,0.042)
		_round(LINER,INK,x,2.562,0.203,0.042,0.045)
		for j in 24:
			var angle := TAU*j/24
			var offset := Vector2.UP.rotated(angle)*0.186
			_plate(METAL,GOLD if j%3 == 0 else BRONZE,x+offset.x,2.562+offset.y,
				0.009,0.027 if j%3 == 0 else 0.014,0.045,0.048,0.001,angle)
		if i >= 2:
			_round(METAL,BRONZE,x,2.562,0.075,0.045,0.071)
			_round(METAL,GOLD,x,2.562,0.043,0.071,0.157)
		if i < 4:
			_plate(WOOD,ROOT,x+0.32,2.562,0.027,0.464,0.032,0.206)
			_plate(METAL,GOLD,x+0.32,2.562,0.012,0.464,0.205,0.213)
		_tag(x,2.25,0.572)
	for i in 9:
		var x := (i-4)*0.35
		_plate(LINER,TEAL,x,1.89,0.333,0.538,0.032,0.039)
		_plate(LINER,INK,x,1.89,0.31,0.508,0.039,0.044)
		# A turned brass peg and button catch the top of each key bow.
		_round(METAL,BRONZE,x,2.099,0.042,0.044,0.06)
		_round(METAL,GOLD,x,2.099,0.021,0.06,0.145)
		_round(METAL,RIM,x,2.099,0.029,0.145,0.161)
		_rivet(x,2.099,0.161,i*0.75)
		_tag(x,1.535,0.279)
	var mesh := ArrayMesh.new()
	for i in layers.size():
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = [0.53,0.29,0.83,0.34][i]
		mat.metallic = [0.0,0.61,0.08,0.0][i]
		if i == WOOD:
			mat.albedo_texture = _walnut()
		if i == METAL or i == LIGHT:
			mat.emission_enabled = true
			mat.emission = Color("ffd18a")
			mat.emission_energy_multiplier = 0.065 if i == METAL else 0.7
		layers[i].set_material(mat)
		layers[i].index()
		layers[i].commit(mesh)
	_store(0,"LostAndFound",mesh)

func _tag(x: float,y: float,width: float) -> void:
	_plate(METAL,GOLD,x,y,width,0.106,0.29,0.304)
	_plate(LINER,INK,x,y,width-0.024,0.083,0.304,0.307)
	for side: int in [-1,1]:
		_rivet(x+side*(width/2-0.028),y,0.307,x+side*y)

func _rivet(x: float,y: float,z: float,angle: float) -> void:
	_round(METAL,RIM,x,y,0.012,z,z+0.008)
	_plate(LINER,INK,x,y,0.014,0.003,z+0.008,z+0.009,0.0004,angle)

func _walnut() -> Texture2D:
	var grain := Image.create(128,128,false,Image.FORMAT_RGB8)
	for i in 128:
		for j in 128:
			var u := TAU*i/128
			var v := TAU*j/128
			var w := u+0.055*sin(2*v+3*u)+0.014*sin(8*v-4*u)
			var value := 0.84+0.09*sin(11*w)+0.05*sin(31*w+v)+0.02*cos(49*w-2*v)
			grain.set_pixel(i,j,Color(value,value,value))
	grain.generate_mipmaps()
	return ImageTexture.create_from_image(grain)

func _round(layer: int, color: Color, x: float, y: float, radius: float, back: float, front: float) -> void:
	var outline := PackedVector2Array()
	var count := 48 if radius>0.1 else 16
	for i in count:
		outline.append(Vector2.UP.rotated(i*TAU/count)*radius)
	_profile(layer,color,x,y,outline,back,front,minf(0.003,radius*0.2))

func _plate(layer: int, color: Color, x: float, y: float, width: float, height: float,
		back: float, front: float, edge := 0.005, angle := 0.0) -> void:
	var outline := PackedVector2Array()
	var a := width*0.5
	var b := height*0.5
	var clip := minf(2*edge,minf(a,b)*0.55)
	for corner: Vector2 in [Vector2(a,b),Vector2(-a,b),Vector2(-a,-b),Vector2(a,-b)]:
		var dx := Vector2(signf(corner.x)*clip,0)
		var dy := Vector2(0,signf(corner.y)*clip)
		var same := corner.x*corner.y>0
		outline.append((corner-(dy if same else dx)).rotated(angle))
		outline.append((corner-(dx if same else dy)).rotated(angle))
	_profile(layer,color,x,y,outline,back,front,minf(edge,minf(a,b)*0.45),height>width)

func _profile(layer: int, color: Color, x: float, y: float, outline: PackedVector2Array,
		back: float, front: float, edge: float, vertical := false) -> void:
	var batch := layers[layer]
	var shoulder := front-minf(edge,(front-back)*0.7)
	# Inset can merge narrow clipped corners. Preserve vertex correspondence.
	var lip := outline.duplicate()
	for i in outline.size():
		var a := (outline[i]-outline[i-1]).normalized()
		var b := (outline[(i+1)%outline.size()]-outline[i]).normalized()
		lip[i] += (a+b).rotated(PI/2)*edge/(1+a.dot(b))
	var origin := Vector3(x,y,back)
	var rise := Vector3.BACK*(shoulder-back)
	var center := Vector3(x,y,front)
	for i in outline.size():
		var a := origin+Vector3(outline[i-1].x,outline[i-1].y,0)
		var b := origin+Vector3(outline[i].x,outline[i].y,0)
		var c := center+Vector3(lip[i].x,lip[i].y,0)
		var d := center+Vector3(lip[i-1].x,lip[i-1].y,0)
		_face(batch,color.darkened(0.15),[a,b,b+rise,a+rise],vertical)
		_face(batch,color.lightened(0.1),[a+rise,b+rise,c,d],vertical)
		_face(batch,color,[center,d,c],vertical)

func _face(batch: SurfaceTool,color: Color,points: Array,vertical: bool) -> void:
	var normal: Vector3 = (points[1]-points[0]).cross(points[2]-points[0]).normalized()
	batch.set_normal(normal)
	batch.set_color(color)
	for i in ([0,2,1] if points.size()==3 else [0,2,1,0,3,2]):
		var p: Vector3 = points[i]
		batch.set_uv(Vector2(p.x+p.z,p.y) if vertical else Vector2(p.y+p.z,p.x))
		batch.add_vertex(p)
