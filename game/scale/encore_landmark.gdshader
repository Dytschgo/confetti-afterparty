shader_type spatial;
render_mode unshaded, cull_disabled;

uniform int mode;
uniform bool animated = true;
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = animated ? TIME : 0.0;
	if (mode == 0) {
		// Travelling seams of hot slag run down the discharge channels.
		float band = sin(5.3 * place.y + 2.7*t + sin(9.0*place.x + place.z));
		float vein = sin(12.0*place.z + place.x*6.1 + 1.4*t + 0.8*band);
		ALBEDO = mix(vec3(1.,0.18,0.025),vec3(1.,0.89,0.28),smoothstep(-1.4,1.9,band+vein));
	} else if (mode == 1) {
		// Depth meets the side wall at radius 62. Extinguish seabed detail
		// before the join, then match the submerged horizon by sightline.
		vec3 sight = place-CAMERA_POSITION_WORLD;
		float dist = max(0.01,length(sight));
		vec3 water = mix(vec3(0.014,0.082,0.19),vec3(0.042,0.273,0.41),
		                 smoothstep(-0.23,0.11,sight.y/dist));
		float clear = (1.0-smoothstep(10.0,43.0,dist))*(1.0-smoothstep(42.0,56.0,length(place.xz)));
		// Broad silt shelves and broken pools of light. The swells cross at
		// different angles so no one grid follows the floor into the distance.
		vec2 p = place.xz;
		vec2 swell = sin(vec2(dot(p,vec2(0.31,0.17)),dot(p,vec2(-0.12,0.42))));
		float depth = 0.5+0.25*swell.x+0.25*sin(p.y*0.56+1.83*swell.y+p.x*0.14);
		vec3 bed = mix(vec3(0.009,0.091,0.171),vec3(0.052,0.281,0.316),depth);
		vec2 q = p+1.26*swell+0.53*sin(p.yx*0.71+t*0.19);
		float seam = sin(q.x*1.28+q.y*0.49+t*0.18)+cos(q.y*1.56-q.x*0.33-t*0.29)
		           + 0.81*sin(q.x*0.98-q.y*1.35+t*0.23);
		float caustic = 1.0-smoothstep(0.0,0.39,abs(seam));
		bed += vec3(0.039,0.158,0.156)*caustic*(0.13+0.87*depth)*clear;
		ALBEDO = mix(water,bed,clear);
	} else {
		// Fixed platform shadows slide across the moving sleeper windows.
		float stripe = cos(place.x*1.69);
		float light = smoothstep(1.1,3.0,place.y) * (0.75+0.25*stripe);
		ALBEDO = mix(vec3(0.90,0.41,0.11),vec3(1.,0.97,0.76),light);
	}
}
