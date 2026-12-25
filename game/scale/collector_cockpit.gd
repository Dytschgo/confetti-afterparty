extends Node3D
## Express track sweeper. One painted casting, two fluted drums, a handwheel
## and two signal circuits. Camera local, so steering never moves the aim ray.
## The cowl and wheel are sculpted with their light baked into the paint.
const INK := Color("111525")
const RUBBER := Color("232c3b")
const STEEL := Color("526477")
const JADE := Color("24908c")
const BRASS := Color("cf8742")
const GOLD := Color("ffd788")
const IVORY := Color("ffe9bb")
const MINT := Color("68ffe1")
const RED := Color("ff594e")
const CHROME := Color("acc1cc")
const BRAKE_LENS := Vector3(0.461,-0.392,-0.727)
const WHEEL_HUB := Vector3(-0.265,-0.321,-0.717)
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const MODEL := preload("res://assets/props/rebuild/campaign_collector_cockpit.glb")

var intake := Node3D.new()
var _rig := Node3D.new()
var _wheel: MeshInstance3D
var _drums: Array[MeshInstance3D] = []
var _power: MeshInstance3D
var _signal: StandardMaterial3D
var _brake: MeshInstance3D
var _surface := SurfaceTool.new()
var _paint := StandardMaterial3D.new()
var _low := false
var _rpm := 0.0
var _glow := 0.0
var _travel := 0.0

func setup(low: bool) -> void:
	_low = low
	add_child(_rig)
	_rig.scale = Vector3.ONE * 0.46
	_rig.add_child(intake)
	intake.name = "Intake"
	intake.position = Vector3(0,-0.398,-1.0)
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var model := MODEL.instantiate()
	_stamp(model,"Cowl")
	# The wheel and the power/brake cluster sit above the keyboard prompts,
	# including when the sprung cab dives under braking.
	_steering_post()
	_signals(false)
	_panel(BRAKE_LENS-Z*0.003,0.07,0.07,0.005,0.035,CHROME)
	_panel(BRAKE_LENS,0.063,0.063,0.003,0.031,RUBBER)
	_lamp(false)
	_batch("ExpressHood")
	for side: int in [-1,1]:
		_drum(side)
		_drums.append(_batch("BrushLeft" if side<0 else "BrushRight",Vector3(side*0.45,-0.436,-0.977)))
	_stamp(model,"Wheel")
	model.free()
	_wheel = _batch("Handwheel",WHEEL_HUB)
	_wheel.scale = Vector3.ONE*0.735
	_signals(true)
	_power = _batch("IntakeSignals")
	_signal = _paint.duplicate() as StandardMaterial3D
	_power.material_override = _signal
	_power.hide()
	_lamp(true)
	_brake = _batch("Brake")
	_brake.hide()

# Seat the shaft in a cast post that reaches the dashboard behind the rim.
# Only the central axle crosses the spinning wheel's depth plane. The post
# and its recessed brass insert share the existing hood draw.
func _steering_post() -> void:
	var x := WHEEL_HUB.x
	var y := WHEEL_HUB.y
	_panel(Vector3(x,-0.402,-0.879),0.082,0.23,0.042,0.026,RUBBER)
	_panel(Vector3(x,-0.437,-0.856),0.058,0.132,0.008,0.014,STEEL)
	_panel(Vector3(x,-0.438,-0.851),0.038,0.107,0.004,0.012,INK)
	_strip(Vector3(x,-0.405,-0.848),Vector3(x,-0.474,-0.848),0.008,BRASS)
	_screw(Vector3(x,-0.49,-0.848))
	_panel(Vector3(x,y,-0.828),0.079,0.079,0.069,0.039,STEEL)
	_panel(Vector3(x,y,-0.788),0.071,0.071,0.016,0.035,BRASS)
	_panel(Vector3(x,y,-0.753),0.048,0.048,0.058,0.024,RUBBER)

func _lamp(on: bool) -> void:
	var p := BRAKE_LENS+Z*(0.008 if on else 0.003)
	_panel(p,0.053,0.053,0.002,0.026,RED if on else Color("622b36"))
	_strip(p-X*0.016+Z*0.002,p+X*0.016+Z*0.002,0.009,IVORY if on else Color("ba7167"))

func _signals(on: bool) -> void:
	# Same aperture for the resting and illuminated enamel inlays.
	var dz := 0.001 if on else 0.0
	for side: int in [-1,1]:
		for i in 2:
			var p := Vector3(side*(0.112+i*0.042),-0.431,-0.951+dz)
			for k: int in [-1,1]:
				_strip(p,p+Vector3(side*0.022,k*0.022,0),0.009,MINT if on else STEEL)
	for k in 5:
		var base := Vector3(0.314+0.02*k,-0.414,-0.732+dz)
		var top := base+Y*(0.021+k*0.007)
		_strip(base,top,0.013,MINT if on else STEEL)
		_strip(top-Y*0.002+Z*0.0005,top+Z*0.0005,0.013,IVORY if on else CHROME)

