extends Node3D
## Sunrise's paper is the discovery record. Only taking a work and setting it
## on its own stand change the save. The tour owns the ticket, charge and VO.
signal placement(id: int)

const Field = preload("res://game/scale/field.gd")
const Door = preload("res://game/campaign/passage_doors.gd")
const Gallery = preload("res://game/scale/incident_gallery.gd")
const Show = preload("res://game/scale/sunrise_show.gd")
const SITES := [Vector2(-5.4,3.9), Vector2(4.7,0.6), Vector2(-2.0,-5.1)]
# The first recipe has no carpet between its three shorter windrows.
const OLD_SITES := [Vector2(-4.1,3.6), Vector2(3.6,0.4), Vector2(-2.0,-5.1)]
# The two velvet runners start at 13.605 - 2.51/2. Paper extends to
# x=11.90 on the open tiled apron, beyond the inner jamb at 11.45.
const RUNNER_X := 12.35
const INNER_JAMB := Field.Plan.JAMB
const GALLERY_ENTRY := 13.65
const PICKUP := 1.8
const FRONT := 0.8660254 # 30 degrees around the reticle, within the 77 degree vertical view.
const ALL := 7
var found := 0
var placed := 0
var sites: Array[Vector2] = []
var works: Array[Node3D] = []
var _field: Field
var _gallery: Gallery
var _seats: Array[Transform3D] = []
var _rims: Array[MeshInstance3D] = []
var _motions: Array[Tween] = [null,null,null]
var _exposed := 0
var _last_live := -1
var ballroom: Show
var _seeking := 0.0
const SEARCH_SECONDS := 12.0
# Who is in the picture, and what the hall gives for putting them back.
const PRIZES := ["Hang the goose: open the curtains","Hang the cat: light the chandeliers","Hang the bulldog: wake the organ"]

var _stock: Array[ArrayMesh] = []

## The frame and the console, cut beside the picture while the card shows.
func mould() -> void:
	if _stock.is_empty():
		_stock = [_frame(),_pedestal()]

func setup(field: Field, gallery: Gallery, checkpoint: Dictionary = {}) -> bool:
	if _field or gallery.panels.size() != 3 or not valid(checkpoint):
		return false
	var anchors: Array[Vector2] = []
	for i in 3:
		var near: Vector2 = OLD_SITES[i] if field.layout == 1 else SITES[i]
		var cell := int(field.call("column_at",near.x,near.y)) if field.has_method("column_at") else Field.cell_at(near.x,near.y)
		if cell < 0 or cell >= field.centers.size():
			return false
		anchors.append(field.centers[cell])
	sites = anchors
	_field = field
	_gallery = gallery
	mould()
	var frame := _stock[0]
	var pedestal := _stock[1]
	for i in 3:
		var panel := gallery.panels[i]
		_seats.append(panel.transform)
		# The wall already has a recessed gilt surround. Retire the old
		# inspection text and check, even after the picture returns.
		gallery.markers[i].hide()
		var rim := _mesh(panel,frame,"TravelFrame")
		rim.scale = Vector3.ONE * (2.2/0.56)
		rim.position.z = -0.017*rim.scale.z
		_rims.append(rim)
		var stand := _mesh(self,pedestal,"Pedestal" + "ABC"[i])
		stand.position = Vector3(19.28,0,panel.position.z)
		stand.rotation.y = -PI/2
		var work := _mesh(self,frame,"Portrait" + "ABC"[i])
		# Same cropped incident.png material as the full canvas.
		var print_mesh := QuadMesh.new()
		print_mesh.size = Vector2.ONE * 0.56
		print_mesh.material = panel.mesh.surface_get_material(0)
		_mesh(work,print_mesh,"Print").position.z = 0.017
		works.append(work)
	return restore(checkpoint)

## Once the paper, the tile and the music exist. From here the hall answers
## each portrait. A saved one shows its change at once.
## A skill has just taken its paper.
func struck() -> void:
	if ballroom:
		ballroom.slide.notice()

func attach(host: Node) -> void:
	ballroom = Show.new()
	add_child(ballroom)
	ballroom.setup(host,placed)
	if host.organ:
		host.organ.companion = ballroom

