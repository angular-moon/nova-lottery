shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/noise.gdshaderinc"
void fragment() {
    vec2 span=1./SCREEN_PIXEL_SIZE;
    vec2 p=(UV-.5)*span/min(span.y,span.x*9./16.)+vec2(8./9.,.5);
    vec3 bg=vec3(.021,.032,.083);
    bg+=vec3(.06,.085,.221)*exp(-2.75*length(p-vec2(.3,.28)));
    bg+=vec3(.13,.055,.18)*exp(-4.3*length(p-vec2(1.55,.18)));
    float d=length((p-vec2(1.37,-.57))*vec2(.7,1.1));
    bg+=vec3(.051,.080,.16)*exp(-abs(d-.84)*12.);
    vec2 pixel=p*81.;
    float phase=hash(floor(pixel));
    vec2 star=fract(pixel)-.19-.62*vec2(hash(floor(pixel)+3.),phase);
    bg+=vec3(.73,.77,1.)*pow(phase,8.)*exp(-length(star)*27.)*(.67+.24*sin(TIME+phase*223.));
    for(int i=0;i<4;i++){
        float orbit=.84+float(i)*.019+float(i*i)*.011;
        float arc=exp(-abs(orbit-d)*1320.);
        bg+=arc*mix(vec3(.16,.16,.26),vec3(.52,.31,.12),.4)*(.4+.6*sin(p.x*2.));
    }
    COLOR=vec4(bg,1.);
}
