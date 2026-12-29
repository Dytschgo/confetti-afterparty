extends Node3D
## The job a tide sets beside its paper. The first tide has none: its wave lines
## are the job. The second carries bottles from the liner on its crest: hold the
## vacuum on one until it lets go. Before the spring tide closes, shells lie to
## the left and right between the two fronts. One shines at a time, so the way
## swings from side to side, shorter each time, as the fronts close in. Any shell
## can be taken at any time: walk through its ring, or draw it in. Ahead of the
## ebb a gold trail runs once round the tank: hold the vacuum down and circle.
## What the crest reaches is gone. The bonus comes at the end of the job, double
## when nothing was missed.
const Front = preload("res://game/scale/deliveries/tidal_recipe.gd")
const MODEL = preload("res://assets/props/rebuild/tidal_flotsam.glb")
const TRAIL = preload("res://game/scale/maps/tidal/trail.gdshader")
const BEACON = preload("res://game/scale/maps/tidal/beacon.gdshader")
const ThemeKit = preload("res://ui/ui_theme.gd")
## Full bonus of one job, in the price of this many scraps. All three together
## are under four hundredths of what the hall pays.
const BONUS := 800000
## Each tide's job pays more than the one before.
const SHARE := {Front.EAST_TIDE: 1, Front.SPRING: 2, Front.EBB: 4}
## The strip of floor each bottle keeps to. All pass clear of the rails.
const LANES := [5.2,-6.7,7.0]
const HOLD := 0.45
const SHELLS := [Vector2(-8.4,4.4),Vector2(6.8,6.9),Vector2(-5.2,4.4),Vector2(4.0,6.8),Vector2(-2.6,4.2),Vector2(1.3,6.2)]
const PIECES := 40
const FROM := 0.10
const TO := 0.80
## So much of the trail counts as all of it: nobody has to go back for a corner.
const ENOUGH := 0.9
const FLIGHT := 0.32
## The jobs take legs and a steady hand, so neither a wide brush nor a skill
## does them from afar: how far and how wide the vacuum takes hold of a mark.
const REACH := 5.0
const GRASP := 0.85
## A shell is taken by walking through the ring round it, with the vacuum on or
## off. It also comes to a running vacuum that only roughly points its way.
const TOUCH := 1.3
const SHELL_GRASP := 1.25
const SHELL_SIZE := 1.25
## The trail goes in its own order: only the next few pieces can be swept.
const NEXT := 5
const TRAIL_REACH := 4.0
const STEP := 0.55

class Item:
	var node: Node3D
	var glow: MeshInstance3D
	var state := 0      # 0 waits, 1 flies to the nozzle, 2 gone
	var grip := 0.0
	var ring: MeshInstance3D
	var size := 0.6
	var age := 0.0
	var from := Vector3.ZERO

var host
var low := false
var calm := false
var wave := -1
var items: Array[Item] = []
## 1 lit, 0 swept or washed away, for each piece of the ribbon.
var lit := PackedFloat32Array()
var caught := 0
var missed := 0
var total := 0
## How far along the trail the visitor or the water has come.
var last := -1
## True while there is something left to get.
var open := false
var _path := PackedVector2Array()
## Which leg of the way each piece belongs to.
var _leg := PackedInt32Array()
var _ribbon := MeshInstance3D.new()
var _ink := ShaderMaterial.new()
var _picture: Image
var _sheet: ImageTexture
var _fade := PackedFloat32Array()
var _clock := 0.0
var _seat := 0.0
var _head := -4.0
var _due := false
var _shell: Mesh
var _bottle: Mesh
var _column: Mesh
var _hoop: Mesh
var _hoop_ink := StandardMaterial3D.new()
var _light := ShaderMaterial.new()

func setup(tour_host: Node3D, low_graphics: bool, reduced_motion: bool) -> void:
	host = tour_host
	low = low_graphics
	calm = reduced_motion
	name = "TideErrand"
	var model := MODEL.instantiate()
	_shell = (model.find_child("FlotsamShell",true,false) as MeshInstance3D).mesh
	_bottle = (model.find_child("FlotsamBottle",true,false) as MeshInstance3D).mesh
	model.free()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.10
	tube.bottom_radius = 0.24
	tube.height = 1.7
	tube.radial_segments = 14
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	_column = tube
	var hoop := TorusMesh.new()
	hoop.outer_radius = TOUCH/SHELL_SIZE-0.25
	hoop.inner_radius = hoop.outer_radius-0.05
	hoop.rings = 40
	hoop.ring_segments = 6
	_hoop = hoop
	_hoop_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hoop_ink.albedo_color = Color("ffb52e")
	_light.shader = BEACON
	_ink.shader = TRAIL
	_ribbon.name = "GoldTrail"
	_ribbon.material_override = _ink
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ribbon)

