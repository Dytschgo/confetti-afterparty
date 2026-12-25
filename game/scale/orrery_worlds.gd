extends RefCounted
## The carrier owns the body's axial tilt. Spin only moves the sampling
## coordinates, so attached rings and the direction of sunlight stay put.
const ICE := 0
const MOON := 1
const SUN := 2
const BLUE := 3

var _globes: Dictionary[bool, SphereMesh] = {}
var _shaders: Dictionary[int, Shader] = {}
var _surfaces: Dictionary[int, ShaderMaterial] = {}
var _phase := 0.0

func make(kind: int, radius: float, low: bool) -> Node3D:
	if not _globes.has(low):
		var sphere := SphereMesh.new()
		sphere.height = 2.0
		sphere.radius = 1.0
		sphere.radial_segments = 96 if low else 192
		sphere.rings = 48 if low else 96
		_globes[low] = sphere
	var carrier := Node3D.new()
	var globe := MeshInstance3D.new()
	globe.mesh = _globes[low]
	globe.scale = Vector3.ONE * radius
	globe.material_override = _surface(kind, low)
	globe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	carrier.add_child(globe)
	return carrier

func tick(delta: float) -> void:
	# Integral turns per cycle keep the weather continuous across the wrap.
	_phase = fposmod(_phase + 0.015 * delta, TAU)
	for key in _surfaces:
		_surfaces[key].set_shader_parameter(&"phase", _phase)

func _surface(kind: int, low: bool) -> ShaderMaterial:
	var lod := 4 if low else 0
	var key := lod + kind
	if not _surfaces.has(key):
		var family := mini(kind, SUN)
		var program := lod + family
		if not _shaders.has(program):
			var shader := Shader.new()
			var quality := "const bool fine = false;\n" if low else "const bool fine = true;\n"
			shader.code = COMMON + quality + [WEATHER, REGOLITH, PLASMA][family] + OUTPUT
			_shaders[program] = shader
		var surface := ShaderMaterial.new()
		surface.shader = _shaders[program]
		surface.set_shader_parameter(&"phase", _phase)
		surface.set_shader_parameter(&"turns", [2.0, 1.0, 3.0, 4.0][kind])
		if family == SUN:
			surface.set_shader_parameter(&"blue", kind == BLUE)
		_surfaces[key] = surface
	return _surfaces[key]

const COMMON := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform float phase;
uniform float turns;
varying vec3 axis;
varying vec3 drift;

void vertex() {
	float a = turns * phase;
	float c = cos(a);
	float s = sin(a);
	axis = vec3(c*NORMAL.x - s*NORMAL.z, NORMAL.y, s*NORMAL.x + c*NORMAL.z);
	drift = vec3(cos(17.0*phase), sin(23.0*phase), sin(31.0*phase));
}

// Interpolate a cubic lattice in object space, including across both poles.
vec4 permute(vec4 x) {
	return mod((34.0*x + 1.0)*x, 289.0);
}

float field(vec3 p) {
	vec3 i = mod(floor(p), 289.0);
	vec3 f = fract(p);
	f = f*f*(3.0 - 2.0*f);
	vec4 x = permute(i.xxxx + vec4(0.0, 1.0, 0.0, 1.0));
	vec4 k = permute(x + i.yyyy + vec4(0.0, 0.0, 1.0, 1.0)) + i.zzzz;
	vec4 v = mix(fract(permute(k)/41.0), fract(permute(k+1.0)/41.0), f.z);
	vec2 row = mix(v.xz, v.yw, f.x);
	return mix(row.x, row.y, f.y);
}
"""

const WEATHER := """
// Carry the cloud bands around the storm in its own elliptical tangent plane.
float cyclone(inout vec3 p, vec3 pole, vec2 size, float twist) {
	vec3 up = normalize(pole);
	vec3 east = normalize(vec3(up.z, 0.0, -up.x));
	vec3 north = cross(up, east);
	vec2 d = vec2(dot(p,east), dot(p,north))/size;
	float r2 = dot(d,d) + 12.0*max(0.0, -dot(p,up));
	float w = max(0.0, 1.0 - 0.14*r2);
	if (w > 0.0) {
		float a = twist*w*w*w;
		vec2 shift = ((cos(a)-1.0)*d + sin(a)*vec2(-d.y,d.x))*size;
		p += east*shift.x + north*shift.y;
	}
	return sqrt(r2);
}

