shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float phase = 0.0;
uniform bool fine = true;
varying vec3 local;
varying vec3 surface;
varying vec3 world;

void vertex() {
	local = VERTEX;
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	surface = NORMAL;
}

float flake(vec3 p) {
	p = fract(p*vec3(.1051,.1073,.0997));
	p += dot(p,p.zyx+37.21);
	return fract((p.x+p.z)*p.y);
}

void fragment() {
	vec3 view = normalize(CAMERA_POSITION_WORLD-world);
	vec3 n = normalize(surface);
	vec3 glint = reflect(-view,n);
	float grazing = pow(max(0.0,1.0-abs(dot(view,n))),2.6);
	vec3 p = local + glint*.255;
	float height = length(p.xy-vec2(0.0,3.343));
	float stripe = 4.7*p.x+2.41*p.z+3.5*sin(p.y*1.46+p.z*.63)+.19*phase;
	float bands = sin(stripe)*.48+sin(2.7*stripe+p.z)*.16;
	float caustic = pow(.5+.5*sin(1.76*stripe+p.z*2.15),8.0);
	float facet = .36+.34*abs(n.y)+.26*abs(dot(n,normalize(vec3(.37,.48,.55))));
	vec3 tip = mix(vec3(.05,.45,.84),vec3(.14,.18,.84),smoothstep(.3,4.64,abs(p.x)));
	vec3 mint = mix(vec3(.13,.79,.98),vec3(.13,1.0,.65),1.0-smoothstep(.3,4.68,abs(p.x)));
	vec3 color = mix(mint,tip,smoothstep(1.14,7.1,height+.81*bands));
	color *= facet+.25*bands;
	color += vec3(.05,.59,.54)*(1.0-smoothstep(1.28,4.8,height));
	color += vec3(.29,.59,.78)*(.53*caustic+.57*grazing);
	if (fine) {
		vec3 cell = p*3.6;
		float seed = flake(floor(cell));
		vec3 q = (fract(cell)-.5)*vec3(1.0,.51,1.0);
		float speck = 1.0-smoothstep(.016,.087,length(q));
		color += vec3(.76,.97,1.0)*smoothstep(.61,.89,seed)*speck;
	}
	ALBEDO = color;
}
