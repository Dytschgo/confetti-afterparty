shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// A neon tube hanging round one section of an encore, with its light falling
// to the floor. It covers pale paper, which light alone would drown in.
uniform vec3 tint : source_color = vec3(1.0, 0.8, 0.35);
uniform float reveal = 1.0;
uniform float gain = 0.0;
uniform float trace = 0.0; // A faint sign of what comes next.
uniform bool one_way = false; // Half a ring opens from its start only.
uniform float rise = 0.0; // A cleared section lets its tube go up.

void fragment() {
	// UV.x runs along the outline, UV.y is height. A ring opens from the
	// stage on both sides at once.
	float along = one_way ? 1.0 - UV.x : abs(UV.x * 2.0 - 1.0);
	float drawn = smoothstep(1.0 - reveal - 0.02, 1.0 - reveal + 0.02, along);
	float head = drawn * (1.0 - smoothstep(0.0, 0.07, along - (1.0 - reveal))) * step(reveal, 0.999);
	float shown = max(drawn, trace);
	float level = mix(0.60, 0.93, rise);
	float off = abs(UV.y - level);
	float px = fwidth(UV.y);
	float thick = max(0.017, px * 0.8);
	float tube = 1.0 - smoothstep(thick, thick + px, off);
	float halo = 0.55 * exp(-off * off * 260.0);
	float veil = step(UV.y, level) * 0.42 * pow(UV.y / level, 1.4) * (1.0 - rise);
	float core = tube * (1.0 - smoothstep(0.0, thick, off));
	ALBEDO = mix(tint * tint * mix(1.0, 1.7, tube), vec3(1.0, 0.96, 0.88), clamp(0.65 * core + 0.6 * head * tube, 0.0, 1.0));
	ALPHA = clamp(gain * shown * max(tube, max(halo, veil) * (1.0 + head)), 0.0, 1.0);
}
