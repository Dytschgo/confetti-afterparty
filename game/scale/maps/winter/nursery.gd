extends RefCounted
## Each cultivar and each lantern has one small mesh across the entire
## conservatory. All placements are fixed in room space, including the
## tilted blossoms under the tree. Nothing rotates towards the camera.
const Craft = preload("res://game/scale/maps/winter/craft.gd")
const Pour = preload("res://game/scale/maps/pour.gd")
const PINES := preload("res://assets/props/rebuild/winter_pine_kit.glb")
# Blooms, leaf clumps, ivy, lamps and stones (scripts/blender/polish_winter.py).
# Every mesh has a Low twin and wears the shared vertex-colour finish.
const KIT := preload("res://assets/props/rebuild/winter_plant_kit.glb")
const SHALE := [Color("a9bccb"),Color("ffffff"),Color("d9cdbd"),Color("8fa3b8")]
const HEIGHTS := [0.84,1.0,1.16]
const UP := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
enum { BLUSH, ROSE, SNOW, POPPY, LEAVES, HOSTA, IVY, FIR, LANTERN, GLOBE, STONE }
const NAMES := ["Blush","Rose","Snowdrop","Poppy","Fronds0","Fronds1","Maidenhair","SilverFirs","Gaslights","PendantLamps","PoolStones"]
const GREENS := [Color("146040"),Color("52963c"),Color("98bf40"),Color("268053")]
var _groups := {}
var _sprouts: Array[Array] = [[],[],[],[]]
## The same finish with the folding switched on, for blooms only.
var petals: ShaderMaterial
var shoots: ShaderMaterial
var firs: Node3D
var _c: Craft
var _simple: bool

func _init(craft: Craft) -> void:
	_c = craft
	_simple = craft.low
	petals = craft.finish.duplicate() as ShaderMaterial
	petals.set_shader_parameter(&"bud",1.0)
	shoots = craft.finish.duplicate() as ShaderMaterial
	shoots.set_shader_parameter(&"bud",1.0)
	shoots.set_shader_parameter(&"sprout",1.0)
	for i in NAMES.size():
		_groups[i] = []

func _place(kind: int, at: Vector3, axes: Basis, size: float) -> void:
	_groups[kind].append(Transform3D(axes.scaled(Vector3.ONE*size),at))

func flower(at: Vector3, radius: float, normal: Vector3, variant: int, roll := 0.0) -> void:
	var face := normal.normalized()
	var x := (UP if absf(face.y)<0.97 else X).cross(face).normalized()
	var axes := Basis(x,face.cross(x),face)*Basis(Z,roll)
	_place(variant,at,axes,radius)

## A small flower in the paving. It only comes up once its tile is warm.
func sprout(at: Vector3, radius: float, normal: Vector3, variant: int, roll: float) -> void:
	var face := normal.normalized()
	var x := X.cross(face).normalized()
	_sprouts[variant].append(Transform3D((Basis(x,face.cross(x),face)*Basis(Z,roll)).scaled(Vector3.ONE*radius),at))

func leaves(at: Vector3, size: float, yaw: float, lean := 0.0) -> void:
	# The two clump shapes alternate along every bed.
	var kind := LEAVES if (_groups[LEAVES].size()+_groups[HOSTA].size())%2==0 else HOSTA
	_place(kind,at,Basis(UP,yaw)*Basis(X,lean),size)

func vine(at: Vector3, length: float, yaw: float) -> void:
	_place(IVY,at,Basis(UP,yaw),length)

func pine(at: Vector3, height: float, yaw: float) -> void:
	_place(FIR,at,Basis(UP,yaw),height)

func light(at: Vector3, size := 1.0) -> void:
	_place(LANTERN,at,Basis.IDENTITY,size)

func globe(at: Vector3, size := 1.0) -> void:
	_place(GLOBE,at,Basis.IDENTITY,size)

func stone(at: Vector3, size: Vector3, yaw: float) -> void:
	_groups[STONE].append(Transform3D(Basis(UP,yaw)*Basis.from_scale(size),at))

func plant(parent: Node3D) -> void:
	var kit := KIT.instantiate()
	for kind in NAMES.size():
		var poses: Array = _groups[kind]
		if poses.is_empty():
			continue
		if kind == FIR:
			_pines(parent,poses)
			continue
		var part := kit.find_child(NAMES[kind]+("Low" if _simple else ""),true,false) as MeshInstance3D
		_bed(parent,NAMES[kind],part.mesh,poses,petals if kind <= POPPY else _c.finish,kind == STONE)
		if kind <= POPPY and not _sprouts[kind].is_empty():
			_bed(parent,"Paving"+NAMES[kind],part.mesh,_sprouts[kind],shoots)
	kit.free()
	_groups.clear()
	_sprouts.clear()

func _bed(parent: Node3D, title: String, mesh: Mesh, poses: Array, finish: Material, dyed := false) -> void:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = dyed
	instances.mesh = mesh
	instances.instance_count = poses.size()
	for j in poses.size():
		instances.set_instance_transform(j,poses[j])
		if dyed:
			instances.set_instance_color(j,SHALE[j*3%4])
	var bed := MultiMeshInstance3D.new()
	bed.name = title
	bed.multimesh = instances
	bed.material_override = finish
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bed)

func _pines(parent: Node3D, poses: Array) -> void:
	var grove := Node3D.new()
	grove.name = NAMES[FIR]
	firs = grove
	parent.add_child(grove)
	var kit := PINES.instantiate()
	# Leave the whole kit for melt_models. The grove shares its prepared meshes.
	if parent.has_meta(Pour.PLAIN_BUILD):
		parent.add_child(kit)
		return
	if _simple:
		for tree in kit.find_children("Pine*","MeshInstance3D",true,false):
			tree.free()
	Pour.over(kit)
	var near_poses: Array[Transform3D] = []
	var distant_poses: Array[Transform3D] = []
	for pose: Transform3D in poses:
		if _simple or Vector2(pose.origin.x,pose.origin.z).length_squared() > 36.0*36.0:
			distant_poses.append(pose)
		else:
			near_poses.append(pose)
	_pine_batch(grove,kit,near_poses,"Pine")
	_pine_batch(grove,kit,distant_poses,"DistantPine")
	kit.free()


func _pine_batch(grove: Node3D, kit: Node, poses: Array[Transform3D], prefix: String) -> void:
	if poses.is_empty():
		return
	for variant in mini(HEIGHTS.size(),poses.size()):
		var tree := kit.find_child(prefix+str(variant),true,false) as MeshInstance3D
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = tree.mesh
		instances.instance_count = ceili(float(poses.size()-variant)/HEIGHTS.size())
		var index := 0
		for j in range(variant,poses.size(),HEIGHTS.size()):
			var pose := poses[j]
			pose.basis = pose.basis.scaled(Vector3.ONE/float(HEIGHTS[variant]))
			instances.set_instance_transform(index,pose)
			index += 1
		var trees := MultiMeshInstance3D.new()
		trees.name = prefix + str(variant)
		trees.multimesh = instances
		trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grove.add_child(trees)
