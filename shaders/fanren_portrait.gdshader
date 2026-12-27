shader_type spatial;
render_mode unshaded, depth_draw_never, fog_disabled, cull_back;
#include "res://shaders/foil.gdshaderinc"
uniform sampler2D heroes : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D ziling_cutout : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D green_cutout : source_color,filter_linear_mipmap,repeat_disable;
uniform vec4 cell_rect;
// Public roster number, independent of page and prize.
uniform int role_number;

// The model sheets have a white matte. Remove it in display space at the
// silhouette only. Keep the face, silver hair and light embroidery opaque.
vec4 portrait(vec2 uv, vec2 src){
    if(role_number==51){
        // Align both pupils with one scale. Blend in the hair and below the
        // chin so the entire jaw, veil and eyes come from the front view.
        vec4 bust=texture(ziling_cutout,uv);
        vec2 face=(uv*vec2(1122.,1402.)-vec2(564.,652.))/1.1+vec2(395.,524.);
        vec2 oval=(face-vec2(398.,570.))/vec2(246.,345.);
        float weight=1.-smoothstep(.83,1.,length(oval));
        vec3 original=texture(heroes,face/vec2(800.,1163.)).rgb;
        return vec4(mix(bust.rgb,original,weight)*bust.a,bust.a);
    }
    if(role_number==73){
        // Center the original, unwarped close-up on the midpoint of the eyes.
        // Use design coordinates so a mobile import can downsize the cutout.
        vec4 bust=texture(green_cutout,uv);
        vec2 face=(uv*vec2(1122.,1402.)-vec2(698.,599.))/1.41+vec2(514.5,283.5);
        vec2 oval=face-vec2(468.,305.);
        oval.x+=.11*oval.y;
        float radius=length(oval/vec2(170.,232.));
        // The video still is softer than the cutout. Keep the fine lashes
        // and hair from the cutout while restoring the source expression.
        float weight=.38*(1.-smoothstep(.78,1.,radius));
        vec3 original=texture(heroes,face/vec2(814.,841.)).rgb;
        // Match the fill of the new bust while retaining the original eye shadows.
        vec3 gain=vec3(1.25,1.21,1.24)-.1*smoothstep(.2,.9,radius);
        original*=OUTPUT_IS_SRGB?gain:gain*gain;
        return vec4(mix(bust.rgb,original,weight)*bust.a,bust.a);
    }
    vec4 sample_rgba=texture(heroes,uv);
    if(role_number==67 || role_number==107) return vec4(sample_rgba.rgb*sample_rgba.a,sample_rgba.a);
    vec3 color=sample_rgba.rgb;
    vec3 rgb=OUTPUT_IS_SRGB?color:sqrt(color);
    float gray=min(rgb.r,min(rgb.g,rgb.b));
    float chroma=max(rgb.r,max(rgb.g,rgb.b))-gray;
    float white=smoothstep(mix(.52,.78,smoothstep(.17,.29,src.y)),.962,gray);
    white*=1.-smoothstep(.04,.14,chroma);
    // Only the contour faces the white paper. Preserve highlights inside it.
    vec2 center=vec2(.51,.41);
    if(role_number==50) center=vec2(.566,.45);
    if(role_number==52){
        center=vec2(.5,.47);
        white=smoothstep(.82,.973,gray);
    }
    vec2 radius=role_number==52?vec2(.276,.32):vec2(.18,.212);
    float edge=smoothstep(.98,1.12,length((src-center)/radius));
    // The shoulders widen below the face. Yinyue's white parting starts
    // below the gap between her ears and would otherwise key out as paper.
    float width=.18+.275*smoothstep(.56,.85,src.y);
    if(role_number==50) width=.17+.24*smoothstep(.675,.88,src.y);
    float solid=smoothstep(.38,.52,src.y)*(1.-smoothstep(width,width+.03,abs(src.x-.5)));
    if(role_number==52){
        float crown=.078+.19*abs(src.x-.49);
        solid=smoothstep(crown,crown+.014,src.y)*(1.-smoothstep(.3,.34,abs(src.x-.5)));
    }
    float paper=role_number==52?0.:smoothstep(.91,.971,gray);
    white*=max(edge*(1.-solid),paper);
    if(role_number==91){
        // Keep the pale fur opaque against the luminous rings behind the ears.
        white=mix(smoothstep(.835,.975,gray),white,smoothstep(.13,.20,src.y));
    }
    if(role_number==68){
        // Song Yu's pearl crown and wings are almost as light as the paper.
        float crown=1.-smoothstep(.135,.17,src.y);
        float wings=smoothstep(.39,.445,src.y)*(1.-smoothstep(.55,.585,src.y));
        float ivory=max(crown,wings*smoothstep(.205,.27,abs(src.x-.5)));
        float strands=smoothstep(.19,.255,abs(src.x-.5))*(1.-smoothstep(.68,.79,src.y));
        white=mix(max(white,strands*smoothstep(.24,.93,gray)),smoothstep(.905,.985,gray),ivory);
    }
    if(role_number==88){
        // Fine red strands have white coverage even at high chroma.
        float hair=smoothstep(.17,.28,abs(src.x-.5))*(1.-smoothstep(.46,.62,src.y));
        white=max(white,hair*smoothstep(.16,.96,gray));
    }
    float alpha=1.-white;
    vec3 clean=max(vec3(0.),rgb-white)/max(.001,alpha);
    return vec4((OUTPUT_IS_SRGB?clean:clean*clean)*alpha,alpha);
}
void fragment(){
    vec2 p=(UV-.5)*CARD_AREA;
    vec2 travel=role_number==68?vec2(.034,.024):vec2(.018,.012);
    vec2 q=p-tilt*travel;
    float height=role_number==49?.79:.835;
    if(role_number==64) height=.81;
    if(role_number==74) height=.74;
    if(role_number==68) height=.894;
    if(role_number==73){
        height=.858;
        q.x+=.055;
    }
    if(role_number==107) q.x-=.032;
    vec2 src=(q+vec2(0.,height))/vec2(1.034,1.2925)+vec2(.5,0.);
    // Yinyue's ear tips sit in the outer corners of the bust. Scale those
    // corners around the roots, keeping the fringe, eyes and cheek line fixed.
    if(role_number==52 || role_number==91){
        bool silver=role_number==52;
        float lateral=abs(src.x-.5);
        float root=silver?.233:.171;
        float ear=smoothstep(silver?.115:.073,silver?.31:.229,lateral);
        ear*=1.-smoothstep(.035,silver?.29:.193,src.y);
        vec2 base_uv=vec2(.5+sign(src.x-.5)*(silver?.229:.146),root);
        src+=(src-base_uv)*ear*(silver?.35:.26);
    }
    vec2 uv=cell_rect.xy+clamp(src,.001,.999)*cell_rect.zw;
    vec2 dx=dFdx(uv)*.23;
    vec2 dy=dFdy(uv)*.23;
    vec4 art=(portrait(uv+dx+dy,src)+portrait(uv-dx+dy,src)
             +portrait(uv+dx-dy,src)+portrait(uv-dx-dy,src))*.25;
    float edge=1.-smoothstep(.466,.474,abs(p.x));
    float top=smoothstep(0.,.006,src.y);
    if(role_number==91 && src.x>.60 && src.y<.020){
        // The white-robed sheet ends 26 pixels short of the far ear tip.
        // Match the near ear's tuft across that seam in the same 480x600 cell.
        vec2 tip=vec2(1.-src.x,src.y+26./600.);
        vec2 tip_uv=cell_rect.xy+clamp(tip,.001,.999)*cell_rect.zw;
        art=mix(portrait(tip_uv,tip),art,smoothstep(.004,.020,src.y));
        top=smoothstep(0.,.006,tip.y);
    }
    float ends=top*(1.-smoothstep(.092,.405,p.y));
    float sheen=exp(-abs(band(p))*12.)*smoothstep(.14,.45,abs(p.x));
    ALBEDO=art.rgb/max(.001,art.a)+metal*.04*sheen;
    ALPHA=art.a*edge*ends*opacity*float(revealed);
}
