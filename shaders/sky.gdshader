shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float clock;
uniform float power;
uniform float dim;
uniform float victory;
uniform vec2 field;
uniform float radius;

vec3 stars(vec2 p,float scale, float size) {
    vec2 c=floor(p*scale);
    float h=hash(c);
    vec2 d=fract(p*scale)-.12-.76*vec2(hash(c+1.),hash(c-5.));
    float b=exp(-dot(d,d)*size);
    float bright=pow(h,12.);
    float flicker=.85+.21*sin(clock*(h*1.5+.6)+c.x);
    vec3 col=mix(vec3(.23,.43,1.),vec3(1.,.8,.55),hash(c+6.));
    return col*(b*bright*1.65 + exp(-length(d)*12.)*bright*.4)*flicker;
}
uniform sampler2D clouds : filter_linear;
void fragment(){
    vec2 p=(UV-.5)*field;
    // Bend the background in the same coordinates as the disk's far side.
    // Restrict the distortion to the core so distant stars stay anchored.
    float r=length(p);
    float bend=radius*radius/max(.0001,dot(p,p));
    vec2 q=p*(1.-min(1.,bend)*(1.-smoothstep(1.65,3.6,r/max(.001,radius))));
    vec2 cloud_uv=.5+q/max(field,vec2(10./3.,1.25));
    vec3 sky=texture(clouds,cloud_uv).rgb;
    sky*=sky;
    sky+=stars(q,98.,255.)*.42+stars(q,46.,850.)+stars(q,22.,1350.)*1.8;
    sky*=.46*(1.-.88*smoothstep(.23,.54,abs(p.y)));
    sky+=vec3(.12,.024,.007)*victory*exp(-dot(q,q)*4.);
    ALBEDO=sky*(1.-dim*.98)*(1.-power*.14);
}
