extends Node3D
## A private mail car and a concealed Pullman saloon. All positions here
## are local to the excursion, independent of the station's passing train.
const TITLE := "The Velvet Limited"
const CLUE := "Clear both aisles"
const REWARD_NAME := "Conductor’s Cam"

const ART := preload("res://assets/props/rebuild/velvet_carriage.glb")
const LAMPLIGHT := preload("res://game/scale/maps/express/lamplight.gdshader")
const INK := Color("131427")
const HONEY := Color("ffd881")
const MINT := Color("6bffdb")
const LETTERS := Color("fff0b3")
# Half the clear width between the panelled walls.
const WALL := 3.2
const MAIL_BAYS := [0.0,-3.0,-6.0,-9.0]
const SALOON_BAYS := [-12.0,-15.0,-18.0]
const SOFAS := [-12.0,-15.0,-17.8]
const TABLES := [-13.5,-16.4]

# Carriage coordinates keep all fourteen panes on one continuous panorama.
# Each layer moves an integer number of its own repeats per circuit.
const CIRCUIT := 192.0
const PANORAMA := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float travel;
uniform bool reduced;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
float cover(float distance_to_edge, float aa) {
	return 1.0-smoothstep(-aa,aa,distance_to_edge);
}
float seed_value(float id) {
	float p = fract(id*0.1031);
	p *= p+33.33;
	return fract(p*(p+p));
}
float peak(float x) {
	return 1.0-abs(fract(x)*2.0-1.0);
}
vec3 panorama(vec2 pane, float aa, float wall_x) {
	float z = pane.x;
	float y = pane.y;
	// Last light on the pass. The honey moon crosses one full panorama
	// per circuit. The train's opposite side starts over the saloon.
	float sky = (z-(wall_x>0.0 ? 0.26 : -14.78))/19.2-travel;
	float moon_x = (fract(sky+0.5)-0.5)*19.2;
	float moon = length(vec2(moon_x,y-0.971));
	vec3 dusk = mix(vec3(1.0,0.53,0.33),vec3(0.67,0.28,0.50),smoothstep(0.47,0.92,y));
	vec3 c = mix(dusk,vec3(0.095,0.10,0.29),smoothstep(0.70,1.5,y));
	c += vec3(0.29,0.16,0.055)*cover(moon-0.19,0.32);
	c = mix(c,vec3(1.0,0.92,0.67),cover(moon-0.17,aa));
	if (!reduced) {
		// Stars are fixed to the sky. Fade small features out at grazing angles.
		vec2 cell = vec2(sky*40.0,y*3.5);
		float id = mod(floor(cell.x),40.0)+floor(cell.y)*41.0;
		vec2 offset = vec2(seed_value(id),seed_value(id+17.0))-0.5;
		vec2 d = abs(fract(cell)-0.5-0.48*offset)*vec2(0.48,0.286);
		float star = cover(max(d.x,d.y)+0.65*min(d.x,d.y)-0.012,aa);
		c += vec3(0.76,0.75,0.60)*star*smoothstep(0.91,1.34,y)*(1.0-smoothstep(0.006,0.024,aa));
	}

	// Rose snow on distant peaks, a shadow ridge and a narrow broken
	// amber horizon between the mountains and the town.
	float side = wall_x>0.0 ? 0.0 : 5.71;
	float far_x = (z+side)/14.4-3.0*travel;
	float ridge = 0.53+0.32*peak(far_x*4.0+0.13)+0.14*peak(far_x*7.0)+0.055*peak(far_x*19.0);
	float cap = cover(ridge-y-0.058*peak(far_x*23.0)-0.017,aa);
	vec3 cliff = mix(vec3(0.39,0.25,0.48),vec3(0.91,0.55,0.59),cap);
	c = mix(c,cliff,cover(y-ridge,aa));
	float hill_x = (z-side)/9.6-8.0*travel;
	float slope = 0.36+0.23*peak(hill_x*3.0)+0.11*peak(hill_x*8.0);
	c = mix(c,vec3(0.20,0.18,0.36),cover(y-slope,aa));
	c += vec3(0.22,0.09,0.025)*cover(y-0.31,0.18);

	// Keep the random building identity periodic. Inset every facade
	// from its cell boundary so changing the seed cannot pop a lit pixel.
	float town = (z+side)*1.25-160.0*travel;
	float lot = mod(floor(town),32.0);
	float x = (fract(town)-0.5)*0.8;
	float h = 0.23+0.33*seed_value(lot+1.0);
	float roof = h+0.12*max(0.0,1.0-abs(x)*3.2);
	float tower = step(0.77,seed_value(lot+42.0));
	roof += tower*(0.12*cover(abs(x)-0.095,aa)+0.09*cover(abs(x)-0.024,aa));
	float facade = cover(max(abs(x)-0.351,y-roof),aa);
	vec3 stone = mix(vec3(0.11,0.09,0.24),vec3(0.22,0.13,0.26),seed_value(lot+8.0));
	vec2 tile = vec2(x/0.145+2.5,y/0.10);
	vec2 edge = abs(fract(tile)-0.5)*vec2(0.145,0.10);
	float lamp = cover(max(edge.x-0.033,edge.y-0.021),aa)*cover(y-h+0.025,aa);
	float lit = seed_value(lot*37.0+floor(tile.x)+5.0*floor(tile.y));
	stone = mix(stone,vec3(1.0,0.76,0.37),lamp*step(0.43,lit)*(1.0-smoothstep(0.014,0.042,aa)));
	c = mix(c,stone,facade);

	// Close viaduct. Only the low parapet passes the player quickly.
	if (!reduced) {
		float pier = abs(fract((z-side)/3.2-120.0*travel)-0.5)*3.2;
		float post = cover(max(pier-0.094,y-0.244),aa);
		float rail = cover(abs(y-0.145)-0.017,aa);
		c = mix(c,vec3(0.065,0.065,0.16),max(max(post,rail),cover(y-0.075,aa)));
		float cap_light = cover(max(pier-0.068,abs(y-0.201)-0.020),aa);
		c = mix(c,vec3(1.0,0.63,0.31),cap_light);
	}
	return min(c,vec3(1.0));
}
void fragment() {
	vec2 pane = vec2(local.z,local.y-1.07);
	vec2 footprint = fwidth(pane);
	vec3 c = panorama(pane,clamp(0.65*max(footprint.x,footprint.y),0.001,0.045),local.x);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(max(c,vec3(0.0)),vec3(2.2));
}
"""

var _view := ShaderMaterial.new()
var _signal: StandardMaterial3D
var _finishes := {}
var _pieces := {}
var _gate: MeshInstance3D
var _cam: MeshInstance3D
var _low := false
var _time := 0.0
var _ratchet := 1.0

func areas(unlocked: bool) -> Array[Rect2]:
	# Player centres. Both aisles overlap the ends of the island by 1.3 m.
	var paths: Array[Rect2] = [
		Rect2(-2.4,-2.8,4.8,3.7),
		Rect2(-2.4,-9.6,1.54,8.1),
		Rect2(0.86,-9.6,1.54,8.1),
		Rect2(-2.4,-10.1,4.8,3.4),
	]
	if unlocked:
		paths.append(Rect2(-0.95,-13.0,1.9,4.2))
		paths.append(Rect2(-1.65,-18.5,3.3,7.2))
	return paths

func piles() -> Array[Vector2]:
	return [Vector2(-1.62,-4.6),Vector2(1.62,-4.6),Vector2(0,-8.5)]

func discovery() -> Vector2:
	return Vector2(0,-17.2)

func setup(low: bool) -> void:
	_low = low
	_load_art()
	_panes()
	_both_sides("Luggage",[["LuggageA",MAIL_BAYS.slice(0,4,2),1],["LuggageB",MAIL_BAYS.slice(1,4,2),1],
			["LuggageA",MAIL_BAYS.slice(1,4,2),-1],["LuggageB",MAIL_BAYS.slice(0,4,2),-1]])
	_both_sides("Seats",[["Sofa",SOFAS,1],["Sofa",SOFAS,-1],["LampTable",TABLES,1],["LampTable",TABLES,-1]])
	_repeat("MailBays","MailBay",_along(MAIL_BAYS))
	_repeat("SaloonBays","SaloonBay",_along(SALOON_BAYS))
	_place("MailFittings","MailFittings")
	_place("SaloonFittings","SaloonFittings")
	_place("Trolley","Trolley").position = Vector3(0,0,-4.75)
	_sign(self,"PLATFORM",Vector3(0,2.69,1.12),0.0032,PI)
	_sign(self,"09    /    ROYAL MAIL",Vector3(0,2.96,-10.30),0.0033)
	_sign(self,"FRAGILE\nONE EGO",Vector3(0,1.48,-3.125),0.0024)
	_sign(self,"RETURN\nTO BOSS",Vector3(0,1.41,-6.37),0.0025,PI)
	_sign(self,"THE VELVET\nLIMITED",Vector3(0,1.64,-18.65),0.0027)
	_gate = _place("LuggagePartition","Partition")
	_gate.position.z = -10.5
	_sign(_gate,"STAFF ONLY",Vector3(0,1.78,0.27),0.0032)
	# The offset bearing and speed marks read from either end of the coach.
	_cam = _place("Discovery","DriveCam")
	_cam.position = Vector3(discovery().x,1.0,discovery().y)
	_cam.hide()
	_plinth()
	for z: float in [-1.6,-7.4,-12.6,-16.4]:
		_lamp(Vector3(0,2.85,z))

func reveal() -> void:
	if not _gate.visible:
		return
	_gate.hide()
	_cam.show()
	# Restored passages open while their parent is still hidden.
	_ratchet = 0.0 if is_visible_in_tree() else 1.0
	_cam_pose()
	_signal.albedo_color = MINT

func tick(delta: float) -> void:
	_time += delta
	_view.set_shader_parameter("travel",fposmod(_time,CIRCUIT)/CIRCUIT)
	if _cam.visible:
		_ratchet = minf(1.0,_ratchet+delta/0.72)
		_cam_pose()

func _cam_pose() -> void:
	# Two short ratchet strokes, then seat the eccentric in its bearing.
	var drive := smoothstep(0.0,0.36,_ratchet)
	var seat := smoothstep(0.45,0.74,_ratchet)
	var settle := smoothstep(0.74,1.0,_ratchet)
	var lift := 0.38*drive+0.24*seat-0.12*settle-0.50
	_cam.position.y = 1.0+lift*(0.5 if _low else 1.0)
	if not _low:
		_cam.position.y += 0.045*sin(_time*2.2)*settle
	_cam.rotation.y = _time*(0.60 if _low else 1.10)
	_cam.rotation.z = (drive+seat-2.0)*(PI/6 if _low else PI/3)

func _load_art() -> void:
	var lacquer := _finish("Lacquer",0.04,0.7)
	_finish("Brass",0.52,0.28)
	var velvet := _finish("Velvet",0.0,0.8)
	_signal = _finish("Signal",0.0,0.4)
	_signal.vertex_color_use_as_albedo = false
	_signal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_signal.albedo_color = HONEY
	if not _low:
		lacquer.clearcoat_enabled = true
		lacquer.clearcoat = 0.4
		lacquer.clearcoat_roughness = 0.35
		velvet.rim_enabled = true
		velvet.rim = 0.35
		velvet.rim_tint = 0.75
	var lamp := ShaderMaterial.new()
	lamp.shader = LAMPLIGHT
	_finishes["Lamp"] = lamp
	var model := ART.instantiate()
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		# A copy, because the reveal card can build a second carriage.
		var mesh: ArrayMesh = part.mesh.duplicate()
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i,_finishes[mesh.surface_get_material(i).resource_name])
		_pieces[String(part.name)] = mesh
	model.free()

func _finish(id: String, metal: float, rough: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.resource_name = id
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.metallic = metal
	paint.roughness = rough
	_finishes[id] = paint
	return paint

func _place(id: String, piece: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = id
	part.mesh = _pieces[piece]
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part

func _along(stops: Array) -> Array:
	return stops.map(func(z: float) -> Transform3D: return Transform3D(Basis.IDENTITY,Vector3(0,0,z)))

# Pieces modelled against a wall: x runs along it, z out into the car.
func _both_sides(id: String, groups: Array) -> void:
	var places := {}
	for group: Array in groups:
		var side: float = group[2]
		if not places.has(group[0]):
			places[group[0]] = []
		for z: float in group[1]:
			places[group[0]].append(Transform3D(Basis(Vector3.UP,-side*PI/2),Vector3(side*WALL,0,z)))
	for piece: String in places:
		_repeat(id+piece,piece,places[piece],WARES if id == "Luggage" else [])

## No two bays hold the same luggage: every group has leather of its own.
const WARES := [Color(1,1,1),Color(0.62,1.0,0.78),Color(1.0,0.74,0.5),Color(0.72,0.8,1.0)]

func _repeat(id: String, piece: String, places: Array, dyes := []) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = not dyes.is_empty()
	many.mesh = _pieces[piece]
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i,places[i])
		if dyes:
			many.set_instance_color(i,dyes[i%dyes.size()])
	var part := MultiMeshInstance3D.new()
	part.name = id
	part.multimesh = many
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)

# Fourteen panes in one draw, just behind the glazing bars.
func _panes() -> void:
	_view.shader = Shader.new()
	_view.shader.code = PANORAMA
	_view.set_shader_parameter("reduced",_low)
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: float in MAIL_BAYS+SALOON_BAYS:
		for x: float in [-WALL-0.11,WALL+0.11]:
			var a := Vector3(x,1.07,z-1.17)
			var b := Vector3(x,2.59,z-1.17)
			var c := Vector3(x,2.59,z+1.17)
			var d := Vector3(x,1.07,z+1.17)
			for v: Vector3 in [a,b,c,a,c,d]:
				glass.add_vertex(v)
	_pieces["Windows"] = glass.commit()
	_pieces["Windows"].surface_set_material(0,_view)
	_place("Windows","Windows")

func _lamp(at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = Color("ffca8a")
	light.light_energy = 1.5
	light.omni_range = 7.0
	light.omni_attenuation = 0.9
	light.light_specular = 0.6
	light.shadow_enabled = false
	add_child(light)

## Three games are played in the mail car. A luggage label hangs over each one,
## with a lamp that turns green once it is won, and a ring on the floor marks
## where to stand.
const WAITING := Color("ffa51f")
var _lamps: Array[StandardMaterial3D] = []

func hang_labels(names: Array) -> void:
	var board := BoxMesh.new()
	board.size = Vector3(1.16,0.36,0.05)
	board.material = _solid(INK,0.1,0.5)
	var rim := BoxMesh.new()
	rim.size = Vector3(1.22,0.42,0.036)
	rim.material = _solid(Color("c98d3f"),0.7,0.3)
	var rod := CylinderMesh.new()
	rod.top_radius = 0.011
	rod.bottom_radius = 0.011
	rod.height = 0.62
	rod.radial_segments = 8
	rod.material = rim.material
	for i in 3:
		var tag := Node3D.new()
		tag.name = "GameLabel%d" % i
		var at := piles()[i]
		tag.position = Vector3(at.x,2.12,at.y-0.35)
		add_child(tag)
		for piece: Array in [[rim,Vector3.ZERO],[board,Vector3.ZERO],[rod,Vector3(-0.48,0.50,0)],[rod,Vector3(0.48,0.50,0)]]:
			_solid_part(tag,piece[0],piece[1])
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = WAITING
		_lamps.append(glow)
		var bulb := SphereMesh.new()
		bulb.radius = 0.052
		bulb.height = 0.104
		bulb.radial_segments = 16
		bulb.rings = 8
		bulb.material = glow
		_solid_part(tag,bulb,Vector3(-0.47,0,0))
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.50
		hoop.outer_radius = 0.55
		hoop.rings = 40
		hoop.ring_segments = 6
		hoop.material = glow
		_solid_part(self,hoop,Vector3(at.x,0.02,at.y))
		for side: float in [0.0,PI]:
			var words := Label3D.new()
			# A long name takes two lines, so all three read at one distance.
			var title := str(names[i]).to_upper()
			words.text = title.replace(" ","\n") if title.length() > 14 else title
			words.font = preload("res://ui/ui_theme.gd").font(700,false,2)
			words.font_size = 60
			words.pixel_size = minf(0.0026 if words.text == title else 0.0021,0.84/words.font.get_multiline_string_size(words.text,HORIZONTAL_ALIGNMENT_LEFT,-1,60).x)
			words.line_spacing = -12.0
			words.modulate = LETTERS
			words.outline_size = 0
			words.double_sided = false
			words.position = Vector3(0.07,0,0.030 if side==0.0 else -0.030)
			words.rotation.y = side
			tag.add_child(words)

func show_won(i: int, won: bool) -> void:
	if i < _lamps.size():
		_lamps[i].albedo_color = MINT if won else WAITING

## The velvet stand the conductor's cam is shown on.
func _plinth() -> void:
	var foot := discovery()
	for step: Array in [[0.30,0.33,0.10,0.05,"4c1d35"],[0.20,0.23,0.42,0.31,"4c1d35"],[0.27,0.24,0.05,0.545,"c98d3f"]]:
		var drum := CylinderMesh.new()
		drum.top_radius = step[0]
		drum.bottom_radius = step[1]
		drum.height = step[2]
		drum.radial_segments = 32
		drum.rings = 1
		var brass: bool = step[4]=="c98d3f"
		drum.material = _solid(Color(step[4]),0.7 if brass else 0.0,0.3 if brass else 0.8)
		_solid_part(self,drum,Vector3(foot.x,step[3],foot.y))

func _solid(dye: Color, metal: float, rough: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = dye
	paint.metallic = metal
	paint.roughness = rough
	return paint

func _solid_part(parent: Node3D, mesh: Mesh, at: Vector3) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)

func _sign(parent: Node3D, text: String, at: Vector3, scale_px: float, angle := 0.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 60
	label.pixel_size = scale_px
	label.modulate = LETTERS
	label.outline_modulate = INK
	label.outline_size = 6
	label.position = at
	label.rotation.y = angle
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)
