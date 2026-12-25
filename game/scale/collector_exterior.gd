extends Node3D
## Parked Midnight Express sweeper. Pose is in room metres, -Z forward.
## Sculpted panels (campaign_props_rebuild.py) and the telescoping jacks are
## baked into three surfaces once, with no per-frame mesh work.
const Mould = preload("res://game/scale/maps/mould.gd")
const Field = preload("res://game/scale/field.gd")
const Ride = preload("res://game/scale/ride_collector.gd")
const BODY := preload("res://assets/props/rebuild/campaign_collector_body.glb")
const WHEEL := preload("res://assets/props/rebuild/campaign_collector_wheel.glb")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const RUBBER_EDGE := Color("283044")
const INK := Color("101526")
const STEEL := Color("7a929d")
const IRON := Color("384357")
const TEAL := Color("126668")
const BRASS := Color("cf8742")
const IVORY := Color("ffe9bb")
const RED := Color("ff594e")
const ENAMEL := 0
const METAL := 1
const GLASS := 2

# Each axle end is a separate sprung module. Rigid weights preserve the
# enamel edges, spokes and round tires without a draw call per component.
const TRACK_HALF := 0.435
const STRUT_X := 0.261
const REST := 0.16
const MAX_BANK := 0.245
const PIVOT := 0.54
var _rig := Skeleton3D.new()
var _model: MeshInstance3D
var _cached := Vector4.INF
var _clear := Vector2(Ride.HALF_WIDTH,Ride.HALF_LENGTH)
var _low := false
var _skin: Array[SurfaceTool] = []
var _center := Vector2.ZERO
var _heading := 0.0
var _parked := false

func sync(pos: Vector2, yaw: float, height: float, mounted: bool, eye: Vector3, field: Field = null) -> void:
	_parked = not mounted
	if _parked:
		_center = pos
		_heading = yaw
		var at := Vector3(pos.x,height,pos.y)
		if position != at:
			position = at
		if rotation.y != yaw:
			rotation.y = yaw
		var support := Vector4.ZERO
		if field:
			for i in 4:
				support[i] = field.height(pos+contact(i).rotated(-yaw))-height
		if support != _cached:
			_align(support)
			_cached = support
	# A restored player may start inside the parked footprint. Keep both
	# mesh and collision dormant until the player can step all the way out.
	visible = _parked and _clearance(Vector2(eye.x,eye.z)) >= 0.24

static func contact(i: int) -> Vector2:
	return Vector2(-TRACK_HALF if i<2 else TRACK_HALF, -0.5*Ride.WHEELBASE if i%2==0 else 0.5*Ride.WHEELBASE)

func _pose(index: int, shift: Vector3, tilt: Basis = Basis.IDENTITY, stretch := 1.0) -> void:
	_rig.set_bone_pose_position(index,shift)
	_rig.set_bone_pose_rotation(index,tilt.get_rotation_quaternion())
	_rig.set_bone_pose_scale(index,Vector3(1,stretch,1))

func _align(h: Vector4) -> void:
	# Fit roll/pitch to the two track and two axle averages. Clamp the lean
	# around the mudguards, then jack up only enough to clear the highest
	# remaining corner. The parking jacks telescope to the live surface,
	# even if a wheel straddles a cut from the full crest down to tile.
	var slope := Vector2((h.z+h.w-h.x-h.y)/(4*TRACK_HALF),(h.y+h.w-h.x-h.z)/(2*Ride.WHEELBASE))
	slope = slope.limit_length(tan(MAX_BANK))
	var tilt := Basis(Quaternion(Y,Vector3(-slope.x,1,-slope.y).normalized()))
	var level := -INF
	for i in 4:
		level = maxf(level,h[i]-slope.dot(contact(i)))
	_pose(0,Y*(PIVOT+level)-tilt.y*PIVOT,tilt)
	# The narrow cabin stays behind the hubs at full roll.
	# Allow for the hopper overhang in pitch.
	_clear = Vector2(Ride.HALF_WIDTH,Ride.HALF_LENGTH+absf(tilt.y.z)*0.66)
	var lower := level
	for i in 4:
		var p := contact(i)
		var top := level+slope.dot(Vector2(signf(p.x)*STRUT_X,p.y))
		var tire := h[i]
		var stretch := 1.0+(top-tire)/REST
		_pose(i+1,Y*tire)
		_pose(i+5,Y*(tire+Ride.TIRE_RADIUS*(1.0-stretch)),Basis.IDENTITY,stretch)
		# Keep the safety band fixed-width as the piston extends.
		_pose(i+9,Y*(tire+0.56*(top-tire)))
		lower = minf(lower,tire)
	_model.custom_aabb = AABB(Vector3(-0.81,lower-0.26,-1.19),Vector3(1.62,level-lower+1.99,2.38))

