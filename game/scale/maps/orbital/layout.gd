extends Node3D
## Orbital Pavilion. The floor, fascia, rails, paper and navigation all
## use the same survey, including both bridges beyond the main court.
const Surface = preload("res://game/campaign/room_surface.gd")
const Trials = preload("res://game/scale/orrery_trials.gd")
const Metal = preload("res://game/scale/maps/orbital/metalwork.gd")
const Eclipse = preload("res://game/scale/maps/orbital/eclipse.gd")
const Wings = preload("res://game/scale/maps/orbital/wings.gd")
const Strikes = preload("res://game/scale/deliveries/orbital_recipe.gd")
const SKY = preload("res://game/scale/maps/orbital/starfield.gdshader")
const DECK = preload("res://game/scale/deck.gdshader")
const GLAZE = preload("res://game/scale/maps/orbital/celestial_glaze.gdshader")
const RAILING = preload("res://assets/props/rebuild/orbital_balustrade.glb")
const LECTERNS = preload("res://assets/props/rebuild/orbital_lectern.glb")
const WEST := Vector2(-22.9,-1)
const NORTH := Vector2(4.15,-7)
const EAST := Vector2(25.5,-7.5)
const DOCK := Vector2(0,8)
const DISC := Vector2(0,5.65)
const SKIFF := Vector2(-6.1,-1.1)
const BLOOM := Vector2(6.1,1.45)

# Clockwise in plan. The west pier is straight under a barrel vault.
# The east pier bends round the binary orbit before reaching the tea garden.
# Keep the north dial's winding stand in its own return in the parapet.
const RIM := [
	Vector2(-3.3,-10), Vector2(3.3,-10),
	Vector2(3.3,-8.72), Vector2(3.58,-8.44), Vector2(4.72,-8.44), Vector2(5,-8.72),
	Vector2(5,-9.86), Vector2(8.7,-9.05), Vector2(12.4,-8.18), Vector2(12.4,-3.56),
	Vector2(13.6,-2.10), Vector2(15,-2.5), Vector2(16.2,-3.7),
	Vector2(17.65,-6.15), Vector2(19.6,-7.7), Vector2(21.65,-8.55),
	Vector2(22.59,-10.5), Vector2(24.8,-11.45), Vector2(27,-11.18),
	Vector2(28.81,-9.7), Vector2(29.45,-7.5), Vector2(28.81,-5.3),
	Vector2(27,-3.82), Vector2(24.8,-3.55), Vector2(22.6,-4.5),
	Vector2(21.95,-5.14), Vector2(20.44,-4.32), Vector2(19,-2.1),
	Vector2(17.25,-0.24), Vector2(15.4,0.83), Vector2(13.55,1.34),
	Vector2(12.4,2.6), Vector2(12.4,7.45), Vector2(9.65,10),
	Vector2(-9.65,10), Vector2(-12.4,7.45), Vector2(-12.4,2.6),
	Vector2(-13.5,0.7), Vector2(-19.65,0.7), Vector2(-20.25,1.8),
	Vector2(-22.2,2.97), Vector2(-24.5,2.68), Vector2(-26.32,1.12),
	Vector2(-26.9,-1), Vector2(-26.32,-3.12), Vector2(-24.5,-4.68),
	Vector2(-22.2,-4.97), Vector2(-20.25,-3.8), Vector2(-19.65,-2.7),
	Vector2(-13.5,-2.7), Vector2(-12.4,-3.56), Vector2(-12.4,-8.18),
	Vector2(-8.5,-8.67), Vector2(-5.8,-9.55)]

## Height, width, thickness and colour of each bar of the quay rail.
const RAIL_BARS := [[0.07,0.173,0.14,Metal.BLUE],[0.144,0.184,0.031,Metal.BRASS],[0.84,0.10,0.081,Metal.BRASS],
	[0.783,0.057,0.045,Metal.COPPER],[0.39,0.034,0.034,Metal.BRASS]]
var _dome: MeshInstance3D
var _low: bool
var _quiet: bool
var _parts: Metal
var _eclipse: Eclipse
var _wings: Wings
var _columns := PackedVector2Array()

