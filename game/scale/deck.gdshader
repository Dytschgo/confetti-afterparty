shader_type spatial;
#include "res://game/scale/stage_light.gdshaderinc"

// World-aligned stone aggregate. Fade the two fine bands beyond their pixel footprint.
uniform vec3 stone : source_color;
uniform vec3 rim : source_color;
#include "res://game/scale/bank_contact.gdshaderinc"
uniform float carriage_x = 0.0;
uniform vec2 carriage_span = vec2(-1000.0,1000.0);
uniform bool polished = false;
uniform float base_roughness = 0.41;
uniform float base_metallic = 0.13;
varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grain(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
    vec2 p = world.xz;
    vec2 st = fract(p);
    vec2 d = min(st, 1.0 - st);
    float edge = min(d.x, d.y);
    float aa = max(fwidth(p.x), fwidth(p.y));
    float lip = 1.0 - smoothstep(0.003, 0.014 + aa, edge);
    float variation = grain(floor(p)) - 0.5;
    vec2 sample_p = p * 52.0;
    float chip = grain(floor(sample_p));
    float mask = 1.0 - smoothstep(0.06, 0.38, length(fract(sample_p) - 0.5));
    mask *= 1.0 - smoothstep(0.002, 0.016, aa);
    float grit = (grain(floor(p * 196.0)) - 0.5) * (1.0 - smoothstep(0.001, 0.006, aa));
    float flecks = (chip - 0.5) * mask + grit * 0.26;
    float tint = polished ? 0.09 : 0.37;
    float seam = (polished ? 0.16 : -0.14) * lip;
    ALBEDO = stone * (1.0 + variation * 0.046 + flecks * tint + seam);
    ROUGHNESS = base_roughness + variation * 0.065 + flecks * 0.09;
    METALLIC = base_metallic;
    vec3 wash = venue_wash(world, TIME);
    if (venue == 0) {
        // Tile outside the window light is in the shade of the hour.
        ALBEDO *= clamp(1.0 + 0.36*wash,vec3(0.30),vec3(1.5));
        wash = max(wash,vec3(0.0))*mix(1.25,0.55,morning.x);
    }
    // Reflections of the ceiling strips stretch toward the camera at low angles.
    vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
    vec2 ceiling = world.xz - eye.xz * (5.8 / max(0.18,eye.y));
    vec2 windows = abs(fract(ceiling / vec2(6.25,5.0)) - 0.5);
    float reflection = (1.0-smoothstep(0.015,0.15,windows.x)) * (1.0-smoothstep(0.12,0.39,windows.y));
    reflection *= smoothstep(0.14,0.30,eye.y)*(1.0-eye.y);
    // The two furnaces at the far end throw tapered, broken pools along
    // the brass rails. The glass roof casts drifting bands in the aquarium.
    if (venue == 6) {
        float z = clamp((world.z + 10.0)/15.0,0.0,1.0);
        float src = abs(abs(world.x) - mix(6.9,3.6,z));
        float width = 0.80 + z*1.9;
        float ripple = 0.80 + 0.12*sin(3.5*world.z+TIME) + 0.08*sin(0.9*world.x-1.65*TIME);
        float spot = exp(-src*src/(width*width))*(1.0-z)*(1.0-z)*ripple;
        wash += vec3(3.8,1.26,0.21)*spot;
    }
    if (venue == 7) {
        wash *= 1.65;
    }
    // Intersect the reflected eye ray with the moving carriage window plane.
    if (venue == 8 && eye.z > 0.02) {
        float travel = (world.z + 13.573) / eye.z;
        float window_y = travel * eye.y;
        float x = mod(world.x - eye.x*travel - carriage_x + 5.15,10.30) - 5.15;
        float mullion = abs(mod(x,1.17)-0.585);
        float pane = (1.0-smoothstep(0.32,0.65,mullion))*(1.0-smoothstep(4.45,4.96,abs(x)));
        // The gate and the iron piers interrupt the carriage reflection.
        // Clip at the actual north wall so it cannot follow you round a bend.
        float to_gate = (world.z + 10.60)/eye.z;
        float gate_x = world.x - eye.x*to_gate;
        float gate = (1.0-smoothstep(1.68,1.98,abs(gate_x + 7.43))) *
                     (1.0-smoothstep(3.72,4.12,to_gate*eye.y));
        float along = world.x - eye.x*travel;
        pane *= step(carriage_span.x,along)*step(along,carriage_span.y);
        pane *= (1.0-gate)*(1.0-smoothstep(12.0,12.38,abs(gate_x)));
        pane *= 1.0-smoothstep(12.0,12.4,abs(world.x));
        float blur = (window_y - 2.57 + flecks*0.32) / 1.45;
        wash += vec3(1.96,0.92,0.29)*pane*exp(-blur*blur)*smoothstep(0.04,0.23,eye.z);
    }
    EMISSION = rim * (lip * (polished ? 0.064 : 0.012) + reflection*0.20) + wash * (polished ? 0.36 : 0.20);
    float contact = bank_contact(world.xz);
    ALBEDO *= contact;
    EMISSION = EMISSION * contact + pulse_light(world) + work_light(world);
}
