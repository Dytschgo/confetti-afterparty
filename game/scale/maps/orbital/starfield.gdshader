shader_type spatial;
render_mode unshaded, cull_front, fog_disabled;

// Deep space in four depths. The galactic plane, nebulae and the farthest
// stars keep the same bearing from every window; three nearer star shells
// and the cosmic dust sit on finite spheres round the pavilion, so they
// slide against each other as the camera crosses the court. Two distant
// ringed moons hang low over the southern sky.
varying vec3 world;
uniform bool detailed = true;
// Each strike of the clock turns the whole sky about the zenith.
uniform float turn = 0.0;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 seed(vec2 p) {
	vec3 v = fract(p.xyx * vec3(.1031, .1030, .0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.xxy + v.yzz) * v.zyx);
}

float cloud(vec2 p) {
	vec2 cell = floor(p);
	vec2 q = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(seed(cell).x, seed(cell + vec2(1, 0)).x, q.x),
		mix(seed(cell + vec2(0, 1)).x, seed(cell + vec2(1)).x, q.x), q.y);
}

// Seam-free cube coordinates for a direction (six faces side by side).
vec2 cube(vec3 ray) {
	vec3 d = abs(ray);
	if (d.x > max(d.y, d.z)) {
		return ray.zy / d.x + vec2(7. * sign(ray.x), 0.);
	} else if (d.y > d.z) {
		return ray.xz / d.y + vec2(0., 4. * sign(ray.y));
	}
	return ray.xy / d.z + vec2(3. * sign(ray.z), -8.);
}

// Where the view ray meets a sphere of this radius round the pavilion.
vec3 shell(vec3 eye, vec3 ray, float radius) {
	float b = dot(eye, ray);
	float t = -b + sqrt(max(b * b - dot(eye, eye) + radius * radius, 0.));
	return normalize(eye + ray * t);
}

// Leave a gutter around each cell, including the six cube-face seams.
vec3 stars(vec2 p, float scale, float pixel) {
	vec3 r = seed(floor(p * scale));
	vec2 d = fract(p * scale) - (.18 + .64 * r.xy);
	float radius = mix(.016, .069, pow(r.z, 8.));
	float dist = length(d);
	float aa = max(.002, pixel * scale * .56);
	float spark = (1. - smoothstep(radius - aa, radius + aa, dist)) * min(1., radius / aa);
	float rays = max(0., 1. - min(abs(d.x), abs(d.y)) * 68. - dist * 6.);
	float shine = spark + step(.992, r.z) * (.55 * rays + .23 * exp(-dist * 13.));
	return mix(vec3(.62, .78, 1.), vec3(1., .83, .59), step(.83, r.x))
		* shine * smoothstep(.48, 1., r.z);
}

