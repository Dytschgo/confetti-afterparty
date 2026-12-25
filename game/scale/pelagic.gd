extends MultiMeshInstance3D
## A single draw of passing silver runners, parented to the old Shoal orbit.
const Runner := preload("res://assets/scale/pelagic.glb")
const SWIM := """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float seconds;
varying vec3 runner_pos;
varying float luster;
varying vec3 surface_normal;
varying vec3 surface_world;

void vertex() {
    runner_pos = VERTEX;
    luster = clamp(INSTANCE_CUSTOM.z,0.88,1.06);
    float phase = INSTANCE_CUSTOM.x;
    float beat = seconds * INSTANCE_CUSTOM.y + phase;
    float drift = 0.77 * seconds + phase;
    float t = clamp((0.22 - VERTEX.x) / 0.729, 0.0, 1.0);
    // A lateral wave starts behind the gill, reaching its greatest
    // amplitude in the fork. Head sway stays below a centimetre.
    float arg = beat - 3.45 * t;
    float yaw = -0.135 * (2.0 * t * sin(arg) - 3.45 * t * t * cos(arg));
    VERTEX.z += 0.098 * t * t * sin(arg) + 0.008 * sin(beat);
    NORMAL.x -= yaw * NORMAL.z;
    float roll = 0.17 * sin(drift) + 0.04 * cos(beat);
    mat2 bank = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll)));
    VERTEX.yz = bank * VERTEX.yz;
    NORMAL.yz = bank * NORMAL.yz;
    VERTEX.y += 0.074 * sin(drift) + VERTEX.x * 0.044 * cos(drift);
    VERTEX.x += 0.063 * sin(0.66 * seconds + phase);
    surface_world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    surface_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
    vec3 n = normalize(surface_normal);
    vec3 view = CAMERA_POSITION_WORLD - surface_world;
    vec3 lamp = normalize(vec3(0.28,1.0,0.18));
    float top = clamp(0.54 + 0.45 * dot(n,lamp),0.0,1.0);
    float flash = pow(max(0.0,dot(n,normalize(lamp + normalize(view)))),16.0);
    // Paint the flank in undeformed mesh space. This keeps a thin continuous
    // lateral line across the moving spine even on colorless instance draws.
    vec3 p = runner_pos;
    float arch = smoothstep(-0.27,0.16,p.x) * (1.0-smoothstep(0.26,0.46,p.x));
    float h = p.y - 0.038 * arch;
    float back = smoothstep(0.012,0.078,h);
    float belly = 1.0 - smoothstep(-0.107,-0.018,h);
    vec3 silver = mix(vec3(0.58,0.82,0.91),vec3(0.91,0.98,0.96),belly);
    silver = mix(silver,vec3(0.044,0.31,0.46),back);
    float waterlight = 0.5 + 0.5*sin(surface_world.x*2.6 + surface_world.z*0.73 - seconds);
    silver *= luster * (0.77 + 0.28*top + 0.075*waterlight);
    float edge = max(0.001,fwidth(h)*0.55);
    float line = 1.0-smoothstep(0.011-edge,0.011+edge,abs(h));
    line *= 1.0-smoothstep(0.23,0.303,p.x);
    float fork = 1.0-smoothstep(-0.37,-0.304,p.x);
    float fin = smoothstep(0.076,0.095,abs(p.z));
    silver = mix(silver,vec3(0.093,0.48,0.58),fin);
    silver = mix(silver,vec3(1.0,0.84,0.18),max(line*(1.0-fin),fork*0.89));
    silver += vec3(0.35,0.44,0.44)*flash*(0.48+0.52*waterlight);
    float eye = length(p.xy-vec2(0.346,0.030));
    silver = mix(silver,vec3(1.0,0.79,0.32),1.0-smoothstep(0.024,0.032,eye));
    silver = mix(silver,vec3(0.015,0.056,0.095),1.0-smoothstep(0.015,0.023,eye));
    ALBEDO = mix(silver,vec3(0.04,0.37,0.54),0.09+0.44*smoothstep(9.0,34.0,length(view)));
}
"""
var skin := ShaderMaterial.new()

func setup(low: bool) -> void:
	var asset := Runner.instantiate()
	var fish: MeshInstance3D
	if asset is MeshInstance3D:
		fish = asset as MeshInstance3D
	else:
		fish = asset.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	assert(fish and fish.mesh.get_surface_count()==1)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = fish.mesh
	asset.free()
	var shader := Shader.new()
	shader.code = SWIM
	skin.shader = shader
	material_override = skin
	var rng := RandomNumberGenerator.new()
	rng.seed = 41673
	# The parent already orbits at 21 m. Bend the formation around the
	# tunnel, 17.9–18.7 m out, inside the whales and above the coral.
	# Two paired rows keep an open lane between the fish at either depth.
	batch.instance_count = 30 if low else 60
	for i in batch.instance_count:
		var row := floori(i/15.0)
		var lane: int = [0,3,1,2][row]
		var u := (i%15 - 7) * 1.22 + (lane-1.5)*0.35 + 0.52*sin(i*0.27) + rng.randf_range(-0.042,0.042)
		var angle := u / 18.3
		var radius := (17.90 if lane<2 else 18.70) + rng.randf_range(-0.045,0.045)
		var y := 4.94 + 0.41*sin(0.58*u + 0.28*lane) + (lane%2-0.5)*0.92 + rng.randf_range(-0.08,0.08)
		var point := Vector3(radius*sin(angle), y, 21.0-radius*cos(angle))
		var pitch := 0.155*cos(0.58*u) + rng.randf_range(-0.07,0.07)
		var basis := Basis(Vector3.UP,-angle)*Basis(Vector3.BACK,pitch)
		var size := rng.randf_range(0.61,0.88)
		batch.set_instance_transform(i,Transform3D(basis.scaled(Vector3.ONE*size),point))
		batch.set_instance_custom_data(i,Color(rng.randf_range(0,TAU),13.7-size*4.1,rng.randf_range(0.84,1.06),1))
	multimesh = batch
	extra_cull_margin = 0.32
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func advance(seconds: float) -> void:
	skin.set_shader_parameter("seconds",seconds)
