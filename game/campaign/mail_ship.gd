extends Node3D
## The caller owns the bag transaction. The only persistent state here is
## the confirmed load. Reaching capacity commits the launch before any FX.
signal launched
signal cast_off
signal paper_burst

const Model = preload("res://game/campaign/mail_ship_mesh.gd")
const GOAL := 500_000
const ACHIEVEMENT := "Return to Confetti"
const BERTH := Vector3(19.2,-1.2,-5.65)
const END := Vector3(25.4,-1.2,-11.3)
const POST := Vector3(17.2,-1.2,-2.65)
const CAST_OFF := 0.85
const VOYAGE := 5.2
const POP := CAST_OFF+VOYAGE
const RAIN := 3.1
const PARCELS := 30

var donated := 0
var _age := 0.0
var _departure := -1.0
var _loading := -1.0
var _first_new := 0
var _boat: MeshInstance3D
var _cargo: MultiMeshInstance3D
var _rope: MeshInstance3D
var _foam: MultiMeshInstance3D
var _burst: MeshInstance3D
var _rain: MultiMeshInstance3D
var _velocities := PackedVector3Array()

func preview(amount: int) -> int:
	return clampi(amount,0,GOAL-donated)

func donate(accepted_count: int) -> int:
	var count := preview(accepted_count)
	if count == 0:
		return 0
	if _cargo:
		_first_new = _cargo.multimesh.visible_instance_count
		_loading = 0.0
	donated += count
	if donated == GOAL:
		_departure = 0.0
	_refresh()
	if donated == GOAL:
		launched.emit()
	return count

func snapshot() -> int:
	return donated

static func valid(value: Variant) -> bool:
	# JSON returns floats, including for whole numbers. Never round a bad slot.
	return (value is int or value is float) and value >= 0 and value <= GOAL and floorf(value) == value

func restore(value: Variant) -> bool:
	if not valid(value):
		return false
	donated = int(value)
	_departure = -1.0
	_loading = -1.0
	_refresh()
	return true

func setup(low := false) -> void:
	name = "MailShip"
	var model := Model.new()
	var enamel := StandardMaterial3D.new()
	enamel.vertex_color_use_as_albedo = true
	enamel.vertex_color_is_srgb = true
	enamel.cull_mode = BaseMaterial3D.CULL_DISABLED
	enamel.roughness = 0.55
	var bright := enamel.duplicate() as StandardMaterial3D
	bright.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_boat = _part("PacketBoat",model.cutter(),enamel)
	_part("Mooring",model.bollard(),enamel).position = POST
	var hawser := BoxMesh.new()
	hawser.size = Vector3(0.056,0.056,1)
	var hemp := StandardMaterial3D.new()
	hemp.albedo_color = Model.GOLD
	_rope = _part("Hawser",hawser,hemp)
	_cargo = _batch(_boat,"Parcels",model.parcel(),enamel,PARCELS)
	for i in PARCELS:
		_cargo.multimesh.set_instance_color(i,Model.PAPER[(i+floori(i/6.0)*2)%Model.PAPER.size()])
	_foam = _batch(self,"Foam",PlaneMesh.new(),bright,36 if low else 72)
	for i in _foam.multimesh.instance_count:
		_foam.multimesh.set_instance_color(i,Model.GLASS if i%4 == 1 else Color.WHITE)
	_burst = _part("Pop",model.pop(),bright)
	var caption := Label3D.new()
	caption.text = "POP!"
	caption.font_size = 112
	caption.outline_size = 18
	caption.modulate = Model.RED
	caption.outline_modulate = Model.INK
	caption.pixel_size = 0.015
	caption.position.z = 0.27
	caption.rotation.z = 0.13
	_burst.add_child(caption)
	_rain = _batch(self,"PaperShower",QuadMesh.new(),bright,96 if low else 288)
	# Local, fixed seed. The shower never draws from the floor's random stream.
	var rng := RandomNumberGenerator.new()
	rng.seed = 110_500_000
	for i in _rain.multimesh.instance_count:
		var angle := rng.randf_range(0,TAU)
		var speed := rng.randf_range(1.6,7.2)
		_velocities.append(Vector3(cos(angle)*speed,rng.randf_range(0.6,10.8),sin(angle)*speed))
		_rain.multimesh.set_instance_color(i,Model.PAPER[i%Model.PAPER.size()])
	_refresh()

