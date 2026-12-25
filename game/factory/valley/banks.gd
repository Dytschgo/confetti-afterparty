extends Node3D
const Mill = preload("res://game/factory/valley/mill.gd")
const Valley = preload("res://game/factory/valley/valley_architecture.gd")
const Ridge = preload("res://game/factory/valley/confetti_ridge.gdshader")
const Layout = preload("res://game/factory/valley/layout.gd")
# The rendered columns store compact pile heights. Credit six pieces per load unit.
const PAPER_PER_LOAD := 6
const View = preload("res://game/scale/view.gd")
const Field = preload("res://game/scale/field.gd")
const Paper = preload("res://game/buried/packed_pile_view.gd")
# One hall piece fills this much of its pile. A pull lifts the same volume here,
# so the machine a player brings cuts as deep as it did in the previous room.
const HALL_PIECE := Field.PITCH * Field.PITCH * 0.007
const SIDES := [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]
const FLIGHTS := 256

class Bank:
	var view: MultiMeshInstance3D
	var far_view: MultiMeshInstance3D
	var radius: float
	var left := 0
	var capacity := 0
	var mill := -1
	var dye: Color
	var feet := PackedVector3Array()
	var loads := PackedInt32Array()
	var ids := PackedFloat32Array()
	var live := 0
	var span := 0 # Cells along one side of the slot grid.
	var slots := PackedInt32Array() # Live column -> grid cell.
	var at := PackedInt32Array() # Grid cell -> live column, or -1.
	var touched: Dictionary = {}
	var views: Array[MultiMeshInstance3D] = [] # Near to far.
	var pitch := 0.16
	var step := 0.0001 # Metres of paper in one load unit.
	var glow := PackedFloat32Array() # Sunlight on each column.
	var tall := 0.0
	var dune := false

## The great drifts beside the avenue and out in the meadows: x, z, radius,
## height and whose paper it is. Clear of every road, hedge, lamp and canal.
const DUNES := [
	[-21.0,60.5,9.7,5.2,0], [21.0,60.0,9.7,5.4,1], [-25.5,48.6,7.4,4.2,2], [26.0,48.4,7.4,4.0,3],
	[-64.0,62.0,11.5,5.4,3], [64.0,62.0,11.5,5.4,2], [-66.5,12.0,7.5,3.2,1], [66.5,11.0,7.5,3.4,0],
	[65.0,-15.0,11.0,5.2,2], [36.2,-18.0,6.4,3.2,1], [-69.5,-28.0,8.0,4.0,3], [-31.8,-27.0,3.4,1.7,2],
]
const DUNE_PITCH := 0.32
const DUNE_TILE := 4.8
const DUNE_LOOSE := 10.0
## Paper higher than this is a wall: cut into it, or walk round.
const WALL_WALKING := 1.3
const WALL_DRIVING := 1.55

var banks: Array[Bank] = []
var _rng := RandomNumberGenerator.new()
var _pull := MultiMeshInstance3D.new()
var _low: bool
var _calm: bool
var _pitch: float
var _packet: Mesh
var _core: Mesh
var _heap: Mesh # A dune close by, from the road, and far away.
var _drift: Mesh
var _core_wide: Mesh
var _world: Valley
var _papers: Array[ShaderMaterial] = []
# The halls' own flight paths, fed with this level's pulls.
var _shaper := View.new()
var _flights: Array[Array] = [] # [flight record, local origin]
var _pulse := 0
var last_hit := Vector3.INF
var _wave := MeshInstance3D.new()
var _wave_time := -1.0
var _extent := 0.0


