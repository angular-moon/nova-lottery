shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform sampler2D landscape : source_color,filter_linear_mipmap,repeat_disable;
uniform float clock;
uniform float power;
uniform float dim;
uniform float victory;
uniform vec2 field;
uniform float radius;
uniform bool gallery;

void fragment(){
    // Preserve the mountain skyline, including on ultrawide and 4:3 projectors.
    vec2 p=(UV-.5)*field;
    vec2 bg=UV;
    bg.y=1.-(1.-UV.y)*max(1.,field.y*.89);
    vec3 scene=texture(landscape,bg).rgb;
    float vignette=smoothstep(.64,.95,UV.y);
    scene*=1.-.42*vignette;
    vec2 drift=p*42.+vec2(clock*.25,clock*.51);
    vec2 cell=floor(drift);
    float h=hash(cell);
    vec2 offset=fract(drift)-.15-.7*vec2(hash(cell-4.),hash(cell+9.));
    float mote=exp(-dot(offset,offset)*244.)*pow(h,9.);
    vec3 light=mix(vec3(.22,.64,.55),vec3(1.,.69,.26),h);
    scene+=light*mote*(.52+.44*sin(clock*2.+cell.x));
    float g=exp(-dot(p,p)*6.);
    scene+=g*vec3(.09,.22,.21)*(.13+radius+power*.4);
    scene+=g*vec3(.04,.023,.009)*victory;
    if(gallery) scene*=1.-.89*smoothstep(.646,.81,UV.y);
    ALBEDO=scene*(1.-dim*.98);
}
