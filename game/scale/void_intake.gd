extends MeshInstance3D
## Camera-space plasma irises at the actual moving nozzle. No screen flash.
const FX := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
uniform float phase;
uniform float strength;
uniform float pull;
void fragment() {
	vec2 p=(UV-0.5)*2.0;
	p.y*=1.38;
	float r=length(p);
	float a=atan(p.y,p.x+0.00001);
	float spiral=a*3.0+phase*3.0+11.0*r;
	float rim=0.48+0.027*sin(spiral)+0.055*pull;
	float line=abs(r-rim);
	float edge=1.0-smoothstep(0.008,0.038,line);
	float glow=exp(-13.0*line);
	float tails=pow(max(0.0,cos(spiral)),14.0)*smoothstep(0.15,0.52,r)*(1.0-smoothstep(0.56,0.96,r));
	float ticks=step(0.3,sin(12.0*a-phase*2.0))*(1.0-smoothstep(0.01,0.025,abs(r-0.68)));
	float core=1.0-smoothstep(0.33,0.48,r);
	vec3 tint=mix(vec3(0.14,0.93,1.0),vec3(0.95,0.08,0.98),0.5+0.5*sin(a*2.0-phase));
	ALBEDO=vec3(0.018,0.004,0.047)*core+tint*(0.80*glow+tails+ticks)+vec3(0.58)*edge;
	ALPHA=strength*clamp(edge+0.78*glow+0.91*core+tails+0.72*ticks,0.0,1.0);
}
"""
var active := false
var phase := 0.0
var power := 0.0
var load_level := 0.0
var mat := ShaderMaterial.new()

func _ready() -> void:
	hide()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	mesh = card
	mat.shader = Shader.new()
	mat.shader.code = FX
	mat.render_priority = 1
	material_override = mat

func configure(enabled: bool) -> void:
	if active == enabled:
		return
	active = enabled
	phase = 0.0
	power = 0.0
	load_level = 0.0
	hide()

func advance(dt: float, mouth: Vector3, held: bool, low: bool) -> void:
	if not active:
		return
	power = move_toward(power,1.0 if held else 0.0,dt*(6.5 if held else 4.8))
	load_level = move_toward(load_level,0.0,dt*2.3)
	visible = power>0.001
	if not visible:
		return
	position = get_parent().to_local(mouth)
	phase = fmod(phase+dt*(1.6 if low else 3.5+load_level*2.5),TAU)
	scale = Vector3.ONE*absf(position.z)*(0.21+0.135*power+0.045*load_level)
	mat.set_shader_parameter("phase",phase)
	mat.set_shader_parameter("strength",power)
	mat.set_shader_parameter("pull",load_level)