func build(world: Valley, low: bool, calm: bool, sunfire := false) -> void:
	_rng.seed = 611
	_world = world
	_low = low
	_calm = calm
	_pitch = 0.18 if low else 0.16
	var paper := ShaderMaterial.new()
	paper.shader = Ridge
	_print(paper)
	paper.set_shader_parameter("pitch",_pitch)
	paper.set_shader_parameter("calm",calm)
	_packet = _mesh(paper,14 if low else 20,4 if low else 8)
	_core = _mesh(paper,0,4)
	var wide := paper.duplicate() as ShaderMaterial
	wide.set_shader_parameter("pitch",DUNE_PITCH)
	wide.set_shader_parameter("crest",24.0 if low else 40.0)
	wide.set_shader_parameter("hanging",8.0 if low else 24.0)
	_heap = _mesh(wide,32 if low else 64,4,8)
	var road := wide.duplicate() as ShaderMaterial
	road.set_shader_parameter("crest",12.0 if low else 18.0)
	road.set_shader_parameter("hanging",4.0 if low else 6.0)
	road.set_shader_parameter("paper_scale",(Paper.LOW_SCALE if low else 1.0)*1.75)
	_drift = _mesh(road,16 if low else 24,4)
	_core_wide = _mesh(road,0,4)
	_papers = [paper,wide,road]
	for site in world.factories:
		var dye: Color = Mill.PAPER[site.index]
		_mound(site.position + Vector3(-8.1,0,4),2.35,dye,site.index)
		_mound(site.position + Vector3(7,0,3),3.1,dye,site.index)
		_mound(site.position + Vector3(-2,0,-6),2.4,dye,site.index)
		if site.index == 1:
			_mound(site.threshold() + site.outward()*2.0,1.79,dye)
		else:
			_mound(site.threshold() + site.outward()*3,2.36,dye)
		_mound(Vector3(site.position.x,0,8.9),2.7,dye)
	for lane in Valley.BRIDGES.size():
		var x: float = Valley.BRIDGES[lane]
		for j in 6:
			var offset := -1.52 if j%2 else 1.62
			_mound(Vector3(x+offset,0,54.5-j*6.45),2.65,Mill.PAPER[(lane+j)%4])
	for i in 6:
		_mound(Vector3(-34+13*i,0,43),3.55,Mill.PAPER[i%4])
	for j in 4:
		_mound(Vector3(Layout.SITES[3].x,0,-38.5-j*4.2),1.92,Mill.PAPER[3])
	for j in 2:
		_mound(Vector3(2.2-0.7*j,0,60.95+j*5.4),2.65,Mill.PAPER[2-j])
	for spot: Array in DUNES:
		_dune(Vector3(spot[0],0,spot[1]),spot[2],spot[3],Mill.PAPER[spot[4]])
	_shaper.field = Field.new()
	_shaper.low = low or calm
	var scrap := Paper.piece_mesh(32)
	var flight := ShaderMaterial.new()
	flight.shader = View.RIDGE
	_print(flight)
	flight.set_shader_parameter("airborne",true)
	flight.set_shader_parameter("quiet_light",true)
	scrap.surface_set_material(0,flight)
	var flying := MultiMesh.new()
	flying.transform_format = MultiMesh.TRANSFORM_3D
	flying.use_custom_data = true
	flying.mesh = scrap
	flying.instance_count = FLIGHTS
	flying.visible_instance_count = 0
	_pull.multimesh = flying
	_pull.custom_aabb = AABB(Vector3(-90,-4,-130),Vector3(180,40,220))
	_pull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pull.hide()
	add_child(_pull)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.975
	ring.outer_radius = 1.0
	ring.rings = 72
	ring.ring_segments = 6
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color = Color("ffd175") if sunfire else Color("7cfff2")
	ring.material = light
	_wave.mesh = ring
	_wave.hide()
	add_child(_wave)


func _print(material: ShaderMaterial) -> void:
	var palette := PackedVector4Array()
	for c: Color in Paper.COLORS:
		palette.append(Vector4(c.r,c.g,c.b,1.0))
	var regions := PackedVector4Array()
	var size := Vector2(Paper.PAPER_ATLAS.get_size())
	for r: Rect2i in Paper.ATLAS_REGIONS:
		regions.append(Vector4(r.position.x/size.x,r.position.y/size.y,r.size.x/size.x,r.size.y/size.y))
	material.set_shader_parameter("palette",palette)
	material.set_shader_parameter("atlas_regions",regions)
	material.set_shader_parameter("paper_atlas",Paper.PAPER_ATLAS)
	material.set_shader_parameter("use_atlas",not _low)
	material.set_shader_parameter("paper_scale",Paper.LOW_SCALE if _low else 1.0)


