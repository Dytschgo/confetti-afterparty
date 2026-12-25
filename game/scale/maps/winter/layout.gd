extends Node3D
## Winter Garden. Local XZ is the survey for the tile, balustrades, planted
## courts and paper exclusions. Only the unoccupied paths are named below.
const Surface = preload("res://game/campaign/room_surface.gd")
const DECK = preload("res://game/scale/deck.gdshader")
const Craft = preload("res://game/scale/maps/winter/craft.gd")
const Nursery = preload("res://game/scale/maps/winter/nursery.gd")
const Shell = preload("res://game/scale/maps/winter/glasshouse.gd")
const Orchard = preload("res://game/scale/maps/winter/orchard.gd")
const Arcade = preload("res://game/scale/maps/winter/arcade.gd")
const Market = preload("res://game/scale/maps/winter/market.gd")
const Valley = preload("res://game/scale/maps/winter/valley.gd")
const GLAZE = preload("res://game/scale/maps/winter/garden_glaze.gdshader")

const Thaw = preload("res://game/scale/maps/winter/thaw.gd")
## The four wind roses in the paving, each over a warm spring: Compass Court,
## Market Gate, Orangery Gate and Glacier Lookout. Indices are saved.
const SPRINGS := [Vector2(0.0,4.60),Vector2(-13.45,-0.56),Vector2(13.24,-0.52),Vector2(6.72,-15.62)]
## The juice press stands beside the first walk north, half buried in paper.
const PRESS := Vector2(-3.10,0.0)
const PRESS_SIZE := Vector2(2.40,1.30)

const TREE := Vector2(-2.83,-5.30)
const RADIUS := 2.14
const SHOP := Vector2(-18.50,-0.48)
const COUNTER_SIZE := Vector2(3.68,2.00)
const SOUTH := 10.12
const NORTH := -10.12
const SIDE := 12.42
# Match the metre joints and pane spacing without the contact texture
# samples or animated lighting on the Low renderer.
const LOW_TILE := """
shader_type spatial;
varying vec2 plan;
void vertex() {
	plan = VERTEX.xz;
}
void fragment() {
	vec2 tile = fract(plan);
	vec2 d = min(tile, 1.0 - tile);
	float seam = smoothstep(0.001,0.013+fwidth(plan.x)+fwidth(plan.y),min(d.x,d.y));
	vec2 pane = abs(fract(vec2(plan.x*0.26+plan.y*0.095,plan.y*0.29)+0.18)-0.5);
	float sun = 1.0 - smoothstep(0.36,0.49,max(pane.x,pane.y));
	vec3 stone = OUTPUT_IS_SRGB ? vec3(0.60,0.50,0.39) : vec3(0.32,0.21,0.13);
	ALBEDO = stone * (0.80 + 0.20 * seam);
	EMISSION = vec3(0.118,0.074,0.046) * (sun + 0.21);
	ROUGHNESS = 0.30;
	METALLIC = 0.10;
}
"""
var _water: ShaderMaterial
var _cascade: ShaderMaterial
var thaw: Thaw
var finish: ShaderMaterial
var _then := 0.0

