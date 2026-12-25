extends MeshInstance3D
## A compact pressure front anchored to the pickup. Pulse time follows blast.wav.
const DURATIONS := [0.55,0.66,0.76,0.86,0.96]
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float age;
uniform float strength;
uniform vec3 color;
uniform bool polar;
uniform int tier;
uniform float duration;
uniform bool reduced;
uniform bool tempered;
uniform bool windshield;

// A folding polar sector keeps the inscription count independent of draw calls.
// Distances are in local radii. The inside remains clear for the aim and intake.
float sector(float angle, float count) {
	return (fract(angle * count / TAU + 0.5) - 0.5) * TAU / count;
}

vec4 inscription(float r, float angle, float front, float pixel) {
	float reveal = smoothstep(0.056,0.15,age);
	float close = smoothstep(duration-0.19,duration,age);
	float second = smoothstep(0.115,0.193,age);
	float third = smoothstep(0.205,0.30,age);
	float turn = (reduced ? 0.62 : 1.0) * (1.32*age + 0.28*reveal + 0.46*close);
	float radius = max(front,0.25) * (1.0 - 0.27*close);
	float s = r/radius;
	float aa = clamp(pixel/radius,0.002,0.025);
	if (s < 0.24 || s > 1.09 || reveal <= 0.0) {
		return vec4(0.0);
	}
	// Four compass stones and a split inner guide ring.
	float a = angle - turn;
	float stone = abs(sector(a,4.0));
	float gem = abs(s-0.85) + stone*0.74;
	float guide = max(abs(s-0.85)-0.009,0.086-stone);
	float line = min(guide,abs(gem-0.081)-0.013);
	float accent = gem-0.035;
	float spark = 0.0;
	if (tier >= 2) {
		// The second hit seats a counter-rotating band of engraved glyphs.
		float b = angle + turn*0.82;
		float offset = s-(0.64+0.07*second);
		float cell = sector(b,24.0);
		float family = sector(b-cell,8.0);
		vec2 p = vec2(cell*0.72,offset);
		float rune = max(abs(p.x),abs(p.y)-0.049);
		if (family > 0.05) {
			rune = abs(abs(p.x)+abs(p.y)-0.043)*0.707;
		} else if (family < -0.05) {
			rune = max(abs(abs(p.x)-p.y-0.01)*0.707,abs(p.y-0.005)-0.029);
		} else {
			rune = min(rune,max(abs(p.y-0.017),abs(p.x)-0.035));
		}
		float engraving = min(rune-0.010,abs(offset+0.091)-0.008);
		line = min(line,engraving+(1.0-second)*0.065);
		spark += second*(1.0-smoothstep(0.193,0.31,age));
	}
	if (tier >= 3) {
		// Two interlocked triangles. Their closest edge is clear of the reticle.
		float c = angle - turn*0.65;
		float edge = 0.29 + 0.025*(1.0-second);
		float first = abs(s*cos(sector(c,3.0))-edge);
		float other = abs(s*cos(sector(c+PI,3.0))-edge);
		float star = min(first,other)-0.009+(1.0-second)*0.055;
		accent = min(accent,star);
	}
	if (tier >= 4) {
		// Six orbital crowns lock on the final beat. In Low only the main
		// contour remains, without the additional moving tracer segments.
		float arm = abs(sector(angle+turn*0.52,6.0));
		float crown = abs(abs(s-0.52)+arm*0.49-0.072)-0.013;
		line = min(line,crown+(1.0-third)*0.11);
		// Six split sun lances unfold outside the compass. Their tips
		// answer the three hammer notes without brightening the sightline.
		if (tempered && s > 0.85 && arm < 0.11 && age > 0.248) {
			float open_tip = smoothstep(0.248,0.300,age);
			float echo = smoothstep(0.364,0.394,age)-smoothstep(0.394,0.456,age);
			float final_note = smoothstep(0.469,0.502,age)-smoothstep(0.502,0.63,age);
			float reach = open_tip*(0.105 + (reduced ? 0.0 : 0.034*(echo+final_note)));
			float h = s-0.883;
			float spear = abs(h-0.5*reach) + 0.93*arm - 0.5*reach;
			float barb = max(abs(h+0.51*arm-0.066)-0.009,arm-0.084);
			float shape = reduced ? spear : min(abs(spear)-0.011,barb);
			accent = min(accent,shape+(1.0-open_tip)*0.10);
		}
		if (!reduced) {
			float orbit = fract((angle+turn*1.42)*3.0/TAU);
			float tail = max(abs(s-0.905-0.038*orbit)-0.016*orbit,0.26-orbit);
			accent = min(accent,tail+(1.0-third)*0.06);
		}
		spark += third*(1.0-smoothstep(0.30,0.45,age));
	}
	float d = min(line,accent);
	float ink = 1.0-smoothstep(0.011,0.021+aa,d);
	float light = 1.0-smoothstep(-aa,aa,d);
	vec3 enamel = mix(vec3(0.19,0.97,1.0),vec3(0.98,0.40,1.0),0.5+0.5*cos(3.0*a));
	vec3 alloy = tier >= 3 ? vec3(1.0,0.81,0.32) : vec3(0.96,0.97,1.0);
	// Reuse the engraved seal, its centre clearance, motion and reduced alpha.
	if (tempered && tier == 4) {
		enamel = mix(vec3(1.0,0.14,0.035),vec3(1.0,0.79,0.18),0.5+0.5*cos(6.0*a));
		alloy = vec3(1.0,0.95,0.73);
	}
	vec3 pigment = mix(enamel,alloy,1.0-smoothstep(-aa,aa,accent-line));
	pigment = mix(pigment,vec3(1.0),0.58*spark);
	return vec4(mix(vec3(0.062,0.012,0.16),pigment,light),ink*reveal*(1.0-close));
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a = atan(q.y,q.x + 0.00001);
	float r = length(q);
	float t = clamp((age-0.056)/0.49,0.0,1.0);
	float front = age<0.056 ? mix(0.44,0.07,age/0.056) : 0.075+0.84*(1.0-pow(1.0-t,3.0));
	float d = abs(r-front);
	float corona = 1.0-smoothstep(0.004,0.024,d);
	float skirt = 1.0-smoothstep(0.001,0.012,abs(r-front*0.81));
	float ray = floor(a*19.0);
	float length_scale = fract(sin(ray*27.377)*589.37);
	float arc = step(0.26,sin(7.0*a+6.0*t));
	float lines = smoothstep(0.82,0.99,sin(119.38*a))*length_scale;
	lines *= smoothstep(front*0.42,front,r)*(1.0-smoothstep(front,front+0.16*length_scale,r));
	float fade = 1.0-smoothstep(0.17,0.55,age);
	ALBEDO = color*(0.72+0.6*skirt+0.7*lines)+vec3(0.7)*corona;
	float glow = min(0.9,corona+0.78*skirt*arc+lines+0.48*exp(-d*25.0));
	if (!polar) {
		// Ink the pressure rim against bright banks. Three rotating, tapered
		// arcs echo the paths that carry the scraps back to the nozzle.
		float stroke = fract(a*0.47746483 - t*0.62);
		float taper = smoothstep(0.0,0.15,stroke)*(1.0-smoothstep(0.68,1.0,stroke));
		float edge = 1.0-smoothstep(0.025,0.043+0.014*taper,d);
		float ribbon = 1.0-smoothstep(0.002,0.012,abs(r-front+0.057+0.048*stroke));
		ribbon *= taper*smoothstep(0.09,0.31,front);
		vec3 fringe = mix(color,vec3(0.13,0.96,1.0),taper);
		ALBEDO = mix(ALBEDO,mix(vec3(0.076,0.013,0.18),fringe,corona),edge);
		ALBEDO = mix(ALBEDO,vec3(0.98,0.91,1.0),1.0-smoothstep(0.002,0.011,d));
		ALBEDO = mix(ALBEDO,fringe,ribbon);
		glow = max(glow,0.94*max(edge,ribbon));
	}
	ALPHA = glow*fade*strength;
	if (tier > 0) {
		vec4 seal = inscription(r,a,front,fwidth(r));
		float alpha = seal.a*(reduced ? 0.65 : 0.94);
		float remaining = ALPHA*(1.0-alpha);
		ALPHA = alpha+remaining;
		ALBEDO = (seal.rgb*alpha+ALBEDO*remaining)/max(ALPHA,0.001);
	}
	// Keep the aiming pip and its high-contrast keyline clear at every beat.
	if (windshield) {
		ALPHA *= smoothstep(0.18,0.24,r);
	}
}
"""
var mat := ShaderMaterial.new()
var age := 1.0
var duration := 0.55
var _windshield: Camera3D
const GLASS_DEPTH := 0.23
const GLASS_SPAN := 0.39

func _ready() -> void:
	mesh = QuadMesh.new()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.shader = Shader.new()
	mat.shader.code = SHADER
	material_override = mat
	hide()

# The equalizer quad spans two units; the Q seal spans one. Keep a face-on
# pose on high piles. At the floor, tilt about the horizontal camera axis
# just enough to keep the full lower edge above the tiles.
static func deck_pose(camera: Camera3D, center: Vector3, radius: float, span: float) -> Transform3D:
	var basis := camera.global_basis.orthonormalized()
	var clearance := clampf((center.y-0.035)/radius,0.0,1.0)
	if basis.y.y > clearance:
		var pitch := -1.0 if basis.z.y < 0.0 else 1.0
		var depth := sqrt(1.0-clearance*clearance)
		var flat := Vector3.UP.cross(basis.x).normalized()
		basis.y = Vector3.UP*clearance + flat*(depth*pitch)
		basis.z = basis.x.cross(basis.y)
	return Transform3D(basis.scaled(Vector3.ONE*(2.0*radius/span)),center)

# The collector's rollers hit the ground below the dashboard. Project the
# seal onto the windscreen while the wave on the floor stays on that hit.
# The diameter is a fraction of viewport height, clear of the gauges.
func _glass_pose() -> Transform3D:
	var span := 2.0 * GLASS_DEPTH * tan(deg_to_rad(_windshield.fov * 0.5)) * GLASS_SPAN
	return _windshield.global_transform * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*span), Vector3.FORWARD*GLASS_DEPTH)

func fire(eye: Camera3D, point: Vector3, low: bool, polar := false, tier := 0, seated := false) -> void:
	var size := clampf(eye.global_position.distance_to(point)*1.15,0.4,4.5)
	var center := point.lerp(eye.global_position,0.18)
	_windshield = eye if seated and not polar else null
	mat.set_shader_parameter("windshield", _windshield != null)
	if _windshield:
		global_transform = _glass_pose()
	elif polar:
		global_transform = Transform3D(eye.global_basis.scaled(Vector3.ONE*size),center)
	else:
		global_transform = deck_pose(eye,center,size*0.5,1.0)
	var level := 0 if polar else clampi(tier,0,DURATIONS.size()-1)
	duration = DURATIONS[level]
	mat.set_shader_parameter("tier",level)
	mat.set_shader_parameter("duration",duration)
	mat.set_shader_parameter("reduced",low)
	mat.set_shader_parameter("polar",polar)
	mat.set_shader_parameter("strength",0.45 if low else 1.0)
	mat.set_shader_parameter("color",Vector3(0.18,0.97,0.95) if polar else Vector3(0.62,0.26,1.0))
	age = 0.0
	mat.set_shader_parameter("age",age)
	show()

func tick(delta: float) -> void:
	if visible:
		age += delta
		mat.set_shader_parameter("age",age)
		if age >= duration:
			hide()
		elif _windshield:
			global_transform = _glass_pose()
