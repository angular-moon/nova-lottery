shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled, cull_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float clock;
uniform float dim;
uniform float power;
uniform float collapse;
uniform vec3 grade;
uniform int motion;
float ring(float d,float w){
    return 1.-smoothstep(w,w+.004,abs(d));
}
void fragment(){
    vec2 p=(UV-.5)*4.;
    float r=length(p);
    float a=atan(p.y,p.x+.00001);
    float t=clock*(.21+.045*float(motion));
    vec3 ink=vec3(.002,.008,.012);
    vec3 gold=vec3(1.,.69,.29);
    vec3 jade=mix(vec3(.18,.88,.71),grade,.24+collapse*.6);
    float lines=ring(r-.74,.004)+.86*ring(r-.786,.0015)+.53*ring(r-.926,.002);
    lines+=.7*ring(r-.852,.039)*pow(max(0.,cos((a+t)*64.)),44.);
    lines+=.41*ring(r-.565-cos((a-t)*8.)*.068,.003);
    lines+=.51*ring(r-.565+cos((a-t)*8.)*.068,.002);
    lines+=ring(r-.703,.009)*pow(max(0.,cos((a-t)*16.)),13.);
    float dots=ring(r-.923,.022)*pow(max(0.,cos((a+t)*8.)),21.);
    float mist=noise2(p*3.+vec2(clock*.5,0.));
    vec3 col=gold*(lines*.84+1.6*dots);
    float glow=exp(-abs(r-.7)*9.);
    col+=jade*(.06+mist*.29)*glow;
    // The jade seed contracts at lock and is replaced by the reveal formation.
    float core=length(p);
    float seed=exp(-core*6.)+exp(-core*19.)*3.;
    seed+=.36*exp(-abs(p.y)*99.-abs(p.x)*4.);
    seed+=.36*exp(-abs(p.x)*94.-abs(p.y)*6.);
    col+=jade*seed+gold*ring(r-.396,.0015);
    float clouds=fbm(p*2.47+vec2(sin(t),cos(t)));
    float thread=smoothstep(.44,.85,clouds)*exp(-r*1.67);
    col+=ink*(.58+mist*1.5)+jade*thread*.22;
    float smoke=exp(-abs(r-.91)*6.)*(.32+power*.24);
    ALBEDO=col*(1.+power*.44);
    ALPHA=(1.-dim)*clamp(1.-smoothstep(.72,1.,r)+lines+dots+smoke,0.,1.);
}
