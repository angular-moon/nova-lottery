shader_type spatial;
render_mode unshaded, depth_draw_never, fog_disabled, cull_back;
#include "res://shaders/foil.gdshaderinc"
uniform sampler2D caption : source_color,filter_linear,repeat_disable;
uniform float assemble=1.;

vec4 letters(vec2 uv){
    vec2 dx=dFdx(uv)*.27;
    vec2 dy=dFdy(uv)*.27;
    return (texture(caption,uv-dx-dy)+texture(caption,uv+dx-dy)
           +texture(caption,uv+dx+dy)+texture(caption,uv-dx+dy))*.25;
}

void fragment(){
    vec2 p=(UV-.5)*CARD_AREA;
    // The final 180 px contain the character seal, blank in gallery mode.
    vec2 uv=vec2(p.x/.9+.5,(p.y-.298)/.326);
    vec2 seal=vec2((p.x+.383)/.142+.5,(p.y+.569)/.258);
    vec4 title=letters(clamp(uv,.001,.999)*vec2(5./6.,1.));
    vec4 name=letters(vec2(5./6.,0.)+clamp(seal,.001,.999)*vec2(1./6.,1.));
    vec4 text=title.a>name.a?title:name;
    float alpha=max(title.a,name.a);
    float glimmer=glint(p,vec2(.479,.622),.037)*(.64+.36*sin(clock*2.));
    float light=exp(-abs(band(p))*11.);
    ALBEDO=text.rgb*(1.11+.16*light)/max(.13,alpha)+glimmer*metal;
    ALPHA=clamp(alpha+glimmer,0.,1.)*opacity*float(revealed)*smoothstep(.0,.52,assemble);
}
