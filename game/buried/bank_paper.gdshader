shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "res://game/buried/floor_shape.gdshaderinc"

uniform vec4 palette[7];
uniform sampler2D paper_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 atlas_regions[6];
uniform bool use_atlas;

varying vec2 paper_uv;
varying flat int shape_id;
varying vec3 tint;
varying vec3 world_normal;

uint mix_bits(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

void vertex() {
	// One exposed cell layer per instance. UV.x selects an individual
	// decorative scrap within its pickup bundle, never a separate reward.
	int ordinal = int(UV.x + 0.5);
	uint group = uint(int(INSTANCE_CUSTOM.x)+2048) + (uint(int(INSTANCE_CUSTOM.y)+2048) << 12u);
	uint h = mix_bits(group * 101u + uint(ordinal));
	uint v = mix_bits(h + 173u);
	shape_id = int(h % 6u);
	int color = int((h >> 8u) % 7u);
	float span = (0.082 + 0.0054 * float((h >> 16u) % 11u)) * 0.5;
	if (shape_id == 0 || shape_id == 3) {
		span *= 1.24;
	}
	if (!use_atlas) {
		span *= 1.12;
	}
	float phase = float(h & 1023u) * (6.2831853 / 1023.0);
	vec2 p = floor_outline(shape_id, VERTEX.xz, phase);
	float fold = (float(v & 255u) / 255.0 - 0.5) * 0.95;
	float spin = 6.2831853 * float(v >> 16u) / 65535.0;
	float a = sin(spin);
	float b = cos(spin);
	float lean = (float((v >> 8u) & 255u) / 255.0 - 0.5) * 2.4;
	float c = cos(lean);
	float s = sin(lean);
	mat3 pose = mat3(vec3(b,0.,-a),vec3(a*s,c,b*s),vec3(a*c,-s,b*c));
	vec2 grid = vec2(float(ordinal%5),float((ordinal/5)%5)) - vec2(2.0);
	vec2 jitter = vec2(float((h >> 24u) & 255u),float((v >> 4u) & 255u))/255.0 - vec2(0.5);
	float y = (float(ordinal/25) + 0.5 + 0.7*jitter.y) * INSTANCE_CUSTOM.z * 0.25;
	VERTEX = pose * vec3(p.x,fold*abs(p.x),p.y) * span;
	VERTEX.xz += grid * 0.05 + jitter * 0.044;
	VERTEX.y += y;
	world_normal = pose * normalize(vec3(-fold * sign(p.x), 1.0, 0.0));
	paper_uv = clamp(p*0.5+0.5,vec2(0.0),vec2(1.0));
	float light = 0.84 + 0.16 * float((h >> 10u) & 255u) / 255.0;
	vec3 dye = filter_paper_dye(palette[color].rgb, vec3(0.0), 0.0,
		span, -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]);
	tint = dye * light * INSTANCE_CUSTOM.w;
}

void fragment() {
	vec3 paper = vec3(1.0);
	if (use_atlas) {
		vec4 region = atlas_regions[min(shape_id, 4)];
		paper = mix(vec3(1.0), texture(paper_atlas, region.xy + paper_uv * region.zw).rgb, 0.54);
	}
	vec3 n = normalize(world_normal);
	n = FRONT_FACING ? n : -n;
	ALBEDO = tint * paper * (0.74 + 0.30 * max(dot(n, normalize(vec3(0.35, 0.86, 0.37))), 0.0));
}
