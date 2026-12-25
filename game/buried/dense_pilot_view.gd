extends RefCounted
## Draws a DensePilot as one MultiMesh with the packed paper shader in its FLOOR configuration:
## floor silhouettes, unconverted palette and the same fan mesh. Experimental and unused by the game.
## Each live ID is one instance. A refresh rebuilds the whole buffer, which is bounded by the pilot.

const Pilot = preload("res://game/buried/dense_pilot.gd")
const PileView = preload("res://game/buried/packed_pile_view.gd")

var low := false
var uploaded := PackedFloat32Array()
var count := 0
var _pilot: Pilot
var _mesh: ArrayMesh
var _material := ShaderMaterial.new()
var _multimesh := RID()
var _instance := RID()

func setup(pilot: Pilot, scenario: RID, low_graphics := false) -> void:
	_pilot = pilot
	low = low_graphics
	_material.shader = PileView.PAPER_SHADER
	var palette := PackedVector4Array()
	for color in PileView.COLORS:
		palette.append(Vector4(color.r, color.g, color.b, 1.0))
	_material.set_shader_parameter("palette", palette)
	_material.set_shader_parameter("floor_silhouettes", true)
	_material.set_shader_parameter("paper_atlas", PileView.PAPER_ATLAS)
	var atlas_size := Vector2(PileView.PAPER_ATLAS.get_size())
	var regions := PackedVector4Array()
	for region in PileView.ATLAS_REGIONS:
		regions.append(Vector4(region.position.x / atlas_size.x, region.position.y / atlas_size.y,
			region.size.x / atlas_size.x, region.size.y / atlas_size.y))
	_material.set_shader_parameter("atlas_regions", regions)
	_material.set_shader_parameter("use_atlas", not low)
	_mesh = PileView.piece_mesh(PileView.LOW_RIM if low else PileView.NORMAL_RIM)
	_mesh.surface_set_material(0, _material)
	_multimesh = RenderingServer.multimesh_create()
	RenderingServer.multimesh_set_mesh(_multimesh, _mesh.get_rid())
	_instance = RenderingServer.instance_create2(_multimesh, scenario)
	refresh()

## Uploads the live set. Returns the instance count.
func refresh() -> int:
	var data := _pilot.records(low)
	count = data.size() / PileView.STRIDE
	for at in range(0, data.size(), PileView.STRIDE):
		var packed := int(data[at + PileView.CUSTOM_Y])
		var custom := PileView._encode_custom(int(data[at + PileView.CUSTOM_X]), packed / 8, packed % 8)
		data[at + PileView.CUSTOM_X] = custom.x
		data[at + PileView.CUSTOM_Y] = custom.y
	RenderingServer.multimesh_allocate_data(_multimesh, maxi(count, 1), RenderingServer.MULTIMESH_TRANSFORM_3D, false, true)
	var bounds := AABB(_pilot.origin - Vector3.ONE * 0.2, Vector3(Pilot.SIZE.x, Pilot.CREST + 0.2, Pilot.SIZE.y) + Vector3.ONE * 0.4)
	RenderingServer.multimesh_set_custom_aabb(_multimesh, bounds)
	if count > 0:
		RenderingServer.multimesh_set_buffer(_multimesh, data)
	RenderingServer.multimesh_set_visible_instances(_multimesh, count)
	uploaded = data
	return count

## The full IDs in the last upload, decoded the way the shader reads them.
func uploaded_ids() -> PackedInt32Array:
	var copy := uploaded.duplicate()
	PileView.decode_upload_records(copy)
	var ids := PackedInt32Array()
	for at in range(0, copy.size(), PileView.STRIDE):
		ids.append(int(copy[at + PileView.CUSTOM_X]))
	return ids

func release() -> void:
	if _instance.is_valid():
		RenderingServer.free_rid(_instance)
	if _multimesh.is_valid():
		RenderingServer.free_rid(_multimesh)
	_instance = RID()
	_multimesh = RID()