static func landmarks() -> Dictionary:
	return {"site_0":WEST, "site_1":NORTH, "site_2":EAST, "dock":DOCK, "clock":DISC,
		"ice_crossing":Vector2(-16.5,-1), "garden_bridge":Vector2(17.4,-2.7),
		"west_return":Vector2(-9.2,-1), "east_return":Vector2(9.2,1.45)}

static func targets() -> Array[Vector3]:
	return [Vector3(WEST.x-1.6,1.56,WEST.y), Vector3(NORTH.x,1.56,NORTH.y-1.6),
			Vector3(EAST.x+1.6,1.56,EAST.y)]

static func shape(area: Surface) -> void:
	area.outline = PackedVector2Array(RIM)
	area.floor_bounds = Rect2(RIM[0],Vector2.ZERO)
	for p: Vector2 in RIM:
		area.floor_bounds = area.floor_bounds.expand(p)
	# The skiff turntable and binary planter are structural openings. Their
	# metal skirts start below the deck and the floor is cut right through.
	for centre: Vector2 in [SKIFF,BLOOM]:
		var loop := PackedVector2Array()
		var radius := 2.12 if centre == SKIFF else 1.69
		for i in 12:
			loop.append(centre + Vector2.from_angle(TAU*i/12)*radius)
		area.islands.append(loop)
	# Walk all the way round both exterior lecterns. The central one sits
	# inside the notch at the foot of the eclipse, outside the paper field.
	area.add_box(WEST+Vector2.LEFT*2,Vector2(1.14,1.36),2.02,0.19)
	area.add_box(EAST+Vector2.RIGHT*2,Vector2(1.14,1.36),2.02,0.19)

func build(low: bool, reduced: bool) -> void:
	name = "OrbitalPavilion"
	_low = low
	_quiet = reduced or low
	var survey := Surface.new()
	shape(survey)
	_parts = Metal.new(low)
	_columns = Wings.columns(WEST,EAST)
	_paving(survey)
	_edge(survey.outline, false)
	for well in survey.islands:
		_edge(well, true)
	_balustrade(survey.outline)
	_clock_walk()
	_orbits(survey)
	_reception()
	_parts.attach(self, &"MeridianBalustrades")
	_sky()
	_eclipse = Eclipse.new()
	add_child(_eclipse)
	_eclipse.build(_parts,low)
	_wings = Wings.new()
	add_child(_wings)
	_wings.build(_parts,low,WEST,EAST,SKIFF,BLOOM)
	_lecterns()
	_parts = null
	advance(0.0)

func advance(seconds: float) -> void:
	var t := 0.0 if _quiet else seconds
	_eclipse.advance(t)
	_wings.advance(t)

## The clock turns the sky by this angle, in radians.
func turn_sky(angle: float) -> void:
	(_dome.material_override as ShaderMaterial).set_shader_parameter(&"turn",angle)

func _sky() -> void:
	var globe := SphereMesh.new()
	globe.radius = 86
	globe.height = 172
	globe.radial_segments = 40
	globe.rings = 20
	var paint := ShaderMaterial.new()
	paint.shader = SKY
	paint.set_shader_parameter(&"detailed", not _low)
	var dome := MeshInstance3D.new()
	dome.name = "SiderealSky"
	dome.mesh = globe
	dome.material_override = paint
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)
	_dome = dome

