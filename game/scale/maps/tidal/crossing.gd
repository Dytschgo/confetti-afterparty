extends Node3D
## The low-tide walk. A sluice gate in the north-west window keeps the sea out
## while a tide runs. Between tides it slides up, and a glass walk leads over
## the seabed to a small dome with a giant clam. The clam offers three
## Supplies upgrades for each visit to the hall. The visitor takes one. It also hangs the sign for the exit.
const Batch = preload("res://game/scale/maps/tidal/brasswork.gd")
const MODEL = preload("res://assets/props/rebuild/tidal_crossing.glb")
const MARQUEE = preload("res://assets/props/rebuild/tidal_exit_marquee.glb")
const Kit = preload("res://ui/ui_theme.gd")
## Its second knock falls just before the gate stops: see OPENING.
const GATE_SOUND = preload("res://assets/audio/tidal/sluice.wav")
const LID_SOUND = preload("res://assets/audio/foley/door_open.wav")
const Choice = preload("res://game/scale/maps/tidal/pearl_choice.gd")
## The clam fits equipment. Belt skills and their passives are earned in the tree.
const GIFTS := [
	["vacuum","motor","pull","speed","wide","reach","bag"],
	["walk","sprint","empty"],
	["tips","luck"],
]
const PEARL_SOUND = preload("res://assets/audio/foley/relic_found.wav")
## The hull edge the gate stands in. interior.gd leaves its rail out.
const EDGE: Array[Vector2] = [Vector2(-9.75,-8.38),Vector2(-8.50,-10.20)]
const INWARD := Vector2(0.8243,0.5661)
# These mirror scripts/blender/tidal_crossing.py.
const SINK := 0.60
const DOME := Vector2(0,-6.9)
const MOUTH := -4.95
const HALF := 0.60      # walking room either side of the carpet
const SILL := 0.72      # from here inwards the hall's own rules apply
const SHUT := 0.30      # where the shut gate stops you
const RING := 1.92      # how far the visitor can go from the clam
const NEAR := 0.98      # and how close
const LIFT := 2.26
const OPENING := 1.4
## The hall and the reward card light the shell differently. Keep the
## reflected window and the thin colour bands legible at both scales.
const NACRE := """
shader_type spatial;
uniform vec3 orient : source_color;
void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = 1.0-clamp(dot(n,VIEW),0.0,1.0);
	float band = 0.5+0.5*cos(edge*12.0+3.4*n.y+2.0*n.x);
	vec3 film = mix(vec3(0.23,0.76,0.95),vec3(0.99,0.43,0.72),band);
	vec3 shell = mix(orient,film,0.14+0.60*smoothstep(0.05,0.85,edge));
	float glint = pow(max(0.0,dot(n,normalize(vec3(-0.4,0.5,0.78)))),88.0);
	ALBEDO = shell*0.68;
	EMISSION = shell*(0.14+0.38*edge)+vec3(1.05,1.0,0.96)*glint;
	METALLIC = 0.22;
	ROUGHNESS = 0.20;
}
"""
var host
var taken := false
var openness := 0.0
var lid := 0.0
var _calm := false
var _gate: Node3D
var _lid: Node3D
var _pearl: Node3D
var _pearls: Array[Node3D] = []
var _lamp: OmniLight3D
var _speaker: AudioStreamPlayer3D
var _opening := -1.0
## Seconds a bare floor waits for a visitor who does not want the gift.
var _patience := 45.0
var _clock := 0.0

static func at_edge(a: Vector2, b: Vector2) -> bool:
	return a.is_equal_approx(EDGE[0]) and b.is_equal_approx(EDGE[1])

