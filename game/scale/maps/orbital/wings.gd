extends Node3D
## Two routes through the sky. The skiff's launch gates carry the same
## ice and enamel colours as the flight instrument. The open bridge looks
## onto the binary stars and their comet through a curtain of wisteria.
const Metal = preload("res://game/scale/maps/orbital/metalwork.gd")
const Worlds = preload("res://game/scale/orrery_worlds.gd")
const SHUTTLE = preload("res://assets/props/rebuild/orbital_shuttle.glb")
const ARCHES = preload("res://assets/props/rebuild/orbital_arch.glb")
const TERRACE = preload("res://assets/props/rebuild/orbital_carousel_terrace.glb")
const LOTUS = preload("res://assets/props/rebuild/orbital_lotus_planter.glb")
const ORRERY = preload("res://assets/props/rebuild/orbital_orrery_planets.glb")
const GARDEN = preload("res://assets/props/rebuild/orbital_garden.glb")
const IceRocks = preload("res://game/scale/activities/orbital_mesh_ice.gd")
const VIOLET := Color("c893ffff")
const ROSE := Color("f96cbfff")
const LEAF := Color("29646022")
const GIANT := Vector3(-43,10.8,-23)
const SPRING := 2.62
const CORNICE := 5.32
const POLE := 1.94
const FLARE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
void vertex() {
	vec3 centre = (VIEW_MATRIX * MODEL_MATRIX)[3].xyz;
	POSITION = PROJECTION_MATRIX * vec4(centre + VERTEX, 1.);
}
void fragment() {
	vec2 q = UV * 2. - 1.;
	float angle = atan(q.y, q.x + 0.00001);
	float radius = length(q);
	float ray = pow(abs(cos(5. * angle)), 14.);
	float limb = max(0., radius - 0.33);
	float prominence = 0.74 + 0.26 * sin(57. * angle + 4. * sin(9. * angle));
	ALBEDO = tint;
	ALPHA = (0.33 + 0.36 * prominence) * exp(-limb * (12. - 5. * ray))
		* (1. - smoothstep(0.73, 0.99, radius));
}
"""
var _kit: Metal
var _low: bool
var _binary: Node3D
var _comet: Node3D
var _rides: Array[Node3D] = []
var _roses: Array = []
var _violets: Array = []
var _bodies := Worlds.new()
var _sky_time := 0.0

func build(kit: Metal, low: bool, west: Vector2, east: Vector2, skiff: Vector2, bloom: Vector2) -> void:
	name = "Observatories"
	_kit = kit
	_low = low
	_skiff(Vector3(skiff.x,0,skiff.y))
	_ice_belt(Vector3(west.x,0,west.y))
	_kit.attach(self,&"IceBeltPier")
	_crossing()
	var lotus := Metal.meshes(LOTUS)
	_binary_garden(Vector3(east.x,0,east.y), Vector3(bloom.x,0,bloom.y))
	var basin := MeshInstance3D.new()
	basin.name = "LotusBasin"
	basin.mesh = lotus["LotusBasin"]
	basin.transform = Transform3D(Basis.from_scale(Vector3(.96,1,.96)),Vector3(bloom.x,0,bloom.y))
	basin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(basin)
	Metal.repeat(self,"RoseLotuses",lotus["LotusRose"],_roses)
	Metal.repeat(self,"VioletLotuses",lotus["LotusViolet"],_violets)
	_kit.attach(self,&"WisteriaGarden")
	_stars(Vector3(bloom.x,POLE,bloom.y))
	# Two floating terraces drift beyond the west crossing.
	_terrace(Vector3(-33.5,-0.3,13.5),1.12,.35)
	if not _low:
		_terrace(Vector3(-52,-3.5,1.5),.55,-1.1)
	_kit = null

func advance(seconds: float) -> void:
	if seconds != _sky_time:
		_bodies.tick(seconds-_sky_time)
		_sky_time = seconds
	_binary.rotation.y = fposmod(0.28*seconds,TAU)
	for ride in _rides:
		ride.rotation.y = fposmod(0.11*seconds,TAU)
	_comet.position = _flight(0.91+0.05*sin(0.31*seconds))

# Plan position of every slender pier column on both islands, so the court
# parapet never stands a post or hangs a lamp globe against one.
static func columns(west: Vector2, east: Vector2) -> PackedVector2Array:
	var found := PackedVector2Array()
	for i in 8:
		var a := TAU*(i+0.5)/8
		if i != 0 and i != 7:
			found.append(west+Vector2(cos(a),-sin(a))*4.05)
		if i != 3:
			found.append(east+Vector2(cos(-a),-sin(-a))*4.01)
	return found

func _skiff(base: Vector3) -> void:
	# The support shoe and both landing struts sit inside the turntable.
	_kit.turn(base,[Vector2(2.12,-0.92),Vector2(2.12,0.13),Vector2(2.08,0.16),
		Vector2(2.08,0.23),Vector2(2.12,0.26),Vector2(2,0.37),Vector2(0,0.37)],
		[Metal.INK,Metal.STEEL,Metal.ICE,Metal.BLUE,Metal.PEARL,Metal.BLUE],48)
	_kit.arc(base+Vector3.UP*0.375,1.81,0.056,Metal.BRASS)
	_kit.ring(base+Vector3.UP*.401,1.98,.047,.054,Metal.ICE)
	_kit.turn(base,[Vector2(1.54,.37),Vector2(1.47,.51),Vector2(1.46,.578),
		Vector2(1.37,.631),Vector2(0,.631)],[Metal.STEEL,Metal.ENAMEL,Metal.BRASS,Metal.INK],40)
	var model := SHUTTLE.instantiate() as Node3D
	model.position = base+Vector3.UP*.631
	model.rotation.y = -.97
	add_child(model)
	for part in model.find_children("*","MeshInstance3D",true,false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kit.accent(self,model.position+Vector3(-1.15,.78,.923),Color("45dffd"),2.75,1.3)
	# Warm exhaust at both engine bells.
	var flare := Shader.new()
	flare.code = FLARE
	var glow := ShaderMaterial.new()
	glow.shader = flare
	glow.set_shader_parameter(&"tint",Color("ff9a3c"))
	var plume := QuadMesh.new()
	plume.size = Vector2.ONE*.92
	for side: int in [-1,1]:
		var halo := MeshInstance3D.new()
		halo.mesh = plume
		halo.material_override = glow
		halo.position = Vector3(.6*side,.6,1.34)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.extra_cull_margin = 1.0
		model.add_child(halo)

func _terrace(at: Vector3, size: float, turn: float) -> void:
	var model := TERRACE.instantiate() as Node3D
	model.position = at
	model.rotation.y = turn
	model.scale = Vector3.ONE*size
	add_child(model)
	for part in model.find_children("*","MeshInstance3D",true,false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rides.append(model.find_child("Carousel",true,false) as Node3D)

func _ice_belt(pier: Vector3) -> void:
	var giant := _bodies.make(Worlds.ICE,17.64,_low)
	giant.name = "IceGiant"
	giant.position = GIANT
	giant.rotation.z = 0.17
	add_child(giant)
	var plane := Basis(Vector3.BACK,0.17)*Basis(Vector3.RIGHT,0.31)
	for i in 14:
		var radius := 19.87+0.53*i+(1.0 if i>7 else 0.0)
		var dye: Color = [Metal.ICE,Color("629ad9ff"),Metal.MILK,Metal.STEEL][i%4]
		_kit.ring(GIANT,radius,0.11 if i%3 else 0.39,0.048,dye,plane,112)
	var rng := RandomNumberGenerator.new()
	rng.seed = 298711
	var rocks := [[],[],[]]
	for i in (54 if _low else 137):
		var angle := rng.randf_range(-0.33,1.58)
		var axis := plane * Basis(Vector3.DOWN,angle)
		var pos := GIANT+axis*Vector3(rng.randf_range(21.2,27.45),rng.randf_range(-1.4,1.4),0)
		var size := rng.randf_range(0.073,0.59)
		rocks[i%3].append(Transform3D(axis*Basis(Vector3.ONE.normalized(),2.4*i)
			*Basis.from_scale(Vector3(0.62,1.0,0.75)*size),pos))
	# The same cut comets fly past in the Ice Belt trial.
	var frost := ShaderMaterial.new()
	frost.shader = Shader.new()
	frost.shader.code = IceRocks.COMET_SHADER
	var comets := Metal.meshes(IceRocks.ART)
	for i in 3:
		Metal.repeat(self,"IceBelt%d" % (i+1),comets["Comet%d" % (i+1)],rocks[i],frost)
	# The high, open crown frames the planet from the instrument.
	_kit.turn(pier,[Vector2(0.7,-4.12),Vector2(3.07,-1.21),Vector2(3.88,-0.71),
		Vector2(3.88,-0.43),Vector2(3.82,-0.38),Vector2(3.82,-0.04)],
		[Metal.INK,Metal.BLUE,Metal.PEARL,Metal.ICE,Metal.BLUE],32)
	for i in 8:
		var ray := Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+0.5)/8)
		# Leave both spring points over the incoming tube free of piers.
		# The remaining shoes sit behind the perimeter, outside the paper.
		if i != 0 and i != 7:
			var shoe := pier+ray*4.05
			_kit.post(shoe,CORNICE,0.112,Metal.PEARL)
			_kit.beam(shoe+Vector3.UP*CORNICE,pier+ray*3.88+Vector3.UP*CORNICE,0.151,Metal.BRASS)
		for j in 22:
			var a := (PI*0.5)*j/22
			var b := (PI*0.5)*(j+1)/22
			var root := pier+Vector3.UP*CORNICE
			_kit.beam(root+ray*3.89*cos(a)+Vector3.UP*2.42*sin(a),
				root+ray*3.89*cos(b)+Vector3.UP*2.42*sin(b),0.115,Metal.PEARL)
	_kit.ring(pier+Vector3.UP*CORNICE,3.89,0.171,0.271,Metal.ENAMEL)
	_kit.ring(pier+Vector3.UP*(CORNICE-0.15),3.89,0.173,0.043,Metal.ICE)
	_kit.ring(pier+Vector3.UP*(CORNICE+2.32),0.98,0.241,0.148,Metal.BRASS)
	_kit.arc(pier+Vector3.UP*0.003,1.02,0.05,Metal.ICE)
	_kit.star(pier+Vector3.UP*0.003,0.72,Metal.PEARL)
	# A line of luminous flight gates recedes away from the launch pad.
	var axis := Basis(Vector3.FORWARD,PI*0.5)
	for i in 5:
		var centre := pier+Vector3(-4.54-i*3.82,1.73+0.27*i,-0.37*i*i)
		var r := 2.12 if i == 0 else 1.39
		_kit.ring(centre,r,0.11,0.16,Metal.ICE,axis)
		_kit.ring(centre,r+0.21,0.29,0.31,Metal.PEARL if i == 0 else Metal.INK,axis)
		for j in 8:
			var frame := axis * Basis(Vector3.UP,TAU*j/8)
			_kit.box(centre+frame.x*(r+0.16),Vector3(0.38,0.38,0.17),Metal.BRASS,frame)
	_kit.accent(self,pier+Vector3.UP*3.3,Color("8becff"),7.1,1.68)

func _crossing() -> void:
	# Slender blossom arches spring from the outer edges of the 3.4 metre walk:
	# a portal at each mouth and two lighter spans between, open to the sky.
	var source := ARCHES.instantiate() as Node3D
	var portal := (source.find_child("ArchPortal",true,false) as MeshInstance3D).mesh
	var slim := (source.find_child("ArchSlim",true,false) as MeshInstance3D).mesh
	for i in 4:
		var arch := MeshInstance3D.new()
		arch.name = "TransferArch%d" % i
		arch.mesh = portal if i == 0 or i == 3 else slim
		arch.position = Vector3(-13.5-2.05*i,0,-1)
		arch.rotation.y = PI*0.5
		arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(arch)
	source.free()
	for side: int in [-1,1]:
		var ray := Vector3(0,.866,.5*side)
		var point := Vector3(-13.5,SPRING,-1)+ray*1.778
		_kit.beam(point,point+Vector3.LEFT*6.15,.042,Metal.BRASS)
		_kit.panel(Vector3(-16.575,0.004,-1+side*1.37),Vector3.BACK*0.046,Vector3.RIGHT*3.075,Metal.ICE)
	_kit.attach(self,&"TransferArches")

func _binary_garden(pier: Vector3, base: Vector3) -> void:
	var cast := Metal.meshes(GARDEN)
	_kit.cast(self,"FountainPedestal",cast["FountainPedestal"],Transform3D(Basis.IDENTITY,base+Vector3.UP*POLE))
	# Three ranks of blossoms mound from the rim towards the armillary post.
	for ring: Array in [[13,1.14,0.57,0.78],[9,0.70,0.66,1.0],[5,0.36,0.80,0.86]]:
		for j in int(ring[0]):
			var axes := Basis(Vector3.UP,TAU*(j+0.5*int(ring[0]>8))/int(ring[0]))
			var size := float(ring[3])*(1.0+0.13*cos(j*3.9))
			_lotus(base+axes.x*float(ring[1])+Vector3.UP*float(ring[2]),axes,size,
					ROSE if (j+int(ring[0]))%3 else VIOLET)
	_kit.accent(self,base+Vector3.UP*2.05,Color("ea95ff"),4.68,1.5)

	# The same drifting rock carries the tea deck and, unscaled, the outlying
	# garden. The pavilion leaves the bay on the incoming bridge open.
	_kit.cast(self,"TeaRock",cast["IslandRock"],Transform3D(Basis.from_scale(Vector3(1.66,1.3,1.66)),pier))
	_kit.cast(self,"TeaPavilion",cast["TeaPavilion"],Transform3D(Basis.IDENTITY,pier))
	var trees: Array[Vector3] = []
	for side: int in [-1,1]:
		# Trunks are outside the rail. Only branches above the visitor's
		# head reach back over the floating island.
		trees.append(pier+Vector3(0.84,-0.14,side*4.16))
		_kit.cast(self,"Wisteria%d" % trees.size(),cast["Wisteria"],
			Transform3D(Basis.from_scale(Vector3(1,1,side)),trees[-1]))
	for i in 8:
		if i == 3:
			continue
		var arm := Basis(Vector3.UP,-(i+0.5)*TAU/8)
		# Keep the guard against the deck's edge. Plants sit in a trough
		# outside it, set back from the entire sweep of the bridge mouth.
		if i != 4:
			for j in 5:
				var axes := arm * Basis(Vector3.UP,(j-2)*0.097)
				var bed := pier+axes.x*4.22
				if trees.any(func(tree: Vector3) -> bool: return tree.distance_to(bed) < 0.62):
					continue
				_flower(bed,axes,0.79+0.17*cos(i+j),ROSE if j%2 else VIOLET)
	_kit.ring(pier-Vector3.UP*0.09,4.17,0.48,0.15,Metal.BLUE)
	_kit.ring(pier-Vector3.UP*0.04,4.42,0.045,0.08,Metal.BRASS)
	_kit.arc(pier+Vector3.UP*0.003,1.01,0.051,Metal.BRASS)
	_kit.star(pier+Vector3.UP*0.003,0.66,Metal.EDGE)
	_kit.accent(self,pier+Vector3.UP*3.41,Color("ffc092"),7.64,2.01)
	# An outlying garden fragment and its armillary form the silhouette
	# behind the curved bridge. No false entrance or broken walkway.
	var ledge := Vector3(17.4,1.09,-17.55)
	for part: String in ["IslandRock","IslandGarden"]:
		_kit.cast(self,part,cast[part],Transform3D(Basis.IDENTITY,ledge))
	for i in 13:
		var ray := Basis(Vector3.UP,TAU*i/13)
		_flower(ledge+ray.x*2.15,ray,0.88,VIOLET)

# A raised stem carries each sculpted blossom. Blossoms are drawn together.
func _flower(at: Vector3, axes: Basis, size: float, dye: Color) -> void:
	var head := at+Vector3.UP*size*0.3
	_kit.beam(at,head,0.033,LEAF)
	_lotus(head,axes,size*0.92,dye)

func _lotus(at: Vector3, axes: Basis, size: float, dye: Color) -> void:
	var place := Transform3D(axes*Basis.from_scale(Vector3.ONE*size),at)
	if dye == ROSE:
		_roses.append(place)
	else:
		_violets.append(place)

func _crystal(point: Vector3, axes: Basis, size: float, dye: Color) -> void:
	var tip := point+axes.y*size
	var bottom := point-axes.y*size*1.14
	var a := point+axes.x*size*0.69
	for j in 5:
		var b := point+axes*Vector3.RIGHT.rotated(Vector3.DOWN,(j+1)*TAU/5)*size*0.69
		_kit.triangle(a,tip,b,dye if j%2 else dye.darkened(0.23))
		_kit.triangle(a,b,bottom,dye.darkened(0.34))
		a = b

func _flight(t: float) -> Vector3:
	return Vector3(14,2,-17).bezier_interpolate(Vector3(31,3,-27),
		Vector3(17,14,-18),Vector3(45,16,-20),t)

func _stars(mount: Vector3) -> void:
	# The two close stars sit over the planted well. Their distant
	# counterparts are the same plasma surfaces as the playable trial.
	# Sculpted in Blender: a banded amber gas giant with its ring and moons
	# and a ringed ice world, on brass arms inside two engraved zodiac rings
	# at the same tilts and radii (hero_collection07_fixes.py).
	var orrery := MeshInstance3D.new()
	orrery.name = "BinaryArmillary"
	orrery.mesh = Metal.meshes(ORRERY)["BinaryArmillary"]
	orrery.position = mount
	orrery.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(orrery)
	_binary = orrery
	var flare := Shader.new()
	flare.code = FLARE
	for i in 2:
		var radius := 2.78 if i == 0 else 1.91
		var body := _bodies.make(Worlds.SUN if i == 0 else Worlds.BLUE,radius,_low)
		body.name = "AmberStar" if i == 0 else "BlueStar"
		body.position = Vector3(25,11.9,-24.2) if i == 0 else Vector3(39.4,7.7,-20.2)
		add_child(body)
		# The opaque sphere and garden arches mask the rear corona.
		var veil := ShaderMaterial.new()
		veil.shader = flare
		veil.set_shader_parameter(&"tint",Color("ff8d43") if i == 0 else Color("43baff"))
		var plane := QuadMesh.new()
		plane.size = Vector2.ONE*radius*6.0
		var halo := MeshInstance3D.new()
		halo.mesh = plane
		halo.material_override = veil
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.extra_cull_margin = radius*3.0
		body.add_child(halo)
	for i in 92:
		var point := _flight(float(i)/92)
		_crystal(point,Basis.IDENTITY,0.036+0.047*(i%4)/3,Metal.ICE)
		if not _low and i < 80:
			var angle := i*1.68
			_crystal(point+Vector3(0,sin(angle),cos(angle))*0.175,Basis.IDENTITY,0.026,Metal.MILK)
	_kit.attach(self,&"CometTrail")
	_kit.orb(Vector3.ZERO,0.217,Metal.MILK)
	_kit.turn(Vector3.ZERO,[Vector2(0,-2.9),Vector2(0.134,-0.091),Vector2(0,0.081)],
		[Metal.ICE,Metal.MILK],10,Basis(Vector3.FORWARD,PI*0.5))
	_comet = _kit.attach(self,&"GardenComet")
