extends RefCounted
## The high, distant aurora folds around the outer mountain range.
## The live, earned AuroraShow remains the only curtain over the paper.
const W = preload("res://game/scale/maps/aurora/atelier.gd")
const NIGHT := preload("res://game/scale/maps/aurora/night.gdshader")
const VEIL := preload("res://game/scale/maps/aurora/veil.gdshader")
const PEAKS := preload("res://assets/props/rebuild/aurora_peaks.glb")
const HAMLET := preload("res://assets/props/rebuild/aurora_hamlet_kit.glb")
const ALPINE := preload("res://game/scale/maps/aurora/peaks.gdshader")
const Y := Vector3.UP
var _w: W
var _light := ShaderMaterial.new()
var _sectors: int
var _snow: ShaderMaterial # The paint of the near ridge.
var _ground: TriangleMesh # Its surface, for everything that stands on it.

func build(parent: Node3D,works: W) -> void:
	_w = works
	# As many as the ridge model has, so that nothing stands beside the slope.
	_sectors = 464
	# Beyond both complete mountain rings, well short of the Arctic Shelf.
	var shell := SphereMesh.new()
	shell.radius = 128.0
	shell.height = 256.0
	shell.radial_segments = 48
	shell.rings = 24
	var dome := MeshInstance3D.new()
	dome.name = "HighLatitudeSky"
	dome.mesh = shell
	var sky := ShaderMaterial.new()
	sky.shader = NIGHT
	sky.set_shader_parameter(&"fine",not _w.low)
	dome.material_override = sky
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(dome)
	_ranges(parent)
	_forest(parent)
	_silk(parent)

# The rounded summits are sculpted by the same two functions below, which
# pines and cabins use to stay seated on them.
func _ridge(t: float,far_range: bool) -> float:
	var offset := 0.73 if far_range else 2.22
	var peaks := 1.0-sqrt(pow(sin(6.0*t+offset+0.55*sin(8.0*t)),2.0)+0.012)
	var spine := 1.0-sqrt(pow(sin(13.0*t-0.71+1.31*sin(5.0*t)),2.0)+0.012)
	var rough := 0.62*cos(19.0*t+offset)+0.38*sin(31.0*t+offset)
	var pass_depth := smoothstep(0.90,1.0,cos(t))
	return (17.6+15.8*peaks+6.7*spine+rough-7.5*pass_depth) if far_range else \
			(0.6+9.7*peaks+4.3*spine+rough*0.59-2.6*pass_depth)

func _slope(t: float,k: int,far_range: bool) -> Vector3:
	var v := k/7.0
	var crack := 0.6*cos(17.0*t-1.2*v)+0.22*sin(39.0*t+0.73*v)
	var shift := (1.0-v)*0.045*sin(16.0*t+v*3.0)
	var rise := v if k<=7 else 1.0-(k-7)*0.35
	var y := lerpf(-19.0,_ridge(t+shift,far_range),rise)
	y += sin(PI*rise)*(2.67*crack+1.52*cos(6.0*t-3.7*v))
	var r := (63.0+28.0*v if far_range else 36.5+21.0*v)
	r += 3.82*sin(5.0*t+v)+2.36*cos(14.0*t-v*4.0)+1.47*crack
	return Vector3(r*sin(t+shift),y,-r*cos(t+shift))

func _ranges(parent: Node3D) -> void:
	var model := PEAKS.instantiate() as Node3D
	for title: String in ["AlpineRidgeFar","AlpineRidgeNear"]:
		var ridge := model.find_child(title,true,false) as MeshInstance3D
		var far_range := title=="AlpineRidgeFar"
		var paint := ShaderMaterial.new()
		paint.shader = ALPINE
		paint.set_shader_parameter(&"snowline",9.2 if far_range else -1.27)
		paint.set_shader_parameter(&"haze",0.60 if far_range else 0.17)
		ridge.get_parent().remove_child(ridge)
		ridge.owner = null
		ridge.material_override = paint
		_snow = paint
		_ground = ridge.mesh.generate_triangle_mesh()
		ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(ridge)
	model.free()

# The rendered snow at this place. Working the slope out again here would leave
# things hanging over it.
func _seat(sector: float, row: float) -> Dictionary:
	var a := _slope(TAU*sector/_sectors,floori(row),false)
	var at := a.lerp(_slope(TAU*sector/_sectors,floori(row)+1,false),row-floorf(row))
	return _ground.intersect_ray(Vector3(at.x,60.0,at.z),Vector3.DOWN)

