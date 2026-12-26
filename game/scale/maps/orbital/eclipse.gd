extends Node3D
## The theatre behind the north door. The existing live star clock hangs
## from the left crossbar. Its winding animation stays with OrbitalClock.
const Metal = preload("res://game/scale/maps/orbital/metalwork.gd")
const Worlds = preload("res://game/scale/orrery_worlds.gd")
const ORRERY = preload("res://assets/props/rebuild/orbital_orrery.glb")
const DOME = preload("res://assets/props/rebuild/orbital_dome.glb")
const LIBRARY = preload("res://assets/props/rebuild/orbital_library.glb")
const CRANK = preload("res://assets/props/rebuild/orbital_crank.glb")
const RAILING = preload("res://assets/props/rebuild/orbital_balustrade.glb")
const DIAL := Vector3(7.26,5.68,-13.38)
const DIAL_SCALE := 0.64
const AXES := Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN)
const WOOD := Color("592f3022")
const CEDAR := Color("92514722")
const CORONA := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float flame = 0.5 + 0.23*sin(77.*a + 2.*sin(27.*a)) + 0.16*sin(182.*a) + 0.11*sin(45.*a);
	float tongue = pow(max(0.,cos(9.*a + sin(a*16.))), 12.);
	float h = max(0., r - 0.47);
	float rim = (1.-smoothstep(0.455, 0.515, r));
	float light = exp(-h * (12. - 5.*flame - 2.*tongue)) * (1.-smoothstep(0.82, 0.98, r));
	vec3 heat = mix(vec3(0.99,0.33,0.034), vec3(1.,0.85,0.38), rim);
	ALBEDO = OUTPUT_IS_SRGB ? heat : pow(heat, vec3(2.2));
	ALPHA = min(1., light * (0.65 + 0.69*flame) + rim);
}
"""
var _kit: Metal
var _low: bool
var _carriage: Node3D

func build(kit: Metal, low: bool) -> void:
	name = "EclipseTheatre"
	_kit = kit
	_low = low
	_rotunda()
	_gear(Vector3(7.20,1.24,-12),0.64,18)
	_gear(Vector3(8.37,2.20,-12),0.86,24)
	_gear(Vector3(8.45,0.84,-12),0.50,14)
	# The moon's crank stands on a fluted extension above the shelf.
	var foot := DIAL+Vector3(-1.90,-5.24,2.23)*DIAL_SCALE
	_kit.post(Vector3(foot.x,0,foot.z),foot.y,0.17,Metal.ENAMEL)
	_kit.attach(self,&"CopperRotunda")
	_ephemeris()
	_model(DOME)
	_model(LIBRARY)
	_planets()
	_kit.accent(self,DIAL+Vector3.BACK*2.2,Color("ff9240"),6.8,2.4)
	_kit = null

func advance(seconds: float) -> void:
	_carriage.rotation.y = fposmod(seconds*0.084,TAU)

# The vault itself is a closed Blender casting; these are its bearings.
func _rotunda() -> void:
	for side: int in [-1,1]:
		var x := 1.14+8.86*side
		_kit.box(Vector3(x,8.19,-12.98),Vector3(0.74,0.34,6.85),Metal.COPPER)
		for z: float in [-15.97,-9.92]:
			_kit.post(Vector3(x,0,z),8.28,0.32,Metal.PEARL)
			_kit.beam(Vector3(x,6.8,z),Vector3(x-1.86*side,11.66,z),0.089,Metal.BRASS)
	# Full bearing shelf beneath the theatre, setback from the parapet.
	_kit.box(Vector3(1.14,-0.46,-12.98),Vector3(18.85,0.84,7.11),Metal.INK)
	_kit.box(Vector3(1.14,-0.58,-9.41),Vector3(18.92,0.092,0.12),Metal.BRASS)
	_kit.box(Vector3(4.15,-0.26,-9.16),Vector3(1.73,0.48,1.45),Metal.BLUE)
	# The host clock hangs at z=-9.75. The entire arch, including its
	# luminous inner band, sits behind both the mechanism and the casing.
	var spring := Vector3(0,3.976,-11.29)
	var lamp: Mesh = Metal.meshes(RAILING)["LampGold"]
	for side: int in [-1,1]:
		_kit.post(Vector3(side*1.93,0,-10.94),4.07,0.196,Metal.ENAMEL)
		_kit.post(Vector3(side*2.21,0,-11.32),4.12,0.146,CEDAR)
		_kit.cast(self,"ArchLamp%d" % side,lamp,Transform3D(Basis.IDENTITY,spring+Vector3(side*2.21,0,-.03)))
		_kit.beam(spring+Vector3(side*2.21,0,-.03),spring+Vector3(side*2.21,.90,-.03),.102,Metal.BRASS)
	_kit.box(spring,Vector3(4.366,.195,.51),WOOD)
	_kit.box(spring+Vector3(0,.104,.19),Vector3(4.49,.052,.149),Metal.BRASS)
	var count := 20 if _low else 36
	for i in count:
		var a := PI*i/count
		var b := PI*(i+1)/count
		var u := Vector3(cos(a),1.39*sin(a),0)
		var v := Vector3(cos(b),1.39*sin(b),0)
		for r: float in [1.83,2.16]:
			var p := spring+u*r
			var q := spring+v*r
			_kit.beam(p,q,.332,WOOD,.182)
			_kit.beam(p+Vector3.BACK*.172,q+Vector3.BACK*.172,.078,Metal.BRASS)
		_kit.beam(spring+u*1.966,spring+v*1.966,.044,Metal.HONEY)
		if i%2==0:
			_kit.beam(spring+u*1.81,spring+u*2.19,.075,Metal.BRASS)
			_kit.orb(spring+u*2.16+Vector3.BACK*.209,.066,Metal.MILK,8)
	# Backing for the lit study alcove seen through the door reveal.
	_kit.box(Vector3(0,1.961,-11.681),Vector3(3.82,3.952,.17),WOOD)

func _ephemeris() -> void:
	var dial := Node3D.new()
	dial.position = DIAL
	dial.scale = Vector3.ONE*DIAL_SCALE
	add_child(dial)
	# The lacquer disc, inset constellations and an external tooth ring
	# are all modelled in front of the vault, behind the eclipse sphere.
	_kit.turn(Vector3.ZERO,[Vector2(0,-0.39),Vector2(4.54,-0.39),Vector2(4.54,0.02),
		Vector2(4.44,0.12),Vector2(0,0.12)],[Metal.INK,Metal.COPPER,Metal.BRASS,Metal.NIGHT],80,AXES)
	for mark: Vector2 in [Vector2(4.38,0.14),Vector2(4.08,0.055),Vector2(3.62,0.054),
			Vector2(3.00,0.026),Vector2(2.18,0.042)]:
		_kit.ring(Vector3.BACK*0.16,mark.x,mark.y,0.135,Metal.BRASS,AXES,80)
	for i in 72:
		var frame := AXES*Basis(Vector3.UP,TAU*i/72)
		var face := Vector3.BACK*0.136
		_kit.box(frame.x*4.60,Vector3(0.29,0.36,0.211),Metal.BRASS,frame)
		_kit.panel(face+frame.x*4.20,frame.x*0.068,-frame.z*0.019,Metal.EDGE)
		if i%3 == 0:
			_kit.panel(face+frame.x*2.84,frame.x*0.78,-frame.z*0.013,Metal.BRASS)
			_kit.star(face+frame.x*3.86,0.151 if i%6 else 0.232,Metal.HONEY,frame)
		elif not _low:
			var node := face+frame.x*(3.27+0.19*sin(2.45*i))
			_kit.star(node,0.052,Metal.MILK,frame)
			_kit.beam(node,face+frame.x*3.62,0.013,Metal.BRASS)
	# A shallow luminous annulus sits behind real relief on the moon.
	# From either crossing, the bright crescent changes with parallax.
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = CORONA
	var plate := QuadMesh.new()
	plate.size = Vector2.ONE*7.52
	var annulus := MeshInstance3D.new()
	annulus.name = "SolarCorona"
	annulus.mesh = plate
	annulus.material_override = material
	annulus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	annulus.position = Vector3(0.11,0.055,0.302)
	dial.add_child(annulus)
	var moon := Worlds.new().make(Worlds.MOON,1.637,_low)
	moon.name = "EclipsingMoon"
	moon.position = Vector3(-0.14,-0.083,0.54)
	dial.add_child(moon)
	var crank := Vector3(-0.14,-0.42,2.23)
	_kit.cast(dial,"EclipseCrank",Metal.meshes(CRANK)["EclipseCrank"],Transform3D(Basis.IDENTITY,crank))
	_kit.attach(dial,&"EclipsePlate")

func _gear(hub: Vector3, radius: float, teeth: int) -> void:
	_kit.ring(hub,radius*0.88,radius*0.157,0.146,Metal.BRASS,AXES,teeth*2)
	for i in teeth:
		var axes := AXES*Basis(Vector3.UP,TAU*i/teeth)
		_kit.box(hub+axes.x*radius*0.983,Vector3(0.12,0.134,0.122),Metal.BRASS,axes)
	for i in 8:
		var dir := Vector3.RIGHT.rotated(Vector3.BACK,i*PI/4)
		_kit.beam(hub,hub+dir*radius*0.81,0.075,Metal.COPPER)
	_kit.turn(hub,[Vector2(0.108,-1.18),Vector2(0.108,-0.084),Vector2(0.207,-0.084),
		Vector2(0.207,0.094),Vector2(0.153,0.154),Vector2(0,0.154)],
		[Metal.COPPER,Metal.BRASS,Metal.BRASS,Metal.EDGE,Metal.COPPER],16,AXES)

# Sculpted in hall coordinates: the dome, the library gallery and the study.
func _model(scene: PackedScene) -> void:
	var model := scene.instantiate() as Node3D
	add_child(model)
	for part in model.find_children("*","MeshInstance3D",true,false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _planets() -> void:
	var model := ORRERY.instantiate() as Node3D
	model.position = Vector3(-5.49,4.08,-11.22)
	add_child(model)
	_carriage = model.find_child("LibraryOrrery",true,false) as Node3D
	for part in model.find_children("*","MeshInstance3D",true,false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kit.accent(self,model.position+Vector3.UP*2.442,Color("ffba54"),5.38,1.72)
