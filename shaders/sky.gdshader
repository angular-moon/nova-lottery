shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float clock;
uniform float power;
uniform float dim;
uniform float victory;

vec3 stars(vec2 p,float scale, float size) {
    vec2 c=floor(p*scale);
    float h=hash(c);
    vec2 d=fract(p*scale)-.12-.76*vec2(hash(c+1.),hash(c-5.));
    float b=exp(-dot(d,d)*size);
    float bright=pow(h,12.);
    float flicker=.85+.35*sin(clock*(h*4.+.6)+c.x);
    vec3 col=mix(vec3(.23,.43,1.),vec3(1.,.8,.55),hash(c+6.));
    return col*(b*bright*1.65 + exp(-length(d)*12.)*bright*.4)*flicker;
}
uniform sampler2D clouds : filter_linear;
void fragment(){
    vec2 q=(UV-.5)*vec2(2.22,1.25);
    vec3 sky=texture(clouds,UV+.023*vec2(sin(clock*.09),sin(clock*.061))).rgb;
    sky*=sky;
    sky+=stars(q,98.,255.)*.42+stars(q,46.,850.)+stars(q,22.,1350.)*1.8;
    sky*=.49*(1.-.88*smoothstep(.23,.54,abs(q.y)));
    sky+=vec3(.12,.024,.007)*victory*exp(-dot(q,q)*4.);
    ALBEDO=sky*(1.-dim*.98)*(1.+power*.35);
}
