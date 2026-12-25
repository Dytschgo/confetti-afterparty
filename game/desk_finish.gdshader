shader_type spatial;
render_mode cull_disabled;

// Local to the imported reception counter. The same three opaque surfaces
// retain their PBR tints, metallic factors and two-sided lighting.
uniform vec4 tint : source_color = vec4(1.0);
uniform float matte;
uniform float metal;
varying vec3 board;

void vertex() {
    board = VERTEX;
}

void fragment() {
    if (!FRONT_FACING) {
        NORMAL = -NORMAL;
    }
    ALBEDO = tint.rgb;
    METALLIC = metal;
    ROUGHNESS = matte;
    if (metal > 0.2) {
        // Two soft shapes in the satin reflection. A warm lobby opening
        // and the cooler bank of west windows. No screen or cubemap lookup.
        vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normalize(NORMAL));
        float warm = smoothstep(0.926, 0.999, dot(ray, vec3(0.179, 0.080, 0.980)));
        float cool = smoothstep(0.895, 0.995, dot(ray, vec3(-0.640, 0.070, 0.765)));
        EMISSION = vec3(0.078, 0.058, 0.033) * warm + vec3(0.028, 0.042, 0.052) * cool;
    } else {
        // Long grain along the worktop and cornice. Use vertical fibres
        // on the narrow rack dividers. Filter by phase in radians per pixel.
        bool stile = board.z < -0.86 && board.y > 1.41 && board.y < 2.35 && matte > 0.44;
        vec2 p = stile ? board.yx : vec2(board.x, board.z + board.y);
        float phase = p.y * 89.0 + 1.15 * sin(p.x * 4.2 + p.y * 12.0) + 0.48 * sin(p.x * 9.1);
        float pixel = fwidth(phase);
        float swath = sin(phase) * (1.0 - smoothstep(0.55, 2.4, pixel));
        float fibre = sin(phase * 2.62 + p.x * 2.8) * (1.0 - smoothstep(0.22, 0.89, pixel));
        ALBEDO *= 1.0 + 0.047 * swath + 0.024 * fibre;
        ROUGHNESS -= 0.014 * swath;
    }
}
