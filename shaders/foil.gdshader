shader_type spatial;
render_mode unshaded, depth_draw_never, fog_disabled, cull_disabled;
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/foil.gdshaderinc"
void fragment(){
    vec2 p=(UV-.5)*CARD_AREA;
    float sd=edge_distance(p);
    float rim=1.-smoothstep(-.002,.001,sd);
    bool back=!FRONT_FACING || !revealed;
    vec2 q=p+tilt*.056;
    if(!back) q.y+=.411;
    float r=length(q);
    float a=atan(q.y,q.x+.00001);
    float phase=band(p);
    float imprint=fract(serial*.618034);
    vec3 film=spectrum(.26*imprint+phase*.95+r*.7+.10*sin(a*6.));
    float ray=pow(max(0.,cos(a*(20.+floor(11.*imprint)+tier*5.))),6.);
    float rays=pow(max(0.,cos(a*122.)),12.);
    float light=exp(-abs(phase)*6.);
    float glimmer=.65+.35*cos(clock*2.+tier+a*4.);
    // Four different engraved patterns under the spectral laminate.
    vec2 grid=rot(.79)*q*10.;
    float trace=0.;
    if(tier<.5) {
        trace=sin(r*135.+4.*cos(a*12.));
    } else if(tier<1.5) {
        trace=sin(58.*(abs(q.x)+abs(q.y))+.75*cos(q.x*81.));
    } else if(tier<2.5) {
        trace=cos(grid.x*5.)*cos(grid.y*5.);
    } else {
        trace=sin(54.*length(fract(grid*.51)-.5));
    }
    float mesh=smoothstep(.77,.98,trace);
    float gleam=pow(hash(floor(p*429.)+serial),17.)*(.2+light*2.);
    vec3 gold=mix(metal*.32,metal*1.42+.3,.5+.5*cos(p.y*15.+phase*4.+.73));
    vec3 ink=base*.088+.003;
    vec3 col=ink+base*(.11+.28*ray+.12*rays)+(.075+.42*mesh+.25*light)*film;
    col+=metal*(.12*glimmer+.45*gleam);
    float arc=thread(r-.394,.003)+thread(r-.365,.001)+thread(r-.432,.0015);
    arc+=thread(r-.417,.009)*smoothstep(.6,.76,cos(a*68.));
    arc+=thread(r-.319-.023*sin(a*9.),.0017);
    if(back){
        vec2 b=abs(q);
        vec2 k=abs(p);
        col=ink*.6+(film*.06+base*.045)*(.25+mesh+light)+gleam*.24*metal;
        float beams=thread(b.x+b.y*.79-.45,.0014)+thread(b.x+b.y*.79-.48,.001);
        col+=gold*(arc*.95+beams*.58+thread(r-.26,.0035)+thread(r-.253,.001));
        col+=film*(ray+.18*rays)*smoothstep(.19,.27,r)*(1.-smoothstep(.32,.39,r))*.35;
        float pointer=gem(vec2(q.x*1.55,q.y),.232);
        float sun=gem(vec2(q.x,q.y*1.54),.238);
        float logo=max(pointer,sun);
        col+=gold*logo*(.5+.6*step(q.x,q.y))+.4*film*logo;
        col+=vec3(1.,.85,.51)*glint(p,vec2(0),.073);
        float eclipse=thread(length(rot(.48)*q*vec2(1.,3.5))-.228,.005);
        col+=gold*eclipse;
        col+=gold*gem(k-vec2(0.,.548),.046);
    }else{
        col+=gold*arc+vec3(.29)*exp(-abs(r-.4)*38.);
        col+=metal*.44*exp(-abs(r-.29)*6.);
        col+=light*(film+.17)*.54;
        col=col/(1.+.36*col);
    }
    // Stepped bright gilded edges and corner inlays.
    vec2 c=vec2(.5,.679)-abs(p);
    float frame=thread(sd+.008,.007)+thread(sd+.023,.0014)+thread(sd+.033,.001);
    float corner=thread(c.x+c.y-.162,.002)+thread(c.x+c.y-.146,.001);
    float corner_gem=gem((c-.067)*vec2(1.1,.9),.035);
    col=mix(col,ink,1.-smoothstep(.024,.039,-sd));
    if(tier>2.5){
        frame=thread(sd+.013,.007);
        corner*=.2;
        corner_gem*=.4;
    }else if(tier>1.5){
        frame=thread(sd+.009,.005)+thread(sd+.024,.002);
        frame+=.52*thread(sd+.066+.025*cos(p.y*21.),.002);
    }else{
        float inlay=thread(sd+.047,.002)+thread(sd+.055,.001);
        inlay+=thread(c.x+c.y-.19,.004)+.56*thread(c.x+c.y-.213,.001);
        col+=gold*(inlay*.77+thread(sd+.015,.012)*.25);
    }
    col+=gold*(frame+corner+corner_gem);
    col+=metal*.27*exp(-abs(sd+.008)*38.);
    float halo=exp(-abs(sd)*(21.+tier*6.));
    col=mix(metal*(1.+shine),col,rim);
    float alpha=max((.52-.051*tier)*halo,rim);
    if(tier<.5){
        float orbital=thread(sd-.025-.006*cos(clock*2.+a*6.),.0025);
        float aura=orbital*(.34+.66*pow(.5+.5*cos(phase*11.),4.));
        col+=film*(aura+frame*.92);
        alpha=max(alpha,aura);
    }
    if(!back){
        float crest=thread(r-.414,.002)+thread(r-.432,.001);
        col=mix(col,metal*1.3+.48,crest*(1.-rim));
        alpha=max(alpha,crest*(1.-rim)*.93);
    }
    ALBEDO=col;
    ALPHA=alpha*opacity;
}
