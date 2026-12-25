extends RefCounted
## Snow rolls down from a ring of modelled peaks to a chalet shore. There
## is parallax from the lake windows all the way up to the roof lantern.
## Alpine golden hour: a low gold sun, rose horizon and lavender zenith,
## with alpenglow on the snow and a warm pink-lavender ambient fill.
const Craft = preload("res://game/scale/maps/winter/craft.gd")
const Nursery = preload("res://game/scale/maps/winter/nursery.gd")
const UP := Vector3.UP
const SKY := """
shader_type spatial;
render_mode unshaded, cull_front;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 ray = normalize(world - CAMERA_POSITION_WORLD);
	vec3 sun = normalize(vec3(-0.81,0.13,-0.47));
	float dusk = max(0.0,dot(ray,sun));
	float h = smoothstep(0.04,0.95,ray.y);
	// Warm pink-lavender dusk: a deep rose band, a peach glow under the sun
	// and a soft violet zenith seen through the conservatory glass.
	vec3 rose = mix(vec3(0.98,0.55,0.64),vec3(1.0,0.74,0.50),dusk*dusk);
	vec3 blush = mix(vec3(0.90,0.60,0.80),vec3(1.0,0.70,0.66),dusk);
	vec3 zenith = mix(vec3(0.70,0.56,0.88),vec3(0.36,0.28,0.62),h);
	vec3 sky = mix(rose,blush,smoothstep(0.03,0.20,ray.y));
	sky = mix(sky,zenith,smoothstep(0.14,0.56,ray.y));
	vec2 p = ray.xz / max(0.16,ray.y) * 2.7;
	float cloud = sin(p.y*1.7 + 0.74*sin(p.x*1.25)) + 0.44*sin(p.x*2.7+p.y*4.6)
		+ 0.28*cos(p.y*13.0 + p.x*3.0);
	float edge = smoothstep(0.58,0.94,cloud) * (1.0-smoothstep(0.69,1.0,ray.y));
	vec3 lit = mix(vec3(1.0,0.66,0.66),vec3(0.96,0.76,0.92),h);
	sky = mix(sky,mix(lit,vec3(1.0,0.86,0.62),pow(dusk,3.0)),0.58*edge);
	sky += vec3(1.0,0.60,0.34)*(0.26*pow(dusk,16.0)+0.42*pow(dusk,96.0));
	sky += vec3(0.85,0.66,0.40)*smoothstep(0.99905,0.99935,dusk);
	ALBEDO = OUTPUT_IS_SRGB ? sky : pow(sky,vec3(2.2));
}
"""
const SNOW := Color("ffe9ee")
const BLUE := Color("b3a6db")
const ROCK := Color("5a5a8c")
const CHALETS := preload("res://assets/props/rebuild/winter_chalet_kit.glb")
var _c: Craft
var _garden: Nursery

