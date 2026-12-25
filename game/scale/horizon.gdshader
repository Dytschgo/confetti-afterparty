shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 horizon : source_color;
uniform vec3 zenith : source_color;
uniform bool submerged = false;
uniform bool polar = false;
uniform bool animated = false;
varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec3 ray = normalize(world - CAMERA_POSITION_WORLD);
    float altitude = smoothstep(-0.08, 0.54, ray.y);
    vec3 color = mix(horizon, zenith, altitude);
    if (submerged) {
        // The distant surface stays anchored to the ocean as the player walks.
        // Two intersecting swells catch the light above the observation dome.
        float t = animated ? TIME * 0.23 : 0.0;
        float up = smoothstep(0.05, 0.85, ray.y);
        vec2 plane = ray.xz / max(0.23, ray.y) + CAMERA_POSITION_WORLD.xz * 0.022;
        vec2 drift = vec2(sin(plane.y * 6.0 + t), sin(plane.x * 4.5 - t));
        vec2 p = plane + drift * 0.075;
        float waves = sin(p.y * 29.0 + 1.7 * sin(p.x * 8.0 + t) - t)
                    + sin(p.x * 13.0 - 1.6 * sin(p.y * 14.0 - t) + t);
        float glint = smoothstep(1.3, 2.0, waves) * smoothstep(0.31, 0.84, ray.y);
        // At the edge of the seabed the water colour depends only on
        // sightline elevation. Keep this gradient paired with Depth.
        color = mix(vec3(0.014,0.082,0.19), vec3(0.042,0.273,0.41),
                    smoothstep(-0.23,0.11,ray.y));
        color = mix(color, horizon, smoothstep(0.0, 0.37, ray.y));
        color += vec3(0.025, 0.30, 0.26) * up;
        color += vec3(0.15, 0.42, 0.38) * glint;
        // Project the slant of the incoming light onto the distant water.
        // A broad scatter lobe carries finer streaks into the depths.
        vec2 slope = ray.xz + vec2(0.31, -0.13) * ray.y + CAMERA_POSITION_WORLD.xz * 0.012;
        slope *= inversesqrt(max(0.012, dot(slope,slope)));
        float beam = dot(slope, vec2(13.4, 7.5));
        float spread = dot(slope, vec2(-6.7, 11.3));
        float phase = beam + 0.44*sin(spread + t*0.37);
        float fan = smoothstep(-0.52,1.75,sin(phase + t*0.36)+0.88*sin(2.27*phase - t*0.4));
        float streak = smoothstep(0.15,1.94,sin(5.1*phase+t*0.41)+sin(8.2*beam-spread-t*0.19));
        float veil = smoothstep(0.0,0.28,ray.y)*(1.0-smoothstep(0.55,0.86,ray.y));
        color += vec3(0.084,0.235,0.202)*veil*(0.66*fan+streak*(0.11+0.38*fan));
    }
    if (polar) {
        float clock = animated ? TIME * 0.15 : 0.0;
        float phi = atan(ray.x, -ray.z);
        float wave = 0.34 + 0.09 * sin(4.0 * phi + clock) + 0.06 * sin(11.0 * phi - clock);
        float y = ray.y - wave;
        float ribbons = smoothstep(-0.02, 0.01, y) * exp(-abs(y) * 9.0);
        ribbons *= 0.76 + 0.16 * sin(110.0 * phi + y + clock) + 0.08 * sin(260.0 * phi + clock);
        color += mix(vec3(0.02, 0.75, 0.63), vec3(0.72, 0.14, 0.62), smoothstep(-0.1, 0.25, y)) * ribbons;
    }
    ALBEDO = color;
}
