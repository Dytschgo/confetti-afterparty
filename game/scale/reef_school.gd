extends Node3D
## Near-glass reef fish. One indexed surface, one instance batch and the
## room's simulation clock. Local +X points from the fork to the nose.
## Fish and coral are Blender sculpts (scripts/blender/hero_tidal_reef.py).

const Mould = preload("res://game/scale/maps/mould.gd")
const FISH_KIT := preload("res://assets/props/rebuild/tidal_fish_kit.glb")
const CORAL_KIT := preload("res://assets/props/rebuild/tidal_coral_kit.glb")

const SKIN := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float seconds;
varying vec3 rest;
varying float species;
varying float kind;
varying float weight;
varying float sun;

void vertex() {
	rest = VERTEX;
	species = INSTANCE_CUSTOM.x;
	// tidal_fish_kit.glb: u = species*4 + kind + 0.9*weight. The three
	// sculpted species share one mesh; the other two collapse to a point.
	float code = UV.x;
	float tag = floor((code+0.02)*0.25);
	float local_code = code-tag*4.0;
	kind = floor(local_code+0.02);
	weight = clamp((local_code-kind)/0.9,0.0,1.0);
	if (abs(tag-species) > 0.5) {
		VERTEX = vec3(0.0);
	} else {
		float beat = seconds*INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.z;
		// A travelling body wave, strongest at the tail. The paired fins
		// fold towards the body on the recovery stroke, tips most.
		float aft = max(0.0,0.29-rest.x);
		float wave = sin(beat+4.9*rest.x);
		VERTEX.z += wave*aft*aft*0.24;
		VERTEX.x += aft*aft*aft*wave*wave*0.064;
		if (kind > 1.5 && kind < 2.5) {
			float paddle = sin(beat*0.67);
			VERTEX.z -= weight*sign(rest.z)*0.047*(1.0+paddle);
			VERTEX.y += weight*0.063*cos(beat*0.67);
		}
		if (kind > 0.5 && kind < 1.5) {
			// Median fin rays ripple a little behind the body wave.
			VERTEX.z += weight*0.012*sin(beat*1.3+rest.x*14.0);
		}
	}
	sun = 0.83+rest.y*0.76+0.05*sin(2.4*seconds+rest.x*7.0+INSTANCE_CUSTOM.z);
}

