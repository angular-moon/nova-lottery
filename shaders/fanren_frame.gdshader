shader_type spatial;
render_mode unshaded, depth_draw_never, fog_disabled, cull_disabled;
#include "res://shaders/foil.gdshaderinc"
uniform sampler2D panel : source_color, filter_linear_mipmap, repeat_disable;

void fragment(){
    vec2 p=(UV-.5)*CARD_AREA;
    bool back=!FRONT_FACING || !revealed;
    vec2 st=p/vec2(1.,1.46)+.5;
    vec2 inside=min(st,1.-st);
    float edge=min(inside.x,inside.y*1.46);
    float body=smoothstep(.008,.012,edge);
    float sweep=exp(-abs(band(p))*15.);
    vec2 dx=dFdx(st)*.28;
    vec2 dy=dFdy(st)*.28;
    vec3 paper=(texture(panel,st+dx+dy)+texture(panel,st+dx-dy)
               +texture(panel,st-dx+dy)+texture(panel,st-dx-dy)).rgb*.25;
    vec3 gold=mix(metal,vec3(1.,.84,.52),.17);
    vec3 ink=vec3(.003,.011,.018);
    float l=dot(paper,vec3(.37,.49,.14));
    vec3 wash=mix(gold,vec3(1.),.43*smoothstep(.22,.95,l));
    // Grade only the painted landscape and metalwork. Skin is on its own plane.
    vec3 col=ink+wash*l*1.76;
    col=mix(col,ink,.42*smoothstep(.53,.8,st.y)*(1.-smoothstep(.83,.94,st.y))*smoothstep(.04,.07,edge));
    col+=gold*(sweep*.46+shine*.23)*l;
    vec2 q=p+tilt*.017;
    if(!back) q.y+=.425;
    float r=length(q);
    float a=atan(q.y,q.x+.00001)+clock*.043;
    float d=r-(back?.354:.445);
    float lines=thread(d,.00085)+.65*thread(d+.017,.0006)+.53*thread(d+.082,.0004);
    lines+=.78*thread(d+.05,.0006)*smoothstep(-.4,.02,cos(a*10.));
    lines+=.55*thread(d+.033,.01)*pow(max(0.,cos(60.*a)),54.);
    float star=gem(vec2(q.x,d)*vec2(1.4,.83),.023);
    float dots=thread(d+.05,.005)*pow(max(0.,cos(a*12.)),87.);
    float halo=exp(-abs(edge-.012)*62.);
    float alpha=max(body,.091*halo);
    if(back){
        // A closed, name-free astrolabe before the reveal.
        col*=1.-.89*smoothstep(.045,.135,edge);
        col+=gold*(.52*thread(r-.394,.0011)+.46*thread(r-.195,.002));
        col+=gold*.43*thread(r-.248-.034*cos(8.*a),.001);
        col+=gold*gem(q*vec2(2.4,1.),.178);
        col+=gold*gem(q*vec2(1.,2.4),.178);
        col+=vec3(.67,.58,.33)*glint(p,vec2(0.),.085);
    }else{
        col=mix(gold*(.55+shine),col,body);
    }
    float orbits=(lines*.58+star+dots)*max(body,1.-smoothstep(-.714,-.69,p.y));
    col+=gold*orbits*(.85+sweep*.67)+gold*halo*.055;
    col+=gold*glint(p,vec2(.477,-.687),.05)*(.24+sweep);
    ALBEDO=col;
    ALPHA=opacity*clamp(max(alpha,orbits*1.5),0.,1.);
}
