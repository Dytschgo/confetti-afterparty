extends RefCounted
## The hardware faces into the room. Each visual target is the same
## room-space point the host uses for the corresponding activity.
## The bevelled cabinet shells are Blender sculpts
## (scripts/blender/hero_tidal_reef.py); the live screens, dials, lamps,
## sticks and bubble streams stay here, on the shared lit batch.
const Batch = preload("res://game/scale/maps/tidal/brasswork.gd")
const PEARL_CABINET := preload("res://assets/props/rebuild/tidal_pearl_console.glb")
const SHELLS := preload("res://assets/props/rebuild/tidal_activity_console.glb")
const PHOTOS := preload("res://assets/scale/tidal-photos.png")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const GOLD := Color("f5b343")
const EDGE := Color("ffe8a4")
const INK := Color("091c31")
const WHITE := Color("ffe6ca")
const RED := Color("f82a52")
const SEA := Color("4ddbd6")
var _host: Node3D
var _body: Batch
var _trim: Batch
var _lit: Batch
var _glass: Batch

func install(host: Node3D, body: Batch, trim: Batch, lit: Batch, glass: Batch,
		focus: Array[Vector3], low: bool) -> void:
	_host = host
	_body = body
	_trim = trim
	_lit = lit
	_glass = glass
	_camera(focus[0],low)
	_current(focus[1],low)
	_sonar(focus[2],low)

## Seat one sculpted shell on the deck under its focus.
func _shell(scene: PackedScene, part: String, title: String, focus: Vector3) -> void:
	var prop := scene.instantiate() as Node3D
	var keep: MeshInstance3D = null
	if part != "":
		keep = prop.find_child(part,true,false) as MeshInstance3D
	var shell := Node3D.new()
	shell.name = title
	shell.position = Vector3(focus.x,0,focus.z)
	_host.add_child(shell)
	if keep != null:
		var mesh := MeshInstance3D.new()
		mesh.name = part
		mesh.mesh = keep.mesh
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.add_child(mesh)
		prop.free()
		return
	shell.add_child(prop)
	for mesh in prop.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _camera(eye: Vector3, low: bool) -> void:
	# Fluted pedestal, bevelled ivory housing, film reels, lens barrel
	# and the brass screen bezel are one sculpt.
	_shell(SHELLS,"WhaleCameraPedestal","WhaleCameraShell",eye)
	var lens := eye+Y*0.32-Z*0.19
	_lit.pearl(lens+X*0.35,Vector3(0.006,0.057,0.057),SEA,8,5)
	_lit.pearl(eye+Y*0.25+Z*0.19,Vector3(0.108,0.091,0.108),RED)
	var screen := eye+X*0.242
	_body.beam(screen-Z*0.32+X*0.024,screen+Z*0.32+X*0.024,0.022,0.375,INK)
	_lit.beam(screen-Z*0.29+X*0.042,screen+Z*0.29+X*0.042,0.019,0.33,Color("106484"))
	_print(screen+X*0.064,Vector2(0.58,0.33),0)
	if low:
		return
	for j in 2:
		var corner := eye+X*0.345+Y*(-0.49+0.07*j)+Z*(j*0.20-0.12)
		_body.beam(corner-Z*0.097,corner+Z*0.097,0.016,0.246,WHITE)
		_print(corner+X*0.0205,Vector2(0.162,0.172),3 if j else 2)
		_trim.post(corner+Y*0.12,corner+Y*0.23-X*0.12,0.013,GOLD,6)

## One of the animals in the tank, as the camera takes it: whale, calf, manta, turtle.
func _print(at: Vector3, area: Vector2, which: int) -> void:
	var sheet := QuadMesh.new()
	sheet.size = area
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_texture = PHOTOS
	# Four pictures side by side. A narrower print shows the middle of its picture.
	var share := minf(1.0,area.x/area.y/1.6)
	ink.uv1_scale = Vector3(0.25*share,1,1)
	ink.uv1_offset = Vector3(0.25*(which+0.5*(1.0-share)),0,0)
	sheet.material = ink
	var shown := MeshInstance3D.new()
	shown.name = "Print"
	shown.mesh = sheet
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.transform = Transform3D(Basis(Y,PI*0.5),at)
	_host.add_child(shown)

func _current(focus: Vector3, low: bool) -> void:
	# The Pearl-Bubble Showcase: bowed brass-and-ink plinth, nautilus
	# medallions, three iridescent scallop buttons, coral bed, brass jets,
	# a luminous pearl and the curved-glass bubble vault.
	_shell(PEARL_CABINET,"","PearlBubbleShowcase",focus)
	for i in 3:
		if i!=1 and low:
			continue
		var jet := Vector3(focus.x+(i-1)*0.56+0.07,1.06,focus.z+0.14)
		for j in 5:
			var bubble := jet+X*(0.02+j*0.03*(1 if i!=2 else -1))+Y*(0.06+0.085*j)
			_lit.pearl(bubble,Vector3.ONE*(0.012+0.005*(j%3)),SEA,6,4)

func _sonar(focus: Vector3, low: bool) -> void:
	# Bevelled mahogany cabinet, Deco panels, ship's wheel, riveted
	# porthole housing and stick collars are one sculpt.
	_shell(SHELLS,"SonarCabinet","SonarShell",focus)
	var plate := focus+Y*0.041
	var face := plate-X*0.16
	_lit.post(face,face-X*0.01,0.302,Color("06492f"),32,-1.0,true)
	for i in 3:
		var r := 0.092*(i+1)
		_lit.hoop(face-X*0.012,Z*r,Y*r,0.003,SEA,28,4)
	_lit.post(face-X*0.016,face-X*0.016+Z*0.22+Y*0.168,0.009,EDGE,5)
	_lit.pearl(face-X*0.021-Z*0.13+Y*0.052,Vector3.ONE*0.019,EDGE,8,4)
	for side: int in [-1,1]:
		var stick := plate+Z*side*0.607-Y*0.216
		_body.post(stick,stick+Y*0.27-X*0.07,0.038,INK,8)
		_body.pearl(stick+Y*0.27-X*0.07,Vector3.ONE*0.101,RED)
		if not low:
			for i in 4:
				var knob := stick+Z*(i-1.5)*0.082-X*0.235
				_trim.post(knob-Y*0.022,knob+Y*0.035,0.026,GOLD,8,0.023,true)
