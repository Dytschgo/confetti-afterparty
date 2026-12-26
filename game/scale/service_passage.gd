extends Node3D
## In Collection, a side room holds three games and a physical prize.
## Imported maintenance paper keeps its old counts, independent of wins.
const ROOMS := {
	4: preload("res://game/scale/orbital_passage.gd"),
	7: preload("res://game/scale/tidal_passage.gd"),
	8: preload("res://game/scale/express_passage.gd")
}
const CAM := preload("res://assets/props/rebuild/hotel_conductors_cam.glb")
const Guide = preload("res://game/scale/service_guide.gd")
const Records = preload("res://game/campaign/activity_record.gd")
# The Pavilion sky cylinder has a 64 m radius. Keep every annex outside it.
const OFFSET := Vector3(112,0,0)
const SIZE := 640
const DYES := [Color("ff7199"),Color("ffe270"),Color("60f3ec"),Color("fff1de"),Color("a788ff")]
var space: Node3D
var _ready_space: Node3D
var sites: Array[Vector2]
var bounds: Array[Rect2]
var paper: Array[MultiMesh] = []
var flights: Array = []
var live := PackedInt32Array([SIZE,SIZE,SIZE])
var inside := false
var claimed := false
var title: String
var clue: String
var prize: String
var reward: String
var stage: int
var previous: Transform3D
var last_site := -1
var instruments := false
var _far := 0.0
## The three games of the carriage, from the arcade.
var game_names := ["Game 1","Game 2","Game 3"]
var solved := 0
var _inherited := 0
var _old_service := []

func setup(index: int, save: Dictionary, collection := false) -> void:
	position = OFFSET
	stage = index
	title = ROOMS[index].TITLE
	clue = ROOMS[index].CLUE
	prize = ROOMS[index].REWARD_NAME
	reward = {4:"Aimed skills +1 m",7:"Sweep +0.8 m",8:"Suction +50%"}[index]
	if save.has("service"):
		var state: Array = save.service
		for i in 3:
			live[i] = int(state[i])
		claimed = state[3]
	instruments = collection and Records.PARTS.has(stage+2)
	if instruments:
		# Never report a solved game as 640 newly collected scraps.
		_old_service = save.get("service",[]).duplicate()
		_inherited = Records.Orrery.inherited(save)
		var record := Records.bits(stage+2,save)
		solved = record & Records.ALL
		claimed = record==Records.CLAIMED
		clue = {4:"Star games",7:"Restart pumps",8:"Deliver case 101"}[stage]
	hide()

func save_to(data: Dictionary) -> void:
	if instruments:
		if not _old_service.is_empty():
			data.service = _old_service.duplicate()
		var record := Records.CLAIMED if claimed else solved
		if record!=_inherited:
			data[Records.field(stage+2)] = record
		return
	if live[0]+live[1]+live[2]<3*SIZE:
		data.service = [live[0],live[1],live[2],claimed]

## The room itself, outside the tree. The loading card does this beside its
## picture, so that the door opens at once later.
func furnish(low: bool) -> void:
	_ready_space = ROOMS[stage].new()
	if instruments and stage==4:
		_ready_space.setup(low,true)
	else:
		_ready_space.setup(low)
	_fit_cam(_ready_space)

func prepare(low: bool) -> void:
	if not space:
		if not _ready_space:
			furnish(low)
		space = _ready_space
		_ready_space = null
		add_child(space)
		sites = space.piles()
		bounds = space.areas(false)
		if instruments:
			if stage==8:
				space.hang_labels(game_names)
			for i in 3:
				_show_result(i,true)
		else:
			_build_paper()
			for i in 3:
				_sync_site(i,true)
		if completed()==3:
			_open()

func enter(camera: Camera3D, low: bool) -> void:
	previous = camera.transform
	prepare(low)
	show()
	inside = true
	# The hall is more than sixty metres away: the camera need not see so far.
	_far = camera.far
	camera.far = 48.0
	camera.position = OFFSET+Vector3.UP*1.64
	camera.rotation = Vector3(-0.12,0,0)

func leave(camera: Camera3D) -> void:
	_finish_flights()
	camera.transform = previous
	if _far > 0.0:
		camera.far = _far
	inside = false
	hide()

func _open() -> void:
	space.reveal()
	bounds = space.areas(true)
	if claimed:
		space.get_node("Discovery").hide()

