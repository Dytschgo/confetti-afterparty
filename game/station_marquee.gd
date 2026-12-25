extends RefCounted

# A counter-mounted enamel marquee. Three batched surfaces include the fluted
# posts, rolled brass ends, cast rim, recessed lettering panel and fin lamps,
# sculpted by scripts/blender/campaign_props_rebuild.py.
const Mould = preload("res://game/scale/maps/mould.gd")
const Lettering = preload("res://game/lettering.gd")
const MODEL := preload("res://assets/props/rebuild/campaign_station_marquee.glb")

static func mount(parent: Node3D, base: Vector3, hotel: bool) -> void:
	var metal := SurfaceTool.new()
	var enamel := SurfaceTool.new()
	var neon := SurfaceTool.new()
	for tool in [metal,enamel,neon]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Keep 31 mm above the full-size displayed vacuum. The lower hotel
	# rail leaves a margin beneath the progress plate on approach.
	var sign_center := Vector3(0,1.88 if hotel else 1.916,0.46)
	var model := MODEL.instantiate()
	var batches := {"brass":metal,"lacquer":enamel,"neon":neon}
	_cast(model,"Head",batches,sign_center)
	if hotel:
		_cast(model,"Reverse",batches,sign_center)
	for side in [-1,1]:
		_cast(model,"Post",batches,Vector3(side*0.816,1.18,sign_center.z))
	model.free()
	var fixture := MeshInstance3D.new()
	parent.add_child(fixture)
	fixture.position = base
	# The hotel counter is full size and approachable from behind. Tour
	# cabinets are 82% scale and backed against their south walls.
	if hotel:
		fixture.scale = Vector3.ONE / 0.82
	fixture.name = "StationMarquee"
	var assembly := ArrayMesh.new()
	for component in [[metal,Color("e6b56f"),0.67],[enamel,Color("123134"),0.15],[neon,Color("75f6df"),0.0]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = component[1]
		material.metallic = component[2]
		material.roughness = 0.32
		if component[0] == neon:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		component[0].set_material(material)
		component[0].commit(assembly)
	fixture.mesh = assembly
	_label(fixture,sign_center,false)
	if hotel:
		_label(fixture,sign_center,true)
		_counter_badge(parent,base,assembly.surface_get_material(1))

# Route one sculpted part into the shared metal, enamel and light surfaces.
static func _cast(scene: Node, part: String, batches: Dictionary, at: Vector3) -> void:
	var mesh := (scene.find_child(part,true,false) as MeshInstance3D).mesh
	for surface in mesh.get_surface_count():
		var batch: SurfaceTool = batches[mesh.surface_get_material(surface).resource_name]
		batch.append_from(Mould.of(mesh),surface,Transform3D(Basis.IDENTITY,at))

# A quiet inset on each rolled worktop edge. Hotel units here are metres,
# independent of the main sign's 1/0.82 scale. Reuse its enamel material.
static func _counter_badge(parent: Node3D, base: Vector3, finish: Material) -> void:
	var badge := MeshInstance3D.new()
	badge.name = "CounterBadge"
	badge.position = base
	badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(badge)
	var plates := SurfaceTool.new()
	plates.begin(Mesh.PRIMITIVE_TRIANGLES)
	plates.set_material(finish)
	for rear in [false,true]:
		var center := Vector3(0,1.371,0.686 if rear else -0.246)
		_plate(plates,center,0.268,0.061,0.018,0.022)
		_label(badge,center,rear,true)
	badge.mesh = plates.commit()


static func _label(fixture: MeshInstance3D, center: Vector3, rear: bool, badge := false) -> void:
	var title := Label3D.new()
	fixture.add_child(title)
	title.double_sided = false
	title.name = "StationReverse" if rear else "StationTitle"
	if badge:
		title.name = "UnloadReverse" if rear else "UnloadFront"
	title.text = "UNLOAD" if badge else "CLEANUP STATION"
	title.font = preload("res://ui/ui_theme.gd").font(700,false,2)
	title.font_size = 84
	Lettering.fit(title,func() -> void:
		title.pixel_size = (0.44 if badge else 1.24)/title.font.get_string_size(title.text,HORIZONTAL_ALIGNMENT_CENTER,-1,title.font_size).x)
	title.rotation.y = 0.0 if rear else PI
	var lift := 0.013 if badge else 0.081
	title.position = center + Vector3(0,0,lift if rear else -lift)
	title.modulate = Color("fff0cc")
	title.outline_size = 0

static func _plate(tool: SurfaceTool, at: Vector3, x: float, y: float, depth: float, chamfer: float) -> void:
	var ring := [Vector2(-x+chamfer,-y),Vector2(x-chamfer,-y),Vector2(x,-y+chamfer),
		Vector2(x,y-chamfer),Vector2(x-chamfer,y),Vector2(-x+chamfer,y),Vector2(-x,y-chamfer),Vector2(-x,-y+chamfer)]
	var front := at+Vector3.FORWARD*depth*0.5
	var back := Vector3.BACK*depth
	for i in ring.size():
		var a := front+Vector3(ring[i].x,ring[i].y,0)
		var b := front+Vector3(ring[(i+1)%8].x,ring[(i+1)%8].y,0)
		for vertex in [front,a,b]:
			tool.set_normal(Vector3.FORWARD)
			tool.add_vertex(vertex)
		for vertex in [front+back,b+back,a+back]:
			tool.set_normal(Vector3.BACK)
			tool.add_vertex(vertex)
		var outward := (b-a).cross(Vector3.BACK).normalized()
		for vertex in [a,a+back,b,b,a+back,b+back]:
			tool.set_normal(outward)
			tool.add_vertex(vertex)
