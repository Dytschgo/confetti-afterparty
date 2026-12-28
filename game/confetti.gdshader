shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D paper_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 atlas_regions[6];
uniform float paper_scale = 1.0;
// Only advances in active hotel play, after a pause in collection.
// Keep the reflection inside the opaque silhouette and normal depth test.
uniform float foil_clock = -1.0;
uniform bool steady_foil = false;
varying flat float foil;
varying vec2 paper_uv;
varying flat int shape_id;
varying flat float brightness;
varying flat float rumple;
varying flat float charged;

void vertex() {
	VERTEX.xz *= paper_scale;
	charged = step(5.5,INSTANCE_CUSTOM.x);
	shape_id = int(INSTANCE_CUSTOM.x)-int(charged)*6;
	paper_uv = UV;
	brightness = INSTANCE_CUSTOM.z;
	rumple = INSTANCE_CUSTOM.w;
	foil = -1.0;
	if (foil_clock >= 0.0) {
		float offset = dot(MODEL_MATRIX[3].xz, vec2(0.73, 1.41));
		// Low holds a bright fold and a shaded edge, like its steady Find diamonds.
		foil = steady_foil ? 0.68 : mod(foil_clock + offset, 3.2);
	}
	// The shared mesh has one center seam. Displace it along the paper's normal.
	VERTEX.y += (1.0 - abs(paper_uv.x * 2.0 - 1.0)) * INSTANCE_CUSTOM.y;
	vec4 region = atlas_regions[shape_id];
	UV = region.xy + UV * region.zw;
}

void fragment() {
	vec4 paper = texture(paper_atlas, UV);
	// Measure before alpha cutout. Fade to the original finish on narrow
	// silhouettes, including almost edge-on strips and distant crumbs.
	vec2 footprint = fwidth(paper_uv);
	float cut = 1.0 - smoothstep(0.38, 0.97, paper.a);
	if (paper.a < 0.38) {
		discard;
	}

	// Fold the local coordinates to test one corner or side for all four directions.
	vec2 p = abs(paper_uv * 2.0 - 1.0);
	if (shape_id == 4) {
		// Scalloped square: rounded corners and a shallow scoop in each edge.
		vec2 side = vec2(max(p.x, p.y), min(p.x, p.y)) - vec2(1.23, 0.0);
		vec2 corner = max(p - 0.83, 0.0);
		if (dot(side, side) < 0.57 * 0.57 || dot(corner, corner) > 0.14 * 0.14) {
			discard;
		}
		float margin = min((dot(side,side) - 0.3249) / 1.14, (0.0196 - dot(corner,corner)) / 0.28);
		cut = 1.0 - smoothstep(0.0, 0.065, margin);
	} else if (shape_id == 5) {
		// Four-lobed plus: diagonal scoops between rounded arms.
		vec2 scoop = p - vec2(0.85);
		vec2 tip = max(vec2(max(p.x, p.y), min(p.x, p.y)) - vec2(0.67, 0.12), 0.0);
		if (dot(scoop, scoop) < 0.62 * 0.62 || dot(tip, tip) > 0.30 * 0.30) {
			discard;
		}
		float margin = min((dot(scoop,scoop) - 0.3844) / 1.24, (0.09 - dot(tip,tip)) / 0.60);
		cut = 1.0 - smoothstep(0.0, 0.065, margin);
	}
	float fold_shade = mix(1.0, mix(0.76, 1.0, smoothstep(0.42, 0.54, paper_uv.x)), max(0.0,rumple));
	vec3 tissue = COLOR.rgb * mix(vec3(1.0), paper.rgb, 0.54) * brightness * fold_shade;
	if (charged>0.5) {
		float seam = abs(paper_uv.x-0.5+0.34*(abs(paper_uv.y-0.5)-0.25));
		vec3 foil_dye = mix(vec3(0.43,0.10,0.85),vec3(0.20,0.87,1.25),smoothstep(0.25,0.96,paper_uv.y));
		tissue = mix(mix(tissue,foil_dye,0.76),vec3(1.22,1.07,1.72),1.0-smoothstep(0.04,0.14,seam));
	}
	if (rumple < 0.0) {
		float detail = 1.0 - smoothstep(0.047, 0.126, max(footprint.x,footprint.y));
		// The 1.0 to 3.4 mm tent already in this mesh gets a shaded leaf,
		// a lighter fibre at its spine, and a thin raw edge inside the cut.
		float seam = paper_uv.x - 0.5;
		float leaf = 1.0 - smoothstep(-0.056,0.024,seam);
		float spine = 1.0 - smoothstep(0.0,0.066,abs(seam));
		float relief = detail * (0.40 - 0.60 * rumple);
		tissue *= 1.0 - 0.118 * leaf * relief;
		tissue = mix(tissue, vec3(1.0), detail * 0.092 * cut + 0.114 * relief * spine);
	}
	if (foil >= 0.0) {
		// The moving band clears the UV square by phase 1.4. Keep a
		// quieter fold underneath it while the player searches nearby.
		float sweep = paper_uv.x + 0.30 * paper_uv.y - (foil * 1.75 - 0.54);
		float glint = 1.0 - smoothstep(0.06, 0.53, abs(sweep));
		// Keep contrast on pale tile even when the paper is yellow.
		float face = (1.0 - smoothstep(0.08, 0.36, abs(sweep - 0.40))) * smoothstep(0.0, 0.18, foil);
		if (!steady_foil) {
			// At 0.68 the crease runs through the centre of the paper.
			// Fade that resting reflection only. Distant paper still catches
			// the moving light, and neither reflection ignores depth.
			float nearby = 1.0 - smoothstep(5.0, 10.0, length(VERTEX));
			float crease = paper_uv.x + 0.30 * paper_uv.y - 0.65;
			glint = max(glint, 0.47 * nearby * (1.0 - smoothstep(0.06, 0.53, abs(crease))));
			face = max(face, 0.48 * nearby * (1.0 - smoothstep(0.08, 0.36, abs(crease - 0.40))));
		}
		float fade = smoothstep(0.0, 0.42, foil_clock);
		tissue *= 1.0 - 0.52 * face * fade;
		tissue = mix(tissue, vec3(1.0, 1.0, 0.90), glint * 0.93 * fade);
	}
	ALBEDO = tissue;
}
