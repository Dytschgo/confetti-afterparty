extends Node3D
## Three winding caps on the moving clockwork. The same spheres drive the
## sights, the shot and the debug display. No collision nodes survive a retry.
const Meshes = preload("res://game/factory/boss/boss_meshes.gd")
const LIFE := [4,4,3]
const RADII := [0.285,0.285,0.31]
const BREAK := [28.0,28.0,36.0]
const GLOVE := 2
var health := LIFE.duplicate()
var caps: Array[Node3D] = []
var lamps: Array[StandardMaterial3D] = []
var loose := []

func _ready() -> void:
	var brass := Meshes.lit(Color("e3a446"),0.78,0.29)
	var black := Meshes.lit(Color("241b23"),0.65,0.38)
	for i in LIFE.size():
		var cap := Node3D.new()
		add_child(cap)
		caps.append(cap)
		var lamp := Meshes.glow(Color("ffb537"),1.9)
		lamps.append(lamp)
		var shell := SphereMesh.new()
		shell.radius = RADII[i]
		shell.height = shell.radius*2.0
		shell.radial_segments = 24
		shell.rings = 10
		_mesh(cap,shell,black)
		for side in [-1,1]:
			var ring := TorusMesh.new()
			ring.outer_radius = shell.radius*0.93
			ring.inner_radius = shell.radius*0.63
			ring.rings = 24
			ring.ring_segments = 8
			var rim := _mesh(cap,ring,brass)
			rim.rotation.x = PI/2.0
			rim.position.z = side*shell.radius*0.53
			var bar := BoxMesh.new()
			bar.size = Vector3(0.055,0.25,0.055)
			var hand := _mesh(cap,bar,lamp)
			hand.position.z = side*shell.radius*0.97
			hand.rotation.z = -0.55 if side == 1 else 0.55

func _mesh(parent: Node3D, mesh: Mesh, paint: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	parent.add_child(part)
	part.mesh = mesh
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part

func follow(rig, exposed: bool, delta: float) -> void:
	visible = not rig.is_shattered()
	if not visible:
		return
	var facing: Basis = rig.global_basis.orthonormalized()
	for i in caps.size():
		var cap := caps[i]
		cap.visible = health[i] > 0 and (i != GLOVE or exposed)
		if not cap.visible:
			continue
		var center: Vector3 = rig.glove_position() if i == GLOVE else rig.knee_position(i)
		cap.global_transform = Transform3D(facing,center + facing.z * (0.29 if i == GLOVE else 0.17))
	for j in range(loose.size()-1,-1,-1):
		var piece: Dictionary = loose[j]
		var shard: Node3D = piece.mesh
		piece.velocity.y -= 13.0*delta
		shard.position += piece.velocity*delta
		shard.rotate_x(7.0*delta)
		shard.rotate_y(4.0*delta)
		if shard.position.y < 0.0:
			shard.queue_free()
			loose.remove_at(j)

func ray(origin: Vector3, end: Vector3) -> Dictionary:
	var found := {}
	var nearest := origin.distance_squared_to(end)
	for i in caps.size():
		if not caps[i].visible:
			continue
		var hit := Geometry3D.segment_intersects_sphere(origin,end,caps[i].global_position,RADII[i])
		if hit.size() and origin.distance_squared_to(hit[0]) < nearest:
			nearest = origin.distance_squared_to(hit[0])
			found = {"index":i,"point":hit[0]}
	return found

func strike(index: int, heavy: bool) -> float:
	if not caps[index].visible or health[index] <= 0:
		return 0.0
	health[index] = maxi(0,health[index] - (2 if heavy else 1))
	lamps[index].emission = Color("ff5126")
	lamps[index].emission_energy_multiplier = 6.0 - health[index]
	if health[index]:
		return 4.0
	var cap := caps[index]
	cap.hide()
	# The two bezels and their hands break free with the impact.
	for k in range(cap.get_child_count()-1,0,-1):
		var part := cap.get_child(k) as Node3D
		part.reparent(self,true)
		loose.append({"mesh":part,"velocity":Vector3(1.7,1.5+k*0.38,0).rotated(Vector3.UP,1.57*k)})
	return BREAK[index]

func stride() -> float:
	return 1.0 - 0.14*(int(health[0]==0)+int(health[1]==0))