func build(parent: Node3D, craft: Craft, garden: Nursery, water: ShaderMaterial) -> void:
	_c = craft
	_garden = garden
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 135.0
	sphere.height = 270.0
	sphere.radial_segments = 32
	sphere.rings = 16
	dome.mesh = sphere
	dome.name = "ApricotSky"
	dome.material_override = Craft.paint(SKY)
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(dome)
	golden_hour(parent)
	# The glasshouse stands on a pier above the lake. The continuous water
	# surface is visible down past the rail, including around both side bays.
	var lake := -UP*1.54
	_c.panel(lake,Vector3.BACK*82.0,Vector3.RIGHT*82.0,Color("8a7fba"))
	_c.attach(parent,"MirrorLake",water)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7477
	var peaks := 24 if _c.low else 38
	for i in peaks:
		var angle := TAU*i/peaks
		var d := Craft.radial(angle)
		var center := d*rng.randf_range(66.0,85.0)-UP*4.0
		var height := rng.randf_range(16.0,33.0)+4.0*sin(5.0*angle)
		_peak(center,height,angle,rng)
	var houses := Craft.kit_meshes(CHALETS,"Chalet",3)
	# A much lower overlapping chain closes the saddles between summits.
	for i in 32:
		var a := TAU*i/32.0
		var d := Craft.radial(a)
		var base := d*(57.5+3.5*cos(a*5.0))
		_c.orb(base-UP*3.8,Vector3(14.0,7.4+3.4*cos(a*7.0),14.0),ROCK,Basis(UP,a),8)
		var bank := d*(40.0+2.3*sin(3.0*a))
		_c.orb(bank-UP*2.7,Vector3(8.1,3.15,10.0),BLUE.lightened(0.34),Basis(UP,-a),9)
		if i%3==0 or i%7==0:
			var house := MeshInstance3D.new()
			house.name = "AlpineChalet%d" % i
			house.mesh = houses[i % houses.size()]
			house.transform = Transform3D(Basis.looking_at(d,UP).scaled(
				Vector3.ONE*rng.randf_range(0.74,1.25)),bank-d*0.6+UP*0.22)
			house.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(house)
		for j in (4 if _c.low else 9):
			var tree := d*rng.randf_range(40.8,47.6)+UP.cross(d)*rng.randf_range(-4.7,4.7)
			garden.pine(tree-UP*0.88,rng.randf_range(4.5,10.8),rng.randf_range(0.0,TAU))
	_c.attach(parent,"SnowValley")
	# Closer drifts and firs frame the ends of the lake without occluding
	# the clear prospect due west or through the citrus lookout.
	for i in 14:
		var a := TAU*(i+0.25)/14.0
		if absf(sin(a))<0.31:
			continue
		var d := Craft.radial(a)
		var at := Vector3(29.0*d.x,-1.88,23.3*d.z)
		_c.orb(at,Vector3(4.28,1.0,3.64),SNOW,Basis(UP,a),8)
		garden.pine(at+UP*0.75,5.7+1.65*cos(4.6*a),a)
		garden.pine(at+UP*0.64+UP.cross(d)*2.10,3.5+sin(13.1*a),a*3.9)
	_c.attach(parent,"LakeIslets")

func _peak(base: Vector3, height: float, yaw: float, rng: RandomNumberGenerator) -> void:
	var summit := base+UP*height+Vector3.RIGHT*rng.randf_range(-3.2,3.2)
	var edge := Vector3.ZERO
	var snowline := Vector3.ZERO
	var first_edge := Vector3.ZERO
	var first_snow := Vector3.ZERO
	for j in 13:
		var d := Craft.radial(yaw+TAU*j/12.0)
		var next := base+d*rng.randf_range(15.0,30.0)
		var snow := next.lerp(summit,rng.randf_range(0.46,0.79))+d*1.46
		if j==0:
			first_edge = next
			first_snow = snow
		else:
			if j==12:
				next = first_edge
				snow = first_snow
			var face := 0.5+0.5*cos(yaw+j*PI/6.0+0.25)
			_c.tri(edge,snowline,next,ROCK.lerp(BLUE,0.68*face))
			_c.tri(next,snowline,snow,ROCK.lerp(BLUE,0.26+0.62*face))
			_c.tri(snowline,summit,snow,BLUE.lerp(SNOW,face))
		edge = next
		snowline = snow

## The shared rig (rooms.gd) adds its environment and lights after the map
## is furnished. Once they exist, warm them to the same dusk: pink-lavender
## ambient, a low gold sun, and fills nudged towards rose and amber.
static func golden_hour(map: Node3D) -> void:
	var id := map.get_instance_id()
	var warm := func() -> void:
		var here := instance_from_id(id) as Node3D
		if not here:
			return
		var rig := here.get_parent()
		if rig==null or not rig.has_method("contains_player"):
			return
		var air: Environment
		var sun: DirectionalLight3D
		for child: Node in rig.get_children():
			var world := child as WorldEnvironment
			var lamp := child as Light3D
			if world and world.environment:
				air = world.environment
				world.environment.ambient_light_color = Color("f3d3ea")
				world.environment.background_color = Color("6f5c9e")
			elif lamp is DirectionalLight3D:
				sun = lamp
				lamp.light_color = Color("ffc78f")
			elif lamp:
				lamp.light_color = lamp.light_color.lerp(Color("ffc9b4"),0.45)
		if here.get("thaw"):
			here.thaw.light(air,sun)
	warm.call_deferred()