# Sculpted chalets and snow-laden spruces, planted on the near ridge.
func _forest(parent: Node3D) -> void:
	var count := 84 if _w.low else 175
	var places := {"ChaletLodge": [], "ChaletCabin": [], "SnowPineTall": [], "SnowPine": [], "SnowPineYoung": []}
	for i in count:
		var t := TAU*i/count
		var pos := float(i)*_sectors/count
		if i%13==2 or i%17==5:
			# A house looks for the gentlest ground near its place.
			var spot := {}
			for shift in 5:
				for up in 5:
					var here := _seat(pos+(shift-2)*0.6,3.6+up*0.5)
					if here and (spot.is_empty() or here.normal.y > spot.normal.y):
						spot = here
			if spot.is_empty():
				continue
			var at: Vector3 = spot.position
			t = atan2(at.x,-at.z)
			# Gables face the hall in the middle of the valley.
			var home := "ChaletLodge" if i%2 else "ChaletCabin"
			# A house is wide, and the slope falls away under its valley side.
			at -= Y*(0.35 if i%2 else 0.25)
			places[home].append(Transform3D(Basis(Y,-t),at))
			_w.glow(at+Basis(Y,-t)*Vector3(0,1.36,1.7),1.64,Color("ffc25a"))
			continue
		var h := clampf(2.42+1.267*sin(i*2.81)+0.78*cos(i*3.715),1.3,4.5)
		var ground := _seat(pos,4+i%2)
		if ground.is_empty():
			continue
		# The steeper the slope, the deeper the trunk stands in its snow.
		var steep := sqrt(maxf(0.0,1.0-ground.normal.y*ground.normal.y))
		var at: Vector3 = ground.position-Y*h*(0.05+0.20*steep)
		var kind := "SnowPineTall" if h>3.3 else ("SnowPine" if h>2.2 else "SnowPineYoung")
		var tall: float = {"SnowPineTall":4.0,"SnowPine":3.0,"SnowPineYoung":2.0}[kind]
		places[kind].append(Transform3D(Basis(Y,i*2.4)*Basis.from_scale(Vector3.ONE*(h/tall)),at))
	# No tree half buried in the snow a house stands on.
	for pine: String in ["SnowPineTall","SnowPine","SnowPineYoung"]:
		places[pine] = places[pine].filter(func(tree: Transform3D) -> bool:
			for home: String in ["ChaletLodge","ChaletCabin"]:
				for house: Transform3D in places[home]:
					var gap: Vector3 = house.origin-tree.origin
					var wide := (2.5 if home=="ChaletLodge" else 2.05)*(1.0+1.6*clampf(gap.y/8.0,0.0,1.0))
					if gap.y < 9.0 and gap.y > -4.0 and Vector2(gap.x,gap.z).length() < wide+0.6:
						return false
			return true)
	var kit := _meshes(HAMLET)
	for title: String in places:
		_repeat(parent,"Alpine"+title,kit[title],places[title])
	# The slope falls away under the valley side of a house. It stands on a
	# shelf of the same snow, which runs into the slope below.
	for home: String in ["ChaletLodge","ChaletCabin"]:
		var shelf := CylinderMesh.new()
		shelf.top_radius = 2.5 if home=="ChaletLodge" else 2.05
		shelf.bottom_radius = shelf.top_radius*2.6
		shelf.height = 8.0
		shelf.radial_segments = 14
		shelf.rings = 1
		shelf.material = _snow
		_repeat(parent,"Alpine"+home+"Shelf",shelf,places[home].map(func(at: Transform3D): return at.translated_local(Vector3(0,-3.85,0))))

static func _meshes(scene: PackedScene) -> Dictionary:
	var model := scene.instantiate()
	var found := {}
	for part in model.find_children("*","MeshInstance3D",true,false):
		found[String(part.name)] = (part as MeshInstance3D).mesh
	model.free()
	return found

func _repeat(parent: Node3D, title: String, mesh: Mesh, places: Array) -> void:
	if places.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i,places[i])
	var part := MultiMeshInstance3D.new()
	part.name = title
	part.multimesh = many
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)


# Each ribbon folds in depth as well as height. The folded mesh lives
# behind the near peaks and never follows or reorients with the camera.
func _silk(parent: Node3D) -> void:
	var fabric := SurfaceTool.new()
	fabric.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 132 if _w.low else 244
	var bands := 2 if _w.low else 3
	for band in bands:
		for i in count+1:
			var u := float(i)/count
			var t := TAU*u-PI
			var pleat := 4.0*t+0.761*sin(7.0*t+band*2.372)+1.13*band
			var r := 67.0+band*5.6+5.67*cos(pleat)+1.83*sin(11*t+band)
			var y := 21.14+band*6.71+3.71*sin(pleat)+2.05*cos(9*t+band*1.64)
			for edge in 2:
				var theta := t+edge*(0.041*sin(8.0*t)+0.139)
				var radius := r-edge*13.2
				fabric.set_uv(Vector2(u,edge))
				fabric.set_uv2(Vector2(band,0))
				fabric.add_vertex(Vector3(radius*sin(theta),y+edge*35.1,-radius*cos(theta)))
			if i>0:
				var first := 2*(band*(count+1)+i-1)
				for id: int in [0,2,1,1,2,3]:
					fabric.add_index(first+id)
	var veil := MeshInstance3D.new()
	veil.name = "DistantNorthernLights"
	veil.mesh = fabric.commit()
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.extra_cull_margin = 2.7
	_light.shader = VEIL
	_light.set_shader_parameter(&"fine",not _w.low)
	veil.material_override = _light
	parent.add_child(veil)

func advance(t: float) -> void:
	_light.set_shader_parameter(&"phase",t)
