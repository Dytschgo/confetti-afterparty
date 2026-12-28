extends RefCounted
## A packet expands into real, individually addressed FLOOR geometry on the GPU.
## Interior IDs stay implicit until exposed. The deepest side of a cut gets
## extra packets. Only chunks bordering a changed column are resubmitted.
## A 2×2 of those chunks is one draw. Past where a dropped shoulder is
## under a pixel, that draw uses a coarser rim mesh created up front.
const Field = preload("res://game/scale/field.gd")
const Finish = Field.Finish
const MaterialPull = preload("res://game/scale/material_pull.gd")
const Surface = preload("res://game/campaign/room_surface.gd")
const Paper = preload("res://game/buried/packed_pile_view.gd")
const RIDGE = preload("res://game/scale/ridge.gdshader")
const SIDE := Field.TILE_SPAN
const NX := Field.WIDTH / SIDE
const NZ := Field.DEPTH / SIDE
const PACKET := 12
# Rounding to the nearest stride can reduce vertical spacing to 4.67 mm.
# A sheer 4.50 m face then needs at most 81 packets. Buffers still grow
# only to the number actually exposed in each chunk.
const MAX_PACKETS := 82
const CAP := 256
# A full Express drift can be taller than an entire tabletop game. Keep
# both settled and airborne paper visible to the walking camera only.
const PAPER_LAYER := 1 << 16
# Standard records have 12 fields plus an optional ceiling. Vortex adds
# an opening radius, Harvest a signed radius and pivot, Aurora two ribbon
# coordinates and a crest height, Bellows a folding draft, Q a full impulse
# and Tide a pair of rolling currents.
const VORTEX_FIELDS := 14
const HARVEST_FIELDS := 15
const AURORA_FIELDS := 16
const BELLOWS_FIELDS := 17
const BURST_FIELDS := 18
const TIDE_FIELDS := 19
const BURST_RESERVE := 64
# Logical chunks are 0.8 m. Two on a side stay inside one frustum test
# without pulling a whole neighbourhood across a detail boundary.
var grouping := 2
# The largest floors would send a thousand small groups at once.
const BROAD := 250000
# Distances where the dropped rim is about one pixel at 720p and 77°.
# Hold past the line so a slow walk does not rebuild the same group twice.
const DETAIL_NEAR := 8.0
const DETAIL_MID := 11.0
const DETAIL_HOLD := 1.5
# Beyond this line a scrap is two triangles without the crease, which is under
# a pixel there. From DETAIL_HAZE a scrap
# is five pixels wide and a packet leaves out the layers that lie covered.
const DETAIL_FAR := 10.0
const DETAIL_HAZE := 16.0
const HAZE_SLOTS := [0,1,2,3,6,9,11]
const HAZE_WIDER := 1.1
# Only on Low: from here a scrap is under three pixels, and four wide ones cover
# what seven did.
const DETAIL_HORIZON := 13.0
const HORIZON_SLOTS := [0,2,6,11]
const HORIZON_WIDER := 1.42
# Only on Low, at the far end of a long hall and in the valley: a scrap is a pixel or two, and
# two wide ones cover what four did.
const DETAIL_SKYLINE := 21.0
const SKYLINE_SLOTS := [0,6]
const SKYLINE_WIDER := 2.0
# Halls run on for up to 60 m, so they draw their nearer lines closer in too.
const DETAIL_HALL := 0.78
# Low graphics: every line at this share of its distance, and no finest rim.
const DETAIL_LOW := 0.5
const DETAIL_STEP := 0.25
const DETAIL_SWAPS := 3
# Original six halls, then Foundry, Tidal and Express. Indices refer to the same
# seven paper dyes used on the lobby floor. No texture or material tint changes.
const ACCENTS := [[1,6,0],[4,2,1],[5,2,6],[3,0,2],[5,1,3],[2,3,5],[6,1,0],[2,5,4],[1,3,5]]
## The arena's crowd threw stage colours. Violet, cyan and hot pink stand in for
## the yellow, green and orange of the halls before it.
## The foundry burns its paper: copper and ember red.
const EMBER_DYES := {6: Color("#ff7424"), 0: Color("#c9402c")}
const STAGE_DYES := {1: Color("#a765ff"), 4: Color("#35cfff"), 6: Color("#ff45a4")}
var field: Field
var low := false
var stride := 1
var count := 0
var flying := 0
var shock_tier := 0
var pulse_interval := 0.10
var buffer_bytes := 0
var refreshed := 0
var audit_uploads := false
var _audit: Dictionary = {}
var ground_material: ShaderMaterial
var _finish_clock := 0.0
var _last_tug := Vector4.ZERO
var _last_rush := 0.0
var _contact := PackedByteArray()
var _contact_texture: ImageTexture
var _mesh: ArrayMesh
var _flight_mesh: ArrayMesh
var _flight_batch := RID()
var _flight_instance := RID()
var _batches: Array[RID] = []
var _instances: Array[RID] = []
var _counts := PackedInt32Array()
var _packets := PackedInt32Array()
var _capacity := PackedInt32Array()
var _dirty := PackedByteArray()
var _scenario := RID()
var _lod_mesh: Array[ArrayMesh] = []
var _chunk_data: Array = []
var _managed := PackedByteArray()
var _gnx := 0
var _gnz := 0
var _group_batch: Array[RID] = []
var _group_instance: Array[RID] = []
var _group_capacity := PackedInt32Array()
var _group_count := PackedInt32Array()
var _group_lod := PackedByteArray()
var _group_dirty := PackedByteArray()
var _group_center := PackedVector2Array()
var _group_reach := PackedFloat32Array()
var _far := false
var _near_edge := DETAIL_NEAR
var _mid_edge := DETAIL_MID
var _far_edge := DETAIL_FAR
var _haze_edge := DETAIL_HAZE
var _horizon_edge := INF
var _skyline_edge := INF
var _detail_eye := Vector2.INF
var _detail_queue := PackedInt32Array()
# Chunk indices belong to a particular floor. Wide terminals can exceed
# 1,024 chunks. Three 16-bit slots cover even the largest supported grid.
var _nx := NX
var _nz := NZ
var _touch := PackedInt64Array()

var _arrived := {}

func _index_touching_chunks() -> void:
	assert(_nx*_nz<=65536)
	_touch.resize(field.cell_count)
	for z in field.rows:
		var dz := -_nx if z%SIDE == 0 and z>0 else _nx if z%SIDE==SIDE-1 and z+1<field.rows else 0
		for x in field.cols:
			var dx := -1 if x%SIDE == 0 and x>0 else 1 if x%SIDE==SIDE-1 and x+1<field.cols else 0
			var home := (z/SIDE)*_nx+x/SIDE
			_touch[z*field.cols+x] = home | ((home+dx)<<16) | ((home+dz)<<32)

# All ground instances translate an identity basis. Seed the three fixed
# diagonal elements once instead of writing them for every resubmitted packet.
var _identity := PackedFloat32Array()
var _flights: Array[Array] = []
# Custom data is constant over a flight. Track the owning ID by GPU slot,
# including across bursts, so only new or compacted slots need a write.
var _flight_ids := PackedInt32Array()
var _spacing := 0.0
var _generation := 0
var _accents := PackedByteArray()
var _bounds := {}