void fragment() {
	vec3 night = vec3(0.035,0.073,0.19);
	vec3 lemon = vec3(1.0,0.86,0.23);
	vec3 pearl = vec3(0.91,1.0,0.96);
	float x = rest.x;
	float y = rest.y;
	float aa = clamp(fwidth(x)+fwidth(y),0.002,0.05);
	vec3 tint;
	if (species < 0.5) {
		// Clownfish with three curved, ink-edged saddle bands.
		float band = min(abs(x-0.225+0.75*y*y),min(abs(x+0.04+0.4*y),abs(x+0.27)));
		tint = mix(pearl,night,smoothstep(0.029-aa,0.029+aa,band));
		tint = mix(tint,vec3(1.0,0.33,0.115),smoothstep(0.048-aa,0.048+aa,band));
	} else if (species < 1.5) {
		// Blue tang with a dark palette mark and a yellow tail.
		tint = vec3(0.16,0.61,1.0);
		float hook = length(vec2(x+0.07,2.35*(y-0.031)));
		float slash = min(abs(hook-0.19)*0.53,abs(y-0.099+x*0.13));
		tint = mix(night,tint,smoothstep(0.04-aa,0.04+aa,slash));
		tint = mix(tint,lemon,smoothstep(-0.27,-0.31,x));
	} else {
		// Butterflyfish: lemon to tangerine, an ink bar through the eye.
		tint = mix(lemon,vec3(1.0,0.49,0.11),smoothstep(-0.16,0.08,y));
		tint = mix(night,tint,smoothstep(0.043-aa,0.043+aa,abs(x-0.29+0.38*(y-0.05))));
		tint = mix(tint,night,0.8*(1.0-smoothstep(0.02-aa,0.02+aa,length(vec2(x+0.12,y-0.1)))));
	}
	tint = mix(tint,pearl,0.75*smoothstep(0.08,0.2,-y));
	if (kind > 0.5 && kind < 2.5) {
		vec3 fin = species < 0.5 ? vec3(1.0,0.49,0.13) : (species < 1.5 ? vec3(0.1,0.3,0.85) : lemon);
		if (species > 0.5 && species < 1.5 && x < -0.28) { fin = lemon; }
		// Ink-edged membranes, translucent towards the tips.
		tint = mix(fin,night,smoothstep(0.82,0.98,weight)*(species < 0.5 ? 1.0 : 0.6));
		if (kind > 1.5) { tint = mix(fin,pearl,weight*0.6); }
	}
	if (kind > 2.5) {
		float rim = 1.0-clamp(abs(dot(NORMAL,VIEW)),0.0,1.0);
		tint = mix(night,vec3(0.95,0.72,0.25),smoothstep(0.55,0.85,rim));
		tint += pearl*pow(max(0.0,dot(NORMAL,normalize(VIEW+vec3(0.0,0.7,0.0)))),24.0);
	}
	// Sculpted relief: a soft key from above plus a pearl rim.
	vec3 up = normalize((VIEW_MATRIX*vec4(0.0,1.0,0.0,0.0)).xyz);
	float key = 0.78+0.3*dot(NORMAL,up);
	float edge = pow(1.0-clamp(abs(dot(NORMAL,VIEW)),0.0,1.0),3.0);
	vec3 lit = min(tint*sun*key+vec3(0.18,0.32,0.36)*edge,vec3(1.0));
	vec3 c = mix(vec3(0.025,0.19,0.30),lit,0.93);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
"""

class Route:
	var origin: Vector3
	var axis: Vector3
	var half_run: float
	var radius: float
	var speed: float
	var count: int
	var size: float
	var species: int

var _routes: Array[Route] = []
var poses: Array[Transform3D] = [] # Dummy cannot read a MultiMesh back.
var _batch := MultiMesh.new()
var _skin := ShaderMaterial.new()
# Coral batch scratch: kit pieces decoded once, then expanded per shelf.
const SHELF_PALETTES := [
	[Color("ff6f96"),Color("ffd1e0")],[Color("ef8a3c"),Color("ffe08a")],
	[Color("a45ee8"),Color("ff9bf2")],[Color("32aeac"),Color("8cffd8")]]
const ROCK := Color("1d4a5e")
var _kit_cache := {}
var _vertices := PackedVector3Array()
var _colours := PackedColorArray()

func setup(low: bool, passage: bool) -> void:
	if passage:
		# The two flooded wells between dry galleries span |x| 2.2..4.8
		# and z -10.8..-6.2. Keep their turns inside those bounds.
		for side: int in [-1,1]:
			_route(Vector3(side*3.5,2.14,-8.5),Vector3.BACK*side,1.07,0.65,0.68,0.66,0 if side>0 else 1)
			_route(Vector3(side*10.76,2.45,-8.0),Vector3.FORWARD*side,3.55,0.81,0.94,0.86,2 if side>0 else 0)
		_route(Vector3(0,2.22,-16.75),Vector3.RIGHT,6.0,0.74,1.15,0.79,1)
	else:
		# North/south panes lie at z ±11 and side panes at x ±13.
		# Stay in the open water between the ribs and the coral.
		_route(Vector3(0,3.12,-12.31),Vector3.RIGHT,8.9,0.55,1.19,1.04,0)
		# The deeper school skirts over the tallest 3.6 m coral tips.
		_route(Vector3(4,4.39,-14.3),Vector3.LEFT,5.8,0.62,0.96,0.84,1)
		_route(Vector3(0,2.48,12.31),Vector3.LEFT,8.9,0.55,1.0,0.88,2)
		# Routes thread opposite windows instead of leaving the whole bank
		# empty while a single file turns at the far end. East and west differ.
		for side: int in [-1,1]:
			_route(Vector3(side*14.29,2.54,-2.52),Vector3.FORWARD*side,1.18,0.57,0.73,0.77,2 if side>0 else 1)
		for side: int in [-1,1]:
			_route(Vector3(side*14.29,2.93,2.52),Vector3.BACK*side,1.26,0.57,0.94,0.82,1 if side>0 else 0)
	_build_foreground(low,passage)
	var shader := Shader.new()
	shader.code = SKIN
	_skin.shader = shader
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.use_custom_data = true
	_batch.mesh = _fish(low)
	var total := 0
	for route in _routes:
		route.count = 3 if low else 5
		total += route.count
	_batch.instance_count = total
	poses.resize(total)
	var index := 0
	for route in _routes:
		for i in route.count:
			# A smaller companion species trails the school.
			var kind := (route.species+1)%3 if i==route.count-1 else route.species
			_batch.set_instance_custom_data(index,Color(kind,10.4+i*0.58,2.27*index,1))
			index += 1
	advance(0.0)
	var school := MultiMeshInstance3D.new()
	school.name = "GlassReefFish"
	school.multimesh = _batch
	school.material_override = _skin
	school.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	school.extra_cull_margin = 0.3
	add_child(school)

func _route(center: Vector3, along: Vector3, run: float, bend: float, speed: float, size: float, species: int) -> void:
	var route := Route.new()
	route.origin = center
	route.axis = along
	route.half_run = run
	route.radius = bend
	route.speed = speed
	route.size = size
	route.species = species
	_routes.append(route)

func advance(elapsed: float) -> void:
	_skin.set_shader_parameter("seconds",elapsed)
	var index := 0
	for route in _routes:
		# Constant-speed straight sections joined by tangent semicircles.
		# Followers take the same turn a body length behind the leader.
		var run := route.half_run
		var half := run*2.0+PI*route.radius
		var lateral := route.axis.cross(Vector3.UP)
		var distance := elapsed*route.speed+0.19*sin(0.83*elapsed+route.species)
		for i in route.count:
			var lag := (i-1)*route.size*1.19
			var d := fposmod(run+distance-lag,half*2.0)
			var sign_side := 1.0 if d<half else -1.0
			if d>=half:
				d -= half
			var angle := maxf(0.0,d-2.0*run)/route.radius
			var heading := sign_side*(route.axis*cos(angle)-lateral*sin(angle))
			var pos := route.origin+sign_side*(route.axis*(minf(d-run,run)+route.radius*sin(angle))+lateral*route.radius*cos(angle))
			var phase := (elapsed-lag/route.speed)*1.07+route.species
			var echelon := (0.0 if i==0 else (1.0 if i%2 else -1.0))
			pos.y += route.size*(0.31*echelon+0.17*sin(phase)+0.056*sin(elapsed*1.83+index))
			heading.y = route.size*(0.182*cos(phase)+0.102*cos(elapsed*1.83+index))/route.speed
			heading = heading.normalized()
			var flank := heading.cross(Vector3.UP).normalized()
			var pose := Basis(heading,flank.cross(heading),flank)
			pose = pose.rotated(heading,0.19*sin(angle)+0.06*sin(phase))
			var size := route.size*(1.0-i*0.067)
			poses[index] = Transform3D(pose.scaled(Vector3.ONE*size),pos)
			_batch.set_instance_transform(index,poses[index])
			index += 1

func _fish(low: bool) -> Mesh:
	# Three sculpted species overlaid in one indexed mesh; see SKIN.
	var kit := FISH_KIT.instantiate()
	var part := kit.find_child("ReefFishTrioLow" if low else "ReefFishTrio",true,false) as MeshInstance3D
	var mesh := part.mesh
	kit.free()
	return mesh

# One additional opaque batch for the close shelves beneath the swimming
# lanes: sculpted reef rock crowned with staghorn, brain, fan, anemone,
# sponge and table corals from tidal_coral_kit.glb, repainted per shelf in
# reef_garden's vertex colours. The tunnel gets smaller clusters below its
# two wells, each rooted in a crag that reaches the sea floor.
func _build_foreground(low: bool, passage: bool) -> void:
	_vertices.clear()
	_colours.clear()
	var kit := CORAL_KIT.instantiate()
	var rng := RandomNumberGenerator.new()
	rng.seed = 29291
	var suffix := "Low" if low else ""
	var shelf := 0
	for side: int in [-1,1]:
		for j: int in [-1,1]:
			var base := Vector3(side*15.94,1.22,3.85*j+side*0.27)
			if passage:
				base = Vector3(side*3.5,0.11,-8.5+j*1.22)
			# Coral heights scale with the shelf: tunnel clusters stay well
			# below the lowest swept fin over the flooded wells.
			var grow := 0.62 if passage else 1.32
			var height := 0.8 if passage else 3.12
			var foot_rock := base-Vector3.UP*height
			if passage:
				# The corridor sits above deep water. Continue each outcrop
				# into the sea floor while staying inside its flooded well.
				var root := Vector3(base.x,-9.08,base.z)
				var bend := Vector3(base.x+side*0.13,-2.84,base.z-j*0.16)
				_tube(root,bend,0.93,0.60,Color("102942"),9)
				_tube(bend-Vector3.UP*0.08,foot_rock+Vector3.UP*0.08,0.61,0.49,Color("14394d"),9)
			_tube(foot_rock,base-Vector3.UP*0.25,0.50,0.42,ROCK,9)
			var palette: Array = SHELF_PALETTES[shelf%SHELF_PALETTES.size()]
			var accent: Array = SHELF_PALETTES[(shelf+2)%SHELF_PALETTES.size()]
			shelf += 1
			# A sculpted reef boulder caps the pillar.
			_place(kit,"ReefRock"+suffix,Transform3D(Basis.from_euler(Vector3(0,side*0.7+j,0))
					.scaled(Vector3(0.86,0.62 if passage else 0.95,0.86)),base),palette,accent)
			var pieces := ["Staghorn","SeaFan","Brain","Anemone","TubeSponge","TableCoral","Anemone"]
			var count := 4 if low else pieces.size()
			for k in count:
				var a := k*2.39996+side*0.6+j
				var reach := 0.10+0.30*sqrt((k+0.5)/count)
				# Spread along the shelf, not towards the glass, so the turning
				# schools keep a clear quarter metre above the outer reef.
				var at := base+Vector3(cos(a)*reach*(0.6 if passage else 0.4)+side*0.06,0.06-0.05*reach,sin(a)*reach)
				var size := grow*rng.randf_range(0.78,1.08)*(0.82 if pieces[k]=="Brain" else 1.0)
				var turn := Basis.from_euler(Vector3(rng.randf_range(-0.12,0.12),rng.randf_range(0,TAU),rng.randf_range(-0.12,0.12)))
				var colours: Array = palette if k%2==0 else accent
				# The ridged brain dome reads the same at its lighter density.
				var piece: String = pieces[k]+("Low" if low or pieces[k]=="Brain" else "")
				_place(kit,piece,Transform3D(turn.scaled(Vector3.ONE*size),at),colours,palette)
	kit.free()
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _vertices
	data[Mesh.ARRAY_COLOR] = _colours
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	_vertices = PackedVector3Array()
	_colours = PackedColorArray()
	var ledge := MeshInstance3D.new()
	ledge.name = "GlassCoral"
	ledge.mesh = mesh
	ledge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://game/scale/reef_garden.gdshader")
	finish.set_shader_parameter("animated",not low)
	ledge.material_override = finish
	add_child(ledge)

## Expand one kit piece into the batch. tidal_coral_kit.glb stores
## u = part + 0.98*t (part 0 rock, 1 coral, 2 glowing tip; t from the
## holdfast to the farthest tip), which becomes a vertex colour here.
func _place(kit: Node, piece: String, pose: Transform3D, colours: Array, rock_tint: Array) -> void:
	if not _kit_cache.has(piece):
		var holder := kit.find_child(piece,true,false) as MeshInstance3D
		var points := PackedVector3Array()
		var codes := PackedFloat32Array()
		if holder != null:
			for surface in holder.mesh.get_surface_count():
				var arrays := Mould.arrays(holder.mesh,surface)
				var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
				var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				if order.is_empty():
					order.resize(corners.size())
					for i in corners.size():
						order[i] = i
				for i in order:
					points.append(corners[i])
					codes.append(uv[i].x if uv.size()==corners.size() else 1.5)
		_kit_cache[piece] = [points,codes]
	# Colours depend only on the piece and its two palettes, so repaint once
	# and let the engine transform the positions natively per placement.
	var key := "%s/%s/%s/%s" % [piece,colours[0].to_html(),colours[1].to_html(),rock_tint[0].to_html()]
	if not _kit_cache.has(key):
		var cached: Array = _kit_cache[piece]
		var codes: PackedFloat32Array = cached[1]
		var body: Color = colours[0]
		var tip: Color = colours[1]
		var lichen: Color = rock_tint[0]
		var paint := PackedColorArray()
		paint.resize(codes.size())
		for i in codes.size():
			var code := codes[i]
			var layer := floorf(code+0.02)
			var t := clampf((code-layer)/0.98,0.0,1.0)
			if layer < 0.5:
				# Reef rock: deep slate, a lichen blush on the upper faces.
				paint[i] = ROCK.darkened(0.25*(1.0-t)).lerp(lichen.darkened(0.45),0.22*t*t)
				paint[i].a = 0.0 # reef_garden's rock grain
			elif layer < 1.5:
				paint[i] = body.darkened(0.42*(1.0-t)).lerp(tip,0.30*t*t)
			else:
				paint[i] = tip.lerp(Color.WHITE,0.25*t)
		_kit_cache[key] = paint
	var points: PackedVector3Array = (_kit_cache[piece] as Array)[0]
	_vertices.append_array(pose*points)
	_colours.append_array(_kit_cache[key])

func _tube(start: Vector3, end: Vector3, r0: float, r1: float, tint: Color, sides: int) -> void:
	var axis := start.direction_to(end)
	var radial := axis.cross(Vector3.RIGHT).normalized()
	for i in sides:
		var a := radial.rotated(axis,TAU*i/sides)
		var b := radial.rotated(axis,TAU*(i+1)/sides)
		var color := tint.darkened(0.17+0.14*a.x)
		color.a = 0.0 # reef_garden's rock grain
		var p := start+a*r0
		var q := start+b*r0
		var u := end+a*r1
		var v := end+b*r1
		for vertex in [p,q,v,p,v,u]:
			_vertices.append(vertex)
			_colours.append(color)
		for vertex in [end,u,v]:
			_vertices.append(vertex)
			_colours.append(tint)
