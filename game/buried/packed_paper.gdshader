shader_type spatial;
// Opaque paper pieces for the packed pile. Each instance is a real fan polygon whose rim follows
// one of the six confetti silhouettes, so there is no alpha test and no transparent overdraw.
// Compatibility stores custom channels as binary16. x holds the low 12 ID bits and y holds
// the high ID bits combined with shape and palette. A -2048 bias keeps both integers exact.
// z = fold slope, w = layers of paper above the piece in its column.
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform vec4 palette[7];
uniform sampler2D paper_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 atlas_regions[6];
uniform bool use_atlas = true;
uniform float atlas_mix = 0.54;
uniform vec3 light_direction = vec3(0.35, 0.86, 0.37);
// The matched profiles draw the floor scraps' silhouettes (game/confetti.gdshader over the
// paper_view.gd atlas regions), in units of half the floor quad. Extents were measured from the
// atlas alpha at the floor shader's 0.38 cutoff.
uniform bool floor_silhouettes = false;

varying vec2 paper_uv;
varying flat vec3 tint;
varying flat int shape_id;
varying vec3 world_normal;

uint mix_bits(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

// q lies on the unit square's perimeter, or at the center.
vec2 outline(int shape, vec2 q, float phase) {
	if (shape == 0) {
		return q * vec2(1.0, 0.355);
	}
	if (shape == 3) {
		return q * vec2(1.0, 0.59);
	}
	if (dot(q, q) < 1e-6) {
		return vec2(0.0);
	}
	float angle = atan(q.y, q.x);
	vec2 dir = vec2(cos(angle), sin(angle));
	if (shape == 1) {
		// Torn square.
		vec2 square = q * 0.9;
		return square * (1.0 + 0.07 * sin(angle * 5.0 + phase));
	}
	if (shape == 2) {
		// Round blob.
		return dir * 0.92 * (1.0 + 0.06 * sin(angle * 3.0 + phase));
	}
	if (shape == 4) {
		// Scalloped square: scoop the middle of each edge.
		float edge = abs(cos(2.0 * angle));
		return q * 0.86 * mix(0.80, 1.0, edge);
	}
	// Four-lobed plus.
	return dir * (0.42 + 0.53 * pow(abs(cos(2.0 * angle)), 1.6));
}

#include "res://game/buried/floor_shape.gdshaderinc"

void vertex() {
	int upper = int(INSTANCE_CUSTOM.y) + 2048;
	int high_id = upper / 42;
	uint id = uint(high_id * 4096 + int(INSTANCE_CUSTOM.x) + 2048);
	int style = upper - high_id * 42;
	shape_id = style / 7;
	int color = style - shape_id * 7;
	float fold = INSTANCE_CUSTOM.z;
	uint h = mix_bits(id * 2654435761u + 40503u);
	float phase = float(h & 1023u) * (6.2831853 / 1023.0);
	vec2 p = floor_silhouettes ? floor_outline(shape_id, VERTEX.xz, phase) : outline(shape_id, VERTEX.xz, phase);
	VERTEX = vec3(p.x, fold * abs(p.x), p.y);
	world_normal = (MODEL_MATRIX * vec4(normalize(vec3(-fold * sign(p.x), 1.0, 0.0)), 0.0)).xyz;
	paper_uv = floor_silhouettes ? clamp(p * 0.5 + 0.5, vec2(0.0), vec2(1.0)) : p * 0.5 + 0.5;
	float brightness = 0.84 + 0.16 * float((h >> 10u) & 255u) / 255.0;
	// Paper deep inside a cut face reads darker than the paper on top.
	float cover = smoothstep(0.0, 14.0, INSTANCE_CUSTOM.w);
	tint = palette[color].rgb * brightness * mix(1.0, 0.66, cover);
}

void fragment() {
	vec3 paper = vec3(1.0);
	if (use_atlas) {
		vec4 region = atlas_regions[min(shape_id, 4)];
		paper = mix(vec3(1.0), texture(paper_atlas, region.xy + paper_uv * region.zw).rgb, atlas_mix);
	}
	vec3 n = normalize(world_normal);
	n = FRONT_FACING ? n : -n;
	float light = 0.74 + 0.30 * max(dot(n, normalize(light_direction)), 0.0);
	ALBEDO = tint * paper * light;
}
