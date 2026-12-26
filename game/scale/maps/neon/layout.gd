extends Node3D
## The two halves of the bandstand frame the existing onward door. The
## audience can walk behind the stage and through both wings at deck level.
const Surface = preload("res://game/campaign/room_surface.gd")
const House = preload("res://game/scale/maps/neon/house.gd")
const Stage = preload("res://game/scale/maps/neon/stage.gd")
const Circuit = preload("res://game/scale/maps/neon/circuit.gd")
const Pinball = preload("res://game/scale/maps/neon/pinball.gd")
const Consoles = preload("res://game/scale/maps/neon/consoles.gd")
const DECK = preload("res://game/scale/deck.gdshader")
const GLAZE = preload("res://game/scale/maps/neon/stage_glaze.gdshader")
const SKY = preload("res://game/scale/maps/neon/sky.gdshader")

# Clockwise when looking down the Y axis with the onward door at the top.
# The west paddock fits entirely between the two banquettes. The longer
# eastern promenade meets the backstage walk behind the north-east booth.
const RIM := [
	Vector2(-7.40,-17.70), Vector2(-3.80,-18.55), Vector2(4.20,-18.55),
	Vector2(8.40,-17.45), Vector2(11.60,-14.40), Vector2(12.50,-11.55),
	Vector2(14.30,-10.95), Vector2(18.45,-7.18), Vector2(21.75,-7.18),
	Vector2(24.70,-6.60), Vector2(27.55,-4.08), Vector2(28.40,-0.45),
	Vector2(27.10,3.45), Vector2(23.80,5.32), Vector2(18.35,5.65),
	Vector2(15.60,4.25), Vector2(14.05,3.02), Vector2(12.50,3.02),
	Vector2(12.50,8.08), Vector2(12.05,10.00), Vector2(-12.05,10.00),
	Vector2(-12.50,8.08), Vector2(-12.50,3.02), Vector2(-20.86,3.02),
	Vector2(-22.30,2.64), Vector2(-23.78,1.12), Vector2(-24.00,-0.50),
	Vector2(-23.50,-2.26), Vector2(-21.45,-4.02), Vector2(-12.50,-4.02),
	Vector2(-12.50,-10.90), Vector2(-11.65,-14.45)]
const SCENE_DOCK := [
	Vector2(-6.66,-10.04), Vector2(6.66,-10.04), Vector2(6.66,-12.32),
	Vector2(5.28,-13.85), Vector2(-5.28,-13.85), Vector2(-6.66,-12.32)]
const BOX_SEATS := [
	Vector2(12.50,-4.02), Vector2(14.12,-4.02), Vector2(15.26,-5.17),
	Vector2(14.05,-7.05), Vector2(12.50,-8.05)]
const PIT := [
	Vector2(-14.94,-1.29), Vector2(-15.55,-1.86), Vector2(-19.84,-1.86),
	Vector2(-20.81,-1.06), Vector2(-20.81,0.06), Vector2(-19.84,0.86),
	Vector2(-15.55,0.86), Vector2(-14.94,0.29)]
# scripts/blender/polish_neon_pinball.py uses this footprint for the cabinet,
# the sloping bed and its rails. The shooter lane is on the player's right, toward +Z.
const TABLE := [
	Vector2(14.94,-1.83), Vector2(15.68,-2.94), Vector2(17.30,-3.45),
	Vector2(21.95,-3.62), Vector2(23.84,-3.20), Vector2(24.94,-2.10),
	Vector2(24.94,1.10), Vector2(23.84,2.20), Vector2(21.95,2.62),
	Vector2(17.30,2.45), Vector2(15.68,1.94), Vector2(14.94,0.83)]
const DESKS := [Vector2(-4.55,-7.55), Vector2(-14.52,-0.50), Vector2(14.52,-0.50)]
const FACING := [Vector2.DOWN,Vector2.RIGHT,Vector2.LEFT]

var _circuit: Circuit
var _pinball: Pinball
var _still := false

static func shape(area: Surface) -> void:
	area.floor_bounds = Rect2(-24.00,-18.55,52.40,28.55)
	area.outline = PackedVector2Array(RIM)
	# Keep the four islands clear of the original 24 x 20 m hall. Lower
	# fittings, such as the stairs and risers, have finite sight blockers.
	area.islands = [PackedVector2Array(SCENE_DOCK),PackedVector2Array(BOX_SEATS),
			PackedVector2Array(PIT),PackedVector2Array(TABLE)]
	# The dressing-room worktops project out of the back of the scene dock.
	# Reserve their shallow overhang as well as the cabinet feet.
	area.add_box(Vector2(0,-14.05),Vector2(9.64,0.41),1.04,0.19)
	for side: float in [-1.0,1.0]:
		area.add_box(Vector2(4.55*side,-9.16),Vector2(4.22,2.36),1.04,0.19)
		area.add_box(Vector2(4.55*side,-8.11),Vector2(3.18,0.46),1.04,0.19)
		area.add_box(Vector2(7.15*side,-9.15),Vector2(1.02,2.36),1.08,0.19)
	for i in DESKS.size():
		var size := Vector2(1.64,0.86) if i == 0 else Vector2(0.86,1.64)
		area.add_box(DESKS[i],size,1.12,0.19)