## Everything drawn once, below the sea floor where nobody sees it, so that the
## shaders compile while the hall opens.
func rehearse(on: bool) -> void:
	if on:
		position.y = -40.0
		_ring(_put(_shell))
		_hold_ring(_put(_bottle))
		_lay([Vector2(-1,5),Vector2(1,5)],true)
		for i in items.size():
			items[i].node.position = Vector3(i-0.5,0.3,5)
			for part: GeometryInstance3D in items[i].node.get_children():
				part.extra_cull_margin = 60.0 # Drawn wherever the visitor looks.
		_ribbon.extra_cull_margin = 60.0
	else:
		clear()

func clear() -> void:
	# Back from the rehearsal under the floor.
	position.y = 0.0
	for item in items:
		item.node.queue_free()
	items.clear()
	lit.clear()
	_ribbon.hide()
	_ribbon.extra_cull_margin = 0.0
	open = false
	wave = -1

func begin(number: int) -> void:
	settle(true)
	clear()
	wave = number
	caught = 0
	missed = 0
	total = 0
	last = -1
	_head = -1.2
	match wave:
		Front.EAST_TIDE:
			for i in LANES.size():
				_hold_ring(_put(_bottle))
			total = LANES.size()
		Front.SPRING:
			for p: Vector2 in SHELLS:
				var item := _put(_shell)
				item.node.position = Vector3(p.x,_ground(p),p.y)
				_ring(item)
			total = SHELLS.size()
			_lay(SHELLS,true)
		Front.EBB:
			var way: Array = []
			for i in PIECES+1:
				way.append(trail(float(i)/PIECES))
			_lay(way,false)
			total = ceili(PIECES*ENOUGH)
	open = total > 0

## The way round the tank, 0 to 1. It widens from the seam behind the tank.
static func trail(t: float) -> Vector2:
	var f := lerpf(FROM,TO,t)
	var r := 3.25+1.35*smoothstep(0.30,0.80,f)
	var a := (f-r*Front.TRAIL)*TAU
	return Front.HUB+Vector2(sin(a),-cos(a))*r

func _put(mesh: Mesh) -> Item:
	var item := Item.new()
	item.node = Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = mesh
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.node.add_child(body)
	item.glow = MeshInstance3D.new()
	item.glow.mesh = _column
	item.glow.material_override = _light
	item.glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.glow.position.y = 1.0
	item.node.add_child(item.glow)
	add_child(item.node)
	items.append(item)
	return item