func _scatter_accents() -> void:
	# Three colours from the room's burst cannons drift together. Smooth
	# interference fields leave mixed paper where different streams meet.
	var room := 6+field.encore if field.encore >= 0 else posmod((field.seed_value - 4819)/107, 6)
	var colors: Array = ACCENTS[room]
	var phase := posmod(field.seed_value, 1009) * TAU / 1009.0
	_accents.resize(field.cell_count)
	for c in field.cell_count:
		if field.remaining[c] == 0:
			continue
		var p := field.centers[c]
		var drift := p.x*1.36 + p.y*0.84 + 1.53*sin(p.y*1.46+phase) + 0.45*cos(p.x*3.15-p.y*2.1)
		var crest := sin(drift+phase)*0.73 + cos(p.y*2.16-p.x*0.8+phase)*0.27
		# Match the dye bands to the shape of each encore hall.
		match field.encore:
			0:
				crest = sin((p.x - 1.15*sin(0.63*p.y+phase))*1.75)*0.74 + 0.23*cos(3.2*p.y)
			1:
				crest = cos(1.24*Vector2(p.x,p.y+1.0).length()-2.0*atan2(p.x,p.y+1.0)+phase)
			2:
				crest = cos(2.24*p.x + 0.3*sin(1.3*p.y+phase))*0.75+0.25*cos(1.46*p.y+phase)
		var family := 0 if crest > 0.18 else (1 if crest < -0.39 else 2)
		var interior := minf(absf(crest-0.18), absf(crest+0.39))
		var strength := 2 + roundi(5.0*smoothstep(0.0,0.38,interior))
		_accents[c] = (strength << 3) | int(colors[family])

func setup(model: Field, scenario: RID, low_graphics := false) -> void:
	field = model
	_nx = field.cols/SIDE
	_nz = field.rows/SIDE
	low = low_graphics
	stride = maxi(1, roundi(0.007 / field.rise))
	_spacing = field.rise * stride
	_generation = field.pulse
	_scatter_accents()
	_identity.resize(MAX_PACKETS*SIDE*SIDE*16)
	for at in range(0,_identity.size(),16):
		_identity[at] = 1
		_identity[at+5] = 1
		_identity[at+10] = 1
	# Same material on every rim, so a detail change cannot retint the floor.
	ground_material = _material(false)
	_lod_mesh.clear()
	for rim in [Paper.LOW_RIM if low else Paper.NORMAL_RIM, Paper.LOW_RIM, 4]:
		var mesh := _packet_mesh(rim)
		mesh.surface_set_material(0, ground_material)
		_lod_mesh.append(mesh)
	_far = field.fringe_recipe in [Field.MAP_FRINGE,Field.HEAP_FRINGE]
	if _far:
		for mesh: ArrayMesh in [_packet_mesh(4,true),_packet_mesh(4,true,HAZE_SLOTS,HAZE_WIDER)]:
			mesh.surface_set_material(0,ground_material)
			_lod_mesh.append(mesh)
		if low:
			for last: ArrayMesh in [_packet_mesh(4,true,HORIZON_SLOTS,HORIZON_WIDER),_packet_mesh(4,true,SKYLINE_SLOTS,SKYLINE_WIDER)]:
				last.surface_set_material(0,ground_material)
				_lod_mesh.append(last)
			_horizon_edge = DETAIL_HORIZON
			_skyline_edge = DETAIL_SKYLINE
		var share := DETAIL_LOW if low else 1.0
		_near_edge *= DETAIL_HALL*share
		_mid_edge *= DETAIL_HALL*share
		_far_edge *= share
		_haze_edge *= share
	_mesh = _lod_mesh[0]
	_flight_mesh = Paper.piece_mesh(32)
	_flight_mesh.surface_set_material(0, _material(true))
	_flight_batch = RenderingServer.multimesh_create()
	_flight_ids.resize(CAP)
	_flight_ids.fill(-1)
	RenderingServer.multimesh_set_mesh(_flight_batch, _flight_mesh.get_rid())
	RenderingServer.multimesh_allocate_data(_flight_batch, CAP, RenderingServer.MULTIMESH_TRANSFORM_3D, false, true)
	RenderingServer.multimesh_set_visible_instances(_flight_batch, 0)
	RenderingServer.multimesh_set_custom_aabb(_flight_batch, AABB(Vector3(field.min_x-2,-2,field.min_z-2),Vector3(field.cols*Field.PITCH+4,10,field.rows*Field.PITCH+4)))
	_scenario = scenario
	_flight_instance = RenderingServer.instance_create2(_flight_batch, scenario)
	RenderingServer.instance_set_layer_mask(_flight_instance, PAPER_LAYER)
	var total := _nx*_nz
	_capacity.resize(total)
	_index_touching_chunks()
	if field.access:
		for c in field.access.displaced + field.access.windows:
			var chunk:=_touch[c] & 65535
			var p:=field.centers[c]
			var at:=Vector3(p.x,0,p.y)
			var box:AABB=_bounds.get(chunk,AABB(at,Vector3.ZERO))
			_bounds[chunk]=box.expand(at)
	_dirty.resize(total)
	_counts.resize(total)
	_packets.resize(total)
	_batches.resize(total)
	_chunk_data.resize(total)
	_managed.resize(total)
	if low:
		grouping = maxi(3,grouping)
	elif _far and field.cols*field.rows > BROAD:
		grouping = 3
	_gnx = ceili(float(_nx)/float(grouping))
	_gnz = ceili(float(_nz)/float(grouping))
	_prepare_groups()
	count = 0
	buffer_bytes = CAP*64
	_build_floor()

# One R8 texel per 10 cm column. Reuse the same field texture for every
# floor finish. Only the bottom 40 cm cast contact shade, so skimming a
# tall crest usually needs no texture update at all.
func bind_deck(material: ShaderMaterial) -> void:
	if _contact_texture == null:
		_contact.resize(field.cell_count)
		_rebuild_contact()
	material.set_shader_parameter("bank_heights", _contact_texture)
	material.set_shader_parameter("bank_grid", Vector4(field.min_x,field.min_z,field.cols*Field.PITCH,field.rows*Field.PITCH))

func _rebuild_contact() -> void:
	var depth := field.remaining
	var scale := 255.0 * field.rise / 0.40
	for c in field.cell_count:
		_contact[c] = mini(255, roundi(depth[c] * scale))
	if field.access:
		for c in field.access.displaced:
			var host:=-field.links[c]-1
			_contact[host]=maxi(_contact[host],_contact[c])
			_contact[c]=0
	_upload_contact()

func _upload_contact() -> void:
	var image := Image.create_from_data(field.cols, field.rows, false, Image.FORMAT_R8, _contact)
	if _contact_texture == null:
		_contact_texture = ImageTexture.create_from_image(image)
	else:
		_contact_texture.update(image)

func set_luck(level: int) -> void:
	if not ground_material or not field.gold_foil:
		return
	ground_material.set_shader_parameter("foil_luck",level)
	var air := _flight_mesh.surface_get_material(0) as ShaderMaterial
	air.set_shader_parameter("foil_luck",level)