func _part(title: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part

func _batch(parent: Node3D, title: String, mesh: Mesh, material: Material, count: int) -> MultiMeshInstance3D:
	var part := MultiMeshInstance3D.new()
	part.name = title
	part.multimesh = MultiMesh.new()
	part.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	part.multimesh.use_colors = true
	part.multimesh.mesh = mesh
	part.multimesh.instance_count = count
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

func _refresh() -> void:
	if not _boat:
		return
	_boat.visible = donated < GOAL or _departure >= 0
	_rope.visible = _boat.visible
	_cargo.multimesh.visible_instance_count = ceili(float(donated)*PARCELS/GOAL)
	if _loading < 0:
		_stack(0)
	_foam.hide()
	_burst.hide()
	_rain.hide()
	tick(0)

func _stack(delta: float) -> void:
	# Stack two rows of three per tier. A fresh delivery settles before the
	# line comes off. Restored parcels always start in their final positions.
	var count := _cargo.multimesh.visible_instance_count
	if _loading >= 0:
		_loading += delta
	for i in count:
		var p := Vector3(-1.54+((i+1)%3-1)*0.79,1.63+floorf(i/6.0)*0.47,
				-0.48 if i%6 < 3 else 0.48)
		var axes := Basis(Vector3.UP,0.038*sin(i*7.0))
		if _loading >= 0 and i >= _first_new:
			var delay := (i-_first_new)*0.42/(count-_first_new)
			var fall := clampf((_loading-delay)/0.31,0,1)
			p.y += 0.83*(1.0-fall*fall)
			axes = axes.scaled(Vector3.ONE*maxf(0.001,smoothstep(0,0.52,fall)))
		_cargo.multimesh.set_instance_transform(i,Transform3D(axes,p))
	if _loading >= 0.73:
		_loading = -1.0

func tick(delta: float) -> void:
	if not _boat or (_departure < 0 and donated == GOAL):
		return
	_age += delta
	if _loading >= 0:
		_stack(delta)
	if _departure >= 0:
		var previous := _departure
		_departure += delta
		# The animation clock stops in menus. Loading a completed donation
		# never enters this interval, so neither sound replays on Resume.
		if previous < POP and _departure >= POP:
			paper_burst.emit()
		elif previous < CAST_OFF and _departure >= CAST_OFF:
			cast_off.emit()
	_boat.visible = _departure < POP
	_rope.visible = _departure < CAST_OFF
	if _boat.visible:
		_sail()
	_foam.visible = _departure > CAST_OFF and _departure < POP+1.4
	if _foam.visible:
		_wake()
	if _departure >= POP:
		_shower(_departure-POP)
	if _departure >= POP+RAIN:
		_departure = -1.0

# The east windows span z = -3.67..0 beside the chute. Follow the bend
# away from the glass, staying inside the skyline at x = 31.15.
func _course(seconds: float) -> Transform3D:
	var t := pow(clampf(seconds/VOYAGE,0,1),1.4)
	var first := Vector3(17.95,-1.2,-9.25)
	var second := Vector3(20.4,-1.2,-12.9)
	var bow := BERTH.bezier_derivative(first,second,END,t).normalized()
	return Transform3D(Basis(bow,Vector3.UP,bow.cross(Vector3.UP)),BERTH.bezier_interpolate(first,second,END,t))

func _sail() -> void:
	var run := _departure-CAST_OFF
	var keel := _course(run)
	var speed := smoothstep(0,2.3,run)
	var swell := _age*2.45+maxf(run,0)*1.1
	var pitch := (0.021+speed*0.05)*cos(swell)+0.045*speed
	var roll := 0.029*sin(_age*1.73)-speed*0.066
	keel.origin.y += (0.071+speed*0.115)*sin(swell)-0.16*donated/GOAL
	keel.basis *= Basis(Vector3.BACK,pitch)*Basis(Vector3.RIGHT,roll)
	_boat.transform = keel
	if _rope.visible:
		var start := POST+Vector3.UP*0.95
		var end := keel*Vector3(-2.42,1.49,-1.10)
		var direction := Basis.looking_at(start-end)
		end = end.lerp(start,smoothstep(0.12,CAST_OFF,_departure))
		_rope.transform = Transform3D(direction.scaled_local(
				Vector3(1,1,maxf(0.001,start.distance_to(end)))),(start+end)*0.5)

func _wake() -> void:
	# Sample earlier keel positions. The diverging arms stay on the water
	# around the turn instead of rotating rigidly with the hull.
	var run := _departure-CAST_OFF
	var steps := _foam.multimesh.instance_count/3
	for i in steps:
		var trail := (i+fposmod(_age*2.8,1.0))/steps
		var at := run-1.4*trail
		var course := _course(at)
		var size := smoothstep(0,0.9,at)*(1.0-trail)*(1.0-smoothstep(VOYAGE,VOYAGE+0.48,at))
		for lane in 3:
			var side := lane-1
			var offset := Vector3(-2.76 if side == 0 else 0.46,0.105+0.009*sin(i*4.2),
					side*(1.26+1.95*trail)+0.13*sin(3.5*i+lane))
			var shape := Vector3(0.47+0.13*cos(i*2.7),1.0,0.17 if side == 0 else 0.085)
			var basis := course.basis*Basis(Vector3.UP,side*0.36)
			var index := i*3+lane
			_foam.multimesh.set_instance_transform(index,Transform3D(basis.scaled_local(shape*size),course*offset))

func _shower(t: float) -> void:
	var center := END+Vector3.UP*4.15
	_burst.visible = t < 0.9
	if _burst.visible:
		var scale_up := 0.32+0.68*smoothstep(0,0.16,t)-0.11*smoothstep(0.16,0.32,t)
		var radius := scale_up*(1.0-smoothstep(0.68,0.9,t))
		# Keep the comic lettering above the east life ring as the player
		# walks away from the chute. Paper still erupts at the deck.
		var headline := center + Vector3.UP * 5.4
		_burst.transform = Transform3D(Basis(Vector3.UP,-0.87).scaled(Vector3.ONE*radius),headline)
	_rain.visible = t < RAIN
	if not _rain.visible:
		return
	# Drag limits the spread while the strips tumble and drift back to sea.
	var spread := 1.25*(1.0-exp(-0.8*t))
	for i in _velocities.size():
		var p := center+_velocities[i]*spread
		p.y -= 2.05*t*t
		p.z += 0.37*t*sin(i*7.0+t*3.2)
		var size := smoothstep(END.y,END.y+0.74,p.y)*(1.0-smoothstep(RAIN-0.55,RAIN,t))
		var axes := Basis(Vector3.UP,i*1.73+t*4.2)*Basis(Vector3.BACK,i+t*(5.3+i%6))
		var shape := Vector3(0.23,0.39+0.047*(i%6),1.0)
		_rain.multimesh.set_instance_transform(i,Transform3D(axes.scaled_local(shape*size),p))