static func landmarks() -> Dictionary:
	var points := {
		"orchestra":Vector2(0,-5.6), "stage_left":Vector2(-8.85,-10.64),
		"stage_right":Vector2(8.85,-10.64), "green_room":Vector2(0,-15.90),
		"sky_walk":Vector2(12.90,-9.55), "west_return":Vector2(-9.1,-0.50),
		"pit_lane":Vector2(-17.2,-2.90), "timing_tower":Vector2(-22.20,-0.50),
		"home_straight":Vector2(-17.2,1.92), "east_return":Vector2(9.1,-0.50),
		"bumper_lane":Vector2(20.2,-5.16), "star_gallery":Vector2(26.42,-0.50),
		"plunger_lane":Vector2(20.2,4.05)}
	for i in DESKS.size():
		points["site_%d" % i] = DESKS[i] + FACING[i]*1.82
	return points

static func targets() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for i in DESKS.size():
		var p: Vector2 = DESKS[i] + FACING[i]*0.27
		result.append(Vector3(p.x,1.23,p.y))
	return result

func build(low: bool, reduced: bool) -> void:
	name = "NeonArena"
	_still = low or reduced
	var area := Surface.new()
	shape(area)
	_deck(area,low)
	_sky(low)
	House.new().assemble(self,low,area.outline,area.islands[1])
	Stage.new().assemble(self,low,area.islands[0],_still)
	_circuit = Circuit.new()
	_circuit.assemble(self,low,area.islands[2],_still)
	_pinball = Pinball.new()
	_pinball.assemble(self,low,_still)
	Consoles.new().assemble(self,low,DESKS)
	advance(0.0)

func advance(seconds: float) -> void:
	if _still:
		return
	if _circuit:
		_circuit.advance(seconds)
	if _pinball:
		_pinball.advance(seconds)

func _sky(low: bool) -> void:
	var shell := SphereMesh.new()
	shell.radius = 108.0
	shell.height = 216.0
	shell.radial_segments = 40
	shell.rings = 18
	var paint := ShaderMaterial.new()
	paint.shader = SKY
	paint.set_shader_parameter(&"simple",low)
	var dome := MeshInstance3D.new()
	dome.name = "MidnightSky"
	dome.mesh = shell
	dome.material_override = paint
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)

# At each pair of consecutive survey X values, the sorted crossings alternate
# pavement and air. The full floor, including the four cut-outs, is one draw.
func _deck(area: Surface, low: bool) -> void:
	var paths: Array[PackedVector2Array] = [area.outline]
	paths.append_array(area.islands)
	var xs := PackedFloat32Array()
	for path in paths:
		for point in path:
			if not xs.has(point.x):
				xs.append(point.x)
	xs.sort()
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	deck.set_normal(Vector3.UP)
	for i in range(1,xs.size()):
		var left := xs[i-1]
		var right := xs[i]
		var middle := (left+right)*0.5
		var cuts: Array[Vector3] = []
		for path in paths:
			for j in path.size():
				var a := path[j-1]
				var b := path[j]
				if middle <= minf(a.x,b.x) or middle >= maxf(a.x,b.x):
					continue
				var slope := (b.y-a.y)/(b.x-a.x)
				cuts.append(Vector3(a.y+(middle-a.x)*slope,a.y+(left-a.x)*slope,a.y+(right-a.x)*slope))
		cuts.sort()
		for j in range(0,cuts.size(),2):
			var n := cuts[j]
			var s := cuts[j+1]
			var nw := Vector3(left,0,n.y)
			var ne := Vector3(right,0,n.z)
			var sw := Vector3(left,0,s.y)
			var se := Vector3(right,0,s.z)
			if s.z-n.z > 0.0001:
				deck.add_vertex(nw)
				deck.add_vertex(ne)
				deck.add_vertex(se)
			if s.y-n.y > 0.0001:
				deck.add_vertex(nw)
				deck.add_vertex(se)
				deck.add_vertex(sw)
	deck.index()
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "MidnightTerrazzo"
	floor_mesh.mesh = deck.commit()
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if low:
		var tile := StandardMaterial3D.new()
		tile.albedo_color = Color("211928")
		tile.metallic = 0.29
		tile.roughness = 0.29
		floor_mesh.material_override = tile
	else:
		var tile := ShaderMaterial.new()
		tile.shader = DECK
		tile.set_shader_parameter(&"stone",Color("8a6a62"))
		tile.set_shader_parameter(&"rim",Color("a58a86"))
		tile.set_shader_parameter(&"venue",3)
		tile.set_shader_parameter(&"polished",false)
		tile.set_shader_parameter(&"base_roughness",0.20)
		tile.set_shader_parameter(&"base_metallic",0.14)
		tile.set_shader_parameter(&"quiet_light",_still)
		var glaze := ShaderMaterial.new()
		glaze.shader = GLAZE
		tile.next_pass = glaze
		floor_mesh.set_surface_override_material(0,tile)
	add_child(floor_mesh)