func tick(delta: float, speed: float, steering: float, braking: bool, active: bool) -> void:
	var turn := clampf(steering,-1,1)
	_wheel.rotation.z = move_toward(_wheel.rotation.z,-turn*0.83,delta*5.6)
	_brake.visible = braking
	_glow = 1.0 if active else move_toward(_glow,0.0,delta*3.6)
	_power.visible = _glow > 0.01
	if _power.visible:
		var light := 0.35 + 0.65*_glow
		_signal.albedo_color = Color(light,light,light)
	var target := 9.0 if _power.visible else clampf(speed*0.92,-5.0,7.0)
	_rpm = move_toward(_rpm,target,delta*30.0)
	_travel = fposmod(_travel + delta*_rpm*(0.58 if _low else 1.0),TAU)
	for drum in _drums:
		drum.rotation.x = _travel
	if not _low:
		_rig.rotation.z = lerpf(_rig.rotation.z,-0.018*turn,1.0-exp(-9.0*delta))
		_rig.position.y = lerpf(_rig.position.y,-0.007 if braking else 0.0,1.0-exp(-14.0*delta))

func _drum(side: int) -> void:
	var n := 16 if _low else 28
	for i in n:
		var a := Y.rotated(X,TAU*i/n)
		var b := Y.rotated(X,TAU*(i+1)/n)
		_quad(-X*0.216+a*0.065,X*0.216+a*0.065,X*0.216+b*0.065,-X*0.216+b*0.065,RUBBER)
		for end: int in [-1,1]:
			var inner := X*end*0.216
			var lip := X*end*0.223
			var edge := X*end*0.24
			_quad(inner+a*0.066,lip+a*0.073,lip+b*0.073,inner+b*0.066,GOLD)
			_quad(lip+a*0.073,edge+a*0.073,edge+b*0.073,lip+b*0.073,BRASS)
	# Opposing helical flutes visually feed toward the central jaw.
	for rib in 5:
		var segments := 6 if _low else 11
		for j in segments:
			var points: Array[Vector3] = []
			for i in range(j,j+2):
				var f := float(i)/segments
				var base := X*side*lerpf(-0.216,0.216,f)
				var phase := rib*TAU/5+f*1.74
				# Keep the low-detail flute chord clear of its 65 mm drum.
				points.append(base+Y.rotated(X,phase)*0.072)
				points.append(base+Y.rotated(X,phase+0.36)*0.072)
			_quad(points[0],points[1],points[3],points[2],IVORY if rib==0 else JADE)

# The imported part joins the batch being built, colour and position only.
func _stamp(scene: Node, part: String) -> void:
	var mesh := (scene.find_child(part,true,false) as MeshInstance3D).mesh
	for surface in mesh.get_surface_count():
		var data := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var paint: PackedColorArray = data[Mesh.ARRAY_COLOR]
		for i: int in data[Mesh.ARRAY_INDEX]:
			_surface.set_color(paint[i])
			_surface.add_vertex(points[i])

func _screw(p: Vector3) -> void:
	var a := Y*0.008
	for i in 6:
		var b := a.rotated(Z,TAU/6)
		_surface.set_color(CHROME if i<3 else STEEL)
		_surface.add_vertex(p+Z*0.002)
		_surface.add_vertex(p+a)
		_surface.add_vertex(p+b)
		a = b
	var slot := Vector3(0.005,0.002,0)
	_strip(p-slot+Z*0.003,p+slot+Z*0.003,0.003,INK)

func _strip(a: Vector3,b: Vector3,width: float,tint: Color) -> void:
	var edge := (b-a).normalized().cross(Z)*width*0.5
	_quad(a+edge,b+edge,b-edge,a-edge,tint)

func _panel(p: Vector3,w: float,h: float,d: float,r: float,tint: Color) -> void:
	var steps := 2 if _low else 4
	var depth := Z*d
	var face := p+depth*0.5
	var first := Vector3.ZERO
	var prev := Vector3.ZERO
	for corner in 4:
		var v := Vector3(1 if corner==0 or corner==3 else -1,1 if corner<2 else -1,0)
		var offset := Vector3(v.x*(w*0.5-r),v.y*(h*0.5-r),0)
		for k in steps+1:
			var angle := (corner+float(k)/steps)*PI*0.5
			var at := face+offset+Vector3(cos(angle),sin(angle),0)*r
			if corner==0 and k==0:
				first = at
			else:
				_rim(face,prev,at,depth,tint)
			prev = at
	_rim(face,prev,first,depth,tint)

func _rim(center: Vector3,a: Vector3,b: Vector3,depth: Vector3,tint: Color) -> void:
	_surface.set_color(tint)
	_surface.add_vertex(center)
	_surface.add_vertex(a)
	_surface.add_vertex(b)
	var normal := (b-a).cross(Z).normalized()
	_quad(a,b,b-depth,a-depth,tint.lightened(0.16) if normal.y>0.4 else tint.darkened(0.32))

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	_surface.set_color(tint)
	for v in [a,b,c,a,c,d]:
		_surface.add_vertex(v)

func _batch(label: String, at := Vector3.ZERO) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.position = at
	item.mesh = _surface.commit()
	item.material_override = _paint
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig.add_child(item)
	_surface.clear()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return item