static func valid(data: Dictionary) -> bool:
	var hung: Variant = data.get("gallery_mask",0)
	var taken: Variant = data.get("gallery_found",hung)
	for mask: Variant in [hung,taken]:
		if typeof(mask) not in [TYPE_INT,TYPE_FLOAT] or not (mask >= 0 and mask <= ALL and mask == int(mask)):
			return false
	return (int(hung) & int(taken)) == int(hung)

func snapshot() -> Dictionary:
	return {"gallery_found":found,"gallery_mask":placed}

func restore(data: Dictionary) -> bool:
	if not valid(data):
		return false
	placed = int(data.get("gallery_mask",0))
	found = int(data.get("gallery_found",placed))
	_gallery.restore(placed,found)
	for i in 3:
		if _motions[i]:
			_motions[i].kill()
			_motions[i] = null
		_gallery.panels[i].transform = _seats[i]
		_gallery.panels[i].visible = bool(placed & (1 << i))
		_rims[i].hide()
		works[i].hide()
		works[i].position = Vector3(sites[i].x,0.026,sites[i].y)
		works[i].rotation = Vector3(-PI/2,0,0)
		# Fixed face-up print, top away from the north approach in the
		# clearing route. Turning the camera never moves the artwork.
		works[i].rotate_y(PI+[0.11,-0.16,0.07][i])
		works[i].scale = Vector3.ONE
	_last_live = -1
	_exposed = 0
	sync()
	if ballroom:
		ballroom.settle(placed)
	return true

func sync() -> void:
	if _last_live == _field.live_count:
		return
	_seeking = 0.0
	_last_live = _field.live_count
	for i in 3:
		var bit := 1 << i
		if (found | _exposed) & bit:
			continue
		if _clear(i):
			_exposed |= bit
			works[i].show()

func _clear(id: int) -> bool:
	# Cover the turned corners too. A visible tile can own more than one
	# original column after furniture remapping, so sample the live surface.
	for row in range(-4,5):
		for col in range(-4,5):
			if _field.height(sites[id] + Vector2(col,row)*Field.PITCH) > 0.0:
				return false
	return true

func reveal(id: int) -> bool:
	return id >= 0 and id < 3 and bool(_exposed & (1 << id))

func hung_count() -> int:
	return _count(placed)

# Only point across the room to an actual visible frame. Paper, E
# interactions and entering a new room all reset the search clock.
func advance(delta: float, searching: bool) -> void:
	if ballroom:
		ballroom.tick(delta)
	if not searching or found != placed or not _exposed:
		_seeking = 0.0
	elif _seeking < SEARCH_SECONDS:
		_seeking = minf(SEARCH_SECONDS,_seeking+delta)

func arrival_hint() -> String:
	if found:
		return ""
	if not _exposed:
		return "Find three portraits under the paper"
	return "Pick up the portrait on the floor" if _count(_exposed)==1 else "Pick up the portraits on the floor"

# Keep the action and the compass on the same job when some prints remain
# exposed. In the gallery itself the count and the real E prompts take over.
func _floor_target(pos: Vector2) -> int:
	var id := _nearest(pos,_exposed,false)
	# The first one is pointed at straight away. After that the player knows the look.
	if id >= 0 and (not found or not _field.live_count or _seeking >= SEARCH_SECONDS or pos.distance_to(sites[id]) < 4.0):
		return id
	return -1

func carrying_inside(eye: Camera3D) -> bool:
	return found != placed and eye.global_position.x > INNER_JAMB

func has_portrait_lead() -> bool:
	return found != placed or _exposed != 0

func objective(eye: Camera3D) -> String:
	# The gallery displays the works. All three are buried in the Ballroom.
	var last_print := _exposed != 0 and _count(found)==2
	if placed != ALL and found == placed and eye.global_position.x > RUNNER_X:
		if last_print:
			return "Last portrait · Ballroom floor"
		return "Back to the Ballroom floor: %d portrait%s left" % [3-_count(found),"" if _count(found)==2 else "s"]
	# In the narrow opening the compass has already chosen the gallery.
	# Pickup and vacuum contact still belong to the tile until RUNNER_X.
	if found != placed and eye.global_position.x < GALLERY_ENTRY:
		var pos := Vector2(eye.global_position.x,eye.global_position.z)
		if carrying_inside(eye) or _floor_target(pos) < 0:
			return prize(eye)
	if _exposed and eye.global_position.x <= RUNNER_X:
		if _above_print(eye):
			return "Look down at the portrait"
		if last_print:
			return "Pick up the last portrait: Winter Garden"
		return "Pick up a portrait · %d/3 found" % _count(found)
	if ballroom and not _exposed and eye.global_position.x <= RUNNER_X:
		var strike := ballroom.pile_goal()
		if strike:
			return strike
	return prize(eye) if found != placed else progress()

