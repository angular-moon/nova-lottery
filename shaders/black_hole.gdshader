shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled, cull_disabled;
#include "res://shaders/noise.gdshaderinc"

uniform float clock;
uniform float power;
uniform float dim;
uniform float drain;

// Follow the gas along an orbit. The transverse coordinate stays nearly
// constant so the turbulence stretches into narrow, differentially rotating filaments.
float streams(vec2 uv, float t) {
    float shear = t * (.9 + .16 * sin(uv.y * 2.2));
    vec2 flow = vec2(uv.x - shear, uv.y);
    float curl = noise2(flow * vec2(.95, 2.6));
    flow.y += .095 * (curl - .5);
    float coarse = noise2(flow * vec2(1.8, 5.1));
    float fine = noise2(flow * vec2(3.4, 12.7) + coarse * .75);
    float wisp = noise2(flow * vec2(5.6, 21.3) + fine * .85);
    float density = .45 * coarse + .38 * fine + .17 * wisp;
    return .17 + 2.9 * density * density;
}

vec3 plasma(float heat) {
    vec3 amber = mix(vec3(1., .158, .019), vec3(1., .50, .135), smoothstep(.02, .87, heat));
    return heat * mix(amber, vec3(1., .89, .65), smoothstep(.8, 2.5, heat));
}

void fragment() {
    vec2 p = rot(.17453) * ((UV - .5) * 12.);
    float r = length(p);
    vec2 n = p / max(.001, r);
    float x = abs(p.x);
    float t = clock * .65;
    float boost = 1. + power * .29;
    float doppler = 1. - .29 * n.x;
    float horizon = 1.31;
    float d = r - horizon;

    // The shadow eclipses background geometry. A narrow blue-violet outer
    // haze cools the receding side of the orbit.
    float shadow = 1. - smoothstep(.06, .78, d);
    vec3 glow = vec3(.00025, .00038, .0011) * shadow;
    glow += vec3(.047, .025, .123) * exp(-abs(d - .48) * 2.65) * smoothstep(0., .37, d);

    // Compressed image of the far side above the horizon, and a much
    // narrower secondary image below. Their leading edges meet the disc.
    if (abs(d) < 1.35) {
        float upper = 1. - smoothstep(-.13, .1, n.y);
        float bend = pow(abs(n.y), .7);
        float offset = mix(.10, .27, upper) * (.59 + .41 * bend);
        float width = mix(.081, .209, upper) * (.7 + .30 * bend);
        float strand = (d - offset) / width;
        float arc = 0.;
        if (abs(strand) < 4.) {
            float along = asin(clamp(n.x, -.99999, .99999)) * 2.1;
            float texture_gas = streams(vec2(along, strand * .29), t);
            float envelope = exp(-abs(strand) * (strand < 0. ? 2.85 : 1.32));
            arc = (.21 + texture_gas) * envelope * mix(.53, .99, upper);
            arc += .5 * exp(-abs(strand + .28) * 16.);
            arc *= smoothstep(0., .053, d) * smoothstep(.03, .32, abs(n.y));
        }
        float photon = 1.86 * exp(-abs(d) * 82.) + .24 * exp(-abs(d) * 16.);
        float corona = exp(-abs(d) * 4.85) * smoothstep(-.22, .13, d);
        glow += plasma((arc + photon) * doppler * boost);
        glow += vec3(.26, .062, .009) * corona * doppler;
    }

    // Foreground disc, seen nearly edge on. Keep the central transit thin
    // and open the sides up into layers of streaming incandescent gas.
    float shoulder = smoothstep(.92, 2.64, x);
    float sag = sqrt(max(0., 1. - x*x / 25.));
    float mid = .12 * sag + .048 * exp(-x*x * .59);
    float y = p.y - mid;
    float thickness = .073 + .122 * shoulder * sag;
    float falloff = (1. - smoothstep(2.1, 5.15, x)) * (1. - .11 * x);
    float beam = exp(-abs(y) * 5.6) * falloff;
    glow += vec3(1., .295, .049) * beam * (.18 + .14 * shoulder);
    if (abs(y) < 1.28 && x < 5.15) {
        float lane = y / thickness;
        float warp = .16 * sin(p.x * 2.2 - t * 1.75) + .13 * noise2(vec2(p.x * 2.9 - t, lane * .55));
        lane += warp * (.18 + shoulder);
        float gas = streams(vec2(-p.x, lane * .175), t * 1.65);
        float belt = exp(-abs(lane) * .88) * gas;
        float ridge = exp(-abs(lane + .54) * 4.8) + .51 * exp(-abs(lane - 1.04) * 6.7);
        float line = 1.02 * exp(-abs(y + .037) * 87.);
        float heat = (1.29 * belt + .62 * ridge + line) * falloff;
        glow += plasma(heat * (1. - .23 * tanh(p.x)) * boost);
    }

    // Normal alpha compositing: opaque silhouette, luminous transparent edges.
    float coverage = max(shadow, min(1., glow.r + glow.b));
    ALBEDO = glow * mix(vec3(1.),vec3(1.42,.11,.14),drain) * (1. - dim) / max(.008, coverage);
    ALPHA = coverage * (1. - dim);
}