static func shape(area: Surface) -> void:
	# Both transepts leave through the gap between the original banquettes.
	# The northern apse wraps all the way behind the waterfall. Keep the
	# central north door, both south doors and both express stops on tangents.
	area.outline = PackedVector2Array([
		Vector2(-10.1,NORTH), Vector2(2.30,NORTH), Vector2(2.30,-13.25),
		Vector2(3.20,-15.92), Vector2(5.20,-17.70), Vector2(8.35,-17.70),
		Vector2(10.50,-16.20), Vector2(11.35,-13.95), Vector2(11.35,-9.12),
		Vector2(SIDE,-7.66), Vector2(SIDE,-3.85), Vector2(14.25,-3.85),
		Vector2(16.55,-3.95), Vector2(19.95,-3.95), Vector2(21.90,-2.98),
		Vector2(22.80,-1.15), Vector2(22.80,0.55), Vector2(21.25,2.22),
		Vector2(18.70,2.90), Vector2(16.45,2.90), Vector2(14.35,2.70),
		Vector2(SIDE,2.70), Vector2(SIDE,7.55), Vector2(10.10,SOUTH),
		Vector2(-10.10,SOUTH), Vector2(-SIDE,7.55), Vector2(-SIDE,2.78),
		Vector2(-14.40,2.78), Vector2(-16.80,2.98), Vector2(-21.55,2.98),
		Vector2(-23.40,1.47), Vector2(-23.85,-0.65), Vector2(-22.90,-2.75),
		Vector2(-20.60,-3.95), Vector2(-16.30,-3.95), Vector2(-14.16,-3.75),
		Vector2(-SIDE,-3.75), Vector2(-SIDE,-7.90)])
	area.floor_bounds = Rect2(area.outline[0],Vector2.ZERO)
	for point in area.outline:
		area.floor_bounds = area.floor_bounds.expand(point)
	var basin := PackedVector2Array()
	for i in 24:
		basin.append(TREE+Vector2.from_angle(i*TAU/24.0)*RADIUS)
	area.islands.append(basin)
	# Water, the two curved parterres and the citrus island split the routes.
	# Preserve the unbroken central axis and both press root discs.
	area.islands.append(PackedVector2Array([
		Vector2(5.17,-12.46),Vector2(6.47,-13.48),Vector2(7.72,-13.02),
		Vector2(8.48,-11.56),Vector2(8.27,-9.22),Vector2(7.64,-7.13),
		Vector2(7.50,-5.52),Vector2(6.77,-4.07),Vector2(5.35,-3.51),
		Vector2(4.33,-4.37),Vector2(4.22,-5.74),Vector2(4.91,-7.67),
		Vector2(5.26,-9.14),Vector2(4.86,-10.98)]))
	area.islands.append(PackedVector2Array([
		Vector2(-8.45,0.65),Vector2(-7.81,0.34),Vector2(-6.42,1.52),
		Vector2(-5.42,3.48),Vector2(-5.10,4.99),Vector2(-5.82,5.50),
		Vector2(-6.90,4.68),Vector2(-7.26,3.11),Vector2(-8.46,1.70)]))
	area.islands.append(PackedVector2Array([
		Vector2(4.14,5.52),Vector2(5.28,4.45),Vector2(6.05,3.58),
		Vector2(7.31,2.97),Vector2(7.94,3.47),Vector2(7.60,4.86),
		Vector2(6.37,5.96),Vector2(4.82,6.41)]))
	area.islands.append(PackedVector2Array([
		Vector2(14.82,-0.83),Vector2(15.63,-1.52),Vector2(17.44,-1.49),
		Vector2(18.74,-0.85),Vector2(19.34,0.05),Vector2(18.48,0.69),
		Vector2(16.72,0.44),Vector2(15.24,0.06)]))
	area.add_box(SHOP,COUNTER_SIZE,5.65,0.19)
	# The counter is low; only the frame and its wheel stand in the view.
	area.add_box(PRESS,PRESS_SIZE,1.0,0.16)
	area.solids.append(AABB(Vector3(PRESS.x-0.45,1.0,PRESS.y-0.22),Vector3(0.90,1.5,0.44)))

