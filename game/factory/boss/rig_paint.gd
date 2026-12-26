@tool
extends RefCounted
## Slot numbers go into the UVs at import. Each rig owns its flash and rim.
const NAMES := ["PR_Shadow", "PR_Brass", "PR_Bronze", "PR_Gold", "PR_Iron", "PR_Black", "PR_Signet",
	"PR_Lace", "PR_Knot", "PR_Shirt", "PR_Crimson", "PR_Confetti0", "PR_Confetti1",
	"PR_Confetti2", "PR_Confetti3", "PR_Confetti4"]
const GOLD_HIT := 1.6

const SURFACE := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 dye[16];
uniform vec4 light[16];
uniform vec4 finish[16];
uniform vec3 hit[16];
uniform float flash;
varying flat vec4 cloth;
varying flat vec4 shine;
varying flat vec4 gloss;
void vertex() {
	int i = int(round(UV.x));
	cloth = dye[i];
	shine = light[i];
	shine.rgb += hit[i] * flash;
	gloss = finish[i];
}
void fragment() {
	ALBEDO = cloth.rgb;
	METALLIC = cloth.a;
	EMISSION = shine.rgb;
	ROUGHNESS = shine.a;
	RIM = gloss.r;
	RIM_TINT = gloss.g;
	CLEARCOAT = gloss.b;
	CLEARCOAT_ROUGHNESS = gloss.a;
}
"""
const EDGE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 rim[16];
varying flat vec4 gilt;
void vertex() {
	gilt = rim[int(round(UV.x))];
}
void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = gilt.rgb;
	ALPHA = pow(clamp(1.0 - facing, 0.0, 1.0), gilt.a);
}
"""

static func make(paints: Dictionary, low: bool) -> ShaderMaterial:
	var dye := PackedVector4Array()
	var light := PackedVector4Array()
	var finish := PackedVector4Array()
	var hit := PackedVector3Array()
	var rim := PackedVector4Array()
	for key: String in NAMES:
		var m: StandardMaterial3D = paints[key]
		var base := m.albedo_color.srgb_to_linear()
		var glow := m.emission.srgb_to_linear()
		dye.append(Vector4(base.r, base.g, base.b, m.metallic))
		var lit := glow * (m.emission_energy_multiplier if m.emission_enabled else 0.0)
		light.append(Vector4(lit.r, lit.g, lit.b, m.roughness))
		finish.append(Vector4(m.rim if m.rim_enabled else 0.0, m.rim_tint,
			m.clearcoat if m.clearcoat_enabled else 0.0, m.clearcoat_roughness))
		var amount := GOLD_HIT if key == "PR_Gold" else 0.0
		hit.append(Vector3(glow.r, glow.g, glow.b) * amount)
		var edge := m.next_pass as ShaderMaterial
		if edge:
			var tint: Color = edge.get_shader_parameter("rim_color")
			tint = tint.srgb_to_linear() * float(edge.get_shader_parameter("strength"))
			rim.append(Vector4(tint.r, tint.g, tint.b, edge.get_shader_parameter("power")))
		else:
			rim.append(Vector4(0, 0, 0, 1))
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = SURFACE
	paint.set_shader_parameter("dye", dye)
	paint.set_shader_parameter("light", light)
	paint.set_shader_parameter("finish", finish)
	paint.set_shader_parameter("hit", hit)
	if not low:
		var trim := ShaderMaterial.new()
		trim.shader = Shader.new()
		trim.shader.code = EDGE
		trim.set_shader_parameter("rim", rim)
		paint.next_pass = trim
	return paint
