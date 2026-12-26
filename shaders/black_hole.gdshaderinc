#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/helix.gdshaderinc"

uniform float power;
uniform float dim;
uniform float drain;
uniform int motion;

uniform float collapse;
uniform vec3 grade;

// Texture coordinates follow the disk, not screen space. Layering bounded
// velocities keeps the radial filaments distinct even after hours on stage.
float gas(vec2 uv, float t, float footprint) {
    vec2 a = vec2(uv.x*1.4 - t, uv.y*2.2);
    float eddy = noise2(a);
    a.y += .21*(eddy-.5) + .042*sin(uv.x*5. - t);
    float knots = noise2(a*vec2(2.6,2.1) - vec2(t*.42,0.));
    // Fade the high octaves before a filament becomes narrower than a pixel.
    // Without this the compressed images sparkle against the direction of flow.
    float fiber = noise2(a*vec2(4.1,4.3) + knots*.8 + vec2(t,0.));
    fiber = mix(fiber,.5,smoothstep(.064,.17,footprint));
    float grit = noise2(a*vec2(6.8,9.) + fiber*.74);
    grit = mix(grit,.5,smoothstep(.025,.063,footprint));
    float band = .48*eddy + .24*knots + .19*fiber + .09*grit;
    return (.07 + 3.9*band*band*band)*(.53 + .96*fiber + .33*grit);
}

vec3 fire(float heat) {
    vec3 ember = mix(vec3(1.,.115,.022), vec3(1.,.46,.095), smoothstep(.04,.84,heat));
    return heat*mix(ember, vec3(1.,.91,.69), smoothstep(.73,2.35,heat));
}

// A single annulus seen directly, then a compressed image of its far side
// on either side of the shadow. Opposite flow on the near and far branches.
float disk(vec2 hit, float t, float footprint) {
    float radius = length(hit);
    float cut = smoothstep(1.28,1.68,radius)*(1.-smoothstep(3.,5.82,radius));
    float edge = exp(-abs(radius-1.67)*13.);
    float lane = exp(-abs(radius-2.18)*1.24);
    float azimuth = atan(hit.x,abs(hit.y)+.001);
    float dust = gas(vec2(2.9*azimuth,radius),t,footprint);
    return cut*(.135+.69*lane+.36*edge)*dust;
}

varying flat float companion_phase;
varying flat vec4 companion_dirs;

void vertex() {
    companion_phase = helix_phase(disk_time());
    companion_dirs = vec4(helix_direction(companion_phase),helix_direction(companion_phase+PI));
}

// Convert the pixel back to orbital coordinates with the hole at one focus.
vec2 helix_coords(vec2 p) {
    return vec2(p.x,-p.y)/(HELIX_PLANE*helix_radius(power,collapse)) + vec2(HELIX_E,0.);
}

float helix_age(vec2 q) {
    float anomaly = atan(q.y,q.x);
    return companion_phase - (anomaly - HELIX_E*sin(anomaly));
}

vec3 companions(vec2 p, float d) {
    vec2 q = helix_coords(p);
    // Wrap in the dark gap between wakes, never through a star or its tail.
    float age = mod(helix_age(q)+.5*PI,TAU);
    bool gold = age<PI;
    float lag = mod(age,PI)-.5*PI;
    vec2 head = gold ? companion_dirs.xy : companion_dirs.zw;
    vec2 offset = (q-head)*HELIX_PLANE*helix_radius(power,collapse);
    float dist = length(offset);
    // Keep the bloom close to each star so it doesn't wash over passing cards.
    float star = 1.65*exp(-dist*32.) + .28*exp(-dist*9.);
    star += .46*exp(-min(abs(offset.x),abs(offset.y))*82.-dist*5.);
    float width = .036+.055*max(0.,lag);
    float trail = (length(q)-1.-helix_drift(lag))/width;
    float wake = .67*exp(-trail*trail)*smoothstep(-.065,.04,lag)*(1.-smoothstep(.05,1.55,lag));
    vec3 hue = gold ? vec3(1.,.48,.14) : vec3(.38,.71,1.);
    hue = mix(hue,grade,.55*power);
    return (hue*wake + (hue+.32)*star)*(1.-.12*head.y)*smoothstep(.0,.22,d);
}

// A stray parcel of plasma runs down an inclined current. Motion on both
// sides is toward the lower left, as it is for the meteors in view space.
vec3 currents(vec2 p) {
    float band = abs(p.y)-.67;
    float pass = fract(disk_time()*.43 + .36*sign(p.y));
    float tail = p.x - (6.-12.*pass);
    float spiral = .13*sin(p.x*1.28 + disk_time()*.93);
    float y = band + spiral;
    float light = exp(-abs(y)*57.) + .3*exp(-abs(y+.09)*80.);
    light *= (.16 + .94*exp(-abs(tail)*1.42));
    light += 1.54*exp(-abs(y)*23.-abs(tail)*8.);
    vec3 color = mix(vec3(.23,.64,1.),grade,.75*power);
    return light*(color+.16)*smoothstep(1.38,2.,abs(p.x))*(1.-smoothstep(4.,5.8,abs(p.x)));
}

