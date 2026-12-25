extends Node3D
## A sunken Art-Deco liner beyond the adult and calf circuits, bow raised
## towards the north-west so the east viewport, the roof glass and the
## wing panorama all read its lit grand saloon, raked funnel and reef.
## A yellow research submersible hovers outside the east glass with its
## searchlight on. Both are Blender sculpts (scripts/blender/hero_tidal_reef.py).
const Batch = preload("res://game/scale/maps/tidal/brasswork.gd")
const LINER := preload("res://assets/props/rebuild/tidal_shipwreck.glb")
const SUB := preload("res://assets/props/rebuild/tidal_submersible.glb")
const COOL := Color("71e8ff")
# Whale orbits stay inside r <= 25.4 m plus their fins. The nearest hull
# plate is ~31 m out after the list, the stern mound ~45 m, all inside the
# 62 m open-water drum.
const LINER_AT := Vector3(36.0,-2.2,-2.0)
const LINER_TILT := Vector3(0.08,0.30,0.12)
# Searchlight: from the lamp lens forward and a little down, in pod space.
const LAMP := Vector3(0.0,0.62,0.40)
const BEAM := Vector3(0.0,-0.22,1.0)
var _survey := Node3D.new()
var _still := false
var _low := false

func setup(low: bool, reduced: bool) -> void:
	name = "SunkenGrand"
	_low = low
	_still = reduced
	var ship := LINER.instantiate() as Node3D
	ship.name = "ListingLiner"
	ship.position = LINER_AT
	ship.rotation = LINER_TILT
	add_child(ship)
	_quiet(ship)
	if not low:
		# Warm spill from the saloon arches and the breach, so the hull
		# reads against the blue even through the haze.
		var spills := {"BreachSpill":Vector3(30.2,2.2,-1.0),"SaloonSpill":Vector3(30.0,8.6,-5.0)}
		for title: String in spills:
			var glow := OmniLight3D.new()
			glow.name = title
			glow.position = spills[title]
			glow.light_color = Color("ffc070")
			glow.light_energy = 2.2
			glow.omni_range = 9.0
			glow.omni_attenuation = 1.2
			glow.shadow_enabled = false
			add_child(glow)
	_survey.name = "Bathyscaphe"
	add_child(_survey)
	_submersible()
	_shafts()

func advance(seconds: float) -> void:
	var t := 0.0 if _still else seconds
	_survey.position = Vector3(16.05,3.88+0.12*sin(0.69*t),0.26+0.73*sin(t*0.28))
	_survey.rotation = Vector3(0.04*cos(t*0.56),-0.45+0.11*sin(t*0.23),0.067*sin(t*0.48))

func _quiet(prop: Node) -> void:
	for mesh in prop.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _submersible() -> void:
	var pod := SUB.instantiate() as Node3D
	pod.name = "ResearchSubmersible"
	_survey.add_child(pod)
	_quiet(pod)
	# A soft additive cone reads as the volumetric searchlight beam.
	var axis := BEAM.normalized()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.10
	cone.bottom_radius = 1.25
	cone.height = 5.2
	cone.radial_segments = 20
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var beam := MeshInstance3D.new()
	beam.name = "Searchlight"
	beam.mesh = cone
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# CylinderMesh runs along +Y; turn it onto the beam with its tip at the lens.
	var basis := Basis(Quaternion(Vector3.DOWN,axis))
	beam.transform = Transform3D(basis,LAMP+axis*(cone.height*0.5))
	var rays := ShaderMaterial.new()
	rays.shader = Shader.new()
	rays.shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
varying float along;
void vertex() {
	along = clamp(0.5-VERTEX.y/5.2,0.0,1.0);
}
void fragment() {
	float edge = pow(clamp(abs(dot(NORMAL,VIEW)),0.0,1.0),1.6);
	ALBEDO = vec3(1.0,0.93,0.72);
	ALPHA = 0.20*edge*(1.0-along)*(1.0-along);
}
"""
	beam.material_override = rays
	_survey.add_child(beam)
	if not _low:
		var spot := SpotLight3D.new()
		spot.name = "SearchlightLamp"
		spot.transform = Transform3D(Basis.looking_at(axis,Vector3.UP),LAMP)
		spot.light_color = Color("fff0c8")
		spot.light_energy = 3.0
		spot.spot_range = 10.0
		spot.spot_angle = 16.0
		spot.shadow_enabled = false
		_survey.add_child(spot)

func _shafts() -> void:
	# Keep all shafts beyond the dry walk. The silhouettes and the deck
	# occlude them normally, including on the cheaper static preset.
	var shaft := Batch.new()
	for i in (5 if _low else 10):
		var left := i%2==0
		var base := Vector3(-18 if left else 28,-1.80,-16.0+i*3.28)
		var high := base+Vector3(4.2,24,-2.1)
		shaft.post(base,high,2.15+0.45*sin(i),COOL,10,0.32)
	var rays := ShaderMaterial.new()
	rays.shader = Shader.new()
	rays.shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
void fragment() {
	float edge = pow(max(0.0,dot(VIEW,NORMAL)),2.0);
	float depth = smoothstep(-1.8,10.0,(INV_VIEW_MATRIX*vec4(VERTEX,1.0)).y);
	ALBEDO = vec3(0.31,0.86,1.0);
	ALPHA = (0.04+0.13*depth)*edge;
}
"""
	shaft.install(self,"SurfaceRays",rays)