func progress() -> String:
	if not found:
		return "Find 3 buried portraits: open Winter Garden"
	if placed == ALL:
		return "Portraits · 3/3 hung"
	if found == placed:
		return "Find portraits: open Winter Garden · %d/3" % _count(found)
	return "Hang portraits: open Winter Garden · %d/3" % hung_count()

## The carried work whose stand is nearest: the same one the compass picks.
func prize(eye: Camera3D) -> String:
	var id := _nearest(Vector2(eye.global_position.x,eye.global_position.z),found & ~placed,true)
	return PRIZES[id] if id >= 0 else progress()

func _count(mask: int) -> int:
	return (mask & 1) + ((mask >> 1) & 1) + ((mask >> 2) & 1)

func _nearest(pos: Vector2, mask: int, in_gallery: bool) -> int:
	var best := INF
	var index := -1
	for i in 3:
		if mask & (1 << i):
			var target := Vector2(19.1,_seats[i].origin.z) if in_gallery else sites[i]
			var distance := pos.distance_squared_to(target)
			if distance < best:
				best = distance
				index = i
	return index

# A clear tile can still be across the lip of a tall windrow.
func _clear_line(origin: Vector3, work: Vector3, distance: float) -> bool:
	var steps := ceili(distance / (0.5*Field.PITCH))
	for i in range(1,steps):
		var ray := origin.lerp(work,float(i)/steps)
		if _field.height(Vector2(ray.x,ray.z)) > ray.y:
			return false
	return true

# The compass supplies yaw but has no direction right under the player.
# Use a vertical hint only when lowering the gaze could reveal the E prompt.
func _above_print(eye: Camera3D) -> bool:
	var origin := eye.global_position
	var pos := Vector2(origin.x,origin.z)
	var id := _nearest(pos,_exposed,false)
	var distance := pos.distance_to(sites[id])
	if distance > PICKUP:
		return false
	var forward := -eye.global_basis.z
	var work := works[id].global_position
	var direction := origin.direction_to(work)
	if forward.dot(direction) >= FRONT or forward.y <= direction.y:
		return false
	if distance > 0.35 and Vector2(forward.x,forward.z).normalized().dot(pos.direction_to(sites[id])) < FRONT:
		return false
	return _clear_line(origin,work,distance)

func _target(eye: Camera3D, pos: Vector2) -> int:
	if pos.x <= RUNNER_X:
		var id := _nearest(pos,_exposed,false)
		if id < 0:
			return -1
		var distance := pos.distance_to(sites[id])
		if distance > PICKUP:
			return -1
		var work := works[id].global_position
		if -eye.global_basis.z.dot(eye.global_position.direction_to(work)) < FRONT:
			return -1
		return id if _clear_line(eye.global_position,work,distance) else -1
	# Stand anywhere across the runner, facing either the stand or its
	# empty frame. Never select through one of the cross-hall arches.
	var id := _nearest(pos,found & ~placed,true)
	if id >= 0:
		var delta := Vector2(19.1,_seats[id].origin.z)-pos
		if absf(delta.y) <= 1.55 and delta.length() <= 3.5:
			var forward := -eye.global_basis.z
			var frame := _seats[id].origin
			var stand := Vector3(19.1,0.67,frame.z)
			if forward.dot(eye.global_position.direction_to(stand)) >= FRONT:
				return id
			# Up close the middle of the 2.2 m frame can be above the screen.
			# Aim at its actual face, with the same tolerance as the pedestal.
			if forward.x > 0.0:
				var at := eye.global_position + forward * ((frame.x-eye.global_position.x)/forward.x)
				var surface := at.clamp(frame-Vector3.ONE*1.1,frame+Vector3.ONE*1.1)
				if forward.dot(eye.global_position.direction_to(surface)) >= FRONT:
					return id
	return -1

## A stand whose portrait the player carries is in reach.
func at_frame(eye: Camera3D) -> bool:
	return eye.global_position.x > RUNNER_X and _target(eye,Vector2(eye.global_position.x,eye.global_position.z)) >= 0