func _build_paper() -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.115,0.075)
	var dye := StandardMaterial3D.new()
	dye.vertex_color_use_as_albedo = true
	dye.cull_mode = BaseMaterial3D.CULL_DISABLED
	dye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = dye
	for i in 3:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9127+stage*103+i
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_colors = true
		m.mesh = mesh
		m.instance_count = SIZE
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = m
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)
		paper.append(m)
		for j in SIZE:
			var h := float(j)/SIZE
			var p := sites[i]+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*(0.97-0.72*h)
			var basis := Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,-PI/2+rng.randf_range(-0.48,0.48))
			m.set_instance_transform(j,Transform3D(basis,Vector3(p.x,0.035+0.33*h,p.y)))
			m.set_instance_color(j,DYES[rng.randi_range(0,DYES.size()-1)])
		m.visible_instance_count = live[i]

func walkable(p: Vector2) -> bool:
	for rect in bounds:
		if rect.has_point(p):
			return true
	return false

func move_player(pos: Vector3, step: Vector2) -> Vector3:
	var p := local_point(pos)
	var steps := maxi(1,ceili(step.length()/0.12))
	for n in steps:
		for axis in [Vector2(step.x,0),Vector2(0,step.y)]:
			var next: Vector2 = p+axis/steps
			if walkable(next):
				p = next
	return OFFSET+Vector3(p.x,1.64,p.y)

func local_point(pos: Vector3) -> Vector2:
	return Vector2(pos.x-OFFSET.x,pos.z)

## The way out is behind whoever has just come in. In a carriage of games E
## leaves only when the player turns to the door.
func at_exit(eye: Camera3D) -> bool:
	if local_point(eye.global_position).length() >= 1.8:
		return false
	return not instruments or claimed or eye.global_basis.z.z < 0.35

func completed() -> int:
	if not instruments:
		return live.count(0)
	return Records.count_done(solved)

func game_at(pos: Vector3) -> int:
	if inside and instruments:
		var p := local_point(pos)
		var closest := -1
		var reach := 2.55 if stage == 8 else 1.75
		var radius := reach * reach
		for i in 3:
			var distance := sites[i].distance_squared_to(p)
			if distance <= radius:
				closest = i
				radius = distance
		return closest
	return -1

func _show_result(i: int, restored: bool) -> void:
	var progress := 1.0 if solved & (1<<i) else 0.0
	if stage==8:
		space.show_won(i,progress>0.0)
	elif stage==4:
		space.lab_progress(i,progress,restored)
	elif stage==7:
		space.intake_progress(i,progress,restored)
		if completed()==2 and not walkable(space.discovery()):
			space.open_lane()
			bounds = space.areas(true)

func win_game(i: int, hall_console := false) -> bool:
	if not instruments or (not inside and not hall_console) or i<0 or i>2 or solved & (1<<i):
		return false
	solved |= 1<<i
	# A first win can now happen at a physical instrument in the hall
	# before the passage scene has ever been built. enter() restores it.
	if space:
		_show_result(i,false)
		if completed()==3:
			_open()
	return true

func can_claim(pos: Vector3) -> bool:
	return space!=null and not claimed and completed()==3 and local_point(pos).distance_to(space.discovery()) < 1.65

## Collection rooms whose games stand in the main hall award the relic there,
## without building or visiting the annex.
func claim_direct() -> bool:
	if not instruments or claimed or completed()!=3:
		return false
	claimed = true
	if space:
		space.get_node("Discovery").hide()
	return true

# The carriage poses and hides its prize node by name. Only the casting on it
# is the modelled one.
static func _fit_cam(carriage: Node3D) -> void:
	if carriage.get_script() != ROOMS[8]:
		return
	var prize := carriage.get_node("Discovery") as MeshInstance3D
	var model := CAM.instantiate()
	prize.mesh = (model.get_child(0) as MeshInstance3D).mesh
	prize.material_override = null
	model.free()

## A copy of the relic for the reveal card, whether or not the annex exists.
func prize_model() -> Node3D:
	var source: Node3D = space
	if not source:
		source = ROOMS[stage].new()
		# This node stays hidden outside the annex, so the loan is never drawn.
		add_child(source)
		if instruments and stage==4:
			source.setup(true,true)
		else:
			source.setup(true)
		_fit_cam(source)
	var model := source.get_node("Discovery").duplicate(0) as Node3D
	model.visible = true
	if source!=space:
		source.free()
	return model