static func landmarks() -> Dictionary:
	# In travel order. Each return closes on its own entry, without
	# cutting through a bed, the raised juice bar or a shop corner.
	return {
		"Station Walk":Vector2(-1.52,8.50), "Compass Court":Vector2(0.0,4.60),
		# Garden Fork → around the fountain → Lily Gate → Garden Fork.
		"Garden Fork":Vector2(0.85,-2.11), "Petal Ring":Vector2(-2.83,-2.12),
		"Cherry Walk":Vector2(-5.97,-2.12), "North Garden":Vector2(-7.43,-7.85),
		"North Crossing":Vector2(-2.83,-8.60), "North Door":Vector2(0,-8.85),
		# Lily Gate → behind the falls → Garden Fork.
		"Lily Gate":Vector2(3.15,-7.10), "Fern Cloister":Vector2(3.65,-11.88),
		"Glacier Lookout":Vector2(6.72,-15.62), "Rime Walk":Vector2(9.85,-11.34),
		"Cascade Arcade":Vector2(8.68,-5.50), "Spray Bend":Vector2(8.18,-2.40),
		"Falls Pool":Vector2(5.47,-2.15),
		# Station Walk → west of the camellias → Market Gate ← Cherry Walk.
		"Camellia Walk":Vector2(-7.80,6.80), "Camellia Bend":Vector2(-8.95,3.72),
		"Market Gate":Vector2(-13.45,-0.56), "Clockflower Market":Vector2(-15.12,-0.48),
		# Clockflower Market → lake side of the shop → Clockflower Market.
		"North Counter":Vector2(-15.44,-2.65), "Patisserie Row":Vector2(-18.50,-2.68),
		"Chalet Bay":Vector2(-21.36,-2.36), "Lake Window":Vector2(-22.00,-0.45),
		"South Window":Vector2(-21.45,1.68), "Florist Lane":Vector2(-18.50,1.78),
		"Rose Counter":Vector2(-15.44,1.53),
		# Station Walk → under the viaduct → Orangery Gate ← Spray Bend.
		"Sun Court":Vector2(8.77,6.75), "Lantern Curve":Vector2(8.85,2.00),
		"Orangery Gate":Vector2(13.24,-0.52), "Citrus Bend":Vector2(14.35,-2.72),
		# The return from Sunset Balcony rejoins at Orangery Gate.
		"Citrus Walk":Vector2(17.25,-2.73), "Sunset Balcony":Vector2(21.03,-0.52),
		"South Quay":Vector2(19.61,1.55), "Lemon Espalier":Vector2(17.25,1.70),
		"Garden Trellis":Vector2(14.36,1.58)}

func build(low: bool, reduced: bool) -> void:
	name = "WinterGarden"
	var area := Surface.new()
	shape(area)
	var still := low or reduced
	var craft := Craft.new(low)
	finish = craft.finish
	var garden := Nursery.new(craft)
	_water = Craft.water_finish(still)
	_paving(area.outline,craft,still)
	Valley.new().build(self,craft,garden,_water)
	Shell.new().build(self,craft,garden,area.outline)
	var orchard := Orchard.new()
	orchard.build(self,craft,garden,area.islands,TREE,RADIUS,_water)
	var arcade := Arcade.new()
	arcade.build(self,craft,garden,area.islands[1],_water)
	_cascade = arcade.cascade
	Market.new().build(self,craft,garden,SHOP,COUNTER_SIZE)
	_shoots(area,garden,low)
	garden.plant(self)
	thaw = Thaw.new()
	thaw.setup(low,still,[craft.finish,garden.petals,garden.shoots,_water],_cascade)
	thaw.adopt_tree(orchard.tree)
	thaw.adopt_firs(garden.firs)
	thaw.adopt(orchard.snowy+[get_node("CafeFleuri"),get_node("AlpineFlowerClock")])
	thaw.jets(orchard.jets)
	thaw.eaves(craft.eaves)
	add_child(thaw)
	# The materials own the fixed water when no clock updates are needed.
	if still:
		_water = null
		_cascade = null
	# The main lighting rig is shared. These lights belong to the recessed
	# shop, falls, crown and citrus walk beyond its normal reach.
	_pool("ShopLantern",Vector3(-15.74,2.62,-0.48),Color("ffbd72"),7.4,1.68)
	_pool("GlacierBounce",Vector3(6.20,2.70,-6.20),Color("80e5ff"),6.2,1.44)
	if not low:
		_pool("PeachLantern",Vector3(-2.47,4.48,-2.98),Color("ffca9b"),7.0,1.24)
		_pool("LemonLantern",Vector3(17.56,3.46,0.17),Color("ffd88b"),8.2,1.52)
		_pool("FernLantern",Vector3(6.70,3.24,-14.10),Color("ffe0a6"),6.8,1.62)
		# Amber pools under the blossom crown and toward the south corners,
		# warming the travertine where the dusk glaze mirrors the lanterns.
		_pool("CrownAmber",Vector3(-2.83,2.85,-5.30),Color("ffb062"),6.4,1.36)
		_pool("RoseCourtAmber",Vector3(0.0,2.60,5.10),Color("ffc078"),6.0,0.92)
		_pool("CamelliaAmber",Vector3(-8.60,2.40,7.80),Color("ffb36e"),5.6,0.86)
		_pool("SunCourtAmber",Vector3(8.70,2.40,7.40),Color("ffb36e"),5.6,0.86)
	advance(0.0)

