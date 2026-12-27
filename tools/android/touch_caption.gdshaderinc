// A live SubViewport doesn't supply mipmaps. On a phone one output pixel
// can span several strokes of the 900px engraving. Integrate coverage in
// screen space, only within the small part of the card occupied by text.
vec4 read_engraving(vec2 uv) {
    vec2 dx = dFdx(uv) / 3.;
    vec2 dy = dFdy(uv) / 3.;
    if (any(greaterThan(abs(uv - .5), vec2(.5)))) {
        return vec4(0.);
    }
    vec4 total = vec4(0.);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec2 point = clamp(uv + float(x) * dx + float(y) * dy, .001, .999);
            vec4 ink = textureLod(caption, point, 0.);
            total += vec4(ink.rgb * ink.a, ink.a);
        }
    }
    return vec4(total.rgb / max(total.a, .001), min(1., total.a / 8.));
}
