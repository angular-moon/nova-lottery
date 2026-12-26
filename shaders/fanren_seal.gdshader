shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, depth_draw_never, cull_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform int tier;
uniform int seats;
uniform float clock;
uniform float intensity;
uniform float phase;
uniform vec2 tilt;

float line(float d){
    return exp(-abs(d)*1.38);
}
void fragment(){
    vec2 p=(UV-.5)*vec2(1960.,1120.)+tilt*16.;
    float r=length(p);
    float a=atan(p.y,p.x+.0001);
    float t=clock*.083;
    float radius=(tier==0?379.:326.)*mix(.63,1.,smoothstep(.55,1.69,phase));
    float d=r-radius;
    vec3 tint=vec3(1.,.57,.18);
    if(tier==1) tint=vec3(1.,.76,.33);
    if(tier==2) tint=vec3(.66,.31,.94);
    if(tier==3) tint=vec3(.26,.82,.74);
    float light=.056*exp(-abs(d)*.013);
    float ring=line(d)+.74*line(d+12.)+.62*line(d-24.);
    ring+=exp(-abs(d-12.)*.16)*pow(max(0.,cos(84.*(a-t))),38.);
    ring+=.8*line(d+39.)*smoothstep(-.14,.08,sin(12.*(a-t)));
    ring+=line(d+47.+16.*cos((a+t)*8.))*.42;
    ring+=1.2*exp(-abs(d)*.18)*pow(max(0.,cos(12.*(a+t))),55.);
    float arc=0.;
    // The same formation runs at different strengths for each rarity.
    if(tier==0){
        ring+=.42*line(d-46.)+.48*line(d+82.);
        arc=.062*exp(-abs(d-21.)*.056)+.32*exp(-abs(d+24.)*.22)*pow(max(0.,cos((a-t)*36.)),8.);
    }else if(tier==1){
        float bead=length(vec2(d,327.*sin(a+t*2.)));
        arc=.5*exp(-bead*.018)+2.*exp(-bead*.13)+line(bead-15.);
        ring+=.73*line(d+86.+23.*cos(6.*(a-t)));
    }else if(tier==2){
        float wave=sin(a*6.+t*6.);
        arc=.67*line(d-51.*wave)+.19*exp(-abs(d-52.*wave)*.044);
        ring+=.54*line(d+51.*wave);
    }else{
        ring*=.46;
        arc=.18*exp(-abs(d+43.+23.*sin(a*3.-t*9.))*.023);
    }
    // Hair-thin streams trail away from the formation, behind the winner(s).
    float x=abs(p.x);
    float lift=seats>1?236.:0.;
    float silk=0.;
    for(int i=0;i<3;i++){
        float n=float(i);
        float y=p.y+lift-132.*sin(x*.006+t*4.+n*.22)-74.*sin(x*.0021-t*5.);
        float fall=smoothstep(182.,380.,x)*(1.-smoothstep(583.,936.,x));
        silk+=fall*(.27*line(y)+.024*exp(-abs(y)*.05));
    }
    float vignette=1.-smoothstep(330.,482.,abs(p.y));
    ALBEDO=tint*intensity*(light+ring*.68+arc+silk)*vignette;
    ALPHA=1.;
}