# Slice at every change in edge slope. In an open strip, successive pairs
# of boundary crossings enclose floor, even through the two holes or a bend
# in the bridge. This avoids overlapping tiles or a hidden rectangular slab.
func _paving(area: Surface) -> void:
	var loops: Array[PackedVector2Array] = [area.outline]
	loops.append_array(area.islands)
	var levels := PackedFloat32Array()
	for path in loops:
		for p in path:
			if not levels.has(p.y):
				levels.append(p.y)
	levels.sort()
	for row in range(1,levels.size()):
		var z0 := levels[row-1]
		var z1 := levels[row]
		if z1 - z0 < 0.0001:
			continue
		var cuts: Array[Vector2] = []
		for path in loops:
			for i in path.size():
				var a := path[i-1]
				var b := path[i]
				if minf(a.y,b.y) > z0 + 0.00001 or maxf(a.y,b.y) < z1 - 0.00001 or absf(b.y-a.y) < 0.00001:
					continue
				var slope := (b.x-a.x)/(b.y-a.y)
				cuts.append(Vector2(a.x+(z0-a.y)*slope,a.x+(z1-a.y)*slope))
		cuts.sort_custom(func(a: Vector2,b: Vector2) -> bool: return a.x+a.y < b.x+b.y)
		for j in range(0,cuts.size(),2):
			var left := cuts[j]
			var right := cuts[j+1]
			var p := Vector3(left.x,0,z0)
			var q := Vector3(right.y,0,z1)
			if right.y-left.y > 0.0001:
				_parts.triangle(p,Vector3(left.y,0,z1),q,Metal.BLUE)
			if right.x-left.x > 0.0001:
				_parts.triangle(p,q,Vector3(right.x,0,z0),Metal.BLUE)
	# Door casings, the full depth of the counter, and the clock stand
	# have their own aprons beyond the player's stop line.
	for at: Vector3 in [Vector3(0,0,-10.55), Vector3(0,0,10.55)]:
		_parts.panel(at,Vector3.BACK*0.55,Vector3.RIGHT*(3.3 if at.z<0 else 9.65),Metal.BLUE)
	var paint := ShaderMaterial.new()
	paint.shader = DECK
	# No hall id of its own: the shared deck then lays soft midnight bands in
	# place of the flat blue venue wash.
	paint.set_shader_parameter(&"venue",9)
	paint.set_shader_parameter(&"stone",Color("1b1d48"))
	paint.set_shader_parameter(&"rim",Color("b57c4c"))
	paint.set_shader_parameter(&"polished",true)
	paint.set_shader_parameter(&"base_roughness",0.3)
	paint.set_shader_parameter(&"base_metallic",0.18)
	paint.set_shader_parameter(&"quiet_light",_quiet)
	if not _low:
		var sheen := ShaderMaterial.new()
		sheen.shader = GLAZE
		sheen.set_shader_parameter(&"still",_quiet)
		paint.next_pass = sheen
	_parts.attach(self,&"CelestialPaving",paint)

func _edge(loop: PackedVector2Array, well: bool) -> void:
	for i in loop.size():
		var prev := loop[i-1]
		var curr := loop[i]
		var a := Vector3(prev.x,0,prev.y)
		var b := Vector3(curr.x,0,curr.y)
		var along := a.direction_to(b)
		var inside := along.cross(Vector3.UP) * (-1.0 if well else 1.0)
		var mid := (a+b)*0.5
		var width := a.distance_to(b)
		# The upper lips lie outside the cleanup outline. The inner line is
		# flush brass inlay, visible as a thin border after a sweep.
		_parts.beam(a-Vector3.UP*0.24,b-Vector3.UP*0.24,0.16,Metal.INK,0.47)
		_parts.beam(a-Vector3.UP*0.43,b-Vector3.UP*0.43,0.19,Metal.BRASS,0.074)
		_parts.panel(mid+inside*0.148+Vector3.UP*0.003,along*width*0.5,
			along.cross(Vector3.UP)*-0.023,Metal.BRASS)
		if well:
			continue
		if absf(mid.x) > 12.5 and _railed(mid):
			_parts.beam(a+Vector3.DOWN*0.50,b+Vector3.DOWN*0.50,0.085,
				Metal.ICE if mid.x < -12.6 else Metal.HONEY,0.041)

# No rail crosses the reception, the north door or the eclipse lectern.
func _railed(mid: Vector3) -> bool:
	return absf(mid.z) != 10 and not (mid.z < -8.4 and mid.x > 3.29 and mid.x <= 5.0)