func _paving(perimeter: PackedVector2Array, craft: Craft, still: bool) -> void:
	# A continuous subfloor also seals the bottoms of the raised basins.
	# The copings and planters above it follow the exact exclusion contours.
	var ids := Geometry2D.triangulate_polygon(perimeter)
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	stone.set_normal(Vector3.UP)
	for p in perimeter:
		stone.add_vertex(Vector3(p.x,0,p.y))
	for i in ids:
		stone.add_index(i)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "WinterPaving"
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor_mesh.mesh = stone.commit()
	if craft.low:
		floor_mesh.material_override = Craft.paint(LOW_TILE)
	else:
		var tile := ShaderMaterial.new()
		tile.shader = DECK
		# Honeyed travertine with slate-cream joints: darker and warmer than
		# the old blue-grey slab, so the dusk glaze and lantern pools read.
		tile.set_shader_parameter("stone",Color("9c8166"))
		tile.set_shader_parameter("rim",Color("ffd58c"))
		tile.set_shader_parameter("venue",1)
		tile.set_shader_parameter("quiet_light",still)
		tile.set_shader_parameter("base_roughness",0.22)
		tile.set_shader_parameter("base_metallic",0.12)
		var glaze := ShaderMaterial.new()
		glaze.shader = GLAZE
		glaze.set_shader_parameter(&"still",still)
		tile.next_pass = glaze
		floor_mesh.set_surface_override_material(0,tile)
	add_child(floor_mesh)
	craft.compass(Vector3(0,0.003,4.60),1.63)
	craft.compass(Vector3(-13.45,0.003,-0.56),1.30)
	craft.compass(Vector3(13.24,0.003,-0.52),1.26)
	craft.compass(Vector3(6.72,0.003,-15.62),1.18)
	craft.attach(self,"InlaidWindRoses")

func _pool(title: String, at: Vector3, hue: Color, reach: float, intensity: float) -> void:
	var light := OmniLight3D.new()
	light.name = title
	light.position = at
	light.light_color = hue
	light.omni_range = reach
	light.omni_attenuation = 1.14
	light.light_specular = 0.60
	light.light_energy = intensity
	light.shadow_enabled = false
	add_child(light)

# Small flowers along every coping. Doors, arches, the desk and the booths
# keep their thresholds clear.
func _shoots(area: Surface, garden: Nursery, low: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31026
	var loops: Array = [area.outline]
	loops.append_array(area.islands)
	for k in loops.size():
		var loop: PackedVector2Array = loops[k]
		var side := -1.0 if Geometry2D.is_polygon_clockwise(loop) else 1.0
		if k == 0:
			side = -side
		for i in loop.size():
			var a := loop[i-1]
			var b := loop[i]
			if k == 0 and (is_equal_approx(a.y,b.y) and is_equal_approx(absf(a.y),SOUTH) or is_equal_approx(a.x,b.x) and is_equal_approx(absf(a.x),SIDE)):
				continue
			var way := a.direction_to(b)
			var out := Vector2(way.y,-way.x)*side
			var along := rng.randf_range(0.1,0.4)
			while along < a.distance_to(b):
				var p := a+way*along+out*rng.randf_range(0.10,0.21)
				if k == 1:
					p = TREE+(p-TREE).normalized()*(RADIUS+rng.randf_range(0.10,0.24))
				garden.sprout(Vector3(p.x,0.018,p.y),rng.randf_range(0.036,0.070),
					Vector3(rng.randf_range(-0.35,0.35)+out.x*0.3,1.0,rng.randf_range(-0.35,0.35)+out.y*0.3),
					rng.randi()%4,rng.randf()*TAU)
				along += rng.randf_range(0.12,0.62)*(2.2 if low else 1.0)

func advance(seconds: float) -> void:
	# Water that is still ice keeps its clock.
	var delta := clampf(seconds-_then,0.0,0.25)
	_then = seconds
	if not thaw.winter:
		thaw.lake_clock = seconds
		thaw.falls_clock = seconds
	else:
		thaw.lake_clock += delta*float(thaw.open != 0)
		thaw.falls_clock += delta*float(thaw.falls > 0.0)
	if _water:
		_water.set_shader_parameter("seconds",thaw.lake_clock)
	if _cascade:
		_cascade.set_shader_parameter("seconds",thaw.falls_clock)