float cell3(vec3 p) {
	p = fract(p * .3183099 + vec3(.1, .2, .3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Value noise on the direction itself, so the clouds have no seams.
float mist(vec3 p) {
	vec3 i = floor(p);
	vec3 f = smoothstep(vec3(0.), vec3(1.), fract(p));
	return mix(mix(mix(cell3(i), cell3(i + vec3(1, 0, 0)), f.x),
			mix(cell3(i + vec3(0, 1, 0)), cell3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(cell3(i + vec3(0, 0, 1)), cell3(i + vec3(1, 0, 1)), f.x),
			mix(cell3(i + vec3(0, 1, 1)), cell3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float billow(vec3 p) {
	float sum = mist(p) * .55 + mist(p * 2.13 + 7.1) * .29;
	if (detailed) {
		sum += mist(p * 4.7 + 3.7) * .16;
	} else {
		sum += .08;
	}
	return sum;
}

vec3 nebulae(vec3 ray) {
	vec3 p = ray * 3.1;
	vec3 warp = vec3(mist(p + 11.0), mist(p + 23.0), mist(p + 37.0)) - .5;
	float violet = smoothstep(.40, .76, billow(p + warp * 1.7));
	float rose = smoothstep(.48, .80, billow(p * 1.45 - warp * 2.0 + 5.0));
	float gold = smoothstep(.55, .83, billow(p * 2.0 + warp * 2.4 + 19.0));
	float lane = smoothstep(.34, .72, billow(ray * 9.0 + warp * 3.0));
	float height = smoothstep(-.18, .2, ray.y) * (1.0 - .45 * smoothstep(.72, 1.0, ray.y));
	vec3 colour = vec3(.30, .11, .56) * violet;
	colour += vec3(.66, .14, .50) * rose * (.45 + .55 * violet);
	colour += vec3(.92, .55, .22) * gold * gold * (.3 + .7 * rose);
	colour *= (.55 + .65 * lane) * height;
	if (detailed) {
		float dust = smoothstep(.62, .9, mist(ray * 46.0 + warp * 4.0));
		colour += vec3(1.0, .72, .36) * dust * gold * height * .2;
	}
	return colour;
}

// A distant moon: banded, lit from the galactic core, with a tilted ring
// whose far half passes behind the disc. Returns colour and coverage.
vec4 moon(vec3 ray, vec3 axis, float size, float tilt, vec3 base, vec3 stripe, vec3 dust, float pixel) {
	float along = dot(ray, axis);
	if (along < .9) {
		return vec4(0.);
	}
	vec3 u = normalize(cross(axis, vec3(0., 1., 0.)));
	vec3 v = cross(u, axis);
	vec2 q = vec2(dot(ray, u), dot(ray, v)) / (along * size);
	float aa = max(pixel / size, .004) * 1.5;
	float r = length(q);
	float disc = 1. - smoothstep(1. - aa, 1. + aa, r);
	vec3 normal = vec3(q, sqrt(max(0., 1. - r * r)));
	float lit = clamp(dot(normal, normalize(vec3(-.55, .42, .72))), 0., 1.);
	float bands = .5 + .5 * sin(q.y * 9.0 + 1.7 * sin(q.x * 3.1 + q.y * 2.0));
	vec3 globe = mix(base, stripe, smoothstep(.25, .85, bands)) * (.08 + 1.05 * lit);
	globe += vec3(.5, .7, 1.) * pow(1. - normal.z, 3.) * .25 * disc;
	vec2 rq = vec2(q.x * cos(tilt) - q.y * sin(tilt), q.x * sin(tilt) + q.y * cos(tilt));
	float e = length(vec2(rq.x, rq.y / .26));
	float ring = smoothstep(1.32, 1.36, e) * (1. - smoothstep(2.05, 2.1, e));
	ring *= .55 + .45 * sin(e * 31.0) * sin(e * 7.0 + 1.0);
	ring *= step(abs(rq.y), 2.2);
	float behind = step(0., rq.y) * disc;
	float band = ring * (1. - behind);
	vec3 colour = mix(globe * disc, dust * (.35 + .65 * smoothstep(-.4, .6, rq.x)), band);
	return vec4(colour, max(disc, band * .9));
}

// A long comet: azimuth is measured from north towards east.
vec3 comet(vec3 ray) {
	vec2 at = vec2(atan(ray.x, -ray.z), asin(clamp(ray.y, -1.0, 1.0)));
	vec2 head = vec2(.80, .41);
	vec2 bend = vec2(.60, .66);
	vec2 tail = vec2(.22, .72);
	float best = 8.0;
	float along = 0.0;
	vec2 from = head;
	for (int i = 1; i <= 14; i++) {
		float f = float(i) / 14.0;
		vec2 to = mix(mix(head, bend, f), mix(bend, tail, f), f);
		vec2 seg = to - from;
		float h = clamp(dot(at - from, seg) / dot(seg, seg), 0.0, 1.0);
		float d = length(at - from - seg * h);
		if (d < best) {
			best = d;
			along = (float(i - 1) + h) / 14.0;
		}
		from = to;
	}
	float width = mix(.006, .045, along);
	float streak = exp(-pow(best / width, 2.0)) * pow(1.0 - along, 1.4);
	float fibres = .72 + .28 * sin(along * 41.0 + best * 420.0);
	vec3 colour = mix(vec3(1.0, .80, .48), vec3(.26, .72, .80), smoothstep(.05, .42, along));
	colour = mix(colour, vec3(.55, .25, .82), smoothstep(.45, .95, along));
	float core = length(at - head);
	return colour * streak * fibres * .95 + vec3(1.0, .93, .74) * exp(-pow(core / .009, 2.0))
		+ vec3(1.0, .66, .32) * exp(-core * 46.0) * .5;
}

void fragment() {
	vec3 ray = normalize(world - CAMERA_POSITION_WORLD);
	vec3 eye = CAMERA_POSITION_WORLD;
	mat2 wheel = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	ray.xz = wheel * ray.xz;
	eye.xz = wheel * eye.xz;
	float pixel = max(length(dFdx(ray)), length(dFdy(ray)));
	vec2 sky = cube(ray);
	// Milky Way: a warped band obliquely across the zenith with a warm
	// bulge, dark dust lanes along its spine and a denser star cloud.
	vec2 plane = vec2(ray.x - .37 * ray.z, ray.y + .42 * ray.x + .15 * ray.z);
	float veil = cloud(plane * 6. + ray.z * 2.);
	float knots = cloud(plane * 19. + veil * 2.);
	float wisps = detailed ? cloud(plane * 61. + knots * 2. + veil) : .5;
	float band = plane.y - .14 + .28 * (veil - .5) + .11 * (knots - .5) + .046 * (wisps - .5);
	float glow = exp(-abs(band) * 4.6);
	float spine = exp(-abs(band) * 13.0);
	float bulge = exp(-length(plane - vec2(-.38, .12)) * 3.2) * spine;
	float lanes = smoothstep(.45, .75, cloud(plane * 27. + veil * 3.)) * spine;
	vec3 dusk = mix(vec3(.022, .03, .08), vec3(.075, .1, .21), glow);
	vec3 nebula = mix(vec3(.16, .37, .56), vec3(.5, .23, .54), .5 + .47 * ray.x);
	dusk += nebula * glow * (.16 + .34 * veil + .46 * knots) * (.38 + .52 * wisps);
	dusk += vec3(.95, .74, .5) * (spine * .16 + bulge * .55) * (.6 + .4 * knots);
	dusk *= 1. - .62 * lanes;
	dusk += nebulae(ray) * (.72 + .5 * glow);
	dusk += comet(ray);
	// Fixed far stars, then three nearer shells with growing parallax.
	dusk += stars(sky, 23., pixel);
	if (detailed) {
		dusk += stars(sky, 58., pixel) * .62;
		dusk += stars(sky + 3.7, 96., pixel) * (.25 + 1.2 * glow);
	}
	dusk += stars(cube(shell(eye, ray, 900.)) + 1.3, 31., pixel) * .7;
	dusk += stars(cube(shell(eye, ray, 260.)) + 2.9, 17., pixel) * .55;
	if (detailed) {
		dusk += stars(cube(shell(eye, ray, 140.)) + 5.3, 11., pixel) * .45;
		// Cosmic dust: faint warm motes on the nearest shell.
		vec3 near = shell(eye, ray, 120.);
		float motes = smoothstep(.83, .97, mist(near * 180.)) * smoothstep(.4, .7, mist(near * 7. + 3.));
		dusk += vec3(.9, .75, .6) * motes * .07;
	}
	// Two ringed moons low in the southern sky occlude everything above.
	vec4 amber = moon(ray, normalize(vec3(-.55, .32, .77)), .052, .42,
		vec3(.62, .36, .2), vec3(.95, .74, .46), vec3(.9, .78, .6), pixel);
	dusk = mix(dusk, amber.rgb, amber.a);
	vec4 frost = moon(ray, normalize(vec3(.66, .2, .72)), .027, -.3,
		vec3(.25, .42, .62), vec3(.72, .86, .95), vec3(.7, .82, .95), pixel);
	dusk = mix(dusk, frost.rgb, frost.a);
	ALBEDO = OUTPUT_IS_SRGB ? dusk : pow(dusk, vec3(2.2));
}