func setup(tour_host, low: bool, calm: bool, claimed: bool) -> void:
	host = tour_host
	_calm = calm
	taken = claimed
	name = "LowTideCrossing"
	var middle := (EDGE[0]+EDGE[1])*0.5
	position = Vector3(middle.x,0,middle.y)
	var inward := Vector3(INWARD.x,0,INWARD.y).normalized()
	basis = Basis(Vector3.UP.cross(inward),Vector3.UP,inward)
	var model := MODEL.instantiate() as Node3D
	add_child(model)
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gate = model.find_child("CrossingGate",true,false)
	_lid = model.find_child("ClamLid",true,false)
	_pearl = model.find_child("ClamPearl",true,false)
	var base := model.find_child("ClamBase",true,false) as Node3D
	var seat := Vector3(DOME.x,-SINK+0.80,DOME.y-0.36)
	base.position = seat
	_lid.position = seat+Vector3.UP*0.03
	_pearl.position = seat+Vector3(0,-0.02,0.42)
	_pearls = [_pearl]
	for side: float in [-1.0,1.0]:
		var pearl := _pearl.duplicate() as Node3D
		_pearl.get_parent().add_child(pearl)
		pearl.position = seat+Vector3(side*0.25,-0.04,0.27)
		pearl.scale = Vector3.ONE*0.8
		_pearls.append(pearl)
	var nacre := Shader.new()
	nacre.code = NACRE
	var colours := [Color("ffe0a3"),Color("77ebe8"),Color("f5a9d9")]
	for i in _pearls.size():
		var skin := ShaderMaterial.new()
		skin.shader = nacre
		skin.set_shader_parameter("orient",colours[i])
		(_pearls[i] as MeshInstance3D).material_override = skin
	_glaze(model.find_child("CrossingGlass",true,false) as MeshInstance3D)
	if not low:
		_lamp = _light("SeaDomeLight",Vector3(0,1.35,DOME.y),4.6,1.25)
		_light("SeaWalkLight",Vector3(0,1.55,-2.4),3.4,0.7)
	_speaker = AudioStreamPlayer3D.new()
	_speaker.bus = &"World"
	_speaker.unit_size = 7.0
	add_child(_speaker)
	openness = 1.0 if _low_tide() else 0.0
	lid = 1.0 if taken else 0.0
	if host.field.recipe:
		host.field.recipe.clam_waits = not taken
	for pearl in _pearls:
		pearl.visible = not taken
	_pose()

func _light(title: String, at: Vector3, reach: float, power: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.name = title
	lamp.position = at
	lamp.light_color = Color("ffd29a")
	lamp.light_energy = power
	lamp.omni_range = reach
	lamp.shadow_enabled = false
	add_child(lamp)
	return lamp

## The hall's own acrylic reads its tint from the vertices.
func _glaze(part: MeshInstance3D) -> void:
	var arrays := part.mesh.surface_get_arrays(0)
	var tint := PackedColorArray()
	tint.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	tint.fill(Color("34acd3"))
	arrays[Mesh.ARRAY_COLOR] = tint
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,Batch.acrylic(0.20))
	part.mesh = mesh

## The door itself stands behind the jellyfish, and hills of paper hide the tank
## from whoever arrives through the Orbital door. So one sign hangs on the tank
## and one in front of the west window.
func hang_signs(destination: String) -> void:
	_hang_sign(Vector3(0,3.98,1.12),1.0,destination,"EXIT BEHIND TANK",true)

func _hang_sign(at: Vector3, size: float, destination: String, where: String, pendant: bool) -> void:
	var board := MARQUEE.instantiate() as Node3D
	board.name = "ExitMarquee"
	host.room.add_child(board)
	board.position = at
	board.scale = Vector3.ONE*size
	board.find_child("ExitRods",true,false).visible = pendant
	board.find_child("ExitBrackets",true,false).visible = not pendant
	for mesh: MeshInstance3D in board.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for row: Array in [[destination.to_upper(),0.085,0.205,1.86],[where,-0.140,0.150,1.86]]:
		var label := Label3D.new()
		label.font = Kit.font(680,true,2)
		label.font_size = 80
		label.text = row[0]
		var wide := label.font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,80).x
		label.pixel_size = minf(row[2]/80.0,row[3]/wide)
		label.outline_size = 0
		label.double_sided = false
		label.modulate = Color("ffefcf")
		label.position = Vector3(0,row[1],0.042)
		board.add_child(label)

func _low_tide() -> bool:
	var field = host.field
	return not field.landing() and (field.waves == 0 or field.released > 0) \
			and not (host.deliveries and host.deliveries.active())

func _flat(p: Vector2) -> Vector2:
	var d := p-Vector2(position.x,position.z)
	return Vector2(d.x*basis.x.x+d.y*basis.x.z,d.dot(INWARD))

func _world(q: Vector2) -> Vector2:
	return Vector2(position.x,position.z)+Vector2(basis.x.x,basis.x.z)*q.x+INWARD*q.y

## True once the visitor has left the hall floor.
func holds(p: Vector2) -> bool:
	var q := _flat(p)
	return (q.y < SILL and q.y > MOUTH-0.3 and absf(q.x) <= HALF+0.02) or q.distance_to(DOME) <= RING+0.02