# Connected campaign prompts and E use the same view of the moving prize.
# Keep can_claim's proximity-only semantics for standalone service routes.
func facing_prize(eye: Camera3D) -> bool:
	if not inside or not can_claim(eye.global_position):
		return false
	var prize := space.get_node("Discovery") as Node3D
	return prize.is_visible_in_tree() and -eye.global_basis.z.dot(
		eye.global_position.direction_to(prize.global_position)) >= 0.8660254 # 30 degrees

func collect() -> void:
	if not space or claimed or completed()!=3:
		return
	claimed = true
	space.get_node("Discovery").hide()

func target(camera: Camera3D, reach: float) -> int:
	if instruments:
		return -1
	var origin := camera.position-OFFSET
	var forward := -camera.basis.z
	var best := INF
	var choice := -1
	for i in 3:
		if live[i]==0:
			continue
		var to_site := Vector3(sites[i].x,0.16,sites[i].y)-origin
		var depth := to_site.dot(forward)
		if depth<=0 or depth>reach or to_site.distance_squared_to(forward*depth)>1.2:
			continue
		var clear := true
		for sample in range(1,13):
			if not walkable(local_point(camera.position)+Vector2(to_site.x,to_site.z)*sample/12.0):
				clear = false
				break
		if clear and depth<best:
			best = depth
			choice = i
	return choice

func point(i: int) -> Vector3:
	return OFFSET+Vector3(sites[i].x,0.16,sites[i].y)

## The compass and the objective both use this selection. Express carries
## a single case in order. The other two rooms allow the nearest game.
func next_site(p: Vector2) -> int:
	var site := -1
	var dist := INF
	for i in 3:
		var pending := (solved & (1<<i))==0 if instruments else live[i]>0
		if pending and sites[i].distance_squared_to(p)<dist:
			dist = sites[i].distance_squared_to(p)
			site = i
			if instruments and stage==8:
				break # Route the case through the three carriages in order.
	return site

func _destination(p: Vector2) -> Vector2:
	var site := next_site(p)
	if site>=0:
		return sites[site]
	return Vector2.ZERO if claimed else Vector2(space.discovery())

func next_stop(pos: Vector3) -> Vector2:
	var p := local_point(pos)
	return Vector2(OFFSET.x,OFFSET.z) + Guide.next_step(bounds,p,_destination(p))

func guide(camera: Camera3D) -> void:
	var p := local_point(camera.position)
	var goal := _destination(p)
	var turn := Guide.next_step(bounds,p,goal)
	camera.look_at(OFFSET+Vector3(turn.x+0.001,0.2 if turn==goal else 1.48,turn.y))
	camera.rotation.z = 0

func _sync_site(index: int, restored: bool) -> void:
	var cleared := 1.0-float(live[index])/SIZE
	match stage:
		4: space.lab_progress(index,cleared,restored)
		7:
			space.intake_progress(index,cleared,restored)
			# Any pair can prime the current. Save state is still just the
			# three live counts and claim bit. Prize access needs all three.
			if live[index]==0 and live.count(0)==2 and not walkable(space.discovery()):
				space.open_lane()
				bounds = space.areas(true)
				clue = "Lane open · Pumps"

func pull(index: int, power: int) -> int:
	if instruments:
		return 0
	var count := mini(live[index],power)
	if not count:
		return 0
	var before := live[index]
	live[index] -= count
	_sync_site(index,false)
	# One contiguous visible range per site. Finish older flights before
	# peeling another layer from the same batch.
	_finish_flights()
	var shown := mini(24,count)
	paper[index].visible_instance_count = live[index]+shown
	for j in range(live[index],live[index]+shown):
		flights.append([index,j,paper[index].get_instance_transform(j),0.0])
	last_site = index
	if before==count and live.count(0)==3:
		_open()
	return count

func _finish_flights() -> void:
	if last_site>=0:
		paper[last_site].visible_instance_count = live[last_site]
		last_site = -1
	flights.clear()

func tick(delta: float, mouth: Vector3) -> void:
	space.tick(delta)
	for f in flights:
		f[3] = minf(1.0,f[3]+delta/0.095)
		var pose: Transform3D = f[2]
		var t: float = f[3]
		pose.origin = pose.origin.lerp(mouth-OFFSET,t*t)+Vector3.UP*0.5*sin(PI*t)
		pose.basis = pose.basis.rotated(Vector3.UP,5*t).scaled(Vector3.ONE*(1.0-0.85*t))
		paper[f[0]].set_instance_transform(f[1],pose)
	if not flights.is_empty() and flights[0][3]>=1.0:
		_finish_flights()
