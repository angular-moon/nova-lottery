shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;
#include "res://shaders/noise.gdshaderinc"
uniform float age;
uniform float phase;
uniform float fade;
uniform vec3 tint;
varying flat vec3 surface;
varying flat float opacity;
varying vec3 bary;

void vertex(){
    float id=float(INSTANCE_ID);
    float depth=hash(vec2(id,12.1));
    float variant=hash(vec2(id,19.));
    float turn=id*2.39996;
    float speed=6.+hash(vec2(id,51.))*16.;
    float size=.043+pow(variant,4.)*.24;
    vec2 direction=vec2(cos(turn),sin(turn));
    float t=max(0.,age-.037*variant);
    float flight=1.-exp(-t*3.55);
    float slow=max(0.,phase-.41);
    // Parallax comes from the individual crystals flying toward the lens.
    vec3 p=vec3(direction*(1.+speed*(.62*t+.28*flight)),depth*19.*flight);
    p.y-=t*t*1.26;
    p.xy=rot(t*(depth-.5)*.54)*p.xy;
    mat3 spin=mat3(1.);
    spin[0].xy=rot(turn+age*variant*4.)*vec2(1.,0.);
    spin[1].xy=vec2(-spin[0].y,spin[0].x);
    float b=variant*62.+t*5.+slow*.20;
    mat3 tilt=mat3(vec3(cos(b),0.,sin(b)),vec3(0.,1.,0.),vec3(-sin(b),0.,cos(b)));
    vec3 norm=spin*tilt*NORMAL;
    float spec=pow(abs(dot(norm,normalize(vec3(.6,.3,.7)))),15.);
    float ph=variant*4.+(age+slow*.08)*3.+norm.z*2.;
    vec3 iridescent=.5+.5*cos(vec3(0.,2.1,4.3)+ph);
    surface=mix(tint,iridescent,.31)*(.13+abs(norm.y)*.95)+spec*1.96;
    opacity=smoothstep(0.,.087,t)*(1.-smoothstep(.76,2.71,t))*.95;
    VERTEX=p+spin*tilt*VERTEX*size;
    bary=vec3(UV,1.-UV.x-UV.y);
}
void fragment(){
    float edge=1.-smoothstep(.0,.072,min(min(bary.x,bary.y),bary.z));
    ALBEDO=surface+edge*(tint+.23);
    ALPHA=opacity*fade;
}
