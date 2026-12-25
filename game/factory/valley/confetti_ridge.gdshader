shader_type spatial;
#include "res://game/scale/stage_light.gdshaderinc"
render_mode unshaded, cull_disabled, depth_draw_opaque;
#include "res://game/buried/floor_shape.gdshaderinc"

// Each transform holds a column foot and height. The scraps share their size,
// silhouettes, seven dyes and print with the hotel floor (scale/ridge.gdshader).
// Half of them lie on the crest. The rest cover the side an opened cut exposes.
uniform float pitch = 0.16;
uniform bool calm;
uniform vec4 palette[7];
uniform sampler2D paper_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 atlas_regions[6];
uniform bool use_atlas = true;
uniform float paper_scale = 1.0;
// Scraps from this one on hang down the side an opened cut exposes.
uniform float crest = 11.0;
uniform float hanging = 9.0;
// The low sun and the cool sky on a heap. The slope comes with each column.
uniform vec3 sun_tint = vec3(1.27,1.07,0.80);
uniform vec3 shade_tint = vec3(0.58,0.56,0.80);
varying float facing;
varying vec3 tint;
varying vec3 dye;
varying vec3 world_normal;
varying vec3 local;
varying vec2 paper_uv;
varying flat float core;
varying flat int shape_id;

uint mix_bits(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

void vertex() {
	float height = max(0.001,length(MODEL_MATRIX[1].xyz));
	core = UV.x < 0.0 ? 1.0 : 0.0;
	vec3 n = NORMAL;
	dye = COLOR.rgb;
	facing = INSTANCE_CUSTOM.w;
	if (core > 0.5) {
		VERTEX.xz *= pitch;
		VERTEX.y *= max(0.0, height-0.032)/height;
		tint = vec3(0.80 + 0.12*VERTEX.y);
		shape_id = 0;
		paper_uv = vec2(0.0);
	} else {
		// Stable addresses across compaction, as in the main venue ridge.
		uint h = mix_bits(uint(INSTANCE_CUSTOM.x*65535.0)*67u+uint(UV.x+0.5));
		uint v = mix_bits(h+173u);
		shape_id = int(h % 6u);
		int color = int((h >> 8u) % 7u);
		float span = (0.082 + 0.0054*float((h >> 16u) % 11u)) * 0.5 * paper_scale;
		if (shape_id == 0 || shape_id == 3) {
			span *= 1.24;
		}
		float phase = float(h & 1023u) * (6.2831853 / 1023.0);
		vec2 p = floor_outline(shape_id,VERTEX.xz,phase);
		float tilt = smoothstep(0.0,0.12,height)*0.91;
		float fold = (float(v & 255u)/255.0-0.5)*tilt;
		float spin = 6.2831853*float(v >> 16u)/65535.0;
		float lean = (float((v >> 8u)&255u)/255.0-0.5)*2.0*tilt;
		vec2 jitter = vec2(float(h>>24u),float((v>>4u)&255u))/255.0-0.5;
		vec2 at = (UV2 + jitter*0.30) * pitch;
		float y = height-mod(UV.x,4.0)*0.007;
		float drop = INSTANCE_CUSTOM.y;
		if (UV.x >= crest && drop > 0.03) {
			// Hang this scrap on the tallest exposed side, one of four.
			int side = int(INSTANCE_CUSTOM.z+0.5);
			vec2 out_dir = side == 0 ? vec2(1.0,0.0) : side == 1 ? vec2(-1.0,0.0) : side == 2 ? vec2(0.0,1.0) : vec2(0.0,-1.0);
			at = out_dir*(0.5*pitch-0.006) + vec2(out_dir.y,out_dir.x)*jitter.x*pitch;
			float slot = (UV.x-crest+float((v>>12u)&15u)/15.0)/hanging;
			y = height-drop*slot;
			lean += 0.85;
			spin = atan(out_dir.x,out_dir.y)+jitter.y*0.9;
		}
		float a = sin(spin);
		float b = cos(spin);
		float c = cos(lean);
		float s = sin(lean);
		mat3 pose = mat3(vec3(b,0.,-a),vec3(a*s,c,b*s),vec3(a*c,-s,b*c));
		vec3 scrap = pose * vec3(p.x, fold*abs(p.x), p.y) * span;
		VERTEX.xz = at + scrap.xz;
		VERTEX.y = max(0.004,y+scrap.y)/height;
		n = pose * normalize(vec3(-fold*sign(p.x),1.0,0.0));
		paper_uv = clamp(p*0.5+0.5,vec2(0.0),vec2(1.0));
		// Each workshop still leans towards its own paper, like a hall's drifts.
		float lean_dye = 0.44;
		vec3 pick = palette[color].rgb;
		if (float((v >> 20u)&15u)/16.0 < lean_dye) {
			pick = dye;
		}
		tint = filter_paper_dye(pick,dye,lean_dye,span,
			-(MODELVIEW_MATRIX*vec4(VERTEX,1.0)).z,VIEWPORT_SIZE.y*PROJECTION_MATRIX[1][1])
			* (0.84+0.16*float((h>>10u)&255u)/255.0);
	}
	world_normal = mat3(normalize(MODEL_MATRIX[0].xyz),normalize(MODEL_MATRIX[1].xyz),
		normalize(MODEL_MATRIX[2].xyz))*n;
	local = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(world_normal);
	n = FRONT_FACING ? n : -n;
	float light = 0.84+0.20*abs(dot(n,normalize(vec3(0.35,0.86,0.37))));
	vec3 base = tint;
	vec3 glint = vec3(0.0);
	if (core > 0.5) {
		// Compressed paper keeps the same seven dyes, layer by layer.
		vec3 cell = floor(local*vec3(13.0,62.0,13.0)+0.001);
		float r = fract(sin(dot(cell,vec3(3.17,7.73,9.13)))*1741.19);
		float q = fract(r*57.31);
		vec3 pick = q < 0.44 ? dye : palette[int(r*6.999)].rgb;
		// A distant pile settles to its average instead of sparkling.
		float far = smoothstep(9.0,30.0,length(VERTEX));
		base = mix(pick,mix(vec3(0.767,0.696,0.608),dye,0.52),far*0.72)*tint*(0.84+0.16*q);
	} else {
		if (use_atlas) {
			vec4 region = atlas_regions[min(shape_id,4)];
			base *= mix(vec3(1.0),texture(paper_atlas,region.xy+paper_uv*region.zw).rgb,0.54);
		}
		if (!calm) {
			vec3 ray = normalize(vec3(0.38,0.84,0.30)+normalize(CAMERA_POSITION_WORLD-local));
			glint = vec3(0.24)*smoothstep(0.958,0.998,dot(n,ray))*(1.0-smoothstep(2.0,9.0,length(VERTEX)));
		}
	}
	base *= mix(shade_tint,sun_tint,smoothstep(0.02,0.72,facing));
	ALBEDO = base*light+work_light(local)+glint;
}