# The rails follow the survey and meet in mitred corners. The turned posts
# and globe lamps on them are Blender castings, drawn together per colour.
func _balustrade(loop: PackedVector2Array) -> void:
	var count := loop.size()
	var normals: Array[Vector3] = []
	var railed: Array[bool] = []
	for i in count:
		var a := Vector3(loop[i-1].x,0,loop[i-1].y)
		var b := Vector3(loop[i].x,0,loop[i].y)
		normals.append(-a.direction_to(b).cross(Vector3.UP))
		railed.append(_railed((a+b)*0.5))
	var posts := {true:[],false:[]}
	var lamps := {true:[],false:[]}
	for i in count:
		if not railed[i]:
			continue
		var a := Vector3(loop[i-1].x,0,loop[i-1].y)
		var b := Vector3(loop[i].x,0,loop[i].y)
		var outer := (a.x+b.x)*0.5 < -12.6
		var trim := Metal.PEARL if outer else Metal.BRASS
		var next := (i+1)%count
		var from := _mitre(normals[i-1],normals[i]) if railed[i-1] else normals[i]
		var to := _mitre(normals[i],normals[next]) if railed[next] else normals[i]
		a += from*0.058
		b += to*0.058
		for bar: Array in RAIL_BARS:
			_parts.rail(a+Vector3.UP*bar[0],b+Vector3.UP*bar[0],from,to,bar[1],bar[2],trim if bar[3] == Metal.BRASS and bar[0] != 0.39 else bar[3],
				not railed[i-1],not railed[next])
		var steps := ceili(a.distance_to(b)/1.77)
		var axes := Basis(Vector3.UP,atan2(a.z-b.z,b.x-a.x))
		for j in steps:
			var foot := a.lerp(b,float(j)/steps)
			# Where a pier column already stands on the rail line it is the
			# post, and no lamp globe may hang against a column shaft.
			if _near_column(foot,0.25):
				continue
			posts[outer].append(Transform3D(axes,foot))
			if (i+j)%2 == 0 and not _near_column(foot,0.42):
				lamps[outer].append(Transform3D(axes,foot))
		if not railed[next]:
			posts[outer].append(Transform3D(axes,b-a.direction_to(b)*0.06))
	var cast := Metal.meshes(RAILING)
	for outer: bool in [false,true]:
		var suit := "Ice" if outer else "Gold"
		_parts.castings(self,"RailPosts"+suit,cast["Post"+suit],posts[outer])
		_parts.castings(self,"RailLamps"+suit,cast["Lamp"+suit],lamps[outer])

# Sideways direction of a corner cut, long enough to keep both widths.
static func _mitre(a: Vector3, b: Vector3) -> Vector3:
	return (a+b)/(1.0+a.dot(b))

func _clock_walk() -> void:
	# Leave room at the centre of the wind rose for the live gold seal
	# and all four compass needles between it and the boarding post.
	var pad := Vector3(DISC.x,0.003,DISC.y)
	for ring: Vector2 in [Vector2(0.70,0.072),Vector2(0.98,0.027),Vector2(1.11,0.025)]:
		_parts.arc(pad,ring.x,ring.y,Metal.BRASS)
	for i in 48:
		var arm := Basis(Vector3.UP,TAU*i/48)
		var foot := pad+arm.x*0.85
		if i%4 == 0:
			_parts.star(foot,0.093,Metal.EDGE,arm)
		else:
			_parts.panel(foot,arm.x*0.046,-arm.z*0.013,Metal.COPPER)
	# The winding lines lead from each wing past the clock disc. Their
	# curves stop short of the sign's foot and the buried guest key.
	for side: int in [-1,1]:
		var at := Vector3(0,0.003,8)
		var begin := PI if side<0 else -PI*0.5
		_parts.arc(at,1.49,0.071,Metal.BRASS,begin,PI*0.38)
		for i in 9:
			var p := Vector3(side*(2.0+0.76*i),0.003,6.97-0.11*i)
			_parts.star(p,0.077 if i%2 else 0.14,Metal.BRASS)
		var strip := Vector3(side*11.96,0.004,-0.65)
		for x: float in [-0.083,0.083]:
			_parts.panel(strip+Vector3.RIGHT*x,Vector3.BACK*2.64,Vector3.RIGHT*0.018,Metal.EDGE)
		for i in 15:
			_parts.panel(strip+Vector3.BACK*(i-7)*0.35,Vector3.BACK*0.091,Vector3.RIGHT*0.03,
				Metal.ICE if side<0 else Metal.HONEY)