func _material(flight: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = RIDGE
	var venue: int = Field.Plan.Identity.seed_contract(field.seed_value)/Field.Plan.Identity.STAGE_STEP
	material.set_shader_parameter("venue", venue)
	material.set_shader_parameter("quiet_light",low)
	var palette := PackedVector4Array()
	for c in Paper.COLORS:
		if venue == 3 and STAGE_DYES.has(palette.size()):
			c = STAGE_DYES[palette.size()]
		elif venue == 6 and EMBER_DYES.has(palette.size()):
			c = EMBER_DYES[palette.size()]
		palette.append(Vector4(c.r,c.g,c.b,1.0))
	var regions := PackedVector4Array()
	var size := Vector2(Paper.PAPER_ATLAS.get_size())
	for r in Paper.ATLAS_REGIONS:
		regions.append(Vector4(r.position.x/size.x,r.position.y/size.y,r.size.x/size.x,r.size.y/size.y))
	material.set_shader_parameter("palette", palette)
	material.set_shader_parameter("atlas_regions", regions)
	material.set_shader_parameter("paper_atlas", Paper.PAPER_ATLAS)
	material.set_shader_parameter("use_atlas", not low)
	material.set_shader_parameter("airborne", flight)
	material.set_shader_parameter("shaped_floor",field.fringe_recipe==Field.MAP_FRINGE)
	material.set_shader_parameter("salt", field.seed_value & 0x7fffffff)
	material.set_shader_parameter("stride", stride)
	material.set_shader_parameter("spacing", _spacing)
	material.set_shader_parameter("paper_scale", Paper.LOW_SCALE if low else 1.0)
	return material

static func _packet_mesh(rim: int, flat := false, slots: Array = range(PACKET), wider := 1.0) -> ArrayMesh:
	var base := Paper.piece_arrays(rim)
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var outline: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
	var up: PackedVector3Array = base[Mesh.ARRAY_NORMAL]
	var fan: PackedInt32Array = base[Mesh.ARRAY_INDEX]
	if flat:
		outline = outline.slice(1)
		up = up.slice(1)
		fan = PackedInt32Array([0,1,2,0,2,3])
	for i in outline.size():
		outline[i] *= wider
	for i: int in slots:
		for index: int in fan:
			indices.append(index + positions.size())
		positions.append_array(outline)
		normals.append_array(up)
		for vertex in outline.size():
			uv.append(Vector2(i, 0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# Jobs read a frozen column snapshot. Each owns a separate result slot.
# Only the main thread changes rendering resources, totals and audit records.
var _jobs := PackedInt32Array()
var _prepared: Array[Array] = []

func _prepare_job(index: int) -> void:
	_prepared[index] = _pack_chunk(_jobs[index])

func _pack_chunk(chunk: int) -> Array:
	var x0 := (chunk % _nx) * SIDE
	var z0 := (chunk / _nx) * SIDE
	var packets := 0
	var scraps := 0
	var space := maxi(SIDE*SIDE,_capacity[chunk])
	var data := _identity.slice(0,space*16)
	var depth := field.remaining
	var starts := field.first
	var coords := field.centers
	var rise := field.rise
	var step := stride
	var dyes := _accents
	var finishes := field.finishes.tags if field.finishes else PackedByteArray()
	var exposed := field.access.exposed if field.access else PackedByteArray()
	var pitch := PACKET*step
	var interior := x0 > 0 and z0 > 0 and x0+SIDE < field.cols and z0+SIDE < field.rows
	for z in range(z0,z0+SIDE):
		var row_start := z*field.cols + x0
		for c in range(row_start,row_start+SIDE):
			var n := depth[c]
			if n == 0:
				continue
			var around := 0
			var light := 1.0
			if interior or (z > 0 and z+1 < field.rows and c%field.cols != 0 and c%field.cols != field.cols-1):
				var west := depth[c-1]
				var east := depth[c+1]
				var north := depth[c-field.cols]
				var south := depth[c+field.cols]
				around = mini(mini(west,east),mini(north,south))
				# Directional wash on the hill as a whole. Tight hollows darken
				# when an adjacent column rises above the freshly cut surface.
				var sx := (west-east) * rise / (2.0*Field.PITCH)
				var sz := (north-south) * rise / (2.0*Field.PITCH)
				var cavity := (west+east+north+south-4*n)*rise
				light = 0.98 + (0.19*sx + 0.12*sz)/sqrt(1.0+sx*sx+sz*sz) - clampf(cavity*0.45,0,0.10)
			if not exposed.is_empty() and exposed[c]:
				around = 0
			var layers := mini(MAX_PACKETS, 1 + maxi(0,n-around-1)/pitch)
			var position := coords[c]
			if packets+layers > space:
				var extra := maxi(layers,space)
				data.append_array(_identity.slice(0,extra*16))
				space += extra
			for layer in layers:
				var top := n - layer*pitch
				var id := starts[c] + top - 1
				var span := mini(PACKET, 1 + (top-1)/step)
				var at := packets*16
				data[at+3] = position.x
				data[at+7] = top*rise
				data[at+11] = position.y
				data[at+12] = (id & 4095) - 2048
				data[at+13] = ((id >> 12) & 4095) - 2048
				var shade := roundi(clampf(light - layer*0.014,0.70,1.24)*100.0)
				data[at+14] = (shade << 3) | (id >> 24)
				# The high six bits carry the column's accent and mixing ratio.
				# The low four still encode the number of occupied packet slots.
				data[at+15] = (dyes[c] << 4) | span
				if layer==0 and not finishes.is_empty() and finishes[c]:
					# Negative z marks a treated surface. The original shade
					# is 70..124, so the offset fits in six bits. All four
					# attributes stay exact even in a half-float renderer.
					var code := finishes[c]-1
					data[at+14] = -(((shade-64)<<3) | (id>>24) | ((code&3)<<9))
					data[at+15] += (code>>2)<<10
				packets += 1
				scraps += span
	return [data,packets,scraps]

func _rebuild(chunk: int) -> void:
	_commit_chunk(chunk,_pack_chunk(chunk))

func _prepare_groups() -> void:
	var n := _gnx*_gnz
	_group_batch.resize(n)
	_group_instance.resize(n)
	_group_capacity.resize(n)
	_group_count.resize(n)
	_group_lod.resize(n)
	_group_lod.fill(4 if _far else 2)
	_group_dirty.resize(n)
	_group_center.resize(n)
	_group_reach.resize(n)
	for g in n:
		var box := _group_box(_group_members(g))
		var middle := box.get_center()
		_group_center[g] = Vector2(middle.x,middle.z)
		_group_reach[g] = Vector2(box.size.x,box.size.z).length()*0.5

func _group_of(chunk: int) -> int:
	return int(chunk/_nx)/grouping*_gnx+(chunk%_nx)/grouping

func _build_floor() -> void:
	var total := _nx*_nz
	_jobs.resize(total)
	for i in total:
		_jobs[i] = i
	_prepared.resize(total)
	if total >= 48 and _parallel:
		var task := WorkerThreadPool.add_group_task(_prepare_job,total,mini(_chunk_workers,total/16),true,"Paper chunks")
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for chunk in total:
			_prepared[chunk] = _pack_chunk(chunk)
	for chunk in total:
		var packed: Array = _prepared[chunk]
		# A courtyard, island or area beyond a bridge cannot acquire paper.
		if not packed[1] and field.fringe_recipe==Field.MAP_FRINGE:
			packed.clear()
			continue
		_commit_chunk(chunk,packed)
	_jobs.clear()
	_prepared.clear()
	_flush_groups()

func _commit_chunk(chunk: int, packed: Array) -> void:
	var data: PackedFloat32Array = packed[0]
	var packets: int = packed[1]
	var scraps: int = packed[2]
	packed.clear()
	count += scraps - _counts[chunk]
	_counts[chunk] = scraps
	_packets[chunk] = packets
	if audit_uploads:
		_audit[chunk] = data.slice(0,packets*16)
	if packets > _capacity[chunk]:
		_capacity[chunk] = mini(MAX_PACKETS*SIDE*SIDE, maxi(8,packets+packets/4))
	_chunk_data[chunk] = data.slice(0,packets*16)
	_managed[chunk] = 1
	_group_dirty[_group_of(chunk)] = 1

func _flush_groups() -> void:
	for g in _group_dirty.size():
		if _group_dirty[g]:
			_group_dirty[g] = 0
			_upload_group(g)

func _group_members(g: int) -> PackedInt32Array:
	var gx := g%_gnx
	var gz := int(g/_gnx)
	var members := PackedInt32Array()
	for dz in grouping:
		var z := gz*grouping+dz
		if z >= _nz:
			continue
		for dx in grouping:
			var x := gx*grouping+dx
			if x < _nx:
				members.append(z*_nx+x)
	return members

func _upload_group(g: int) -> void:
	var members := _group_members(g)
	var total := 0
	var buffer := PackedFloat32Array()
	for chunk in members:
		if _packets[chunk] and _chunk_data[chunk] != null:
			total += _packets[chunk]
			buffer.append_array(_chunk_data[chunk])
	_group_count[g] = total
	if total == 0:
		if _group_batch[g].is_valid():
			RenderingServer.multimesh_set_visible_instances(_group_batch[g],0)
		return
	if not _group_batch[g].is_valid():
		var batch := RenderingServer.multimesh_create()
		RenderingServer.multimesh_set_mesh(batch,_lod_mesh[_group_lod[g]].get_rid())
		var instance := RenderingServer.instance_create2(batch,_scenario)
		RenderingServer.instance_set_layer_mask(instance,PAPER_LAYER)
		RenderingServer.instance_geometry_set_cast_shadows_setting(instance,RenderingServer.SHADOW_CASTING_SETTING_OFF)
		_group_batch[g] = batch
		_group_instance[g] = instance
	if total > _group_capacity[g]:
		var slots := total+maxi(8,total/4)
		buffer_bytes += 64*(slots-_group_capacity[g])
		_group_capacity[g] = slots
		RenderingServer.multimesh_allocate_data(_group_batch[g],slots,RenderingServer.MULTIMESH_TRANSFORM_3D,false,true)
		RenderingServer.multimesh_set_custom_aabb(_group_batch[g],_group_box(members))
	buffer.resize(_group_capacity[g]*16)
	_submit_packets(_group_batch[g],buffer)
	RenderingServer.multimesh_set_visible_instances(_group_batch[g],total)
	for chunk in members:
		if _managed[chunk]:
			_batches[chunk] = _group_batch[g]

func _submit_packets(batch: RID, data: PackedFloat32Array) -> void:
	RenderingServer.multimesh_set_buffer(batch,data)

# Fixed by the grid, so a pull never has to walk the packets for it.
func _group_box(members: PackedInt32Array) -> AABB:
	var extent := SIDE*Field.PITCH+0.3
	var clearance := 5.0 if field.towers else 3.3
	var box := AABB()
	for i in members.size():
		var chunk := members[i]
		var cell := AABB(Vector3(field.min_x+(chunk%_nx)*SIDE*Field.PITCH-0.15,-0.2,
			field.min_z+(chunk/_nx)*SIDE*Field.PITCH-0.15),Vector3(extent,clearance,extent))
		if _bounds.has(chunk):
			cell = cell.merge((_bounds[chunk] as AABB).grow(0.18))
		box = cell if i == 0 else box.merge(cell)
	return box

func _choose_lod(dist: float, prev: int) -> int:
	var want := 2
	if dist < _near_edge:
		want = 0
	elif dist < _mid_edge:
		want = 1
	elif _far and dist > _far_edge:
		want = 6 if dist > _skyline_edge else 5 if dist > _horizon_edge else 4 if dist > _haze_edge else 3
	if want <= prev:
		return want
	var edge := _near_edge if prev <= 0 else _mid_edge if prev == 1 else _far_edge if prev == 2 else _haze_edge if prev == 3 else _horizon_edge if prev == 4 else _skyline_edge
	return prev if dist < edge+DETAIL_HOLD else want

## Walking crosses a ring of groups at once. Queue them and switch a few per
## frame. The lines sit where the difference is a pixel, so late is unseen.
func _update_detail(nozzle: Vector3) -> void:
	var eye := Vector2(nozzle.x,nozzle.z)
	var first := not _detail_eye.is_finite()
	if first or eye.distance_squared_to(_detail_eye) > DETAIL_STEP*DETAIL_STEP:
		_detail_eye = eye
		_detail_queue.clear()
		for g in _group_batch.size():
			if _group_count[g] == 0:
				continue
			var level := _group_lod[g]
			if _choose_lod(maxf(0.0,eye.distance_to(_group_center[g])-_group_reach[g]),level) != level:
				_detail_queue.append(g)
	var left := _detail_queue.size() if first else DETAIL_SWAPS
	while left > 0 and not _detail_queue.is_empty():
		var g := _detail_queue[-1]
		_detail_queue.resize(_detail_queue.size()-1)
		left -= 1
		_group_lod[g] = _choose_lod(_group_distance(g),_group_lod[g])
		# Changing the mesh of a filled multimesh makes the renderer read its
		# buffer back from the GPU. Empty it first, then submit the packets again.
		RenderingServer.multimesh_allocate_data(_group_batch[g],0,RenderingServer.MULTIMESH_TRANSFORM_3D,false,true)
		buffer_bytes -= 64*_group_capacity[g]
		_group_capacity[g] = 0
		RenderingServer.multimesh_set_mesh(_group_batch[g],_lod_mesh[_group_lod[g]].get_rid())
		_upload_group(g)

func _group_distance(g: int) -> float:
	return maxf(0.0,_detail_eye.distance_to(_group_center[g])-_group_reach[g])

# Workers never see a mutable field. Join them before any upload or next pull.
# Small brushes stay serial to avoid dispatch cost.
# Leave half of the logical CPUs available to audio, rendering and the
# engine. Small batches retain at least 16 chunks of work per task.
var _chunk_workers := mini(8,OS.get_processor_count()/2)
var _parallel := _chunk_workers >= 3

## Paper landed on these columns. Unlike a pull this can fill a bare chunk.
func arrive(cells: PackedInt32Array) -> void:
	var scale := 255.0 * field.rise / 0.40
	var mapped := _contact_texture != null
	for c in cells:
		var indices := _touch[c]
		for chunk in [indices & 65535,(indices >> 16) & 65535,indices >> 32]:
			_dirty[chunk] = 1
			_arrived[chunk] = 1
		if mapped:
			_contact[c] = mini(255,roundi(field.remaining[c]*scale))
	if mapped:
		_upload_contact()
	_refresh_chunks()

func _refresh_chunks() -> void:
	_jobs.clear()
	for chunk in _nx*_nz:
		if _dirty[chunk]:
			_dirty[chunk] = 0
			if _batches[chunk].is_valid() or _arrived.has(chunk):
				_jobs.append(chunk)
	_arrived.clear()
	refreshed = _jobs.size()
	if refreshed >= 48 and _parallel:
		_prepared.resize(refreshed)
		var workers := mini(_chunk_workers,refreshed/16)
		var task := WorkerThreadPool.add_group_task(_prepare_job,refreshed,workers,true,"Paper chunks")
		WorkerThreadPool.wait_for_group_task_completion(task)
		for i in refreshed:
			_commit_chunk(_jobs[i],_prepared[i])
	else:
		for chunk in _jobs:
			_rebuild(chunk)
	_flush_groups()

func apply_pull(burst := false, near_charge := false, vortex := false, harvest := false, aurora := false, bellows := 0.0, tide := -1.0, finish := Finish.PLAIN) -> void:
	if _generation == field.pulse:
		return
	var ranges := field.taken
	if _generation + 1 < field.pulse:
		_dirty.fill(1)
		if _contact_texture:
			_rebuild_contact()
	else:
		var depth := field.remaining
		var scale := 255.0 * field.rise / 0.40
		var changed := false
		var mapped := _contact_texture != null
		# Read final depths once. Flights and payout still see all rounds in order.
		var end := field.dirty_prefix if field.dirty_prefix else ranges.size()
		var links := field.links
		var displaced := field.access != null and field.fringe_recipe != Field.MAP_FRINGE
		# A chain publishes one pulse. Deduplicate repeated cells across
		# all hops and share one dirty bitmap, including border neighbours.
		var seen := PackedByteArray()
		var dense := end >= 3072 and field.dirty_prefix == 0
		if dense:
			seen.resize(field.cell_count)
		var previous := -1
		for i in range(0,end,3):
			var c := ranges[i]
			if dense:
				if seen[c]:
					continue
				seen[c] = 1
			var indices := _touch[c]
			if indices != previous:
				_dirty[indices & 65535] = 1
				_dirty[(indices >> 16) & 65535] = 1
				_dirty[indices >> 32] = 1
				previous = indices
			if mapped:
				var n:=depth[c]
				if displaced and links[c]!=0:
					if links[c]<0:
						c=-links[c]-1
					n=maxi(depth[c],depth[links[c]-1])
				var value := mini(255, roundi(n * scale))
				if _contact[c] != value:
					_contact[c] = value
					changed = true
		if changed:
			_upload_contact()
	_generation = field.pulse
	_refresh_chunks()
	var first_new := _flights.size()
	_launch_flights(ranges,near_charge and not burst,burst)
	if burst:
		_shape_burst(first_new)
	elif tide>=0.0:
		_shape_tide(first_new,minf(tide,1.0))
	elif bellows>0.0:
		_shape_bellows(first_new,clampf(bellows,0.2,1.0))
	elif aurora:
		_shape_aurora(first_new)
	elif harvest:
		_shape_harvest(first_new)
	elif vortex:
		# Group the new scraps into three rotating arms at launch. Existing
		# flights keep their path when the player releases or switches tools.
		for i in range(first_new,_flights.size()):
			var item := _flights[i]
			if item.size() == 12:
				item.append(4.25)
			var id: int = item[0]
			item[8] = (i-first_new)%3 * TAU/3.0 + (field.pulse%12)*TAU/12.0 + (id%11)*0.018
			item.append(0.34 if low else 0.54)
	elif finish!=Finish.PLAIN:
		# Keep the tag above the packet while the flight is in CPU memory.
		# Its path and colour survive the next pulse and a change of nozzle.
		for i in range(first_new,_flights.size()):
			var item := _flights[i]
			item[4] = int(item[4]) | (finish<<10)
			if Finish.stuck(finish):
				var origin: Vector3 = item[1]
				var side: Vector3 = item[6]
				var delay := clampf((origin-field.last_hit).dot(side)*0.15+0.5,0,1)
				item[10] = delay*0.18
				item[3] = 0.27+0.08*delay

# Cache the three axes of the current once per launch. Neighbouring
# pairs trail one another around the lip of a rolling wave.
func _shape_tide(first_new: int, tide: float) -> void:
	var aim := field.last_hit
	var distance := field.last_eye.distance_to(aim)
	var span := minf(distance*0.35,0.57 if low else 0.92)*(0.58+0.42*tide)
	var current := aim.direction_to(field.last_eye)*span
	var pivot := aim+current*0.24
	pivot.y = maxf(pivot.y,aim.y+0.18*span)
	var pairs := maxi(1,ceili((_flights.size()-first_new)*0.5)-1)
	for i in range(first_new,_flights.size()):
		var item := _flights[i]
		if item.size()==12:
			item.append(4.25)
		var j := i-first_new
		item.append(item[6]*(span if j%2==0 else -span))
		item.append(pivot)
		item.append(float(j>>1)/pairs)
		item.append(tide)
		item.append(item[7]*(span*(0.36+0.29*tide)))
		item.append(current)

# Freeze each pulse's pressure at takeoff. Two banks of offset pleats
# open away from the reticle, then close together like a forge bellows.
func _shape_bellows(first_new: int, pressure: float) -> void:
	var aim := field.last_hit
	var distance := field.last_eye.distance_to(aim)
	var span := minf(distance*0.38,0.55 if low else 0.84)*(0.52+0.48*pressure)
	var pivot := aim.move_toward(field.last_eye,minf(distance*0.16,0.42))
	pivot.y = maxf(pivot.y,aim.y+0.18*span)
	for i in range(first_new,_flights.size()):
		var item := _flights[i]
		if item.size()==12:
			item.append(4.25)
		var lateral: Vector3 = item[1]-pivot
		var hand := 1.0 if lateral.dot(item[6])>=0.0 else -1.0
		# Stagger three nested tongues of flame so the outer pleats
		# snap shut a little after the bright inner jet.
		var pleat := float((i-first_new)%3)*0.5
		item.append(span*hand)
		item.append(pivot)
		item.append(pleat)
		item.append(pressure)

# Assign equally spaced places along two curtains, from the aim ring out.
# Only an earned surge gets this silhouette. A held, recharging intake keeps
# its normal path and never re-tags earlier launches.
func _shape_aurora(first_new: int) -> void:
	var aim := field.last_hit
	var distance := field.last_eye.distance_to(aim)
	var span := minf(distance*0.39,0.62 if low else 0.98)
	var pivot := aim.move_toward(field.last_eye,minf(distance*0.14,0.36))
	pivot.y = maxf(pivot.y,aim.y+0.24*span)
	var pairs := maxi(1,ceili((_flights.size()-first_new)*0.5)-1)
	for i in range(first_new,_flights.size()):
		var item := _flights[i]
		var j := i-first_new
		var strand := float(j>>1)/pairs
		if item.size()==12:
			item.append(4.25)
		item[8] = strand
		item.append(span if j%2==0 else -span)
		item.append(pivot)
		item.append(span*(0.25 if low else 0.38))

# Pull into the closest sector of two tilted counter-rotating orbits.
# Cache their pivot and signed span only on this pulse's newly confirmed
# records. A turn or a change of tool never reassigns an in-flight ID.
func _shape_harvest(first_new: int) -> void:
	var aim := field.last_hit
	var ray := field.last_eye.direction_to(aim)
	var distance := field.last_eye.distance_to(aim)
	var span := minf(0.31*distance,0.43 if low else 0.67)
	var pivot := aim-ray*minf(0.21*distance,0.48)
	pivot.y = maxf(pivot.y,aim.y+0.72*span)
	for i in range(first_new,_flights.size()):
		var item := _flights[i]
		var side: Vector3 = item[6]
		var up: Vector3 = item[7]
		var offset: Vector3 = item[1]-aim
		var projected := Vector2(offset.dot(side),offset.dot(up))
		var hand := 1.0 if (i-first_new)%2 == 0 else -1.0
		if projected.length_squared() > 0.0001:
			# Invert the orbital tilt so takeoff starts on the same side.
			item[8] = atan2((projected.y-0.34*hand*projected.x)/0.49,projected.x)
		if item.size() == 12:
			item.append(4.25)
		item.append(span*hand)
		item.append(pivot)

# Only the just-confirmed scraps join the shockwave. A preceding ordinary
# sweep keeps its arrival time even when Q interrupts it mid-flight.
func _shape_burst(first_new: int) -> void:
	var aim := field.last_hit
	var axis := field.last_eye.direction_to(aim)
	var force := (0.67 if low else 1.0) * (1.0 + 0.09 * shock_tier)
	var crown := Vector3.UP*(0.56*force)
	var focus := aim+crown+axis*maxf(0.0,1.04-(aim+crown-field.last_eye).dot(axis))
	for i in range(first_new,_flights.size()):
		var item := _flights[i]
		var id: int = item[0]
		var origin: Vector3 = item[1]
		var side: Vector3 = item[6]
		var up: Vector3 = item[7]
		var offset := origin-aim
		var across := Vector2(offset.dot(side),offset.dot(up))
		var angle := across.angle() if across.length_squared()>0.0001 else float(item[8])
		var radial := side*cos(angle)+up*sin(angle)
		# The expanding front reaches the perimeter last. Close fragments
		# rise away from the lens before the strands converge.
		var distance := minf(1.0,offset.length()*0.24)
		var variation := float(id%17)/16.0
		var kick := (radial*(0.48+0.13*variation)+Vector3.UP*(0.45+0.14*variation))*force
		kick += axis*maxf(0.0,1.12-(origin+kick-field.last_eye).dot(axis))
		item[3] = (0.40 if low else 0.50)+0.065*distance+0.025*variation
		item[8] = snappedf(angle,TAU/(3.0+shock_tier))+0.16*(variation-0.5)
		if item.size()==12:
			item.append(4.25)
		item.append(radial)
		item.append(kick)
		item.append(focus)
		item.append(force)
		item.append(0.075*distance)

func _launch_flights(ranges: PackedInt32Array, reserve := false, burst := false) -> void:
	# Draw confirmed IDs from across the captured footprint, never ornamental clones.
	# Higher throughput forms two then three strands. A 10 Hz stream keeps
	# room for the tail of the preceding three pulses, even at full power.
	var strength := smoothstep(650.0,155000.0,float(field.last_take))
	# At 10 Hz three whole waves plus part of a fourth can overlap.
	# Spread the remaining budget over those waves so a hold stays fluid.
	var reserve_count := BURST_RESERVE + 16 * shock_tier
	var budget := CAP - reserve_count if reserve else CAP
	var desired := mini(60 if reserve else 82,56+roundi(26.0*strength))
	if burst:
		desired += 16 * shock_tier
	elif pulse_interval < 0.10 or (reserve and shock_tier > 0):
		# Meter the higher cadence across the same shared flight pool.
		desired = mini(desired,ceili(budget*pulse_interval/0.32))
	var available := mini(desired,budget - _flights.size())
	if available <= 0:
		return
	var axis := field.last_eye.direction_to(field.last_hit)
	var side := axis.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	var up := side.cross(axis)
	var strands := 1 + int(field.last_take >= 4000) + int(field.last_take >= 70000)
	var groups := ranges.size()/3
	var probes := mini(groups,available*3)
	var passes := ceili(float(probes)/maxi(available,1))
	var accepted := 0
	for j in passes*available:
		# Traverse three interleaved strata to replace behind-camera samples
		# when a large brush reaches farther than the player can see.
		var bin := (j%available)*passes + j/available
		if bin >= probes:
			continue
		var i := 3*(bin*groups/probes)
		var c := ranges[i]
		var p := field.centers[c]
		var id := ranges[i+1]+ranges[i+2]-1
		var y := (id+1-field.first[c])*field.rise
		var origin := _takeoff(id,p,y)
		if field.finishes and field.finishes.loft_time>0.0:
			origin.y += field.finishes.lift(field.finishes.tags[c],id,field.seed_value,p)
		if (origin-field.last_eye).dot(axis) < 0.40 and groups > 1:
			continue
		# Keep a common helix within each strand. A small per-ID lag breaks
		# up the 10 Hz release without freezing a handful of scraps in midair.
		var phase := TAU*float(accepted%strands)/strands + 0.52*(field.pulse%12) + 0.018*(id%23)
		var lifetime := 0.24 + (id%17)*0.006
		_flights.append([id, origin,0.0,lifetime,(_accents[c] << 4) | 1,
			field.last_hit,side,up,phase,strength,0.17*float((id*31)%97)/96.0,
			Vector3(0.85,0.08*(id%11)-0.4,0.18+0.08*(id%7)).normalized()])
		if field.towers:
			# Let the first frames climb out of the visible surface instead
			# of snapping the top 25 cm of a tall bank below its crest.
			_flights.back().append(maxf(4.25,y+0.32))
		accepted += 1
		if accepted == available:
			break
	flying = _flights.size()
	if field.fringe_recipe==Field.MAP_FRINGE and field.floor_area and flying:
		# Every scrap asks for walls in its way on every step. Look them up
		# once for the air they cross.
		var air := Rect2(field.last_eye.x,field.last_eye.z,0.0,0.0).expand(Vector2(field.last_hit.x,field.last_hit.z))
		for item in _flights:
			var origin: Vector3 = item[1]
			air = air.expand(Vector2(origin.x,origin.z))
		field.floor_area.focus(air.grow(1.6))

# A missed primary can end one cell beyond a jittered final sheet. Keep
# the same ray. Only shorten its endpoint to the sheet's rendered plane,
# after any held brush. A loose edge can face a gap, a spent tile or
# the ground beyond the grid. Old booth saves keep their original rule.
func fringe_reach(eye: Vector3, direction: Vector3, reach: float) -> float:
	if not field.fringe or not field.access or not field.live_count or reach<=0.0 \
			or direction.y>=0.0 or eye.y<=field.rise or (eye.x>Field.Plan.JAMB and field.fringe_recipe!=Field.MAP_FRINGE):
		return 0.0
	var floor_hit := eye+direction*(-eye.y/direction.y)
	if floor_hit.z<field.open_min_z or eye.distance_squared_to(floor_hit)>reach*reach:
		return 0.0
	var hit := eye+direction*((maxf(0.004,field.rise)-eye.y)/direction.y)
	var slot := field.physical_cell(hit.x,hit.z)
	var c := field.visible_column(slot)
	if c<0 or field.remaining[c]!=1:
		return 0.0
	if field.fringe_recipe==Field.BOOTH_FRINGE:
		var empty := Field.cell_at(floor_hit.x,floor_hit.z)
		if empty<0 or field.links[empty]!=0 or field.first[empty]!=field.first[empty+1] \
				or field.links[slot]<=0 or field.first[slot]!=field.first[slot+1]:
			return 0.0
	var p := field.centers[c]
	var sheet := _takeoff(field.first[c],p,field.rise)
	# Match ridge.gdshader's wall inset. Even the narrowest slip has a
	# 12.2 mm half-width. Accept only the central 8 mm on the same ray.
	if field.fringe_recipe!=Field.MAP_FRINGE:
		if absf(p.x)<12.0:
			sheet.x = clampf(sheet.x,-11.888,11.888)
		sheet.z = clampf(sheet.z,-9.888,9.888)
	var origin := Vector2(eye.x,eye.z)
	# The reserved 19 cm around a source already includes the full slip
	# and its jitter. Applying it again to a rendered tip rejects visible
	# pieces next to the brass rim. Keep the stricter v1 rule on old saves.
	if hit.distance_squared_to(sheet)>0.008*0.008 or p.y<field.open_min_z \
			or eye.distance_squared_to(Vector3(p.x,0,p.y))>reach*reach \
			or Field._over_reservation(origin,p,true) \
			or (field.fringe_recipe==Field.BOOTH_FRINGE and Field._over_reservation(origin,Vector2(hit.x,hit.z),true)):
		return 0.0
	# A shorter ray changes sample spacing. Require the ordinary sight
	# and column checks to return this very source before offering it.
	var shorter := eye.distance_to(hit)
	var actual := field.aim(eye,direction,shorter)
	return shorter if actual.is_finite() and field.column_at(actual.x,actual.z)==c else 0.0

# Match ridge.gdshader's four staggered centers and per-ID jitter. Starting
# every flight on the grid instead made a 10 cm row visible at lift-off.
func _takeoff(id: int, p: Vector2, height: float) -> Vector3:
	var h := Paper._hash(id ^ (field.seed_value & 0x7fffffff))
	var v := Paper._hash(h + 173)
	var corner := (id / stride) & 3
	var x := p.x + float((corner & 1)*2-1)*0.025 + (float(h >> 24)/255.0-0.5)*0.035
	var z := p.y + float((corner >> 1)*2-1)*0.025 + (float((v >> 4) & 255)/255.0-0.5)*0.035
	# Ground silhouettes at the outer rim are inset into the next cell.
	# Keep the logical takeoff inside its source cell for ID lookup, then
	# apply the same wall inset as the shader in the rendered pose.
	return Vector3(x,maxf(0.004,height),z)

# The few outlying window stacks begin their flights at the visible scrap.
static func _corridor(at: Vector3, origin: Vector3, ceiling: float, area: Surface = null) -> Vector3:
	if area:
		at.y = clampf(at.y,0.0,ceiling)
		# Curl back from display wells and railings. The source is always
		# clear and the nozzle's path was checked by the physical pull.
		var p := Vector2(origin.x,origin.z)
		var q := Vector2(at.x,at.z)
		if area.near_obstacle(Rect2(p,q-p).abs()) and not area.same_area(p,q):
			at.x = origin.x
			at.z = origin.z
		return at
	var side := 12.48 if absf(origin.x)>12.0 else 11.95
	return at.clamp(Vector3(-side,0.0,-9.95),Vector3(side,ceiling,9.95))

# Peel off the floor, spiral around the line of aim, then tighten the
# helix into a straight approach. The mouth stays live throughout a turn.
static func flight_position(item: Array, nozzle: Vector3, t: float, area: Surface = null) -> Vector3:
	if item.size()==HARVEST_FIELDS:
		return _harvest_position(item,nozzle,t,area)
	if item.size()==AURORA_FIELDS:
		return _aurora_position(item,nozzle,t,area)
	if item.size()==BELLOWS_FIELDS:
		return _bellows_position(item,nozzle,t,area)
	if item.size()==TIDE_FIELDS:
		return _tide_position(item,nozzle,t,area)
	if item.size()==BURST_FIELDS:
		return _burst_position(item,nozzle,t,area)
	var origin: Vector3 = item[1]
	var aim: Vector3 = item[5]
	var side: Vector3 = item[6]
	var up: Vector3 = item[7]
	var strength: float = item[9]
	var lag: float = item[10]
	var u := t - lag*t*(1.0-t)*3.0
	var gather := smoothstep(0.0,0.68,u)
	var axis := origin.lerp(aim,0.97*gather)
	var reach := clampf(nozzle.distance_to(aim)*0.67,0.38,1.0)
	var angle: float = item[8] + u*(4.2 + 2.0*strength + 3.6*u)
	var radius := (0.18+strength*0.14+lag*0.25)*smoothstep(0.0,0.32,u)*(1.0-smoothstep(0.50,0.94,u))
	if item.size()==VORTEX_FIELDS:
		# Accelerate through the base of the funnel, then collapse ahead
		# of the moving socket. Keep original takeoff and arrival times.
		var opening: float = item[13]
		angle = item[8] + u*(5.2+6.8*u)
		radius = opening*smoothstep(0.0,0.28,u)*(1.0-smoothstep(0.32,0.9,u))
		axis = origin.lerp(aim,smoothstep(0.0,0.46,u))
		axis.y += opening*sin(PI*u)*0.56
	var curl := (side*cos(angle) + up*sin(angle))*radius
	var lift := (up*0.22 + Vector3.UP*(0.23+lag))*sin(PI*u)
	var kind := int(item[4])>>10
	if kind:
		var arc := sin(PI*u)
		if kind==Finish.DAMP or kind==Finish.TIDE:
			# A travelling fold, then a narrow sheet under tension.
			axis = origin.lerp(aim,smoothstep(0.20,0.84,u))
			curl = side*arc*(lag-0.09)*1.6
			lift = Vector3.UP*arc*(0.34+0.38*sin(3.0*u+lag*5.0))
		elif kind==Finish.FROST:
			lift += (origin-aim).normalized()*0.28*sin(PI*sqrt(u))
		elif kind==Finish.HEAT:
			lift += Vector3.UP*0.62*arc
		elif kind==Finish.ORBIT:
			curl *= 1.65
			lift += Vector3.UP*0.23*arc
		elif kind==Finish.DRAFT:
			curl = Vector3.BACK*0.53*arc*signf(aim.z-nozzle.z)
		elif kind==Finish.ARC:
			curl *= 0.34
	var at := axis + (curl+lift)*reach
	var ceiling: float = item[12] if item.size()>12 else 4.25
	at = _corridor(at,origin,ceiling,area)
	# Ease into the last few centimetres so even the shortest flight cannot
	# vanish a long way from the lip on its penultimate physics tick.
	var travel := u*u*(2.0-u)
	travel += u*u*u*u*(1.0-u)
	return at.lerp(nozzle,travel)

# A breaking crest rolls up, out and back under itself. Stagger the roll
# along both streams and let the foaming tips enter the nozzle first.
static func _tide_position(item: Array, nozzle: Vector3, t: float, area: Surface = null) -> Vector3:
	var origin: Vector3 = item[1]
	var wing: Vector3 = item[13]
	var pivot: Vector3 = item[14]
	var along: float = item[15]
	var lift: Vector3 = item[17]
	var current: Vector3 = item[18]
	var angle := 5.2*t+2.35*along-1.58
	var width := 0.60+0.36*cos(angle)
	var swell := wing*width+lift*(0.87+0.81*sin(angle))
	var at := pivot+swell+current*(0.24*along+0.39*t)
	at = _corridor(at,origin,item[12],area)
	var gather := smoothstep(0.0,0.30+0.045*along,t)
	return origin.lerp(at,gather).lerp(nozzle,smoothstep(0.51-0.13*along,1.0,t))

static func _bellows_position(item: Array, nozzle: Vector3, t: float, area: Surface = null) -> Vector3:
	var origin: Vector3 = item[1]
	var side: Vector3 = item[6]
	var up: Vector3 = item[7]
	var wing: float = item[13]
	var pivot: Vector3 = item[14]
	var pleat: float = item[15]
	var heat: float = item[16]
	var spark: float = item[10]*4.0
	var close := smoothstep(0.32+0.10*pleat,0.72,t)
	var width := (0.29+0.46*pleat+0.32*spark)*(1.0-close)
	var lift := (0.21+0.39*spark+0.22*(1.0-pleat)+close*(0.18+0.36*heat))
	var draft := pivot+side*(width*wing)+up*(lift*absf(wing))
	draft = _corridor(draft,origin,item[12],area)
	var at := origin.lerp(draft,smoothstep(0.0,0.30+0.065*spark,t))
	return at.lerp(nozzle,smoothstep(0.40+0.08*pleat,1.0,t))

# Keep the wave phase in seconds so adjacent scraps crest together even
# though the captured IDs have different travel times. The inner folds
# reach the intake first, drawing the outer edges into the moving socket.
static func _aurora_position(item: Array, nozzle: Vector3, t: float, area: Surface = null) -> Vector3:
	var origin: Vector3 = item[1]
	var side: Vector3 = item[6]
	var up: Vector3 = item[7]
	var along: float = item[8]
	var lane: float = item[13]
	var pivot: Vector3 = item[14]
	var height: float = item[15]
	var phase: float = 8.4*along-22.0*t*item[3]+0.52*signf(lane)
	var crest := height*(0.96+0.83*sin(phase))
	var wing := side*lane*(0.17+0.83*along)+up*crest
	var gather := smoothstep(0.0,0.29+0.045*along,t)
	var fold := smoothstep(0.41+0.11*along,0.91,t)
	var at := _corridor(pivot+wing*(1.0-fold),origin,item[12],area)
	return origin.lerp(at,gather).lerp(nozzle,smoothstep(0.41+0.085*along,1.0,t))

# Lift first without crossing the reticle. At mid-flight the two tilted
# rings tighten, accelerate and braid into the moving intake.
static func _harvest_position(item: Array, nozzle: Vector3, t: float, area: Surface = null) -> Vector3:
	var origin: Vector3 = item[1]
	var side: Vector3 = item[6]
	var up: Vector3 = item[7]
	var lane: float = item[13]
	var pivot: Vector3 = item[14]
	var hand := signf(lane)
	var u: float = t-2.0*item[10]*t*(1.0-t)
	var gather := smoothstep(0.0,0.34,u)
	var fold := smoothstep(0.43,0.93,u)
	var angle: float = item[8]+hand*(2.1*u+5.2*u*u)
	var x := cos(angle)
	var y := 0.49*sin(angle)+0.34*hand*x
	var rim := (side*x+up*y)*absf(lane)
	var at := origin.lerp(pivot+rim*(1.0-fold),gather)
	at.y += 0.46*absf(lane)*gather*(1.0-gather)
	at = _corridor(at,origin,item[12],area)
	return at.lerp(nozzle,smoothstep(0.43,1.0,u))

# Lift out of the pile, hold a crisp expanding rim and then twist inward.
# The socket is intentionally supplied every frame, never cached on launch.
static func _burst_position(item: Array, nozzle: Vector3, t: float, area: Surface = null) -> Vector3:
	var origin: Vector3 = item[1]
	var side: Vector3 = item[6]
	var up: Vector3 = item[7]
	var ceiling: float = item[12]
	var radial: Vector3 = item[13]
	var kick: Vector3 = item[14]
	var focus: Vector3 = item[15]
	var force: float = item[16]
	var lag: float = item[17]
	var u := t-4.0*lag*t*(1.0-t)
	var peel := 1.0-pow(1.0-minf(1.0,u/0.24),3.0)
	var gather := smoothstep(0.16,0.72,u)
	var angle: float = item[8]+force*(u*2.5+u*u*5.4)
	var curl := side*cos(angle)+up*sin(angle)
	var rim := radial.lerp(curl,smoothstep(0.16,0.46,u))*(0.55*force)
	var at := (origin+kick*peel).lerp(focus+up*(0.18*force)+rim,gather)
	at = _corridor(at,origin,ceiling,area)
	return at.lerp(nozzle,smoothstep(0.38,1.0,u))

static func flight_pose(item: Array, nozzle: Vector3, t: float, area: Surface = null) -> Transform3D:
	var id: int = item[0]
	var axis: Vector3 = item[11]
	var roll := (3.4+id%7)*t*(0.70+0.50*t)
	var flutter := 0.42*sin(16.0*t+float(id%11))*sin(PI*t)
	var tip := Basis(axis,roll if id%2 else -roll)
	var spin := Basis(Vector3.UP,t*(1.6+id%4)+flutter)
	# Only compress the final tip as the scrap passes through the slot.
	var fold := 1.0-0.90*smoothstep(0.89,1.0,t)
	var at := flight_position(item,nozzle,t,area)
	if not area and t < 0.25:
		var ceiling: float = item[12] if item.size()>12 else 4.25
		var start: Vector3 = item[1]
		var side := 12.48 if absf(start.x)>12.0 else 11.888
		var inset := at.clamp(Vector3(-side,0,-9.888),Vector3(side,ceiling,9.888))
		at = inset.lerp(at,smoothstep(0.0,0.25,t))
	return Transform3D((spin*tip).scaled(Vector3.ONE*fold),at)

# The 100M ID uses only three bits in Z. Static flight marks replace the
# ground wash. 1/2 are Aurora lanes, 3..19 Bellows heat, 20..36 Tide.
static func flight_data(item: Array) -> Color:
	var id: int = item[0]
	var high := id>>24
	if item.size()==AURORA_FIELDS:
		high |= 8 if item[13]>0.0 else 16
	elif item.size()==BELLOWS_FIELDS:
		high |= (3+roundi((item[16]-0.2)*20.0))<<3
	elif item.size()==TIDE_FIELDS:
		high |= (20+roundi(item[16]*16.0))<<3
	var packet := int(item[4])
	if packet>=1024:
		var code := (packet>>10)-1
		high = -(high | 8 | ((code&3)<<9))
		packet = (packet&1023) | ((code>>2)<<10)
	return Color((id&4095)-2048,((id>>12)&4095)-2048,high,packet)

func animate_finishes(delta: float, pull: MaterialPull, calm: bool) -> void:
	if not calm:
		_finish_clock = fposmod(_finish_clock+delta,TAU*10.0)
		ground_material.set_shader_parameter("finish_clock",_finish_clock)
	elif _finish_clock!=0.0:
		_finish_clock = 0.0
		ground_material.set_shader_parameter("finish_clock",0.0)
	if field.finishes.family in [Finish.ORBIT,Finish.HEAT,Finish.PRISM]:
		field.finishes.loft_time = _finish_clock
		field.finishes.updraft = minf(pull.rush,1.0)
	var tug := Vector4.ZERO
	if pull.straining or (pull.flash>0.0 and pull.released):
		tug = Vector4(pull.origin.x,pull.origin.z,pull.radius,0.15+pull.pressure()*0.85 if pull.straining else -pull.flash*3.0)
	if tug!=_last_tug:
		ground_material.set_shader_parameter("tug",tug)
		_last_tug = tug
	var rush := minf(pull.rush,1.0)
	if rush!=_last_rush:
		ground_material.set_shader_parameter("rush",rush)
		_last_rush = rush

func animate(delta: float, nozzle: Vector3) -> void:
	_update_detail(nozzle)
	if _flights.is_empty():
		return
	# The scraps are opaque. Fill a retired slot with the last live scrap
	# rather than shifting every later ID and uploading all their dyes again.
	var slot := 0
	var live := _flights.size()
	while slot < live:
		var item := _flights[slot]
		var age: float = item[2] + delta
		if age >= item[3]:
			live -= 1
			if slot != live:
				_flights[slot] = _flights[live]
			continue
		item[2] = age
		var id: int = item[0]
		var t: float = age/item[3]
		var pose := flight_pose(item,nozzle,t,field.floor_area if field.fringe_recipe==Field.MAP_FRINGE else null)
		RenderingServer.multimesh_instance_set_transform(_flight_batch,slot,pose)
		if _flight_ids[slot] != id:
			RenderingServer.multimesh_instance_set_custom_data(_flight_batch,slot,flight_data(item))
			_flight_ids[slot] = id
		slot += 1
	if slot != _flights.size():
		_flights.resize(slot)
	flying = slot
	RenderingServer.multimesh_set_visible_instances(_flight_batch,flying)

func release() -> void:
	_bounds.clear()
	_contact.clear()
	_contact_texture = null
	_accents.clear()
	_audit.clear()
	for instance in _group_instance:
		if instance.is_valid():
			RenderingServer.free_rid(instance)
	for batch in _group_batch:
		if batch.is_valid():
			RenderingServer.free_rid(batch)
	if _flight_instance.is_valid():
		RenderingServer.free_rid(_flight_instance)
		RenderingServer.free_rid(_flight_batch)
	_flight_instance = RID()
	_flight_batch = RID()
	_instances.clear()
	_batches.clear()
	_group_instance.clear()
	_group_batch.clear()
	_chunk_data.clear()
	_managed.clear()
	_packets.clear()
	_group_capacity.clear()
	_group_count.clear()
	_group_lod.clear()
	_group_dirty.clear()
	_group_center.clear()
	_group_reach.clear()
	_lod_mesh.clear()
	_mesh = null
	ground_material = null
	_flights.clear()
	_capacity.clear()
	_counts.clear()
	_dirty.clear()
	flying = 0
	count = 0
	field = null
