shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/noise.gdshaderinc"
uniform float clock;
uniform float power;
uniform float dim;
uniform float blast;
uniform float victory;
uniform float phase;
uniform float tier;
uniform float collapse;
uniform float pulse;
void fragment(){
    vec2 p=(UV-.5)*vec2(1.777778,1.);
    float r=length(p);
    float a=atan(p.y,p.x+.000001);
    float vignette=smoothstep(.29,.53,abs(p.y))*.82+.26*smoothstep(.62,1.,r);
    vec3 col=vec3(.006,.009,.053);
    float alpha=vignette+power*.64*smoothstep(.20,.46,abs(p.y));
    float hot=0.;
    vec3 tone=vec3(1.,.42,.079);
    if(tier>.5) tone=vec3(1.,.69,.19);
    if(tier>1.5) tone=vec3(.64,.23,1.);
    if(tier>2.5) tone=vec3(.12,.68,1.);
    if(power>.01){
        float line=pow(noise2(vec2(a*87.,9.)),8.);
        float radial=fract(r*2.8-clock*3.+noise2(vec2(a*146.,8.))*22.);
        hot+=line*radial*radial*power*smoothstep(.28,.72,r)*.71;
    }
    if(collapse>0. && tier<.5){
        float focus=exp(-abs(r-.163-.32*(1.-collapse))*11.);
        hot+=focus*collapse*(.22+.59*pow(noise2(vec2(a*61.,clock)),6.));
        tone=vec3(.98,.12,.05);
    }
    if(dim>0.) {
        alpha=mix(alpha,1.,dim);
        col*=1.-dim;
        hot*=1.-dim;
        hot+=pulse*(.57*exp(-r*70.)+.44*exp(-abs(p.y)*510.-abs(p.x)*6.));
        hot+=dim*(.75*exp(-r*145.)+.56*exp(-abs(p.y)*1200.-abs(p.x)*12.));
    }
    if(blast>0.){
        float radius=1.23*(1.-exp(-phase*1.62));
        float trail=abs(r-radius);
        float debris=pow(noise2(vec2(a*86.,45.)),6.);
        hot+=(exp(-trail*245.)+exp(-trail*45.)*.79+debris*.5*exp(-trail*10.))*exp(-phase*2.);
        hot+=exp(-phase*5.4)*(.68+exp(-r*4.)*2.3+debris);
        hot+=exp(-abs(p.y)*146.)*exp(-phase*3.2)*1.6;
    }
    if(tier>1.5) hot*=.54;
    if(phase>=1.60 && tier<2.5) {
        float t=phase-1.60;
        float ring=abs(r-.18-1.25*t);
        hot+=(exp(-ring*98.)+exp(-ring*19.)*.48)*exp(-t*3.7);
        hot+=exp(-t*9.)*(.54+1.8*exp(-abs(p.y)*84.));
    }
    if(victory>0.){
        float rays=pow(noise2(vec2(a*17.+clock*.55,8.)),3.);
        hot+=victory*(.19+rays*.44)*exp(-r*3.6)*smoothstep(.19,.32,r);
    }
    if(phase>1.60 && tier<.5){
        float wavefront=abs(r-1.27*(phase-1.6));
        float echo=exp(-wavefront*33.);
        tone=mix(tone,.51+.49*cos(vec3(0.,2.,4.)+a*3.+r*8.),echo);
        hot+=echo*.92;
    }
    vec3 flare=mix(tone,vec3(1.,1.,.94),smoothstep(.42,1.21,hot));
    COLOR=vec4(mix(col,flare,clamp(hot/max(.001,alpha+hot),0.,1.)),clamp(alpha+hot,0.,1.));
}