const HOLD_RING := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float held = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float line = smoothstep(0.76, 0.79, r) * (1.0 - smoothstep(0.95, 0.98, r));
	float turn = fract(atan(p.x, -p.y) / TAU + 1.0);
	ALBEDO = turn < held ? vec3(1.0, 0.72, 0.16) : vec3(0.03, 0.09, 0.13);
	ALPHA = line * (turn < held ? 1.0 : 0.6);
}
"""
static var _hold_shader: Shader

## Fills while a bottle is held, so the short hold can be seen.
func _hold_ring(item: Item) -> void:
	if not _hold_shader:
		_hold_shader = Shader.new()
		_hold_shader.code = HOLD_RING
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*0.85
	item.ring = MeshInstance3D.new()
	item.ring.mesh = quad
	item.ring.material_override = ShaderMaterial.new()
	item.ring.material_override.shader = _hold_shader
	item.ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.ring.position.y = 0.04
	item.ring.hide()
	item.node.add_child(item.ring)

## The ring on the floor that takes a shell when it is walked through.
func _ring(item: Item) -> void:
	var hoop := MeshInstance3D.new()
	hoop.name = "Ring"
	hoop.mesh = _hoop
	hoop.material_override = _hoop_ink
	hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hoop.position.y = 0.03
	hoop.scale.y = 0.35
	item.node.add_child(hoop)

## A ribbon through these points, in one piece from each to the next or in
## dashes of one length.
func _lay(points: Array, dashed: bool) -> void:
	_path.clear()
	_leg.clear()
	for i in points.size()-1:
		var parts := maxi(1,roundi((points[i] as Vector2).distance_to(points[i+1])/STEP)) if dashed else 1
		for k in parts:
			_leg.append(i)
			_path.append((points[i] as Vector2).lerp(points[i+1],float(k)/parts))
	_path.append(points[-1])
	var count := _path.size()-1
	lit.resize(count)
	lit.fill(1.0)
	_fade = lit.duplicate()
	if dashed:
		_fade.fill(0.0)
	_picture = Image.create(count,1,false,Image.FORMAT_R8)
	_picture.fill(Color.BLACK if dashed else Color.WHITE)
	_sheet = ImageTexture.create_from_image(_picture)
	_ink.set_shader_parameter("lit",_sheet)
	_ink.set_shader_parameter("pieces",float(count))
	_ink.set_shader_parameter("dashed",dashed)
	_seat = 0.0
	_drape()
	_ribbon.show()

## Lay the ribbon on whatever paper lies there now.
func _drape() -> void:
	var half := 0.20 if wave == Front.SPRING else 0.30
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := _path.size()-1
	var rows: Array = []
	for i in _path.size():
		var along := (_path[mini(i+1,last)]-_path[maxi(i-1,0)]).normalized()
		var side := along.orthogonal()*half
		var y := maxf(_ground(_path[i]),maxf(_ground(_path[i]+side),_ground(_path[i]-side)))+0.035
		rows.append([_path[i]+side,_path[i]-side,y])
	for i in last:
		var a: Array = rows[i]
		var b: Array = rows[i+1]
		# Just short of the next whole number: that belongs to the next piece.
		for corner: Array in [[a[0],a[2],i,0.0],[b[0],b[2],i+0.999,0.0],[b[1],b[2],i+0.999,1.0],
				[a[0],a[2],i,0.0],[b[1],b[2],i+0.999,1.0],[a[1],a[2],i,1.0]]:
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(corner[2],corner[3]))
			tool.add_vertex(Vector3(corner[0].x,corner[1],corner[0].y))
	_ribbon.mesh = tool.commit()

func _ground(p: Vector2) -> float:
	return host.field.height(p)

func tick(head: float, delta: float) -> void:
	if wave < 0 or total == 0:
		return
	_head = head
	if not calm:
		_clock += delta
	_ink.set_shader_parameter("clock",_clock)
	var left := 0
	for i in items.size():
		_move(i,delta)
		left += int(items[i].state == 0)
	if wave == Front.EBB:
		left = _sweep_trail()
	_burn(delta)
	_seat -= delta
	if _seat <= 0.0 and _ribbon.visible:
		_seat = 0.4
		_drape()
	if open and (left == 0 or caught >= total):
		open = false
		_due = true
	settle()

func _move(i: int, delta: float) -> void:
	var item := items[i]
	if item.state == 2:
		return
	item.age += delta
	var size := 1.7 if wave == Front.EAST_TIDE else SHELL_SIZE
	if item.state == 1:
		var t := clampf(item.age/FLIGHT,0.0,1.0)
		item.node.global_position = item.from.lerp(host.flight_target(),t*t)
		item.node.scale = Vector3.ONE*size*lerpf(1.0,0.12,t*t)
		if t >= 1.0:
			_drop(item)
		return
	var gone := false
	if wave == Front.EAST_TIDE:
		var z: float = LANES[i]+(0.0 if calm else 0.35*sin(item.age*0.8+i*2.0))
		# Ride the breaking face at arm height. At the old crest offset the
		# bottles would disappear overhead before the hold ring could fill.
		var x := Front.reach(Front.EAST_TIDE,Vector2(0,z))-_head+(0.55 if calm else 0.22)
		item.node.visible = x < 12.2
		item.node.position = Vector3(x,(0.55 if calm else 1.18+0.08*sin(item.age*1.9+i))*smoothstep(12.9,11.0,absf(x)),z)
		item.node.get_child(0).rotation = Vector3(0.4*sin(item.age*0.7+i),PI*0.5+0.5*sin(item.age*0.5+i),0.22 if calm else 0.22+0.18*sin(item.age*2.1+i))
		gone = x < -11.6
	else:
		var p: Vector2 = SHELLS[i]
		item.node.position = Vector3(p.x,_ground(p)+0.02+(0.0 if calm else 0.03+0.03*sin(item.age*2.0+i)),p.y)
		# It opens towards the visitor.
		var to := Vector2(host.eye.position.x,host.eye.position.z)-p
		item.node.get_child(0).rotation.y = lerp_angle(item.node.get_child(0).rotation.y,atan2(to.x,to.y),1.0-exp(-4.0*delta))
		gone = Front.reach(Front.SPRING,p) < _head-0.25
	if gone:
		_drop(item)
		_miss()
		if wave == Front.SPRING:
			_douse(i)
		return
	var turn_now := wave != Front.SPRING or i == _first()
	item.glow.visible = turn_now
	if wave == Front.SPRING:
		if touched(item.node.global_position):
			item.grip = 1.0
	elif item.node.visible and drawn(item.node.global_position+Vector3.UP*0.15):
		item.grip += delta
	else:
		item.grip = maxf(0.0,item.grip-delta*2.0)
	var need := HOLD if wave == Front.EAST_TIDE else 0.05
	if item.ring:
		item.ring.visible = item.grip > 0.0
		item.ring.material_override.set_shader_parameter("held",clampf(item.grip/need,0.0,1.0))
	# It tugs before it lets go.
	item.size = move_toward(item.size,1.0 if turn_now else 0.8,delta*2.5)
	item.node.scale = Vector3.ONE*size*item.size*(1.0+0.22*clampf(item.grip/need,0.0,1.0))
	if item.grip >= need:
		item.state = 1
		item.age = 0.0
		item.from = item.node.global_position
		for part: Node3D in item.node.get_children().slice(1):
			part.hide()
		_score(item.from)
		if wave == Front.SPRING:
			_douse(i)

## The shell whose turn it is.
func _first() -> int:
	for i in items.size():
		if items[i].state == 0:
			return i
	return -1

## The dashes that lead to a shell go out with it.
func _douse(i: int) -> void:
	for k in _leg.size():
		if _leg[k] == i-1:
			lit[k] = 0.0

func _drop(item: Item) -> void:
	item.state = 2
	item.node.hide()

## One got away. Said for the first, and again only to somebody who collects them.
func _miss() -> void:
	missed += 1
	if missed == 1 or caught > 0:
		var left := total-caught-missed
		host._message(("The water took a shell" if wave == Front.SPRING else "A bottle drifted off")
				+("   ·   %d left" % left if left > 0 else ""))

func _score(at: Vector3) -> void:
	caught += 1
	# Four steps up the scale, whatever the number.
	var tone := 1+3*caught/total
	if wave != Front.EBB or tone != 1+3*(caught-1)/total:
		host.sound.play_upgrade(tone)
		if not calm and not low:
			host.encore.pickup(at,host.view.ground_material,6,false)

func _sweep_trail() -> int:
	var left := 0
	for i in lit.size():
		if lit[i] == 0.0:
			continue
		var p := (_path[i]+_path[i+1])*0.5
		if Front.reach(Front.EBB,p) < _head-0.1:
			lit[i] = 0.0
			last = maxi(last,i)
		elif i <= last+NEXT and drawn(Vector3(p.x,_ground(p)+0.05,p.y),TRAIL_REACH):
			lit[i] = 0.0
			last = maxi(last,i)
			if caught < total:
				_score(Vector3(p.x,_ground(p)+0.1,p.y))
		else:
			left += 1
	return left

func _burn(delta: float) -> void:
	var changed := false
	var leg := _first()-1 if wave == Front.SPRING else -1
	for i in lit.size():
		var want := lit[i] if open else 0.0
		# Between the shells only the way to the next one shows.
		if wave == Front.SPRING and _leg[i] != leg:
			want = 0.0
		if _fade[i] != want:
			_fade[i] = move_toward(_fade[i],want,delta*5.0)
			_picture.set_pixel(i,0,Color(_fade[i],0,0))
			changed = true
	if changed:
		_sheet.update(_picture)

## True when the vacuum or the collector takes hold of this place. Only the way
## it points counts, not how far down the visitor looks: a mark on the floor lies
## well below the crosshair of someone who walks towards it.
func drawn(at: Vector3, reach := REACH, grasp := GRASP) -> bool:
	var eye: Camera3D = host.eye
	var way := Vector2(at.x-eye.global_position.x,at.z-eye.global_position.z)
	var near := way.length()
	if host.ride.mounted:
		return near < 1.9
	if not host.tool.suction_active:
		return false
	if near < 1.0:
		return true
	# The view from above turns with the head even when it looks straight down.
	var side := Vector2(eye.global_basis.x.x,eye.global_basis.x.z).normalized()
	return near < minf(reach,host._brush_reach(false)+0.3) and absf(way.dot(side)) < grasp and way.dot(side.orthogonal()) > 0.0

func touched(at: Vector3) -> bool:
	var eye: Vector3 = host.eye.global_position
	return Vector2(at.x-eye.x,at.z-eye.z).length() < TOUCH or drawn(at,REACH,SHELL_GRASP)

## Pay for what was caught. Never mixed with the money of a sale.
func settle(now := false) -> void:
	if not _due or (host._unloading() and not now):
		return
	_due = false
	if caught == 0:
		# They used to vanish without a word.
		host._message("The tide took the %s   ·   Even a part of them pays" % ["","bottles","shells","trail"][wave] if wave != Front.EBB \
				else "The tide took the trail   ·   Even a part of it pays")
		return
	var sum := earned()
	host.tour.cash += sum
	get_parent().tips += sum
	host.dirty = true
	var what: String = ["","bottles","shells","trail"][wave]
	var words := "The whole trail" if wave == Front.EBB else "All %d %s" % [total,what]
	if caught < total:
		words = "%d%% of the trail" % (100*caught/total) if wave == Front.EBB else "%d of %d %s" % [caught,total,what]
	host._message("%s   ·   Bonus $%s" % [words,money(sum)])
	host.hud_key = ""
	host._update_hud()

## What the catch pays now: all of it, or half rate for a part of the set.
func earned() -> int:
	return worth() if caught >= total else worth()/2*caught/total

func worth() -> int:
	var full: int = BONUS*SHARE[wave]
	return host.journey.kit.sale_units(full)/host.journey.kit.DOLLAR if host.journey else full/1000

static func money(amount: int) -> String:
	var text := ThemeKit.short_count(amount)
	if not text.contains("."):
		return text
	return text.left(-1).rstrip("0").rstrip(".")+text.right(1)

func goal() -> String:
	if not open:
		return ""
	match wave:
		Front.EAST_TIDE:
			if caught == 0 and not items.any(func(item: Item) -> bool: return item.state == 0 and item.node.visible):
				return "Bottles come in from the east: $%s" % money(worth())
			return _set_goal("Vacuum the bottles","Bottles")
		Front.SPRING:
			return _set_goal("Walk over the shells","Shells")
		Front.EBB:
			# How to do it stays in the line from the first piece to the last.
			var job := "%s the gold trail: %d%%" % ["Follow" if host.ride.mounted else "Vacuum",100*caught/total]
			if attainable() >= total:
				return job+"  ·  all pays double"
			return job+("  ·  $%s" % money(snappedi(earned(),1000)) if caught else "")
	return ""

## Pieces of the trail that count when everything still lit is swept.
func attainable() -> int:
	var open_yet := 0
	for piece in lit:
		if piece > 0.0:
			open_yet += 1
	return mini(total,caught+open_yet)

## The count first: it is what changes while the player runs.
func _set_goal(job: String, what: String) -> String:
	# What each one pays never shrinks. Only the double for the whole set goes
	# when the water takes one, and that was said before.
	var each := money(snappedi(worth()/2/total,1000))
	if caught == 0:
		return "%s: $%s each" % [job,each]+("" if missed else ", all: double")
	var sum := "%s %d/%d  ·  $%s" % [what,caught,total,money(snappedi(earned(),1000))]
	return sum if missed or caught >= total else sum+"  ·  all: double"

## The piece after the last one swept, and at the end whatever was missed.
func next_piece() -> int:
	for from: int in [last+1,0]:
		for i in range(from,lit.size()):
			if lit[i] > 0.0:
				return i
	return -1

## Where the arrow leads: the nearest bottle, the next shell, the next piece.
func waypoint() -> Vector2:
	if not open:
		return Vector2.INF
	var here := Vector2(host.eye.position.x,host.eye.position.z)
	var best := Vector2.INF
	if wave == Front.EBB:
		var i := next_piece()
		if i >= 0:
			best = _path[i]
	else:
		for item in items:
			# Behind the window it is nothing to go to yet.
			if item.state != 0 or not item.node.visible:
				continue
			var p := Vector2(item.node.position.x,item.node.position.z)
			if wave == Front.SPRING:
				best = p
				break
			if p.distance_squared_to(here) < best.distance_squared_to(here):
				best = p
	if not best.is_finite() or best.distance_to(here) < 2.0:
		return Vector2.INF
	return host.field.paths.next_landmark(here,best) if host.field.paths else best
