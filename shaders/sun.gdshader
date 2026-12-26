shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float clock;
uniform float power;
uniform float dim;
void fragment(){
    vec3 n=normalize(NORMAL);
    vec2 p=n.xy/(.65+n.z*.35);
    float t=clock*.22;
    vec2 u=rot(t*.22)*p*3.;
    float flow=fbm(u+vec2(t,-t*.42));
    vec2 lava=vec2(flow,fbm(u+2.6*flow-t*.53));
    float cells=fbm(u*2.9+lava*6.+t*.48);
    float granules=fbm(u*10.+lava*14.-t);
    float fire=clamp((cells*.68+granules*.32-.29)*2.5,0.,1.);
    float edge=pow(1.-n.z,2.6);
    float filament=exp(-abs(cells-.58)*40.)*granules;
    vec3 color=mix(vec3(.42,.028,.0001),vec3(2.15,1.34,.26),fire*fire);
    color+=vec3(1.5,.75,.12)*(filament+edge*2.1);
    color+=vec3(.68,.17,.008)*pow(max(0.,n.z),3.)*flow;
    color+=vec3(.95,.46,.13)*power*power*(.37+fire);
    ALBEDO=color*(1.-dim);
}

