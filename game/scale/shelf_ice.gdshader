shader_type spatial;
render_mode unshaded, cull_disabled;

// 0 deck, 1 open water, 2 glacier, 3 lee, 4 distant ridge.
// Palette authored in display space like the reef. No screen/depth reads.
uniform int kind;
uniform float facet;
uniform vec3 origin;
uniform vec2 home;
uniform vec2 station;
uniform bool fine;
varying vec3 p;
varying vec2 relief;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - origin;
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// Match the shelf's low sun at (-21, -39) and open sky.
	relief = vec2(max(0.0,dot(n,vec3(-0.588,0.358,0.726))),n.y);
}

// Broad chipped planes, with no hash noise or moving shimmer.
float fold(float a) {
	return abs(fract(a) * 2.0 - 1.0);
}

vec3 floe(vec2 pos, vec3 ray) {
	// Two buried strata. Refract only the buried plane, never the surface
	// trim. Refraction stays bounded even at the far grazing horizon.
	vec2 deep = pos + 0.94 * ray.xz;
	vec2 q = vec2(dot(deep,vec2(0.133,0.074)),dot(deep,vec2(-0.079,0.093)));
	float strata = fold(q.y + 0.21*fold(q.x));
	float plane = fold(q.x + 0.28*strata);
	float pool = smoothstep(0.08,0.94,plane*0.62+strata*0.38);
	vec3 c = mix(vec3(0.148,0.357,0.566),vec3(0.321,0.630,0.756),pool);
	if (fine) {
		vec2 near_ice = pos + 0.22 * ray.xz;
		float grain = fold(dot(near_ice,vec2(0.79,-2.26)) + 0.56*plane);
		float glint = smoothstep(0.83,1.0,grain) * smoothstep(0.35,0.82,strata);
		c += vec3(0.061,0.082,0.075)*glint*smoothstep(0.21,0.58,-ray.y);
	}
	// A softened ribbon reflected along the ice. No TIME or camera wobble.
	float sky = 1.0 - smoothstep(0.01,0.36,abs(ray.x+0.42*ray.z+0.21*strata));
	c += vec3(0.046,0.116,0.107)*sky*(1.0+ray.y);
	c += vec3(facet);
	float edge = min(24.0-abs(pos.x),28.0-abs(pos.y));
	c = mix(c,vec3(0.58,0.77,0.89),0.55*(1.0-smoothstep(0.0,1.9,edge)));
	// Paired transit lamps at x +/-1.6 m. Occlusion seats their feet.
	vec2 a = abs(pos-home);
	vec2 b = abs(pos-station);
	float mast = dot(b,b);
	a.x -= 1.6;
	b.x -= 1.6;
	float feet = min(dot(a,a),dot(b,b));
	c += vec3(0.153,0.069,0.021)*(1.0-smoothstep(0.0,18.0,mast));
	c += vec3(0.075,0.126,0.121)*(1.0-smoothstep(0.1,3.7,feet));
	float shadow = min(smoothstep(0.08,0.49,feet),smoothstep(0.21,1.2,mast));
	return c * mix(0.50,1.0,shadow);
}

vec3 shelf_sea(vec2 pos, vec3 ray) {
	// Retain the hand-placed water sparkles. Break the hard specular strip
	// into a broad violet horizon and a ripple-softened cyan sun trail.
	float ripple = fold(0.109*pos.x-0.192*pos.y+0.27*fold(0.13*pos.y));
	float band = dot(ray.xz,vec2(0.78,-0.63)) + (ripple-0.5)*0.15;
	float sun = (1.0-smoothstep(0.01,0.34,abs(band))) * smoothstep(0.0,0.62,ray.z);
	vec3 c = mix(vec3(0.133,0.224,0.379),vec3(0.035,0.125,0.246),smoothstep(0.04,0.23,-ray.y));
	return c + vec3(0.140,0.360,0.402)*sun*(0.42+0.58*ripple);
}

vec3 berg(vec3 point_m, float distance_m) {
	// The same core material outlines the arrows, star, faults and gauge.
	// Keep their dark inlay solid, with no glacial shading over the route.
	if (kind == 2 && abs(point_m.y)<0.025 && abs(point_m.x)<=24.0 && abs(point_m.z)<=28.0) {
		return vec3(0.048,0.259,0.367);
	}
	float key = relief.x;
	float up = clamp(0.48+0.52*relief.y,0.0,1.0);
	float sky = smoothstep(-2.05,13.0,point_m.y);
	if (kind == 4) {
		vec3 ridge = mix(vec3(0.177,0.209,0.392),vec3(0.354,0.361,0.559),sky);
		return ridge+vec3(0.107,0.094,0.119)*key;
	}
	vec3 foot = kind == 3 ? vec3(0.133,0.179,0.366) : vec3(0.037,0.147,0.293);
	vec3 peak = kind == 3 ? vec3(0.301,0.475,0.716) : vec3(0.093,0.573,0.675);
	float tide = smoothstep(-2.04,-0.46,point_m.y);
	vec3 c = mix(foot,peak,(0.24*tide+0.76*sky)*up);
	float lift = smoothstep(-0.48,0.72,relief.y);
	c += vec3(0.194,0.248,0.258)*key*(0.45+0.55*tide);
	c += vec3(0.079,0.143,0.138)*lift*sky;
	// Ice just below the snow cap transmits the cold sky. At water level,
	// a thin band of turquoise sits above the darker submerged core.
	float line = 1.0-smoothstep(0.0,0.48,abs(point_m.y+1.84));
	c += vec3(0.037,0.179,0.182)*line;
	return mix(c,vec3(0.365,0.401,0.606),0.41*smoothstep(30.0,90.0,distance_m));
}

void fragment() {
	vec3 sight = p - (CAMERA_POSITION_WORLD - origin);
	float distance_m = max(0.001,length(sight));
	vec3 ray = sight / distance_m;
	vec3 c;
	if (kind == 0) {
		c = floe(p.xz,ray);
	} else if (kind == 1) {
		c = shelf_sea(p.xz,ray);
	} else {
		c = berg(p,distance_m);
	}
	c = clamp(c,vec3(0.0),vec3(0.94));
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