func interact(eye: Camera3D) -> bool:
	sync()
	var pos := Vector2(eye.global_position.x,eye.global_position.z)
	var id := _target(eye,pos)
	if id < 0:
		return false
	_seeking = 0.0
	var bit := 1 << id
	if pos.x <= RUNNER_X:
		found |= bit
		_exposed &= ~bit
		_gallery.restore(placed,found)
		_lift(id,eye)
	else:
		placed |= bit
		_gallery.restore(placed,found)
		_seat(id)
		if ballroom:
			ballroom.hang(id)
		placement.emit(id)
	return true

func prompt(eye: Camera3D) -> String:
	sync()
	var pos := Vector2(eye.global_position.x,eye.global_position.z)
	var id := _target(eye,pos)
	if id < 0:
		return ""
	return ("E  Hang " if pos.x > RUNNER_X else "E  Pick up ") + ["the goose","the cat","the bulldog"][id]

# Screen compass only. Follow the open east bays and the carpet through
# the dividing walls, never the direct line through the balustrade.
func guidance(eye: Camera3D, floor_available := true) -> Vector2:
	sync()
	var pos := Vector2(eye.global_position.x,eye.global_position.z)
	if _target(eye,pos) >= 0:
		return Vector2.ZERO
	var carried := found & ~placed
	var exit_z := 8.85 if pos.y >= 0 else -8.85
	# Pathfinding still follows the narrower walkable corridor at the jamb.
	if pos.x > INNER_JAMB:
		if pos.x < GALLERY_ENTRY:
			return Door.bearing(eye,Vector2(16.25 if carried else 10.0,exit_z))
		if not carried:
			if absf(pos.y) < 8.15 or absf(pos.y)>9.3:
				return Door.bearing(eye,_runner(pos,exit_z))
			return Door.bearing(eye,Vector2(10.0,exit_z))
		var id := _nearest(pos,carried,true)
		var slot := Vector2(19.1,_seats[id].origin.z)
		return Door.bearing(eye,_runner(pos,slot.y) if absf(pos.y-slot.y)>1.55 else slot)
	# When the bag is full the objective calls for a sale. Keep E close
	# to a frame and retain the way out of a side gallery.
	if _field.live_count and not floor_available:
		return Vector2.ZERO
	var work := _floor_target(pos)
	if work >= 0:
		return Door.bearing(eye,sites[work])
	if ballroom and not carried and not _exposed and not ballroom.pile_goal().is_empty():
		return Door.bearing(eye,Field.HEAP) if pos.distance_to(Field.HEAP) > 5.5 else Vector2.ZERO
	if carried:
		# The east lounges end at x=9.81. Reach the arch from its clear side.
		return Door.bearing(eye,Vector2(9.0 if absf(pos.y)<8.15 else 16.25,exit_z))
	return Vector2.ZERO

func _runner(pos: Vector2, z: float) -> Vector2:
	return Vector2(16.25,pos.y if absf(pos.x-16.25) > 1.1 else z)