# The orbits the clock's paper falls on, inlaid as thin brass lines. They stop
# at the wells, the rim and the star disc instead of running through them.
func _orbits(area: Surface) -> void:
	for radius: float in Strikes.ORBITS:
		var steps := 180
		for i in steps:
			var a := Vector2.from_angle(TAU*i/steps)*radius
			var b := Vector2.from_angle(TAU*(i+1)/steps)*radius
			var mid := (a+b)*0.5
			if area.bank_distance(mid) < 0.30 or mid.distance_to(DISC) < 1.25 or mid.distance_to(DOCK) < 1.75:
				continue
			var out := mid.normalized()*0.035
			var along := (b-a)*0.5
			_parts.panel(Vector3(mid.x,0.0035,mid.y),Vector3(out.x,0,out.y),Vector3(-along.x,0,-along.y),
				Metal.BRASS)

func _near_column(foot: Vector3, reach: float) -> bool:
	for column in _columns:
		if Vector2(foot.x,foot.z).distance_to(column) < reach:
			return true
	return false

func _reception() -> void:
	# Recess the Hotel, return and shop bays behind their host's real
	# thresholds. There is no rail across the door activations.
	_parts.box(Vector3(0,1.9,11.22),Vector3(19.48,4.04,0.25),Metal.INK)
	for side: int in [-1,1]:
		var centre := Vector3(side*3.72,1.93,11.044)
		_parts.box(centre,Vector3(3.15,3.54,0.17),Metal.BLUE)
		_parts.box(centre-Vector3.BACK*0.096,Vector3(2.98,3.39,0.063),Metal.BRASS)
		_parts.box(centre-Vector3.BACK*0.148,Vector3(2.9,3.29,0.065),Metal.NIGHT)
		# Two different astronomical murals, each over a small vignette.
		var front := centre-Vector3.BACK*0.19
		if side < 0:
			_zodiac(front+Vector3.UP*0.5)
			_eclipse_tapestry(front+Vector3.DOWN*1.05)
		else:
			_planet_chart(front+Vector3.UP*0.5)
			_blueprint(front+Vector3.DOWN*1.05)
		for x: float in [1.86,5.57,9.29]:
			_parts.post(Vector3(x*side,0,10.91),4.61,0.204,Metal.ENAMEL)
		# The rail turns at its last post and runs home to the reception wall.
		var turn := Vector3(side*9.69,0,10.043)
		var home := Vector3(turn.x,0,11.12)
		var out := Vector3.RIGHT*side
		for bar: Array in RAIL_BARS:
			_parts.rail(turn+Vector3.UP*bar[0],home+Vector3.UP*bar[0],out,out,bar[1],bar[2],bar[3],true,true)
	for y: float in [3.96,4.17,4.52]:
		_parts.box(Vector3(0,y,10.94),Vector3(19.6,0.1,0.57),Metal.BRASS)
	_parts.box(Vector3(0,4.28,11.02),Vector3(19.46,0.57,0.42),Metal.BLUE)
	_parts.box(Vector3(0,4.32,10.79),Vector3(18.86,0.049,0.069),Metal.HONEY)

# Mural drawing on the reception panels: every mark faces the room (-Z) and
# each layer stands 5 mm proud of the one behind it.
const TOWARD := Vector3.FORWARD
const MURAL := Basis(Vector3.RIGHT,-PI/2)

func _stroke(a: Vector3, b: Vector3, width: float, dye: Color) -> void:
	var side := a.direction_to(b).cross(Vector3.BACK)*width*0.5
	_parts.quad(a-side,b-side,b+side,a+side,dye)

func _fill(at: Vector3, radii: Vector2, dye: Color, n := 32) -> void:
	for i in n:
		var p := at+Vector3(cos(TAU*i/n)*radii.x,sin(TAU*i/n)*radii.y,0)
		var q := at+Vector3(cos(TAU*(i+1)/n)*radii.x,sin(TAU*(i+1)/n)*radii.y,0)
		_parts.triangle(at,q,p,dye)

