// Field columns are centred half a texel inside each deck's own grid.
// A small bilinear kernel spreads a soft foot beyond the paper edge.
// Empty decks and unbound materials retain the original stone colour.
uniform sampler2D bank_heights : hint_default_black, filter_linear, repeat_disable;
uniform vec4 bank_grid = vec4(-12.0,-10.0,24.0,20.0);

float bank_contact(vec2 world_xz) {
    vec2 uv = (world_xz-bank_grid.xy) / bank_grid.zw;
    // The crest may overhang a column centre by 14 cm. A contact core
    // alone gets buried under this lip. Trace three rings out to 46 cm.
    vec2 scale = 1.0 / bank_grid.zw;
    float core = texture(bank_heights, uv).r;
    float shade = 0.0;
    for (int i = 0; i < 6; i++) {
        float angle = float(i)*1.04719755;
        vec2 d = vec2(cos(angle), sin(angle));
        vec2 spun = vec2(0.8660254*d.x-0.5*d.y,0.5*d.x+0.8660254*d.y);
        shade += 0.48*texture(bank_heights, uv + d*scale*0.127).r;
        shade += 0.35*texture(bank_heights, uv + spun*scale*0.264).r;
        shade += 0.17*texture(bank_heights, uv + d*scale*0.456).r;
    }
    // Preserve the warm tile bounce in a narrow freshly vacuumed channel.
    return 1.0 - 0.40*smoothstep(0.0,0.67,shade/6.0 + core*0.12);
}
