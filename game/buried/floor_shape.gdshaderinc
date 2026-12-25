// Rim vertices sit on the unit square: n is the edge normal, t the signed offset along the edge.
// The scalloped square and plus place them on the floor shader's own boundary (its discards in
// confetti.gdshader): scoops at the edge middles, arm tips, rounded tip shoulders and inner corners.
vec2 floor_edge(int shape, vec2 q) {
	bool x_side = abs(q.x) >= abs(q.y);
	vec2 n = x_side ? vec2(sign(q.x), 0.0) : vec2(0.0, sign(q.y));
	float t = x_side ? q.y : q.x;
	vec2 along = x_side ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
	float s = abs(t);
	if (shape == 4) {
		float scoop = 0.34 * max(0.0, 1.0 - (s / 0.5) * (s / 0.5));
		return 0.964 * (n * (1.0 - scoop) + along * t);
	}
	vec2 c = s <= 0.5 ? mix(vec2(0.97, 0.0), vec2(0.90, 0.30), s / 0.5)
		: mix(vec2(0.90, 0.30), vec2(0.412, 0.412), (s - 0.5) / 0.5);
	return n * c.x + along * sign(t) * c.y;
}

vec2 floor_outline(int shape, vec2 q, float phase) {
	if (shape == 0) {
		// Strip: 1.155 × 0.356 of the floor size, which already carries the 1.24 strip factor.
		return q * vec2(0.931, 0.287);
	}
	if (shape == 3) {
		// The atlas card is a thin slip laid diagonally: 1.168 × 0.299 with the 1.24 factor, slanted ends.
		return vec2(q.x * 0.85 + q.y * 0.10, q.y * 0.24);
	}
	if (dot(q, q) < 1e-6) {
		return vec2(0.0);
	}
	float angle = atan(q.y, q.x);
	vec2 dir = vec2(cos(angle), sin(angle));
	if (shape == 1) {
		// Torn square: 0.906 × 0.871.
		return q * vec2(0.88, 0.85) * (1.0 + 0.04 * sin(angle * 5.0 + phase));
	}
	if (shape == 2) {
		// Round disc: 0.911 across.
		return dir * 0.905 * (1.0 + 0.03 * sin(angle * 3.0 + phase));
	}
	return floor_edge(shape, q);
}

// Soften high-frequency dye contrast only when the projected scrap is small.
// The neutral term is the mean of the seven floor colours in Compatibility.
// The coverage of every folded silhouette stays entirely geometric.
vec3 filter_paper_dye(vec3 dye, vec3 accent, float weight, float half_span, float depth, float projection_px) {
	float width_px = half_span * projection_px / max(0.01, depth);
	float unresolved = 1.0 - smoothstep(1.0, 15.0, width_px);
	vec3 local_dye = mix(vec3(0.767, 0.696, 0.608), accent, weight);
	return mix(dye, local_dye, 0.24 * unresolved);
}