func _zodiac(at: Vector3) -> void:
	_fill(at,Vector2.ONE*1.02,Metal.INK,48)
	for radius: float in [0.98,0.78,0.47]:
		_parts.arc(at+TOWARD*0.005,radius,0.03 if radius>0.9 else 0.02,Metal.EDGE,0,TAU,MURAL)
	for k in 12:
		var ray := Vector3(cos(TAU*k/12),sin(TAU*k/12),0)
		_stroke(at+ray*0.47+TOWARD*0.005,at+ray*0.98+TOWARD*0.005,0.018,Metal.BRASS)
		# One house glyph per sign: alternating lit stars and brass moons.
		var mid := Vector3(cos(TAU*(k+0.5)/12),sin(TAU*(k+0.5)/12),0)*0.63+at+TOWARD*0.01
		if k%2 == 0:
			_parts.star(mid,0.11,Metal.HONEY,MURAL)
		else:
			_fill(mid,Vector2.ONE*0.07,Metal.BRASS,14)
			_fill(mid+Vector3(0.03,0.02,0)+TOWARD*0.004,Vector2.ONE*0.058,Metal.INK,14)
	for k in 72:
		var ray := Vector3(cos(TAU*k/72),sin(TAU*k/72),0)
		_stroke(at+ray*(0.9 if k%6 else 0.86)+TOWARD*0.005,at+ray*0.97+TOWARD*0.005,0.008,Metal.EDGE)
	_parts.star(at+TOWARD*0.01,0.4,Metal.EDGE,MURAL)
	_fill(at+TOWARD*0.015,Vector2.ONE*0.13,Metal.HONEY,20)

func _planet_chart(at: Vector3) -> void:
	_fill(at,Vector2(1.3,1.0),Metal.INK,48)
	# Faint chart grid and three dotted orbits behind the ringed world.
	for k in 5:
		var x := (k-2)*0.5
		_stroke(at+Vector3(x,-0.93,0)+TOWARD*0.005,at+Vector3(x,0.93,0)+TOWARD*0.005,0.008,Metal.BLUE)
	for k in 3:
		var y := (k-1)*0.6
		_stroke(at+Vector3(-1.22,y,0)+TOWARD*0.005,at+Vector3(1.22,y,0)+TOWARD*0.005,0.008,Metal.BLUE)
	var tilt := Basis(Vector3(cos(0.32),sin(0.32),0),Vector3.FORWARD,Vector3(-sin(0.32),cos(0.32),0)*0.34)
	for k in 3:
		_parts.arc(at+TOWARD*0.008,0.86+0.16*k,0.012,Metal.EDGE,0,TAU,tilt)
		var moon := tilt.x*cos(1.1+2.2*k)*(0.86+0.16*k)+tilt.z*sin(1.1+2.2*k)*(0.86+0.16*k)
		_fill(at+moon+TOWARD*0.012,Vector2.ONE*(0.05-0.008*k),[Metal.HONEY,Metal.ICE,Metal.MILK][k],12)
	# The far half of the ring, the banded globe, then the near half.
	_parts.arc(at+TOWARD*0.01,0.62,0.13,Metal.BRASS,0,PI,tilt)
	var bands: Array[Color] = [Metal.BLUE,Metal.PEARL,Metal.ENAMEL,Metal.ICE,Metal.ENAMEL,Metal.PEARL,Metal.BLUE]
	for k in bands.size():
		var y0 := -0.42+0.84*k/bands.size()
		var y1 := -0.42+0.84*(k+1)/bands.size()
		for j in 12:
			var u0 := sqrt(maxf(0.0,0.1764-y0*y0))
			var u1 := sqrt(maxf(0.0,0.1764-y1*y1))
			var a := at+TOWARD*0.015
			_parts.quad(a+Vector3(-u0+2*u0*j/12,y0,0),a+Vector3(-u1+2*u1*j/12,y1,0),
				a+Vector3(-u1+2*u1*(j+1)/12,y1,0),a+Vector3(-u0+2*u0*(j+1)/12,y0,0),bands[k])
	_parts.arc(at+TOWARD*0.02,0.62,0.13,Metal.EDGE,PI,PI,tilt)
	_parts.arc(at+TOWARD*0.022,0.62,0.02,Metal.HONEY,PI,PI,tilt)

