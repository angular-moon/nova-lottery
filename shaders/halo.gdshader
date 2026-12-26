shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float clock;
uniform float power;
uniform float dim;
void fragment() {
    vec2 p=(UV-.5)*8.;
    float r=length(p);
    float d=abs(r-1.);
    float t=clock*.37;
    vec2 dir=p/max(r,.01);
    float flame=0.;
    if(d<.85) {
        float flick=fbm(rot(.09*t)*dir*9.+r*2.-t);
        float plasma=fbm(rot(-.07*t)*p*8.+flick*3.4-t*1.2);
        flame=exp(-d*(16.-10.*flick))*(.28+plasma*plasma*4.);
    }
    float ray=noise2(dir*145.+t*.43)*noise2(dir*32.-t*.4);
    vec3 glow=vec3(1.,.16,.009)*(flame+exp(-d*3.)*.52+exp(-d*1.6)*ray*.8);
    glow+=vec3(1.,.62,.15)*exp(-d*55.)*2.2;
    glow+=vec3(1.,.28,.04)*exp(-d*1.25)*.17;
    vec2 o=rot(.18)*p;
    glow+=vec3(1.,.43,.1)*exp(-abs(o.y)*47.)*exp(-abs(o.x)*.6)*1.2;
    glow*=1.-smoothstep(3.,4.,r);
    ALBEDO=glow*(1.+power*.53)*(1.-dim);
    ALPHA=1.;
}