## The same circle the halls draw on their paper: centre, radius and strength.
func show_brush(center: Vector3, radius: float, strength: float) -> void:
	for paper in _papers:
		paper.set_shader_parameter("brush",Vector4(center.x,center.z,radius,strength))


func _mesh(material: Material, cards: int, rim_points: int, across := 4) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(material)
	var box := BoxMesh.new().surface_get_arrays(0)
	for i in box[Mesh.ARRAY_INDEX]:
		st.set_uv(Vector2(-1,0))
		st.set_uv2(Vector2.ZERO)
		st.set_normal(box[Mesh.ARRAY_NORMAL][i])
		st.add_vertex(box[Mesh.ARRAY_VERTEX][i]+Vector3.UP*0.5)
	var corners := [Vector3(-1,0,-1),Vector3(1,0,-1),Vector3(1,0,1),Vector3(-1,0,1)]
	var rim: Array[Vector3] = []
	for i in rim_points:
		var side := i*4/rim_points
		rim.append(corners[side].lerp(corners[(side+1)%4],float(i*4%rim_points)/rim_points))
	for i in cards:
		var uv := Vector2((i%across+0.5)/across,(floori(float(i)/across)+0.5)*across/cards)-Vector2.ONE*0.5
		st.set_uv(Vector2(i,0))
		st.set_uv2(uv)
		st.set_normal(Vector3.UP)
		for j in rim_points:
			st.add_vertex(Vector3.ZERO)
			st.add_vertex(rim[j])
			st.add_vertex(rim[(j+1)%rim_points])
	st.index()
	return st.commit()


