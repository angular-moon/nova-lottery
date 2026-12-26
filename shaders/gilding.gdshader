shader_type spatial;
render_mode unshaded, depth_draw_never, fog_disabled, cull_back;
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/foil.gdshaderinc"
uniform sampler2D caption : source_color,filter_linear;
uniform float assemble=1.;
void fragment(){
    vec2 p=(UV-.5)*CARD_AREA;
    vec2 q=abs(p);
    float sd=edge_distance(p);
    float frame=1.-smoothstep(-.025,-.022,sd);
    float phase=band(p);
    float line=exp(-abs(phase)*29.);
    vec3 film=spectrum(phase*.94+.3*sin(p.y*4.));
    float grad=smoothstep(.06,.478,p.y);
    float arc=p.y-.278+.34*p.x*p.x;
    float curve=smoothstep(-.13,.06,arc);
    vec3 ink=base*.032+vec3(.008,.003,.014);
    vec3 edge=metal*(.71+.29*cos(phase*16.))+.18;
    vec3 col=ink*(.63+curve)+base*.028*sin(arc*88.)*sin(p.x*76.);
    col+=film*.065*line;
    float alpha=max(grad,curve*.96)*frame;
    float engraving=thread(arc,.002)+thread(arc-.013,.001);
    float emblem=gem(vec2(p.x*.82,arc),.039);
    engraving+=emblem+gem(vec2(abs(p.x)-.095,arc),.012);
    col=mix(col,edge,clamp(engraving,0.,1.));
    alpha=max(alpha,frame*clamp(engraving,0.,1.));
    vec2 uv=vec2(p.x/.9+.5,(p.y-.303)/.326);
    vec4 text=texture(caption,clamp(uv,.001,.999));
    if(assemble<1. && tier<.5 && revealed){
        float seed=hash(floor(uv*vec2(140.,53.)));
        float remain=1.-assemble;
        float glow=0.;
        for(int j=1;j<=4;j++){
            vec2 point=uv+vec2(sin(seed*17.),cos(seed*17.))*remain*float(j)*.127;
            glow+=texture(caption,clamp(point,.001,.999)).a;
        }
        col+=metal*glow*remain*step(.8,seed)*1.74;
        text.a*=smoothstep(seed*.67,seed*.67+.26,assemble);
        text.rgb+=metal*remain*1.78;
    }
    col=mix(col,text.rgb*(1.12+line*.26),text.a);
    alpha=max(alpha,text.a);
    
    float spark=glint(p,vec2(-.479,-.58),.105+.051*sin(clock*3.2));
    spark+=glint(p,vec2(.482,.39),.13+.041*sin(clock*3.7));
    spark+=glint(p,vec2(.407,-.668),.071+.037*cos(clock*3.8));
    spark+=glint(p,vec2(0.,.278),.046+.011*cos(clock*4.4));
    float dust=pow(hash(floor((p+tilt*.04)*310.)+serial),32.)*line*frame;
    dust*=smoothstep(.22,.42,length(p-vec2(0.,-.34)));
    float shimmer=line*(.115-tier*.025)*frame+(.76-tier*.16)*dust;
    if(tier<.5){
        float k=pow(.5+.5*cos(phase*8.5+p.y*2.+clock),8.);
        shimmer+=k*frame*(.037+.11*smoothstep(.1,.5,q.x));
    }
    spark*=1.-tier*.19;
    col=mix(col,film+.55,shimmer/max(.0001,shimmer+alpha));
    col=mix(col,metal*2.1+.54,clamp(spark,0.,1.));
    // Medal silhouette echoes the wings in the full-screen reveal.
    vec2 medallion=vec2(abs(p.x),p.y-.666);
    float tip=gem(medallion,.054);
    if(tier<1.5 && medallion.x<.31 && abs(medallion.y)<.12){
        float mantle=0.;
        float ridge=0.;
        for(int i=0;i<3;i++){
            if(tier>.5 && i>0) break;
            float j=float(i);
            float u=clamp((medallion.x-.012)/(.263-j*.052),0.,1.);
            float spine=medallion.y+.056*u*u-j*(.017+.013*u)+.012;
            float w=.015*(1.-u)*(.58+sin(u*2.6));
            float vane=(1.-smoothstep(w*.52,w+.0019,abs(spine)))*(1.-smoothstep(.93,1.,u));
            mantle=max(mantle,vane);
            ridge+=vane*step(spine,0.);
        }
        col=mix(col,metal*(.74+.91*ridge)+.28*ridge,mantle);
        alpha=max(alpha,mantle);
    }
    vec3 jewel=edge;
    if(tier<.5) {
        tip=gem(medallion,.073);
        vec3 ruby=vec3(1.28,.011,.007)*(.65+.47*step(medallion.y,0.)+.33*step(p.x,0.));
        jewel=mix(metal*1.74,ruby,gem(medallion,.052));
        jewel+=.69*glint(medallion,vec2(.012,-.018),.027);
    }else if(tier<2.5) {
        jewel=mix(metal*1.8,base*(1.15+.49*step(p.y,.666)),gem(medallion,.035));
    }
    col=mix(col,jewel,tip);
    ALBEDO=col;
    ALPHA=min(1.,tip+alpha+spark+shimmer)*opacity*float(revealed);
}
