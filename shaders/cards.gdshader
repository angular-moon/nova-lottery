shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;
uniform sampler2D badges : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform float clock;
uniform float power;
uniform float dim;
instance uniform vec4 badge_data;
instance uniform float charging=0.;
uniform vec3 selected_tint;
uniform sampler2D face_tex : source_color,filter_linear_mipmap,repeat_disable;
uniform vec4 crop;
uniform float lock;
uniform float drain;
uniform vec4 winners=vec4(-1.);
void fragment(){
    vec2 st=(UV-.5)*vec2(1.24,1.2);
    vec2 p=abs(st)*vec2(1.,1.28)-vec2(.432,.572);
    float edge=length(max(p,vec2(0.)))+min(max(p.x,p.y),0.)-.068;
    vec2 coords=vec2(mod(badge_data.x,32.),floor(badge_data.x/32.));
    vec3 pic=texture(badges,(coords+clamp(st+.5,.005,.995))/32.).rgb;
    if(charging>0.){
        vec2 local=((st+.5)*vec2(128.,164.)-vec2(64.,65.))/92.;
        float r=length(local);
        vec4 hd=texture(face_tex,crop.xy+crop.zw*clamp(.5+local,.0,1.));
        pic=mix(pic,mix(vec3(.016,.026,.09),hd.rgb,hd.a),1.-smoothstep(.49,.5,r));
        pic+=exp(-abs(r-.518)*174.)*selected_tint;
    }
    if(charging>0. && st.y>.197){
        float glyph=exp(-abs(st.y-.346)*150.)*exp(-abs(st.x)*7.);
        glyph+=exp(-abs(st.x)*130.-abs(st.y-.346)*33.);
        pic=vec3(.004,.006,.025)+selected_tint*glyph*2.;
    }
    vec3 tint=mix(vec3(.09,.52,1.),vec3(.66,.23,1.),badge_data.y);
    tint=mix(tint,vec3(1.,.51,.15),step(.88,badge_data.y));
    float upgrade=smoothstep(.19,.46,charging);
    tint=mix(tint,selected_tint,upgrade);
    float highlight=pow(max(0.,cos(3.*st.y+st.x-clock+badge_data.x)),16.);
    float aa=max(.005,fwidth(edge));
    float body=1.-smoothstep(-aa*.5,aa*.5,edge);
    float rim=exp(-abs(edge+.011)*90.);
    vec3 glass=pic+tint*(.026+.12*highlight)+(.02+highlight*.04)*max(0.,-st.y);
    vec3 color=glass+rim*(tint*1.58+.14)*(1.+highlight);
    color=mix(tint*2.,color,body);
    float a=mix(exp(-max(0.,edge)*28.)*.47,1.,body);
    float sweep=exp(-abs(st.y+charging*2.9-1.18)*31.);
    color+=tint*(upgrade*rim*3.+sweep*1.4);
    if(charging<=0.){
        if(lock>=0. && any(lessThan(abs(winners-vec4(badge_data.x)),vec4(.1)))) a=0.;
        color=mix(color,vec3(dot(color,vec3(.21,.71,.08)))*.3,drain);
        a*=1.-.71*smoothstep(.16,.47,lock);
    }
    ALBEDO=color*badge_data.z*(1.-dim);
    ALPHA=a*badge_data.w*(1.-dim);
}