func inside(p: Vector2) -> bool:
	return holds(p) and _flat(p).y < 0.0

## Height of the walk under p.
func deck(p: Vector2) -> float:
	return -SINK*smoothstep(0.5,4.2,-_flat(p).y)

## Where a step from p ends. INF leaves the step to the hall's own rules.
func walk(p: Vector2, step: Vector2) -> Vector2:
	var a := _flat(p)
	var b := _flat(p+step)
	if not holds(p):
		if openness < 0.85 or a.y > SILL+0.5 or b.y >= SILL or absf(b.x) > HALF:
			return Vector2.INF
	if b.y >= SILL:
		var out := p+step
		return out if host.room.contains_player(out) else _world(Vector2(clampf(b.x,-HALF,HALF),SILL-0.01))
	if b.y < SHUT and a.y > SHUT-0.3 and openness < 0.85:
		b.y = minf(a.y,SHUT)
	if b.y > MOUTH-0.25:
		b.x = clampf(b.x,-HALF,HALF)
		return _world(b)
	var ray := b-DOME
	var reach := ray.length()
	var far := RING
	# Two benches stand against the glass, left and right.
	if absf(ray.y) < 0.72 and absf(ray.x) > 0.5:
		far = 1.42
	if ray.length_squared() < 0.0001:
		return p
	return _world(DOME+ray/reach*clampf(reach,NEAR,far))

func at_clam(eye: Camera3D) -> bool:
	var q := _flat(Vector2(eye.position.x,eye.position.z))
	var to := to_global(_lid.position)-eye.position
	return q.distance_to(DOME) < 2.15 and Vector2(to.x,to.z).normalized().dot(Vector2(-eye.global_basis.z.x,-eye.global_basis.z.z).normalized()) > 0.55

func prompt(eye: Camera3D) -> String:
	if not taken and _opening < 0.0 and at_clam(eye):
		return "E  Choose your pearl" if lid == 1.0 else "E  Open the giant clam"
	var q := _flat(Vector2(eye.position.x,eye.position.z))
	if openness < 0.1 and not taken and q.y < 2.1 and absf(q.x) < 0.9 and -eye.global_basis.z.dot(basis.z) < -0.75:
		return "This gate opens at low tide"
	return ""

func interact(eye: Camera3D) -> bool:
	if taken or _opening >= 0.0 or not at_clam(eye):
		return false
	if lid == 1.0:
		# Open since the last visit: straight to the three pearls.
		_award()
		return true
	_opening = 0.0
	_sound(LID_SOUND,_lid.position,0.8)
	return true

func wanted() -> bool:
	return not taken and (openness > 0.85 or (openness > 0.0 and _low_tide()))

## True while the goal and the arrow belong to the sea walk: until the gift is
## taken, and for as long as the visitor still has to walk back.
func leads(eye: Camera3D) -> bool:
	return wanted() or inside(Vector2(eye.position.x,eye.position.z))

func goal() -> String:
	if not taken:
		return "Open the giant clam: choose an upgrade"
	if not host.field.live_count:
		return "Go back to the hall: the exit is open"
	return "Go back to the hall: %s" % ("a tide comes in" if host.field.released < host.field.waves else "clear the last paper")

## The next point to walk to on the way to the clam, or back out of the walk.
func route(here: Vector2) -> Vector2:
	var q := _flat(here)
	if taken or not wanted():
		return _world(Vector2(0,2.2 if q.y < 1.2 and absf(q.x) < 0.5 else (MOUTH+0.6 if q.y < MOUTH else 1.4)))
	if q.y < 1.7 and absf(q.x) < 0.75:
		return _world(DOME)
	var door := _world(Vector2(0,1.5))
	return door if here.distance_to(door) < 2.0 else host.field.paths.next_landmark(here,door)

## On the walk the arrow leads to the clam, then back into the hall. In the hall
## the show's waypoint() leads to the gate.
func guidance(eye: Camera3D) -> Vector2:
	if _opening >= 0.0:
		return Vector2.ZERO
	return host.Passage.Door.bearing(eye,route(Vector2(eye.position.x,eye.position.z)))

