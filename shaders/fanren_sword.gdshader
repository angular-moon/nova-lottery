shader_type spatial;
render_mode unshaded, fog_disabled, cull_front, depth_draw_never;
uniform float intensity;
uniform float clock;
uniform float ignite;
varying vec4 flight;
varying vec3 local;

void vertex(){
    flight=INSTANCE_CUSTOM;
    local=VERTEX;
}
void fragment(){
    vec3 n=normalize(NORMAL);
    vec3 sun=normalize(vec3(.43,.78,.49));
    float l=abs(dot(n,sun));
    float glint=pow(max(0.,dot(reflect(-VIEW,n),sun)),12.);
    float wave=fract(clock*.34+flight.y*5.);
    float sweep=exp(-abs(wave*1.55-.27-UV.x)*21.);
    vec3 gold=mix(vec3(.18,.074,.012),vec3(1.16,.63,.18),l*l);
    vec3 col;
    float opacity=1.;
    if(UV.y<.5){
        float u=clamp((UV.x-.255)/.575,0.,1.);
        float width=mix(.024,.015,u);
        width=mix(width,.011,smoothstep(.83,.922,UV.x));
        width*=1.-clamp((UV.x-.922)/.078,0.,1.);
        float v=abs(local.y)/max(.0001,width);
        float rim=smoothstep(.48,.83,v);
        opacity=1.-smoothstep(1.-min(.6,fwidth(v)),1.,v);
        float rib=1.-smoothstep(.025,.18,v);
        float nodes=pow(max(0.,cos(64.*UV.x-1.9*v)),17.);
        vec3 jade=mix(vec3(.003,.081,.052),vec3(.06,.71,.255),.08+.78*l);
        jade*=.87+.13*cos(27.*v+UV.x*18.);
        col=jade+vec3(.30,.85,.41)*(rim+.29*rib+.31*nodes);
        col+=vec3(.56,1.,.65)*(.065+sweep+ignite*.72)*(.32+rim+rib);
        col+=smoothstep(.87,1.,UV.x)*vec3(.55,1.05,.8);
    }else if(UV.y<1.5){
        col=vec3(.012,.23,.126)*(.16+l)+vec3(.13,.43,.21)*pow(l,5.);
    }else if(UV.y<2.5){
        float trim=pow(.5+.5*cos(local.y*394.+local.x*222.),4.);
        col=gold*(.88+.54*trim)+vec3(1.,.93,.56)*(.58*pow(l,12.)+sweep*.43);
    }else{
        float face=length(local.xy-vec2(.213,0.));
        col=mix(vec3(.006,.20,.12),gold,smoothstep(.014,.019,face));
        col+=vec3(.72,1.,.63)*exp(-length(local.xy-vec2(.208,.006))*260.);
    }
    col+=glint*vec3(1.65,1.42,.87);
    // Blend the tiny, more distant facets toward a luminous jade silhouette.
    float far_blade=(1.-flight.w)*(1.-step(.5,UV.y));
    ALBEDO=col+far_blade*vec3(.074,.37,.173);
    opacity=mix(opacity,1.,far_blade*.82);
    ALPHA=intensity*flight.x*opacity;
}
