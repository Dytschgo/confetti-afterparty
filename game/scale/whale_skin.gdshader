shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float cycle;
uniform bool calf;
varying vec3 sea_position;
varying vec3 sea_normal;
varying vec3 pigment;
varying float water_clock;

void vertex() {
	// Humpbacks propel themselves with vertical strokes. Delay the flukes
	// behind the peduncle and keep the heavy head nearly motionless.
	float u = clamp((-VERTEX.x+0.65)/5.7,0.0,1.0);
	float wave = cycle - 2.9*u;
	float reach = smoothstep(0.85,2.85,abs(VERTEX.z))*smoothstep(-1.8,0.75,VERTEX.x);
	VERTEX.y += 1.14*u*u*sin(wave) + reach*0.48*sin(0.62*cycle+VERTEX.z*0.17);
	VERTEX.z += 0.13*u*sin(0.54*cycle-u);
	float slope = -0.2*(2.0*u*sin(wave)-2.9*u*u*cos(wave));
	NORMAL.x -= slope*NORMAL.y;
	sea_normal = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	sea_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	pigment = COLOR.rgb;
	// The calf beats faster but both bodies cross the same moving light.
	water_clock = calf ? (cycle-2.2)/2.15 : cycle/1.68;
}

void fragment() {
	vec3 n = normalize(sea_normal);
	vec3 to_eye = CAMERA_POSITION_WORLD-sea_position;
	vec3 eye = normalize(to_eye);
	vec3 ray = vec3(0.21,0.927,0.31);
	float top = smoothstep(-0.46,0.95,dot(n,ray));
	float grazing = clamp(1.0-abs(dot(n,eye)),0.0,1.0);
	float edge = grazing*grazing*grazing;
	// Project the surface ripples obliquely through the water column.
	// Broad feathered bands disappear at grazing angles and at distance.
	vec2 p = sea_position.xz - sea_position.y*vec2(0.23,0.33);
	vec2 drift = vec2(0.33,-0.23)*water_clock;
	vec2 ripple = p*vec2(3.1,2.3)+drift;
	ripple += sin(p.yx*vec2(2.15,2.82)-drift.yx)*0.83;
	float seam = abs(sin(ripple.x)+cos(ripple.y));
	float blur = min(0.65,0.18*length(fwidth(ripple)));
	float caustic = (1.0-smoothstep(0.02,0.29+blur,seam))*(1.0-blur);
	vec3 light = vec3(0.37,0.52,0.70)+vec3(0.58,0.66,0.56)*top;
	vec3 shade = pigment*light + vec3(0.006,0.041,0.082);
	// Keep the eye and lip marks dark. Catch more refracted light on
	// the pale paddle faces and knuckles than on the navy saddle.
	shade += vec3(0.28,0.68,0.72)*top*caustic*(0.08+0.29*pigment.b);
	float sheen = max(0.0,dot(reflect(-eye,n),ray));
	sheen *= sheen;
	sheen *= sheen;
	sheen *= sheen;
	shade += vec3(0.08,0.17,0.19)*sheen*top;
	shade = mix(shade,vec3(0.38,0.88,0.98),edge*(0.13+0.28*top));
	float water = smoothstep(9.0,48.0,length(to_eye));
	ALBEDO = mix(min(shade,vec3(1.0)),vec3(0.04,0.44,0.56),water*(calf?0.62:0.49));
}
