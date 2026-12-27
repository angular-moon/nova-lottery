shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, depth_draw_never, cull_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float intensity;
uniform float clock;
uniform float ignite;
varying vec4 flight;
void vertex(){
    flight=INSTANCE_CUSTOM;
}
void fragment(){
    float x=UV.x;
    float y=abs(UV.y);
    float b=smoothstep(.13,.30,x)*(1.-smoothstep(.81,1.07,x));
    float tail=smoothstep(-.45,.07,x)*(1.-smoothstep(.03,.32,x));
    float tip=length(UV-vec2(.986,0.));
    float wave=fract(clock*.34+flight.y*5.);
    float pulse=exp(-abs(wave*1.55-.27-x)*16.);
    float sheath=b*(.40*exp(-y*46.)+.17*exp(-y*20.))*(1.+pulse+ignite);
    float wake=tail*exp(-y*111.)*(1.54*flight.z+.55*(1.-flight.w));
    vec3 jade=vec3(.044,.82,.31);
    vec3 col=jade*(sheath*(1.+.41*(1.-flight.w))+wake+exp(-tip*31.)*.62);
    float spark=exp(-tip*98.)+exp(-y*300.-abs(x-.986)*22.);
    col+=vec3(.7,1.2,.88)*spark*(.34+ignite+pulse);
    if(flight.w>.5 && x>.2 && x<1.03){
        // Short, irregular veins of pale golden lightning along the edge.
        float t=floor(clock*13.)+flight.y*80.;
        float f=noise2(vec2(x*12.,t))+.44*noise2(vec2(x*43.,t));
        float tube=abs(UV.y-.036-.053*(f-.72));
        float fire=.12+ignite*.74+smoothstep(.68,.91,noise2(vec2(clock*2.,flight.y*137.)));
        col+=vec3(1.44,.82,.24)*b*fire*(exp(-tube*390.)+.26*exp(-tube*92.));
    }
    ALBEDO=col;
    ALPHA=flight.x*intensity*(1.-smoothstep(.10,.145,y));
}