func _process(delta: float) -> void:
	if host == null or not host.playing:
		return
	_clock += delta
	var here := Vector2(host.eye.position.x,host.eye.position.z)
	var goal_open := 1.0 if _low_tide() or (openness > 0.0 and holds(here)) else 0.0
	if goal_open != openness:
		if (openness == 0.0 and goal_open == 1.0) or (openness == 1.0 and goal_open == 0.0):
			_sound(GATE_SOUND,Vector3(0,1.5,0),0.7)
		openness = move_toward(openness,goal_open,delta/OPENING)
		_pose()
	if _opening >= 0.0:
		var before := _opening
		_opening += delta/1.5
		lid = smoothstep(0.0,1.0,_opening)
		if before < 0.45 and _opening >= 0.45:
			_sound(PEARL_SOUND,_pearl.position,0.7)
		_pose()
		if _opening >= 1.0:
			_opening = -1.0
			_award()
	# The second tide waits for the clam, but never for ever.
	if openness == 1.0 and not taken and host.field.recipe and not inside(here) and host.field.floor_left() <= int(host.field.total*0.02):
		_patience -= delta
		if _patience <= 0.0:
			host.field.recipe.clam_waits = false
	if not taken and wanted() and not _calm:
		_pearl.rotation.y += delta*0.6

func _pose() -> void:
	_gate.position.y = LIFT*smoothstep(0.0,1.0,openness)
	# Ajar from the start, so the pearl shines through the gap.
	_lid.rotation.x = -lerpf(0.13,1.12,lid)
	if _lamp:
		_lamp.light_energy = lerpf(1.25,1.0,lid)

## Offer a machine fitting, a faster trip and better earnings when possible.
## A finished group leaves its place to another eligible piece of equipment.
func offers() -> Array[String]:
	var kit = host.journey.kit
	var free: Array[String] = kit.eligible_free_upgrades()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([kit.levels,host.tour.laps,"clam"])
	var found: Array[String] = []
	for group: Array in GIFTS:
		var fits := free.filter(func(id: String) -> bool: return id in group and id not in found)
		if not fits.is_empty():
			found.append(fits[rng.randi_range(0,fits.size()-1)])
	while found.size() < 3:
		var rest := free.filter(func(id: String) -> bool: return id not in found)
		if rest.is_empty():
			break
		found.append(rest[rng.randi_range(0,rest.size()-1)])
	return found

func _award() -> void:
	var gifts := offers()
	if gifts.is_empty():
		_finish("")
		host.journey.boosts.grant(&"golden_rush")
		host._begin_inspection()
		host.finds.service_part(_display(),"Pearl of the Low Tide","Every fitting is already yours",
			"Half a minute of golden suction instead.",host.volume,host._audio.speaking(),false)
		return
	host.pages._ensure_shop()
	host._begin_inspection()
	var card := Choice.new()
	card.reduced_motion = _calm
	host.finds.current = card
	host.finds.add_child(card)
	card.chosen.connect(_finish)
	card.dismissed.connect(host.finds._done,CONNECT_ONE_SHOT)
	card.offer(_display(),gifts,host.pages.shop,host.journey)
	host.finds.drop.play_drop(host.volume,host._audio.speaking())

## The gift is taken. An empty id means there was nothing left to give.
func _finish(id: String) -> void:
	var kit = host.journey.kit
	if id and not kit.grant_free_upgrade(id):
		return
	taken = true
	if host.field.recipe:
		host.field.recipe.clam_waits = false
	for pearl in _pearls:
		pearl.hide()
	if id:
		host._refresh_kit()
		host.pages.shop.refresh()
		host._message("%s fitted   ·   A gift of the low tide" % kit.LABELS[id])
	host.dirty = true
	host._checkpoint()

## A copy of the open clam with its pearls, for the card.
func _display() -> Node3D:
	var holder := Node3D.new()
	var parts: Array[Node3D] = [_lid.get_parent().find_child("ClamBase",true,false),_lid]
	parts.append_array(_pearls)
	for part in parts:
		var copy := part.duplicate() as Node3D
		copy.position = part.position-_lid.position-Vector3(0,0.12,0.30)
		copy.visible = true
		if part in _pearls:
			copy.position.y += 0.10
		holder.add_child(copy)
	return holder

func _sound(clip: AudioStream, at: Vector3, loud: float) -> void:
	if host.volume <= 0.0:
		return
	_speaker.position = at
	_speaker.stream = clip
	_speaker.volume_db = linear_to_db(maxf(0.0001,host.volume*loud))
	_speaker.play()
