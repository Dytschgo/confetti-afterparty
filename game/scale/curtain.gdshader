shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
// Lit here and not by the lamps: the velvet covers a third of a wide picture.
// Half a velvet curtain, modelled drawn shut in ballroom_morning.py. x = 0 stands
// at the post. INSTANCE_CUSTOM: x 1 on a north bay, which has the sun behind it,
// y the turn of this bay in the row, 0 to 1.
uniform float open = 1.0;
uniform float behind = 1.0; // Strength of the sun behind the north bays.
uniform float hour = 1.0;
uniform float lamps = 1.0; // The chandeliers together, 0 to 1 and a little over.
varying float high;
const float WIDTH = 1.70;
varying flat vec3 tint;
varying flat float metal;
varying float glow;
varying float pleat;
varying float turned;

void vertex() {
	float turn = clamp(open * 1.6 - INSTANCE_CUSTOM.y * 0.6, 0.0, 1.0);
	// The head runs along the rail first and the hem swings after it.
	float drawn = smoothstep(0.0, 1.0, clamp(turn * 1.3 - 0.3 * (1.0 - VERTEX.y / 6.94), 0.0, 1.0));
	float tie = VERTEX.y - 1.94;
	float held = 0.185 + 0.075 * smoothstep(0.0, 4.6, tie) + 0.05 * smoothstep(0.0, 1.5, -tie);
	float gather = mix(1.0, held, drawn);
	float swing = sin(drawn * PI) * 0.16 * (1.0 - VERTEX.y / 6.94);
	VERTEX.x = VERTEX.x * gather + swing;
	// Folded cloth stands deeper than hanging cloth.
	VERTEX.z = 0.165 + (VERTEX.z - 0.165) * mix(1.0, 1.55, drawn) + 0.035 * drawn;
	// It falls in front of the window sill and the foot of the post, which
	// stand 0.23 and 0.37 m out from the wall.
	float low = 1.0 - smoothstep(1.27, 1.90, VERTEX.y);
	VERTEX.z += low * mix(0.27, 0.13, smoothstep(0.36, 0.55, VERTEX.x));
	NORMAL = normalize(vec3(NORMAL.x, NORMAL.y, NORMAL.z * mix(1.0, 0.42, drawn)));
	pleat = NORMAL.z;
	turned = NORMAL.x;
	high = VERTEX.y / 6.94;
	tint = COLOR.rgb;
	metal = UV.x;
	glow = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec3 dye = pow(tint, vec3(2.2));
	// The right half is the same panel mirrored, so the winding says nothing.
	vec3 n = normalize(dot(NORMAL, VIEW) < 0.0 ? -NORMAL : NORMAL);
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.0);
	// Skylight from the open gable, floor light from below, chandeliers above.
	// A pleat is lit from one side and dark where it turns into the next one.
	float facing = clamp(abs(pleat), 0.0, 1.0);
	float side = (0.16 + 0.84 * facing * facing) * (0.86 + 0.42 * turned * sign(pleat));
	vec3 light = mix(vec3(0.15, 0.12, 0.20), vec3(1.35, 1.16, 1.0), hour) * side;
	light += vec3(0.80, 0.56, 0.30) * lamps * (0.35 + 0.65 * high) * side;
	ALBEDO = dye * light;
	if (metal > 0.5) {
		ALBEDO += dye * (0.10 + 0.25 * rim);
	} else {
		// The nap of velvet catches light along its edge.
		ALBEDO += dye * (0.05 + 0.38 * rim) * mix(0.45, 1.0, hour);
		// Sun through the cloth: bright where one layer hangs across the light,
		// dark where a pleat turns edge on and doubles up.
		float thin = pow(clamp(abs(pleat), 0.0, 1.0), 3.0);
		ALBEDO += vec3(0.50, 0.040, 0.020) * glow * behind * (0.05 + 0.62 * thin);
	}
}