func _clearance(point: Vector2) -> float:
	var local := (point-_center).rotated(_heading).abs()
	return (local-_clear).max(Vector2.ZERO).length()

func blocks(point: Vector2) -> bool:
	return _parked and visible and _clearance(point)<0.24

func setup(low: bool) -> void:
	name = "ParkedCollector"
	_rig.name = "Suspension"
	add_child(_rig)
	var skin := Skin.new()
	for i in 13:
		_rig.add_bone("Support%d"%i)
		skin.add_bind(i,Transform3D.IDENTITY)
	hide()
	_low = low
	for i in 3:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_skin.append(surface)
	var body := BODY.instantiate()
	var wheel := WHEEL.instantiate()
	_stamp(body,"Body",0)
	if not low:
		_stamp(body,"Detail",0)
	for i in 4:
		var side := -1 if i<2 else 1
		var axle := -1 if i%2==0 else 1
		var pin := X*side*STRUT_X + Y*Ride.TIRE_RADIUS + Z*axle*Ride.WHEELBASE*0.5
		# Left hubs are the same casting turned half a circle, never mirrored.
		var hub := Transform3D(Basis(Y,PI if side<0 else 0.0),
				X*side*TRACK_HALF + Y*Ride.TIRE_RADIUS + Z*axle*Ride.WHEELBASE*0.5)
		_stamp(wheel,"Wheel",i+1,hub)
		if not low:
			_stamp(wheel,"Tread",i+1,hub)
		# The mudguard rides on the hub via an inboard upright.
		_stamp(body,"Fender",i+1,hub)
		var lamp := hub.origin + Y*0.135 + Z*axle*0.262
		_cyl(lamp,Z*axle,0.03,0.031,INK,ENAMEL,12)
		_cyl(lamp+Z*axle*0.017,Z*axle,0.012,0.021,RED if axle>0 else IVORY,GLASS,12)
		_cyl(pin+X*side*0.055,X,0.165,0.054,IRON,ENAMEL,12)
		_cyl(pin+Y*0.046,Y,0.104,0.047,TEAL,ENAMEL,12)
		_cyl(pin+Y*0.096,Y,0.016,0.049,BRASS,METAL,12)
		_pad(pin+Y*0.138,Y,0.062,0.087,0.244,0.016,TEAL)
		_bind(i+5)
		_cyl(pin+Y*(REST*0.5),Y,REST,0.031,STEEL,METAL,12)
		_cyl(pin+Y*(REST*0.78),Y,REST*0.44,0.041,IRON,ENAMEL,12)
		_cyl(pin+Y*(REST*0.405),Y,REST*0.33,0.036,TEAL,METAL,12)
		_bind(i+9)
		_cyl(pin+Y*(REST*0.56),Y,0.021,0.046,BRASS,METAL,12)
		_cyl(pin+Y*(REST*0.56-0.014),Y,0.007,0.043,RUBBER_EDGE,ENAMEL,12)
	body.free()
	wheel.free()
	var model := MeshInstance3D.new()
	model.name = "Express101"
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := ArrayMesh.new()
	for i in 3:
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.vertex_color_is_srgb = true
		if i == GLASS:
			paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			paint.roughness = 0.34 if i == METAL else 0.64
			paint.metallic = 0.42 if i == METAL else 0.04
		_skin[i].set_material(paint)
		_skin[i].index()
		_skin[i].commit(mesh)
	_skin.clear()
	model.mesh = mesh
	add_child(model)
	_model = model
	model.skeleton = model.get_path_to(_rig)
	model.skin = skin