func _lift(id: int, eye: Camera3D) -> void:
	var work := works[id]
	var hand := eye.global_transform * Vector3(0.23,-0.32,-0.58)
	var tween := create_tween()
	_motions[id] = tween
	tween.tween_property(work,"position:y",0.29,0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var end := Transform3D(eye.global_basis.scaled(Vector3.ONE*0.12),hand)
	tween.tween_property(work,"transform",end,0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(work.hide)

func _seat(id: int) -> void:
	if _motions[id]:
		_motions[id].kill()
		works[id].hide()
	var panel := _gallery.panels[id]
	var seat := _seats[id]
	var start := seat.translated(Vector3(-0.11,-0.77,0))
	start.basis = start.basis.rotated(Vector3.RIGHT,0.075).scaled(Vector3.ONE*(0.56/2.2))
	panel.transform = start
	_rims[id].show()
	panel.show()
	var tween := create_tween()
	_motions[id] = tween
	tween.tween_property(panel,"transform",seat.translated(Vector3(-0.08,0.055,0)),0.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(_rims[id].hide)
	tween.tween_property(panel,"transform",seat,0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _mesh(parent: Node3D, mesh: Mesh, label: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

# One shared mesh per design, three finishes per mesh. The same ivory
# lozenges and stepped brass lips tie the portable frames to their stands.
func _finish(color: Color, metal: float, glow: float) -> SurfaceTool:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = 0.30
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = glow
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	batch.set_material(mat)
	return batch

func _box(batch: SurfaceTool, at: Vector3, size: Vector3, spin := 0.0) -> void:
	var box := BoxMesh.new()
	box.size = size
	batch.append_from(box,0,Transform3D(Basis(Vector3.BACK,spin),at))

func _round(batch: SurfaceTool, at: Vector3, radius: float, height: float, face := false) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = 32 if face else 12
	cylinder.rings = 1
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	batch.append_from(cylinder,0,Transform3D(Basis(Vector3.RIGHT,PI/2 if face else 0.0),at))

func _frame() -> ArrayMesh:
	var enamel := _finish(Color("15313a"),0.21,0.13)
	var brass := _finish(Color("efac50"),0.52,0.38)
	var pearl := _finish(Color("ffefaf"),0.18,0.85)
	_box(enamel,Vector3.ZERO,Vector3(0.664,0.664,0.032))
	for k in 4:
		var angle := k*PI/2
		var out := Vector3.UP.rotated(Vector3.BACK,angle)
		_box(brass,out*0.32,Vector3(0.614,0.026,0.046),angle)
		_box(pearl,out*0.282 + Vector3.BACK*0.018,Vector3(0.556,0.009,0.009),angle)
		var corner := Vector3(0.303,0.303,0.025).rotated(Vector3.BACK,angle)
		_box(brass,corner,Vector3(0.056,0.056,0.013),PI/4)
		_box(pearl,corner+Vector3.BACK*0.009,Vector3(0.026,0.026,0.009),PI/4)
	var mesh := enamel.commit()
	brass.commit(mesh)
	pearl.commit(mesh)
	return mesh

func _pedestal() -> ArrayMesh:
	var enamel := _finish(Color("13343c"),0.25,0.10)
	var brass := _finish(Color("de9943"),0.62,0.25)
	var pearl := _finish(Color("ffe3a2"),0.22,0.58)
	# A shallow console against the wall. The most projecting moulding
	# ends at x=19.10, clear of the walking limit (18.8 + 0.28 m).
	_box(enamel,Vector3(0,0.47,0.024),Vector3(1.21,0.72,0.206))
	for sign_y: float in [-1,1]:
		var edge := 0.47 + sign_y*0.47
		_box(enamel,Vector3(0,edge-sign_y*0.037,0),Vector3(1.57,0.074,0.348))
		_box(brass,Vector3(0,edge-sign_y*0.017,0),Vector3(1.60,0.026,0.36))
		_box(pearl,Vector3(0,edge-sign_y*0.062,0),Vector3(1.55,0.008,0.354))
		_box(brass,Vector3(0,edge-sign_y*0.097,0),Vector3(1.44,0.046,0.314))
		_box(brass,Vector3(0,edge-sign_y*0.149,0.13),Vector3(1.18,0.012,0.018))
	# Paired, turned pilasters and a sun rising from the enamel field.
	for side: float in [-1,1]:
		for j in 3:
			var x := side*(0.49+j*0.075)
			_round(brass,Vector3(x,0.47,0.133),0.028,0.704)
			for y: float in [0.152,0.788]:
				_round(pearl,Vector3(x,y,0.133),0.036,0.031)
		_box(brass,Vector3(side*0.426,0.47,0.132),Vector3(0.012,0.634,0.014))
		_box(pearl,Vector3(side*0.383,0.748,0.136),Vector3(0.032,0.032,0.016),PI/4)
	var hub := Vector3(0,0.319,0.14)
	for j in range(-6,7):
		var angle := j*0.225
		var ray := Vector3.UP.rotated(Vector3.BACK,angle)
		var length := 0.205 if j%2 else 0.263
		_box(brass,hub+ray*(0.119+length/2),Vector3(0.016,length,0.014),angle)
		if j%2 == 0:
			_box(pearl,hub+ray*0.388,Vector3(0.024,0.024,0.017),angle+PI/4)
	_round(brass,hub,0.122,0.035,true)
	_round(enamel,hub+Vector3.BACK*0.018,0.098,0.014,true)
	_round(pearl,hub+Vector3.BACK*0.026,0.073,0.012,true)
	var mesh := enamel.commit()
	brass.commit(mesh)
	pearl.commit(mesh)
	return mesh