func _batch(mesh: Mesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	return mm


## A round heap. Dunes are the same shape, cut into square tiles so that each
## part is drawn as finely as it is near.
func _mound(p: Vector3, r: float, color: Color, id := -1) -> void:
	var bank := Bank.new()
	bank.radius = r
	bank.mill = id
	bank.dye = color
	bank.pitch = _pitch
	var n := ceili(r/_pitch)
	_fill(bank,p,Vector2.ZERO,r,r*0.34,Vector2i(-n,-n),Vector2i(n,n))


func _dune(p: Vector3, r: float, peak: float, color: Color) -> void:
	var cells := ceili(DUNE_TILE/DUNE_PITCH)
	var n := ceili(r/DUNE_PITCH)
	for tz in range(floori(-float(n)/cells),ceili(float(n)/cells)+1):
		for tx in range(floori(-float(n)/cells),ceili(float(n)/cells)+1):
			var middle := Vector2(tx,tz)*cells*DUNE_PITCH
			if middle.length() > r+DUNE_TILE*0.72:
				continue
			var bank := Bank.new()
			bank.radius = DUNE_TILE*0.75
			bank.dye = color
			bank.pitch = DUNE_PITCH
			bank.dune = true
			var half := cells/2
			_fill(bank,p,middle,r,peak,Vector2i(-half,-half),Vector2i(cells-half-1,cells-half-1))


func _fill(bank: Bank, p: Vector3, middle: Vector2, r: float, peak: float, first: Vector2i, last: Vector2i) -> void:
	p.y = Layout.elevation(p.z)+0.055
	var pitch := bank.pitch
	# One load unit is the same volume of paper in every heap. A dune is loose:
	# the same pieces fill more room, so a pull bites deep and the sale of the
	# whole valley stays what it was worth.
	bank.step = 0.0001*_pitch*_pitch/(pitch*pitch)*(DUNE_LOOSE if bank.dune else 1.0)
	var half := maxi(maxi(-first.x,-first.y),maxi(last.x,last.y))
	bank.span = 2*half+3
	bank.at.resize(bank.span*bank.span)
	bank.at.fill(-1)
	var wave := 2.65/r if bank.dune else 1.0
	for j in range(first.x,last.x+1):
		for k in range(first.y,last.y+1):
			var x := middle.x+j*pitch
			var z := middle.y+k*pitch
			var d := (x*x+z*z)/(r*r)
			var profile := 1.0-d+0.064*sin((x*3+z*2)*wave)+0.052*cos((z*4-x)*wave)
			if bank.dune:
				profile += 0.05*sin(x*0.9+0.6*z)*(1.0-d)
			if profile <= 0:
				continue
			var h := peak*pow(profile,1.37)*(0.95+0.1*cos((x*2.2-z)*wave))+_rng.randf_range(0.012,0.053)
			var load_units := roundi(h/bank.step)
			var cell := (k+half+1)*bank.span+j+half+1
			bank.at[cell] = bank.feet.size()
			bank.slots.append(cell)
			bank.feet.append(Vector3(j*pitch,0,k*pitch))
			bank.loads.append(load_units)
			bank.ids.append(_rng.randf())
			# How squarely this part of the heap faces the low sun.
			var lean := 2.74*peak/(r*r)*pow(profile,0.37)
			bank.glow.append(clampf(Vector3(x*lean,1.0,z*lean).normalized().dot(Valley.SUN),0.0,1.0))
			bank.capacity += load_units
			bank.tall = maxf(bank.tall,h)
	bank.live = bank.feet.size()
	bank.left = bank.capacity
	if bank.live == 0:
		return
	banks.append(bank)
	bank.view = MultiMeshInstance3D.new()
	bank.view.position = p+Vector3(middle.x,0,middle.y)
	bank.view.rotation.x = atan(0.5) if p.z < -36 and p.z > -54 else 0.0
	bank.far_view = MultiMeshInstance3D.new()
	bank.views = [bank.view,bank.far_view]
	var looks: Array[Mesh] = [_packet,_core]
	var edges: Array[float] = [14.0 if _low else 22.0]
	if bank.dune:
		looks.assign([_heap,_drift,_core_wide])
		edges.assign([9.0,26.0] if _low else [13.0,46.0])
		bank.views.insert(1,MultiMeshInstance3D.new())
	var buffer := _buffer(bank)
	var reach := (maxi(half,1)+1)*pitch
	for i in bank.views.size():
		var view := bank.views[i]
		if i > 0:
			view.visibility_range_begin = edges[i-1]
		if i < edges.size():
			view.visibility_range_end = edges[i]
		view.multimesh = _batch(looks[i],bank.live)
		view.multimesh.buffer = buffer
		view.custom_aabb = AABB(Vector3(-reach,-0.1,-reach),Vector3(2*reach,bank.tall+0.4,2*reach))
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.transform = bank.view.transform
		add_child(view)


## All columns at once: pose, dye and the four numbers the shader reads.
func _buffer(bank: Bank) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(bank.live*20)
	var k := 0
	for i in bank.live:
		var foot := bank.feet[i]
		var slope := _drop(bank,i,bank.dune)
		out[k] = 1.0
		out[k+3] = foot.x
		out[k+5] = bank.loads[i]*bank.step
		out[k+10] = 1.0
		out[k+11] = foot.z
		out[k+12] = bank.dye.r
		out[k+13] = bank.dye.g
		out[k+14] = bank.dye.b
		out[k+15] = bank.dye.a
		out[k+16] = bank.ids[i]
		out[k+17] = slope.x
		out[k+18] = slope.y
		out[k+19] = bank.glow[i]
		k += 20
	return out


## The deepest exposed side tells the shader where to hang loose scraps.
## A tile's own edge is not a cut: the next tile stands there.
func _drop(bank: Bank, i: int, whole: bool) -> Vector2:
	var drop := 0
	var side := 0
	for k in 4:
		var next := bank.at[bank.slots[i]+SIDES[k].y*bank.span+SIDES[k].x]
		if next < 0 and whole:
			continue
		var fall := bank.loads[i]-(bank.loads[next] if next >= 0 else 0)
		if fall > drop:
			drop = fall
			side = k
	return Vector2(drop*bank.step,side)


func _update_column(bank: Bank, i: int) -> void:
	var pose := Transform3D(Basis.from_scale(Vector3(1,bank.loads[i]*bank.step,1)),bank.feet[i])
	var slope := _drop(bank,i,false)
	for view in bank.views:
		view.multimesh.set_instance_transform(i,pose)
		view.multimesh.set_instance_custom_data(i,Color(bank.ids[i],slope.x,slope.y,bank.glow[i]))
		view.multimesh.set_instance_color(i,bank.dye)


## Lift confirmed scraps out of the cut and hand them to the halls' flight paths.
func _launch(tops: PackedVector3Array, dye: Color, eye: Vector3, volume: float, style: Dictionary) -> void:
	var burst: bool = style.get("burst",false)
	var strength := smoothstep(650.0,155000.0,volume)
	var count := mini(mini(82,56+roundi(26.0*strength))+(16*_shaper.shock_tier if burst else 0),
		mini(FLIGHTS-_flights.size(),tops.size()*3))
	if _low or _calm:
		count = mini(count,34)
	if count <= 0:
		return
	# Flight paths expect a room-sized space around the target.
	var base := last_hit-Vector3.UP*3.0
	var from := eye-base
	var target := last_hit-base
	var axis := from.direction_to(target)
	var side := axis.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	var up := side.cross(axis)
	var accent := 0
	var closest := INF
	for i in Paper.COLORS.size():
		var gap := Vector3(dye.r,dye.g,dye.b).distance_squared_to(Vector3(Paper.COLORS[i].r,Paper.COLORS[i].g,Paper.COLORS[i].b))
		if gap < closest:
			closest = gap
			accent = i
	var strands := 1+int(volume >= 4000)+int(volume >= 70000)
	var born: Array[Array] = []
	for i in count:
		var id := _rng.randi_range(0,99999999)
		var origin := tops[_rng.randi_range(0,tops.size()-1)]-base
		origin += Vector3(_rng.randf_range(-0.5,0.5)*_pitch,0,_rng.randf_range(-0.5,0.5)*_pitch)
		if (origin-from).dot(axis) < 0.40 and tops.size() > 1:
			continue
		var phase := TAU*float(i%strands)/strands+0.52*(_pulse%12)+0.018*(id%23)
		born.append([id,origin,0.0,0.24+(id%17)*0.006,(7 << 7)|(accent << 4)|1,target,side,up,phase,strength,
			0.17*float((id*31)%97)/96.0,Vector3(0.85,0.08*(id%11)-0.4,0.18+0.08*(id%7)).normalized(),12.0])
	_shaper._flights = born
	_shaper.field.last_eye = from
	_shaper.field.last_hit = target
	if burst:
		_shaper._shape_burst(0)
	elif style.get("tide",-1.0) >= 0.0:
		_shaper._shape_tide(0,style.tide)
	elif style.get("bellows",0.0) > 0.0:
		_shaper._shape_bellows(0,style.bellows)
	elif style.get("aurora",false):
		_shaper._shape_aurora(0)
	elif style.get("harvest",false):
		_shaper._shape_harvest(0)
	elif style.get("vortex",false):
		for i in born.size():
			born[i][8] = i%3*TAU/3.0+(_pulse%12)*TAU/12.0+(int(born[i][0])%11)*0.018
			born[i].append(0.34 if _shaper.low else 0.54)
	for item in born:
		_flights.append([item,base])


func set_shock_tier(tier: int) -> void:
	_shaper.shock_tier = tier


func animate(dt: float, mouth: Vector3, clock: float) -> void:
	var mm := _pull.multimesh
	var slot := 0
	for flight in _flights:
		var item: Array = flight[0]
		item[2] += dt
		if item[2] >= item[3]:
			continue
		var base: Vector3 = flight[1]
		var pose := View.flight_pose(item,mouth-base,item[2]/item[3])
		pose.origin += base
		mm.set_instance_transform(slot,pose)
		mm.set_instance_custom_data(slot,View.flight_data(item))
		_flights[slot] = flight
		slot += 1
	_flights.resize(slot)
	mm.visible_instance_count = slot
	_pull.visible = slot > 0
	var age := (clock-_wave_time)/0.48
	_wave.visible = age < 1.0
	if _wave.visible:
		var r := maxf(0.01,_extent*(1.0-pow(1.0-age,2)))
		_wave.scale = Vector3(r,1,r)


func _accessible(bank: Bank, origin: Vector3) -> bool:
	if bank.live == 0:
		return false
	if bank.mill < 0:
		return true
	var local := origin - _world.factories[bank.mill].position
	return absf(local.x) <= Mill.WIDTH and absf(local.z) <= Mill.DEPTH


# All collection paths walk backwards. Replacing an exhausted column with
# the last live one keeps both meshes dense without charging for it twice.
func _take_column(bank: Bank, i: int, amount: int) -> void:
	bank.loads[i] -= amount
	bank.left -= amount
	var cell := bank.slots[i]
	bank.touched[cell] = true
	if bank.loads[i] > 0:
		return
	bank.live -= 1
	bank.at[cell] = -1
	if i != bank.live:
		bank.feet[i] = bank.feet[bank.live]
		bank.loads[i] = bank.loads[bank.live]
		bank.ids[i] = bank.ids[bank.live]
		bank.glow[i] = bank.glow[bank.live]
		bank.slots[i] = bank.slots[bank.live]
		bank.at[bank.slots[i]] = i
		bank.touched[bank.slots[i]] = true


func _settle(bank: Bank) -> void:
	var fresh := {}
	for cell: int in bank.touched:
		fresh[cell] = true
		for side: Vector2i in SIDES:
			fresh[cell+side.y*bank.span+side.x] = true
	bank.touched.clear()
	for cell: int in fresh:
		if bank.at[cell] >= 0:
			_update_column(bank,bank.at[cell])
	for view in bank.views:
		view.multimesh.visible_instance_count = bank.live
		view.visible = bank.live > 0


# The Valley uses sloping, individually depleted ridges. Trace the visible
# column height so a crosshair on a tall side or a bare gap behaves honestly.
func aim(eye: Vector3, direction: Vector3, reach_m: float) -> Vector3:
	var best := reach_m
	var hit := Vector3.INF
	var level := Vector2(direction.x, direction.z)
	for bank in banks:
		if bank.live == 0:
			continue
		# A heap the line of sight passes by, seen from above, cannot be hit.
		var place := Vector2(bank.view.position.x - eye.x, bank.view.position.z - eye.z)
		var beside := bank.radius + bank.pitch + 0.018 * best + 1.0
		var along_ground := clampf(place.dot(level) / maxf(level.length_squared(), 0.0001), 0.0, best)
		if place.distance_squared_to(level * along_ground) > beside * beside:
			continue
		if not _accessible(bank, eye) or bank.view.position.distance_to(eye) > best + bank.radius + 1.0:
			continue
		var frame := bank.view.transform
		for i in bank.live:
			var foot := frame * bank.feet[i]
			var top := foot + frame.basis.y * bank.loads[i] * bank.step
			var along := (top - eye).dot(direction)
			if along <= 0.0 or along > best:
				continue
			var ray := eye + direction * along
			var nearest := Geometry3D.get_closest_point_to_segment(ray, foot, top)
			if nearest.distance_to(ray) <= bank.pitch + 0.018 * along:
				hit = top
				best = along
	return hit


# Return a surviving crest per mound, nearest first. Drones spread out over
# the route and a ricochet can revisit a mound only at a fresh position.
func crests(origin: Vector3, from: Vector3, reach_m: float, count: int,
		avoid: Array[Vector3] = [], separation := 0.0) -> Array[Vector3]:
	var choices: Array[Vector3] = []
	for bank in banks:
		if not _accessible(bank, origin) or bank.view.position.distance_to(from) > reach_m + bank.radius + 1.0:
			continue
		var frame := bank.view.transform
		var tallest := 0
		var target := Vector3.INF
		for i in range(0,bank.live,1+bank.live/400):
			if bank.loads[i] <= tallest:
				continue
			var point := frame * (bank.feet[i] + Vector3.UP * bank.loads[i] * bank.step)
			if point.distance_squared_to(from) > reach_m * reach_m:
				continue
			var fresh := true
			for old in avoid:
				if Vector2(point.x - old.x, point.z - old.z).length_squared() < separation * separation:
					fresh = false
					break
			if fresh:
				tallest = bank.loads[i]
				target = point
		if target.is_finite():
			choices.append(target)
	choices.sort_custom(func(a: Vector3, b: Vector3) -> bool: return from.distance_squared_to(a) < from.distance_squared_to(b))
	if choices.size() > count:
		choices.resize(count)
	return choices


# A point sweeps a disc. A second endpoint extends it along an Express track.
# Both the budget and return value are individual pieces of Valley confetti.
func collect_area(origin: Vector3, center: Vector3, radius: float, budget: int,
		finish := Vector3.INF) -> int:
	var start := Vector2(center.x, center.z)
	var track := Vector2(finish.x, finish.z) - start if finish.is_finite() else Vector2.ZERO
	var length_sq := track.length_squared()
	var left := budget / PAPER_PER_LOAD
	var taken := 0
	for bank in banks:
		if left <= 0:
			break
		if not _accessible(bank, origin):
			continue
		var frame := bank.view.transform
		var span := bank.radius + radius + track.length() * 0.5
		if Vector2(frame.origin.x, frame.origin.z).distance_squared_to(start + track * 0.5) > span * span:
			continue
		var before := bank.left
		# A corridor can cover a whole heap. A disc only looks at its own cells.
		var order := _cells(bank, frame.affine_inverse() * center, radius) if length_sq == 0.0 else PackedInt32Array(range(bank.live))
		for n in range(order.size() - 1, -1, -1):
			var i := order[n]
			var foot := frame * bank.feet[i]
			var delta := Vector2(foot.x, foot.z) - start
			if length_sq > 0:
				delta -= track * clampf(delta.dot(track) / length_sq, 0.0, 1.0)
			if delta.length_squared() > radius * radius:
				continue
			var amount := mini(left, bank.loads[i])
			_take_column(bank, i, amount)
			left -= amount
			if left == 0:
				break
		if bank.left != before:
			taken += before - bank.left
			_settle(bank)
	return taken * PAPER_PER_LOAD


## Follow the crosshair to paper or bare ground, as Field.aim does in the halls.
## "paper" is false when only ground is in reach.
func strike(eye: Vector3, direction: Vector3, reach_m: float) -> Dictionary:
	var near: Array[Bank] = []
	var frames: Array[Transform3D] = []
	var flat := Vector2(eye.x,eye.z)
	for bank in banks:
		var place := bank.view.position
		if flat.distance_squared_to(Vector2(place.x,place.z)) < pow(reach_m+bank.radius+1.5,2) and _accessible(bank,eye):
			near.append(bank)
			frames.append(bank.view.transform.affine_inverse())
	var steps := maxi(1,ceili(reach_m/0.05))
	for k in steps+1:
		var p := eye+direction*(reach_m*k/steps)
		for b in near.size():
			var q := frames[b]*p
			if q.y > near[b].tall+0.01:
				continue
			var i := _column(near[b],q)
			if i >= 0 and q.y <= near[b].loads[i]*near[b].step+0.003:
				return {"at":p,"paper":true}
		if p.y <= Layout.elevation(p.z)+0.06:
			return {"at":p,"paper":false}
	return {}


func _column(bank: Bank, q: Vector3) -> int:
	var half := bank.span/2
	var x := roundi(q.x/bank.pitch)+half
	var z := roundi(q.z/bank.pitch)+half
	return bank.at[z*bank.span+x] if x >= 0 and z >= 0 and x < bank.span and z < bank.span else -1


## Live columns around a point of the heap, in rising order.
func _cells(bank: Bank, q: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var half := bank.span/2
	# A heap on the ramp lies tilted, so its cells are closer together on the map.
	var reach := ceili(radius*1.13/bank.pitch)+1
	var x := roundi(q.x/bank.pitch)+half
	var z := roundi(q.z/bank.pitch)+half
	for row in range(maxi(1,z-reach),mini(bank.span-2,z+reach)+1):
		for col in range(maxi(1,x-reach),mini(bank.span-2,x+reach)+1):
			var i := bank.at[row*bank.span+col]
			if i >= 0:
				out.append(i)
	out.sort()
	return out


## How deep the paper lies on this spot.
func depth_at(p: Vector3) -> float:
	var deep := 0.0
	for bank in banks:
		if bank.live == 0 or bank.tall < WALL_WALKING:
			continue
		var place := bank.view.position
		if absf(p.x-place.x) > bank.radius+0.2 or absf(p.z-place.z) > bank.radius+0.2:
			continue
		var i := _column(bank,bank.view.transform.affine_inverse()*Vector3(p.x,place.y,p.z))
		if i >= 0:
			deep = maxf(deep,bank.loads[i]*bank.step)
	return deep


## One pulse of the machine: a disc of paper around the target, deepest in the
## middle, shared out by weight. "volume" counts hall pieces. Returns Valley pieces.
func pull(origin: Vector3, eye: Vector3, target: Vector3, volume: float, radius: float,
		style := {}) -> int:
	var budget := maxi(1,roundi(volume*HALL_PIECE/(_pitch*_pitch*0.0001)))
	var area := radius*radius
	var gain := 0
	var tops := PackedVector3Array()
	var dye := Color.WHITE
	var found: Array = [] # [bank, live column, weight], column order descending.
	var sum := 0.0
	for bank in banks:
		var frame := bank.view.transform
		if Vector2(frame.origin.x-target.x,frame.origin.z-target.z).length() > bank.radius+radius+bank.pitch \
				or absf(frame.origin.y-target.y) > maxf(bank.radius,bank.tall)+radius+2.0 or not _accessible(bank,origin):
			continue
		var spot := frame.affine_inverse()*target
		var home := _column(bank,spot)
		var order := _cells(bank,spot,radius)
		for n in range(order.size()-1,-1,-1):
			var i := order[n]
			var foot := frame*bank.feet[i]
			var d := Vector2(foot.x-target.x,foot.z-target.z).length_squared()
			if d >= area and i != home:
				continue
			var weight := maxf(0.01,1.0-d/area)
			found.append([bank,i,weight,0])
			sum += weight
	# Shares a cleared column cannot use go back to the rest of the disc.
	var open := found
	while budget > 0 and not open.is_empty():
		var share := budget
		var total := 0.0
		var spent := 0
		var left: Array = []
		var left_sum := 0.0
		for j in open.size():
			var c: Array = open[j]
			total += c[2]
			var goal := share if j+1 == open.size() else roundi(share*total/sum)
			var amount := mini(c[0].loads[c[1]]-c[3],goal-spent)
			spent = goal
			c[3] += amount
			budget -= amount
			if c[3] < c[0].loads[c[1]]:
				left.append(c)
				left_sum += c[2]
		open = left
		sum = left_sum
	var changed := {}
	for c: Array in found:
		if c[3] <= 0:
			continue
		var bank: Bank = c[0]
		var frame := bank.view.transform
		tops.append(frame*(bank.feet[c[1]]+Vector3.UP*bank.loads[c[1]]*bank.step))
		dye = bank.dye
		changed[bank] = true
		gain += c[3]
		_take_column(bank,c[1],c[3])
	if gain == 0:
		return 0
	for bank: Bank in changed:
		_settle(bank)
	last_hit = target
	_pulse += 1
	_launch(tops,dye,eye,volume,style)
	return gain*PAPER_PER_LOAD


func shock_ring(center: Vector3, radius: float, clock: float) -> void:
	_extent = radius
	_wave_time = clock
	_wave.position = center+Vector3.UP*0.35
	_wave.rotation.x = atan(0.5) if center.z < -36 and center.z > -54 else 0.0
