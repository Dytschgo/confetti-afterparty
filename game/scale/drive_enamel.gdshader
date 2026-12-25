shader_type spatial;
render_mode unshaded, cull_disabled;
// A soft overhead strip and a cool bounce from the left run across the moulded
// surfaces. View-space lighting keeps the same instrument legible in each hall.
uniform vec4 paint : source_color;
uniform vec4 accent : source_color;
uniform vec3 drive = vec3(0.0);
uniform float lacquer = 1.0;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 light = normalize(vec3(-0.38,0.86,0.34));
	float diffuse = 0.6 + 0.37 * max(0.0,dot(n,light));
	float edge = pow(1.0-clamp(dot(n,VIEW),0.0,1.0),3.0);
	vec3 reflection = reflect(-VIEW,n);
	float bar = smoothstep(0.66,0.79,reflection.y)*(1.0-smoothstep(0.80,0.96,reflection.y));
	float spec = pow(max(dot(reflection,light),0.0),32.0);
	float rim = max(0.0,-n.x) * smoothstep(0.0,0.7,n.y);
	vec3 cool = vec3(0.64,0.87,1.0) * (0.13*edge+0.06*rim);
	ALBEDO = paint.rgb*diffuse + (cool + vec3(1.0,0.96,0.83)*(0.12*bar+0.14*spec)) * lacquer;
	// The headlamp and engine reflect into the rolled edges of the casing.
	// Chase a narrow highlight along the bevel as the drive spools up.
	float track = abs(reflection.y + reflection.x*0.25 - mix(-0.46,0.63,drive.y));
	float sweep = 1.0-smoothstep(0.03,0.22,track);
	float lip = 0.36*edge + 0.14*rim + sweep*(0.09+0.16*drive.z);
	ALBEDO += accent.rgb * lip * drive.x * lacquer;
}
