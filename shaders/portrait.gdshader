shader_type spatial;
render_mode unshaded, depth_draw_never, fog_disabled, cull_back;
#include "res://shaders/foil.gdshaderinc"
uniform sampler2D heroes : source_color,filter_linear_mipmap,repeat_disable;
uniform vec4 cell_rect;
void fragment(){
    vec2 p=(UV-.5)*CARD_AREA;
    float sd=edge_distance(p);
    vec2 q=p-tilt*vec2(.036,.024)*(1.1-.12*tier);
    float rise=1.-smoothstep(-.59,.33,p.y);
    q.x-=tilt.x*.023*rise;
    vec2 src=(q+vec2(.0,.837-.04*tier))/vec2(1.126,1.408-.048*tier)+vec2(.5,0.);
    vec2 uv=cell_rect.xy+clamp(src,.009,.991)*cell_rect.zw;
    vec4 art=texture(heroes,uv);
    float edge=1.-smoothstep(-.039,-.03,sd);
    float free_top=1.-smoothstep(-.575,-.43,p.y);
    float silhouette=max(edge,free_top*(1.-smoothstep(.464,.491,abs(p.x))));
    
    float ends=smoothstep(.009,.016,src.y)*(1.-smoothstep(.965,.988,src.y));
    float phase=band(p);
    float glimmer=exp(-abs(phase)*11.);
    vec3 rainbow=spectrum(phase*1.15+.24+sin(p.y*11.)*.086);
    float fabric=smoothstep(-.29,.00,p.y)+smoothstep(.20,.4,abs(p.x));
    vec3 rgb=art.rgb*(1.+(.034+.1*fabric)*rainbow);
    rgb+=(rainbow*.82+.28)*glimmer*(.075+.28*fabric)*(art.rgb+.16);
    rgb+=metal*.16*max(0.,tilt.x*p.x*3.)*rise;
    ALBEDO=rgb;
    ALPHA=art.a*ends*silhouette*opacity*float(revealed);
}
