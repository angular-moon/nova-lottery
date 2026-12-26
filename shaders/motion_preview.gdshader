shader_type canvas_item;
render_mode unshaded;

// Same disk and companions as the stage, without loading the roster or 3D scene.
float disk_time() { return TIME*.68; }

#include "res://shaders/black_hole.gdshaderinc"

float trails(vec2 p) {
    float t = disk_time();
    float r = length(p);
    if (motion == 0) {
        vec2 path = rot(.16)*p*vec2(1.,2.35);
        float d = length(path);
        float lane = exp(-abs(d-4.8)*14.) + .46*exp(-abs(d-5.4)*16.);
        return lane*(.21+.79*pow(abs(dot(path/max(.01,d),vec2(cos(t),sin(t)))),6.));
    }
    if (motion == 1) {
        vec2 q = helix_coords(rot(DISK_TILT)*p);
        float drift = length(q)-1.;
        if (drift<=0.) return 0.;
        float arm = abs(sin(helix_age(q)-helix_lag(drift)))*r;
        return smoothstep(0.,.18,drift)*(exp(-arm*11.) + .32*exp(-abs(arm-.38)*17.));
    }
    if (motion == 2) {
        vec2 line = rot(.54)*p;
        float id = floor(line.y);
        float trail = fract(.09*line.x+.35*t+hash(vec2(id,1.)));
        return exp(-abs(fract(line.y)-.5)*29.-trail*4.)*2.5;
    }
    vec2 dir = p/max(.01,r);
    float ray = abs(cos(22.*atan(dir.y,abs(dir.x)+.001)));
    return pow(ray,18.)*(.22+.78*pow(.5+.5*cos(3.*r-4.*t),4.));
}

void fragment() {
    vec2 p = (UV-.5)*vec2(12.,7.2);
    vec4 disk = black_hole(.5+p/12.);
    float edge = 1.-smoothstep(.73,1.,max(abs(UV.x-.5),abs(UV.y-.5))*2.);
    float radius = length(p);
    vec2 grid = p*2.7;
    float stars = step(.80,hash(floor(grid)))*exp(-35.*length(fract(grid)-.5));
    float rays = trails(p)*smoothstep(1.6,2.6,radius);
    vec3 sky = vec3(.004,.007,.023)+grade*(.09*exp(-abs(radius-1.55)*1.35)+.35*rays)+stars;
    vec3 color = mix(sky,disk.rgb,disk.a);
    COLOR = vec4(sqrt(clamp(color,vec3(0.),vec3(1.))),edge);
}
