shader_type spatial;
render_mode unshaded, depth_draw_never, fog_disabled, cull_back;
#include "res://shaders/foil.gdshaderinc"
uniform sampler2D heroes : source_color,filter_linear_mipmap,repeat_disable;
uniform vec4 cell_rect;
uniform int character;

// The model sheets have a white matte. Remove it in display space at the
// silhouette only. Keep the face, silver hair and light embroidery opaque.
vec4 portrait(vec2 uv, vec2 src){
    vec3 color=texture(heroes,uv).rgb;
    vec3 rgb=OUTPUT_IS_SRGB?color:sqrt(color);
    float gray=min(rgb.r,min(rgb.g,rgb.b));
    float chroma=max(rgb.r,max(rgb.g,rgb.b))-gray;
    float white=smoothstep(mix(.52,.78,smoothstep(.17,.29,src.y)),.962,gray);
    white*=1.-smoothstep(.04,.14,chroma);
    // Only the contour faces the white paper. Preserve highlights inside it.
    vec2 center=vec2(.51,.41);
    if(character==1) center=vec2(.566,.45);
    if(character==3){
        center=vec2(.5,.47);
        white=smoothstep(.82,.973,gray);
    }
    vec2 radius=character==3?vec2(.276,.32):vec2(.18,.212);
    float edge=smoothstep(.98,1.12,length((src-center)/radius));
    // The shoulders widen below the face. Yinyue's white parting starts
    // below the gap between her ears and would otherwise key out as paper.
    float width=.18+.275*smoothstep(.56,.85,src.y);
    if(character==1) width=.17+.24*smoothstep(.675,.88,src.y);
    if(character==2) width=.18+.25*smoothstep(.60,.75,src.y);
    float solid=smoothstep(.38,.52,src.y)*(1.-smoothstep(width,width+.03,abs(src.x-.5)));
    if(character==3){
        float crown=.078+.19*abs(src.x-.49);
        solid=smoothstep(crown,crown+.014,src.y)*(1.-smoothstep(.3,.34,abs(src.x-.5)));
    }
    float paper=character==3?0.:smoothstep(.91,.971,gray);
    white*=max(edge*(1.-solid),paper);
    float alpha=1.-white;
    vec3 clean=max(vec3(0.),rgb-white)/max(.001,alpha);
    return vec4((OUTPUT_IS_SRGB?clean:clean*clean)*alpha,alpha);
}
void fragment(){
    vec2 p=(UV-.5)*CARD_AREA;
    vec2 q=p-tilt*vec2(.018,.012);
    float height=character==0?.79:.835;
    vec2 src=(q+vec2(0.,height))/vec2(1.034,1.2925)+vec2(.5,0.);
    vec2 uv=cell_rect.xy+clamp(src,.001,.999)*cell_rect.zw;
    vec2 dx=dFdx(uv)*.23;
    vec2 dy=dFdy(uv)*.23;
    vec4 art=(portrait(uv+dx+dy,src)+portrait(uv-dx+dy,src)
             +portrait(uv+dx-dy,src)+portrait(uv-dx-dy,src))*.25;
    float edge=1.-smoothstep(.466,.474,abs(p.x));
    float ends=smoothstep(0.,.006,src.y)*(1.-smoothstep(.092,.405,p.y));
    float sheen=exp(-abs(band(p))*12.)*smoothstep(.14,.45,abs(p.x));
    ALBEDO=art.rgb/max(.001,art.a)+metal*.04*sheen;
    ALPHA=art.a*edge*ends*opacity*float(revealed);
}