vec3 paint(vec3 p, vec3 n, float mu, float px) {
	float eye = cyclone(p, vec3(-0.32,-0.18,0.93), vec2(0.21,0.093), 5.7);
	eye = min(eye, cyclone(p, vec3(0.60,0.32,0.73), vec2(0.12,0.060), -4.8));
	if (fine) {
		eye = min(eye, cyclone(p, vec3(-0.37,0.41,-0.83), vec2(0.18,0.079), -5.2));
	}
	float swell = field(p*vec3(5.0,13.0,5.0) + drift*0.20) - 0.5;
	float eddy = field(p*vec3(13.0,43.0,13.0) + 1.9*swell) - 0.5;
	float mist = 0.0;
	if (fine) {
		mist = (field(p*vec3(39.0,148.0,39.0) + eddy*2.7) - 0.5)
			* (1.0 - smoothstep(0.006,0.035,px));
	}
	float y = p.y + 0.041*swell + 0.016*eddy + 0.004*mist;
	float lanes = 0.50 + 0.25*sin(24.0*y + 0.7*sin(11.0*y)) + 0.16*sin(51.0*y + 1.3);
	float strands = (1.0 - smoothstep(0.010,0.055,px))*sin(123.0*y + 2.2*eddy);
	float ice = smoothstep(0.12,0.94, lanes + 0.088*strands + 0.18*eddy + 0.13*mist);
	vec3 cloud = mix(vec3(0.032,0.24,0.48), vec3(0.54,0.97,0.94), ice);
	float silk = smoothstep(0.72,0.98, sin(31.0*y + 0.8*sin(13.0*y)));
	cloud = mix(cloud, vec3(1.00,0.87,0.66), silk*(0.43 + 0.32*sin(15.0*y) + 0.22*eddy));
	eye += 0.16*eddy + 0.09*mist;
	cloud = mix(cloud, vec3(0.98,0.91,0.74), 0.86*(1.0 - smoothstep(0.03,0.34,abs(eye-0.79))));
	cloud = mix(cloud, vec3(0.046,0.29,0.43), 1.0 - smoothstep(0.18,0.61,eye));
	float sun = dot(n, normalize(vec3(-0.72,0.44,0.58)));
	float day = smoothstep(-0.36,0.23,sun);
	vec3 lit = cloud*(vec3(0.10,0.15,0.29) + day*(0.42 + 0.50*sqrt(max(0.0,sun))));
	return lit + vec3(0.39,0.76,0.88)*(0.22 + 0.78*day)*pow(1.0-mu,3.2);
}
"""

const REGOLITH := """
// Chord distances give circular impact basins even near the limb.
float impact(vec3 p, vec3 center, float radius, float grit) {
	float r = length(p - normalize(center))/radius + 0.08*grit;
	float lip = 1.0 - smoothstep(0.0,0.24,abs(r-1.0));
	float pit = 1.0 - smoothstep(0.54,0.99,r);
	float peak = 1.0 - smoothstep(0.04,0.27,r);
	return radius*(0.084*lip - 0.17*pit + 0.058*peak);
}

vec3 paint(vec3 p, vec3 n, float mu, float px) {
	float rock = field(p*5.8);
	float grit = field(p*26.0 + rock*1.8) - 0.5;
	float dust = 0.0;
	float h = impact(p, vec3(-0.40,0.28,0.87),0.175,grit)
		+ impact(p, vec3(0.35,-0.45,0.82),0.127,grit)
		+ impact(p, vec3(-0.71,-0.36,0.60),0.090,grit)
		+ impact(p, vec3(0.41,0.66,0.63),0.077,grit);
	if (fine) {
		dust = field(p*122.0 + grit*2.1) - 0.5;
		h += impact(p, vec3(-0.19,0.18,0.96),0.058,grit)
			+ impact(p, vec3(0.16,-0.53,0.84),0.045,grit)
			+ impact(p, vec3(-0.84,0.45,0.29),0.110,grit)
			+ impact(p, vec3(-0.37,-0.43,-0.82),0.153,grit);
	}
	// Perturb the light response only, preserving a precise eclipse silhouette.
	vec3 relief = n*(1.0 + h + 0.014*rock + 0.009*grit);
	vec3 facet = normalize(cross(dFdx(relief), dFdy(relief)));
	facet *= sign(dot(n,facet));
	dust *= 1.0 - smoothstep(0.008,0.033,px);
	float highland = smoothstep(0.16,0.86,rock + 0.43*grit + 0.23*dust);
	vec3 slate = mix(vec3(0.057,0.066,0.115), vec3(0.215,0.267,0.358), highland);
	float fill = dot(facet, normalize(vec3(-0.62,0.51,0.53)));
	float sun = dot(n, normalize(vec3(-0.40,0.24,-0.89)));
	float edge = smoothstep(-0.045,0.47,sun)*(0.73 + 0.27*fill);
	return slate*(0.70 + 0.43*fill + 8.0*h) + vec3(1.0,0.79,0.54)*edge
		+ vec3(0.22,0.29,0.42)*pow(1.0-mu,6.0);
}
"""

const PLASMA := """
uniform bool blue;

vec3 paint(vec3 p, vec3 n, float mu, float px) {
	// Slowly drifting convective cells shear the faster threads of plasma.
	float flux = field(p*5.4 + 0.52*drift);
	vec3 q = p + 0.080*(flux-0.5)*drift.zxy;
	float plume = field(q*17.0 - 0.63*drift.yzx);
	float boil = mix(field(q*51.0 + 1.7*plume + drift), 0.5, smoothstep(0.018,0.060,px));
	float grains = 0.0;
	if (fine) {
		grains = (field(q*164.0 + 2.1*boil - drift) - 0.5)*(1.0 - smoothstep(0.006,0.031,px));
	}
	float active_zone = smoothstep(0.43,0.78,flux);
	float line = abs(plume + 0.22*(boil-0.5) - 0.52);
	float flare = active_zone*(1.0 - smoothstep(0.018,0.115 + px,line));
	float spots = active_zone*smoothstep(0.71,0.90,plume);
	float heat = 0.20 + 0.51*sqrt(mu) + 0.32*(flux-0.5) + 0.23*(plume-0.5)
		+ 0.47*(boil-0.5) + 0.39*grains - 0.51*spots;
	vec3 rim = blue ? vec3(0.14,0.34,0.94) : vec3(0.87,0.16,0.026);
	vec3 core = blue ? vec3(0.69,0.90,1.0) : vec3(1.0,0.68,0.16);
	vec3 hot = blue ? vec3(1.0) : vec3(1.0,0.97,0.77);
	vec3 light = mix(rim, core, smoothstep(0.01,0.66,heat));
	return mix(light, hot, smoothstep(0.61,1.03,heat + 0.47*flare));
}
"""

const OUTPUT := """
void fragment() {
	vec3 p = normalize(axis);
	vec3 n = normalize(NORMAL);
	float mu = clamp(dot(n,VIEW), 0.0, 1.0);
	vec3 c = clamp(paint(p,n,mu,length(fwidth(p))), 0.0, 1.0);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
"""
