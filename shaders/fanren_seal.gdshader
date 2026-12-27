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
    float radius=(tier==0?332.:326.)*mix(.63,1.,smoothstep(.55,1.69,phase));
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
        tint=vec3(.13,.835,.372);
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
    float lift=seats>1?(tier==0?188.:236.):0.;
    float silk=0.;
    for(int i=0;i<3;i++){
        float n=float(i);
        float y=p.y+lift-132.*sin(x*.006+t*4.+n*.22)-74.*sin(x*.0021-t*5.);
        float fall=smoothstep(182.,380.,x)*(1.-smoothstep(583.,936.,x));
        silk+=fall*(.27*line(y)+.024*exp(-abs(y)*.05));
    }
    float vignette=1.-smoothstep(330.,482.,abs(p.y));
    ALBEDO=tint*intensity*(light+ring*.68+arc+silk)*vignette;
    if(tier==0){
        // Inclined paths keep the counter-rotation legible between blades.
        bool group=seats>2;
        float shear=group?.4:1.;
        vec2 tilt1=vec2(p.x,p.y+p.x*.046*shear);
        vec2 tilt2=vec2(p.x,p.y-p.x*.082*shear);
        float orbit=(length(tilt1/(group?vec2(739.,285.):vec2(seats==2?677.:546.,203.)))-1.)*310.;
        float cloud=(length(tilt2/(group?vec2(845.,324.):vec2(794.,308.)))-1.)*260.;
        float pulse=smoothstep(1.45,1.63,phase)*(1.-smoothstep(1.65,2.19,phase));
        vec3 amber=vec3(1.28,.73,.24);
        float spin=.5+.5*cos(4.*a-clock*1.5);
        float paths=(line(orbit)+.45*line(orbit+7.)+.16*exp(-abs(orbit)*.064))*spin;
        paths+=(line(cloud)+.48*line(cloud-5.)+.18*exp(-abs(cloud)*.049))*(1.-spin);
        float dots=exp(-abs(d+29.)*.27)*pow(max(0.,cos(24.*(a+t))),32.);
        float sigil=.62*line(d+24.)+.68*line(d-22.)+1.54*dots;
        ALBEDO+=intensity*vignette*(tint*paths*.54+amber*sigil);
        // A branching circuit of lightning ignites at the edge-on frame.
        if(abs(orbit)<76.){
            vec2 id=vec2(a*19.,floor(clock*12.));
            float n=noise2(id)*2.-1.;
            n+=.59*noise2(id*2.7)+.38*noise2(id*7.3)-.48;
            float bolt=orbit-19.*n;
            float fire=pow(max(0.,cos(a*3.+clock*1.92)),4.);
            float heat=(.57+.53*pulse)*fire+.8*pulse;
            float fork=bolt-14.*sin(a*17.+n);
            float flash=1.85*line(bolt)+.50*exp(-abs(bolt)*.19);
            flash+=.37*line(fork)*smoothstep(.16,.72,abs(n));
            ALBEDO+=amber*flash*heat*intensity*vignette;
        }
    }
    ALPHA=1.;
}