func _bind(index: int) -> void:
	for surface in _skin:
		surface.set_bones(PackedInt32Array([index,0,0,0]))
		surface.set_weights(PackedFloat32Array([1.0,0.0,0.0,0.0]))

# Append one sculpted part to the rigid weighted surfaces. Material names pick
# the surface. Curves keep their imported normals, hard edges stay faceted.
func _stamp(scene: Node, part: String, bone: int, at := Transform3D.IDENTITY) -> void:
	_bind(bone)
	var mesh := (scene.find_child(part,true,false) as MeshInstance3D).mesh
	for surface in mesh.get_surface_count():
		var kind: int = {"enamel":ENAMEL,"metal":METAL,"glass":GLASS}[mesh.surface_get_material(surface).resource_name]
		var data := Mould.arrays(mesh,surface)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var paint: PackedColorArray = data[Mesh.ARRAY_COLOR]
		var ids: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var placed := PackedVector3Array()
		placed.resize(points.size())
		for j in points.size():
			var v := points[j]
			# Import quantisation must not lift a tyre off the parking floor.
			if part in ["Wheel","Tread"] and v.y < 0.0004-Ride.TIRE_RADIUS:
				v.y = -Ride.TIRE_RADIUS
			placed[j] = at*v
		for i in range(0,ids.size(),3):
			var a := placed[ids[i]]
			var face := (placed[ids[i+2]]-a).cross(placed[ids[i+1]]-a)
			if face.length_squared() < 1.0e-12:
				continue
			face = face.normalized()
			var smooth := true
			for k in 3:
				smooth = smooth and face.dot(at.basis*normals[ids[i+k]]) > 0.993
			for k in 3:
				var j := ids[i+k]
				_skin[kind].set_color(paint[j])
				_skin[kind].set_normal((at.basis*normals[j]).normalized() if smooth else face)
				_skin[kind].add_vertex(placed[j])

func _cyl(p: Vector3,axis: Vector3,depth: float,r: float,color: Color,kind := ENAMEL,sides := 20) -> void:
	var n := maxi(5,floori(sides*0.6)) if _low else sides
	var u := axis.cross(Y if absf(axis.y)<0.95 else X).normalized()
	var d := axis*(depth*0.5)
	for i in n:
		var a := u.rotated(axis,TAU*i/n)*r
		var b := u.rotated(axis,TAU*(i+1)/n)*r
		_tri(p+d,p+d+a,p+d+b,color,kind)
		_tri(p-d,p-d+b,p-d+a,color,kind)
		_quad(p-d+a,p-d+b,p+d+b,p+d+a,color,kind)

func _pad(p: Vector3,axis: Vector3,width: float,height: float,depth: float,r: float,color: Color,kind := ENAMEL) -> void:
	var n := 2 if _low else 4
	var u := X if axis.y!=0 else X*axis.z
	var v := axis.cross(u)
	var d := axis*(depth*0.5)
	var rim := PackedVector3Array()
	for corner in 4:
		var x := (width*0.5-r)*(1 if corner==0 or corner==3 else -1)
		var y := (height*0.5-r)*(1 if corner<2 else -1)
		for j in n+1:
			var angle := (corner+float(j)/n)*PI*0.5
			rim.append(u*(x+cos(angle)*r)+v*(y+sin(angle)*r))
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i+1)%rim.size()]
		if a.distance_squared_to(b)<0.00000001:
			continue
		_tri(p+d,p+d+a,p+d+b,color,kind)
		_tri(p-d,p-d+b,p-d+a,color,kind)
		_quad(p-d+a,p-d+b,p+d+b,p+d+a,color,kind)

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color,kind: int) -> void:
	_tri(a,b,c,tint,kind)
	_tri(a,c,d,tint,kind)

func _tri(a: Vector3,b: Vector3,c: Vector3,tint: Color,kind: int) -> void:
	_skin[kind].set_color(tint)
	_skin[kind].set_normal((b-a).cross(c-a).normalized())
	_skin[kind].add_vertex(a)
	_skin[kind].add_vertex(c)
	_skin[kind].add_vertex(b)