// Opposing polar jets with a travelling helical knot and a fine bright spine.
vec3 jets(vec2 p, float d) {
    float h = abs(p.y)-1.31;
    float pulse = h*4.2-disk_time()*4.;
    float width = .075+.072*h;
    float x = abs(p.x - sign(p.y)*width*.69*sin(pulse));
    float beam = exp(-x/width)*(.41+.21*cos(pulse)) + .84*exp(-x*48.);
    beam += .32*exp(-abs(x-1.45*width)*31.);
    beam *= smoothstep(.02,.31,d)*(1.-smoothstep(.28,mix(1.74,4.49,power),h));
    vec3 color = mix(vec3(.28,.64,1.),grade,.76*power);
    return beam*(color+.29)*(.62+.59*power);
}

vec4 black_hole(vec2 uv) {
    float tilt = motion==2 ? .54 : DISK_TILT;
    vec2 p = rot(tilt) * ((uv - .5)*12.);
    float r = length(p);
    float x = abs(p.x);
    vec2 n = p/max(.001,r);
    const float H = 1.31;
    float d = r-H;
    float pixel = max(.004,fwidth(r));
    float t = disk_time()*(motion==0 ? .54 : .89);
    float boost = 1.+power*.12+collapse*.27;
    float doppler = 1.-.34*n.x;
    float veil = smoothstep(-.01,.19,d);
    float shadow = 1.-smoothstep(.024,.54,d);
    vec3 glow = vec3(.00025,.00025,.00065)*shadow;

    // Inverse thin-lens mapping. The two projections meet the equatorial
    // plane at grazing angles and wrap over the top and under the shadow.
    float bend = max(0.,1.-H*H/max(.01,r*r));
    float upper = 1.-smoothstep(-.1,.1,n.y);
    vec2 ray = p*bend;
    vec2 far_hit = vec2(p.x*sqrt(bend),ray.y/(mix(.09,.218,upper)*(.58+.42*abs(n.y))));
    float far_width = fwidth(length(far_hit));
    float far_heat = 0.;
    if (d>0. && dot(far_hit,far_hit)<34.) {
        far_heat = disk(far_hit,t,far_width)*mix(.82,1.19,upper)*veil;
        far_heat += .37*exp(-abs(length(far_hit)-1.61)*7.)*veil;
    }
    float fringe = exp(-abs(d-.27)*3.1)*veil;
    glow += vec3(.065,.033,.12)*fringe*(.63+.37*n.x);
    glow += fire(far_heat*doppler*boost);
    glow += grade*fringe*power*.11;

    // Thin photon ring, the secondary arc and a warm shoulder of scattered light.
    float line = max(.008,pixel*.62);
    float photon = (1.92*exp(-abs(d)/line)+.26*exp(-abs(d)*19.));
    float echo = d-.046-.026*abs(n.y);
    photon += .40*exp(-abs(echo)/line)*(.7+.3*n.y);
    glow += fire(photon*doppler*boost);
    glow += vec3(.25,.051,.01)*exp(-abs(d)*5.2)*smoothstep(-.14,.12,d)*doppler;

    // Near-side plasma crosses *in front* of the shadow. Its projected height
    // changes with radius, letting the dark gaps between orbits stay visible.
    float height = .115 + .012*power;
    float mid = p.y+.015;
    float y = mid - .20*sqrt(max(0.,1.-x*x*.082));
    float tail = 1.-smoothstep(2.63,5.85,x);
    float haze = exp(-abs(y)*4.8)*tail;
    float shoulder = smoothstep(1.,2.24,x);
    glow += vec3(1.,.268,.045)*haze*(.106+.26*shoulder);
    vec2 hit = vec2(-p.x,mid/height);
    float near_width = fwidth(length(hit));
    if (abs(mid)<.76 && x<5.82) {
        float flow = disk(hit,t*1.38,near_width)*smoothstep(-.04,.13,mid);
        float spine = exp(-abs(y)*32.)*tail;
        float light = exp(-abs(y+.019)*97.)*tail;
        float near_heat = (1.13*flow+.47*spine+.47*light)*(1.-.24*tanh(p.x));
        glow += fire(near_heat*boost);
    }
    // Faint diffraction streaks at the two intersections, contained in the quad.
    vec2 flare = abs(vec2(x-H,p.y-.17));
    float streak = exp(-flare.y*126.-flare.x*1.56)+.22*exp(-flare.y*11.-flare.x*23.);
    glow += vec3(1.,.62,.29)*streak*doppler*boost;
    glow *= (1.+.15*glow.r)/(1.+.32*glow.r);
    vec3 chroma = mix(grade,vec3(1.),smoothstep(.16,1.95,glow.r)*.88);
    glow = mix(glow,chroma*glow.r,power*.91);
    if (motion==1 && d>0. && d<4.) {
        glow += companions(p,d)*(1.-smoothstep(3.,4.,d));
    } else if (motion==2 && abs(p.y)<1.25) {
        glow += currents(p);
    } else if (motion==3) {
        if (abs(p.x)<1.46 && abs(p.y)>1.31) glow += jets(p,d);
        float wave = fract(disk_time()*.64);
        float echo_d = abs(d-.10-1.48*wave*wave);
        float echo_heat = (.56*exp(-echo_d*66.)+.21*exp(-echo_d*10.))*sin(wave*PI);
        glow += mix(vec3(1.,.58,.23),grade,power)*echo_heat;
    }
    glow *= mix(vec3(1.),vec3(1.14,.16,.11),drain);
    float coverage = max(shadow,clamp(glow.r+glow.b,0.,1.));
    return vec4(glow/max(.006,coverage),coverage*(1.-dim));
}