func _eclipse_tapestry(at: Vector3) -> void:
	_fill(at,Vector2(1.3,0.5),Metal.NIGHT,40)
	for k in 16:
		var ray := Vector3(cos(TAU*k/16),sin(TAU*k/16),0)
		_stroke(at+ray*0.3+TOWARD*0.005,at+ray*(0.46 if k%2 else 0.4)+TOWARD*0.005,0.02,Metal.EDGE)
	_fill(at+TOWARD*0.008,Vector2.ONE*0.28,Metal.HONEY,32)
	_fill(at+Vector3(0.09,0.05,0)+TOWARD*0.013,Vector2.ONE*0.26,Metal.NIGHT,32)
	for k in 9:
		var p := at+Vector3(-1.1+0.275*k,0.32*sin(k*1.7),0)+TOWARD*0.008
		if absf(p.x-at.x) > 0.55:
			_parts.star(p,0.05+0.02*(k%2),Metal.MILK,MURAL)

func _blueprint(at: Vector3) -> void:
	_fill(at,Vector2(1.3,0.5),Metal.BLUE,40)
	for k in 9:
		var x := -1.04+0.26*k
		_stroke(at+Vector3(x,-0.42,0)+TOWARD*0.004,at+Vector3(x,0.42,0)+TOWARD*0.004,0.006,Metal.STEEL)
	var hull := [Vector2(-0.82,0),Vector2(-0.62,0.13),Vector2(-0.1,0.17),Vector2(0.48,0.15),
		Vector2(0.72,0.07),Vector2(0.8,0),Vector2(0.72,-0.07),Vector2(0.48,-0.15),
		Vector2(-0.1,-0.17),Vector2(-0.62,-0.13),Vector2(-0.82,0)]
	for k in range(1,hull.size()):
		var p: Vector2 = hull[k-1]
		var q: Vector2 = hull[k]
		_stroke(at+Vector3(p.x,p.y,0)+TOWARD*0.008,at+Vector3(q.x,q.y,0)+TOWARD*0.008,0.016,Metal.ICE)
	for side: float in [-1.0,1.0]:
		_stroke(at+Vector3(0.3,0.15*side,0)+TOWARD*0.008,at+Vector3(0.55,0.36*side,0)+TOWARD*0.008,0.014,Metal.ICE)
		_stroke(at+Vector3(0.55,0.36*side,0)+TOWARD*0.008,at+Vector3(0.68,0.36*side,0)+TOWARD*0.008,0.014,Metal.ICE)
		_stroke(at+Vector3(0.68,0.36*side,0)+TOWARD*0.008,at+Vector3(0.66,0.08*side,0)+TOWARD*0.008,0.014,Metal.ICE)
	for k in 4:
		_parts.arc(at+Vector3(-0.42+0.22*k,0.02,0)+TOWARD*0.008,0.045,0.012,Metal.ICE,0,TAU,MURAL,16)
	_stroke(at+Vector3(-0.82,-0.3,0)+TOWARD*0.008,at+Vector3(0.8,-0.3,0)+TOWARD*0.008,0.008,Metal.MILK)
	for x: float in [-0.82,0.8]:
		_stroke(at+Vector3(x,-0.34,0)+TOWARD*0.008,at+Vector3(x,-0.26,0)+TOWARD*0.008,0.008,Metal.MILK)
	_parts.star(at+Vector3(1.08,0.3,0)+TOWARD*0.008,0.09,Metal.ICE,MURAL)

func _lecterns() -> void:
	var aims := targets()
	var cast := Metal.meshes(LECTERNS)
	for i in aims.size():
		var target := aims[i]
		var axes := Basis(Vector3.UP,(1-i)*PI*0.5)
		var hub := target-axes.z*0.4-Vector3.UP*1.56
		var light: Color = [Metal.ICE,Metal.HONEY,Color("ef9cffff")][i]
		var title: String = ["LecternIce","LecternHoney","LecternOrchid"][i]
		_parts.cast(self,title,cast[title],Transform3D(axes,hub))
		var plaque := Label3D.new()
		plaque.text = Trials.NAMES[i].to_upper().replace(" ","\n")
		plaque.modulate = Color(light,1.0)
		plaque.font_size = 72
		plaque.pixel_size = 0.0021
		plaque.outline_size = 2
		plaque.double_sided = false
		plaque.position = target
		plaque.basis = axes
		add_child(plaque)
